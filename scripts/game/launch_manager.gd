class_name LaunchManager
extends Node3D
## Startleitung am Heimatflugplatz: Startaufstellung, Reihenfolge, Winde bzw. Schleppflugzeuge.
## Wie in echt wird nacheinander gestartet: eine Startstelle, die Segler stehen
## daneben aufgereiht und rollen der Reihe nach vor (Winde: nächstes Seil, Schlepp:
## nächster Schlepper). Die Aufgabe beginnt erst mit dem Überfliegen der Startlinie,
## das Startfenster öffnet, wenn alle oben sind. Wer vor dem Abflug wieder am Platz
## landet, kann neu starten.
## Im Mehrspieler rechnet jeder nur die Starts seiner eigenen Flugzeuge; die Aufstellung
## ist überall gleich, weil sie nur von der Reihenfolge abhängt.

signal message(text: String, glider: Glider)

const LANE_GAP := 32.0           ## m zwischen zwei Startbahnen
const MAX_LANES := 1             ## Startstellen nebeneinander (1 = streng nacheinander)
const WINCH_INTERVAL := 60.0     ## s zwischen zwei Windenstarts (Seil ausziehen, einhängen)
const TOW_INTERVAL := 40.0       ## s zwischen zwei Schleppstarts (Schlepper wechseln sich ab)
var lanes: Array[float] = []     ## seitlicher Versatz je Bahn
const READY_LEAD := 8.0          ## s vor dem Start an die Startstelle rollen
const FIRST := 10.0              ## s bis zur ersten Welle

var kind := ""                   ## "winch", "tow" oder "" (kein Start am Boden)
var clock := 0.0
var launches := {}               ## Glider -> Launch
var terrain: Terrain
var weather: Weather
var center := Vector2.ZERO
var dir := Vector2.UP            ## Startrichtung (gegen den Wind)
var ground_y := 0.0
var tow_target := Vector2.ZERO
var release_alt := 900.0
var interval := 25.0
var assist := true
var release_key := "O"
var _queue: Array = []           ## [Startzeit, Glider, Bahn]
var _lane_free := PackedFloat32Array()
var _tugs: Array[TowPlane] = []
var _ghosts := {}                ## Glider -> TowPlane (nur Darstellung, für fremde Flugzeuge)
var _cables: MeshInstance3D
var _cable_mesh: ImmediateMesh
var _winch_nodes: Array[Node3D] = []
var _last_t := 0.0
var _tow_n := 0                  ## Zahl der Schleppstarts (verteilt die Schleppziele)


func _ready() -> void:
	_cable_mesh = ImmediateMesh.new()
	_cables = MeshInstance3D.new()
	_cables.mesh = _cable_mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.15, 0.15, 0.15)
	_cables.material_override = m
	_cables.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cables)


func active() -> bool:
	return kind != ""


## Startleitung einrichten. order: alle Flugzeuge in Startreihenfolge (überall gleich).
func setup(k: String, order: Array, t: Terrain, w: Weather, home: Dictionary, target: Vector2, release_agl: float, with_assist: bool) -> void:
	clear()
	kind = k
	if kind == "":
		return
	terrain = t
	weather = w
	assist = with_assist
	center = Vector2(home.pos.x, home.pos.z)
	ground_y = float(home.pos.y)
	var h := deg_to_rad(float(home.heading))
	dir = Vector2(sin(h), -cos(h))
	if dir.dot(w.wind_2d(ground_y + 100.0)) > 0.0:
		dir = -dir                   # gegen den Wind starten
	tow_target = target
	# über hohem Gelände (Hangflugstrecke) entsprechend höher ausklinken
	release_alt = maxf(ground_y + release_agl, terrain.height_at(target.x, target.y) + 450.0)
	interval = WINCH_INTERVAL if kind == "winch" else TOW_INTERVAL
	_tow_n = 0
	clock = 0.0
	var n := clampi(order.size(), 1, MAX_LANES)
	lanes.clear()
	for ln in n:
		lanes.append((float(ln) - float(n - 1) * 0.5) * LANE_GAP)
	_lane_free.resize(n)
	_lane_free.fill(0.0)
	if kind == "winch":
		_build_winch()
	for i in order.size():
		var g: Glider = order[i]
		var wave := i / n
		var lane := i % n
		_park(g, i)
		if g.remote:
			continue
		var tt := FIRST + wave * interval
		_lane_free[lane] = maxf(_lane_free[lane], tt + interval)
		_queue.append([tt, g, lane])
		_last_t = maxf(_last_t, tt)


