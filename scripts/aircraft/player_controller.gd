class_name PlayerController
extends RefCounted
## Übersetzt Tastatur/Maus in Knüppel-, Pedal- und Hebelstellungen.
## Tasten bewegen den Knüppel mit endlicher Geschwindigkeit; beim Loslassen
## kehrt er in die Trimmlage zurück. Optional: Maus als Steuerknüppel.

var model: FlightModel
var rudder_assist := true
var pitch_assist := true           ## Kreisflug-Assistent: gibt den Zug für die Querlage dazu
var mouse_stick := false
var invert_pitch := false
var mc := 1.0                      ## MacCready-Einstellung des Spielers
var mouse_sensitivity := 1.0

var mouse_landing := false         ## Maus oder Touchpad führt gerade den Knüppel im Endteil (schaltet das Spiel)
var stick := Vector2.ZERO          ## x = Querruder, y = Höhenruder (+ = ziehen)
var mouse_pos := Vector2.ZERO      ## virtuelle Knüppelstellung der Maus
var pedal := 0.0
var input_blocked := false         ## z. B. während im Mehrspieler-Chat getippt wird
var ext_input := {}                ## Doppelsitzer: Eingaben des anderen Sitzes (Aktion -> Stärke); leer = eigene Tasten
var sticky := false                ## Knüppel bleibt stehen, wo man ihn loslässt (Taste "stick_center" mittet)
var assist_strength := 1.0         ## Seitenruder-Assistent: 1 = ganz, 0,5 = negatives Wendemoment halb spürbar
var joy := {}                      ## Joystick-Zuordnung (aus den Einstellungen), leer = keiner
var flare_assist := true           ## Abfanghilfe (nur Tastatur), siehe _flare()
var flare_on := false              ## Abfanghilfe greift gerade
var _flare_pitch := 0.0            ## gehaltene Längsneigung (rad)
var _flare_vz0 := 0.0              ## Sinken beim letzten Druck auf "ziehen"
var _flare_pull := false
var _flare_mouse := false          ## die Maus führt die Nase
var _mouse_q := 0.0                ## Tempo der Mausbewegung (rad/s, geglättet), steuert die Nickrate vor
var _mouse_pitch := 0.0            ## noch nicht verarbeitete Mausbewegung (rad)
var _slope_vz := 0.0               ## Steigen des Geländes unter der Flugbahn (m/s, geglättet)
var _last_agl := NAN
var nerves := 0.0                  ## Pilot zappelt (0..1), siehe Bladder
var _nt := 0.0
var _hx := 0.0                     ## wie lange die Querrudertaste schon gedrückt ist
var _hy := 0.0
var _hz := 0.0

## Daueraktionen, die im Doppelsitzer vom anderen Sitz übertragen werden
const CONT_ACTIONS := ["pitch_up", "pitch_down", "roll_left", "roll_right", "yaw_left", "yaw_right",
	"trim_fwd", "trim_back", "brake_in", "brake_out", "wheel_brake"]
var _brake_hold := 0.0
var _brake_pressed := false
var _trim_rest := 0.0              ## Unterschied zum Ruderausschlag vor dem Trimmen, klingt weich ab
var _trim_latch := false           ## Höhenrudertaste war beim Trimmen gedrückt: gilt erst nach dem Loslassen wieder
var _joy_trim := 0.0               ## Joystick: Ausschlag beim Trimmen, zählt nicht, bis der Knüppel zurück ist


func _init(m: FlightModel) -> void:
	model = m


func _strength(action: String) -> float:
	if not ext_input.is_empty():
		return float(ext_input.get(action, 0.0))
	return 0.0 if input_blocked else Input.get_action_strength(action)


func _pressed(action: String) -> bool:
	if not ext_input.is_empty():
		return float(ext_input.get(action, 0.0)) > 0.5
	return false if input_blocked else Input.is_action_pressed(action)


