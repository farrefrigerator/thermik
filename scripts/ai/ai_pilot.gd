class_name AIPilot
extends RefCounted
## KI-Pilot: trifft taktische Entscheidungen (Wolkenwahl, Kreisen, Abflug,
## Sollfahrt, Landung) und fliegt über den Autopiloten mit den normalen Rudern.
## Er sieht nur, was ein Pilot auch sieht: Wolkenbild, eigenes Variometer
## (verrauscht je nach Können) und kreisende Flugzeuge.

enum State { CRUISE, CIRCLE, LANDING, LANDED }

const STATE_NAMES := {State.CRUISE: "Vorflug", State.CIRCLE: "kreist", State.LANDING: "Landeanflug", State.LANDED: "gelandet"}

var model: FlightModel
var ap: Autopilot
var polar: Polar
var field: ThermalField
var terrain: Terrain
var pers: Dictionary
var state := State.CRUISE
var goal := Vector2.ZERO
var has_goal := false
var final_glide_target := false     ## Ziel ist die Ziellinie (Endanflug rechnen)
var prestart := false               ## Rennen: vor dem Abflug Höhe machen
var start_run := false              ## Rennen: abflugbereit, fliegt zur Startlinie (unter der Höchsthöhe)
var others: Array = []              ## andere Flugzeuge (Glider-Knoten), für Pulkerkennung
var mc := 1.0
var status := ""
var debug_est := Vector2.ZERO
var lag_comp := -1.0
var debug_g := Vector2.ZERO
var est_gain := 1.0
var l1_factor := 1.6
var debug_mean := Vector2.ZERO
var debug_cen := Vector2.ZERO

var _rng := RandomNumberGenerator.new()
var _decide_t := 0.0
var _perceived := 0.0
var _netto := 0.0                   ## wahrgenommenes Steigen der Luftmasse
var _noise := 0.0
var _sample_t := 0.0
var _samples: Array[Vector3] = []   ## (x, z, Steigen)
var _circle_center := Vector2.ZERO
var _circle_dir := 1.0
var _circle_time := 0.0
var _circle_bank := 0.7
var _next_center_update := 0.0
var _entry_wait := 0.0
var _entry_best := 0.0
var _entry_samples := 0
var _circle_h0 := 0.0
var _height_log: Array[Vector2] = []  ## (Zeit, Höhe) während des Kreisens
var _target: Thermal = null
var _target_pos := Vector2.ZERO
var _avoid: Array[Vector3] = []     ## (x, z, Ablaufzeit) verlassene Bärte
var _skip: Array[Vector3] = []      ## (x, z, Ablaufzeit) angeflogene Wolken ohne Steigen
var _climb_estimate := 1.5
var _land_point := Vector2.ZERO
var _land_dir := Vector2.UP
var _speed_wobble := 0.0
var _flap_lazy := false
var _time := 0.0
var _polar_mass := 0.0
var _straight_time := 0.0
var _think_t := 0.0
var _c_hdg := 0.0
var _c_v := 27.0
var _c_final := false
var _c_low := false
var _c_near := false
var _stf0 := 30.0                   ## Sollfahrt bei MC 0 (Polare, einmal berechnet)
var _vms := 22.0                    ## Fahrt des geringsten Sinkens
var _best_glide := Vector2(29.0, 40.0)
var _avoid_hdg := 0.0
var _avoid_until := -1.0
var ridge_line := PackedVector2Array()  ## Hangkante (Luvseite) der Aufgabe, leer = kein Hangflug
var _ridge_on := false                  ## fliegt gerade am Hang entlang
var start_limit := INF                  ## Rennen: höchste erlaubte Abflughöhe (m)
var _beat := 1.0                        ## vor dem Abflug: Richtung des Hin-und-her am Hang
var _air_check := 0.0
var _wave_on := false                   ## steigt gerade in einer Leewelle
var _wave_side := 1.0                   ## Richtung entlang des Wellenbands
var _wave_peak := 0.0                   ## bestes Steigen seit der letzten Wende im Band
var _wave_turn_t := 0.0
var forced_land := false
var flarm_level := 0                    ## FLARM-Warnung (vom Spiel gesetzt)
var flarm_bearing := 0.0
var _ridge_back_until := -1.0           ## Hang: so lange zurückfliegen und Höhe machen (Aufkreuzen)                ## Landung fest beschlossen (nach dem Ziel): nicht mehr kreisen


func _init(m: FlightModel, personality_dict: Dictionary, f: ThermalField, t: Terrain, seed_val: int = 0) -> void:
	model = m
	pers = personality_dict
	field = f
	terrain = t
	polar = Polar.new(m.params)
	ap = Autopilot.new(m, polar)
	ap.speed_gain = pers.get("control", 1.0)
	_stf0 = polar.speed_to_fly(0.0).x
	_vms = polar.min_sink().x
	_best_glide = polar.best_glide()
	_rng.seed = seed_val if seed_val != 0 else randi()
	_climb_estimate = f.weather.thermal_strength * 0.45 if f != null else 1.5


static func personality(kind: String) -> Dictionary:
	match kind:
		"conservative":
			return {"kind": kind, "label": "Konservativ", "mc_factor": 0.55, "safety_agl": 750.0,
				"leave_frac": 0.4, "top_margin": 60.0, "centering": 0.75, "noise": 0.25,
				"cloud_error": 0.12, "speed_bias": 0.95, "bank": 40.0, "search_angle": 55.0,
				"start_frac": 0.97, "min_lift": 0.5, "control": 0.9, "discount_old": 0.5}
		"expert":
			return {"kind": kind, "label": "Thermikprofi", "mc_factor": 0.7, "safety_agl": 650.0,
				"leave_frac": 0.6, "top_margin": 120.0, "centering": 0.97, "noise": 0.08,
				"cloud_error": 0.04, "speed_bias": 1.0, "bank": 44.0, "search_angle": 40.0,
				"start_frac": 0.9, "min_lift": 0.8, "control": 1.0, "discount_old": 0.95}
		"aggressive":
			return {"kind": kind, "label": "Wettbewerbspilot", "mc_factor": 1.0, "safety_agl": 560.0,
				"leave_frac": 0.9, "top_margin": 180.0, "centering": 0.85, "noise": 0.15,
				"cloud_error": 0.08, "speed_bias": 1.08, "bank": 46.0, "search_angle": 28.0,
				"start_frac": 0.85, "min_lift": 1.0, "control": 1.0, "discount_old": 0.7}
		"beginner":
			return {"kind": kind, "label": "Anfänger", "mc_factor": 0.4, "safety_agl": 700.0,
				"leave_frac": 0.15, "top_margin": 40.0, "centering": 0.4, "noise": 0.55,
				"cloud_error": 0.4, "speed_bias": 0.92, "bank": 32.0, "search_angle": 75.0,
				"start_frac": 0.8, "min_lift": 0.35, "control": 0.6, "discount_old": 0.1,
				"wobble": true, "lazy_flaps": true}
	return personality("expert")