func clear() -> void:
	for g in launches.keys():
		if is_instance_valid(g):
			g.launch = null
	launches.clear()
	_queue.clear()
	_lane_free.fill(0.0)
	for tg in _tugs:
		tg.queue_free()
	_tugs.clear()
	for g in _ghosts.keys():
		(_ghosts[g] as TowPlane).queue_free()
	_ghosts.clear()
	for n in _winch_nodes:
		n.queue_free()
	_winch_nodes.clear()
	if _cable_mesh:
		_cable_mesh.clear_surfaces()
	kind = ""
	_last_t = 0.0


## Läuft gerade ein Start oder wartet noch jemand darauf? (dann kein Spielstand)
func busy() -> bool:
	if not _queue.is_empty():
		return true
	for g in launches.keys():
		var l: Launch = launches[g]
		if is_instance_valid(g) and l != null and l.phase != Launch.Phase.DONE:
			return true
	return false


## Nach dem Laden eines Spielstands: Startleitung bleibt eingerichtet (neue Starts
## am Platz möglich), aber niemand hängt am Seil oder wartet.
func drop_pending(at_clock: float) -> void:
	for g in launches.keys():
		if is_instance_valid(g):
			g.launch = null
	launches.clear()
	_queue.clear()
	for tg in _tugs:
		tg.queue_free()
	_tugs.clear()
	for g in _ghosts.keys():
		(_ghosts[g] as TowPlane).queue_free()
	_ghosts.clear()
	if _cable_mesh:
		_cable_mesh.clear_surfaces()
	clock = at_clock
	_lane_free.fill(clock)


## Wann sind voraussichtlich alle oben (Startleitung-Uhr, s)?
func estimated_end() -> float:
	var dur := 70.0 if kind == "winch" else (release_alt - ground_y) / TowPlane.CLIMB_RATE + 80.0
	return _last_t + dur


func lane_point(lane: int) -> Vector3:
	var perp := Vector2(-dir.y, dir.x)
	var p := center - dir * 450.0 + perp * lanes[lane]
	return Vector3(p.x, terrain.height_at(p.x, p.y), p.y)


func winch_point(lane: int) -> Vector3:
	var perp := Vector2(-dir.y, dir.x)
	var p := center + dir * 700.0 + perp * lanes[lane] * 0.3
	return Vector3(p.x, terrain.height_at(p.x, p.y) + 1.0, p.y)


## Aufstellung neben der Startstelle: in Startreihenfolge nebeneinander, ab 8 in der zweiten Reihe
func _park(g: Glider, i: int) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var p := center - dir * (450.0 + 26.0 * float(i / 8)) + perp * (lanes[lanes.size() - 1] + 34.0 + 21.0 * float(i % 8))
	g.flight.place_on_ground(Vector3(p.x, 0.0, p.y), atan2(dir.x, -dir.y))
	g.recorder.reset(g.flight.position)
	g._landed_reported = true   # abgestellt ist nicht gelandet
	g.reset_physics_interpolation()
	g._sync()


## Neuer Start für einen Segler, der vor dem Abflug wieder am Platz steht
func request_relaunch(g: Glider) -> bool:
	if kind == "" or g.remote:
		return false
	var l: Launch = launches.get(g, null)
	if l != null and l.phase != Launch.Phase.DONE:
		return false
	for q in _queue:
		if q[1] == g:
			return false
	var best := 0
	for i in lanes.size():
		if _lane_free[i] < _lane_free[best]:
			best = i
	var tt := maxf(clock + READY_LEAD + 4.0, _lane_free[best])
	_lane_free[best] = tt + interval
	_queue.append([tt, g, best])
	return true


