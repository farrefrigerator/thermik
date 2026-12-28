class_name TowPlane
extends Node3D
## Schleppflugzeug für den F-Schlepp (etwa DR400 oder Husky, 180 PS) mit eigenem,
## vereinfachtem Flugmodell: Schub, Widerstand, Auftrieb, Gewicht und Seilkraft wirken auf
## eine Punktmasse, Längsneigung und Querlage steuert der Schlepppilot.
## Der Schlepper fliegt durch dieselbe Luft wie der Segler (Thermik, Abwind, Böen, Wind mit
## Bodengradient), er trifft sie nur eine Seillänge früher. Das Seil zieht an beiden Enden.
## Ablauf: Seil straff ziehen, Startlauf, abheben, bodennah Fahrt aufholen, mit konstanter
## Fahrt steigen (das Steigen ergibt sich), zum Schleppziel, dort kreisen bis zum Ausklinken.

enum Phase { PARKED, TAUT, ROLL, CLIMB, RELEASED, GONE }

const AIRSPEED := 34.0          ## m/s übliche Schleppgeschwindigkeit (rund 120 km/h), je Segler angepasst
const CLIMB_RATE := 3.0         ## m/s übliches Steigen mit Segler in ruhiger Luft (nur für Zeitschätzungen)
const MASS := 900.0             ## kg mit Pilot und halb vollen Tanks
const WING_AREA := 15.0         ## m²
const THRUST_0 := 3100.0        ## N Standschub des Propellers
const THRUST_SLOPE := 27.0      ## N weniger je m/s Fahrt
const CD0 := 0.045
const CD_K := 0.055             ## induzierter Widerstand je CL²
const CL_0 := 0.60              ## Auftriebsbeiwert bei waagerechtem Rumpf, Klappen in Startstellung
const CL_ALPHA := 4.9           ## je rad
const CL_MAX := 1.75
const ROLL_MU := 0.05           ## Rollreibung auf Gras
const ROTATE := 26.0            ## m/s, ab hier zieht der Schlepppilot zum Abheben
const GEAR_H := 1.4             ## m Bezugspunkt über Grund, wenn das Flugzeug steht
const HOOK_ARM := 4.6           ## m Schleppkupplung hinter dem Bezugspunkt
const MAX_BANK := 0.42          ## rad (24 Grad)
const ORBIT_R := 600.0          ## Kreisradius am Schleppziel (m)
const MAX_STEP := 1.0 / 120.0
const G := 9.80665

var phase := Phase.PARKED
var pos := Vector3.ZERO
var vel := Vector3.ZERO         ## Geschwindigkeit über Grund (Welt)
var heading := 0.0              ## rad, 0 = Norden, rechts herum zunehmend
var theta := 0.05               ## Längsneigung (rad)
var bank := 0.0
var speed := 0.0                ## Fahrt durch die Luft (m/s, angezeigt)
var vy := 0.0                   ## Steigen über Grund (m/s)
var throttle := 0.0             ## Gas 0..1
var on_ground := true
var target := Vector2.ZERO      ## Schleppziel (Kreismittelpunkt)
var release_alt := 900.0        ## Ausklinkhöhe über Meer
var at_release := false         ## Ausklinkhöhe erreicht
var orbit_dir := 1.0
var tow_speed := AIRSPEED       ## Schleppgeschwindigkeit für diesen Segler (m/s)
var rope := Vector3.ZERO        ## Seilkraft am Schlepper (Welt, N), setzt der Start (Launch)
var towing := false             ## am Seil: Launch rechnet den Schlepper in jedem Teilschritt mit
var air: Callable               ## func(pos: Vector3) -> Vector3, dieselbe Luft wie beim Segler
var terrain: Terrain
var weather: Weather
var _pos_rest := Vector3.ZERO
var _released_t := 0.0
var _leaving := false           ## nach dem Ausklinken: hoch genug, sinkt zum Platz zurück
var _taut_t := 0.0
var _gamma := 0.0               ## Bahnwinkel zur Luft, den der Pilot gerade fliegt
var _excess := 0.0              ## gespürter Kraftüberschuss (geglättet, in Vielfachen des Gewichts)
var _prop: MeshInstance3D
var _wag_t := -1.0


func setup(t: Terrain, w: Weather, start: Vector3, hdg: float, tgt: Vector2, rel_alt: float, odir: float) -> void:
	terrain = t
	weather = w
	pos = start
	heading = hdg
	target = tgt
	release_alt = rel_alt
	orbit_dir = odir
	_build()
	_sync()