## Wasserballast: bei schwacher Thermik oder tief ablassen; Polare an die Masse anpassen
func _ballast_logic() -> void:
	var p := model.params
	if p.ballast() > 0.5 and not model.dumping and _time > 30.0:
		if _climb_estimate < 1.4 or (_agl() < 500.0 and not model.on_ground) or field.weather.day_factor() < 0.45:
			model.dumping = true
	if absf(p.mass - _polar_mass) > 4.0:
		_polar_mass = p.mass
		polar = Polar.new(p)
		ap.polar = polar
		_stf0 = polar.speed_to_fly(0.0).x
		_vms = polar.min_sink().x
		_best_glide = polar.best_glide()


func set_goal(p: Vector2, is_final: bool = false) -> void:
	goal = p
	has_goal = true
	final_glide_target = is_final


func is_circling() -> bool:
	return state == State.CIRCLE


func state_name() -> String:
	return STATE_NAMES.get(state, "")


# ------------------------------------------------------------------

func update(dt: float) -> void:
	_time += dt
	_ballast_logic()
	var m := model
	if m.crashed:
		status = "Bruch"
		return
	# Fahrwerk: zum Landen raus, im Flug rein
	if state == State.LANDING or state == State.LANDED or _agl() < 60.0:
		m.gear_down = true
	elif _agl() > 150.0:
		m.gear_down = false
	if state == State.LANDED:
		ap.target_airbrake = 1.0
		ap.target_bank = 0.0
		ap.update(dt)
		status = "gelandet"
		return
	_perceive(dt)
	match state:
		State.CRUISE:
			_cruise(dt)
		State.CIRCLE:
			_circle(dt)
		State.LANDING:
			_landing(dt)
	# FLARM: ausweichen (im Kreis erst bei der höchsten Stufe, sonst kreist man aneinander vorbei)
	if not m.on_ground and (flarm_level >= 3 or (flarm_level >= 2 and state != State.CIRCLE)):
		var away := -signf(flarm_bearing) if absf(flarm_bearing) > 15.0 else 1.0   # frontal: nach rechts
		ap.target_bank = deg_to_rad(35.0) * away
		ap.target_vs = NAN
		status = "weicht aus"
	ap.update(dt)
	if m.on_ground and m.stopped:
		state = State.LANDED


func _perceive(dt: float) -> void:
	# Variometer, wie der Pilot es wahrnimmt (Verzögerung + Ablesefehler)
	_noise = lerpf(_noise, _rng.randfn(0.0, pers.noise * 2.0), clampf(dt * 1.5, 0.0, 1.0))
	var tau := 0.8 + float(pers.noise) * 2.0
	_perceived = lerpf(_perceived, model.te_vario + _noise, clampf(dt / tau, 0.0, 1.0))
	var own_sink := polar.best_sink_at(model.ias) if model.ias > 15.0 else 1.0
	if own_sink == INF:
		own_sink = 1.0
	_netto = _perceived + own_sink * sqrt(Atmosphere.RHO0 / model.density)
	_sample_t += dt
	if _sample_t > 0.25:
		_sample_t = 0.0
		# Anzeige hinkt nach: Wert dem Ort zuordnen, an dem die Luft tatsächlich so war
		var lag := lag_comp if lag_comp >= 0.0 else 0.6 + (0.8 + float(pers.noise) * 2.0)
		var p_lag := model.position - model.velocity * lag
		# im mitdriftenden Bezugssystem der Luftmasse speichern
		var off := field.drift_velocity(_pos2()) * (_time - lag)
		_samples.append(Vector3(p_lag.x - off.x, p_lag.z - off.y, _perceived))
		if _samples.size() > 120:
			_samples.pop_front()
			_entry_samples = maxi(_entry_samples - 1, 0)
	var now := _time
	_avoid = _avoid.filter(func(a: Vector3) -> bool: return a.z > now)
	_skip = _skip.filter(func(a: Vector3) -> bool: return a.z > now)


func _agl() -> float:
	return model.agl


## Höhe über dem höchsten Gelände auf den nächsten 3 km in Flugrichtung
func _clearance(dir_deg: float = NAN, dist: float = 3000.0) -> float:
	var p := _pos2()
	var d: Vector2
	if is_nan(dir_deg):
		d = Vector2(model.velocity.x, model.velocity.z).normalized()
	else:
		var a := deg_to_rad(dir_deg)
		d = Vector2(sin(a), -cos(a))
	var hmax := terrain.height_at(p.x, p.y)
	for k in range(1, 7):
		var q := p + d * dist * float(k) / 6.0
		hmax = maxf(hmax, terrain.height_at(q.x, q.y))
	return model.position.y - hmax


func _terrain_need() -> float:
	return 120.0 + 0.3 * float(pers.safety_agl)


## Kurs so verändern, dass vorausliegendes Gelände sicher überflogen wird.
## Mit Hysterese: ein Ausweichkurs wird einige Sekunden beibehalten.
func _avoid_terrain(hdg: float) -> float:
	if _time < _avoid_until:
		return _avoid_hdg
	var need := _terrain_need()
	if _clearance(hdg, 2500.0) > need:
		return hdg
	var best := hdg
	var best_c := -INF
	for off in [30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 135.0, -135.0, 180.0]:
		var c := _clearance(hdg + off, 2500.0) - absf(off) * 0.8
		if c > best_c:
			best_c = c
			best = hdg + off
	_avoid_hdg = best
	_avoid_until = _time + 20.0
	# Ziel hinter dem Hindernis aufgeben, erst anderswo Höhe machen
	if _target != null:
		_skip.append(Vector3(_target_pos.x, _target_pos.y, _time + 180.0))
		_target = null
	return best


func _pos2() -> Vector2:
	return Vector2(model.position.x, model.position.z)


func _effective_mc() -> float:
	var base: float = _climb_estimate * float(pers.mc_factor)
	var safety: float = pers.safety_agl
	var agl := _agl()
	if agl < safety:
		base *= clampf((agl - 250.0) / maxf(safety - 250.0, 1.0), 0.0, 1.0)
	return clampf(base, 0.0, 5.0)


# ------------------------------------------------------------------
# Vorflug
# ------------------------------------------------------------------