## Eigene Tasten als Zahlenfeld (für die Übertragung an den anderen Sitz)
static func local_input() -> PackedFloat32Array:
	var a := PackedFloat32Array()
	for act in CONT_ACTIONS:
		a.append(Input.get_action_strength(act))
	return a


static func input_dict(a: PackedFloat32Array) -> Dictionary:
	var d := {"_": 1.0}
	for i in mini(a.size(), CONT_ACTIONS.size()):
		d[CONT_ACTIONS[i]] = a[i]
	return d


## Diskrete Ereignisse (einmal pro Tastendruck)
func handle_event(event: InputEvent) -> void:
	if event.is_action_pressed("flap_neg"):
		model.cmd_flap = maxi(model.cmd_flap - 1, 0)
	elif event.is_action_pressed("flap_pos"):
		model.cmd_flap = mini(model.cmd_flap + 1, model.params.flap_count() - 1)
	elif event.is_action_pressed("trim_set"):
		trim_now()
	elif event.is_action_pressed("mc_up"):
		mc = minf(mc + 0.5, 5.0)
	elif event.is_action_pressed("mc_down"):
		mc = maxf(mc - 0.5, 0.0)
	elif event.is_action_pressed("brake_out"):
		_brake_pressed = true
		_brake_hold = 0.0
	elif event.is_action_released("brake_out"):
		if _brake_hold < 0.25:
			# kurz getippt: ganz aus bzw. ganz ein
			model.cmd_airbrake = 0.0 if model.cmd_airbrake > 0.05 else 1.0
		_brake_pressed = false
	elif event is InputEventMouseMotion and mouse_stick:
		var d: Vector2 = event.screen_relative * 0.004 * mouse_sensitivity
		mouse_pos.x = clampf(mouse_pos.x + d.x, -1.0, 1.0)
		mouse_pos.y = clampf(mouse_pos.y + d.y * 0.6 * (-1.0 if invert_pitch else 1.0), -1.0, 1.0)
	elif event is InputEventMouseMotion and mouse_landing:
		var d: Vector2 = event.screen_relative * mouse_sensitivity
		mouse_pos.x = clampf(mouse_pos.x + d.x * 0.002, -0.6, 0.6)
		var dy := d.y * (-1.0 if invert_pitch else 1.0)
		if flare_assist:
			_mouse_pitch += dy * MOUSE_PITCH      # bewegt die Nase, siehe _flare()
		else:
			mouse_pos.y = clampf(mouse_pos.y + dy * MOUSE_LAND, -0.35, 0.8)
	elif event is InputEventMouseButton and mouse_stick and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		mouse_pos = Vector2.ZERO


const MOUSE_LAND := 0.0011         ## Knüppelweg je Bildpunkt im Endteil (ohne Abfanghilfe)
const MOUSE_PITCH := 0.0007        ## rad je Bildpunkt (mit Abfanghilfe): 100 Punkte sind 4 Grad Nase


## Soll die Maus jetzt den Knüppel nehmen? Endteil: tief, langsam, Rad oder Klappen draußen
func wants_mouse_landing() -> bool:
	var m := model
	var intent := m.airbrake > 0.05 or (m.params.gear_retractable and m.gear_pos > 0.9)
	return intent and wheel_height() < 60.0 and closure() > 0.2 and landing_config()


