class_name Launch
extends RefCounted
## Start eines Seglers: Windenstart oder F-Schlepp.
## Das Seil ist eine Feder zwischen Haken und Winde bzw. Schleppflugzeug und wirkt als
## äußere Kraft im Flugmodell (FlightModel.ext_force). Der Segler wird also ganz normal
## geflogen: vom Spieler, oder vom Startpiloten (KI und Startassistent) über den Autopiloten.
##
## Winde: Der Windenfahrer regelt die Seileinzugsgeschwindigkeit so, dass der Segler
## etwa mit Steiggeschwindigkeit fliegt. Zu steiles Ziehen erhöht die Seilkraft, bis die
## Sollbruchstelle reißt. Über der Winde klinkt die Schwerpunktkupplung von selbst aus.
## Schlepp: Das Seil (45 m) hängt am Schleppflugzeug und zieht an beiden; der Schlepper
## wird deshalb in jedem Teilschritt mitgerechnet (TowPlane.advance). zu hoch, zu weit seitlich oder zu
## starker Ruck, dann klinkt der Schlepppilot aus oder die Sollbruchstelle reißt.

enum Kind { WINCH, TOW }
enum Phase { WAIT, READY, ACTIVE, DONE }

const WINCH_V_REF := 29.0       ## m/s Steigfluggeschwindigkeit, auf die der Windenfahrer regelt
const WINCH_V_MAX := 34.0       ## m/s größte Seileinzugsgeschwindigkeit
const WINCH_K := 3.0            ## Seildehnung: Federweg (m) je Gewichtskraft
const WEAK_LINK_WINCH := 1.6    ## Sollbruchstelle in Vielfachen der Gewichtskraft
const WINCH_MAX_PULL := 1.25    ## größte Zugkraft der Winde in Vielfachen der Gewichtskraft
const WINCH_BOOST_PULL := 1.45  ## mehr Zug, wenn der Segler zu langsam wird (unter der Sollbruchstelle)
const TOW_ROPE := 45.0          ## m
const TOW_SLACK := 3.0          ## m loses Seil vor dem Anrollen
const TOW_K := 3.5              ## m Dehnung je Gewichtskraft (Kunststoffseil)
const WEAK_LINK_TOW := 1.4
const AUTO_RELEASE_ELEV := deg_to_rad(72.0)   ## Seilwinkel, bei dem die Winde ausklinkt

var kind := Kind.WINCH
var phase := Phase.WAIT
var glider: Glider
var start_t := 0.0              ## Startzeit (Uhr der Startleitung)
var lane_pos := Vector3.ZERO    ## Startpunkt am Boden
var dir := Vector2.UP           ## Startrichtung
var winch_pos := Vector3.ZERO
var tug: TowPlane = null
var auto := false               ## Startpilot fliegt (KI, Startassistent)
var assist := false             ## Spieler mit Startassistent (gibt ab, sobald er selbst steuert)
var rope_len := 0.0
var winch_speed := 0.0
var tension := 0.0              ## aktuelle Seilkraft (N)
var weak_link := 0.0            ## Sollbruchstelle (N)
var result := ""
var message_cb: Callable        ## func(text: String, g: Glider)
var release_key := "O"          ## für die Meldung (Tastenbelegung kennt nur das Spiel)
var ap: Autopilot
var tow_speed := TowPlane.AIRSPEED   ## Schleppgeschwindigkeit für diesen Segler (m/s)

var _over_t := 0.0
var _pitch_cmd := 0.0
var _airborne := false
var _ready_t := 0.0
var _release_wait := 0.0
var _air_t := 0.0
var _tug_vy := 0.0
var _vs_int := 0.0
var _guard_said := false
var _guard_lim := 1.0


func _init(g: Glider, k: int) -> void:
	glider = g
	kind = k


func active() -> bool:
	return phase == Phase.READY or phase == Phase.ACTIVE


func kind_name() -> String:
	return "Windenstart" if kind == Kind.WINCH else "F-Schlepp"