func flat_forward() -> Vector3:
	return Vector3(sin(heading), 0.0, -cos(heading))


## Lage ohne das Wackeln: -Z vorn, +X rechts, +Y oben
func attitude() -> Basis:
	return Basis(Vector3.UP, -heading) * Basis(Vector3(0, 0, -1), bank) * Basis(Vector3.RIGHT, theta)


## Geschwindigkeit über Grund
func velocity() -> Vector3:
	return vel


## Schleppkupplung am Heck
func hook() -> Vector3:
	return pos + attitude() * Vector3(0.0, 0.15, HOOK_ARM)


## Schlepppilot wackelt mit den Flächen: Zeichen zum Ausklinken
func wag() -> void:
	if _wag_t < 0.0:
		_wag_t = 0.0


## Start frei: erst langsam vorrollen, bis das Seil straff ist
func go() -> void:
	phase = Phase.TAUT
	towing = true


func release() -> void:
	towing = false
	rope = Vector3.ZERO
	if phase == Phase.PARKED:
		phase = Phase.GONE
		visible = false
	elif phase != Phase.RELEASED and phase != Phase.GONE:
		phase = Phase.RELEASED
		_released_t = 0.0
		_leaving = false


## Rechenschritt, wenn kein Seil dranhängt (Startleitung); am Seil ruft Launch advance() auf
func step(dt: float) -> void:
	var n := maxi(int(ceil(dt / MAX_STEP - 1e-6)), 1)
	for i in n:
		advance(dt / float(n))


func advance(h: float) -> void:
	if phase == Phase.GONE or phase == Phase.PARKED:
		return
	var gh := terrain.height_at(pos.x, pos.z)
	var agl := pos.y - gh
	var wind: Vector3 = air.call(pos) if air.is_valid() else Vector3.ZERO
	var va := vel - wind
	var v := maxf(va.length(), 0.1)
	var rho := Atmosphere.density(pos.y)
	speed = v * sqrt(rho / Atmosphere.RHO0) if not on_ground else maxf(va.dot(flat_forward()), 0.0)
	var q := 0.5 * rho * v * v
	_pilot(h, agl, q)

	# ---- Kräfte ----
	var att := attitude()
	var vb := att.transposed() * va
	var alpha := atan2(-vb.y, maxf(-vb.z, 0.1)) if v > 3.0 else 0.0
	var c_l := clampf(CL_0 + CL_ALPHA * alpha, -0.8, CL_MAX)
	var c_d := CD0 + CD_K * c_l * c_l
	var thrust := throttle * maxf(THRUST_0 - THRUST_SLOPE * v, 0.0) * rho / Atmosphere.RHO0
	var force := -att.z * thrust + rope + Vector3(0.0, -MASS * G, 0.0)
	if v > 1.0:
		var hat := va / v
		var up := att.x.cross(hat).normalized()
		force += up * (q * WING_AREA * c_l) - hat * (q * WING_AREA * c_d)

	if on_ground:
		# Räder: rollen nur längs, die Bahn trägt den Rest des Gewichts
		var fw := flat_forward()
		var load_n := maxf(-force.y, 0.0)
		var along := vel.dot(fw)
		var acc := force.dot(fw) / MASS
		var mu := ROLL_MU * load_n / MASS
		along = maxf(along + acc * h - mu * h, 0.0) if along > 0.01 or acc > mu else 0.0
		vel = fw * along
		_move(vel * h)
		pos.y = terrain.height_at(pos.x, pos.z) + GEAR_H
		if force.y > 0.0 and speed > ROTATE - 1.0:
			on_ground = false
			if phase == Phase.ROLL:
				phase = Phase.CLIMB
	else:
		vel += force / MASS * h
		_move(vel * h)
		# Leitwerk dreht die Nase in die Anströmung (Kurven folgen aus der Querlage)
		var beta := wrapf(atan2(va.x, -va.z) - heading, -PI, PI)
		heading = wrapf(heading + beta * minf(1.6 * h, 1.0), -PI, PI)
		var floor_y := terrain.height_at(pos.x, pos.z) + GEAR_H
		if pos.y < floor_y:
			pos.y = floor_y
			vel.y = maxf(vel.y, 0.0)
	vy = vel.y

	if phase == Phase.CLIMB:
		at_release = pos.y >= release_alt - 15.0
	elif phase == Phase.RELEASED:
		_released_t += h
		if _released_t > 90.0 or (_leaving and agl < 120.0):
			phase = Phase.GONE
			visible = false
	if _wag_t >= 0.0:
		_wag_t += h
		if _wag_t > 4.0:
			_wag_t = -1.0
	_sync()