## Trimmtaste: Das Flugzeug hält danach ohne Knüppelkraft die gerade geflogene Fahrt,
## geradeaus und im Kreis. Getrimmt wird aus der Fahrt gerechnet, nicht aus der
## Knüppelstellung: Darin steckt im Kreis der Zug des Kreisflug-Assistenten, der sonst
## doppelt zählen würde, und bei Fahrtänderungen der Ausschlag, mit dem man sie einleitet.
func trim_now() -> void:
	var m := model
	if m.on_ground or m.ias < 12.0:
		return
	var before := m.elevator_trim + m.cmd_elevator
	var vs := m.stall_ias(1.0)
	var v := clampf(m.ias, vs * 1.08, m.params.vne)
	var trim := m.trim_for_ias(v, m.flap_pos)
	if not pitch_assist:
		# ohne Assistent trägt die Trimmung auch den Zug für die jetzige Querlage; auf keinen
		# Fall so viel, dass sie das Flugzeug überzieht
		trim = minf(trim + m.turn_elevator_at(v), m.elevator_limit())
	m.elevator_trim = clampf(trim, -1.0, 1.0)
	var after := m.elevator_trim + (m.turn_elevator() if pitch_assist else 0.0)
	# Das Ruder springt nicht: Der Unterschied klingt in gut einer Sekunde ab
	_trim_rest = clampf(before - after, -0.6, 0.6)
	stick.y = 0.0
	mouse_pos.y = 0.0
	# im Abfangen bleibt die gehaltene Taste wirksam: Sie steuert dort die Bahn, nicht das Ruder
	_trim_latch = not flare_on and _strength("pitch_up") + _strength("pitch_down") > 0.0
	var jy := _joy_axis("pitch")
	_joy_trim = 0.0 if is_nan(jy) else jy


func update(dt: float) -> void:
	var m := model
	# Knüppel per Tastatur
	var kx := _strength("roll_right") - _strength("roll_left")
	var ky := _strength("pitch_up") - _strength("pitch_down")
	if invert_pitch:
		ky = -ky
	if _trim_latch:
		if ky == 0.0:
			_trim_latch = false
		ky = 0.0
	# Tippen gibt kleine Ausschläge: der Knüppel läuft erst langsam, nach 0,35 s schneller
	_hx = _hx + dt if kx != 0.0 else 0.0
	_hy = _hy + dt if ky != 0.0 else 0.0
	if _flare(ky, dt):
		stick.x = _ramp(stick.x, kx, dt, _key_rate(_hx, 0.7, 2.4), 3.5)
	elif sticky:
		# Knüppel bleibt stehen: Tasten verschieben ihn, loslassen hält ihn
		stick.x = clampf(stick.x + kx * _key_rate(_hx, 0.35, 1.4) * dt, -1.0, 1.0)
		stick.y = clampf(stick.y + ky * _key_rate(_hy, 0.15, 0.5) * clampf(pow(36.0 / maxf(m.ias, 1.0), 1.3), 0.35, 1.0) * dt, -0.6, 0.8)
	else:
		stick.x = _ramp(stick.x, kx, dt, _key_rate(_hx, 0.7, 2.4), 3.5)
		# Ruder ist wirksam (0,35 je Vollausschlag): Tasten geben höchstens 55 %, langsam
		# und mit der Fahrt weniger, wie die Knüppelkraft in echt zunimmt: sonst gäbe eine
		# Sekunde Drücken bei 230 km/h minus 4 g
		var soft := clampf(pow(36.0 / maxf(m.ias, 1.0), 1.3), 0.35, 1.0)
		stick.y = _ramp(stick.y, ky * 0.55 * soft, dt, _key_rate(_hy, 0.3, 0.8) * soft, 2.0)
	var ail := stick.x
	var ele := stick.y
	var jx := _joy_axis("roll")
	var jy := _joy_axis("pitch")
	if not is_nan(jx):
		ail = jx           # Joystick: Knüppel direkt, ohne Rampe
	if not is_nan(jy):
		# nach dem Trimmen zählt nur, was über den alten Ausschlag hinausgeht, bis der Knüppel mittig ist
		_joy_trim = clampf(_joy_trim, minf(jy, 0.0), maxf(jy, 0.0))
		ele = (jy - _joy_trim) * (1.0 if invert_pitch else -1.0)
	if mouse_stick or mouse_landing:
		if mouse_landing:
			mouse_pos.x *= exp(-dt / 0.7)      # Querruder läuft von selbst zur Mitte
		ail = clampf(ail + mouse_pos.x, -1.0, 1.0)
		ele = clampf(ele + mouse_pos.y, -1.0, 1.0)
	# Nervöser Pilot: unruhige Hand und Füße. Spürbar, aber nie gefährlich, und beim Landen
	# reißt er sich zusammen
	var fidget := 0.0
	if nerves > 0.0:
		_nt += dt
		var k := nerves * (0.25 if landing_config() and wheel_height() < 60.0 else 1.0)
		ail = clampf(ail + k * 0.10 * (sin(_nt * 9.0) * sin(_nt * 1.3) + 0.5 * sin(_nt * 15.0)), -1.0, 1.0)
		ele += k * 0.010 * sin(_nt * 11.0) * sin(_nt * 0.9)
		fidget = k * 0.12 * sin(_nt * 6.0) * sin(_nt * 0.7 + 1.0)
	m.cmd_aileron = ail
	if pitch_assist:
		ele += m.turn_elevator()
	_trim_rest *= exp(-dt / 0.45)
	ele += _trim_rest
	m.cmd_elevator = clampf(ele, -1.0, 1.0)

	m.wheel_brake = 1.0 if _pressed("wheel_brake") else 0.0
	# Pedale
	var kr := _strength("yaw_right") - _strength("yaw_left")
	_hz = _hz + dt if kr != 0.0 else 0.0
	pedal = _ramp(pedal, kr, dt, _key_rate(_hz, 1.0, 2.5), 4.0)
	var jr := _joy_axis("yaw")
	var ped := jr if not is_nan(jr) else pedal
	m.cmd_rudder = assisted_rudder(m, clampf(ped + fidget, -1.0, 1.0), ail if rudder_assist else NAN, assist_strength)
	var jb := _joy_axis("brake")
	if not is_nan(jb):
		m.cmd_airbrake = clampf((jb + 1.0) * 0.5, 0.0, 1.0)   # Schubhebel als Bremsklappenhebel

	# Trimmung
	var tr := _strength("trim_back") - _strength("trim_fwd")
	if tr != 0.0:
		m.elevator_trim = clampf(m.elevator_trim + tr * 0.25 * dt, -1.0, 1.0)

	# Bremsklappen: halten = stufenlos
	if _brake_pressed:
		_brake_hold += dt
		if _brake_hold >= 0.25:
			m.cmd_airbrake = minf(m.cmd_airbrake + 0.6 * dt, 1.0)
	if _pressed("brake_in"):
		m.cmd_airbrake = maxf(m.cmd_airbrake - 0.6 * dt, 0.0)


