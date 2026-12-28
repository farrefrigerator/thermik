class_name CameraRig
extends Node3D
## Verfolger-, Cockpit- und freie Kamera. Folgt der interpolierten Lage des
## Flugzeugs (Physik 120 Hz, Darstellung mit Bildrate).

enum Mode { CHASE, COCKPIT, FREE, GROUND }
var seat_back := 0.0            ## Doppelsitzer hinten: Augenpunkt so weit nach hinten (m)
# Spürbare Luft: Kopf folgt Lastvielfachem und Kurve, Schütteln in Turbulenz und Abriss
var _n_slow := 1.0
var _bump := 0.0
var _shake := 0.0
var fidget := 0.0                  ## nervöser Pilot: der Kopf wippt (0..1)
var _rush := 0.0                ## Tempo in Bodennähe 0..1
var _head_yaw := 0.0
var _hq := Quaternion.IDENTITY
var _hq_init := false
var _t := 0.0
const MODE_NAMES := ["Verfolger", "Cockpit", "Frei", "Zuschauer am Boden"]

var terrain: Terrain              ## Zuschauer: Standplatz am Flugplatz (setzt das Spiel)
var _stand := Vector3.INF        ## Standort des Zuschauers
var _stand_field := false
var flyby := {"level": 0.0, "pitch": 1.0}   ## Vorbeizischen am Standort (für den Ton)
var _aim := Vector3.ZERO
var lean := 0.0                  ## 1 = zum Rechner im Brett vorbeugen (Menü offen)
var _lean := 0.0
var board := false               ## Brett mit Instrumenten eingebaut: Blick etwas tiefer
var cockpit_zoom := 1.0          ## Mausrad im Cockpit: Blickwinkel (1 = Einstellung)

var cam: Camera3D
var mode := Mode.CHASE
var target: Glider
var chase_distance := 16.0
var _fwd := Vector3.FORWARD
var _pos := Vector3.ZERO
var _orbit_yaw := 0.6
var _orbit_pitch := 0.25
var _orbit_dist := 40.0
var _look := Vector2.ZERO        ## Umsehen im Cockpit (Maus rechts gedrückt)
var _dragging := false
var _hold_look := false          ## Umsehen-Taste gehalten
var sky_look := false            ## Himmelsblick-Taste gehalten
var _sky := 0.0                  ## Übergang 0 = normale Sicht, 1 = Blick nach oben
var look_sensitivity := 0.004
var _initialized := false


func _ready() -> void:
	cam = Camera3D.new()
	cam.near = 0.15
	cam.far = 50000.0
	cam.fov = Settings.get_opt("fov", 70.0)
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	cam.current = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func set_target(g: Glider) -> void:
	if target and target.visual:
		target.visual.set_cockpit_view(false)
	target = g
	_initialized = false
	_apply_cockpit_visibility()


func cycle_mode() -> void:
	mode = ((mode + 1) % 4) as Mode
	_stand = Vector3.INF
	_initialized = false
	_look = Vector2.ZERO
	_apply_cockpit_visibility()


func _apply_cockpit_visibility() -> void:
	if target and target.visual:
		target.visual.set_cockpit_view(mode == Mode.COCKPIT)


## Umsehen-Taste: solange gehalten, dreht die Maus die Sicht; beim Loslassen
## kehrt die Kamera (in _process weich) zur Ausgangssicht zurück.
func set_look_hold(on: bool) -> void:
	_hold_look = on


func is_looking() -> bool:
	return _hold_look