func _cruise(dt: float) -> void:
	var m := model
	mc = _effective_mc()
	_straight_time += dt
	_decide_t -= dt
	if _decide_t <= 0.0:
		_decide_t = _rng.randf_range(2.0, 3.5)
		_choose_target()
		if pers.get("lazy_flaps", false):
			_flap_lazy = _rng.randf() < 0.35
		if pers.get("wobble", false):
			_speed_wobble = _rng.randf_range(-0.12, 0.12)

	# Aufwendige Überlegungen (Endanflug, Gelände, Sollfahrt) viermal pro Sekunde,
	# Kurs- und Fahrtregelung jeden Takt.
	_think_t -= dt
	if _think_t <= 0.0:
		_think_t = 0.25
		_think_cruise()
	ap.target_bank = ap.bank_for_heading(_c_hdg, 35.0)
	ap.target_ias = _c_v
	ap.target_flap = m.params.neutral_flap if _flap_lazy else -1
	var on_final := _c_final
	var low := _c_low
	var near_target := _c_near

	# Bremsklappen: nicht in die Wolke steigen, Vne schützen
	var brake := 0.0
	if m.position.y > field.weather.cloud_base - 40.0 and m.te_vario > 0.0 and not field.weather.blue_day and not _wave_on:
		brake = 0.6
	if m.ias > m.params.vne * 0.92:
		brake = 1.0
	# vor dem Abflug nicht über die Höchsthöhe steigen bzw. wieder darunter kommen
	if (prestart or start_run) and m.position.y > start_limit - 40.0:
		brake = 0.8
	if _guided() and m.position.y > _air_cap - 50.0:
		brake = maxf(brake, 0.7)
	ap.target_airbrake = brake

	# Thermik erkennen (am Netto-Variometer: Steigen der Luftmasse)
	var threshold: float = float(pers.min_lift) * 0.6 + 0.5
	if prestart:
		threshold = 0.9
	if start_run and m.position.y > start_limit - 300.0:
		threshold = INF   # unterwegs zur Linie und hoch genug: nicht mehr kreisen
	if low:
		threshold = 0.6
	if near_target:
		threshold *= 0.8
	var near_top := m.position.y > field.weather.cloud_base - float(pers.top_margin) or _guided() and m.position.y > _air_cap - 220.0
	# am Hang: Hangaufwind ist kein Bart; nur oberhalb des Hangbands einkreisen
	if _ridge_on and (_agl() < 550.0 or _netto < threshold + 0.8):
		threshold = INF
	if _wave_on:
		threshold = INF   # in der Welle wird nicht gekreist
	if _netto > threshold and _straight_time > 4.0 and not near_top and not _is_avoided(_pos2()) and not on_final and not _circle_terrain_tight():
		_enter_circle()
		return
	# an der Zielwolke angekommen und Luft steigt etwas: Suchkreis
	if not _ridge_on and _target != null and _pos2().distance_to(_target_pos) < 300.0 and _netto > 0.4 and not near_top and _straight_time > 4.0:
		_enter_circle()
		return

	# zu tief und nichts in Sicht: Landeplatz anfliegen
	if _wave_on:
		status = "Wellenflug"
		return
	if _ridge_on:
		# Hang trägt nicht mehr (zu tief oder Lücke): erst dann landen
		if _agl() < 250.0 and _netto < 0.3:
			_begin_landing()
		status = "Hangflug" if not on_final else "Endanflug am Hang"
		return
	# über einem Flugplatz darf man tiefer suchen (Landung ist sicher)
	if _agl() < (200.0 if _over_field() else 330.0) and _netto < 1.0:
		_begin_landing()
	status = "Vorflug, MC %.1f" % mc if not on_final else "Endanflug"


# ---------------- Lufträume ----------------

var guide: AirspaceGuide = null        ## setzt das Spiel; null = Lufträume unbeachtet
var _air_side := 0.0
var _air_cap := INF                    ## Untergrenze eines Luftraums hier oder kurz voraus


func _guided() -> bool:
	return guide != null and AirspaceGuide.enabled and not _ridge_on and not _wave_on


## Weg um geschlossene Lufträume herum; dazu die Höhengrenze über uns und voraus
func _avoid_airspace(aim: Vector2) -> Vector2:
	_air_cap = INF
	if not _guided():
		return aim
	var p := _pos2()
	var y := model.position.y
	var dir := (aim - p).normalized()
	for d in [0.0, 1200.0, 2600.0]:
		_air_cap = minf(_air_cap, guide.cap(p + dir * d, y))
	if _agl() < 350.0:
		return aim                     # tief: erst einmal oben bleiben
	# mindestens ein Stück voraus prüfen, auch wenn der angepeilte Bart näher liegt
	var far := aim if p.distance_to(aim) > 4000.0 else p + dir * 4000.0
	var r := guide.route(p, far, y, _air_side)
	_air_side = float(r[1])
	return aim if (r[0] as Vector2) == far else r[0]


func _think_cruise() -> void:
	var m := model
	# Endanflug: reicht die Höhe, wird nicht mehr gekurbelt
	_c_final = final_glide_target and has_goal and _final_glide_margin() > 0.0
	# Kursvorgabe
	var aim := goal if has_goal else _pos2() + Vector2(m.forward().x, m.forward().z) * 1000.0
	if _target != null and not _c_final:
		_update_target_pos()
		aim = _target_pos
	if start_run:
		_target = null
		aim = goal
	elif prestart and has_goal and _target == null and _pos2().distance_to(goal) < 2500.0:
		# vor dem Start: große Kreise im Startraum, bis ein Bart gefunden ist
		aim = goal + Vector2(cos(_time * 0.05), sin(_time * 0.05)) * 2000.0
	_ridge_on = _ridge_active()
	if _ridge_on:
		_target = null
		_think_ridge()
		return
	var was_wave := _wave_on
	_wave_on = _wave_active()
	if _wave_on and not was_wave:
		# Einstieg: zuerst in Zielrichtung am Band entlang
		var acr := Vector2(-field.wave.u.y, field.wave.u.x)
		_wave_side = signf((goal - _pos2()).dot(acr)) if has_goal else 1.0
		if _wave_side == 0.0:
			_wave_side = 1.0
		_wave_peak = 0.0
		_wave_turn_t = _time
	if _wave_on:
		_target = null
		_think_wave()
		return
	aim = _street_aim(aim)
	aim = _convergence_aim(aim)
	aim = _avoid_showers(aim)
	aim = _avoid_airspace(aim)
	var to := aim - _pos2()
	_c_hdg = _avoid_terrain(rad_to_deg(atan2(to.x, -to.y)))
	# Sollfahrt nach MacCready mit wahrgenommenem Netto
	var stf := polar.speed_to_fly(mc if not _c_final else maxf(mc, 1.5), clampf(_netto, -3.0, 3.0))
	var v: float = stf.x * pers.speed_bias * (1.0 + _speed_wobble)
	_c_low = _clearance() < float(pers.safety_agl) * 0.6
	if _c_low:
		v = _stf0 * 1.05
	# vor der angepeilten Wolke Fahrt herausnehmen, um den Bart nicht zu überfliegen
	_c_near = _target != null and _pos2().distance_to(_target_pos) < 1100.0
	if _c_near:
		v = minf(v, _stf0 * 1.05)
	if m.position.y > _air_cap - 80.0:
		v = maxf(v, _stf0 * 1.25)      # zu hoch unter dem Luftraum: Höhe in Fahrt umsetzen
	_c_v = clampf(v, _vms * 1.05, m.params.vne * 0.85)


# ------------------------------------------------------------------
# Wellenflug
# ------------------------------------------------------------------

## In der Welle bleiben? Steigband erkennbar (Linsenwolken), noch nicht hoch genug
func _wave_active() -> bool:
	var wv := field.wave
	if wv == null or prestart:
		return false
	var y := model.position.y
	var top := minf(wv.wave_bottom + 4500.0, 6500.0)
	if y > top or _c_final:
		return false
	var p := Vector3(model.position.x, maxf(y, wv.wave_bottom + 1300.0), model.position.z)
	var here := wv.w_at(p)
	return here > (0.4 if _wave_on else 1.0)