const FLARE_TOP := 15.0            ## m über Grund: darunter wirkt "ziehen" als Abfangen ...
const FLARE_TOP_BRAKE := 25.0      ## ... mit Bremsklappen schon früher, dann sinkt man schneller
const FLARE_HOLD := 7.0            ## m: darunter bleibt die Nase nach dem Loslassen stehen

## Landeplatz in der Nähe? Setzt das Spiel für Muster mit festem Fahrwerk: Bei ihnen verrät das
## Rad nicht, ob gelandet wird, und tief am Hang soll Ziehen wie gewohnt steigen lassen.
var near_field := true
var _climb_out := false            ## Pilot will nach oben weg: Hilfe bleibt aus
var _level_t := 0.0                ## s, seit denen trotz fertig abgerundeter Bahn weitergezogen wird
var _brakes_seen := false          ## in diesem Abfangen waren die Klappen draußen
var _flare_want := 0.3             ## m/s, Sinken, auf das Ziehen gerade abrundet


## Sieht das nach einer Landung aus? Rad oder Bremsklappen draußen, Landefahrt, nicht im
## Start (Seil, Motor), keine steile Kurve. So bleiben Eigenstart, Überflug und Hangflug unberührt.
func landing_config() -> bool:
	var m := model
	if m.on_ground or m.crashed or m.motor_rpm > 0.1 or m.ext_force.length() > m.params.weight() * 0.02:
		return false
	if absf(m.bank()) > deg_to_rad(20.0) or not (m.airbrake > 0.05 or m.gear_pos > 0.5):
		return false
	if m.airbrake <= 0.05 and not m.params.gear_retractable and not near_field and wheel_height() > 3.0:
		return false
	return m.ias < _max_landing_ias()


