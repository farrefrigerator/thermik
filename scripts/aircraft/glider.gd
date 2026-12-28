class_name Glider
extends Node3D
## Ein Segelflugzeug in der Welt: Flugmodell + Pilot (Spieler oder KI) + Darstellung.
## Die Physik läuft in _physics_process mit festem Zeitschritt (120 Hz).

signal crashed(glider: Glider, reason: String)
signal landed(glider: Glider)

var flight: FlightModel
var visual: GliderVisual
var ai: AIPilot
var player: PlayerController
var recorder := FlightRecorder.new()
var pilot_name := "Du"
var is_player := false
var accent := Color.RED
var label: Label3D
var progress: Dictionary = {}       ## vom Rennleiter verwaltet
var _landed_reported := false
var _turn_rate := 0.0


var test_autopilot: Autopilot = null
var test_hook: Callable                 ## nur für automatische Tests: steuert nach dem Spieler

# Mehrspieler
const NET_DELAY := 0.12             ## Darstellung so weit hinter dem letzten Zustand (Puffer gegen Ruckeln)
var net_id := ""                    ## eindeutige Kennung im Spiel (p<Peer> Mensch, n<Nr> KI)
var remote := false                 ## Zustand kommt übers Netz, hier wird nichts gerechnet
var left_game := false              ## Spieler hat das Spiel verlassen
var net_status := ""                ## KI-Zustand vom Host (für das Namensschild)
var net_launch := 0                 ## fremdes Flugzeug im Start: 1 Winde, 2 Schlepp
var launch: Launch = null           ## Start am Boden (Winde, Schlepp), null = frei
var flarm := {"level": 0}           ## stärkste FLARM-Warnung (vom Spiel gesetzt)
var traffic := {}                   ## nächster Verkehr ohne Warnung {bearing, dv, dist}
var _net_buf: Array = []            ## Zustände [Zeit beim Absender, Position, Lage, Geschwindigkeit, Werte, Flags]
var _net_offset := INF              ## eigene Uhr minus Absenderuhr (kleinster gesehener Wert)

func setup(params: GliderParams, field: ThermalField, terrain: Terrain, player_controlled: bool,
		name_str: String, color: Color, personality: Dictionary = {}, seed_val: int = 0) -> void:
	pilot_name = name_str
	is_player = player_controlled
	accent = color
	# eigene Parameter je Flugzeug (Wasserballast ändert die Masse)
	params = GliderParams.by_id(params.id)
	flight = FlightModel.new(params)
	flight.air_sampler = field.air_velocity
	field.track(flight)
	flight.ground_sampler = terrain.height_at
	flight.crashed_signal.connect(func(r: String) -> void: crashed.emit(self, r))
	visual = GliderVisual.new()
	add_child(visual)
	visual.build(params, color)
	if is_player:
		player = PlayerController.new(flight)
	else:
		ai = AIPilot.new(flight, personality, field, terrain, seed_val)
		flight.tip_interval = 0.1   # KI: Flügelspitzen seltener abtasten (Rechenzeit)
	label = Label3D.new()
	label.text = name_str
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 26
	label.outline_size = 8
	label.modulate = color.lightened(0.35)
	label.no_depth_test = true
	label.position = Vector3(0, 2.2, 0)
	label.visible = not is_player
	add_child(label)


## Nur Darstellung (Wiederholung, Geist): kein Pilot, keine Physik, dem Thermikfeld unbekannt
var puppet := false

func setup_puppet(params: GliderParams, ground: Callable, name_str: String, color: Color) -> void:
	puppet = true
	remote = true
	pilot_name = name_str
	accent = color
	params = GliderParams.by_id(params.id)
	flight = FlightModel.new(params)
	flight.ground_sampler = ground
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visual = GliderVisual.new()
	add_child(visual)
	visual.build(params, color)
	label = Label3D.new()
	label.text = name_str
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 26
	label.outline_size = 8
	label.modulate = color.lightened(0.35)
	label.no_depth_test = true
	label.position = Vector3(0, 2.2, 0)
	add_child(label)


## Halbdurchsichtig, ohne Schatten
func make_ghost() -> void:
	for n in visual.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).transparency = 0.6
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func place(pos: Vector3, heading_rad: float, ias: float) -> void:
	flight.reset(pos, heading_rad, ias)
	recorder.reset(pos)
	_landed_reported = false
	if player:
		player.reset()
	if ai:
		ai.state = AIPilot.State.CRUISE
		ai.forced_land = false
		ai.ap.reset_integrators()
	_sync()
	reset_physics_interpolation()