## Gegen den Wind vorhalten: über Grund kaum Bewegung in Windrichtung, dafür entlang
## des Bands; die Lage im Band nach dem stärksten Steigen nachführen.
func _think_wave() -> void:
	var m := model
	var wv := field.wave
	var p := _pos2()
	var y := m.position.y
	var probe := Vector3(p.x, maxf(y, wv.wave_bottom + 1300.0), p.y)
	var up := wv.w_at(probe - Vector3(wv.u.x, 0.0, wv.u.y) * 350.0)
	var down := wv.w_at(probe + Vector3(wv.u.x, 0.0, wv.u.y) * 350.0)
	var here := wv.w_at(probe)
	# Bandende: Steigen lässt quer nach, dann umdrehen
	var across := Vector2(-wv.u.y, wv.u.x)
	# Steigen lässt entlang des Bands deutlich nach (oder das Band endet): umkehren
	_wave_peak = maxf(_wave_peak, here)
	var side_w := wv.w_at(probe + Vector3(across.x, 0.0, across.y) * _wave_side * 1200.0)
	if _time > _wave_turn_t + 25.0 and (side_w < 0.3 or here < _wave_peak * 0.6):
		_wave_side = -_wave_side
		_wave_peak = here
		_wave_turn_t = _time
	# gewünschte Bewegung über Grund: zum stärkeren Steigen in Windrichtung, langsam quer
	var vg_u := clampf((down - up) * 3.0, -3.0, 3.0)
	var vg := wv.u * vg_u + across * _wave_side * 4.0
	var wind := field.weather.wind_at(_pos2(), y)
	var air := vg - wind
	var v_min := _vms * 1.12
	if air.length() < v_min:
		# zu langsam: Querkomponente erhöhen, bis die Mindestfahrt erreicht ist
		var along := air.dot(wv.u)
		var cross := sqrt(maxf(v_min * v_min - along * along, 0.0)) * _wave_side
		air = wv.u * along + across * cross
	var spd := clampf(air.length(), v_min, m.params.vne * 0.7)
	# der Autopilot regelt die Bahn über Grund: Luftvektor plus Wind
	var track := air.normalized() * spd + wind
	_c_hdg = rad_to_deg(atan2(track.x, -track.y))
	_c_v = spd
	_c_low = false
	_c_near = false


# ------------------------------------------------------------------
# Hangflug
# ------------------------------------------------------------------