func _max_landing_ias() -> float:
	return 42.0 if model.airbrake > 0.15 else 35.0


## Im Endteil, aber schneller, als sich vernünftig abfangen lässt (für den Hinweis im Bild)
func too_fast() -> bool:
	var m := model
	return not m.on_ground and not m.crashed and (m.airbrake > 0.05 or (m.params.gear_retractable and m.gear_pos > 0.5)) \
			and m.motor_rpm < 0.1 and m.ias > _max_landing_ias() - 1.5 and m.ias < 58.0 and wheel_height() < 25.0 and closure() > 0.5


## Durchstarten: Bremsklappen drin, genug Fahrt, und der Pilot zieht weiter, obwohl die Bahn schon
## abgerundet ist. Dann will er steigen (Waldkante, Zaun), nicht landen. Dicht über dem Boden ist
## langes Ziehen dagegen normales Ausschweben: Dort zählt es nur, wenn er in diesem Anflug die
## Klappen oder das Rad eingefahren hat.
func _wants_up(ky: float, h: float, dt: float) -> bool:
	var m := model
	if ky > 0.0 and m.airbrake < 0.05 and closure() < _flare_want + 0.25 and m.ias > m.stall_ias(1.0) * 1.25:
		_level_t += dt
	else:
		_level_t = 0.0
	if h < 3.0 and not _brakes_seen and not (m.params.gear_retractable and m.gear_pos < 0.5):
		return false
	return _level_t > 0.6


## Bleibt die Hilfe an? Weiter gefasst als beim Einschalten, sonst schaltet eine Böe mitten im
## Abfangen auf die rohe Taste um.
func _still_landing() -> bool:
	var m := model
	return not (m.on_ground or m.crashed or m.motor_rpm > 0.1 or absf(m.bank()) > deg_to_rad(35.0) or m.ias > 50.0)


## Radhöhe über Grund (m)
func wheel_height() -> float:
	return model.agl - FlightModel.GEAR_HEIGHT


## Annäherung an den Boden (m/s, positiv = sinkt), auch über geneigtem Gelände
func closure() -> float:
	return _slope_vz - model.velocity.y


## Sekunden bis zum Boden, wenn niemand abfängt
func time_to_ground() -> float:
	var c := closure()
	return wheel_height() / c if c > 0.1 else INF