## Segler an den Startpunkt stellen, Seil einhängen
func prepare() -> void:
	var f := glider.flight
	var hdg := atan2(dir.x, -dir.y)
	f.place_on_ground(lane_pos, hdg)
	f.cmd_airbrake = 0.0
	f.dumping = false
	glider.recorder.reset(f.position)
	weak_link = (WEAK_LINK_WINCH if kind == Kind.WINCH else WEAK_LINK_TOW) * f.params.weight()
	winch_speed = 0.0
	tension = 0.0
	_airborne = false
	_tug_vy = 0.0
	_vs_int = 0.0
	_air_t = 0.0
	_guard_said = false
	_guard_lim = 1.0
	_over_t = 0.0
	_release_wait = 0.0
	result = ""
	ap = glider.ai.ap if glider.ai else Autopilot.new(f)
	ap.reset_integrators()
	if kind == Kind.WINCH:
		rope_len = Vector2(winch_pos.x - lane_pos.x, winch_pos.z - lane_pos.z).length()
	else:
		rope_len = TOW_ROPE
		# Schleppgeschwindigkeit nach dem Segler: gut das 1,7-fache der Mindestfahrt
		# (Clubklasse um 120 km/h, Rennklasse mit Wasser um 135 km/h)
		var fl := float(f.params.neutral_flap) if f.params.has_flaps else 0.0
		var vs := Polar.new(f.params).stall_speed(roundi(fl))
		tow_speed = clampf(vs * 1.7, 33.0, 38.0)
		# Checkliste: Trimmung auf Schleppgeschwindigkeit, Klappen neutral
		if f.params.has_flaps:
			f.cmd_flap = f.params.neutral_flap
			f.flap_pos = float(f.params.neutral_flap)
		f.elevator_trim = f.trim_for_ias(tow_speed, fl)
	phase = Phase.READY
	_ready_t = 0.0


## Seilkraft auf den Segler (Welt). Wird vor jedem Physikschritt aufgerufen.
func force(dt: float) -> Vector3:
	var f := glider.flight
	if phase != Phase.ACTIVE:
		return Vector3.ZERO
	if kind == Kind.TOW:
		if tug == null:
			return Vector3.ZERO
		tug.advance(dt)
	var hook := f.position + (f.forward() * 2.0 if kind == Kind.TOW else Vector3.ZERO)
	var anchor := winch_pos if kind == Kind.WINCH else tug.hook()
	var to := anchor - hook
	var d := to.length()
	var m := f.params.mass
	if kind == Kind.WINCH:
		# Windenfahrer: Seil schneller einziehen, wenn der Segler zu langsam ist; über
		# der Winde (steiler Seilwinkel) Gas wegnehmen
		var elev := _elevation()
		var want := clampf((WINCH_V_REF - f.ias) * 1.2, -5.0, 6.0)
		if elev > deg_to_rad(60.0):
			want = -4.0
		# Zugkraft der Winde ist begrenzt: bei zu hoher Seilkraft gibt sie nach. Wird der
		# Segler langsam, gibt der Windenfahrer mehr Gas (bis knapp unter die Sollbruchstelle)
		var pull_max := WINCH_MAX_PULL
		if f.ias < WINCH_V_REF - 2.0 and elev < deg_to_rad(60.0):
			pull_max = lerpf(WINCH_MAX_PULL, WINCH_BOOST_PULL, clampf((WINCH_V_REF - 2.0 - f.ias) / 6.0, 0.0, 1.0))
		# gefühlvoll: je weiter über der Grenze, desto mehr Gas weg (kein Ruck, der das Seil schlaff macht)
		var over := tension / f.params.weight() - pull_max
		if over > -0.1:
			want = minf(want, -clampf((over + 0.1) * 40.0, 0.0, 8.0))
		winch_speed = clampf(winch_speed + want * dt, 0.0, WINCH_V_MAX)
		rope_len = maxf(rope_len - winch_speed * dt, 5.0)
	var k := f.params.weight() / (WINCH_K if kind == Kind.WINCH else TOW_K)
	var stretch := d - rope_len
	# Dehnungsgeschwindigkeit aus den Geschwindigkeiten, nicht aus Positionsunterschieden:
	# die sind auf der großen Karte auf Millimeter gerundet und ließen das Seil zittern
	var v_anchor := Vector3.ZERO if kind == Kind.WINCH else tug.vel
	var rate := (v_anchor - f.velocity).dot(to / maxf(d, 0.1))
	if kind == Kind.WINCH:
		rate += winch_speed
	if stretch <= 0.0:
		tension = 0.0
		if kind == Kind.TOW:
			tug.rope = Vector3.ZERO
		if kind == Kind.WINCH:
			rope_len = d   # Winde holt das lose Seil ein
		return Vector3.ZERO
	var c := 2.0 * 0.6 * sqrt(k * m)
	tension = maxf(k * stretch + c * rate, 0.0)
	var pull := to / maxf(d, 0.1) * tension
	if kind == Kind.TOW:
		tug.rope = -pull
	return pull