## Nächster Punkt auf der Hangkante: (Abstand, Bogenlänge)
func _ridge_project(p: Vector2) -> Vector2:
	var best_d := INF
	var best_s := 0.0
	var acc := 0.0
	for i in ridge_line.size() - 1:
		var a := ridge_line[i]
		var b := ridge_line[i + 1]
		var ab := b - a
		var l := ab.length()
		var t := clampf((p - a).dot(ab) / maxf(l * l, 1.0), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best_d:
			best_d = d
			best_s = acc + t * l
		acc += l
	return Vector2(best_d, best_s)


func _ridge_point(s: float) -> Vector2:
	var acc := 0.0
	for i in ridge_line.size() - 1:
		var l := ridge_line[i].distance_to(ridge_line[i + 1])
		if s <= acc + l:
			return ridge_line[i].lerp(ridge_line[i + 1], clampf((s - acc) / maxf(l, 1.0), 0.0, 1.0))
		acc += l
	return ridge_line[ridge_line.size() - 1]


func _ridge_length() -> float:
	var acc := 0.0
	for i in ridge_line.size() - 1:
		acc += ridge_line[i].distance_to(ridge_line[i + 1])
	return acc


## Am Hang entlang fliegen? Nur nach dem Abflug, nahe der Kante, mit Ziel an der Kante
## und nicht hoch darüber (dann lieber normal gleiten und Bärte nutzen).
func _ridge_active() -> bool:
	if ridge_line.size() < 2 or not has_goal:
		return false
	var pr := _ridge_project(_pos2())
	var limit := 3500.0 if _ridge_on else 2500.0
	if pr.x > limit or _ridge_project(goal).x > 2500.0:
		return false
	if prestart:
		return true     # Startraum liegt auf der Kante: dort bleiben, egal wie hoch
	var rp := _ridge_point(pr.y)
	var above := model.position.y - terrain.height_at(rp.x, rp.y)
	return above < (1000.0 if _ridge_on else 800.0)


## Steuerkurs, mit dem der Weg über Grund in Richtung dir führt (Vorhaltewinkel)
func _wind_corrected_heading(dir: Vector2, v_air: float) -> float:
	var w := field.weather.wind_at(_pos2(), model.position.y)
	var n := Vector2(-dir.y, dir.x)
	var cross := w.dot(n)
	var along := sqrt(maxf(v_air * v_air - cross * cross, 1.0))
	var a := dir * along - n * cross
	return rad_to_deg(atan2(a.x, -a.y))


func _think_ridge() -> void:
	var m := model
	var p := _pos2()
	var pr := _ridge_project(p)
	var total := _ridge_length()
	# Richtung entlang der Kante: zum Kantenende, das dem Ziel näher liegt
	var gs := _ridge_project(goal).y
	var sgn := 1.0 if gs >= pr.y else -1.0
	var back := _time < _ridge_back_until and not prestart
	if back:
		sgn = -sgn   # Aufkreuzen: zurück, im Hangaufwind Höhe machen
	var look := 900.0
	if prestart:
		# Startraum am Hang: zwischen Kantenanfang und kurz vor die Startlinie pendeln
		var hi := Task.RIDGE_START_IN - 500.0
		if pr.y > hi:
			_beat = -1.0
		elif pr.y < 300.0:
			_beat = 1.0
		sgn = _beat
	var aim := _ridge_point(clampf(pr.y + sgn * look, 0.0, total))
	if not prestart and not back and (absf(gs - pr.y) < look or (_c_final and _agl() > 500.0)):
		aim = goal
	var wind_to := field.weather.wind_at(_pos2(), 1000.0).normalized()
	# Seitlicher Abstand je nach Höhe über der Kante: hoch = näher an die Flanke (dort trägt
	# es in der eigenen Höhe), tief = mehr Abstand nach Luv. Band etwa 150 bis 300 m.
	var rp := _ridge_point(pr.y)
	var above := m.position.y - terrain.height_at(rp.x, rp.y)
	var shift := clampf((above - 230.0) / 250.0, -1.0, 1.0) * 220.0
	aim += wind_to * shift
	var dir := (aim - p).normalized()
	# Fahrt: im Hangaufwind kein Thermik-MacCready, nur nach Steigen (schwach = langsam)
	var v := clampf(polar.speed_to_fly(0.0, clampf(_netto, -1.5, 3.0)).x * float(pers.speed_bias), _vms * 1.1, _stf0 * 1.35)
	if _netto > 2.0 and above > 250.0:
		v = _stf0 * 1.4   # starker Hang und genug Höhe: Strecke machen
	var hdg := _wind_corrected_heading(dir, v)
	# Gelände voraus zu nah: in den Wind (vom Hang weg) abdrehen. Geprüft wird entlang
	# des Wegs über Grund (der Querwind versetzt zum Hang hin), nicht entlang der Nase.
	var need := 70.0 + 0.1 * float(pers.safety_agl)
	var track := rad_to_deg(atan2(dir.x, -dir.y))
	if _clearance(track, 900.0) < need or _clearance(track, 350.0) < need * 0.6 or _clearance(NAN, 600.0) < need * 0.6:
		# Gelände voraus höher, aber der Hang trägt: umdrehen und aufkreuzen statt wegfliegen
		if not back and not prestart and _netto > 0.2 and _clearance(NAN, 600.0) >= need * 0.6:
			_ridge_back_until = _time + 40.0
		var away := rad_to_deg(atan2(-wind_to.x, wind_to.y))
		var best := away
		var best_c := -INF
		for off in [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0]:
			# halb zwischen Wunschkurs und "in den Wind", dazu Abweichungen
			var h2: float = hdg + wrapf(away - hdg, -180.0, 180.0) * 0.5 + off
			var c := _clearance(h2, 900.0) - absf(off) * 0.5
			if c > best_c:
				best_c = c
				best = h2
		hdg = best
		v = maxf(v, _stf0)
	# Umkehren immer vom Hang weg, also über den Wind (Luv) drehen
	var cur := m.heading_deg()
	var diff := wrapf(hdg - cur, -180.0, 180.0)
	if absf(diff) > 100.0:
		var upwind := rad_to_deg(atan2(-wind_to.x, wind_to.y))
		var toward_up := wrapf(upwind - cur, -180.0, 180.0)
		hdg = cur + signf(toward_up) * 60.0
	_c_hdg = hdg
	_c_low = false
	_c_near = false
	_c_v = clampf(v, _vms * 1.05, m.params.vne * 0.85)


## Schauer meiden: liegt einer nahe am Weg, seitlich daran vorbei (Regen ist gut sichtbar)
func _avoid_showers(aim: Vector2) -> Vector2:
	var p := _pos2()
	var dir := (aim - p).normalized()
	for th in field.showers:
		var c := th.center_at(field.weather.cloud_base, field.weather)
		var to := c - p
		var d := to.length()
		if d > 6000.0 or to.dot(dir) < -1500.0:
			continue
		var lateral := absf(to.cross(dir))
		var keep := 2600.0
		if lateral < keep and to.dot(dir) > 0.0 or d < keep:
			var side := signf(to.cross(dir))
			if side == 0.0:
				side = 1.0
			var n := Vector2(-dir.y, dir.x)
			return c + n * side * (keep + 800.0) + dir * 1000.0
	return aim


## Konvergenzlinie (Wolkenreihe) in Zielrichtung und erreichbar: an ihr entlang fliegen
func _convergence_aim(aim: Vector2) -> Vector2:
	var w := field.weather
	if w.conv_strength <= 0.0 or not has_goal or _c_final or prestart:
		return aim
	var p := _pos2()
	var to_goal := goal - p
	if to_goal.length() < 4000.0:
		return aim
	var gd := to_goal.normalized()
	var ld := w.conv_dir if gd.dot(w.conv_dir) >= 0.0 else -w.conv_dir
	var off := w.conv_offset_at(p)
	# Linie liegt in Zielrichtung (bis 40°) und nicht zu weit weg
	if gd.dot(ld) < cos(deg_to_rad(40.0)) or absf(off) > 4000.0:
		return aim
	var n := Vector2(-w.conv_dir.y, w.conv_dir.x)
	if n.x < 0.0:
		n = -n
	return p + ld * 1500.0 - n * off


## Wolkenstraße in Zielrichtung? Dann auf die Straßenachse und an ihr entlang fliegen
## (die Straße ist an der Wolkenreihe zu erkennen).
func _street_aim(aim: Vector2) -> Vector2:
	var w := field.weather
	if w.streets < 0.3 or not has_goal or _c_final or prestart:
		return aim
	var p := _pos2()
	var to_goal := goal - p
	if to_goal.length() < 4000.0:
		return aim
	var gd := to_goal.normalized()
	var sd := w.street_dir if gd.dot(w.street_dir) >= 0.0 else -w.street_dir
	if gd.dot(sd) < cos(deg_to_rad(35.0)):
		return aim
	var off := w.street_offset_at(p)
	if absf(off) > 2500.0:
		return aim
	# angepeilte Wolke liegt auf der Straße voraus: die behalten
	if _target != null and absf(w.street_offset_at(_target_pos)) < 600.0 and (_target_pos - p).dot(sd) > 0.0:
		return aim
	var n := Vector2(-w.street_dir.y, w.street_dir.x)
	return p + sd * 1500.0 - n * off


func _final_glide_margin() -> float:
	var dist := _pos2().distance_to(goal)
	var ld := _best_glide.y * 0.75
	var wind := field.weather.wind_at(_pos2(), model.position.y)
	var dir := (goal - _pos2()).normalized()
	var gs_factor := clampf((_best_glide.x + wind.dot(dir)) / _best_glide.x, 0.4, 1.6)
	var need := dist / (ld * gs_factor) + 150.0
	var goal_h := terrain.height_at(goal.x, goal.y)
	return model.position.y - goal_h - need


## Aktuelles Ziel weiterverfolgen? Dann nur die Position (Drift) nachführen.
func _keep_target() -> bool:
	if _target == null:
		return false
	var alive := _target.visual_quality() > 0.1 or (_target.envelope() > 0.2 and not _target.has_cloud)
	if not alive:
		return false
	_update_target_pos()
	var d := _pos2().distance_to(_target_pos)
	if d < 150.0:
		# angekommen, aber kein Steigen gespürt: als Ziel abhaken (Bart bleibt erlaubt)
		_skip.append(Vector3(_target_pos.x, _target_pos.y, _time + 240.0))
		return false
	return true


func _update_target_pos() -> void:
	# Erfahrene peilen die Säule in der eigenen Höhe an (Windversatz), andere die Wolke
	var cloud := _target.center_at(field.weather.cloud_base, field.weather)
	var col := _target.center_at(model.position.y, field.weather)
	_target_pos = cloud.lerp(col, float(pers.centering))


func _choose_target() -> void:
	if _keep_target():
		return
	_target = null
	var p := _pos2()
	var fwd := Vector2(model.velocity.x, model.velocity.z).normalized()
	var goal_dir := (goal - p).normalized() if has_goal else fwd
	if prestart and has_goal and p.distance_to(goal) > 4000.0:
		goal_dir = (goal - p).normalized()
	var reach := clampf((_agl() - 250.0) * 25.0, 1500.0, 9000.0)
	# Gelände Richtung Ziel zu hoch? Dann erst Höhe machen: Wolken in allen Richtungen
	var blocked := has_goal and _clearance(rad_to_deg(atan2(goal_dir.x, -goal_dir.y)), 4000.0) < 250.0
	# tief: jede erreichbare Wolke ist recht, auch abseits des Kurses
	var any_dir := prestart or blocked or _agl() < float(pers.safety_agl) * 0.9
	var best: Thermal = null
	var best_score := 0.3
	var y := model.position.y
	for th in field.thermals_near(p, reach + 1500.0):
		var vis := th.visual_quality()
		if vis <= 0.15:
			continue
		var cloud := th.center_at(field.weather.cloud_base, field.weather)
		var d := p.distance_to(cloud)
		if d < 250.0 or d > reach:
			continue
		var ang := rad_to_deg(absf(goal_dir.angle_to((cloud - p).normalized())))
		if ang > float(pers.search_angle) and not any_dir:
			continue
		if _is_avoided(cloud) or _is_skipped(cloud) or th.shower_age >= 0.0:
			continue
		if guide and guide.closed(cloud, y):
			continue
		var brg := rad_to_deg(atan2(cloud.x - p.x, -(cloud.y - p.y)))
		if _clearance(brg, minf(d, 3500.0)) < _terrain_need():
			continue
		# Erfahrene erkennen alternde Wolken (ausfransend), Anfänger sehen nur die Größe
		var active := lerpf(1.0, th.envelope() / maxf(th.cloud_envelope(), 0.05), float(pers.discount_old))
		var est := vis * clampf(active, 0.0, 1.2) * field.weather.thermal_strength
		est += _rng.randfn(0.0, pers.cloud_error * 2.0)
		var score := est - d / 2500.0 - ang / 90.0 * 0.8
		if score > best_score:
			best_score = score
			best = th
	# kreisende Flugzeuge in der Nähe zeigen Thermik an
	for o in others:
		if o == null or not is_instance_valid(o):
			continue
		var om: FlightModel = o.flight
		if om == model or not o.is_circling() or om.velocity.y < 0.3:
			continue
		var op := Vector2(om.position.x, om.position.z)
		var d := p.distance_to(op)
		if d < 200.0 or d > minf(reach, 5000.0) or absf(om.position.y - y) > 700.0:
			continue
		var ang := rad_to_deg(absf(goal_dir.angle_to((op - p).normalized())))
		if ang > float(pers.search_angle) + 20.0 and not any_dir:
			continue
		var score := om.velocity.y * 0.9 - d / 5000.0 - ang / 90.0 * 0.6
		if score > best_score:
			best_score = score
			best = field.nearest_thermal(om.position)
	_target = best
	if _target != null:
		_update_target_pos()


func _is_skipped(p: Vector2) -> bool:
	for a in _skip:
		if Vector2(a.x, a.y).distance_to(p) < 600.0:
			return true
	return false


func _is_avoided(p: Vector2) -> bool:
	for a in _avoid:
		if Vector2(a.x, a.y).distance_to(p) < 600.0:
			return true
	return false


# ------------------------------------------------------------------
# Kreisen
# ------------------------------------------------------------------

func _enter_circle() -> void:
	state = State.CIRCLE
	_circle_time = 0.0
	_air_check = 0.0
	_circle_h0 = model.position.y
	_height_log.clear()
	# Richtung: Pulk mitfliegen, sonst zum angehobenen Flügel (je nach Können)
	var dir := 0.0
	for o in others:
		if o == null or not is_instance_valid(o) or not o.is_circling():
			continue
		var om: FlightModel = o.flight
		if om != model and Vector2(om.position.x, om.position.z).distance_to(_pos2()) < 400.0:
			dir = signf(om.bank())
			break
	if dir == 0.0:
		var right := model.basis.x * (model.params.span * 0.5)
		var l_r := field.air_velocity(model.position + right).y
		var l_l := field.air_velocity(model.position - right).y
		dir = signf(l_r - l_l)
		if _rng.randf() > float(pers.centering) or dir == 0.0:
			dir = 1.0 if _rng.randf() < 0.5 else -1.0
	_circle_dir = dir
	_circle_bank = deg_to_rad(float(pers.bank))
	_next_center_update = 12.0
	ap.reset_integrators()
	var r := _turn_radius()
	var side := Vector2(model.basis.x.x, model.basis.x.z).normalized() * _circle_dir
	# Kreismitte ein Stück voraus versetzen: Steigen wurde gerade erst gespürt
	var fwd := Vector2(model.forward().x, model.forward().z).normalized()
	var naive := _pos2() + side * r + fwd * r * 0.3
	# Bessere Schätzung: Ort des stärksten Steigens auf den letzten Sekunden Anflug
	var best := Vector3(0, 0, -INF)
	for k in range(maxi(0, _samples.size() - 32), _samples.size()):
		if _samples[k].z > best.z:
			best = _samples[k]
	if best.z > -INF:
		var off := field.drift_velocity(_pos2()) * _time
		var peak := Vector2(best.x, best.y) + off
		_circle_center = naive.lerp(peak, float(pers.centering))
	else:
		_circle_center = naive
	# Erfahrene fliegen erst geradeaus weiter, bis das Steigen nachlässt (Kern durchflogen)
	_entry_wait = 6.0 * float(pers.centering)
	_entry_best = _netto
	_entry_samples = _samples.size()


## Einkreisphase: geradeaus, bis das Netto nachlässt, dann um den Ort des Maximums kreisen
func _circle_entry(dt: float) -> bool:
	if _entry_wait <= 0.0:
		return false
	_entry_wait -= dt
	ap.target_bank = 0.0
	ap.target_ias = _circle_speed(deg_to_rad(float(pers.bank)))
	if _netto > _entry_best:
		_entry_best = _netto
	elif _netto < _entry_best * 0.8 or _entry_wait <= 0.0:
		_entry_wait = 0.0
		var best := Vector3(0, 0, -INF)
		for k in range(maxi(0, _entry_samples - 8), _samples.size()):
			if _samples[k].z > best.z:
				best = _samples[k]
		if best.z > -INF:
			_circle_center = Vector2(best.x, best.y) + field.drift_velocity(_pos2()) * _time
		_entry_samples = _samples.size()
		_circle_time = 0.0
		_next_center_update = 12.0
		_height_log.clear()
		return false
	return true


## Kreisfahrt (IAS) für eine Querneigung: knapp über der Abrissfahrt im Kreis
func _circle_speed(bank_rad: float) -> float:
	var n := 1.0 / cos(absf(bank_rad))
	var f := _circling_flap_for_cl(1.3)
	var vs := polar.stall_speed(f) * sqrt(n)
	return maxf(vs * 1.13, _vms * sqrt(n) * 0.92)


func _turn_radius() -> float:
	var b := deg_to_rad(float(pers.bank))
	var v := Atmosphere.ias_to_tas(_circle_speed(b), model.position.y)
	return v * v / (9.81 * tan(b))


func _circle(dt: float) -> void:
	var m := model
	if _circle_entry(dt):
		status = "zentriert ein"
		return
	_circle_time += dt
	_height_log.append(Vector2(_circle_time, m.position.y))
	while _height_log.size() > 0 and _height_log[0].x < _circle_time - 30.0:
		_height_log.pop_front()

	# Zentrieren (alle 2 s): Über den letzten Vollkreis gewichteter Schwerpunkt der
	# Steigwerte gegenüber dem tatsächlichen Kreismittelpunkt -> Richtung stärkeres Steigen.
	if _circle_time > _next_center_update and _samples.size() > 30:
		var period := TAU * _turn_radius() / maxf(model.tas, 15.0)
		var since := _samples.size() - _entry_samples
		var n_last := clampi(mini(int(period / 0.25), since), 20, _samples.size())
		var last := _samples.slice(_samples.size() - n_last)
		# lineare Regression v = a + g·(p - p̄): g zeigt zur Bartmitte (Gradientenaufstieg)
		var mean := Vector2.ZERO
		var vbar := 0.0
		for s: Vector3 in last:
			mean += Vector2(s.x, s.y)
			vbar += s.z
		mean /= float(last.size())
		vbar /= float(last.size())
		var sxx := 0.0
		var sxz := 0.0
		var szz := 0.0
		var sxv := 0.0
		var szv := 0.0
		for s: Vector3 in last:
			var dx := s.x - mean.x
			var dz := s.y - mean.y
			var dv := s.z - vbar
			sxx += dx * dx
			sxz += dx * dz
			szz += dz * dz
			sxv += dx * dv
			szv += dz * dv
		var det := sxx * szz - sxz * sxz
		if det > 1.0:
			var g := Vector2((szz * sxv - sxz * szv) / det, (sxx * szv - sxz * sxv) / det)
			var skill: float = pers.centering
			var now_off := field.drift_velocity(_pos2()) * _time
			# neue Mitte: geflogene Kreismitte plus Schritt in Gradientenrichtung
			var step := (g * est_gain * 2500.0).limit_length(50.0) * skill
			step += Vector2(_rng.randfn(0, 1), _rng.randfn(0, 1)) * (1.0 - skill) * 25.0
			debug_g = g
			debug_mean = mean + now_off
			var sensed := mean + now_off + step
			# Vereinfachte Pilotenwahrnehmung: der Kern wird je nach Können
			# genauer "erfühlt" (Fehler wächst mit sinkendem Können).
			var th := _strongest_thermal_near(_circle_center)
			if th != null:
				var truth := th.center_at(model.position.y, field.weather)
				var err := Vector2(_rng.randfn(0, 1), _rng.randfn(0, 1)) * (1.0 - skill) * 70.0
				_circle_center = sensed.lerp(truth + err, clampf(skill * 0.8, 0.0, 0.8))
			else:
				_circle_center = sensed
			debug_est = _circle_center
			_next_center_update = _circle_time + period * 0.9
	_circle_center += field.drift_velocity(_pos2()) * dt

	# L1-Lenkung (Park/Deyst/How): Referenzpunkt auf dem Sollkreis im Abstand L1,
	# Querbeschleunigung a = 2 V² sin(eta) / L1, daraus die Querneigung.
	var r0 := _turn_radius()
	var va := m.velocity - m.air_velocity
	var vh := Vector2(va.x, va.z)
	var vlen := maxf(vh.length(), 10.0)
	var l1 := r0 * l1_factor
	var p := _pos2()
	var cdist := maxf(p.distance_to(_circle_center), 0.1)
	var to_c := (_circle_center - p) / cdist
	var ref: Vector2
	if absf(cdist - r0) < l1 and l1 < cdist + r0:
		var a_ := (l1 * l1 - r0 * r0 + cdist * cdist) / (2.0 * cdist)
		var h_ := sqrt(maxf(l1 * l1 - a_ * a_, 0.0))
		var base_pt := p + to_c * a_
		var perp := Vector2(-to_c.y, to_c.x)
		var q1 := base_pt + perp * h_
		var q2 := base_pt - perp * h_
		# Umlaufrichtung: Rechtskreis = im Uhrzeigersinn (Norden oben)
		var er := -to_c
		var tang := Vector2(-er.y, er.x) if _circle_dir > 0.0 else Vector2(er.y, -er.x)
		ref = q1 if (q1 - p).dot(tang) > (q2 - p).dot(tang) else q2
	elif cdist > r0:
		ref = _circle_center - to_c * r0 * 0.3
	else:
		var er2 := -to_c
		ref = p + (Vector2(-er2.y, er2.x) if _circle_dir > 0.0 else Vector2(er2.y, -er2.x)) * l1
	var dref := ref - p
	var eta := wrapf(atan2(dref.x, -dref.y) - atan2(vh.x, -vh.y), -PI, PI)
	var acc := 2.0 * vlen * vlen * sin(eta) / l1
	var bank_cmd := clampf(atan(acc / 9.81), -deg_to_rad(58.0), deg_to_rad(58.0))
	var base := deg_to_rad(float(pers.bank))
	_circle_bank = move_toward(_circle_bank, bank_cmd * _circle_dir, deg_to_rad(40.0) * dt)
	ap.target_bank = _circle_dir * _circle_bank
	var v := _circle_speed(base + deg_to_rad(4.0))
	if pers.get("wobble", false):
		v *= 1.0 + sin(_time * 0.3) * 0.06
	ap.target_ias = v
	# im Kreis: Klappe nach Auftriebsbeiwert
	if m.params.has_flaps and not _flap_lazy:
		ap.target_flap = _circling_flap()
	else:
		ap.target_flap = m.params.neutral_flap
	ap.target_airbrake = 0.0

	# Steigen der letzten 30 s
	var climb := 0.0
	if _height_log.size() > 2:
		var a := _height_log[0]
		var b := _height_log[_height_log.size() - 1]
		if b.x - a.x > 5.0:
			climb = (b.y - a.y) / (b.x - a.x)
	status = "kreist, %+.1f m/s" % climb

	var leave := false
	var top: float = field.weather.cloud_base - float(pers.top_margin)
	if prestart or start_run:
		top = minf(field.weather.cloud_base - 60.0, start_limit - 80.0)
	if _guided():
		if _circle_time > _air_check:
			_air_check = _circle_time + 3.0
			_air_cap = guide.cap(_circle_center, m.position.y)
			# der Kreis driftet: in 40 s nicht drin sein
			if _agl() > 350.0 and guide.closed(_circle_center + field.weather.wind_at(_circle_center, m.position.y) * 40.0, m.position.y) \
					and not guide.closed(_pos2(), m.position.y):
				leave = true
		top = minf(top, _air_cap - 90.0)
	if m.position.y > top:
		leave = true
	elif _circle_time > 50.0 and climb < -0.2:
		leave = true
	elif _circle_time > 50.0 and not prestart:
		var mc_now := _effective_mc()
		if climb < maxf(mc_now * float(pers.leave_frac), 0.15):
			leave = true
	elif _circle_time > 45.0 and climb < 0.25 and _agl() > float(pers.safety_agl):
		leave = true
	if _clearance(NAN, 800.0) < 150.0 and climb < 0.3 and _circle_time > 20.0:
		_begin_landing()
		return
	if _circle_terrain_tight():
		leave = true    # Kreis würde den Hang streifen
	if leave:
		if _circle_time > 40.0 and climb > 0.2:
			_climb_estimate = lerpf(_climb_estimate, climb, 0.35)
		_avoid.append(Vector3(_circle_center.x, _circle_center.y, _time + 150.0))
		state = State.CRUISE
		_straight_time = 0.0
		_target = null
		_decide_t = 0.0


## Ragt Gelände in den Kreis hinein? (Ring etwas größer als der Kreisdurchmesser)
func _circle_terrain_tight() -> bool:
	var r := _turn_radius() * 2.3 + 40.0
	var p := _pos2()
	var lim := model.position.y - 70.0
	for k in 10:
		var a := TAU * float(k) / 10.0
		if terrain.height_at(p.x + cos(a) * r, p.y + sin(a) * r) > lim:
			return true
	return terrain.height_at(p.x, p.y) > lim
	

func _strongest_thermal_near(c: Vector2) -> Thermal:
	var best: Thermal = null
	var bw := 0.3
	var y := model.position.y
	var gh := terrain.height_at(c.x, c.y)
	for th in field.thermals_near(c, 1800.0):
		var tc := th.center_at(y, field.weather)
		if tc.distance_to(c) > 350.0:
			continue
		var w := th.lift_at(Vector3(tc.x, y, tc.y), gh, field.weather)
		if w > bw:
			bw = w
			best = th
	return best


func _circling_flap() -> int:
	var p := model.params
	var q := 0.5 * Atmosphere.RHO0 * ap.target_ias * ap.target_ias
	var cl_req := p.weight() / (q * p.wing_area) / maxf(cos(ap.target_bank), 0.4)
	return _circling_flap_for_cl(cl_req)


func _circling_flap_for_cl(cl_req: float) -> int:
	var p := model.params
	var best := p.neutral_flap
	var bd := INF
	for f in polar.usable_flaps():
		var d := absf(p.flap_cl_opt[f] - cl_req)
		if d < bd:
			bd = d
			best = f
	return best


# ------------------------------------------------------------------
# Landung
# ------------------------------------------------------------------

func _over_field() -> bool:
	var af := terrain.nearest_airfield(_pos2())
	return not af.is_empty() and _pos2().distance_to(Vector2(af.pos.x, af.pos.z)) < 2000.0


## Nach dem Ziel: an diesem Flugplatz landen (Platzrunde, kein Kreisen mehr)
func land_at(af: Dictionary) -> void:
	forced_land = true
	state = State.LANDING
	_field_approach(af)
	ap.target_vs = NAN
	ap.target_pitch = NAN


func _field_approach(af: Dictionary) -> void:
	var ap2 := Vector2(af.pos.x, af.pos.z)
	var h := deg_to_rad(float(af.heading))
	_land_dir = Vector2(sin(h), -cos(h))
	# gegen den Wind landen
	if _land_dir.dot(field.weather.wind_at(_pos2(), af.pos.y)) > 0.0:
		_land_dir = -_land_dir
	_land_point = ap2 - _land_dir * 350.0


func _begin_landing() -> void:
	state = State.LANDING
	var p := _pos2()
	var af := terrain.nearest_airfield(p)
	var reachable := false
	if not af.is_empty():
		var ap2 := Vector2(af.pos.x, af.pos.z)
		var need := p.distance_to(ap2) / 22.0 + 80.0
		reachable = model.position.y - af.pos.y > need
		if reachable:
			_field_approach(af)
	if not reachable:
		# Außenlandung: ebene, freie Fläche voraus suchen, gegen den Wind
		var wind := field.weather.wind_at(_pos2(), model.position.y)
		_land_dir = -wind.normalized() if wind.length() > 1.0 else Vector2(model.forward().x, model.forward().z).normalized()
		var fwd := Vector2(model.velocity.x, model.velocity.z).normalized()
		var best := p + fwd * 900.0
		var bs := INF
		var reach_out := clampf(_agl() * 12.0, 600.0, 3500.0)
		for k in 160:
			var c := p + fwd.rotated(_rng.randf_range(-2.2, 2.2)) * _rng.randf_range(400.0, reach_out)
			# eben, frei, und nicht höher als der eigene Gleitweg erlaubt
			# Feld beurteilen wie ein Pilot: Bewuchs, Gefälle in Landerichtung, Umgebung eben
			# die ganze Landestrecke muss passen (Aufsetzen streut, dazu der Ausrollweg)
			var suit := 1.0
			for off: float in [-300.0, -150.0, 0.0, 150.0, 300.0]:
				var q := c + _land_dir * off
				suit = minf(suit, float(terrain.field_rating(q.x, q.y, _land_dir).suit))
			var s := (1.0 - suit) * 3.0 + terrain.gradient(c.x, c.y, 250.0).length() * 10.0
			# Anflugweg frei? Gelände unter dem Gleitpfad (1:7) zum Aufsetzpunkt
			var ch := terrain.height_at(c.x, c.y)
			for back: float in [250.0, 500.0, 800.0]:
				var q := c - _land_dir * back
				if terrain.height_at(q.x, q.y) > ch + back / 7.0 - 15.0:
					s += 2.0
			# bergauf landen staucht die Nase in den Hang
			s += maxf(terrain.gradient(c.x, c.y, 120.0).dot(_land_dir) - 0.04, 0.0) * 40.0
			s += maxf(terrain.height_at(c.x, c.y) + p.distance_to(c) / 15.0 - model.position.y, 0.0) * 0.05
			if s < bs:
				bs = s
				best = c
		_land_point = best


func _landing(_dt: float) -> void:
	var m := model
	if _agl() > 520.0 and not m.on_ground and not forced_land:
		# doch wieder hoch genug (z. B. über einem Tal): weiter suchen
		state = State.CRUISE
		_straight_time = 0.0
		_target = null
		ap.target_vs = NAN
		return
	var p := _pos2()
	var to_td := _land_point - p
	var dist := to_td.length()
	var agl := _agl()
	# Anflug: Punkt auf der verlängerten Landerichtung, abhängig von der Höhe
	var back := clampf(agl * 7.0, 0.0, 2500.0)
	var aim := _land_point - _land_dir * back
	if p.distance_to(aim) < 250.0 or agl < 60.0:
		aim = _land_point + _land_dir * 300.0
	var to := aim - p
	var hdg := rad_to_deg(atan2(to.x, -to.y))
	var max_bank := 30.0 if agl > 60.0 else (10.0 if agl > 12.0 else 3.0)
	ap.target_bank = ap.bank_for_heading(hdg, max_bank)
	var has_l := m.params.flap_names[m.params.flap_count() - 1] == "L"
	ap.target_flap = m.params.flap_count() - 1 if (has_l and agl < 250.0) else m.params.neutral_flap
	# Anflug etwa 1,3-fache Abrissfahrt plus Zuschlag, zum Aufsetzen langsamer
	# Fahrtzuschlag: halbe Windgeschwindigkeit (Windgradient nimmt beim Abfangen Fahrt weg)
	var vapp := maxf(polar.stall_speed(m.params.neutral_flap) * 1.35, 80.0 / 3.6) \
		+ minf(field.weather.wind_at(_pos2(), m.position.y).length() * 0.5, 5.0)
	ap.target_ias = vapp if agl > 15.0 else (vapp * 0.92 if agl > 4.0 else vapp * 0.8)
	# über den Aufsetzpunkt hinaus: nicht mehr strecken, sondern runter
	var past := (p - _land_point).dot(_land_dir) > 0.0
	var desired := 2.0 if past else dist / 9.0 + 5.0
	var brake := clampf((agl - desired) / 40.0 + 0.4, 0.0, 1.0)
	ap.target_vs = NAN
	if agl < 10.0:
		# Abfangen mit den Klappen, die man hat (nicht einfahren: sonst schwebt man weit)
		brake = clampf(brake, 0.3, 0.8)
		ap.target_vs = -maxf(agl * 0.3, 0.3)
	if m.on_ground:
		brake = 1.0
		ap.target_vs = NAN
		ap.target_ias = 0.0
	ap.target_airbrake = brake
	status = "Landeanflug" if not m.on_ground else "ausrollen"
	# doch noch Thermik gefunden?
	if agl > 180.0 and _netto > 1.6 and not m.on_ground and not forced_land:
		_enter_circle()