## Mehrspieler: Flugzeug wird nur noch dargestellt (anderer Spieler oder KI des Hosts)
func make_remote() -> void:
	remote = true
	ai = null
	player = null
	is_player = false
	add_to_group("remote_gliders")
	if label:
		label.visible = true


## Mehrspieler: neuen Zustand vom Netz einsortieren. t ist die Uhr des Absenders (s).
func push_net_state(t: float, pos: Vector3, rot: Quaternion, vel: Vector3, vals: PackedFloat32Array, flags: int) -> void:
	var now := Time.get_ticks_usec() / 1e6
	var off := now - t
	# Uhrenabgleich: kleinster Abstand = schnellstes Paket. Langsam nachgeben, falls die Uhren driften.
	_net_offset = off if off < _net_offset else _net_offset + 0.0005
	if not _net_buf.is_empty() and t <= float(_net_buf[_net_buf.size() - 1][0]):
		return
	_net_buf.append([t, pos, rot, vel, vals, flags])
	if _net_buf.size() > 40:
		_net_buf.remove_at(0)
	if _net_buf.size() == 1:
		_apply_net_sample(_net_buf[0], _net_buf[0], 0.0, 0.0)


func _net_apply() -> void:
	if _net_buf.is_empty():
		return
	var rt := Time.get_ticks_usec() / 1e6 - _net_offset - NET_DELAY
	var last: Array = _net_buf[_net_buf.size() - 1]
	if rt >= float(last[0]):
		# Kein neuerer Zustand da: kurz mit der Geschwindigkeit weiterschieben
		_apply_net_sample(last, last, 0.0, minf(rt - float(last[0]), 0.5))
		return
	var i := _net_buf.size() - 1
	while i > 0 and float(_net_buf[i - 1][0]) > rt:
		i -= 1
	if i == 0:
		_apply_net_sample(_net_buf[0], _net_buf[0], 0.0, 0.0)
		return
	var a: Array = _net_buf[i - 1]
	var b: Array = _net_buf[i]
	var f := clampf((rt - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4), 0.0, 1.0)
	_apply_net_sample(a, b, f, 0.0)


func _apply_net_sample(a: Array, b: Array, f: float, extra: float) -> void:
	var fm := flight
	var flags: int = b[5]
	var still := (flags & 4) != 0 or (flags & 1) != 0
	fm.position = (a[1] as Vector3).lerp(b[1], f) + ((b[3] as Vector3) * extra if not still else Vector3.ZERO)
	fm.basis = Basis((a[2] as Quaternion).slerp(b[2], f))
	fm.velocity = (a[3] as Vector3).lerp(b[3], f)
	var va: PackedFloat32Array = a[4]
	var vb: PackedFloat32Array = b[4]
	fm.ias = lerpf(va[0], vb[0], f)
	fm.te_vario = lerpf(va[1], vb[1], f)
	fm.airbrake = vb[2]
	fm.flap_pos = vb[3]
	fm.elevator = vb[4]
	fm.aileron = vb[5]
	fm.rudder = vb[6]
	fm.tas = lerpf(va[7], vb[7], f)
	fm.crashed = (flags & 1) != 0
	fm.on_ground = (flags & 2) != 0
	fm.stopped = (flags & 4) != 0
	fm.gear_pos = 1.0 if (flags & 8) != 0 else 0.0
	net_launch = (flags >> 4) & 3
	var mdt := get_physics_process_delta_time()
	fm.motor_pos = move_toward(fm.motor_pos, 1.0 if (flags & 64) != 0 else 0.0, mdt / FlightModel.MOTOR_TIME)
	fm.motor_rpm = move_toward(fm.motor_rpm, 1.0 if (flags & 128) != 0 else 0.0, mdt * 0.5)
	fm.air_velocity = Vector3.ZERO


## Mehrspieler: eigener Zustand zum Versenden (Werte wie in _apply_net_sample)
func net_values() -> PackedFloat32Array:
	var fm := flight
	return PackedFloat32Array([fm.ias, fm.te_vario, fm.airbrake, fm.flap_pos, fm.elevator, fm.aileron, fm.rudder, fm.tas])