## Abfanghilfe für die Tastatur. Ein Pilot regelt beim Abfangen die Flugbahn: Er rundet sie ab
## und zieht mit nachlassender Fahrt stetig nach. Eine Taste kennt nur ganz oder gar nicht und
## der Knüppel schnellt beim Loslassen zurück; damit steigt man weg und fällt dann durch.
## Deshalb unter 15 m im Landeanflug:
##   * Ziehen rundet die Bahn ab, je stärker das Sinken, desto kräftiger (bis etwa 0,5 g), und
##     endet kurz vor dem Horizontalflug: Die Taste allein lässt das Flugzeug nie steigen.
##   * Losgelassen bleibt die Nase stehen, wo sie ist. Die Fahrt lässt nach, das Sinken nimmt
##     wieder zu, und man muss selbst nachziehen. Von allein landet das Flugzeug nicht.
##   * Drücken senkt die Nase langsam.
##   * Die Maus (Option für den Endteil) schiebt die Nase stufenlos; hält man an, bleibt sie.
##   * Mit eingefahrenen Klappen und Fahrtreserve führt längeres Ziehen nach oben weg (Durchstarten).
##   * Nie über den Anstellwinkel kurz vor dem Schütteln: ausgehungert sackt es weich durch.
## Zu hoch, zu spät oder zu schnell abgefangen bleibt ein Fehler des Piloten.
func _flare(ky: float, dt: float) -> bool:
	var m := model
	var p := m.params
	if dt > 0.0 and not is_nan(_last_agl):
		_slope_vz = lerpf(_slope_vz, clampf(m.velocity.y - (m.agl - _last_agl) / dt, -5.0, 5.0), 1.0 - exp(-dt / 0.4))
	_last_agl = m.agl
	var direct := not flare_assist or mouse_stick or not is_nan(_joy_axis("pitch"))
	var top := FLARE_TOP_BRAKE if m.airbrake > 0.15 else FLARE_TOP
	var h := wheel_height()
	var was := flare_on
	var push := _mouse_pitch if mouse_landing else 0.0
	_mouse_pitch = 0.0
	_mouse_q = lerpf(_mouse_q, push / maxf(dt, 0.001), 1.0 - exp(-dt / 0.08))
	if not mouse_landing:
		_flare_mouse = false
	if not flare_on and push != 0.0 and not direct and _still_landing() and not (_climb_out and ky > 0.0):
		flare_on = true
		_flare_pull = false
	if flare_on and push != 0.0:
		_flare_mouse = true
	if _climb_out and (m.airbrake > 0.05 or m.on_ground or h > top + 10.0 or (ky == 0.0 and closure() > 0.5)):
		_climb_out = false
	_brakes_seen = flare_on and (_brakes_seen or m.airbrake > 0.1)
	if flare_on and _wants_up(ky, h, dt):
		_climb_out = true
		_level_t = 0.0
		flare_on = false
		_flare_mouse = false
		_trim_rest = clampf(stick.y, -0.6, 0.6)
		stick.y = 0.0
		return false
	if not flare_on:
		# auch bei kaum Sinken: Ein überflüssiger Zug darf nicht am rohen Knüppel landen
		if direct or _climb_out or ky <= 0.0 or h > top or closure() < -0.8 or not landing_config():
			return false
		flare_on = true
		_flare_pull = false
	elif direct or not _still_landing() or (not _flare_mouse and (h > top + 7.0 or (ky == 0.0 and h > FLARE_HOLD))):
		flare_on = false
	if not flare_on:
		# weich zurück zum gewöhnlichen Knüppel: Der Unterschied klingt ab
		if was:
			_trim_rest = clampf(stick.y, -0.6, 0.6) if not m.on_ground else 0.0
			stick.y = 0.0
			# noch gedrückte Taste erst nach dem Loslassen wieder als rohen Ausschlag nehmen
			_trim_latch = ky != 0.0 and not direct
		_flare_mouse = false
		return false
	_trim_rest = 0.0
	var va := m.velocity - m.air_velocity
	var gamma := asin(clampf(va.y / maxf(va.length(), 1.0), -1.0, 1.0))
	var q := 0.5 * Atmosphere.RHO0 * maxf(m.ias, 12.0) * maxf(m.ias, 12.0)
	var cl1 := p.weight() / (q * p.wing_area)
	var a_lim := p.alpha_for_cl(p.clmax_at(m.flap_pos, m.airbrake) - m.soil().y, m.flap_pos, m.airbrake) - deg_to_rad(2.2)
	var a1 := minf(p.alpha_for_cl(cl1, m.flap_pos, m.airbrake), a_lim)
	var q_ff := clampf(_mouse_q, -0.35, 0.35)
	if ky > 0.0:
		var c := closure()
		if not _flare_pull:
			_flare_vz0 = c
		# Zielsinken: am Boden 0,3 m/s, weiter oben mehr, aber immer spürbar weniger als beim Drücken der Taste
		var want := minf(0.3 + 0.2 * maxf(h, 0.0), maxf(0.4 * _flare_vz0, 0.3))
		_flare_want = want
		# antippen gut 0,1 g, halten 0,5 g; bei sehr steilem Anflug (Klappen ganz) mehr und sofort
		var steep := clampf((c - 3.0) / 3.0, 0.0, 1.0)
		var az := clampf((c - want) * 2.2, -1.0, lerpf(1.5, 5.0, clampf(_hy / 0.3 + steep, 0.0, 1.0)) + 3.0 * steep)
		var a_t := clampf(p.alpha_for_cl(cl1 * (1.0 + az / FlightModel.G), m.flap_pos, m.airbrake), a1 - 0.03, a_lim)
		_flare_pitch = gamma + a_t
		q_ff = az / maxf(m.tas, 12.0)
	elif not was:
		_flare_pitch = m.pitch()
	elif _flare_pull:
		_flare_pitch = gamma + a1        # Bahn in diesem Augenblick einfrieren, ab hier zählt die Nase
	_flare_pull = ky > 0.0
	if ky < 0.0:
		_flare_pitch = maxf(_flare_pitch + ky * deg_to_rad(2.5) * dt, gamma + a1 - deg_to_rad(3.0))
	if push != 0.0:
		_flare_pitch = maxf(_flare_pitch + push, minf(_flare_pitch, gamma + a1 - deg_to_rad(6.0)))
	_flare_pitch = minf(_flare_pitch, gamma + a_lim)
	var de := p.elevator_for_alpha(m.alpha, m.flap_pos) + (12.0 * (_flare_pitch - m.pitch()) - 4.5 * (m.omega.y - q_ff)) * 0.16 / p.cm_de
	var y := clampf(de, -1.0, 1.0) - m.elevator_trim - (m.turn_elevator() if pitch_assist else 0.0)
	stick.y = move_toward(stick.y, y, 4.0 * dt)
	return true