func waiting_time(g: Glider) -> float:
	for q in _queue:
		if q[1] == g:
			return float(q[0]) - clock
	return -1.0


func update(dt: float) -> void:
	if kind == "":
		return
	clock += dt
	# an die Startstelle rollen und starten
	var i := _queue.size() - 1
	while i >= 0:
		var q: Array = _queue[i]
		var g: Glider = q[1]
		if not is_instance_valid(g):
			_queue.remove_at(i)
		elif clock >= float(q[0]) - READY_LEAD:
			_queue.remove_at(i)
			_prepare(g, int(q[2]), float(q[0]))
		i -= 1
	for g in launches.keys():
		var l: Launch = launches[g]
		if l.phase == Launch.Phase.READY and clock >= l.start_t:
			_go(l)
	for tg in _tugs:
		if not tg.towing:   # am Seil rechnet Launch.force den Schlepper mit
			tg.step(dt)
	for k in range(_tugs.size() - 1, -1, -1):
		if _tugs[k].phase == TowPlane.Phase.GONE:
			_tugs[k].queue_free()
			_tugs.remove_at(k)


func _prepare(g: Glider, lane: int, tt: float) -> void:
	var l := Launch.new(g, Launch.Kind.WINCH if kind == "winch" else Launch.Kind.TOW)
	l.start_t = tt
	l.lane_pos = lane_point(lane)
	l.dir = dir
	l.winch_pos = winch_point(lane)
	l.auto = g.ai != null or assist
	l.assist = g.ai == null and assist
	l.release_key = release_key
	l.message_cb = func(text: String, gg: Glider) -> void: message.emit(text, gg)
	launches[g] = l
	g.launch = l
	if g.ai:
		g.ai.state = AIPilot.State.CRUISE
		g.ai.forced_land = false
		g.ai.ap.target_vs = NAN
		g.ai.ap.target_pitch = NAN
	l.prepare()
	if l.kind == Launch.Kind.TOW:
		_add_tug(l)
	g._landed_reported = false
	g.reset_physics_interpolation()
	g._sync()
	if g.ai == null:
		message.emit("%s: Startstelle, Start in %d s" % [l.kind_name(), roundi(tt - clock)], g)


func _go(l: Launch) -> void:
	if l.kind == Launch.Kind.TOW and l.tug:
		l.tug.go()
	l.phase = Launch.Phase.ACTIVE


## Schlepper vor den Segler stellen, das Seil liegt noch etwas lose im Gras
func _add_tug(l: Launch) -> void:
	var tg := TowPlane.new()
	add_child(tg)
	var p := l.lane_pos + Vector3(dir.x, 0.0, dir.y) * (Launch.TOW_ROPE - Launch.TOW_SLACK + TowPlane.HOOK_ARM + 2.0)
	var lane := 0
	for k in lanes.size():
		if lane_point(k).distance_to(l.lane_pos) < 2.0:
			lane = k
	# Schleppziele im Kreis um den Startraum verteilt, damit sich die Schlepper nicht ballen
	var ang := TAU * float(_tow_n) * 0.381966
	var tgt := tow_target + Vector2(cos(ang), sin(ang)) * (0.0 if _tow_n == 0 else 1400.0)
	tg.setup(terrain, weather, Vector3(p.x, terrain.height_at(p.x, p.z) + TowPlane.GEAR_H, p.z), atan2(dir.x, -dir.y), tgt, release_alt, 1.0 if (_tow_n + lane) % 2 == 0 else -1.0)
	_tow_n += 1
	tg.air = l.glider.flight.air_sampler   # dieselbe Luft wie der Segler
	tg.tow_speed = l.tow_speed
	_tugs.append(tg)
	l.tug = tg