func net_flags() -> int:
	var fm := flight
	var ln := 0
	if launch and launch.phase == Launch.Phase.ACTIVE:
		ln = 1 if launch.kind == Launch.Kind.WINCH else 2
	return (1 if fm.crashed else 0) | (2 if fm.on_ground else 0) | (4 if fm.stopped else 0) \
		| (8 if fm.gear_pos > 0.5 else 0) | (ln << 4) \
		| (64 if fm.motor_on or fm.motor_rpm > 0.0 else 0) | (128 if fm.motor_rpm > 0.15 else 0)


func _physics_process(dt: float) -> void:
	if flight == null or puppet:
		return
	if remote:
		var ph := flight.heading_deg()
		_net_apply()
		_turn_rate = lerpf(_turn_rate, wrapf(flight.heading_deg() - ph, -180.0, 180.0) / dt, clampf(dt * 0.5, 0.0, 1.0))
		if not left_game:
			recorder.update(dt, flight, is_circling())
		_sync()
		return
	var lau: Launch = launch if launch != null and launch.phase != Launch.Phase.DONE else null
	if lau and lau.phase == Launch.Phase.WAIT:
		_sync()
		return
	if player:
		player.update(dt)
		if test_autopilot:
			test_autopilot.update(dt)   # nur für automatische Tests (--circle)
		if test_hook.is_valid():
			test_hook.call(dt)
		if lau and lau.assist and lau.auto and lau.phase == Launch.Phase.ACTIVE \
				and (player.stick.length() > 0.12 or absf(player.pedal) > 0.2):
			lau.auto = false   # Spieler steuert selbst: Startassistent gibt ab
		if lau and lau.assist and not lau.auto:
			lau.guard(dt)      # steuert selbst: Assistent lässt nur vor dem Abriss etwas nach
	elif ai and lau == null:
		ai.update(dt)
	if lau and lau.auto:
		lau.pilot(dt)
	# Seilkraft in jedem Teilschritt des Flugmodells (stabil auch im Zeitraffer)
	flight.ext_force = Vector3.ZERO
	flight.ext_force_fn = lau.force if lau and lau.phase == Launch.Phase.ACTIVE else Callable()
	var prev_hdg := flight.heading_deg()
	flight.step(dt)
	if lau:
		lau.check(dt)
	_turn_rate = lerpf(_turn_rate, wrapf(flight.heading_deg() - prev_hdg, -180.0, 180.0) / dt, clampf(dt * 0.5, 0.0, 1.0))
	recorder.update(dt, flight, is_circling())
	_sync()
	if _landed_reported and not flight.on_ground and flight.agl > 30.0:
		_landed_reported = false       # aus eigener Kraft wieder gestartet
	if flight.on_ground and flight.stopped and not _landed_reported and lau == null:
		_landed_reported = true
		landed.emit(self)


func _sync() -> void:
	transform = Transform3D(flight.basis, flight.position)


func _process(_dt: float) -> void:
	if visual:
		visual.animate(flight)
	if label and label.visible and label_short:
		label.text = pilot_name.get_slice(" (", 0)
	elif label and label.visible and launch and launch.phase != Launch.Phase.DONE:
		label.text = "%s\n%s" % [pilot_name, launch_status()]
	elif label and label.visible and ai:
		var waits := flight.on_ground and flight.stopped and recorder.distance < 50.0
		label.text = "%s\n%s" % [pilot_name, "wartet auf den Start" if waits else ai.status]
	elif label and label.visible and net_status != "":
		label.text = "%s\n%s" % [pilot_name, net_status]


var label_short := false            ## weit weg: nur der Name, ohne Zustand


## Breite des Namensschilds in Zeichen (für das Entzerren)
func label_width() -> int:
	return pilot_name.get_slice(" (", 0).length() if label_short else pilot_name.length()


func launch_status() -> String:
	match launch.phase:
		Launch.Phase.WAIT:
			return "wartet auf den Start"
		Launch.Phase.READY:
			return "an der Startstelle"
	return "im Schlepp" if launch.kind == Launch.Kind.TOW else "Windenstart"


## Kurvenrate (Grad/s, + = rechts), für FLARM
func turn_rate() -> float:
	return _turn_rate


## Kreist das Flugzeug gerade? (für Pulkerkennung der KI und Bartaufzeichnung)
func is_circling() -> bool:
	if ai:
		return ai.is_circling()
	return absf(_turn_rate) > 7.0 and absf(flight.bank()) > deg_to_rad(15.0)


func show_label(on: bool) -> void:
	if label:
		label.visible = on and not is_player