## Startpilot: KI oder Startassistent fliegt mit den normalen Rudern
func pilot(dt: float) -> void:
	var f := glider.flight
	if phase == Phase.READY:
		f.cmd_aileron = 0.0
		f.cmd_rudder = 0.0
		f.cmd_airbrake = 0.0
		return
	ap.target_airbrake = 0.0
	ap.target_flap = f.params.neutral_flap if f.params.has_flaps else -1
	if kind == Kind.WINCH:
		ap.target_vs = NAN
		var elev := _elevation()
		var want := 0.04
		if not f.on_ground:
			# erst flach weg vom Boden, dann zügig in den Steigflug, oben wieder flacher
			# nach dem Abheben kurz flach, dann zügig in den Steigflug (nach Zeit, nicht nach
			# Höhe: sonst bleibt der Segler bei wenig Steigen knapp über dem Boden hängen)
			_air_t += dt
			want = lerpf(0.08, deg_to_rad(38.0), clampf((_air_t - 1.5) / 5.0, 0.0, 1.0))
			if f.agl < 3.0:
				want = minf(want, 0.15)
			# je steiler das Seil, desto flacher fliegen (sonst steigt die Seilkraft)
			want *= 1.0 - 0.85 * clampf((elev - deg_to_rad(15.0)) / deg_to_rad(50.0), 0.0, 1.0)
			# Seilkraft spürbar hoch: etwas nachlassen
			want -= clampf((tension / weak_link - 0.7) * 1.5, 0.0, 0.3)
			if f.ias < 22.0:
				want = minf(want, 0.15)   # zu langsam: nachlassen statt weiter ziehen
		elif f.ias > 15.0:
			want = 0.16   # Fahrt da: Nase hoch, abheben
		_pitch_cmd = move_toward(_pitch_cmd, want, 0.25 * dt)
		ap.target_pitch = _pitch_cmd
		var to := Vector2(winch_pos.x - f.position.x, winch_pos.z - f.position.z)
		ap.target_bank = 0.0 if f.agl < 8.0 else ap.bank_for_heading(rad_to_deg(atan2(to.x, -to.y)), 10.0)
	else:
		var hk := tug.hook()
		if f.on_ground:
			# Knüppel leicht nachlassen, bis der Segler auf dem Hauptrad balanciert, dann mit
			# zunehmender Fahrt in die Abhebelage kommen lassen (kein Hochreißen)
			ap.target_vs = NAN
			_pitch_cmd = lerpf(deg_to_rad(2.0), deg_to_rad(8.0), smoothstep(13.0, 23.0, f.ias))
			ap.target_pitch = _pitch_cmd
			ap.target_bank = 0.0
		else:
			# etwas über dem Schlepper (Hochschlepp), am Boden knapp über der Bahn
			var gh := glider.flight.position.y - f.agl
			var want_y := maxf(hk.y + 2.5, gh + 3.0)
			if tug.on_ground:
				want_y = gh + 1.8   # knapp über der Bahn bleiben, bis auch der Schlepper fliegt
			# Steigen des Schleppers mit etwas Verzug übernehmen: fliegt er in einen Bart,
			# steigt er zuerst, eine Seillänge später trägt dieselbe Luft auch den Segler
			_tug_vy = lerpf(_tug_vy, tug.vy, 1.0 - exp(-dt / 0.5))
			var vs := clampf(_tug_vy + 0.40 * (want_y - f.position.y), -4.0, 8.0)
			if f.agl < 6.0:
				vs = clampf(vs, -0.6, maxf(_tug_vy, 0.0) + 0.6)   # bodennah nur sanft korrigieren
			# Lage statt Steigrate halten (wie ein Pilot am Horizont): Anstellwinkel für das
			# Gewicht plus Bahnwinkel, dazu etwas Rückführung aus dem tatsächlichen Steigen
			var q := 0.5 * f.density * maxf(f.tas, 18.0) * maxf(f.tas, 18.0)
			var a_need := f.params.alpha_for_cl(minf(f.params.weight() / (q * f.params.wing_area), 1.3), f.flap_pos, f.airbrake)
			# steigt oder sinkt die Luft anhaltend, gleicht der Pilot das nach und nach aus
			if f.agl > 6.0:
				_vs_int = clampf(_vs_int + 0.5 * (vs - f.velocity.y) * dt, -5.0, 5.0)
			var want := a_need + (vs + 1.0 * (vs - f.velocity.y) + _vs_int) / maxf(f.tas, 18.0)
			_pitch_cmd = move_toward(_pitch_cmd, clampf(want, -0.10, 0.26), 0.25 * dt)
			ap.target_vs = NAN
			ap.target_pitch = _pitch_cmd
			var aim := hk + tug.flat_forward() * 25.0
			var to := Vector2(aim.x - f.position.x, aim.z - f.position.z)
			var err := wrapf(atan2(to.x, -to.y) - deg_to_rad(f.track_deg()), -PI, PI)
			ap.target_bank = clampf(tug.bank + err * 1.4, -0.55, 0.55) if f.agl > 5.0 else 0.0
			var d := (hk - f.position).length()
			ap.target_airbrake = clampf((rope_len - 3.0 - d) / 8.0, 0.0, 0.7)
	ap.update(dt)
	if f.on_ground:
		f.cmd_rudder = clampf(f.cmd_rudder, -0.3, 0.3)