func handle_event(event: InputEvent) -> void:
	if _hold_look and event is InputEventMouseMotion:
		var m: Vector2 = event.screen_relative * look_sensitivity
		_look.x = wrapf(_look.x - m.x, -PI, PI)
		_look.y = clampf(_look.y - m.y, -1.2, 1.2)
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if not event.pressed and mode == Mode.COCKPIT:
				_look = Vector2.ZERO
		elif event.pressed and mode == Mode.COCKPIT and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			cockpit_zoom = clampf(cockpit_zoom * (0.92 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.92), 0.4, 1.15)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit_dist = maxf(_orbit_dist * 0.88, 8.0)
			chase_distance = maxf(chase_distance * 0.92, 9.0)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit_dist = minf(_orbit_dist * 1.14, 3000.0)
			chase_distance = minf(chase_distance * 1.08, 60.0)
	elif event is InputEventMouseMotion and _dragging:
		var d: Vector2 = event.screen_relative * 0.005
		if mode == Mode.FREE:
			_orbit_yaw -= d.x
			_orbit_pitch = clampf(_orbit_pitch + d.y, -1.4, 1.4)
		elif mode == Mode.COCKPIT:
			_look.x = clampf(_look.x - d.x, -2.6, 2.6)
			_look.y = clampf(_look.y - d.y, -0.8, 1.0)