## Position mit Rundungsrest fortschreiben (wie FlightModel): beim langsamen Anrollen sind
## die Schritte weit weg von der Kartenmitte kleiner als die Rechengenauigkeit
func _move(d: Vector3) -> void:
	var step_v := d - _pos_rest
	var moved := pos + step_v
	_pos_rest = (moved - pos) - step_v
	pos = moved


## Schlepppilot: Gas, Längsneigung und Querlage
func _pilot(h: float, agl: float, q: float) -> void:
	var weight := MASS * G
	if phase == Phase.TAUT:
		# mit wenig Gas vorrollen, bis das Seil gespannt ist, dann Vollgas
		throttle = move_toward(throttle, 0.24 if vel.length() < 1.3 else 0.12, 0.4 * h)
		_taut_t = _taut_t + h if rope.length() > 60.0 else 0.0
		if _taut_t > 0.4:
			phase = Phase.ROLL
	elif phase == Phase.ROLL:
		throttle = move_toward(throttle, 1.0, 0.4 * h)
	if on_ground:
		if phase == Phase.RELEASED:
			throttle = move_toward(throttle, 1.0, 0.4 * h)
		# Heck anheben, bei Abhebefahrt weich ziehen
		var tg := 0.05 if speed < 12.0 else 0.02
		if speed > ROTATE:
			tg = 0.13
		theta = move_toward(theta, tg, 0.06 * h)
		return

	# Fahrt wird mit dem Höhenruder gehalten, der Motor läuft voll: Was an Leistung übrig
	# ist, wird Steigen. Steigt die Luft, steigt der Schlepper ohne Zutun mit.
	var v_want := tow_speed
	var level := false
	if phase == Phase.RELEASED:
		_leaving = _leaving or agl > 200.0
		v_want = 42.0 if _leaving else 33.0
		throttle = move_toward(throttle, 0.08 if _leaving else 1.0, 0.3 * h)
	else:
		level = pos.y > release_alt - 25.0
		if level:
			# Höhe halten, Fahrt mit dem Gas
			# (langsam, sonst wird das Seil schlaff und ruckt beim Straffen)
			throttle = move_toward(throttle, clampf(0.55 + 0.08 * (v_want - speed), 0.35, 1.0), 0.06 * h)
		else:
			throttle = move_toward(throttle, 1.0, 0.4 * h)
	var fw := -attitude().z
	var thrust := throttle * maxf(THRUST_0 - THRUST_SLOPE * speed, 0.0)
	var cl_1 := weight / maxf(q * WING_AREA, 1.0)
	var drag := q * WING_AREA * (CD0 + CD_K * cl_1 * cl_1)
	_excess = lerpf(_excess, (thrust - drag + rope.dot(fw)) / weight, 1.0 - exp(-h / 0.8))
	var gamma := _excess + clampf(0.022 * (speed - v_want), -0.10, 0.02)
	if level:
		gamma = clampf((release_alt - pos.y) * 0.005 - (vel.y - 0.5) * 0.01, -0.06, 0.10)
	elif agl < 12.0 and speed < v_want - 1.5:
		# nach dem Abheben knapp über der Bahn bleiben und erst Fahrt aufholen
		gamma = clampf((GEAR_H + 2.0 - agl) * 0.02 - vel.y * 0.03, -0.02, 0.03)
	gamma = clampf(gamma, -0.16, 0.17)
	# weich in den Steigflug, nachdrücken geht schneller
	_gamma = move_toward(_gamma, lerpf(_gamma, gamma, 1.0 - exp(-h / 0.7)), (0.035 if gamma > _gamma else 0.10) * h)
	# Anstellwinkel für das Lastvielfache; zieht der Segler das Heck hoch (zu hoch im
	# Schlepp), drückt das die Nase des Schleppers nach unten
	var cl_need := clampf(cl_1 * (1.0 - rope.y / weight) / maxf(cos(bank), 0.5), 0.0, CL_MAX * 0.85)
	var tail := clampf(rope.y * HOOK_ARM / maxf(q * 12.0, 100.0), -1.0, 1.0)
	var want := _gamma + (cl_need - CL_0) / CL_ALPHA - 0.25 * tail
	theta = move_toward(theta, lerpf(theta, want, 1.0 - exp(-h / 0.35)), 0.25 * h)

	# ---- Kurs ----
	var course := heading
	if phase == Phase.RELEASED:
		# abdrehen, wenn genug Höhe da ist
		if _leaving and _released_t < 8.0:
			course = heading + orbit_dir * PI * 0.5
	elif agl > 150.0:
		var p2 := Vector2(pos.x, pos.z)
		var d := p2.distance_to(target)
		var to := target - p2
		var brg := atan2(to.x, -to.y)
		if d > ORBIT_R * 1.3:
			course = brg
		else:
			# Kreis um das Schleppziel: tangential, mit Abstandskorrektur
			course = brg - orbit_dir * (PI * 0.5 - clampf((d - ORBIT_R) / ORBIT_R, -0.6, 0.6))
	# Gelände voraus zu hoch: hier im Kreis weitersteigen, bis es reicht
	if agl > 100.0:
		var gh := pos.y - agl
		var ff := flat_forward()
		for dd: float in [600.0, 1200.0, 1800.0]:
			var ahead := pos + ff * dd
			var hh := terrain.height_at(ahead.x, ahead.z)
			if hh > gh + 60.0 and hh > pos.y - 150.0:
				course = heading + orbit_dir * 1.2
				break
	var err := wrapf(course - heading, -PI, PI)
	bank = move_toward(bank, clampf(err * 1.6, -MAX_BANK, MAX_BANK), (0.2 if towing else 0.35) * h)