# ------------------------------------------------------------------
# Darstellung: Seile, Winde, Schlepper fremder Spieler
# ------------------------------------------------------------------

func _process(_dt: float) -> void:
	if kind == "" or _cable_mesh == null:
		return
	_cable_mesh.clear_surfaces()
	var lines: Array = []
	for g in launches.keys():
		var l: Launch = launches[g]
		if not is_instance_valid(g) or l.phase != Launch.Phase.ACTIVE:
			continue
		if l.kind == Launch.Kind.WINCH:
			lines.append([l.winch_pos, g.flight.position, true])
		elif l.tug:
			lines.append([l.tug.hook(), g.flight.position + g.flight.forward() * 2.0, false])
	_update_ghosts(lines)
	if lines.is_empty():
		return
	_cable_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for ln in lines:
		var a: Vector3 = ln[0]
		var b: Vector3 = ln[1]
		var sag := a.distance_to(b) * (0.04 if ln[2] else 0.06)
		var prev := a
		for k in range(1, 13):
			var t := float(k) / 12.0
			var p := a.lerp(b, t) - Vector3(0.0, sag * 4.0 * t * (1.0 - t), 0.0)
			_cable_mesh.surface_add_vertex(prev)
			_cable_mesh.surface_add_vertex(p)
			prev = p
	_cable_mesh.surface_end()


## Fremde Flugzeuge im Start (Mehrspieler): Seil zur Winde bzw. ein Schlepper davor
func _update_ghosts(lines: Array) -> void:
	var seen := {}
	for g in get_tree().get_nodes_in_group("remote_gliders") if is_inside_tree() else []:
		var gl := g as Glider
		if gl == null or gl.net_launch == 0:
			continue
		var f := gl.flight
		if gl.net_launch == 1:
			var best := winch_point(0)
			for k in lanes.size():
				var w := winch_point(k)
				if Vector2(w.x - f.position.x, w.z - f.position.z).length() < Vector2(best.x - f.position.x, best.z - f.position.z).length():
					best = w
			lines.append([best, f.position, true])
		else:
			seen[gl] = true
			var tg: TowPlane = _ghosts.get(gl, null)
			if tg == null:
				tg = TowPlane.new()
				add_child(tg)
				tg.setup(terrain, weather, f.position, 0.0, Vector2.ZERO, 0.0, 1.0)
				_ghosts[gl] = tg
			var v := f.velocity
			var hdg := atan2(v.x, -v.z) if Vector2(v.x, v.z).length() > 1.0 else deg_to_rad(f.heading_deg())
			tg.heading = hdg
			tg.speed = maxf(Vector2(v.x, v.z).length(), 1.0)
			tg.vy = v.y
			tg.vel = v
			tg.throttle = 1.0
			tg.on_ground = f.on_ground
			tg.theta = 0.03 if f.on_ground else atan2(v.y, tg.speed) + 0.05
			tg.bank = f.bank()
			tg.phase = TowPlane.Phase.CLIMB if not f.on_ground else TowPlane.Phase.ROLL
			tg.pos = f.position + tg.flat_forward() * (Launch.TOW_ROPE + 4.6) + Vector3(0.0, -2.0 if not f.on_ground else 0.75, 0.0)
			tg._sync()
			lines.append([tg.hook(), f.position + f.forward() * 2.0, false])
	for gl in _ghosts.keys():
		if not seen.has(gl):
			(_ghosts[gl] as TowPlane).queue_free()
			_ghosts.erase(gl)


func _build_winch() -> void:
	var mat := MeshKit.material(Color(0.25, 0.4, 0.2), 0.6)
	var c := winch_point(0).lerp(winch_point(lanes.size() - 1), 0.5)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.0, 2.6, 7.0)
	body.mesh = bm
	body.material_override = mat
	add_child(body)
	body.transform = Transform3D(Basis(Vector3.UP, -atan2(dir.x, -dir.y)), c + Vector3(0.0, 0.3, 0.0))
	_winch_nodes.append(body)