func _process(dt: float) -> void:
	if target == null or target.flight == null:
		return
	if not _hold_look and not (_dragging and mode == Mode.COCKPIT):
		# Taste losgelassen: zügig, aber ohne Ruck zur Ausgangssicht zurück
		_look.x = wrapf(_look.x, -PI, PI)
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-dt * 9.0))
		if _look.length() < 0.001:
			_look = Vector2.ZERO
	_sky = move_toward(lerpf(_sky, 1.0 if sky_look else 0.0, 1.0 - exp(-dt * 7.0)), 1.0 if sky_look else 0.0, dt * 0.15)
	var tr := target.get_global_transform_interpolated()
	var p := tr.origin
	# Körpergefühl: schnelle Änderungen des Lastvielfachen (Böen, Bartrand) als Stoß,
	# Schütteln aus Turbulenz und Abriss. In der Einstellung abschaltbar.
	var fm := target.flight
	var fx_on: bool = Settings.get_opt("camera_effects", true)
	_t += dt
	_n_slow = lerpf(_n_slow, fm.load_factor, clampf(dt * 1.5, 0.0, 1.0))
	_bump = lerpf(_bump, clampf(fm.load_factor - _n_slow, -1.0, 1.0), clampf(dt * 8.0, 0.0, 1.0))
	_shake = lerpf(_shake, clampf(absf(_bump) * 0.8 + fm.buffet, 0.0, 1.2) if fx_on and not fm.on_ground else 0.0, clampf(dt * 6.0, 0.0, 1.0))
	# In Bodennähe weitet sich das Bild mit der Fahrt etwas: Tempo wird spürbar
	var rush := smoothstep(38.0, 68.0, fm.ias) * (1.0 - smoothstep(40.0, 220.0, fm.agl)) if fx_on else 0.0
	_rush = lerpf(_rush, rush, clampf(dt * 1.5, 0.0, 1.0))
	_shake = maxf(_shake, (fm.flutter * 1.2 + _rush * 0.10) if fx_on else 0.0)
	var jit := Vector2(sin(_t * 23.0) + sin(_t * 37.0 + 1.3), sin(_t * 29.0 + 0.7) + sin(_t * 41.0 + 2.1)) * 0.5
	flyby.level = 0.0
	match mode:
		Mode.GROUND:
			_ground_view(p, fm, dt)
		Mode.CHASE:
			var vel := target.flight.velocity
			var fwd := -tr.basis.z
			if vel.length() > 3.0:
				fwd = fwd.lerp(vel.normalized(), 0.5).normalized()
			if not _initialized:
				_fwd = fwd
				_initialized = true
			_fwd = _fwd.slerp(fwd, clampf(dt * 2.2, 0.0, 1.0)).normalized()
			var flat := Vector3(_fwd.x, 0.0, _fwd.z)
			if flat.length() < 0.1:
				flat = Vector3(-tr.basis.z.x, 0.0, -tr.basis.z.z)
			flat = flat.normalized()
			var desired := p - flat * chase_distance + Vector3.UP * (chase_distance * 0.22 + 1.5) - _fwd * 0.0
			if _look == Vector2.ZERO:
				cam.global_position = desired
				cam.look_at(p + flat * 8.0 + Vector3.UP * 0.5, Vector3.UP)
			else:
				# Umsehen: Kamera kreist um das Flugzeug
				var off := desired - p
				off = off.rotated(Vector3.UP, _look.x)
				var side := off.cross(Vector3.UP).normalized()
				var elev := asin(clampf(off.normalized().y, -1.0, 1.0))
				var dp := clampf(-_look.y, -1.3 - elev, 1.4 - elev)
				off = off.rotated(side, -dp)
				cam.global_position = p + off
				cam.look_at(p + Vector3.UP * 0.5, Vector3.UP)
			cam.fov = Settings.get_opt("fov", 70.0)
			if _shake > 0.01:
				cam.rotate_object_local(Vector3.RIGHT, jit.y * _shake * 0.004)
				cam.rotate_object_local(Vector3.FORWARD, jit.x * _shake * 0.004)
		Mode.COCKPIT:
			# Kopf: sinkt beim Ziehen etwas ein, hebt bei Sinken ab; dreht in die Kurve;
			# folgt der Rumpflage mit kurzer Verzögerung (so bewegt sich die Haube im Bild)
			var drop := clampf((fm.load_factor - 1.0) * 0.035 + _bump * 0.04, -0.06, 0.12) if fx_on else 0.0
			var head := tr * Vector3(0, 0.42 - drop, -1.15 + seat_back)
			var q := tr.basis.get_rotation_quaternion()
			if not _hq_init:
				_hq = q
				_hq_init = true
			_hq = _hq.slerp(q, 1.0 - exp(-dt * (14.0 if fx_on else 1000.0))).normalized()
			var want_yaw := clampf(-fm.bank() * 0.35, -0.35, 0.35) if fx_on and _look == Vector2.ZERO else 0.0
			_head_yaw = lerpf(_head_yaw, want_yaw, clampf(dt * 1.5, 0.0, 1.0))
			_lean = lerpf(_lean, lean, 1.0 - exp(-dt * 6.0))
			var b := Basis(_hq)
			b = b * Basis(Vector3.UP, _look.x + _head_yaw) * Basis(Vector3.RIGHT, _look.y - (0.11 if board else 0.05) - 0.26 * _lean + jit.y * _shake * 0.006 + (sin(_t * 12.0) * 0.004 * fidget if fx_on else 0.0))
			b = b * Basis(Vector3.FORWARD, jit.x * _shake * 0.006)
			b = b * Basis(Vector3.RIGHT, _sky * 0.75)   # Himmelsblick: Kopf in den Nacken
			cam.global_transform = Transform3D(b, head)
			cam.fov = (Settings.get_opt("fov", 70.0) + 5.0) * cockpit_zoom * (1.0 - 0.35 * _lean)
		Mode.FREE:
			var oy := _orbit_yaw + _look.x
			var op := clampf(_orbit_pitch - _look.y, -1.4, 1.4)
			var off := Vector3(sin(oy) * cos(op), sin(op), cos(oy) * cos(op)) * _orbit_dist
			cam.global_position = p + off
			cam.look_at(p, Vector3.UP)
			cam.fov = Settings.get_opt("fov", 70.0)
	if mode != Mode.FREE and mode != Mode.GROUND:
		cam.fov += 9.0 * _rush
	if _sky > 0.0 and mode != Mode.GROUND:
		_apply_sky_look(p)
	# nicht unter das Gelände
	if mode != Mode.COCKPIT and mode != Mode.GROUND and target.flight.ground_sampler.is_valid():
		var gh: float = target.flight.ground_sampler.call(cam.global_position.x, cam.global_position.z)
		if cam.global_position.y < gh + 2.0:
			cam.global_position.y = gh + 2.0