func _sync() -> void:
	var b := bank
	if _wag_t >= 0.0:
		b += sin(_wag_t * 6.0) * 0.35
	transform = Transform3D(Basis(Vector3.UP, -heading) * Basis(Vector3(0, 0, -1), b) * Basis(Vector3.RIGHT, theta), pos)


func _process(dt: float) -> void:
	if _prop:
		_prop.rotate_object_local(Vector3.UP, dt * (15.0 + 50.0 * throttle))


## Einfaches Motorflugzeug (Hochdecker): Rumpf, Flügel, Leitwerk, Propeller, Fahrwerk
func _build() -> void:
	var red := MeshKit.material(Color(0.82, 0.16, 0.12), 0.45)
	var white := MeshKit.material(Color(0.95, 0.95, 0.93), 0.4)
	var dark := MeshKit.material(Color(0.12, 0.12, 0.13), 0.6)
	var prof := PackedVector2Array([Vector2(-3.4, 0.35), Vector2(-3.1, 0.5), Vector2(-2.0, 0.62), Vector2(-0.5, 0.6),
		Vector2(1.0, 0.42), Vector2(2.6, 0.22), Vector2(3.7, 0.12)])
	_mi(MeshKit.lathe(prof, 12, 1.15), red)
	for side in [1.0, -1.0]:
		_mi(MeshKit.tapered_box(Vector3(0, 0.72, -1.3), Vector3(5.4 * side, 0.78, -1.3), Vector2(1.55, 0.16), Vector2(1.3, 0.12)), white)
		_mi(MeshKit.tapered_box(Vector3(0, 0.15, 3.3), Vector3(1.7 * side, 0.15, 3.35), Vector2(0.9, 0.08), Vector2(0.6, 0.06)), white)
		var w := _mi(CylinderMesh.new(), dark)
		(w.mesh as CylinderMesh).top_radius = 0.25
		(w.mesh as CylinderMesh).bottom_radius = 0.25
		(w.mesh as CylinderMesh).height = 0.12
		w.rotation = Vector3(0, 0, PI / 2)
		w.position = Vector3(0.9 * side, -0.95, -1.8)
	_mi(MeshKit.tapered_box(Vector3(0, 0.2, 3.2), Vector3(0, 1.7, 3.6), Vector2(1.1, 0.08), Vector2(0.6, 0.06), true), red)
	_prop = _mi(CylinderMesh.new(), MeshKit.material(Color(0.2, 0.2, 0.2, 0.35), 0.5))
	(_prop.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pc := _prop.mesh as CylinderMesh
	pc.top_radius = 0.95
	pc.bottom_radius = 0.95
	pc.height = 0.02
	_prop.rotation = Vector3(PI / 2, 0, 0)
	_prop.position = Vector3(0, 0, -3.5)


func _mi(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	add_child(mi)
	return mi