## Spieler steuert selbst, Startassistent ist an: kurz vor dem Abriss lässt er den
## Knüppel etwas nach (wie ein Fluglehrer hinten), sonst greift er nicht ein.
func guard(_dt: float) -> void:
	var f := glider.flight
	if phase != Phase.ACTIVE or f.on_ground or kind != Kind.WINCH:
		return
	# Grenze für das Ziehen: der Höhenruderausschlag, der im eingeschwungenen Flug knapp
	# unter den Beginn des Schüttelns führt (fest gerechnet, kein Regelkreis, der pendeln kann)
	var p := f.params
	var a_lim := p.alpha_for_cl(p.clmax_at(f.flap_pos, f.airbrake), f.flap_pos, f.airbrake) - deg_to_rad(2.0)
	_guard_lim = p.elevator_for_alpha(a_lim, f.flap_pos) - f.elevator_trim
	var excess := f.alpha - a_lim
	if f.cmd_elevator > _guard_lim:
		f.cmd_elevator = _guard_lim
		if not _guard_said and excess > 0.0:
			_guard_said = true
			_say("Startassistent: nachgelassen, sonst reißt die Strömung ab (nicht zu steil ziehen)")


## Nach dem Physikschritt: Seilriss, automatisches Ausklinken, Ende des Starts
func check(dt: float) -> void:
	var f := glider.flight
	if phase == Phase.READY:
		_ready_t += dt
		return
	if phase != Phase.ACTIVE:
		return
	if f.crashed:
		_end("Bruch")
		return
	if not f.on_ground and f.agl > 3.0:
		_airborne = true
	# Sollbruchstelle: kurze Spitzen hält sie aus
	if tension > weak_link:
		_over_t += dt
		if _over_t > 0.12:
			_end("Sollbruchstelle gerissen%s" % (" (zu steil gezogen)" if kind == Kind.WINCH else ""), true)
			return
	else:
		_over_t = 0.0
	if kind == Kind.WINCH:
		if _elevation() > AUTO_RELEASE_ELEV:
			_end("Seil über der Winde ausgeklinkt, %d m über Grund" % roundi(f.agl))
			return
		if _airborne and f.agl < 2.0 and winch_speed < 1.0:
			_end("Start abgebrochen")
			return
	else:
		var hk := tug.hook()
		var rel := f.position - hk
		var flat := Vector2(rel.x, rel.z)
		var back := Vector2(-tug.flat_forward().x, -tug.flat_forward().z)
		# zu hoch über dem Schlepper: beim Startlauf reißt das sonst dessen Heck hoch
		if rel.y > (10.0 if tug.on_ground else 18.0) and flat.length() < 60.0:
			_end("Schlepppilot hat ausgeklinkt: Segler zu hoch, das Schleppflugzeug wurde nach unten gezogen", true)
			return
		if flat.length() > 15.0 and absf(back.angle_to(flat)) > deg_to_rad(65.0):
			_end("Schlepppilot hat ausgeklinkt: Segler zu weit seitlich", true)
			return
		if tug.at_release:
			_release_wait += dt
			if glider.ai != null and _release_wait > 2.0:
				release()
				return
			if _release_wait > 1.0 and _release_wait < 1.0 + dt * 1.5:
				tug.wag()
				_say("Schlepphöhe erreicht: ausklinken (Taste %s)" % release_key)
			if _release_wait > 45.0:
				_end("Schlepppilot hat ausgeklinkt (Schlepphöhe erreicht)")
				return


## Startunterbrechung (Flugschule): Seil reißt bzw. Winde fällt aus
func fail(reason: String) -> void:
	if phase != Phase.ACTIVE:
		return
	_end(reason, true)


## Ausklinken durch den Segelflugzeugführer
func release() -> void:
	if phase != Phase.ACTIVE:
		return
	var f := glider.flight
	_end("Ausgeklinkt in %d m über Grund" % roundi(f.agl))


func _end(reason: String, failure: bool = false) -> void:
	phase = Phase.DONE
	result = reason
	tension = 0.0
	glider.flight.ext_force = Vector3.ZERO
	glider.flight.ext_force_fn = Callable()
	if ap:
		ap.target_pitch = NAN
		ap.target_vs = NAN
		ap.target_airbrake = 0.0
		ap.reset_integrators()
	if tug:
		tug.release()
	_say(("%s: %s" % [kind_name(), reason]) if failure else reason)


func _say(text: String) -> void:
	if message_cb.is_valid():
		message_cb.call(text, glider)


## Seilwinkel über dem Horizont (Winde)
func _elevation() -> float:
	var f := glider.flight
	var dx := Vector2(f.position.x - winch_pos.x, f.position.z - winch_pos.z).length()
	return atan2(f.position.y - winch_pos.y, maxf(dx, 0.1))