## Zuschauer: steht am nächsten Flugplatz neben der Bahn, unterwegs an einer Stelle voraus,
## an der das Flugzeug vorbeikommt. Er schaut dem Flugzeug nach und zoomt heran.
func _ground_view(p: Vector3, fm: FlightModel, dt: float) -> void:
	var gs := fm.ground_sampler
	var moved := false
	if _stand == Vector3.INF:
		moved = true
	elif _stand_field:
		moved = p.distance_to(_stand) > 5500.0
	else:
		moved = p.distance_to(_stand) > 700.0 and (p - _stand).dot(fm.velocity) > 0.0 or p.distance_to(_stand) > 2500.0
	if moved and gs.is_valid():
		_place_stand(p, fm)
		_aim = p
	# Der Blick kommt bei schnellen Vorbeiflügen etwas nach
	_aim = p if _aim == Vector3.ZERO else _aim.lerp(p, 1.0 - exp(-dt * 14.0))
	cam.global_position = _stand
	var d := _stand.distance_to(p)
	if _aim.distance_to(_stand) > 1.0:
		var up := Vector3.UP if absf((_aim - _stand).normalized().y) < 0.995 else Vector3.FORWARD
		cam.look_at(_aim, up)
	# etwa 60 m Bildbreite am Flugzeug, wie jemand mit Kamera auf der Schulter
	var want := clampf(rad_to_deg(2.0 * atan(32.0 / maxf(d, 1.0))), 7.0, 72.0)
	cam.fov = want if moved else lerpf(cam.fov, want, clampf(dt * 4.0, 0.0, 1.0))
	# Zischen: wächst steil mit der Fahrt, fällt mit der Entfernung; Tonhöhe nach Doppler
	var v := fm.velocity.length()
	var closing := -fm.velocity.dot((p - _stand).normalized())
	flyby.level = clampf(pow(v / 60.0, 3.0) * 55.0 / maxf(d, 18.0), 0.0, 1.0) if not fm.on_ground else 0.0
	flyby.pitch = clampf(v / 60.0, 0.4, 1.4) / clampf(1.0 - closing / 340.0, 0.7, 1.3)


func _place_stand(p: Vector3, fm: FlightModel) -> void:
	var gs := fm.ground_sampler
	_stand_field = false
	if terrain:
		var af := terrain.nearest_airfield(Vector2(p.x, p.z))
		if not af.is_empty() and Vector2(af.pos.x - p.x, af.pos.z - p.z).length() < 5000.0:
			var h := deg_to_rad(float(af.heading))
			var along := Vector3(sin(h), 0.0, -cos(h))
			var side := along.cross(Vector3.UP)
			var q: Vector3 = af.pos + side * 45.0
			_stand = Vector3(q.x, float(gs.call(q.x, q.z)) + 1.75, q.z)
			_stand_field = true
			return
	var v := Vector3(fm.velocity.x, 0.0, fm.velocity.z)
	var dir := v.normalized() if v.length() > 1.0 else Vector3.FORWARD
	var q2 := p + dir * clampf(v.length() * 9.0, 150.0, 600.0) + dir.cross(Vector3.UP) * 45.0
	_stand = Vector3(q2.x, float(gs.call(q2.x, q2.z)) + 1.75, q2.z)
	# hoch oben sieht man vom Boden nichts: dann aus einem Punkt auf halber Höhe daneben
	if fm.agl > 900.0:
		_stand.y = p.y - 60.0


## Himmelsblick: Kamera taucht hinter dem Flugzeug ab und schaut in derselben Richtung
## schräg nach oben. Das Flugzeug bleibt unten im Bild, darüber stehen die Wolken.
func _apply_sky_look(p: Vector3) -> void:
	cam.fov += 12.0 * _sky
	if mode == Mode.COCKPIT:
		return
	var off := cam.global_position - p
	var dist := maxf(off.length(), 1.0)
	var flat := Vector3(off.x, 0.0, off.z)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3.BACK
	var low := (flat * 0.93 - Vector3.UP * 0.36) * dist
	var up_view := Basis.looking_at(-flat + Vector3.UP * 0.75, Vector3.UP)
	var q := cam.global_basis.get_rotation_quaternion().slerp(up_view.get_rotation_quaternion(), _sky)
	cam.global_transform = Transform3D(Basis(q), p + off.lerp(low, _sky))


func mode_name() -> String:
	return MODE_NAMES[mode]