## Pedalstellung mit Seitenruder-Assistent. Der Assistent wirkt voll, solange
## Querruder gegeben wird, und nur schwach bei losgelassenem Knüppel. So bleibt
## die natürliche Spiralstabilität (V-Form) erhalten und das Flugzeug
## richtet sich ohne Eingabe langsam auf. stick_x = NAN: Assistent aus.
static func assisted_rudder(m: FlightModel, pedal_in: float, stick_x: float, strength: float = 1.0) -> float:
	var rud := pedal_in
	if not is_nan(stick_x):
		var w := clampf(absf(stick_x) * 4.0, 0.25, 1.0)
		rud += m.coordination_rudder() * w * strength * (1.0 - absf(pedal_in))
	return clampf(rud, -1.0, 1.0)


func _key_rate(hold: float, slow: float, fast: float) -> float:
	return lerpf(slow, fast, clampf((hold - 0.1) / 0.35, 0.0, 1.0))


## Knüppel mitten (Taste bei "Knüppel bleibt stehen")
func center_stick() -> void:
	stick = Vector2.ZERO
	pedal = 0.0


## Joystick-Achse für eine Funktion: Wert -1..1 nach Totzone und Kurve, NAN = nicht belegt
func _joy_axis(fn: String) -> float:
	if joy.is_empty() or input_blocked or not ext_input.is_empty():
		return NAN
	var ax := int(joy.get(fn + "_axis", -1))
	if ax < 0:
		return NAN
	var dev := int(joy.get("device", 0))
	if not Input.get_connected_joypads().has(dev):
		return NAN
	var v := Input.get_joy_axis(dev, ax)
	if bool(joy.get(fn + "_invert", false)):
		v = -v
	var dz := float(joy.get("deadzone", 0.05))
	if fn == "brake":
		return v
	if absf(v) < dz:
		return 0.0
	v = signf(v) * (absf(v) - dz) / (1.0 - dz)
	var ex := float(joy.get("expo", 0.3))
	return signf(v) * (ex * absf(v) * absf(v) * absf(v) + (1.0 - ex) * absf(v))


func _ramp(cur: float, target: float, dt: float, rate_out: float, rate_back: float) -> float:
	var rate := rate_back if absf(target) < absf(cur) or signf(target) != signf(cur) else rate_out
	return move_toward(cur, target, rate * dt)


func reset() -> void:
	stick = Vector2.ZERO
	mouse_pos = Vector2.ZERO
	pedal = 0.0
	_brake_pressed = false
	_trim_rest = 0.0
	_trim_latch = false
	_joy_trim = 0.0
	flare_on = false
	_flare_mouse = false
	_mouse_pitch = 0.0
	_mouse_q = 0.0
	_last_agl = NAN
	_slope_vz = 0.0