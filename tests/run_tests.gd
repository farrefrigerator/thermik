extends SceneTree
## Automatisierte Tests der Flugphysik, Polare, Thermik und KI-Grundfunktionen.
## Aufruf:  godot --headless --path . -s tests/run_tests.gd

var _pass := 0
var _fail := 0
var _current := ""


func _initialize() -> void:
	var tests := [
		"test_polar_racer", "test_polar_club", "test_flaps_shift_polar", "test_speed_to_fly",
		"test_steady_glide_matches_polar", "test_stick_free_stability", "test_stall",
		"test_hands_off_with_assist", "test_airbrakes", "test_turn_costs_energy", "test_energy_exchange",
		"test_wind_drift", "test_timestep_independence", "test_random_inputs_robust",
		"test_thermal_profile", "test_thermal_drifts_with_wind", "test_circling_in_thermal_climbs", "test_ridge_lift",
		"test_terrain_consistency", "test_landing", "test_ai_glides_to_target",
		"test_ridge_task", "test_ai_ridge_soaring", "test_weather_sounding", "test_cloud_streets", "test_overdevelopment_showers", "test_convergence_line", "test_lee_waves", "test_ballast", "test_wind_estimate", "test_race_rules", "test_field_rating", "test_flight_stats",
		"test_gear", "test_winch_launch", "test_aerotow", "test_ai_lands_after_finish", "test_landing_required", "test_flarm", "test_custom_task", "test_grand_prix", "test_free_score", "test_badges", "test_flight_feel", "test_fields", "test_key_migration", "test_tow_takeoff", "test_tow_air_mass", "test_nrw_map", "test_thermal_area", "test_far_from_origin", "test_places",
		"test_trim_key", "test_navigator", "test_relief_lift", "test_motor", "test_motor_scoring", "test_low_pass", "test_gate_runs", "test_flex", "test_key_pitch", "test_flare_keys", "test_flare_keys2", "test_flare_limits", "test_flare_escape", "test_slope_landing", "test_rollout", "test_mouse_landing", "test_key_groups", "test_bladder", "test_pass_and_land", "test_soaring_computer", "test_fai_area", "test_aat_points", "test_airspace_data", "test_airspace_warning", "test_airspace_release", "test_motor_home",
		"test_new_types", "test_wing_soil", "test_day_course", "test_cold_front", "test_power_lines", "test_low_courses", "test_ridge_hour", "test_flight_track", "test_airspace_guide", "test_flight_review",
	]
	# --part=i/n: nur jeder n-te Test (für mehrere Prozesse nebeneinander, tests/run_all.sh),
	# --only=name,name: nur diese
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			var q := a.substr(7).split("/")
			var all := tests.duplicate()
			tests = []
			for i in all.size():
				if i % int(q[1]) == int(q[0]):
					tests.append(all[i])
		elif a.begins_with("--only="):
			tests = Array(a.substr(7).split(","))
	for t in tests:
		_current = t
		var before := _fail
		var n := _pass + _fail
		var ms := Time.get_ticks_msec()
		call(t)
		check(_pass + _fail > n, "Test hat nichts geprüft")
		print(("  ok    " if _fail == before else "  FEHLER ") + t + "  (%.1f s)" % ((Time.get_ticks_msec() - ms) / 1000.0))
	print("\n%d Prüfungen bestanden, %d fehlgeschlagen" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("    [%s] %s" % [_current, msg])


func in_range(x: float, lo: float, hi: float, what: String) -> void:
	check(x >= lo and x <= hi, "%s = %.3f (erwartet %.3f bis %.3f)" % [what, x, lo, hi])


# ------------------------------------------------------------------
# Hilfen
# ------------------------------------------------------------------

func make_model(p: GliderParams = null, alt := 2000.0, ias_kmh := 100.0) -> FlightModel:
	var m := FlightModel.new(p if p != null else GliderParams.racer_15m())
	m.reset(Vector3(0, alt, 0), 0.0, ias_kmh / 3.6)
	return m


## Fliegt mit Autopilot und misst Sinken/Gleitzahl über die Messzeit.
func fly(m: FlightModel, ap: Autopilot, settle: float, measure: float) -> Dictionary:
	var dt := 1.0 / 120.0
	var t := 0.0
	while t < settle:
		ap.update(dt)
		m.step(dt)
		t += dt
	var h0 := m.position.y
	var p0 := m.position
	var e0 := m.energy_height()
	t = 0.0
	var ias_sum := 0.0
	var k := 0
	while t < measure:
		ap.update(dt)
		m.step(dt)
		t += dt
		ias_sum += m.ias
		k += 1
	var dist := Vector2(m.position.x - p0.x, m.position.z - p0.z).length()
	var sink := (h0 - m.position.y) / measure
	var esink := (e0 - m.energy_height()) / measure
	return {"sink": sink, "esink": esink, "dist": dist, "ld": dist / maxf(h0 - m.position.y, 0.01),
		"ias": ias_sum / k}


# ------------------------------------------------------------------
# Polare
# ------------------------------------------------------------------

func test_polar_racer() -> void:
	var pol := Polar.new(GliderParams.racer_15m())
	var bg := pol.best_glide()
	var ms := pol.min_sink()
	in_range(bg.y, 38.0, 48.0, "beste Gleitzahl")
	in_range(bg.x * 3.6, 85.0, 120.0, "Fahrt bester Gleitzahl km/h")
	in_range(ms.y, 0.5, 0.75, "geringstes Sinken m/s")
	in_range(ms.x * 3.6, 68.0, 95.0, "Fahrt geringsten Sinkens km/h")
	in_range(pol.best_sink_at(200.0 / 3.6), 1.8, 3.5, "Sinken bei 200 km/h")
	in_range(pol.stall_speed(2) * 3.6, 62.0, 80.0, "Abrissfahrt neutral km/h")
	check(pol.stall_speed(4) < pol.stall_speed(0), "positive Klappen senken die Mindestfahrt")


func test_polar_club() -> void:
	var pol := Polar.new(GliderParams.club_class())
	var bg := pol.best_glide()
	in_range(bg.y, 30.0, 38.0, "Clubklasse beste Gleitzahl")
	check(bg.y < Polar.new(GliderParams.racer_15m()).best_glide().y - 4.0, "Clubklasse deutlich schlechter")


func test_flaps_shift_polar() -> void:
	var pol := Polar.new(GliderParams.racer_15m())
	check(pol.sink(80.0 / 3.6, 4) < pol.sink(80.0 / 3.6, 0), "bei 80 km/h ist +2 besser als -2")
	check(pol.sink(190.0 / 3.6, 0) < pol.sink(190.0 / 3.6, 4), "bei 190 km/h ist -2 besser als +2")
	check(pol.sink(110.0 / 3.6, 2) <= pol.sink(110.0 / 3.6, 4), "bei 110 km/h ist 0 mindestens so gut wie +2")
	check(pol.best_flap(80.0 / 3.6) > pol.best_flap(180.0 / 3.6), "beste Stufe wandert mit der Fahrt nach negativ")
	# Landestufe: viel Widerstand
	check(pol.sink(100.0 / 3.6, 5) > pol.sink(100.0 / 3.6, 2) * 1.3, "Landestellung erhöht das Sinken deutlich")


func test_speed_to_fly() -> void:
	var pol := Polar.new(GliderParams.racer_15m())
	var s0 := pol.speed_to_fly(0.0)
	var s2 := pol.speed_to_fly(2.0)
	var s4 := pol.speed_to_fly(4.0)
	check(s2.x > s0.x and s4.x > s2.x, "Sollfahrt steigt mit dem MacCready-Wert (%.0f/%.0f/%.0f km/h)" % [s0.x * 3.6, s2.x * 3.6, s4.x * 3.6])
	check(s4.y < s0.y, "bei hohem MC negativere Klappen")
	var sink_air := pol.speed_to_fly(1.0, -2.0)
	check(sink_air.x > pol.speed_to_fly(1.0, 0.0).x, "im Fallen schneller fliegen")


# ------------------------------------------------------------------
# Flugmodell
# ------------------------------------------------------------------

func test_steady_glide_matches_polar() -> void:
	var m := make_model()
	var ap := Autopilot.new(m)
	ap.target_ias = 100.0 / 3.6
	ap.target_flap = 2
	var r := fly(m, ap, 60.0, 60.0)
	var pol := Polar.new(m.params)
	var expected := pol.sink(r.ias, 2) * sqrt(Atmosphere.RHO0 / m.density)
	in_range(r.ias * 3.6, 97.0, 103.0, "gehaltene Fahrt km/h")
	in_range(r.sink / expected, 0.9, 1.12, "Sinken Simulation / Polare")
	in_range(r.ld, 36.0, 48.0, "Gleitzahl im Flug")


func test_stick_free_stability() -> void:
	var m := make_model(null, 2000.0, 100.0)
	var dt := 1.0 / 120.0
	var vmin := 999.0
	var vmax := 0.0
	for i in int(600.0 / dt):
		m.step(dt)
		if i * dt > 20.0:
			vmin = minf(vmin, m.ias)
			vmax = maxf(vmax, m.ias)
	check(is_finite(m.position.y), "Position endlich")
	in_range(vmin * 3.6, 68.0, 130.0, "min. Fahrt ohne Steuereingabe")
	in_range(vmax * 3.6, 80.0, 140.0, "max. Fahrt ohne Steuereingabe")
	check(absf(rad_to_deg(m.bank())) < 45.0, "keine Steilspirale ohne Eingabe (Querlage %.0f°)" % rad_to_deg(m.bank()))


## Losgelassener Knüppel mit Seitenruder-Assistent in böiger Thermikluft:
## keine Steilspirale, Fahrt bleibt im Rahmen.
func test_hands_off_with_assist() -> void:
	var env := make_env()
	var m := FlightModel.new(GliderParams.racer_15m())
	m.air_sampler = (env.field as ThermalField).air_velocity
	m.reset(Vector3(0, (env.terrain as Terrain).height_at(0, 0) + 1200.0, 0), 0.5, 95.0 / 3.6)
	var dt := 1.0 / 120.0
	var bmax := 0.0
	var vmax := 0.0
	for i in int(300.0 / dt):
		m.cmd_aileron = 0.0
		m.cmd_elevator = 0.0
		m.cmd_rudder = PlayerController.assisted_rudder(m, 0.0, 0.0)
		m.step(dt)
		(env.field as ThermalField).update(dt)
		if i * dt > 10.0:
			bmax = maxf(bmax, absf(rad_to_deg(m.bank())))
			vmax = maxf(vmax, m.ias * 3.6)
	check(bmax < 40.0, "ohne Eingabe keine Steilspirale (max. Querlage %.0f°)" % bmax)
	check(vmax < 150.0, "ohne Eingabe keine Fahrtzunahme (max. %.0f km/h)" % vmax)


func test_stall() -> void:
	var m := make_model(null, 2000.0, 90.0)
	var dt := 1.0 / 120.0
	var max_stall := 0.0
	var max_alpha := 0.0
	var h0 := m.position.y
	for i in int(20.0 / dt):
		m.cmd_elevator = 1.0
		m.step(dt)
		max_stall = maxf(max_stall, m.stall)
		max_alpha = maxf(max_alpha, m.alpha)
	check(max_stall > 0.5, "voll gezogen reißt die Strömung ab (max. %.2f)" % max_stall)
	check(m.position.y < h0, "Höhenverlust im überzogenen Flug")
	check(m.ias < 80.0, "kein unkontrolliertes Beschleunigen (%.0f km/h)" % (m.ias * 3.6))
	# Erholung: loslassen
	for i in int(20.0 / dt):
		m.cmd_elevator = 0.0
		m.step(dt)
	check(m.stall < 0.1, "Strömung legt sich nach Nachlassen wieder an")


func test_airbrakes() -> void:
	var m := make_model()
	var ap := Autopilot.new(m)
	ap.target_ias = 100.0 / 3.6
	ap.target_flap = 2
	ap.target_airbrake = 1.0
	var r := fly(m, ap, 40.0, 40.0)
	in_range(r.ld, 5.0, 14.0, "Gleitzahl mit voll ausgefahrenen Bremsklappen")
	in_range(r.ias * 3.6, 92.0, 108.0, "Fahrt mit Bremsklappen gehalten")


func test_turn_costs_energy() -> void:
	var m := make_model(null, 2000.0, 95.0)
	var ap := Autopilot.new(m)
	ap.target_ias = 95.0 / 3.6
	ap.target_flap = 3
	var straight := fly(m, ap, 40.0, 40.0)
	ap.target_bank = deg_to_rad(45.0)
	var turn := fly(m, ap, 30.0, 40.0)
	in_range(rad_to_deg(m.bank()), 40.0, 50.0, "gehaltene Querneigung")
	in_range(m.load_factor, 1.3, 1.55, "Lastvielfaches im 45°-Kreis")
	in_range(turn.sink / straight.sink, 1.4, 2.3, "Sinkverhältnis Kreis/Gerade")
	check(absf(rad_to_deg(m.beta)) < 3.0, "koordinierter Kreis (Schiebewinkel %.1f°)" % rad_to_deg(m.beta))


func test_energy_exchange() -> void:
	var m := make_model(null, 1500.0, 200.0)
	var ap := Autopilot.new(m)
	ap.target_ias = 200.0 / 3.6
	ap.target_flap = 0
	fly(m, ap, 20.0, 0.1)
	var h0 := m.position.y
	var v0 := m.tas
	var dt := 1.0 / 120.0
	var hmax := h0
	var v_at_max := v0
	for i in int(15.0 / dt):
		m.cmd_elevator = 0.45 - m.elevator_trim
		m.cmd_aileron = -0.9 * m.omega.x - 2.0 * m.bank()
		m.step(dt)
		if m.position.y > hmax:
			hmax = m.position.y
			v_at_max = m.tas
	var ideal := (v0 * v0 - v_at_max * v_at_max) / (2.0 * 9.80665)
	check(ideal > 50.0, "Fahrt wurde abgebaut")
	in_range((hmax - h0) / ideal, 0.75, 1.0, "Höhengewinn / ideale Energieumwandlung")


func test_wind_drift() -> void:
	var m := make_model()
	m.air_sampler = func(_p: Vector3) -> Vector3: return Vector3(0, 0, 10.0)  # Wind nach Süden = Gegenwind
	var ap := Autopilot.new(m)
	ap.target_ias = 100.0 / 3.6
	var r := fly(m, ap, 30.0, 30.0)
	in_range(r.ias * 3.6, 97.0, 103.0, "Fahrt im Wind unverändert")
	var air_h := Vector2(m.velocity.x, m.velocity.z - 10.0).length()
	in_range(m.ground_speed(), air_h - 10.5, air_h - 9.5, "Grundgeschwindigkeit im Gegenwind (Luft horizontal %.1f, Kurs %.0f°)" % [air_h, m.heading_deg()])


func test_timestep_independence() -> void:
	var results: Array[float] = []
	for dt in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0]:
		var m := make_model()
		var ap := Autopilot.new(m)
		ap.target_ias = 110.0 / 3.6
		var t := 0.0
		while t < 60.0:
			ap.update(dt)
			m.step(dt)
			t += dt
		results.append(m.position.y)
	check(absf(results[0] - results[2]) < 4.0 and absf(results[1] - results[2]) < 4.0,
		"Ergebnis unabhängig von der Bildrate (%.1f / %.1f / %.1f m)" % [results[0], results[1], results[2]])


func test_random_inputs_robust() -> void:
	var m := make_model(null, 4000.0, 100.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var dt := 1.0 / 120.0
	var vmax := 0.0
	for i in int(300.0 / dt):
		if i % 60 == 0:
			m.cmd_elevator = rng.randf_range(-0.5, 1.0)
			m.cmd_aileron = rng.randf_range(-1, 1)
			m.cmd_rudder = rng.randf_range(-1, 1)
			m.cmd_airbrake = rng.randf_range(0, 1) if rng.randf() < 0.3 else 0.0
			m.cmd_flap = rng.randi_range(0, 5)
		m.step(dt)
		vmax = maxf(vmax, m.velocity.length())
		if m.crashed or m.position.y < 300.0:
			m.reset(Vector3(0, 4000, 0), 0.0, 100.0 / 3.6)
	check(is_finite(m.position.x) and is_finite(m.omega.x), "Zustand bleibt endlich")
	check(vmax <= FlightModel.MAX_SPEED + 0.1, "Geschwindigkeit begrenzt")


# ------------------------------------------------------------------
# Thermik, Hang, Gelände
# ------------------------------------------------------------------

func make_env(seed_val := 7) -> Dictionary:
	var terrain := Terrain.new()
	terrain.generate(seed_val, Terrain.DEFAULT_RES)
	var weather := Weather.new()
	weather.apply_preset("normal")
	weather.time_of_day = 13.5
	var field := ThermalField.new(terrain, weather, seed_val)
	return {"terrain": terrain, "weather": weather, "field": field}


func test_thermal_profile() -> void:
	var env := make_env()
	var field: ThermalField = env.field
	var th := field.add_thermal(Vector2(0, 0), 3.0, 120.0)
	th.age = th.life * 0.5
	var gh := (env.terrain as Terrain).height_at(0, 0)
	var y := gh + 600.0
	var c := th.center_at(y, field.weather)
	var w_core := th.lift_at(Vector3(c.x, y, c.y), gh, field.weather)
	var w_edge := th.lift_at(Vector3(c.x + 120.0, y, c.y), gh, field.weather)
	var rr := th.radius_at((y - gh) / (field.weather.cloud_base - gh))
	var w_skirt := th.lift_at(Vector3(c.x + rr * 1.6, y, c.y), gh, field.weather)
	var w_out := th.lift_at(Vector3(c.x + rr * 2.6, y, c.y), gh, field.weather)
	var w_far := th.lift_at(Vector3(c.x + 800.0, y, c.y), gh, field.weather)
	in_range(w_core, 2.5, 3.1, "Steigen im Kern")
	check(w_edge < w_core * 0.75 and w_edge > -0.5, "Steigen nimmt zum Rand ab")
	check(w_skirt > 0.05 and w_skirt < w_core * 0.3, "breiter Saum mit schwachem Steigen (%.2f m/s bei 1,6 R)" % w_skirt)
	check(w_out < 0.0, "Fallen außerhalb des Bartes (%.2f m/s bei 2,6 R)" % w_out)
	var w_low := th.lift_at(Vector3(th.center_at(gh + 80.0, field.weather).x, gh + 80.0, th.center_at(gh + 80.0, field.weather).y), gh, field.weather)
	check(w_low < w_core * 0.6, "dicht am Boden schwächer (%.2f m/s)" % w_low)
	check(th.radius_at(0.9) > th.radius_at(0.2) * 1.6, "Bart wird nach oben breiter")
	check(absf(w_far) < 0.01, "weit weg kein Einfluss")
	var above := th.lift_at(Vector3(c.x, field.weather.cloud_base + 200.0, c.y), gh, field.weather)
	check(above < 0.3, "oberhalb der Basis kein Steigen")


## Sucht die Stelle stärksten Steigens in Höhe y (Gitter um guess), misst also die Luft selbst.
func _lift_peak(field: ThermalField, guess: Vector2, y: float) -> Vector2:
	var best := guess
	var bw := -INF
	for step: float in [100.0, 20.0, 5.0]:
		var c := best
		for i in range(-10, 11):
			for j in range(-10, 11):
				var p := c + Vector2(i, j) * step
				var gh := field.terrain.height_at(p.x, p.y)
				var w := field.thermal_lift(Vector3(p.x, y, p.y), gh)
				if w > bw:
					bw = w
					best = p
	return best


func test_thermal_drifts_with_wind() -> void:
	var env := make_env()
	var field: ThermalField = env.field
	var weather: Weather = env.weather
	weather.day_cycle = false
	weather.time_of_day = 14.0
	weather.wind_speed = 8.0
	weather.wind_from_deg = 270.0     # Westwind: Luft zieht nach Osten (+x)
	field.clear()
	var th := field.add_thermal(Vector2(-2000, 0), 3.0, 140.0)
	th.life = 5000.0
	th.age = 1000.0
	var y := weather.cloud_base * 0.5
	var p0 := _lift_peak(field, th.center_at(y, weather), y)
	var cloud0 := th.center_at(weather.cloud_base, weather)
	var t := 300.0
	var dt := 0.5
	for i in int(t / dt):
		field.update(dt)
	var p1 := _lift_peak(field, th.center_at(y, weather), y)
	var moved := p1 - p0
	var expect := field.drift_velocity() * t
	check(moved.x > 1500.0, "Aufwind wandert mit dem Wind nach Osten (%.0f m in %.0f s)" % [moved.x, t])
	check(moved.distance_to(expect) < 150.0, "Versatz = Windversatz (gemessen %s, erwartet %s)" % [moved, expect])
	in_range(absf(moved.y), 0.0, 100.0, "kein Versatz quer zum Wind (m)")
	# Wolke zieht mit dem Bart, nicht getrennt davon
	var cloud1 := th.center_at(weather.cloud_base, weather)
	check((cloud1 - cloud0).distance_to(moved) < 150.0, "Wolke zieht genauso weit wie der Aufwind")
	# Säule neigt sich windabwärts: oben weiter östlich als unten
	var lo := _lift_peak(field, th.center_at(th.ground_h + 300.0, weather), th.ground_h + 300.0)
	var hi := _lift_peak(field, th.center_at(weather.cloud_base - 150.0, weather), weather.cloud_base - 150.0)
	check(hi.x - lo.x > 100.0, "Säule neigt sich windabwärts (%.0f m)" % (hi.x - lo.x))
	# Grundhöhe folgt dem Gelände unter der gewanderten Quelle (lange Wanderung übers Hügelland)
	var gh_start := th.ground_h
	for i in int(1500.0 / dt):
		field.update(dt)
	var gh_now := field.terrain.height_at(th.source.x, th.source.y)
	in_range(absf(th.ground_h - gh_now), 0.0, 40.0, "Grundhöhe nach %.0f km Wanderung (Abweichung m, Gelände %.0f -> %.0f m)" % [(th.source.x + 2000.0) / 1000.0, gh_start, gh_now])


func test_circling_in_thermal_climbs() -> void:
	var env := make_env()
	var field: ThermalField = env.field
	var terrain: Terrain = env.terrain
	field.clear()
	var th := field.add_thermal(Vector2(0, 0), 3.5, 140.0)
	th.age = th.life * 0.4
	var gh := terrain.height_at(0, 0)
	var m := FlightModel.new(GliderParams.racer_15m())
	m.air_sampler = field.air_velocity
	m.ground_sampler = terrain.height_at
	var start_y := gh + 700.0
	var c := th.center_at(start_y, field.weather)
	m.reset(Vector3(c.x - 75.0, start_y, c.y), 0.0, 90.0 / 3.6)
	# Der KI-Pilot (Thermikprofi) soll den Bart selbst finden, einkreisen und zentrieren
	m.reset(Vector3(c.x - 400.0, start_y, c.y + 300.0), 50.0 * PI / 180.0, 100.0 / 3.6)
	var pilot := AIPilot.new(m, AIPilot.personality("expert"), field, terrain, 5)
	pilot.set_goal(Vector2(c.x + 5000.0, c.y - 4000.0))
	var dt := 1.0 / 60.0
	for i in int(60.0 / dt):
		pilot.update(dt)
		m.step(dt)
		field.update(dt)
	check(pilot.is_circling(), "KI kreist im Bart (Zustand: %s)" % pilot.status)
	var h0 := m.position.y
	for i in int(60.0 / dt):
		pilot.update(dt)
		m.step(dt)
		field.update(dt)
	var climb := (m.position.y - h0) / 60.0
	in_range(climb, 0.5, 3.0, "mittleres Steigen der KI im 3,5-m/s-Bart")
	var m2 := FlightModel.new(GliderParams.racer_15m())
	m2.air_sampler = field.air_velocity
	m2.reset(Vector3(c.x + 1500.0, start_y, c.y + 1500.0), 0.0, 90.0 / 3.6)
	var ap2 := Autopilot.new(m2)
	ap2.target_ias = 88.0 / 3.6
	ap2.target_bank = deg_to_rad(42.0)
	var h2 := m2.position.y
	for i in int(60.0 / dt):
		ap2.update(dt)
		m2.step(dt)
	check(m2.position.y < h2, "Kreisen ohne Thermik kostet Höhe")


func test_ridge_lift() -> void:
	var env := make_env()
	var terrain: Terrain = env.terrain
	var weather: Weather = env.weather
	weather.wind_speed = 10.0
	weather.wind_from_deg = 270.0  # Westwind
	var field: ThermalField = env.field
	field.clear()
	# Westhang suchen: Gelände steigt nach Osten an
	var best := Vector2.ZERO
	var best_slope := 0.0
	for i in 4000:
		var x := randf_range(-20000, 20000)
		var z := randf_range(-20000, 20000)
		var g := terrain.gradient(x, z, 60.0)
		if g.x > best_slope:
			best_slope = g.x
			best = Vector2(x, z)
	check(best_slope > 0.15, "Gelände hat Hänge (Steigung %.2f)" % best_slope)
	var gh := terrain.height_at(best.x, best.y)
	var w := field.ridge_lift(Vector3(best.x, gh + 60.0, best.y))
	check(w > 0.8, "Hangaufwind an der Luvseite (%.2f m/s)" % w)
	var w_hi := field.ridge_lift(Vector3(best.x, gh + 1500.0, best.y))
	check(w_hi < w * 0.3, "Hangaufwind nimmt mit der Höhe ab")
	weather.wind_from_deg = 90.0
	var w_lee := field.ridge_lift(Vector3(best.x, gh + 60.0, best.y))
	check(w_lee < 0.0, "Lee: Abwind (%.2f m/s)" % w_lee)


func test_terrain_consistency() -> void:
	var terrain := Terrain.new()
	terrain.generate(3, Terrain.DEFAULT_RES)
	var hmin := INF
	var hmax := -INF
	for i in 2000:
		var x := randf_range(-120000, 120000)
		var z := randf_range(-120000, 120000)
		var h := terrain.height_at(x, z)
		hmin = minf(hmin, h)
		hmax = maxf(hmax, h)
	check(hmax - hmin > 600.0, "Gelände hat Relief (%.0f bis %.0f m)" % [hmin, hmax])
	check(terrain.airfields.size() >= 4, "mindestens vier Flugplätze")
	for af in terrain.airfields:
		var pos: Vector3 = af.pos
		var d := absf(terrain.height_at(pos.x, pos.z) - pos.y)
		check(d < 1.0, "Flugplatz %s eben (%.2f m)" % [af.name, d])
		var g := terrain.gradient(pos.x + 200.0, pos.z, 30.0)
		check(g.length() < 0.03, "Piste %s flach" % af.name)


func test_landing() -> void:
	var terrain := Terrain.new()
	terrain.generate(3, Terrain.DEFAULT_RES)
	var af: Dictionary = terrain.airfields[0]
	var pos: Vector3 = af.pos
	var m := FlightModel.new(GliderParams.racer_15m())
	m.ground_sampler = terrain.height_at
	var hdg: float = af.heading
	var dir := Vector3(sin(deg_to_rad(hdg)), 0, -cos(deg_to_rad(hdg)))
	m.reset(pos - dir * 500.0 + Vector3(0, 40.0, 0), deg_to_rad(hdg), 95.0 / 3.6)
	var ap := Autopilot.new(m)
	var dt := 1.0 / 120.0
	var touched_box := [false]   # Lambdas fangen lokale Variablen als Kopie
	m.touched_down.connect(func(_v: float) -> void: touched_box[0] = true)
	for i in int(90.0 / dt):
		var agl := m.agl
		ap.target_ias = 95.0 / 3.6
		ap.target_airbrake = 0.6 if agl > 10.0 else 0.25
		ap.target_vs = -maxf(agl * 0.3, 0.3) if agl < 10.0 else NAN
		if m.on_ground:
			ap.target_airbrake = 1.0
		ap.update(dt)
		m.step(dt)
		if m.stopped or m.crashed:
			break
	check(touched_box[0], "Flugzeug setzt auf")
	check(not m.crashed, "Landung ohne Bruch (%s)" % m.crash_reason)
	check(m.stopped, "Flugzeug kommt zum Stehen")


# ------------------------------------------------------------------
# KI
# ------------------------------------------------------------------

func test_ai_glides_to_target() -> void:
	var env := make_env()
	var terrain: Terrain = env.terrain
	var field: ThermalField = env.field
	var m := FlightModel.new(GliderParams.racer_15m())
	m.air_sampler = field.air_velocity
	m.ground_sampler = terrain.height_at
	var hp: Vector3 = terrain.home_field().pos
	var goal := Vector2(hp.x + 6000.0, hp.z - 6000.0)
	var start := hp + Vector3(0, 1500.0, 0)
	m.reset(start, 0.0, 100.0 / 3.6)
	var pilot := AIPilot.new(m, AIPilot.personality("expert"), field, terrain, 5)
	pilot.set_goal(goal)
	var d_min := INF
	var dt := 1.0 / 60.0
	var d0 := Vector2(m.position.x, m.position.z).distance_to(goal)
	var best_climb := 0.0
	var circle_h0 := NAN
	for i in int(540.0 / dt):
		pilot.update(dt)
		m.step(dt)
		field.update(dt)
		# Höhengewinn je Kreisphase messen
		if pilot.is_circling():
			if is_nan(circle_h0):
				circle_h0 = m.position.y
			best_climb = maxf(best_climb, m.position.y - circle_h0)
		else:
			circle_h0 = NAN
		d_min = minf(d_min, Vector2(m.position.x, m.position.z).distance_to(goal))
		if m.crashed or m.on_ground:
			break
	var d1 := Vector2(m.position.x, m.position.z).distance_to(goal)
	check(not m.crashed, "KI stürzt nicht ab (%s)" % m.crash_reason)
	var climbed := best_climb > 80.0 or m.position.y > start.y - 200.0
	check(d_min < 1200.0, "KI erreicht das Ziel (Start %.0f m entfernt, am nächsten %.0f m, am Ende %.0f m)" % [d0, d_min, d1])
	check(climbed, "KI findet einen Bart und steigt darin (bester Höhengewinn %.0f m, Höhe %.0f -> %.0f m)" % [best_climb, start.y, m.position.y])


## Spielwelt wie im Spiel (Seed 4) mit Hangflugstrecke und windigem Wetter
func make_ridge_env() -> Dictionary:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var task: Task = Task.build_ridge_tasks(terrain)[0]
	var weather := Weather.new()
	weather.apply_preset("wind")
	weather.time_of_day = 13.0
	weather.day_cycle = false
	if task:
		weather.wind_from_deg = task.wind_from
	var field := ThermalField.new(terrain, weather, 5)
	return {"terrain": terrain, "weather": weather, "field": field, "task": task}


func test_ridge_task() -> void:
	var env := make_ridge_env()
	var task: Task = env.task
	check(task != null, "Hangflugstrecke wird erzeugt")
	if task == null:
		return
	var field: ThermalField = env.field
	var terrain: Terrain = env.terrain
	check(task.weather_hint == "wind" and task.wind_from >= 0.0, "Aufgabe bringt Wetter und Windrichtung mit")
	check(task.ridge_line.size() >= 20, "Hangkante hat genug Punkte (%d)" % task.ridge_line.size())
	in_range(task.total_distance() / 1000.0, 20.0, 60.0, "Streckenlänge (km)")
	check((task.points[0].pos as Vector2).distance_to(task.points[task.points.size() - 1].pos) < 1.0, "Start und Ziel am selben Ort (hin und zurück)")
	# Hangaufwind entlang der ganzen Kante (alle 250 m) in 200 m über Grund
	field.clear()
	var ai := AIPilot.new(FlightModel.new(GliderParams.racer_15m()), AIPilot.personality("expert"), field, terrain)
	ai.ridge_line = task.ridge_line
	var total := ai._ridge_length()
	var s := 0.0
	var sum := 0.0
	var n := 0
	var weakest := INF
	while s <= total:
		var p := ai._ridge_point(s)
		var w := field.ridge_lift(Vector3(p.x, terrain.height_at(p.x, p.y) + 200.0, p.y))
		sum += w
		n += 1
		# kurze Löcher sind normal, gemittelt über 750 m muss es tragen
		weakest = minf(weakest, w)
		s += 250.0
	var mean := sum / n
	check(mean > 1.2, "Hang trägt im Mittel kräftig (%.2f m/s)" % mean)   # große Karte: Vorberge, KI-Test unten zählt
	check(weakest > -0.5, "keine Abwindstelle auf der Kante (schwächster Punkt %.2f m/s)" % weakest)
	# Wendepunkte und Startraum liegen an der Kante
	for i in [0, 1]:
		var d := ai._ridge_project(task.points[i].pos).x
		check(d < 300.0, "Punkt %s liegt an der Kante (%.0f m)" % [task.points[i].name, d])
	check(ai._ridge_project(task.start_area()).x < 300.0, "Startraum liegt auf der Kante")


## KI fliegt die Kante entlang, ohne Thermik: muss ankommen, ohne Bruch und ohne Außenlandung
func test_ai_ridge_soaring() -> void:
	var env := make_ridge_env()
	var task: Task = env.task
	if task == null:
		check(false, "keine Hangflugstrecke")
		return
	var field: ThermalField = env.field
	var terrain: Terrain = env.terrain
	field.clear()      # nur Hangaufwind
	var m := FlightModel.new(GliderParams.racer_15m())
	m.air_sampler = field.air_velocity
	m.ground_sampler = terrain.height_at
	var p0: Vector2 = task.points[0].pos
	var tp: Vector2 = task.points[1].pos
	var d := (tp - p0).normalized()
	m.reset(Vector3(p0.x, terrain.height_at(p0.x, p0.y) + 350.0, p0.y), atan2(d.x, -d.y), 100.0 / 3.6)
	var pilot := AIPilot.new(m, AIPilot.personality("conservative"), field, terrain, 3)
	pilot.ridge_line = task.ridge_line
	pilot.set_goal(tp)
	var dt := 1.0 / 30.0
	var t := 0.0
	var ridge_time := 0.0
	while t < 1500.0:
		pilot.update(dt)
		m.step(dt)
		t += dt
		if pilot.status.begins_with("Hangflug"):
			ridge_time += dt
		if m.crashed or pilot.state != AIPilot.State.CRUISE or Vector2(m.position.x, m.position.z).distance_to(tp) < 500.0:
			break
	check(not m.crashed, "KI macht am Hang keinen Bruch (%s)" % m.crash_reason)
	check(pilot.state == AIPilot.State.CRUISE, "KI muss nicht außenlanden (Zustand %s)" % pilot.state_name())
	var left := Vector2(m.position.x, m.position.z).distance_to(tp)
	check(left < 500.0, "KI erreicht den Wendepunkt nur mit Hangaufwind (noch %.0f m, %.0f s)" % [left, t])
	check(ridge_time > t * 0.8, "KI fliegt im Hangflugmodus (%.0f von %.0f s)" % [ridge_time, t])


func test_weather_sounding() -> void:
	var w := Weather.new()
	w.apply_preset("normal")
	var s15 := w.state_at(15.0)
	in_range(s15.base, Weather.Z_REF + 125.0 * (w.t_max - w.dewpoint) - 30.0, Weather.Z_REF + 125.0 * (w.t_max - w.dewpoint) + 30.0, "Basis = 125 m je K Spreizung (m)")
	check(not s15.blue and s15.base < s15.top, "guter Tag: Quellwolken unter der Thermikobergrenze")
	check(w.state_at(11.0).base < w.state_at(14.0).base - 150.0, "Basis steigt im Tagesverlauf")
	check(w.state_at(8.5).activity < 0.05 and w.state_at(12.5).activity > 0.9, "Thermik beginnt am Vormittag")
	check(w.state_at(20.5).activity < 0.05, "abends Schluss")
	# kühlerer Tag: Thermik beginnt später
	var cool := Weather.new()
	cool.apply_preset("normal")
	cool.t_max -= 4.0
	cool._day_constants()
	check(cool.state_at(10.5).activity < w.state_at(10.5).activity - 0.1, "kühler Tag: späterer Thermikbeginn")
	# tiefere Inversion deckelt
	var low := Weather.new()
	low.apply_preset("normal")
	low.inversion = 1500.0
	low.inv_dt = 7.0
	check(low.state_at(15.0).top < 1650.0 and low.state_at(15.0).top >= 1500.0, "kräftige Inversion deckelt die Thermik (%.0f m)" % low.state_at(15.0).top)
	low.inv_dt = 1.0
	check(low.state_at(15.0).top > 1700.0, "schwache Inversion wird durchbrochen (%.0f m)" % low.state_at(15.0).top)
	# trockene Luft: Blauthermik ergibt sich von selbst
	var b := Weather.new()
	b.apply_preset("blau")
	b.time_of_day = 14.0
	check(b.blue_day and is_equal_approx(b.cloud_base, b.thermal_top) and b.blue_fraction >= 1.0, "trockene Luft: Blauthermik, Obergrenze statt Basis")
	# Schirmbewölkung dämpft
	var ci := Weather.new()
	ci.apply_preset("normal")
	ci.cirrus_ref = 0.8
	check(ci.state_at(13.0).activity < w.state_at(13.0).activity * 0.7, "Cirrusschirm schwächt die Thermik")
	# Tagesvariation: gleicher Seed = gleicher Tag, anderer Seed = anderer Tag
	var v1 := Weather.new(); v1.apply_preset("normal"); v1.vary(42)
	var v2 := Weather.new(); v2.apply_preset("normal"); v2.vary(42)
	var v3 := Weather.new(); v3.apply_preset("normal"); v3.vary(43)
	check(is_equal_approx(v1.t_max, v2.t_max) and is_equal_approx(v1.wind_from_deg, v2.wind_from_deg), "Tagesvariation ist reproduzierbar")
	check(not is_equal_approx(v1.t_max, v3.t_max), "anderer Tag, anderes Wetter")


func test_cloud_streets() -> void:
	var terrain := Terrain.new()
	terrain.generate(7, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("strassen")
	w.time_of_day = 14.0
	w.day_cycle = false
	check(w.streets > 0.6, "Lage Wolkenstraßen bildet Straßen (%.2f)" % w.streets)
	check(absf(w.street_dir.dot(w.wind_2d(1000.0).normalized())) > 0.95, "Straßen liegen längs zum Wind")
	in_range(w.street_spacing / (w.cloud_base - Weather.Z_REF), 2.5, 3.5, "Straßenabstand / Schichthöhe")
	var f := ThermalField.new(terrain, w, 3)
	var on := 0
	for th in f.thermals:
		if absf(w.street_offset_at(th.source)) < 600.0:
			on += 1
	check(on > f.thermals.size() * 0.6, "Bärte reihen sich auf den Straßen (%d von %d)" % [on, f.thermals.size()])
	var n := Vector2(-w.street_dir.y, w.street_dir.x)
	var axis := 0.0
	var between := 0.0
	for k in 40:
		var p := w.street_dir * (k * 500.0) + n * w.street_offset
		axis += f.street_lift(Vector3(p.x, 1000.0, p.y), 300.0)
		var q := p + n * w.street_spacing * 0.5
		between += f.street_lift(Vector3(q.x, 1000.0, q.y), 300.0)
	check(axis / 40.0 > 0.35, "unter der Straße steigt es im Mittel (%.2f m/s)" % (axis / 40.0))
	check(between / 40.0 < -0.2, "zwischen den Straßen sinkt es (%.2f m/s)" % (between / 40.0))
	var calm := Weather.new()
	calm.apply_preset("strassen")
	calm.wind_speed = 1.5
	calm._day_constants()
	check(calm.streets < 0.1, "ohne Wind keine Straßen (Zellen statt Walzen)")


func test_overdevelopment_showers() -> void:
	var n := Weather.new()
	n.apply_preset("normal")
	check(n.overdev_time < 0.0 and n.shower_time < 0.0, "guter Tag: keine Überentwicklung")
	var w := Weather.new()
	w.apply_preset("labil")
	check(w.overdev_time >= 12.0 and w.overdev_time <= 15.0, "labile Luft: Überentwicklung am frühen Nachmittag (%s)" % Weather.clock(w.overdev_time))
	check(w.shower_time > w.overdev_time, "Schauer nach der Überentwicklung")
	check(w.state_at(16.0).activity < w.state_at(12.0).activity * 0.85, "Ausbreitung schwächt die Thermik am Nachmittag")
	w.time_of_day = 16.0
	check(w.tower > 2500.0, "Türme wachsen hoch (%.0f m)" % w.tower)
	# Schatten: unter einer Wolke löst es schwächer aus
	var terrain := Terrain.new()
	terrain.generate(7, Terrain.DEFAULT_RES)
	w.day_cycle = false
	var f := ThermalField.new(terrain, w, 3)
	f.clear()
	var th := f.add_thermal(Vector2(0, 0), 3.0, 180.0)
	th.cloud_size = 1.2
	f._rebuild_buckets()
	check(f.shadows.size() == 1, "Wolke wirft einen Schatten")
	var sc: Vector4 = f.shadows[0]
	check(f.shade_at(Vector2(sc.x, sc.y)) > 0.3 and f.shade_at(Vector2(sc.x + 5000.0, sc.y)) == 0.0, "Schatten liegt unter der Wolke (sonnenseitig versetzt)")
	check(f.shade_at(Vector2(sc.x, sc.y), th.id) == 0.0, "eigene Wolke beschattet den eigenen Bart nicht")
	# Schauer: Abwind darunter, Böenfront mit Aufwind und Ausfluss
	th.shower_age = 600.0
	f._rebuild_buckets()
	check(f.showers.size() == 1, "Schauer aktiv")
	var c := th.center_at(w.cloud_base, w)
	var gh := terrain.height_at(c.x, c.y)
	var under := f.shower_flow(Vector3(c.x, gh + 500.0, c.y), gh)
	check(under.z < -2.0, "unter dem Schauer kräftiger Abwind (%.1f m/s)" % under.z)
	var rg := th.gust_radius()
	var q := c + Vector2(rg, 0.0)
	var gq := terrain.height_at(q.x, q.y)
	var front := f.shower_flow(Vector3(q.x, gq + 500.0, q.y), gq)
	check(front.z > 0.5, "an der Böenfront Aufwind (%.1f m/s)" % front.z)
	var low := f.shower_flow(Vector3(q.x - 800.0, gq + 100.0, q.y), gq)
	check(low.x > 2.0, "am Boden weht es vom Schauer weg (%.1f m/s)" % low.x)


func test_convergence_line() -> void:
	var terrain := Terrain.new()
	terrain.generate(7, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("konvergenz")
	w.day_cycle = false
	w.time_of_day = 14.0
	var f := ThermalField.new(terrain, w, 3)
	var n := Vector2(-w.conv_dir.y, w.conv_dir.x)
	if n.x < 0.0:
		n = -n
	var p0 := Vector2.ZERO - n * w.conv_offset_at(Vector2.ZERO)   # Punkt auf der Linie
	check(absf(w.conv_offset_at(p0)) < 1.0, "Punkt auf der Linie gefunden")
	var gh := terrain.height_at(p0.x, p0.y)
	var on := f.convergence_flow(Vector3(p0.x, gh + 800.0, p0.y), gh)
	var q := p0 + n * 3000.0
	var gq := terrain.height_at(q.x, q.y)
	var off := f.convergence_flow(Vector3(q.x, gq + 800.0, q.y), gq)
	check(on.z > 1.2, "auf der Linie kräftiges Steigen (%.1f m/s)" % on.z)
	check(absf(off.z) < 0.1, "3 km daneben nichts (%.2f m/s)" % off.z)
	var west := f.convergence_flow(Vector3(p0.x - n.x * 1500.0, terrain.height_at(p0.x - n.x * 1500.0, p0.y - n.y * 1500.0) + 150.0, p0.y - n.y * 1500.0), terrain.height_at(p0.x - n.x * 1500.0, p0.y - n.y * 1500.0))
	var east := f.convergence_flow(Vector3(q.x - n.x * 1500.0, gq + 150.0, q.y - n.y * 1500.0), gq)
	check(Vector2(west.x, west.y).dot(n) > 0.3 and Vector2(east.x, east.y).dot(n) < -0.3, "Bodenwind strömt von beiden Seiten auf die Linie zu")
	w.time_of_day = 16.0
	check(w.conv_offset_at(p0) < -5000.0, "Linie wandert in zwei Stunden mehrere km nach Osten (%.0f m)" % -w.conv_offset_at(p0))


func test_lee_waves() -> void:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("welle")
	w.time_of_day = 13.0
	w.day_cycle = false
	var f := ThermalField.new(terrain, w, 11)
	check(f.wave != null, "Wellenlage erzeugt ein Wellenfeld")
	in_range(f.wave.wavelength / 1000.0, 5.0, 14.0, "Wellenlänge (km)")
	# Welle: stromab der Berge kräftiges Steigen in großer Höhe, im Flachland stromauf nichts
	var best := 0.0
	var best_p := Vector2.ZERO
	var up_max := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 3000:
		var mid := terrain.ridge_line[terrain.ridge_line.size() / 2]
		var p := mid + Vector2(rng.randf_range(-45000, 45000), rng.randf_range(-45000, 45000))
		var v := f.wave.w_at(Vector3(p.x, 4000.0, p.y))
		if v > best:
			best = v
			best_p = p
		if terrain.mountain_mask(p.x, p.y) < 0.01 and (p - mid).dot(f.wave.u) < -25000.0:
			up_max = maxf(up_max, absf(v))
	check(best > 2.5, "Wellensteigen in 4000 m (%.1f m/s)" % best)
	check(f.wave.w_at(Vector3(best_p.x, 7000.0, best_p.y)) > best * 0.8, "Welle reicht weit nach oben")
	check(absf(f.wave.w_at(Vector3(best_p.x, f.wave.wave_bottom - 300.0, best_p.y))) < 0.3, "unter Kammhöhe keine Welle")
	check(up_max < best * 0.4, "stromauf im Hügelland nur schwache Wellen (%.1f gegen %.1f m/s hinter den Bergen)" % [up_max, best])
	check(f.wave.crests.size() > 5, "Linsenwolken über den Wellenbergen (%d)" % f.wave.crests.size())
	# Rotor: unter dem Wellenberg böig
	var gh := terrain.height_at(best_p.x, best_p.y)
	var low := Vector3(best_p.x, minf(gh + 300.0, f.wave.rotor_top - 200.0), best_p.y)
	if low.y > gh + 100.0:
		check(f.wave.rotor_at(low, low.y - gh) > 0.2, "Rotorzone unter der Welle")
	# KI steigt in der Welle
	var m := FlightModel.new(GliderParams.racer_15m())
	m.air_sampler = f.air_velocity
	m.ground_sampler = terrain.height_at
	m.reset(Vector3(best_p.x, 3000.0, best_p.y), atan2(-f.wave.u.x, f.wave.u.y), 100.0 / 3.6)
	var pilot := AIPilot.new(m, AIPilot.personality("expert"), f, terrain, 3)
	pilot.set_goal(best_p + Vector2(-f.wave.u.y, f.wave.u.x) * 30000.0)
	var dt := 1.0 / 30.0
	for i in int(400.0 / dt):
		pilot.update(dt)
		m.step(dt)
		if m.crashed:
			break
	check(not m.crashed, "KI im Wellenflug ohne Bruch")
	check(m.position.y > 3500.0, "KI steigt in der Welle (3000 -> %.0f m in 400 s)" % m.position.y)
	var n := Weather.new()
	n.apply_preset("normal")
	var fn := ThermalField.new(terrain, n, 11)
	check(fn.wave == null, "an normalen Tagen keine Welle")


func test_ballast() -> void:
	var p := GliderParams.racer_15m()
	var dry := Polar.new(p)
	p.set_ballast(150.0)
	var wet := Polar.new(p)
	check(is_equal_approx(p.mass, p.empty_mass + 150.0), "Ballast erhöht die Masse")
	var bd := dry.best_glide()
	var bw := wet.best_glide()
	in_range(bw.y - bd.y, -0.8, 0.8, "beste Gleitzahl bleibt gleich (Differenz)")
	check(bw.x > bd.x * 1.08, "beste Gleitzahl bei höherer Fahrt (%.0f -> %.0f km/h)" % [bd.x * 3.6, bw.x * 3.6])
	check(wet.min_sink().y > dry.min_sink().y, "geringstes Sinken wird schlechter")
	check(wet.sink(150.0 / 3.6, p.neutral_flap) < dry.sink(150.0 / 3.6, p.neutral_flap), "schnell: mit Wasser weniger Sinken")
	var club := GliderParams.club_class()
	club.set_ballast(100.0)
	check(is_equal_approx(club.mass, club.empty_mass), "Clubklasse hat keine Tanks")
	var m := FlightModel.new(GliderParams.racer_15m())
	m.params.set_ballast(150.0)
	m.reset(Vector3(0, 2000, 0), 0.0, 120.0 / 3.6)
	m.dumping = true
	for i in 160 * 10:
		m.step(0.1)
	check(m.params.ballast() < 0.5 and not m.dumping, "Ablassen leert die Tanks in gut zwei Minuten")


func test_wind_estimate() -> void:
	var fc := FlightComputer.new()
	var m := FlightModel.new(GliderParams.racer_15m())
	var wind := Vector3(6.0, 0.0, -3.0)
	m.air_sampler = func(_p: Vector3) -> Vector3: return wind
	m.reset(Vector3(0, 2000, 0), 0.0, 90.0 / 3.6)
	var ap := Autopilot.new(m)
	ap.target_ias = 90.0 / 3.6
	ap.target_bank = deg_to_rad(40.0)
	var dt := 1.0 / 60.0
	for i in int(120.0 / dt):
		ap.update(dt)
		m.step(dt)
		fc.update(m, 0.0, dt)
	check(fc.circling, "Kreisflug erkannt")
	check(fc.wind_est_valid, "Windschätzung nach vollen Kreisen")
	var err := fc.wind_est.distance_to(Vector2(wind.x, wind.z))
	check(err < 1.5, "geschätzter Wind stimmt (Fehler %.1f m/s)" % err)


## Flugzeug an einen Ort setzen (Höhe über Grund agl) und den Rennleiter einen Schritt rechnen lassen
func _hop(race: RaceManager, g: Glider, terrain: Terrain, p: Vector2, agl: float, dt: float = 1.0) -> void:
	g.flight.position = Vector3(p.x, terrain.height_at(p.x, p.y) + agl, p.y)
	g.flight.agl = agl
	race.update(dt)


func test_race_rules() -> void:
	var terrain := Terrain.new()
	terrain.generate(7, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("normal")
	w.time_of_day = 13.0
	var field := ThermalField.new(terrain, w, 3)
	# Gebietsaufgabe von Hand: Start, zwei Gebiete (r = 5 km), Ziel
	var t := Task.new()
	t.kind = "aat"
	t.min_time = 3600.0
	t.add_point("Start", Vector2(0, 0))
	t.add_point("A", Vector2(0, -20000), 5000.0)
	t.add_point("B", Vector2(20000, -20000), 5000.0)
	t.add_point("Ziel", Vector2(0, 0))
	var a := Glider.new()
	a.setup(GliderParams.racer_15m(), field, terrain, false, "A", Color.WHITE, AIPilot.personality("expert"), 1)
	var b := Glider.new()
	b.setup(GliderParams.racer_15m(), field, terrain, false, "B", Color.WHITE, AIPilot.personality("expert"), 2)
	var race := RaceManager.new()
	race.setup(t, [a, b] as Array[Glider], terrain, w)
	race.race_time = RaceManager.GATE_DELAY + 1.0
	var lim := race.start_limit()
	# A: zu hoch über die Startlinie -> zählt nicht, dann korrekt
	_hop(race, a, terrain, Vector2(0, 1000), 400.0)
	a.flight.position = Vector3(0, lim + 200.0, -200)
	race.update(1.0)
	check(not a.progress.started, "Abflug über der Höchsthöhe zählt nicht")
	_hop(race, a, terrain, Vector2(0, 500), 400.0)
	_hop(race, a, terrain, Vector2(0, -300), 400.0)
	check(a.progress.started, "Abflug unter der Höchsthöhe zählt")
	# A fliegt tief in Gebiet A (Nordrand) und weit in B (Ostrand); B nur an die Ränder
	_hop(race, b, terrain, Vector2(0, 500), 400.0)
	_hop(race, b, terrain, Vector2(0, -300), 400.0)
	for k in range(1, 50):
		_hop(race, a, terrain, Vector2(0, -300.0 - k * 500.0), 600.0, 10.0)
		_hop(race, b, terrain, Vector2(0, -300.0 - k * 320.0), 600.0, 0.0)
	for k in range(0, 50):
		_hop(race, a, terrain, Vector2(k * 520.0, -24800.0 + k * 100.0), 600.0, 10.0)
		_hop(race, b, terrain, Vector2(k * 340.0, -15700.0 - k * 50.0), 600.0, 0.0)
	check(a.progress.next == 3 and b.progress.next == 3, "beide Gebiete erreicht")
	for k in range(0, 60):
		var f := float(k) / 59.0
		_hop(race, a, terrain, Vector2(24800.0, -20000.0).lerp(Vector2(0, 0), f), 600.0, 20.0)
		_hop(race, b, terrain, Vector2(17000.0, -18000.0).lerp(Vector2(0, 0), f), 30.0 if k > 55 else 600.0, 0.0)
	check(a.progress.finished and b.progress.finished, "beide im Ziel")
	var da := race.score_distance(a)
	var db := race.score_distance(b)
	# tiefster Punkt in A etwa (0,-24800), in B etwa (24800,-20000): 24800 + 24800 + 31700
	in_range(da / 1000.0, 78.0, 83.0, "AAT: gewertete Strecke über die fernsten Punkte (km)")
	check(db < da - 15000.0, "AAT: wer nur die Ränder berührt, bekommt weniger Strecke")
	check(race.task_time(b) >= t.min_time, "zu früh im Ziel: Mindestzeit wird angerechnet")
	check(b.progress.low_finish and not a.progress.low_finish, "zu tief über der Ziellinie erkannt")
	var pts := race.day_points()
	check(int(pts["A"]) == 1000, "Tagessieger bekommt 1000 Punkte (%d)" % int(pts["A"]))
	check(int(pts["B"]) <= 400, "zu tief im Ziel: nur Streckenpunkte (%d)" % int(pts["B"]))
	check(race.ranking()[0] == a, "Rangliste: A vorn")
	a.free()
	b.free()


func test_field_rating() -> void:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var counts := [0, 0, 0, 0]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var forest_bad := true
	var flat_ok := 0
	var flat_n := 0
	for k in 4000:
		var x := rng.randf_range(-80000, 80000)
		var z := rng.randf_range(-80000, 80000)
		counts[terrain.crop_at(x, z)] += 1
		var fr := terrain.field_rating(x, z)
		if terrain.forest_amount(x, z) > 0.8 and float(fr.suit) > 0.3:
			forest_bad = false
		if terrain.farm_amount(x, z) > 0.8 and terrain.gradient(x, z, 60.0).length() < 0.02:
			flat_n += 1
			if float(fr.suit) > 0.4 or terrain.crop_at(x, z) == 3 or str(fr.name).contains("Stromleitung"):
				flat_ok += 1
	check(counts[0] > 800 and counts[3] > 400, "alle Bewuchsarten kommen vor %s" % str(counts))
	check(forest_bad, "Wald ist zum Landen ungeeignet")
	check(flat_n > 0 and flat_ok == flat_n, "ebene Äcker ohne Mais sind landbar")
	# Gefälle in Landerichtung: bergab schlechter als bergauf
	var best := Vector2.ZERO
	var bg := 0.0
	for k in 3000:
		var x := rng.randf_range(-80000, 80000)
		var z := rng.randf_range(-80000, 80000)
		var g := terrain.gradient(x, z, 60.0)
		if terrain.farm_amount(x, z) > 0.7 and g.length() > bg and g.length() < 0.06:
			bg = g.length()
			best = Vector2(x, z)
	var gd := terrain.gradient(best.x, best.y, 60.0).normalized()
	var up := terrain.field_rating(best.x, best.y, gd)
	var down := terrain.field_rating(best.x, best.y, -gd)
	check(float(down.suit) < float(up.suit), "bergab landen ist schlechter als bergauf (%.2f / %.2f)" % [down.suit, up.suit])
	check(float(terrain.field_rating(0, 0).suit) >= 0.0, "Bewertung liefert Werte")


func test_flight_stats() -> void:
	# Kreisen in einem Bart, dann Geradeausflug: Kennzahlen müssen dazu passen
	var env := make_env()
	var field: ThermalField = env.field
	var terrain: Terrain = env.terrain
	(env.weather as Weather).wind_speed = 0.0   # ohne Wind: Werte über Grund = Werte in der Luft
	field.clear()
	var th := field.add_thermal(Vector2(0, 0), 3.0, 180.0)
	th.life = 9000.0
	th.age = 2000.0
	var m := FlightModel.new(GliderParams.racer_15m())
	m.air_sampler = field.air_velocity
	m.ground_sampler = terrain.height_at
	var gh := terrain.height_at(0, 0)
	# so starten, dass der Kreis (Radius etwa 75 m, rechts herum) um die Bartmitte liegt
	m.reset(Vector3(-75.0, gh + 700.0, 0), 0.0, 90.0 / 3.6)
	var ap := Autopilot.new(m)
	ap.target_ias = 88.0 / 3.6
	ap.target_bank = deg_to_rad(40.0)
	var rec := FlightRecorder.new()
	rec.reset(m.position)
	var dt := 1.0 / 60.0
	for i in int(240.0 / dt):
		ap.update(dt)
		m.step(dt)
		rec.update(dt, m, true)
	ap.target_bank = 0.0
	ap.target_ias = 110.0 / 3.6
	field.clear()
	for i in int(240.0 / dt):
		ap.update(dt)
		m.step(dt)
		rec.update(dt, m, absf(m.bank()) > 0.3)
	var s := rec.stats()
	in_range(float(s.circ_frac), 0.4, 0.65, "Anteil Kreisflug")
	check(float(s.avg_climb) > 0.8, "mittleres Steigen im Kreis (%.1f m/s)" % s.avg_climb)
	in_range(float(s.cruise_ld), 30.0, 55.0, "Gleitzahl im Vorflug")
	in_range(float(s.cruise_speed) * 3.6, 95.0, 125.0, "Vorfluggeschwindigkeit (km/h)")
	check(rec.circ_flags.size() == rec.points.size(), "Kreisflug je Punkt markiert")


# ------------------------------------------------------------------
# Fahrwerk, Start am Boden, Landung nach dem Ziel
# ------------------------------------------------------------------

func _glide_sink(gear: bool) -> float:
	var m := FlightModel.new(GliderParams.racer_15m())
	m.reset(Vector3(0, 2000, 0), 0.0, 100.0 / 3.6)
	m.gear_down = gear
	m.gear_pos = 1.0 if gear else 0.0
	var ap := Autopilot.new(m)
	ap.target_ias = 100.0 / 3.6
	var dt := 1.0 / 120.0
	for i in int(40.0 / dt):
		ap.update(dt)
		m.step(dt)
	var h0 := m.position.y
	for i in int(20.0 / dt):
		ap.update(dt)
		m.step(dt)
	return (h0 - m.position.y) / 20.0


func test_gear() -> void:
	var up := _glide_sink(false)
	var down := _glide_sink(true)
	check(down > up + 0.02 and down < up * 1.25, "ausgefahrenes Rad kostet etwas Leistung (Sinken %.2f statt %.2f m/s)" % [down, up])
	# Bauchlandung: Fahrwerk eingefahren aufsetzen
	var terrain := Terrain.new()
	terrain.generate(3, Terrain.DEFAULT_RES)
	var af: Dictionary = terrain.airfields[0]
	var m := FlightModel.new(GliderParams.racer_15m())
	m.ground_sampler = terrain.height_at
	var hdg := deg_to_rad(float(af.heading))
	var dir := Vector3(sin(hdg), 0, -cos(hdg))
	m.reset(af.pos - dir * 500.0 + Vector3(0, 40.0, 0), hdg, 95.0 / 3.6)
	check(m.gear_down, "tief über dem Platz ist das Rad nach dem Zurücksetzen draußen")
	m.gear_down = false
	m.gear_pos = 0.0
	var ap := Autopilot.new(m)
	var dt := 1.0 / 120.0
	for i in int(90.0 / dt):
		var agl := m.agl
		ap.target_ias = 95.0 / 3.6
		ap.target_airbrake = 0.6 if agl > 10.0 else 0.25
		ap.target_vs = -maxf(agl * 0.3, 0.3) if agl < 10.0 else NAN
		if m.on_ground:
			ap.target_airbrake = 1.0
		ap.update(dt)
		m.step(dt)
		if m.stopped or m.crashed:
			break
	check(m.stopped and not m.crashed and m.belly, "Landung ohne Rad endet als Bauchlandung (belly=%s, %s)" % [m.belly, m.crash_reason])
	m.gear_down = true
	m.step(0.5)
	check(m.gear_pos < 0.1, "am Boden lässt sich das Rad nicht ausfahren")


## Startleitung mit einem KI-Segler; liefert das Ergebnis des Starts
func _launch_one(kind: String, secs: float) -> Dictionary:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("normal")
	w.time_of_day = 12.0
	var field := ThermalField.new(terrain, w, 11)
	var g := Glider.new()
	root.add_child(g)
	g.setup(GliderParams.racer_15m(), field, terrain, false, "KI", Color.WHITE, AIPilot.personality("expert"), 5)
	g.ai.others = [g]
	var mgr := LaunchManager.new()
	root.add_child(mgr)
	var home: Dictionary = terrain.airfields[0]
	mgr.setup(kind, [g], terrain, w, home, Vector2(home.pos.x, home.pos.z) + Vector2(0, -1500), 500.0, true)
	var out := {"agl": 0.0, "result": "", "maxT": 0.0}
	var dt := 1.0 / 120.0
	var t := 0.0
	while t < secs:
		mgr.update(dt)
		g._physics_process(dt)
		field.update(dt)
		t += dt
		if g.launch and g.launch.phase == Launch.Phase.ACTIVE:
			out.maxT = maxf(out.maxT, g.launch.tension / g.launch.weak_link)
		if g.launch and g.launch.phase == Launch.Phase.DONE and out.result == "":
			out.result = g.launch.result
			out.agl = g.flight.agl
			break
	g.queue_free()
	mgr.queue_free()
	return out


func test_winch_launch() -> void:
	var r := _launch_one("winch", 120.0)
	check(str(r.result).begins_with("Seil über der Winde"), "Windenstart endet mit Ausklinken über der Winde (%s)" % r.result)
	in_range(r.agl, 280.0, 480.0, "Ausklinkhöhe Winde (m)")
	check(r.maxT < 0.9, "Seilkraft bleibt unter der Sollbruchstelle (%.0f %%)" % (r.maxT * 100.0))


func test_aerotow() -> void:
	var r := _launch_one("tow", 400.0)
	check(str(r.result).begins_with("Ausgeklinkt"), "F-Schlepp endet mit Ausklinken (%s)" % r.result)
	in_range(r.agl, 420.0, 600.0, "Ausklinkhöhe Schlepp (m)")
	check(r.maxT < 0.8, "Schleppseil hält (%.0f %% der Sollbruchstelle)" % (r.maxT * 100.0))


func test_ai_lands_after_finish() -> void:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("normal")
	w.time_of_day = 12.0
	var field := ThermalField.new(terrain, w, 11)
	var home: Dictionary = terrain.airfields[0]
	var hp := Vector2(home.pos.x, home.pos.z)
	var dt := 1.0 / 60.0
	# aus verschiedenen Richtungen und Höhen anfliegen
	var ok := 0
	var cases := [[Vector2(3000, 0), 450.0], [Vector2(-1500, 2000), 250.0], [Vector2(0, -600), 150.0], [Vector2(800, 800), 600.0]]
	for c in cases:
		var g := Glider.new()
		g.setup(GliderParams.racer_15m(), field, terrain, false, "KI", Color.WHITE, AIPilot.personality("expert"), 9)
		var p: Vector2 = hp + c[0]
		g.place(Vector3(p.x, home.pos.y + float(c[1]), p.y), atan2(-c[0].x, c[0].y), 110.0 / 3.6)
		g.ai.land_at(home)
		for i in int(600.0 / dt):
			g.ai.update(dt)
			g.flight.step(dt)
			if g.flight.crashed or (g.flight.on_ground and g.flight.stopped):
				break
		var f := g.flight
		var d := Vector2(f.position.x, f.position.z).distance_to(hp)
		var good := not f.crashed and f.on_ground and f.stopped and d < 1200.0 and not f.belly
		if good:
			ok += 1
		else:
			printerr("      Landung von %s, %d m: Bruch=%s Boden=%s Abstand %.0f m, Rad %.1f" % [c[0], c[1], f.crash_reason, f.on_ground, d, f.gear_pos])
	check(ok == cases.size(), "KI landet nach dem Ziel am Platz (%d von %d)" % [ok, cases.size()])


func test_landing_required() -> void:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("normal")
	var field := ThermalField.new(terrain, w, 3)
	var home: Dictionary = terrain.airfields[0]
	var hp := Vector2(home.pos.x, home.pos.z)
	var t := Task.new()
	t.add_point("Start", hp + Vector2(0, -2500))
	t.add_point("A", hp + Vector2(0, -15000))
	t.add_point("Ziel", hp)
	var gs: Array[Glider] = []
	for n in ["A", "B", "C"]:
		var g := Glider.new()
		g.setup(GliderParams.racer_15m(), field, terrain, false, n, Color.WHITE, AIPilot.personality("expert"), 1)
		gs.append(g)
	var race := RaceManager.new()
	race.setup(t, gs, terrain, w)
	for g in gs:
		g.progress.started = true
		g.progress.start_t = 100.0
		g.progress.finished = true
		g.progress.finish_t = 3700.0
		g.flight.reset(Vector3(hp.x, home.pos.y + 100.0, hp.y), 0.0, 100.0 / 3.6)
	gs[2].progress.finish_t = 3600.0
	race.update(0.1)
	check(not race.all_done(), "im Ziel, aber noch nicht gelandet: Tag nicht zu Ende")
	# A landet am Platz, B außen, C mit Bauchlandung am Platz
	gs[0].flight.place_on_ground(Vector3(hp.x + 200.0, 0, hp.y), 0.0)
	gs[1].flight.place_on_ground(Vector3(hp.x + 5000.0, 0, hp.y), 0.0)
	gs[2].flight.place_on_ground(Vector3(hp.x - 200.0, 0, hp.y), 0.0)
	gs[2].flight.belly = true
	race.update(0.1)
	check(race.all_done(), "alle gelandet: Tag zu Ende")
	var pts := race.day_points()
	check(gs[0].progress.land == "ok" and gs[1].progress.land == "out" and gs[2].progress.land == "belly", "Landungen erkannt (%s, %s, %s)" % [gs[0].progress.land, gs[1].progress.land, gs[2].progress.land])
	check(int(pts["A"]) - int(pts["B"]) == int(RaceManager.PEN_OUT), "Außenlandung nach dem Ziel kostet %d Punkte (A %d, B %d)" % [RaceManager.PEN_OUT, pts["A"], pts["B"]])
	check(int(pts["C"]) == 1000 - int(RaceManager.PEN_BELLY), "Bauchlandung kostet Punkte (C %d)" % pts["C"])


func _flarm_glider(pos: Vector3, hdg_deg: float, turn: float) -> Glider:
	var g := Glider.new()
	g.flight = FlightModel.new(GliderParams.racer_15m())
	g.flight.reset(pos, deg_to_rad(hdg_deg), 100.0 / 3.6)
	g._turn_rate = turn
	return g


func test_flarm() -> void:
	# frontal: 600 m Abstand, je 100 km/h aufeinander zu -> etwa 11 s
	var a := _flarm_glider(Vector3(0, 1000, 0), 0.0, 0.0)
	var b := _flarm_glider(Vector3(0, 1000, -600), 180.0, 0.0)
	var th := Flarm.threat(a, b)
	check(int(th.level) == 2, "Frontal in 11 s: Warnstufe 2 (ist %d, t=%.1f s)" % [th.level, th.t])
	check(absf(float(th.bearing)) < 5.0, "Richtung voraus (%.0f°)" % th.bearing)
	# gleiche Höhe, parallel im Abstand 300 m: keine Warnung
	var c := _flarm_glider(Vector3(300, 1000, 0), 0.0, 0.0)
	check(int(Flarm.threat(a, c).level) == 0, "Parallelflug ohne Warnung")
	# zwei Segler im selben Bart, Kreis r = 80 m, gegenüber, gleiche Drehrichtung: keine Warnung
	var w := rad_to_deg(27.8 / 80.0)
	var d := _flarm_glider(Vector3(-80, 1000, 0), 0.0, w)
	var e := _flarm_glider(Vector3(80, 1000, 0), 180.0, w)
	check(int(Flarm.threat(d, e).level) == 0, "Pulk im selben Kreis, gegenüber: keine Warnung (Stufe %d)" % Flarm.threat(d, e).level)
	# 200 m höher: keine Warnung trotz Frontalkurs
	var f := _flarm_glider(Vector3(0, 1200, -600), 180.0, 0.0)
	check(int(Flarm.threat(a, f).level) == 0, "200 m Höhenunterschied: keine Warnung")


func test_custom_task() -> void:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var hp := Vector2(terrain.airfields[0].pos.x, terrain.airfields[0].pos.z)
	var d := {"name": "Probe", "kind": "racing", "tps": [[hp.x + 20000.0, hp.y, "Ost", 0.0], [hp.x, hp.y + 20000.0, "Süd", 0.0]]}
	var t := Task.from_def(terrain, d)
	check(t != null and t.points.size() == 4, "eigene Aufgabe: Start, zwei Wendepunkte, Ziel")
	in_range(t.total_distance() / 1000.0, 64.0, 70.0, "Länge Dreieck 20/20 km (km)")
	check(t.custom and t.name.begins_with("Probe"), "Name und Kennzeichen eigene Aufgabe")
	d.kind = "aat"
	d.min_time = 5400.0
	var a := Task.from_def(terrain, d)
	check(a.is_aat() and a.radii[1] == 0.0 and a.min_time == 5400.0, "AAT aus Beschreibung (Radius aus der Liste, Mindestzeit)")


func test_grand_prix() -> void:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("normal")
	var field := ThermalField.new(terrain, w, 3)
	var hp := Vector2(terrain.airfields[0].pos.x, terrain.airfields[0].pos.z)
	var t := Task.from_def(terrain, {"name": "GP", "kind": "racing", "tps": [[hp.x + 15000.0, hp.y, "O", 0.0]]})
	var gs: Array[Glider] = []
	for n in ["A", "B", "C", "D"]:
		var g := Glider.new()
		g.setup(GliderParams.racer_15m(), field, terrain, false, n, Color.WHITE, AIPilot.personality("expert"), 1)
		gs.append(g)
	var race := RaceManager.new()
	race.setup(t, gs, terrain, w)
	race.gp = true
	race.gate_delay = 100.0
	# A startet spät, kommt aber zuerst an: im GP zählt die Ankunft, nicht die eigene Flugzeit
	var fin := {"A": [400.0, 3000.0], "B": [110.0, 3100.0], "C": [105.0, 3300.0]}
	for g in gs:
		g.progress.started = true
		if fin.has(g.pilot_name):
			g.progress.start_t = fin[g.pilot_name][0]
			g.progress.finished = true
			g.progress.finish_t = fin[g.pilot_name][1]
			g.progress.landed = true
			g.progress.land = "ok"
	var pts := race.day_points()
	check(int(pts["A"]) == 3 and int(pts["B"]) == 1 and int(pts["C"]) == 0 and int(pts["D"]) == 0, "GP-Punkte nach Platz (A %d, B %d, C %d, D %d)" % [pts["A"], pts["B"], pts["C"], pts["D"]])
	check(race.ranking()[0].pilot_name == "A", "Rangfolge nach Ankunft")
	check(absf(race.task_time(gs[0]) - 2900.0) < 0.1, "GP-Zeit ab Öffnung des Startfensters")


func test_free_score() -> void:
	# Dreiecksflug 30/30/30 km (gleichseitig, geschlossen) mit Punkten alle 200 m
	var corners := [Vector2(0, 0), Vector2(30000, 0), Vector2(15000, -25981), Vector2(0, 0)]
	var tr: Array = []
	var t := 0.0
	for k in 3:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[k + 1]
		var n := int(a.distance_to(b) / 200.0)
		for i in n:
			var q := a.lerp(b, float(i) / n)
			tr.append(Vector4(q.x, 1000.0, q.y, t))
			t += 2.0
	tr.append(Vector4(0, 1000.0, 0, t))
	var t0 := Time.get_ticks_msec()
	var r := FreeScore.compute(tr)
	var ms := Time.get_ticks_msec() - t0
	in_range(float(r.free_km), 85.0, 90.5, "freie Strecke Dreiecksflug (km)")
	in_range(float(r.tri_km), 85.0, 90.5, "FAI-Dreieck erkannt (km)")
	check(r.bonus == "FAI-Dreieck", "Bonus: Dreieck (%s)" % r.bonus)
	in_range(float(r.points), 110.0, 118.0, "Punkte (frei + 0,3 x Dreieck)")
	check(ms < 3000, "Rechenzeit %d ms" % ms)
	# Zielstrecke 60 km geradeaus: kein Dreieck, kein Hin-und-Rück
	var line: Array = []
	for i in 300:
		line.append(Vector4(i * 200.0, 1000.0, 0.0, i * 2.0))
	var l := FreeScore.compute(line)
	check(absf(float(l.free_km) - 59.8) < 0.5 and float(l.tri_km) == 0.0 and float(l.oar_km) == 0.0, "Geradeaus: nur freie Strecke (%.1f km, Dreieck %.1f, Hin-Rück %.1f)" % [l.free_km, l.tri_km, l.oar_km])


func test_badges() -> void:
	var g := Glider.new()
	g.flight = FlightModel.new(GliderParams.racer_15m())
	# 5,5 Stunden, von 600 m auf 1700 m gestiegen, 60 km geradeaus
	var pts: Array[Vector4] = []
	for i in 400:
		var h := 600.0 + minf(i, 100) * 11.0
		pts.append(Vector4(i * 150.0, h, 0.0, i * 50.0))
	g.recorder.points = pts
	var m := Badges.measure(g)
	in_range(float(m.dauer) / 3600.0, 5.4, 5.6, "Flugdauer (h)")
	in_range(float(m.hoehe), 1090.0, 1110.0, "Höhengewinn (m)")
	in_range(float(m.strecke), 59.0, 60.5, "Strecke (km)")
	var m2 := Badges.measure(g, 320.0, true)
	check(float(m2.ziel) >= 300.0 and float(m2.strecke) >= 300.0, "Aufgabe im Ziel zählt für Zielflug und Strecke")


func test_flight_feel() -> void:
	# Bodeneffekt: gleicher Anstellwinkel, in 2 m deutlich weniger Widerstand als frei
	var p := GliderParams.racer_15m()
	var free := FlightModel.aero_coefficients(p, 0.12, 2.0, 0.0, 1.0)
	var r := 16.0 * 1.8 / p.span
	var near := FlightModel.aero_coefficients(p, 0.12, 2.0, 0.0, r * r / (1.0 + r * r))
	check(near.w < free.w * 0.9, "Bodeneffekt senkt den Widerstand (%.4f statt %.4f)" % [near.w, free.w])
	# Windgradient: in 5 m über Grund deutlich weniger Wind als in 150 m
	var env := make_env()
	var field: ThermalField = env.field
	var terrain: Terrain = env.terrain
	field.clear()
	field.turbulence_amp = 0.0
	var gh := terrain.height_at(3000.0, 3000.0)
	var lo := field.air_velocity(Vector3(3000.0, gh + 5.0, 3000.0))
	var hi := field.air_velocity(Vector3(3000.0, gh + 150.0, 3000.0))
	var r_w := Vector2(lo.x, lo.z).length() / maxf(Vector2(hi.x, hi.z).length(), 0.01)
	in_range(r_w, 0.45, 0.8, "Wind in 5 m relativ zu 150 m")
	# Schütteln setzt vor dem Abriss ein
	var m := FlightModel.new(GliderParams.club_class())
	m.reset(Vector3(0, 1500, 0), 0.0, 90.0 / 3.6)
	var dt := 1.0 / 120.0
	var buf_first := -1.0
	var stall_first := -1.0
	var t := 0.0
	while t < 20.0 and stall_first < 0.0:
		m.cmd_elevator = clampf(t * 0.05, 0.0, 1.0)
		m.cmd_rudder = m.coordination_rudder()
		m.step(dt)
		t += dt
		if m.buffet > 0.3 and buf_first < 0.0:
			buf_first = t
		if m.stall > 0.5:
			stall_first = t
	check(buf_first > 0.0 and stall_first - buf_first > 0.5, "Schütteln %.1f s vor dem Abriss" % (stall_first - buf_first))
	# Bart rechts hebt den rechten Flügel
	var th := field.add_thermal(Vector2(0, 0), 3.0, 150.0)
	th.age = th.life * 0.5
	field._rebuild_buckets()
	var g0 := terrain.height_at(0, 0)
	var c := th.center_at(g0 + 600.0, env.weather)
	var f := FlightModel.new(GliderParams.racer_15m())
	f.air_sampler = field.air_velocity
	f.reset(Vector3(c.x - 165.0, g0 + 600.0, c.y + 250.0), 0.0, 95.0 / 3.6)
	var minb := 0.0
	for i in int(14.0 / dt):
		f.cmd_aileron = 0.0
		f.cmd_rudder = 0.0
		f.cmd_elevator = 0.0
		f.step(dt)
		minb = minf(minb, rad_to_deg(f.bank()))
	check(minb < -3.0, "Bart rechts hebt den rechten Flügel (Querlage bis %.1f°)" % minb)
	# Tippen: 0,1 s Taste gibt nur einen kleinen Ausschlag
	var pc := PlayerController.new(FlightModel.new(GliderParams.racer_15m()))
	pc.ext_input = {"_": 1.0, "roll_right": 1.0}
	for i in 12:
		pc.update(dt)
	check(pc.stick.x < 0.15, "kurzes Tippen: kleiner Ausschlag (%.2f)" % pc.stick.x)
	for i in 60:
		pc.update(dt)
	check(pc.stick.x > 0.6, "Halten: großer Ausschlag (%.2f)" % pc.stick.x)


## Felder: Größe plausibel, Rand und Bewuchs passen zusammen
func test_fields() -> void:
	var terrain := Terrain.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var rim_max := 0.0
	var near := 0
	for k in 4000:
		var x := rng.randf_range(-45000.0, 45000.0)
		var z := rng.randf_range(-45000.0, 45000.0)
		var c := Terrain.field_cell(x, z)
		if c.z < 0.0:
			check(false, "Randabstand negativ")
			return
		rim_max = maxf(rim_max, c.z)
		near += 1 if c.z < 9.0 else 0
		# Ein kleiner Schritt weit weg vom Rand bleibt im selben Feld
		if c.z > 10.0:
			var d := Terrain.field_cell(x + 3.0, z - 3.0)
			if d.x != c.x or d.y != c.y:
				check(false, "Feld springt im Inneren")
				return
	in_range(rim_max, 60.0, 71.5, "größter Randabstand")
	in_range(near / 4000.0, 0.1, 0.3, "Anteil am Feldrand")


## Alte Einstellungen: Pause lag auf der Leertaste und muss dem Himmelsblick weichen
func test_key_migration() -> void:
	var path := "user://test_keys.cfg"
	for case in [["alt", {"pause": [KEY_SPACE]}, [KEY_BACKSPACE], [KEY_SPACE]],
			["eigene Pausetaste", {"pause": [KEY_9]}, [KEY_9], [KEY_SPACE]],
			["Leertaste selbst vergeben", {"pause": [KEY_9], "release": [KEY_SPACE]}, [KEY_9], []],
			["neu", {"pause": [KEY_SPACE], "sky_look": [KEY_8]}, [KEY_SPACE], [KEY_8]]]:
		var cf := ConfigFile.new()
		for k in case[1].keys():
			cf.set_value("keys", k, case[1][k])
		cf.save(path)
		var st: Node = load("res://scripts/core/settings.gd").new()
		for a in st.ACTIONS:
			st._keys[a[0]] = (a[2] as Array).duplicate()
		st.load_settings(path)
		check(st._keys["pause"] == case[2], "%s: Pause %s" % [case[0], st._keys["pause"]])
		check(st._keys["sky_look"] == case[3], "%s: Himmelsblick %s" % [case[0], st._keys["sky_look"]])
		st.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Ein Segler im F-Schlepp, Startassistent fliegt; sample(t, Segler, Schlepper) je Schritt
func _tow_run(preset: String, secs: float, extra_air: Callable, sample: Callable) -> Launch:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset(preset)
	w.time_of_day = 11.0
	var field := ThermalField.new(terrain, w, 5)
	field.clear()
	var home: Dictionary = terrain.airfields[0]
	var g := Glider.new()
	g.setup(GliderParams.racer_15m(), field, terrain, true, "Test", Color.WHITE)
	g.player.input_blocked = true
	if extra_air.is_valid():
		g.flight.air_sampler = func(p: Vector3) -> Vector3: return field.air_velocity(p) + extra_air.call(p)
	var mgr := LaunchManager.new()
	var hp := Vector2(home.pos.x, home.pos.z)
	mgr.setup("tow", [g], terrain, w, home, hp + w.wind_2d(500.0).normalized() * -9000.0, 600.0, true)
	var dt := 1.0 / 120.0
	var t := 0.0
	var l: Launch = null
	while t < secs:
		mgr.update(dt)
		g._physics_process(dt)
		t += dt
		l = g.launch
		if l and l.tug and l.phase == Launch.Phase.ACTIVE:
			sample.call(t, g.flight, l.tug, l)
	if l:
		l.set_meta("crash", g.flight.crash_reason)
	mgr.clear()
	mgr.free()
	g.free()
	return l


## Abheben im F-Schlepp bei Wind: Segler zuerst, kein Sprung, Seil bleibt straff
func test_tow_takeoff() -> void:
	for preset in ["normal", "wind"]:
		var r := {"glider": 0.0, "tug": 0.0, "slack": 0.0, "t": 0.0, "max": 0.0, "jump": 0.0, "v": 0.0, "roll": 0.0, "x0": Vector3.INF, "hop": 0.0}
		var l := _tow_run(preset, 60.0, Callable(), func(t: float, f: FlightModel, tug: TowPlane, la: Launch) -> void:
			if r.x0 == Vector3.INF:
				r.x0 = tug.pos
			if r.glider == 0.0 and not f.on_ground:
				r.glider = t
			if tug.on_ground:
				r.hop = maxf(r.hop, f.agl)
				r.roll = tug.pos.distance_to(r.x0)
			elif r.tug == 0.0:
				r.tug = t
			if tug.phase >= TowPlane.Phase.ROLL:
				r.max = maxf(r.max, la.tension / la.weak_link)
				if la.tension <= 0.0:
					r.slack += 1.0 / 120.0
				if r.v > 0.0:
					r.jump = maxf(r.jump, absf(tug.vel.length() - r.v))
				r.v = tug.vel.length())
		check(l.phase == Launch.Phase.ACTIVE and str(l.get_meta("crash")) == "", "%s: Schlepp läuft (%s %s)" % [preset, l.result, l.get_meta("crash")])
		check(r.glider > 0.0 and r.tug > r.glider + 0.5, "%s: Segler hebt vor dem Schlepper ab (%.1f s, %.1f s)" % [preset, r.glider, r.tug])
		in_range(r.hop, 0.7, 5.0, preset + ": Segler bleibt flach, solange der Schlepper rollt (m)")
		in_range(r.roll, 150.0, 450.0, preset + ": Startstrecke des Schleppers (m)")
		check(r.jump < 0.1, "%s: Geschwindigkeit des Schleppers springt nicht (%.2f m/s)" % [preset, r.jump])
		check(r.slack < 0.5, "%s: Seil bleibt straff (%.1f s lose)" % [preset, r.slack])
		check(r.max < 0.5, "%s: keine Seilrucke (%.0f %%)" % [preset, r.max * 100.0])


## Aufwind quer zur Bahn: trifft erst den Schlepper, eine Seillänge später den Segler
func test_tow_air_mass() -> void:
	var r := {"line": INF, "tug": 0.0, "glider": 0.0, "dy": 0.0, "vy0": 0.0, "vy1": 0.0, "o": Vector3.ZERO, "d": Vector3.ZERO}
	# Die Luftmasse beginnt 200 m vor dem Schlepper, sobald er 60 m hoch ist (noch geradeaus)
	var lift := func(p: Vector3) -> Vector3:
		if r.line == INF:
			return Vector3.ZERO
		return Vector3(0.0, 3.0 * smoothstep(0.0, 40.0, (p - r.o).dot(r.d) - r.line), 0.0)
	_tow_run("normal", 85.0, lift, func(t: float, f: FlightModel, tug: TowPlane, _l: Launch) -> void:
		if r.line == INF:
			if tug.pos.y > f.position.y - f.agl + 60.0:
				r.o = tug.pos
				r.d = tug.flat_forward()
				r.vy0 = tug.vy
				r.line = 200.0
			return
		if r.tug == 0.0 and lift.call(tug.pos).y > 1.5:
			r.tug = t
		if r.glider == 0.0 and lift.call(f.position).y > 1.5:
			r.glider = t
		if r.tug > 0.0 and (r.glider == 0.0 or t < r.glider + 0.5):
			r.dy = maxf(r.dy, tug.pos.y - f.position.y)
		if r.glider > 0.0 and t > r.glider + 6.0 and r.vy1 == 0.0:
			r.vy1 = tug.vy)
	in_range(r.glider - r.tug, 0.8, 2.5, "Segler trifft den Aufwind später (s)")
	in_range(r.vy1 - r.vy0, 1.5, 4.5, "Schlepper steigt mit der Luft mehr (m/s)")
	check(r.dy > -2.0, "Schlepper hebt sich beim Einflug gegenüber dem Segler (%.1f m)" % r.dy)


## NRW-Karte: Lage und Höhe bekannter Orte, Bodenbedeckung, Startplatz, Teutoburger Wald
func test_nrw_map() -> void:
	var t := Terrain.new()
	t.generate(4)
	var home := t.home_field()
	check(home.icao == "EDLY" and home.name == "Borken-Hoxfeld", "Startplatz ist EDLY (%s)" % home.name)
	in_range(home.pos.y, 40.0, 55.0, "Platzhöhe EDLY (m)")
	# Entfernungen und Richtungen wie in echt (Maßstab 1:1)
	var at := func(n: String) -> Vector2:
		var lm := t.find_landmark(n)
		check(not lm.is_empty(), "Ort fehlt: " + n)
		return Vector2(lm.pos.x, lm.pos.z) if not lm.is_empty() else Vector2.ZERO
	in_range((at.call("Köln") as Vector2).distance_to(at.call("Münster")) / 1000.0, 121.0, 127.0, "Köln bis Münster (km)")
	in_range((at.call("Aachen") as Vector2).distance_to(at.call("Bielefeld")) / 1000.0, 212.0, 220.0, "Aachen bis Bielefeld (km)")
	check((at.call("Münster") as Vector2).y < (at.call("Köln") as Vector2).y - 100000.0, "Münster liegt nördlich von Köln")
	in_range(t.height_at(at.call("Kahler Asten").x, at.call("Kahler Asten").y), 800.0, 860.0, "Kahler Asten (m)")
	check(t.urban_amount(at.call("Dortmund").x, at.call("Dortmund").y) > 0.5, "Dortmund ist bebaut")
	check(t.is_water(at.call("Möhnetalsperre").x, at.call("Möhnetalsperre").y), "Möhnesee ist Wasser")
	check(t.airfields.size() > 60 and t.landmarks.size() > 350, "Flugplätze (%d) und Orte (%d)" % [t.airfields.size(), t.landmarks.size()])
	# Teutoburger Wald: ganzer Kamm über 1000 m, Luvseite trägt ohne Lücke
	var total := Task._line_length(t.ridge_line)
	in_range(total / 1000.0, 95.0, 115.0, "Länge des Kamms (km)")
	var low := INF
	for p in t.ridge_line:
		low = minf(low, t.height_at(p.x, p.y))
	check(low > 1000.0, "Kamm überall über 1000 m (niedrigste Stelle %.0f m)" % low)
	var w := Weather.new()
	w.apply_preset("wind")
	w.time_of_day = 14.0
	var tasks := Task.build_ridge_tasks(t)
	check(tasks.size() == 2, "zwei Hangflugaufgaben")
	w.wind_from_deg = tasks[1].wind_from
	var f := ThermalField.new(t, w, 3)
	f.clear()
	var weak := 0
	var n := 0
	var s := 0.0
	var len := Task._line_length(tasks[1].ridge_line)
	while s < len:
		var q := Task._along(tasks[1].ridge_line, s)
		n += 1
		weak += 1 if f.ridge_lift(Vector3(q.x, t.height_at(q.x, q.y) + 200.0, q.y)) < 0.8 else 0
		s += 250.0
	check(float(weak) / n < 0.05, "Hangaufwind über 0,8 m/s auf der ganzen Kante (%d von %d Stellen schwächer)" % [weak, n])
	check(t.airfields[tasks[0].home_index(t)].icao == "EDLO", "Hangflugstrecke startet in Oerlinghausen (%s)" % t.airfields[tasks[0].home_index(t)].name)


## Thermik gibt es nur um die Flugzeuge herum, und sie zieht mit ihnen über die Karte
func test_thermal_area() -> void:
	var env := make_env(4)
	var t: Terrain = env.terrain
	var f: ThermalField = env.field
	var hp := Vector2(t.home_field().pos.x, t.home_field().pos.z)
	check(f.thermals_near(hp, 20000.0).size() > 60, "Bärte am Startplatz (%d)" % f.thermals_near(hp, 20000.0).size())
	var far := hp + Vector2(120000.0, 20000.0)
	check(f.thermals_near(far, 20000.0).is_empty(), "weit weg wird keine Thermik gerechnet")
	var m := FlightModel.new(GliderParams.racer_15m())
	m.reset(Vector3(far.x, 1500.0, far.y), 0.0, 28.0)
	f.track(m)
	for i in 5:
		f.update(1.0)
	var here := f.thermals_near(far, 20000.0)
	check(here.size() > 60, "Bärte beim Flugzeug, auch 120 km entfernt (%d)" % here.size())
	check(f.thermals_near(hp, 20000.0).is_empty(), "verlassenes Gebiet ist geräumt")
	var old := here.filter(func(th: Thermal) -> bool: return th.age > 300.0).size()
	check(old > here.size() / 4, "neue Gebiete haben Bärte jeden Alters (%d von %d älter als 5 min)" % [old, here.size()])
	check(f.thermals.size() < 1200, "Zahl der Bärte bleibt begrenzt (%d)" % f.thermals.size())


## Rechengenauigkeit: 100 km neben der Kartenmitte fliegt und rollt alles genauso schnell
func test_far_from_origin() -> void:
	var out: Array[float] = []
	for x0 in [0.0, 100000.0]:
		var m := FlightModel.new(GliderParams.racer_15m())
		m.reset(Vector3(x0, 1500.0, -x0), deg_to_rad(37.0), 100.0 / 3.6)
		var ap := Autopilot.new(m)
		ap.target_ias = 100.0 / 3.6
		var p0 := m.position
		for i in 9600:
			ap.update(1.0 / 960.0)
			m.step(1.0 / 960.0)
		out.append(m.position.distance_to(p0))
	check(absf(out[1] - out[0]) < 0.3, "gleiche Strecke in 10 s nahe und fern der Mitte (%.2f / %.2f m)" % [out[0], out[1]])
	var t := Terrain.new()
	t.generate(4)
	var tug := TowPlane.new()
	var hp: Vector3 = t.home_field().pos
	tug.setup(t, null, hp + Vector3(0, TowPlane.GEAR_H, 0), 0.5, Vector2.ZERO, 900.0, 1.0)
	tug.go()
	var p1 := tug.pos
	var path := 0.0
	for i in 9600:
		tug.advance(1.0 / 960.0)
		path += tug.vel.length() / 960.0
	check(path > 5.0 and absf(tug.pos.distance_to(p1) - path) < 0.1, "Schlepper rollt auch in kleinen Schritten an (%.2f von %.2f m)" % [tug.pos.distance_to(p1), path])
	tug.free()


## Wegpunkte: Lage bekannter Orte, Suche, Umkreis, Bauwerke
func test_places() -> void:
	var t := Terrain.new()
	t.generate(4)
	var pl := t.places
	check(pl.list.size() > 20000, "viele echte Wegpunkte (%d)" % pl.list.size())
	var kinds := {}
	for e in pl.list:
		kinds[e[0]] = int(kinds.get(e[0], 0)) + 1
		if not Places.KINDS.has(e[0]) or absf(e[2]) > Terrain.HALF or absf(e[3]) > Terrain.HALF:
			check(false, "fehlerhafter Eintrag %s" % str(e))
			return
	for k in ["dorf", "burg", "schloss", "kloster", "kirche", "see", "wald", "berg", "turm", "muehle", "kreuz", "tp"]:
		check(int(kinds.get(k, 0)) > 50, "Art %s ist vertreten (%d)" % [k, kinds.get(k, 0)])
	var hp := Vector2(t.home_field().pos.x, t.home_field().pos.z)
	var hits := pl.search("burg gemen", hp)
	check(hits.size() > 0 and pl.list[hits[0]][1] == "Burg Gemen", "Suche findet Burg Gemen")
	if hits.size() > 0:
		var e: Array = pl.list[hits[0]]
		in_range(hp.distance_to(Vector2(e[2], e[3])) / 1000.0, 3.0, 4.5, "Burg Gemen vom Platz (km)")
	check(pl.search("x", hp).is_empty(), "ein Buchstabe sucht noch nicht")
	var near := pl.in_rect(Rect2(hp - Vector2.ONE * 10000.0, Vector2.ONE * 20000.0), 4)
	check(near.size() > 50, "Wegpunkte im 10-km-Umkreis des Platzes (%d)" % near.size())
	check(pl.in_rect(Rect2(hp - Vector2.ONE * 10000.0, Vector2.ONE * 20000.0), 2).size() < near.size(), "Stufen dünnen aus")
	# Bauwerke liegen in ihrer Kachel
	var n := int(Terrain.SIZE / Places.OBJ_TILE)
	var ob := pl.objects()
	var bad := 0
	for k in [Vector2i(17, 20), Vector2i(19, 45), Vector2i(31, 17)]:
		var r := pl.object_range(k.x, k.y)
		check(r.y > r.x, "Bauwerke in Kachel %s (%d)" % [k, r.y - r.x])
		for i in range(r.x, r.y):
			if floori((ob[7 * i + 1] + Terrain.HALF) / Places.OBJ_TILE) != k.x or floori((ob[7 * i + 2] + Terrain.HALF) / Places.OBJ_TILE) != k.y:
				bad += 1
	check(bad == 0 and pl.object_range(n, 0) == Vector2i.ZERO, "Bauwerke sind richtig einsortiert")


# ------------------------------------------------------------------
# Trimmtaste, Navigation, Eigenstarter, Überflüge
# ------------------------------------------------------------------

func make_terrain() -> Terrain:
	var t := Terrain.new()
	t.generate(4)
	return t


## Trimmtaste: danach hält das Flugzeug ohne Knüppel die geflogene Fahrt, auch im Kreis
func test_trim_key() -> void:
	for a in ["pitch_up", "pitch_down"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	for spec in [["racer15", 0.0, 150.0], ["racer15", 0.0, 220.0], ["racer15", 45.0, 100.0], ["racer15", 30.0, 90.0], ["club", 40.0, 88.0], ["motor18", 40.0, 95.0]]:
		for assist in [true, false]:
			var p := GliderParams.by_id(spec[0])
			var m := FlightModel.new(p)
			var pc := PlayerController.new(m)
			pc.pitch_assist = assist
			m.reset(Vector3(0, 3000, 0), 0.0, 100.0 / 3.6)
			m.cmd_flap = Polar.new(p).best_flap(float(spec[2]) / 3.6)
			var v: float = float(spec[2]) / 3.6
			var bank := deg_to_rad(spec[1])
			var ei := 0.0
			var lo := INF
			var hi := 0.0
			var st := 0.0
			for i in 120 * 90:
				m.cmd_aileron = clampf((bank - m.bank()) * 2.0 - m.omega.x, -1, 1)
				m.cmd_rudder = m.coordination_rudder()
				var e := m.turn_elevator() if assist else 0.0
				if i < 120 * 40:
					ei = clampf(ei + (m.ias - v) * 0.01 / 120.0, -0.6, 0.6)
					e += (m.ias - v) * 0.04 + ei - m.omega.y * 0.3 + m._accel * 0.05
				else:
					pc._trim_rest *= exp(-1.0 / 120.0 / 0.45)
					e += pc._trim_rest
				m.cmd_elevator = clampf(e, -1.0, 1.0)
				if i == 120 * 40:
					pc.trim_now()
				m.step(1.0 / 120.0)
				if i > 120 * 41:
					lo = minf(lo, m.ias * 3.6)
					hi = maxf(hi, m.ias * 3.6)
					st = maxf(st, m.stall)
			var what := "%s %d° %d km/h, Assistent %s" % [spec[0], spec[1], spec[2], assist]
			var tol := maxf(7.0, float(spec[2]) * 0.04)
			check(lo > float(spec[2]) - tol and hi < float(spec[2]) + tol, "Trimmtaste hält die Fahrt: %s, war %.0f bis %.0f" % [what, lo, hi])
			check(st < 0.15, "Trimmtaste führt nicht zum Abriss: %s (%.2f)" % [what, st])


func test_navigator() -> void:
	var t := make_terrain()
	var w := Weather.new()
	w.apply_preset("normal")
	var nav := Navigator.new()
	nav.setup(t, w)
	var p := GliderParams.racer_15m()
	var pol := Polar.new(p)
	var m := FlightModel.new(p)
	var home: Dictionary = t.airfields[0]
	m.ground_sampler = t.height_at
	m.reset(home.pos + Vector3(15000.0, 1000.0, 0.0), 0.0, 110.0 / 3.6)
	m.agl = 1000.0
	nav.update(1.0, m, pol, 1.0, null, false, home, [])
	check(nav.wind_source == "forecast", "ohne Kreisflug gilt der Vorhersagewind")
	check(nav.wind.distance_to(w.wind_2d(1000.0)) < 1.5, "Vorhersage liegt nahe am wahren Wind")
	in_range(nav.result.dist, 14900.0, 15100.0, "Entfernung zum Heimatplatz")
	# Gegenprobe: gleiche Rechnung von Hand, Windrichtung West
	var stf := pol.speed_to_fly(1.0).x
	var k := sqrt(Atmosphere.RHO0 / m.density)
	var gs := Navigator.ground_speed(stf * k, nav.wind, Vector2(-1, 0))
	in_range(nav.result.arrive, 1000.0 - 15000.0 / gs * pol.best_sink_at(stf) * k - Navigator.RESERVE - 15.0, 1000.0 - 15000.0 / gs * pol.best_sink_at(stf) * k - Navigator.RESERVE + 15.0, "Ankunftshöhe")
	check(Navigator.ground_speed(30.0, Vector2(10, 0), Vector2(1, 0)) > 39.9 and Navigator.ground_speed(30.0, Vector2(10, 0), Vector2(-1, 0)) < 20.1, "Rückenwind und Gegenwind")
	check(Navigator.ground_speed(30.0, Vector2(0, 40), Vector2(1, 0)) == 0.0, "Seitenwind stärker als die Fahrt: kein Vorankommen")
	check(nav.reachable() >= 1 and nav.range_poly.size() == Navigator.RANGE_DIRS, "Plätze im Gleitbereich und Gleitweite")
	# Strecke: Punkte wählen, anhängen, abfliegen
	var a := nav.pick(Vector2(home.pos.x + 300.0, home.pos.z), 2000.0, false)
	check(a.field and a.name == home.name, "Klick neben den Platz wählt den Platz (%s)" % a.name)
	nav.pick(Vector2(home.pos.x + 40000.0, home.pos.z), 10.0, true)
	check(nav.route.size() == 2, "zweiter Punkt angehängt")
	nav.update(1.0, m, pol, 1.0, null, false, home, [])
	in_range(nav.result.dist, 54500.0, 55500.0, "Strecke über beide Punkte")
	m.position = home.pos + Vector3(100.0, 800.0, 0.0)
	nav.update(1.0, m, pol, 1.0, null, false, home, [])
	check(nav.route.size() == 1 and nav.passed == home.name, "erreichter Punkt fällt aus der Strecke")
	nav.clear()
	nav.update(1.0, m, pol, 1.0, null, false, home, [])
	check(nav.cycle_field() != "" and nav.route.size() == 1, "Taste wählt den nächsten Platz")


## Hangaufwind reicht am hohen Kamm weit hinauf, am Hügel nur knapp darüber
func test_relief_lift() -> void:
	var t := make_terrain()
	var w := Weather.new()
	w.apply_preset("wind")
	var f := ThermalField.new(t, w, 1)
	var crest := t.ridge_line[t.ridge_line.size() / 2]
	check(t.relief_at(crest.x, crest.y) > 400.0, "Kamm: große Hanghöhe (%.0f m)" % t.relief_at(crest.x, crest.y))
	check(t.relief_at(t.airfields[0].pos.x, t.airfields[0].pos.z) < 60.0, "Münsterland: flach")
	# Anteil des Aufwinds, der 250 m höher noch da ist, an steilsten Stellen hoher und niedriger Hänge
	var rest := {"hoch": [], "niedrig": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var wind := w.wind_2d(500.0)
	for i in 60000:
		var x := rng.randf_range(-120000, 120000)
		var z := rng.randf_range(-120000, 120000)
		var r := t.relief_at(x, z)
		var kind := "hoch" if r > 450.0 else ("niedrig" if r > 50.0 and r < 110.0 else "")
		if kind == "" or wind.dot(t.gradient(x, z, 90.0)) < 0.7:
			continue
		var h := t.height_at(x, z)
		var lo := f.ridge_lift(Vector3(x, h + 20.0, z))
		if lo > 0.4:
			(rest[kind] as Array).append(f.ridge_lift(Vector3(x, h + 250.0, z)) / lo)
	for k in rest:
		check((rest[k] as Array).size() > 10, "genug Hänge gefunden: %s (%d)" % [k, (rest[k] as Array).size()])
	if (rest.hoch as Array).size() > 0 and (rest.niedrig as Array).size() > 0:
		rest.hoch.sort()
		rest.niedrig.sort()
		check(rest.hoch[rest.hoch.size() / 2] > 0.25, "hoher Hang trägt 250 m darüber noch (%.2f)" % rest.hoch[rest.hoch.size() / 2])
		check(rest.niedrig[rest.niedrig.size() / 2] < 0.05, "niedriger Hang trägt dort nicht mehr (%.2f)" % rest.niedrig[rest.niedrig.size() / 2])


func _hold(m: FlightModel, seconds: float, kmh: float) -> void:
	for i in int(seconds * 120.0):
		m.cmd_aileron = clampf(-m.bank() * 2.0 - m.omega.x, -1, 1)
		m.cmd_rudder = m.coordination_rudder()
		m.elevator_trim = m.trim_for_ias(kmh / 3.6, m.flap_pos)
		m.step(1.0 / 120.0)


func test_motor() -> void:
	var p := GliderParams.self_launcher()
	var pol := Polar.new(p)
	in_range(pol.best_glide().y, 46.0, 52.0, "Gleitzahl Eigenstarter")
	in_range(pol.min_sink().y, 0.42, 0.60, "geringstes Sinken Eigenstarter")
	# Eigenstart am Boden
	var m := FlightModel.new(p)
	m.motor_faults = false
	m.ground_sampler = func(_x: float, _z: float) -> float: return 50.0
	m.place_on_ground(Vector3(0, 50, 0), 0.0)
	check(m.toggle_motor() != "" and m.motor_on, "Motor lässt sich am Boden einschalten")
	var roll := -1.0
	for i in 120 * 60:
		m.cmd_aileron = clampf(-m.bank() * 2.0 - m.omega.x, -1, 1)
		m.cmd_rudder = m.coordination_rudder()
		m.step(1.0 / 120.0)
		if roll < 0.0 and not m.on_ground:
			roll = Vector2(m.position.x, m.position.z).length()
	check(not m.crashed, "Eigenstart ohne Bruch (%s)" % m.crash_reason)
	in_range(roll, 70.0, 300.0, "Rollstrecke")
	check(m.agl > 60.0, "nach 60 s in der Luft (%.0f m)" % m.agl)
	var h0 := m.position.y
	_hold(m, 60.0, 92.0)
	in_range((m.position.y - h0) / 60.0, 3.5, 5.5, "Steigen mit Motor")
	check(m.motor_fuel < p.fuel_max - 0.5, "Kraftstoff wird verbraucht")
	# abstellen und einfahren: wieder Segelflugzeug
	m.toggle_motor()
	_hold(m, 25.0, 100.0)
	check(m.motor_pos == 0.0 and m.motor_rpm == 0.0, "Motor eingefahren")
	h0 = m.position.y
	var x0 := m.position
	_hold(m, 60.0, 100.0)
	var ld := Vector2(m.position.x - x0.x, m.position.z - x0.z).length() / (h0 - m.position.y)
	# ausgefahren und tot: miserables Gleiten
	m.motor_on = true
	m.motor_dead = true
	_hold(m, 20.0, 95.0)
	h0 = m.position.y
	x0 = m.position
	_hold(m, 60.0, 95.0)
	var ld2 := Vector2(m.position.x - x0.x, m.position.z - x0.z).length() / (h0 - m.position.y)
	check(ld2 < 0.55 * ld and ld2 > 12.0, "stehender Propeller kostet mehr als die halbe Gleitzahl (%.0f statt %.0f)" % [ld2, ld])
	# Anlassen in der Luft: Zeit und Höhe
	m.motor_on = false
	m.motor_dead = false
	_hold(m, 15.0, 95.0)
	h0 = m.position.y
	m.toggle_motor()
	var t := 0.0
	while not m.motor_running() and t < 60.0:
		_hold(m, 0.5, 92.0)
		t += 0.5
	in_range(t, 13.0, 20.0, "Zeit bis der Motor läuft")
	in_range(h0 - m.position.y, 8.0, 45.0, "Höhenverlust beim Anlassen")
	# Kraftstoff leer
	m.motor_fuel = 0.02
	_hold(m, 30.0, 92.0)
	check(not m.motor_running() and m.motor_fuel == 0.0, "ohne Kraftstoff steht der Motor")
	check(m.toggle_motor().contains("Kraftstoff"), "und lässt sich nicht wieder einschalten")
	# Startverweigerung kommt vor, ist aber die Ausnahme
	var first := 0
	var dead := 0
	for i in 300:
		var q := FlightModel.new(p)
		q._rng.seed = 100 + i
		q.motor_fuel = 5.0
		q.motor_pos = 1.0
		q.motor_on = true
		for k in 200:
			q._step_motor(0.02)
		first += 1 if q.motor_running() or q.motor_rpm > 0.15 else 0
		dead += 1 if q.motor_dead else 0
	in_range(first / 300.0, 0.70, 0.90, "springt beim ersten Versuch an")
	in_range(dead / 300.0, 0.01, 0.08, "springt gar nicht an")
	var r := FlightModel.new(GliderParams.racer_15m())
	check(r.toggle_motor().contains("keinen Motor") and not r.motor_on, "ohne Motor passiert nichts")
	r.reset(Vector3(0, 1000, 0), 0.0, 30.0)
	check(r.motor_fuel == 0.0, "und es gibt keinen Kraftstoff")


## Motorlauf zählt für keine Wertung
func test_motor_scoring() -> void:
	var rec := FlightRecorder.new()
	var m := FlightModel.new(GliderParams.self_launcher())
	rec.reset(Vector3.ZERO)
	for i in 300:
		m.position = Vector3(i * 60.0, 1000.0, 0.0)
		m.motor_rpm = 1.0 if i >= 200 else 0.0      # die letzten 100 Punkte mit Motor
		rec.update(2.0, m, false)
	in_range(rec.free_score().free_km, 11.8, 12.1, "freie Strecke endet beim Anlassen")
	in_range(rec.motor_dist, 5500.0, 6100.0, "Motorstrecke wird getrennt geführt")
	in_range(rec.max_dist_from_start, 11800.0, 12100.0, "größter Abstand nur gesegelt")
	check(rec.soaring_parts().size() == 1, "ein Segelabschnitt")
	var t := make_terrain()
	var task := Task.build_tasks(t)[0]
	var g := Glider.new()
	g.flight = m
	g.pilot_name = "Test"
	var rm := RaceManager.new()
	var gs: Array[Glider] = [g]
	rm.setup(task, gs, t)
	g.progress.started = true
	g.progress.next = 1
	var a: Vector2 = task.points[0].pos.lerp(task.points[1].pos, 0.5)
	m.position = Vector3(a.x, 1000.0, a.y)
	m.motor_rpm = 1.0
	m.motor_time = 1.0
	rm._update_glider(g)
	check(g.progress.out, "Motorlauf beendet die Wertung")
	var d := rm.score_distance(g)
	in_range(d, task.leg_length(0) * 0.45, task.leg_length(0) * 0.55, "gewertet bis zum Anlassen")
	m.position = Vector3(task.points[1].pos.x, 1000.0, task.points[1].pos.y)
	rm._update_glider(g)
	check(absf(rm.score_distance(g) - d) < 1.0, "Weiterflug mit Motor zählt nicht")
	g.free()


func test_low_pass() -> void:
	var t := make_terrain()
	var af: Dictionary = t.airfields[0]
	var lp := LowPass.new()
	var got := []
	lp.scored.connect(func(r: Dictionary) -> void: got.append(r))
	var m := FlightModel.new(GliderParams.racer_15m())
	m.ground_sampler = t.height_at
	var h := deg_to_rad(float(af.heading))
	var d := Vector3(sin(h), 0.0, -cos(h))
	var v := 230.0 / 3.6
	m.reset(af.pos - d * 1500.0 + Vector3.UP * 12.0, h, v)
	var dt := 1.0 / 60.0
	for i in 60 * 60:
		var s := -1500.0 + v * i * dt
		var alt := 10.0 if s < 700.0 else 10.0 + minf((s - 700.0) * 0.5, 160.0)
		m.position = af.pos + d * s + Vector3.UP * (alt + FlightModel.GEAR_HEIGHT)
		m.velocity = d * v + Vector3.UP * (v * 0.5 if alt > 10.0 and alt < 170.0 else 0.0)
		m.agl = m.position.y - t.height_at(m.position.x, m.position.z)
		m.ias = v
		lp.update(dt, m, t)
	check(lp.state == LowPass.State.CIRCUIT, "Überflug erkannt, wartet auf die Landung (%d)" % lp.state)
	in_range(float(lp.result.get("v", 0.0)) * 3.6, 228.0, 232.0, "gemessene Fahrt")
	in_range(float(lp.result.get("gain", 0.0)), 120.0, 165.0, "Hochziehen gemessen")
	var before := int(lp.result.get("points", 0))
	m.position = af.pos + Vector3.UP * FlightModel.GEAR_HEIGHT
	m.on_ground = true
	m.stopped = true
	m.ias = 0.0
	lp.update(dt, m, t)
	check(got.size() == 1 and got[0].landed and int(got[0].points) == before + 20, "Landung bringt 20 Punkte dazu")
	check(LowPass.points(250.0, 9.0, 0.0, 250.0, false) == 80, "perfekter Überflug: 80 Punkte")
	check(LowPass.points(250.0, 9.0, 0.0, 250.0, true) == 50, "über der Höchstfahrt keine Fahrtpunkte")
	check(LowPass.points(170.0, 50.0, 80.0, 10.0, false) < 15, "schwacher Überflug: wenig Punkte")
	# normale Landung ist kein Überflug
	var lp2 := LowPass.new()
	m.on_ground = false
	m.stopped = false
	m.ias = 95.0 / 3.6
	m.agl = 10.0
	lp2.update(dt, m, t)
	check(lp2.state == LowPass.State.IDLE, "Landeanflug zählt nicht")


## Tiefflugstrecken: alle Tore liegen frei, und ein einfacher Pilot schafft sie ohne Motor
func test_gate_runs() -> void:
	var t := make_terrain()
	for id in ["kamm", "hermann", "rursee"]:
		var run := GateRun.new()
		get_root().add_child(run)
		run.build(id, t, t.airfields[0])
		check(run.gates.size() >= 5, "%s: genug Tore" % id)
		for g in run.gates:
			check(float(g.pos.y) - t.height_at(g.pos.x, g.pos.z) >= 60.0, "%s: Tor %s über Grund" % [id, g.name])
		var w := Weather.new()
		var c: Dictionary = GateRun.COURSES[id]
		w.apply_preset(str(c.weather))
		w.time_of_day = 14.0
		if run.wind_from >= 0.0:
			w.wind_from_deg = run.wind_from
		if (c.wind as Array).size() == 2:
			w.wind_from_deg = c.wind[0]
			w.wind_speed = c.wind[1]
		var f := ThermalField.new(t, w, 7)
		var m := FlightModel.new(GliderParams.racer_15m())
		m.air_sampler = func(p: Vector3) -> Vector3:
			var u := w.wind_2d(p.y)
			return Vector3(u.x, f.ridge_lift(p), u.y)
		m.ground_sampler = t.height_at
		m.reset(run.start_pos, atan2(run.start_dir.x, -run.start_dir.y), run.start_ias)
		var ap := Autopilot.new(m)
		var ends := []
		run.finished.connect(func(s: float, miss: int) -> void: ends.append([s, miss]))
		var tt := 0.0
		var low := INF
		while tt < 1200.0 and ends.is_empty() and not m.crashed:
			var g: Dictionary = run.gates[mini(run.next, run.gates.size() - 1)]
			var to := Vector2(g.pos.x - m.position.x, g.pos.z - m.position.z)
			var dist := maxf(to.length(), 50.0)
			var want := rad_to_deg(atan2(to.x, -to.y))
			ap.target_bank = clampf(deg_to_rad(wrapf(want - m.track_deg(), -180.0, 180.0)) * 1.6, -0.9, 0.9)
			# Überhöhung gegenüber dem Tor in Fahrt umsetzen
			var over := m.position.y - float(g.pos.y) - dist / 45.0
			ap.target_ias = clampf(105.0 + over * 0.7, 88.0, 210.0) / 3.6
			for k in 6:
				ap.update(1.0 / 120.0)
				m.step(1.0 / 120.0)
			tt += 0.05
			low = minf(low, m.agl)
			run.update(0.05, m.position)
			if OS.has_environment("TRACE") and fmod(tt, 10.0) < 0.05:
				print("      %3d s Tor %d in %.1f km  h %d, Tor %d, Grund %d, %d km/h, Luft %+.1f, Bank %d" % [tt, run.next + 1, dist / 1000.0, m.position.y, g.pos.y, m.agl, m.ias * 3.6, m.air_sampler.call(m.position).y, rad_to_deg(m.bank())])
		check(not m.crashed, "%s: ohne Bruch durchgeflogen (%s bei Tor %d)" % [id, m.crash_reason, run.next + 1])
		check(not ends.is_empty(), "%s: Ziel erreicht (Tor %d von %d, %d m Grund)" % [id, run.next + 1, run.gates.size(), roundi(m.agl)])
		if not ends.is_empty():
			check(int(ends[0][1]) <= 1, "%s: höchstens ein Tor verfehlt (%d)" % [id, ends[0][1]])
			print("    %s: %s, %d verfehlt, tiefste Höhe %d m" % [id, RaceManager.fmt_time(ends[0][0]), ends[0][1], roundi(low)])
		run.free()


## Flügel biegt sich unter Last nach oben und bleibt dabei zusammenhängend
func test_flex() -> void:
	for p in GliderParams.all_types():
		var v := GliderVisual.new()
		get_root().add_child(v)
		v.build(p, Color.RED)
		var m := FlightModel.new(p)
		m.reset(Vector3(0, 1000, 0), 0.0, 30.0)
		var tip := []
		for g in [1.0, 4.0]:
			v._bend = g
			v._bend_v = 0.0
			m.load_factor = g
			v._animate_bend(m)
			var at := Vector3(p.span * 0.1, 0, 0)
			for k in range(3, -1, -1):
				at = (v._joints[1.0][k] as Node3D).transform * at
			tip.append(at.y)
			check(absf((v._joints[1.0][3] as Node3D).rotation.z + (v._joints[-1.0][3] as Node3D).rotation.z) < 1e-5, "%s: beide Seiten gleich" % p.id)
		in_range(tip[1] - tip[0], 0.3, 3.0, "%s: Spitze hebt sich von 1 g auf 4 g" % p.id)
		check((v._flap[1.0] as Array).size() == 2 and (v._ail[-1.0] as Array).size() == 2, "%s: Klappen und Querruder an den Stücken" % p.id)
		check((v._mast != null) == p.motor, "%s: Motormast nur beim Eigenstarter" % p.id)
		v.free()


func _pilot(kind: GliderParams, t: Terrain, preset: String, from: float, speed: float) -> Glider:
	var w := Weather.new()
	w.apply_preset(preset)
	w.time_of_day = 14.0
	w.wind_from_deg = from
	w.wind_speed = speed
	var f := ThermalField.new(t, w, 5)
	var g := Glider.new()
	g.setup(kind, f, t, false, "Abnahme", Color.WHITE, AIPilot.personality("expert"), 9)
	return g


func _land(g: Glider, af: Dictionary, lp: LowPass, t: Terrain) -> bool:
	var dt := 1.0 / 120.0
	g.ai.land_at(af)
	for i in int(700.0 / dt):
		g.ai.update(dt)
		g.flight.step(dt)
		if lp:
			lp.update(dt, g.flight, t)
		if g.flight.crashed or (g.flight.on_ground and g.flight.stopped):
			break
	return g.flight.on_ground and g.flight.stopped and not g.flight.crashed


## Ganzer Sportflug mit echter Physik: Start wie im Modus "Überflug am Platz", andrücken,
## tief über die Bahn, hochziehen, Platzrunde, Landung
func test_pass_and_land() -> void:
	var t := make_terrain()
	var af := t.home_field()
	for kind in [GliderParams.racer_15m(), GliderParams.club_class()]:
		var g := _pilot(kind, t, "normal", 250.0, 2.0)
		var run := GateRun.new()
		get_root().add_child(run)
		run.build("pass", t, af)
		g.place(run.start_pos, atan2(run.start_dir.x, -run.start_dir.y), run.start_ias)
		var m := g.flight
		var lp := LowPass.new()
		var got := []
		lp.scored.connect(func(r: Dictionary) -> void: got.append(r))
		var ap := Autopilot.new(m)
		var hp := Vector2(af.pos.x, af.pos.z)
		var vmax := 0.0
		var gmax := 0.0
		var dt := 1.0 / 120.0
		var stage := 0
		var ramp := 0.0
		for i in 120 * 200:
			var p := Vector2(m.position.x, m.position.z)
			var s := (p - hp).dot(run.start_dir)
			var side := (p - hp).dot(Vector2(-run.start_dir.y, run.start_dir.x))
			var want := rad_to_deg(atan2(run.start_dir.x, -run.start_dir.y)) - clampf(side * 0.15, -20.0, 20.0)
			ap.target_bank = clampf(deg_to_rad(wrapf(want - m.track_deg(), -180.0, 180.0)) * 1.5, -0.6, 0.6)
			var h := m.position.y - float(af.pos.y)
			if stage == 0:
				# auf einer Gleitbahn zum Bahnanfang, dann knapp über dem Boden
				var path := maxf(15.0, (-s - 500.0) * 0.16)
				ap.target_vs = clampf((path - h) * 0.35 - (0.16 * m.ias if path > 15.0 else 0.0), -14.0, 6.0)
				if s > -250.0:
					stage = 1
			else:
				ap.target_vs = NAN
				ramp = move_toward(ramp, 32.0 if m.ias > 36.0 else -4.0, dt * (14.0 if m.ias > 36.0 else 22.0))
				ap.target_pitch = deg_to_rad(ramp)
				if m.ias < 36.0 and ramp <= 0.0:
					break
			ap.update(dt)
			m.step(dt)
			lp.update(dt, m, t)
			vmax = maxf(vmax, m.ias * 3.6)
			gmax = maxf(gmax, m.load_factor)
			if m.crashed:
				break
		check(not m.crashed, "%s: Überflug ohne Bruch (%s)" % [kind.id, m.crash_reason])
		in_range(vmax, 180.0, kind.vne * 3.6, "%s: Fahrt im Überflug" % kind.id)
		check(m.position.y - float(af.pos.y) > 90.0, "%s: Höhe nach dem Hochziehen reicht für die Platzrunde (%.0f m)" % [kind.id, m.position.y - float(af.pos.y)])
		# Gegenanflug 280 m neben der Bahn, dann übernimmt der Landeanflug
		var right := Vector2(-run.start_dir.y, run.start_dir.x)
		ap.target_pitch = NAN
		ap.target_ias = 100.0 / 3.6
		for i in 120 * 120:
			var aim := hp - run.start_dir * 900.0 + right * 280.0
			var to := aim - Vector2(m.position.x, m.position.z)
			if to.length() < 200.0 or m.agl < 55.0 or m.crashed:
				break
			ap.target_bank = clampf(deg_to_rad(wrapf(rad_to_deg(atan2(to.x, -to.y)) - m.track_deg(), -180.0, 180.0)) * 1.5, -0.65, 0.65)
			ap.update(dt)
			m.step(dt)
			lp.update(dt, m, t)
		check(_land(g, af, lp, t), "%s: Landung nach dem Überflug (%s)" % [kind.id, m.crash_reason])
		check(got.size() == 1 and got[0].landed, "%s: gewertet mit Landung (Zustand %d, Lage zur Bahn %s, Bauch %s, Wertungen %d)" % [kind.id, lp.state, LowPass.along(af, m.position), m.belly, got.size()])
		if got.size() > 0:
			check(int(got[0].points) > 60, "%s: ordentliche Punktzahl (%d)" % [kind.id, got[0].points])
			print("    %s: %d Punkte, %d km/h, %d m hoch, +%d m, %.1f g" % [kind.id, got[0].points, roundi(float(got[0].v) * 3.6), roundi(got[0].h), roundi(got[0].gain), gmax])
		run.free()
		g.free()


## Eigenstarter als Heimkehrhilfe: 25 km vor dem Platz mit 350 m Höhe, ohne Motor nicht zu
## schaffen; Motor anlassen, steigen, einfahren, heimgleiten, landen
func test_motor_home() -> void:
	var t := make_terrain()
	var af := t.home_field()
	var g := _pilot(GliderParams.self_launcher(), t, "normal", 250.0, 4.0)
	var m := g.flight
	m.motor_faults = false
	g.place(af.pos + Vector3(25000.0, 0.0, 0.0) + Vector3.UP * 350.0, -PI / 2.0, 95.0 / 3.6)
	var pol := Polar.new(m.params)
	check(350.0 / 25000.0 < 1.0 / pol.best_glide().y, "ohne Motor nicht erreichbar")
	var ap := Autopilot.new(m)
	var dt := 1.0 / 120.0
	m.toggle_motor()
	var low := INF
	var stage := 0
	var need := 0.0
	for i in 120 * 1500:
		var to := Vector2(af.pos.x - m.position.x, af.pos.z - m.position.z)
		ap.target_bank = clampf(deg_to_rad(wrapf(rad_to_deg(atan2(to.x, -to.y)) - m.track_deg(), -180.0, 180.0)) * 1.5, -0.6, 0.6)
		var h := m.position.y - float(af.pos.y)
		need = to.length() / 30.0 + 200.0
		if stage == 0 and h > need:
			stage = 1
			m.toggle_motor()
		ap.target_ias = (92.0 if stage == 0 else 110.0) / 3.6
		ap.update(dt)
		m.step(dt)
		low = minf(low, m.agl)
		if m.crashed or to.length() < 1500.0:
			break
	check(low > 250.0, "Anlassen kostet nur wenig Höhe (tiefste %.0f m)" % low)
	check(stage == 1 and not m.motor_running() and m.motor_pos == 0.0, "Motor wieder eingefahren")
	in_range(m.motor_fuel, 2.0, 7.5, "Kraftstoff übrig")
	check(_land(g, af, null, t), "gelandet am Heimatplatz (%s)" % m.crash_reason)
	check(Vector2(m.position.x - af.pos.x, m.position.z - af.pos.z).length() < 1200.0, "am Platz")
	g.free()


## Tastatur: eine Sekunde Höhenruder bleibt auch bei hoher Fahrt beherrschbar
func test_key_pitch() -> void:
	for a in PlayerController.CONT_ACTIONS:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	for kmh in [95.0, 180.0, 230.0]:
		for act in ["pitch_up", "pitch_down"]:
			var m := FlightModel.new(GliderParams.racer_15m())
			var pc := PlayerController.new(m)
			m.reset(Vector3(0, 2000, 0), 0.0, kmh / 3.6)
			m.elevator_trim = m.trim_for_ias(kmh / 3.6, m.flap_pos)
			var hi := 1.0
			var lo := 1.0
			for i in 120 * 4:
				pc.ext_input = {"_": 1.0, act: 1.0 if i >= 240 and i < 360 else 0.0}
				pc.update(1.0 / 120.0)
				m.step(1.0 / 120.0)
				if i > 240:
					hi = maxf(hi, m.load_factor)
					lo = minf(lo, m.load_factor)
			if act == "pitch_up":
				in_range(hi, 1.2, 3.5, "1 s Ziehen bei %d km/h (g)" % kmh)
			else:
				in_range(lo, -1.6, 0.8, "1 s Drücken bei %d km/h (g)" % kmh)


func _key_actions() -> void:
	for a in PlayerController.CONT_ACTIONS + ["flap_neg", "flap_pos", "trim_set", "mc_up", "mc_down"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a)


## Endanflug über ebenem Boden, Rad draußen: [Flugmodell, Steuerung]
func _approach(kind: String, kmh: float, brake: float, h: float) -> Array:
	_key_actions()
	var m := FlightModel.new(GliderParams.by_id(kind))
	m.ground_sampler = func(_x: float, _z: float) -> float: return 0.0
	m.reset(Vector3(0.0, h, 0.0), 0.0, kmh / 3.6)
	m.gear_down = true
	m.gear_pos = 1.0
	m.cmd_airbrake = brake
	m.airbrake = brake
	return [m, PlayerController.new(m)]


## Landung mit An/Aus-Tasten und Reaktionszeit: {vz, balloon, hop, presses, crash}
func _key_landing(kind: String, kmh: float, brake: float, react: float, herr: float, hold: bool) -> Dictionary:
	var a := _approach(kind, kmh, brake, 30.0)
	var m: FlightModel = a[0]
	var pc: PlayerController = a[1]
	var out := {"vz": 99.0, "balloon": 0.0, "hop": 0.0, "presses": 0, "stall": false}
	var td := []
	m.touched_down.connect(func(v: float) -> void: td.append(-v))
	var seen := []
	var key := false
	var low := 99.0
	var started := false
	var after := 0
	for i in 120 * 60:
		var h := m.agl - FlightModel.GEAR_HEIGHT
		if i % 6 == 0:
			seen.append([h + herr * clampf(h / 5.0, 0.15, 1.0), m.velocity.y])
		if seen.size() > int(react * 20.0):
			var o: Array = seen.pop_front()
			started = started or o[0] < clampf(-o[1] * 1.6 + 1.5, 3.0, 12.0)
			var want := -maxf(o[0] * 0.35, 0.4)
			var k: bool = started and (hold or o[1] < want + (0.1 if key else -0.3))
			if not td.is_empty():
				k = hold and after < 240          # Taste nach dem Aufsetzen noch zwei Sekunden halten
			if k and not key:
				out.presses += 1
			key = k
		pc.ext_input = {"_": 1.0, "pitch_up": 1.0 if key else 0.0}
		pc.update(1.0 / 120.0)
		m.step(1.0 / 120.0)
		if not td.is_empty():
			after += 1
			m.cmd_airbrake = 1.0
			out.hop = maxf(out.hop, m.agl - FlightModel.GEAR_HEIGHT)
		elif started:
			low = minf(low, h)
			out.balloon = maxf(out.balloon, h - low)
			out.stall = out.stall or (m.stall > 0.3 and h > 1.0)
		if m.crashed or m.stopped:
			break
	if not td.is_empty():
		out.vz = td[0]
	out["crash"] = m.crash_reason
	return out


## Abnahme des Councils: Mit Tasten und menschlicher Reaktionszeit gelingt das Abfangen
func test_flare_keys() -> void:
	_flare_keys(["motor18", "racer15"])


func test_flare_keys2() -> void:
	_flare_keys(["club", "trainer2"])


func _flare_keys(kinds: Array) -> void:
	for kind in kinds:
		var soft := 0
		var n := 0
		var worst := 0.0
		for kmh in [88.0, 96.0, 105.0]:
			for brake in [0.0, 0.3, 0.7, 1.0]:
				for c in [[0.25, 0.0, false], [0.4, 0.8, false], [0.4, -0.8, false], [0.3, 0.0, true]]:
					var r := _key_landing(kind, kmh, brake, c[0], c[1], c[2])
					n += 1
					if r.vz < 1.5:
						soft += 1
					worst = maxf(worst, r.vz)
					if r.crash != "" or r.balloon > 0.5 or r.hop > 0.2 or r.stall or r.presses > 4:
						check(false, "%s %d km/h Klappen %.1f %s: %s" % [kind, kmh, brake, c, r])
		check(soft >= n * 0.95, "%s: %d von %d Landungen unter 1,5 m/s, schlechteste %.1f" % [kind, soft, n, worst])


## Die Hilfe greift nur im Landeanflug, gibt weich ab und landet nicht von allein
func test_flare_limits() -> void:
	var pull := {"_": 1.0, "pitch_up": 1.0}
	# Motorlauf, Seil, Steilkurve, schneller Überflug, zu hoch, Hilfe aus: gewöhnlicher Knüppel
	for c in ["motor", "seil", "kurve", "schnell", "hoch", "aus", "normal"]:
		var a := _approach("motor18", 170.0 if c == "schnell" else 95.0, 0.0, 40.0 if c == "hoch" else 8.0)
		var m: FlightModel = a[0]
		var pc: PlayerController = a[1]
		m.step(1.0 / 120.0)               # Höhe und Fahrt einmal ausrechnen lassen
		match c:
			"motor":
				m.motor_rpm = 1.0
				m.motor_pos = 1.0
			"seil":
				m.ext_force = Vector3(0.0, 0.0, -1500.0)
			"kurve":
				m.basis = m.basis * Basis(Vector3.FORWARD, deg_to_rad(30.0))
			"aus":
				pc.flare_assist = false
		m.velocity.y = -1.5
		pc.ext_input = pull
		pc.update(1.0 / 120.0)
		check(pc.flare_on == (c == "normal"), "Abfanghilfe bei \"%s\": %s" % [c, pc.flare_on])
	# Ohne Zutun wird nicht abgefangen
	var b := _approach("motor18", 95.0, 0.5, 20.0)
	var hit := [0.0]
	(b[0] as FlightModel).touched_down.connect(func(v: float) -> void: hit[0] = -v)
	for i in 120 * 30:
		b[1].ext_input = {"_": 1.0}
		b[1].update(1.0 / 120.0)
		b[0].step(1.0 / 120.0)
		if b[0].on_ground or b[0].crashed:
			break
	check(b[0].crashed or hit[0] > 1.2, "ohne Ziehen setzt das Flugzeug mit dem Sinken des Anflugs auf (%.1f m/s)" % hit[0])
	# Austrimmen, Klappenhebel und Loslassen in der Höhe rucken nicht
	for c in ["trimmen", "klappe", "loslassen"]:
		var a := _approach("motor18", 100.0, 0.3, 14.0 if c == "loslassen" else 6.0)
		var m: FlightModel = a[0]
		var pc: PlayerController = a[1]
		var p0 := 0.0
		var dev := 0.0
		for i in 120 * 2:
			pc.ext_input = pull if i < 60 else {"_": 1.0}
			if i == 90:
				if c == "trimmen":
					pc.trim_now()
				elif c == "klappe":
					m.cmd_flap += 1
			pc.update(1.0 / 120.0)
			m.step(1.0 / 120.0)
			if i == 90:
				p0 = m.pitch()
			elif i > 90 and i < 150:
				dev = maxf(dev, absf(m.pitch() - p0))
		check(rad_to_deg(dev) < 2.5, "%s im Abfangen: Nase wandert in einer halben Sekunde nur %.1f Grad" % [c, rad_to_deg(dev)])
	# Ziehen allein führt nie ins Steigen, auch nicht mit viel Fahrt
	for kmh in [95.0, 120.0]:
		var a := _approach("racer15", kmh, 0.3, 10.0)
		var up := -9.0
		a[0].velocity.y = -1.0
		for i in 120 * 5:
			a[1].ext_input = pull
			a[1].update(1.0 / 120.0)
			a[0].step(1.0 / 120.0)
			up = maxf(up, a[0].velocity.y)
		check(up < 0.3, "5 s Ziehen bei %d km/h: höchstens %.2f m/s Steigen" % [kmh, up])


## Befunde aus der Abnahme: Durchstarten, überflüssiger Zug, Austrimmen mit gehaltener Taste,
## tiefer Hangflug mit festem Rad, zu schneller Anflug
func test_flare_escape() -> void:
	var pull := {"_": 1.0, "pitch_up": 1.0}
	for kind in ["racer15", "motor18"]:
		for start in [14.0, 6.0]:
			var a := _approach(kind, 110.0, 0.0, start)
			var m: FlightModel = a[0]
			m.velocity.y = -1.0
			var low := 99.0
			var top := 0.0
			for i in 120 * 6:
				a[1].ext_input = pull
				a[1].update(1.0 / 120.0)
				m.step(1.0 / 120.0)
				low = minf(low, m.agl)
				top = maxf(top, m.agl)
			check(not m.crashed and top > start + 5.0 and low > start - 3.0, "%s: Klappen drin, weiterziehen in %d m führt nach oben (tiefster Punkt %.1f, höchster %.1f m)" % [kind, start, low, top])
	# Klappen im Abfangen einfahren und weiterziehen: ebenfalls Durchstarten
	var g := _approach("motor18", 105.0, 0.4, 10.0)
	g[0].velocity.y = -2.0
	for i in 120 * 6:
		if i == 60:
			g[0].cmd_airbrake = 0.0
		g[1].ext_input = pull
		g[1].update(1.0 / 120.0)
		g[0].step(1.0 / 120.0)
	check(not g[0].crashed and g[0].agl > 9.0, "Klappen einfahren und ziehen: Durchstarten (%.1f m)" % g[0].agl)
	# Durchstarten bleibt Durchstarten, auch wenn dabei die Maus wackelt (Landen mit Maus)
	var w := _approach("motor18", 110.0, 0.0, 14.0)
	w[0].velocity.y = -1.0
	w[1].mouse_landing = true
	for i in 120 * 6:
		var ev := InputEventMouseMotion.new()
		ev.screen_relative = Vector2(0.0, 0.5 if i % 20 < 10 else -0.5)
		if i > 240:
			w[1].handle_event(ev)
		w[1].ext_input = pull
		w[1].update(1.0 / 120.0)
		w[0].step(1.0 / 120.0)
	check(not w[0].crashed and w[0].agl > 19.0, "Durchstarten mit wackelnder Maus (%.1f m)" % w[0].agl)
	# auch aus gut 2 m, wenn die Klappen gerade eingefahren wurden
	var g2 := _approach("motor18", 108.0, 0.4, 3.0)
	g2[0].velocity.y = -1.2
	for i in 120 * 6:
		if i == 30:
			g2[0].cmd_airbrake = 0.0
		g2[1].ext_input = pull
		g2[1].update(1.0 / 120.0)
		g2[0].step(1.0 / 120.0)
	check(not g2[0].crashed and g2[0].agl > 5.0, "Durchstarten aus gut 2 m (%.1f m)" % g2[0].agl)
	# Ziehen, obwohl das Flugzeug kaum sinkt oder in einer Böe steigt: 0,5 s, loslassen, noch einmal
	for vy in [0.5, 0.0, -0.15, -0.3]:
		for br in [0.0, 0.3]:
			var a := _approach("motor18", 95.0, br, 10.0)
			var m: FlightModel = a[0]
			m.velocity.y = vy
			var up := 0.0
			for i in 120 * 3:
				var on: bool = (i > 1 and i < 60) or (i > 80 and i < 140)
				a[1].ext_input = pull if on else {"_": 1.0}
				a[1].update(1.0 / 120.0)
				m.step(1.0 / 120.0)
				up = maxf(up, m.agl - 10.0)
			check(up < 0.8, "Zug bei %.2f m/s, Klappen %.1f: steigt höchstens %.2f m" % [vy, br, up])
	# T mit gehaltener Taste: S bleibt wirksam
	var t := _approach("motor18", 98.0, 0.5, 6.0)
	t[0].velocity.y = -2.5
	var td := [99.0]
	t[0].touched_down.connect(func(v: float) -> void: td[0] = minf(td[0], -v))
	for i in 120 * 20:
		t[1].ext_input = pull
		if i == 20:
			t[1].trim_now()
		t[1].update(1.0 / 120.0)
		t[0].step(1.0 / 120.0)
		if t[0].on_ground or t[0].crashed:
			break
	check(not t[0].crashed and td[0] < 1.2, "Austrimmen mit gehaltenem S: Aufsetzen mit %.1f m/s" % td[0])
	# Doppelsitzer tief am Hang, fern vom Platz: Ziehen lässt steigen
	for near in [false, true]:
		var a := _approach("trainer2", 100.0, 0.0, 12.0)
		a[0].step(1.0 / 120.0)
		a[0].velocity.y = -0.8
		a[1].near_field = near
		a[1].ext_input = pull
		a[1].update(1.0 / 120.0)
		check(a[1].flare_on == near, "festes Rad, Platz in der Nähe %s: Abfanghilfe %s" % [near, a[1].flare_on])
	var f := _approach("motor18", 140.0, 0.0, 12.0)
	f[0].step(1.0 / 120.0)
	f[0].velocity.y = -2.0
	check(f[1].too_fast(), "140 km/h im Endteil: Hinweis zu schnell")
	f[0].gear_pos = 0.0
	check(not f[1].too_fast(), "Überflug mit eingefahrenem Rad: kein Hinweis")


## Landen am Hang: Sinken zählt gegen das Gelände, bergauf wie bergab, ohne Hüpfen
func test_slope_landing() -> void:
	for grade in [-0.10, -0.05, 0.05, 0.10]:
		for kind in ["motor18", "club"]:
			var m := FlightModel.new(GliderParams.by_id(kind))
			m.ground_sampler = func(_x: float, z: float) -> float: return -z * grade
			m.reset(Vector3(0.0, 9.0, 0.0), 0.0, 95.0 / 3.6)
			m.velocity.y = 95.0 / 3.6 * grade - 1.8
			m.gear_down = true
			m.gear_pos = 1.0
			m.cmd_airbrake = 1.0 if grade < -0.07 else 0.5      # steil bergab schwebt man sonst ewig
			m.airbrake = m.cmd_airbrake
			var pc := PlayerController.new(m)
			var hits := []
			m.touched_down.connect(func(v: float) -> void: hits.append(-v))
			var key := false
			var hop := 0.0
			for i in 120 * 40:
				var h := pc.wheel_height()
				key = hits.is_empty() and h < 6.0 and pc.closure() > maxf(h * 0.35, 0.4) + (0.0 if key else 0.3)
				pc.ext_input = {"_": 1.0, "pitch_up": 1.0 if key else 0.0}
				pc.update(1.0 / 120.0)
				m.step(1.0 / 120.0)
				if not hits.is_empty():
					hop = maxf(hop, h)
					m.cmd_airbrake = 1.0
				if m.crashed or m.stopped:
					break
			check(not m.crashed and hits.size() == 1 and hits[0] > 0.0 and hits[0] < 2.0 and hop < 0.2, "%s bei %d %% Neigung: Aufsetzen %s m/s, Sprung %.2f m %s" % [kind, roundi(grade * 100.0), hits, hop, m.crash_reason])
	# harter Aufprall bergauf ist hart, auch wenn die Bahn gegen den Horizont flach ist
	var b := FlightModel.new(GliderParams.by_id("motor18"))
	b.ground_sampler = func(_x: float, z: float) -> float: return -z * 0.10
	b.reset(Vector3(0.0, 1.2, 0.0), 0.0, 95.0 / 3.6)
	b.velocity.y = -2.2
	b.gear_down = true
	b.gear_pos = 1.0
	for i in 120:
		b.step(1.0 / 120.0)
	check(b.crashed, "4,8 m/s gegen den Hang sind ein Bruch (%s)" % b.crash_reason)


## Nach dem Aufsetzen bleibt das Flugzeug unten, auch schnell und mit gehaltenem Knüppel
func test_rollout() -> void:
	for kind in ["racer15", "motor18", "club", "trainer2"]:
		var hop := 0.0
		for kmh in [80.0, 95.0, 105.0]:
			for pull in [0.0, 1.0]:
				var a := _approach(kind, kmh, 0.5, FlightModel.GEAR_HEIGHT + 0.3)
				var m: FlightModel = a[0]
				m.velocity.y = -1.0
				var down := false
				for i in 120 * 8:
					a[1].ext_input = {"_": 1.0, "pitch_up": pull if down else 0.0}
					a[1].update(1.0 / 120.0)
					m.step(1.0 / 120.0)
					down = down or m.on_ground
					if down:
						hop = maxf(hop, m.agl - FlightModel.GEAR_HEIGHT)
		check(hop < 0.2, "%s springt nach dem Aufsetzen nicht (%.2f m)" % [kind, hop])


## Maus oder Touchpad im Endteil: stufenlos, bleibt stehen, übernimmt nur, wenn es nach Landung aussieht
func test_mouse_landing() -> void:
	for brake in [0.0, 0.4, 0.8]:
		var a := _approach("motor18", 96.0, brake, 30.0)
		var m: FlightModel = a[0]
		var pc: PlayerController = a[1]
		pc.mouse_landing = true
		var vz := [99.0]
		m.touched_down.connect(func(v: float) -> void: vz[0] = minf(vz[0], -v))
		var c_old := 0.0
		for i in 120 * 60:
			var c := pc.closure()
			var h := maxf(pc.wheel_height() - c * 0.6, 0.0)
			if pc.wheel_height() < 9.0 and not m.on_ground:
				var ev := InputEventMouseMotion.new()
				ev.screen_relative = Vector2(0.0, clampf((c_old - maxf(h * 0.35, 0.4)) * 0.6, -3.5, 3.5))
				pc.handle_event(ev)
			if i % 30 == 0:
				c_old = c
			pc.ext_input = {"_": 1.0}
			pc.update(1.0 / 120.0)
			m.step(1.0 / 120.0)
			if m.on_ground or m.crashed:
				break
		check(not m.crashed and vz[0] < 2.0, "Maus, Klappen %.1f: Aufsetzen mit %.1f m/s" % [brake, vz[0]])
	var a := _approach("motor18", 96.0, 0.4, 30.0)
	a[0].velocity.y = -2.0
	a[1].update(1.0 / 120.0)
	a[0].step(1.0 / 120.0)
	check(a[1].wants_mouse_landing(), "Endteil mit Rad und Klappen: Maus darf übernehmen")
	a[0].gear_pos = 0.0
	a[0].airbrake = 0.0
	check(not a[1].wants_mouse_landing(), "tief mit eingefahrenem Rad und Klappen: nicht")


## Tastenbelegung: jede Aktion steht genau einmal in den Themen, Zurücksetzen liegt auf keiner
## Taste, alte Einstellungen ziehen mit um
func test_key_groups() -> void:
	var st: Node = load("res://scripts/core/settings.gd").new()
	var seen := {}
	for g in st.GROUPS:
		for row in g[1]:
			for act in row[0]:
				seen[act] = int(seen.get(act, 0)) + 1
	var names := []
	var keys := {}
	for a in st.ACTIONS:
		names.append(a[0])
		for k in a[2]:
			check(not keys.has(k), "Taste %s nur einmal vergeben" % OS.get_keycode_string(k))
			keys[k] = a[0]
	check(seen.keys().all(func(k: String) -> bool: return seen[k] == 1 and names.has(k)) and seen.size() == names.size(), "alle %d Aktionen genau einmal eingeordnet" % names.size())
	check(not names.has("reset"), "Zurücksetzen gibt es nur im Menü")
	check(keys.get(KEY_R, "") == "help", "R zeigt die Tastenbelegung")
	st.free()
	var path := "user://test_keys2.cfg"
	for c in [["alt", {"reset": [KEY_R], "help": [KEY_F1]}, [KEY_R], [KEY_1]],
			["R selbst vergeben", {"reset": [KEY_9], "help": [KEY_F1], "map": [KEY_R]}, [KEY_F1], [KEY_1]],
			["Hilfe selbst vergeben", {"reset": [KEY_R], "help": [KEY_F2]}, [KEY_F2], [KEY_1]],
			["1 selbst vergeben", {"reset": [KEY_R], "help": [KEY_F1], "map": [KEY_1]}, [KEY_R], []]]:
		var cf := ConfigFile.new()
		cf.set_value("keys", "sky_look", [KEY_SPACE])
		for k in c[1].keys():
			cf.set_value("keys", k, c[1][k])
		cf.save(path)
		var s2: Node = load("res://scripts/core/settings.gd").new()
		for a in s2.ACTIONS:
			s2._keys[a[0]] = (a[2] as Array).duplicate()
		s2.load_settings(path)
		check(s2._keys["help"] == c[2] and s2._keys["pee"] == c[3] and not s2._keys.has("reset"), "%s: Hilfe %s, Blase %s" % [c[0], s2._keys["help"], s2._keys["pee"]])
		s2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Gag: Blase füllt sich, voll macht nervös (aber nicht gefährlich), Tüte, Abwurf
func test_bladder() -> void:
	var b := Bladder.new()
	get_root().add_child(b)
	var m := FlightModel.new(GliderParams.racer_15m())
	m.reset(Vector3(0.0, 1200.0, 0.0), 0.0, 100.0 / 3.6)
	b.restart(0.2)
	b.press(m, true, "1")
	check(not b.peeing, "im Schlepp keine Hand frei")
	for i in 60 * 30:
		b.update(1.0, "1")
	check(b.level == 1.0 and b.nerves == 1.0, "nach einer halben Stunde voll und nervös")
	_key_actions()
	var pc := PlayerController.new(m)
	pc.nerves = 1.0
	pc.ext_input = {"_": 1.0}
	var bank := 0.0
	var g := [1.0, 1.0]
	for i in 120 * 30:
		pc.update(1.0 / 120.0)
		m.step(1.0 / 120.0)
		bank = maxf(bank, absf(m.bank()))
		g = [minf(g[0], m.load_factor), maxf(g[1], m.load_factor)]
	check(rad_to_deg(bank) > 0.3 and rad_to_deg(bank) < 15.0, "Zappeln spürbar, aber harmlos (%.1f Grad Querlage in 30 s)" % rad_to_deg(bank))
	check(g[0] > 0.6 and g[1] < 1.4, "Zappeln: %.2f bis %.2f g" % g)
	b.press(m, false, "1")
	for i in 20:
		b.update(1.0, "1")
	check(b.level < 0.05 and b.bag > 0.9 and b.nerves == 0.0, "erledigt: Blase leer, Tüte voll, Pilot ruhig")
	b.press(m, false, "1")
	check(b.bag == 0.0 and b._drops.size() == 1, "Tüte abgeworfen")
	var hit := []
	b.message.connect(func(t: String, _s: float) -> void: hit.append(t))
	var secs := 0.0
	while b._drops.size() > 0 and secs < 120.0:
		b.update_drops(1.0 / 60.0, func(_x: float, _z: float) -> float: return 0.0, func(_p: Vector3) -> Vector3: return Vector3.ZERO, func(_p: Vector2) -> String: return "Borken")
		secs += 1.0 / 60.0
	in_range(secs, 30.0, 70.0, "Fallzeit aus 1200 m (s)")
	check(hit.size() == 1 and str(hit[0]).contains("Borken"), "Aufschlag wird gemeldet")
	b.free()


func make_computer(p: GliderParams, t: Terrain, w: Weather, pos: Vector3, kmh: float) -> SoaringComputer:
	var c := SoaringComputer.new()
	var g := Glider.new()
	g.flight = FlightModel.new(p)
	g.flight.ground_sampler = t.height_at
	g.flight.reset(pos, 0.0, kmh / 3.6)
	g.recorder.reset(pos)
	c.glider = g
	c.f = g.flight
	c.rec = g.recorder
	c.fc = FlightComputer.new()
	c.nav = Navigator.new()
	c.nav.setup(t, w)
	c.polar = Polar.new(p)
	c.weather = w
	c.terrain = t
	c.home = t.airfields[0]
	return c


func test_soaring_computer() -> void:
	var t := make_terrain()
	var w := Weather.new()
	w.apply_preset("normal")
	var home: Dictionary = t.airfields[0]
	var c := make_computer(GliderParams.self_launcher(), t, w, home.pos + Vector3(20000.0, 900.0, 0.0), 100.0)
	var nav := c.nav
	var upd := func(mc := 1.0) -> void:
		c.mc = mc
		nav.update(1.0, c.f, c.polar, mc, c.fc, false, c.home, [])
	upd.call()
	# Rechenprobe: mit dem ausgegebenen MC Soll kommt man genau in Sicherheitshöhe an
	var r := nav.result
	check(float(r.arrive0) >= float(r.arrive), "MC 0 kommt mindestens so hoch an wie MC 1")
	in_range(float(nav.glide(c.f, c.polar, float(r.mc_req), [{"name": "x", "pos": Vector2(home.pos.x, home.pos.z), "elev": home.pos.y}]).arrive), 0.0, 30.0, "Ankunft mit MC Soll")
	in_range(float(r.req_ld), float(r.dist) / (900.0 - 200.0) - 3.0, float(r.dist) / (900.0 - 200.0) + 0.5, "nötige Gleitzahl")
	# Überfahrt zählt als Höhe: 200 statt 100 km/h bringt rund 118 m
	var a100: float = r.arrive
	c.f.reset(c.f.position, 0.0, 200.0 / 3.6)
	upd.call()
	in_range(float(nav.result.arrive) - a100, 90.0, 140.0, "Überfahrt als Höhe")
	c.f.reset(c.f.position, 0.0, 100.0 / 3.6)
	# Mücken und Reserve kosten Ankunftshöhe
	nav.bugs = 0.1
	upd.call()
	check(float(nav.result.arrive) < a100 - 20.0, "10 %% Mücken: %d statt %d m" % [roundi(nav.result.arrive), roundi(a100)])
	check(nav.speed_to_fly(c.polar, 2.0).x < c.polar.speed_to_fly(2.0).x + 0.01, "mit Mücken nicht schneller")
	nav.bugs = 0.0
	nav.reserve = 300.0
	upd.call()
	in_range(float(nav.result.arrive), a100 - 101.0, a100 - 99.0, "100 m mehr Reserve")
	nav.reserve = 200.0
	# Zu tief: grüne und gelbe Marke liegen auf dem Weg, gelb (MC 0) früher
	c.f.position.y = home.pos.y + 420.0
	upd.call(2.0)
	var me := Vector2(c.f.position.x, c.f.position.z)
	if nav.result.ok_at != Vector2.INF and nav.result.ok0_at != Vector2.INF:
		check(me.distance_to(nav.result.ok0_at) <= me.distance_to(nav.result.ok_at) + 1.0, "MC 0 erreicht den Gleitpfad früher")
	else:
		check(false, "Marken des Endanflugs fehlen")
	# Betriebsarten behalten ihr Ziel
	nav.go_to({"name": "WP", "pos": Vector2(1000, 1000), "elev": 50.0, "field": false})
	check(nav.mode == "tp", "Wendepunkt schaltet auf WP")
	nav.append({"name": "WP2", "pos": Vector2(9000, 1000), "elev": 50.0, "field": false})
	check(nav.mode == "tsk" and nav.route.size() == 2, "zweiter Punkt macht eine Strecke daraus")
	nav.set_mode("apt")
	check(nav.route.is_empty(), "Platz: Heimatplatz")
	nav.set_mode("tsk")
	check(nav.route.size() == 2 and nav.route[1].name == "WP2", "Strecke ist noch da")
	nav.set_mode("tp")
	check(nav.route.size() == 1 and nav.route[0].name == "WP", "Wendepunkt ist noch da")
	# Aufwinde: 120 s mit 2 m/s, dann Gleiten, dann 60 s mit 3 m/s
	c.reset()
	c.f.on_ground = false
	c.f.position = home.pos + Vector3(20000.0, 900.0, 0.0)
	var fly := func(secs: float, vz: float, circ: bool) -> void:
		for i in int(secs * 10.0):
			c.fc.circling = circ
			c.f.te_vario = vz
			c.f.position += Vector3(0.0 if circ else 3.0, vz * 0.1, 0.0)
			c.f.velocity = Vector3(30.0, vz, 0.0)
			c._update_thermal(0.1)
			c._t += 0.1
			c._sec += 0.1
			if c._sec >= 1.0:
				c._sec = 0.0
				c._second()
	fly.call(120.0, 2.0, true)
	fly.call(200.0, -1.0, false)
	in_range(c.glide_ratio(), 29.0, 31.0, "erflogene Gleitzahl")
	fly.call(60.0, 3.0, true)
	fly.call(5.0, -1.0, false)
	check(c.thermals.size() == 2, "zwei Aufwinde im Speicher")
	in_range(c.mc_proposal(), 2.2, 2.4, "MC-Vorschlag aus den Aufwinden (420 m in 180 s)")
	in_range(float(c.thermals[1].e), 28.0, 32.0, "Gleitzahl zwischen den Aufwinden")
	in_range(float(c.thermals[1].dis), 5900.0, 6100.0, "Strecke zwischen den Aufwinden")
	# jedes Zahlenfeld liefert Titel, Wert, Einheit und Farbe, in jeder Betriebsart
	for m in ["apt", "tp", "tsk"]:
		nav.set_mode(m)
		upd.call()
		for id in SoaringComputer.BOXES:
			var q := c.box(id)
			check(q.size() == 4 and q[1] is String and (id == "none" or q[1] != "") and q[3] is Color, "Feld %s in %s: %s" % [id, m, q])
	c.glider.free()


func test_fai_area() -> void:
	var a := Vector2(1000, 2000)
	var b := Vector2(61000, -18000)
	var side := (b - a).normalized()
	for s in [1, -1]:
		var area := SoaringComputer.fai_area(a, b, s)
		check(area.size() > 20 and not Geometry2D.triangulate_polygon(area).is_empty(), "FAI-Fläche ist eine einfache Fläche")
		var worst := 1.0
		var ok_side := true
		for q in area:
			var l := [a.distance_to(b), b.distance_to(q), q.distance_to(a)]
			worst = minf(worst, l.min() / (l[0] + l[1] + l[2]))
			ok_side = ok_side and side.cross(q - a) * s > 0.0
		in_range(worst, 0.2795, 0.2805, "Rand der FAI-Fläche: kürzester Schenkel")
		check(ok_side, "Fläche liegt auf der gewählten Seite")
		# Mitte der Fläche ist sicher ein FAI-Dreieck
		var mid := (a + b) * 0.5 + side.orthogonal() * -float(s) * a.distance_to(b) * 0.9
		check(Geometry2D.is_point_in_polygon(mid, area), "gleichseitige Spitze liegt darin")


## Gebietsaufgabe: Punkte verschieben ändert die Strecke, die Automatik trifft die Mindestzeit
func test_aat_points() -> void:
	var t := make_terrain()
	var w := Weather.new()
	w.apply_preset("normal")
	var c := make_computer(GliderParams.racer_15m(), t, w, Vector3(0, 1500, -500), 110.0)
	var task := Task.new()
	task.kind = "aat"
	task.min_time = 5400.0
	task.add_point("Start", Vector2(0, 0))
	task.add_point("A", Vector2(0, -45000), 15000.0)
	task.add_point("B", Vector2(45000, -45000), 15000.0)
	task.add_point("Ziel", Vector2(0, 0))
	var race := RaceManager.new()
	race.setup(task, [c.glider] as Array[Glider], t, w)
	c.race = race
	c.glider.progress.started = true
	c.glider.progress.next = 1
	c.glider.progress.start_t = race.race_time
	c.mc = 2.0
	c.nav.set_mode("tsk")
	c.nav.wind = Vector2.ZERO
	check(c._aat_span(-1.0) < c._aat_span(0.0) and c._aat_span(0.0) < c._aat_span(1.0), "vorn kürzer, hinten länger: %.0f, %.0f, %.0f km" % [c._aat_span(-1.0) / 1000.0, c._aat_span(0.0) / 1000.0, c._aat_span(1.0) / 1000.0])
	for i in [1, 2]:
		c.aat_f[i] = 1.0
		check(c.aat_point(i).distance_to(task.points[i].pos) < task.radii[i], "verschobener Punkt bleibt im Gebiet %d" % i)
	c.aat_optimize()
	c.nav.update(1.0, c.f, c.polar, c.mc, c.fc, false, c.home, c.task_points())
	in_range(c.ete() - c.aat_rest(), -300.0, 700.0, "Automatik: Ankunft gegen Mindestzeit (s)")
	check(c.task_points().size() == 3 and str(c.task_points()[0].name) == "#A", "Rechner führt zuerst ins Gebiet A")
	# im Gebiet bleibt der Rechner beim Punkt, bis man ihn erreicht oder weiterschaltet
	c.glider.progress.next = 2
	c._update_aat()
	check(c.aat_leg == 1, "Einflug ins Gebiet schaltet noch nicht weiter")
	c.next_area()
	check(c.aat_leg == 2 and str(c.task_points()[0].name) == "#B", "weitergeschaltet auf B")
	c.glider.free()


func find_air(air: Airspace, name: String) -> Dictionary:
	for a in air.list:
		if a.name == name:
			return a
	check(false, "Luftraum %s fehlt" % name)
	return {}


## Lufträume: Lage gegen die Flugplätze der Karte, Höhen und Betriebszeiten der Quelle
func test_airspace_data() -> void:
	var t := make_terrain()
	var air := t.airspace
	check(air.list.size() > 100 and air.date() >= "2026-12-24", "%d Lufträume, Stand %s" % [air.list.size(), air.date()])
	for a in air.list:
		check(Airspace.KINDS.has(a.cls) and float(a.hi) > float(a.lo) and not (a.tris as PackedInt32Array).is_empty(), "%s: Klasse, Höhen und Fläche stimmen" % a.name)
	# Verkehrsflughäfen liegen in ihrer Kontrollzone, der Heimatplatz in keiner
	for q in [["EDDG", "CTR Münster"], ["EDDL", "CTR Düsseldorf"], ["EDDK", "CTR Köln/Bonn"], ["EDLP", "CTR Paderborn"], ["EDLW", "CTR Dortmund"], ["EDLV", "CTR Niederrhein"]]:
		var af: Array = t.airfields.filter(func(x: Dictionary) -> bool: return x.icao == q[0])
		if check_found(af, q[0]):
			check(Airspace.covers(find_air(air, q[1]), Vector2(af[0].pos.x, af[0].pos.z)), "%s liegt in %s" % [q[0], q[1]])
	var home := t.home_field()
	check(air.column(Vector2(home.pos.x, home.pos.z)).all(func(a: Dictionary) -> bool: return not Airspace.KINDS[a.cls][2] or float(a.lo) > 900.0), "Borken-Hoxfeld: kein gesperrter Luftraum unter 900 m")
	var d := find_air(air, "Münster-Osnabrück")
	in_range(d.lo, 761.9, 762.1, "Untergrenze D Münster (2500 ft)")
	in_range(d.hi, 1371.5, 1371.7, "Obergrenze D Münster (4500 ft)")
	var c := find_air(air, "Düsseldorf/Köln-Bonn Q")
	in_range(c.lo, 1981.1, 1981.3, "FL65")
	# Betriebszeiten
	air.time = 13.0
	for q in [["ED-R112A Senne A", true, false, true], ["CTR Nörvenich", true, false, false], ["Teuto A", false, true, true], ["CTR Münster", true, true, true], ["ED-R37A Nordhorn A", true, false, false]]:
		for i in 3:
			air.day = i
			check(air.active(find_air(air, q[0])) == q[1 + i], "%s am %s %s" % [q[0], Airspace.DAY_NAMES[i], "aktiv" if q[1 + i] else "zu"])
	air.time = 23.0
	check(not air.active(find_air(air, "CTR Dortmund")), "Dortmund ist nachts zu")


func check_found(l: Array, what: String) -> bool:
	check(not l.is_empty(), "Flugplatz %s gefunden" % what)
	return not l.is_empty()


## Flug mit 30 m/s auf einen Luftraum zu: rechtzeitige Warnung, Verletzung, Ruhe danach
func test_airspace_warning() -> void:
	var t := make_terrain()
	var air := t.airspace
	var d := find_air(air, "Münster-Osnabrück")
	var box: Rect2 = d.box
	# von Südwesten auf die Mitte zu
	var mid := box.get_center()
	var dir := Vector2(1, -0.6).normalized()
	var fly := func(h: float, vz: float, secs: int, circ := false) -> Dictionary:
		air.reset()
		var p := mid - dir * (secs * 30.0)
		var first := -1.0
		var inside := -1.0
		var n := 0
		for i in secs * 2:
			var q := Vector3(p.x, h, p.y)
			air.update(0.5, q, Vector3(dir.x * 30.0, vz, dir.y * 30.0), vz, circ, Vector2.ZERO, true)
			if air.event != "":
				n += 1
				air.event = ""
			if not air.alarm.is_empty() and air.alarm.a.id == d.id:
				if first < 0.0:
					first = i * 0.5
				if air.alarm.inside and inside < 0.0:
					inside = i * 0.5
			p += dir * 15.0
		return {"first": first, "inside": inside, "n": n}
	var r: Dictionary = fly.call(1100.0, 0.0, 1100)
	check(r.first >= 0.0 and r.inside > r.first, "erst Warnung, dann Verletzung")
	in_range(r.inside - r.first, 38.0, 48.0, "Vorwarnzeit")
	check(int(r.n) <= 3 and air.violations.size() == 1, "%d Ansagen, %d Verletzung" % [r.n, air.violations.size()])
	r = fly.call(700.0, 0.0, 1100)
	check(r.first < 0.0, "unter dem Luftraum hindurch: keine Warnung vor D")
	r = fly.call(1500.0, 0.0, 1100)
	check(r.first < 0.0, "darüber hinweg: keine Warnung vor D")
	# Steigen unter dem Luftraum: Warnung vor der Untergrenze
	air.reset()
	var ctr := find_air(air, "CTR Münster")
	for i in 100:
		if Airspace.covers(ctr, mid) or not Airspace.covers(d, mid):
			mid = box.position + box.size * Vector2((i % 10 + 0.5) / 10.0, (i / 10 + 0.5) / 10.0)
	air.update(0.5, Vector3(mid.x, 690.0, mid.y), Vector3(0, 3, 0), 3.0, true, Vector2.ZERO, true)
	check(not air.alarm.is_empty() and not air.alarm.inside, "Kurbeln unter D: Warnung vor dem Durchsteigen")
	in_range(air.ceiling(Vector3(mid.x, 690.0, mid.y)), 761.0, 763.0, "erlaubte Höhe")
	air.on = false
	air.alarm = {}
	air.update(0.5, Vector3(mid.x, 1000.0, mid.y), Vector3.ZERO, 0.0, false, Vector2.ZERO, true)
	check(air.alarm.is_empty(), "ausgeschaltet: still")
	air.on = true
	# Hangflug am angehobenen Kamm: still in Hangnähe, auch werktags mit aktiver Senne
	air.reset()
	air.day = Airspace.Day.WERKTAG
	var n := 0
	for i in t.ridge_line.size():
		var p := t.ridge_line[i]
		for h in [40.0, 150.0, 400.0]:
			air.update(0.5, Vector3(p.x, t.height_at(p.x, p.y) + h, p.y), Vector3.ZERO, 0.0, false, Vector2.ZERO, true)
			n += 0 if air.alarm.is_empty() else 1
	check(n == 0 and air.violations.is_empty(), "Hangflug auf dem ganzen Kamm ohne Warnung (%d)" % n)


func test_airspace_release() -> void:
	var t := make_terrain()
	var air := t.airspace
	var d := find_air(air, "Münster-Osnabrück")
	var mid := (d.box as Rect2).get_center()
	air.toggle_release(d)
	air.update(0.5, Vector3(mid.x, 1000.0, mid.y), Vector3.ZERO, 0.0, false, Vector2.ZERO, true)
	check(air.alarm.is_empty(), "mit Freigabe keine Warnung")
	var st := air.state()
	air.reset()
	check(air.warns(d), "neuer Flug: Freigabe weg")
	air.set_state(st)
	check(not air.warns(d), "Freigabe im Spielstand erhalten")
	air.reset()
	air.update(0.5, Vector3(mid.x, 1000.0, mid.y), Vector3.ZERO, 0.0, false, Vector2.ZERO, true)
	check(air.alarm.get("inside", false), "ohne Freigabe: Alarm")
	air.muted[d.id] = 2.0
	air.update(0.5, Vector3(mid.x, 1000.0, mid.y), Vector3.ZERO, 0.0, false, Vector2.ZERO, true)
	check(air.alarm.is_empty(), "stumm geschaltet")
	for i in 5:
		air.update(0.5, Vector3(mid.x, 1000.0, mid.y), Vector3.ZERO, 0.0, false, Vector2.ZERO, true)
	check(not air.alarm.is_empty(), "nach Ablauf wieder da")
	# jede Aufgabe lässt sich auf Kurs fliegen, ohne dass es warnt; abseits warnt es weiter
	for tk in Task.build_tasks(t):
		air.reset()
		var path := PackedVector2Array()
		for q in tk.points:
			path.append(q.pos)
		air.release_course(path)
		for i in path.size() - 1:
			for k in 80:
				var p := path[i].lerp(path[i + 1], k / 80.0)
				for h in [700.0, 1200.0, 1800.0]:
					for a in air.list:
						if air.warns(a) and air._hit(a, Vector3(p.x, h, p.y)):
							check(false, "%s: %s nicht freigegeben" % [tk.name, a.name])
		check(air.released.size() < 40, "%s: %d Freigaben" % [tk.name, air.released.size()])
	# Segelflugsektor öffnet C
	air.reset()
	var sec := find_air(air, "Köln Nord A")
	var p := Vector2.INF
	for i in 400:
		var q := (sec.box as Rect2).position + (sec.box as Rect2).size * Vector2((i % 20 + 0.5) / 20.0, (i / 20 + 0.5) / 20.0)
		if Airspace.covers(sec, q) and air.column(q).any(func(a: Dictionary) -> bool: return a.cls == "C" and float(a.lo) < 1200.0) \
				and air.column(q).filter(func(a: Dictionary) -> bool: return a.cls == "W").size() == 1:
			p = q
			break
	if p != Vector2.INF:
		for i in [Airspace.Day.WERKTAG, Airspace.Day.SAMSTAG]:
			air.reset()
			air.day = i
			air.update(0.5, Vector3(p.x, 1300.0, p.y), Vector3.ZERO, 0.0, false, Vector2.ZERO, true)
			check(air.alarm.is_empty() == (i == Airspace.Day.SAMSTAG), "Segelflugsektor Köln Nord am %s" % Airspace.DAY_NAMES[i])
	else:
		check(false, "keine Stelle mit C im Segelflugsektor")


# ------------------------------------------------------------------
# Ausbau 12/2026: neue Flugzeuge, Verschmutzung, Tagesverlauf, Stromleitungen
# ------------------------------------------------------------------

## Polaren gegen die Datenblätter der Vorbilder
func test_new_types() -> void:
	# [id, Gleitzahl, bei km/h, Sinken, Abriss km/h]
	for r in [["ka8", 27.0, 73.0, 0.67, 55.0], ["ask13", 27.0, 85.0, 0.80, 57.0], ["open25", 60.0, 95.0, 0.41, 67.0]]:
		var p := GliderParams.by_id(r[0])
		check(p.id == r[0], "%s vorhanden" % r[0])
		var q := Polar.new(p)
		var g := q.best_glide()
		in_range(g.y / float(r[1]), 0.94, 1.06, "%s Gleitzahl zum Datenblatt" % r[0])
		in_range(g.x * 3.6 - float(r[2]), -10.0, 10.0, "%s Fahrt des besten Gleitens, Abweichung km/h" % r[0])
		in_range(q.min_sink().y / float(r[3]), 0.90, 1.10, "%s geringstes Sinken zum Datenblatt" % r[0])
		in_range(q.stall_speed(p.neutral_flap) * 3.6 - float(r[4]), -6.0, 6.0, "%s Abrissfahrt, Abweichung km/h" % r[0])
		# fliegt im Modell, was die Polare verspricht, und lässt sich kreisen
		var m := make_model(p, 2000.0, g.x * 3.6)
		var ap := Autopilot.new(m, q)
		ap.target_ias = g.x
		var res := fly(m, ap, 25.0, 40.0)
		in_range(res.ld / g.y, 0.90, 1.12, "%s geflogene Gleitzahl zur Polare" % r[0])
		ap.target_bank = deg_to_rad(35.0)
		ap.target_ias = q.min_sink().x * 1.15
		fly(m, ap, 15.0, 10.0)
		check(not m.crashed and m.stall < 0.3, "%s kreist mit 35 Grad ohne Abriss" % r[0])
		in_range(rad_to_deg(m.bank()), 28.0, 42.0, "%s Querlage im Kreis" % r[0])
	check(GliderParams.ask13().seats == 2 and GliderParams.two_seater().seats == 2 and GliderParams.ka8().seats == 1, "Sitzplätze")


func test_wing_soil() -> void:
	var p := GliderParams.racer_15m()
	var best := func(m: FlightModel) -> float:
		var b := 0.0
		for i in 200:
			var co := FlightModel.aero_coefficients(m.params, -0.05 + 0.001 * i, m.params.neutral_flap, 0.0, 1.0, m.soil())
			b = maxf(b, co.x / co.w)
		return b
	var m := FlightModel.new(p)
	var clean: float = best.call(m)
	var vs := m.stall_ias(1.0)
	m.bugs = 1.0
	in_range(best.call(m) / clean, 0.78, 0.90, "dicht bemückt: Anteil der sauberen Gleitzahl")
	m.bugs = 0.0
	m.wet = 1.0
	in_range(best.call(m) / clean, 0.72, 0.86, "nass: Anteil der sauberen Gleitzahl")
	in_range((m.stall_ias(1.0) - vs) * 3.6, 3.0, 9.0, "nass: Abriss so viel km/h früher")
	var k := FlightModel.new(GliderParams.ka8())
	k.bugs = 1.0
	var k0 := FlightModel.new(GliderParams.ka8())
	check(best.call(k) / best.call(k0) > 0.90, "Ka 8 stören Mücken kaum")
	# Ansammeln, Putzen, Trocknen
	var t := Terrain.new()
	t.generate(4)
	var w := Weather.new()
	w.apply_preset("normal")
	w.time_of_day = 14.0
	var f := ThermalField.new(t, w, 3)
	f.clear()
	m = make_model(p, 0.0, 110.0)
	m.agl = 600.0
	for i in 3600:
		WingSoil.update(m, f, 1.0)
	in_range(m.bugs, 0.2, 0.6, "eine Stunde in 600 m: Verschmutzung")
	var low := m.bugs
	check(WingSoil.wipe(m) != "" and m.wiping > 0.0, "Mückenputzer läuft")
	for i in 60:
		WingSoil.update(m, f, 1.0)
	check(m.bugs < low * 0.5 and m.wiping <= 0.0, "Putzen säubert (%.2f auf %.2f)" % [low, m.bugs])
	check(WingSoil.wipe(FlightModel.new(GliderParams.club_class())).contains("keine"), "Clubklasse hat keine Putzer")
	m.agl = 2500.0
	m.bugs = 0.0
	for i in 600:
		WingSoil.update(m, f, 1.0)
	check(m.bugs < 0.01, "in 2500 m keine Mücken")


## Schirmbewölkung und Abendthermik sind reine Funktionen der Uhrzeit
func test_day_course() -> void:
	var w := Weather.new()
	w.course = true
	var shields := 0
	for s in range(1, 61):
		w.apply_preset("normal")
		w.vary(s)
		if w.shield_t >= 0.0:
			shields += 1
			check(w.cirrus_at(w.shield_t - 0.5) < 0.01 and w.cirrus_at(w.shield_t + w.shield_len) > 0.4, "Tag %d: Bewölkung zieht auf" % s)
			var a: float = w.state_at(w.shield_t + w.shield_len).activity
			var keep := w.shield_max
			w.shield_max = 0.0
			check(w.shield_t + w.shield_len > 17.0 or a < float(w.state_at(w.shield_t + w.shield_len).activity) * 0.75, "Tag %d: Thermik wird schwächer" % s)
			w.shield_max = keep
			check("Hohe Bewölkung" in "\n".join(w.briefing_notes()), "steht im Briefing")
	in_range(shields, 8, 30, "Tage mit aufziehender Bewölkung von 60")
	w.course = false
	w.apply_preset("normal")
	w.vary(5)
	check(w.shield_t < 0.0 and w.front_t < 0.0, "abgeschaltet: kein Tagesverlauf")
	w.time_of_day = 14.0
	check(w.evening == 0.0, "nachmittags keine Abendthermik")
	w.time_of_day = 18.7
	check(w.evening > 0.8 and w.day_factor() > 0.25 and w.day_factor() < 0.6, "18:40 Uhr: ruhige Abendthermik (%.2f)" % w.day_factor())
	w.time_of_day = 20.4
	check(w.day_factor() < 0.05, "nach Sonnenuntergang Schluss (%.2f)" % w.day_factor())


func test_cold_front() -> void:
	var t := Terrain.new()
	t.generate(4)
	var w := Weather.new()
	w.apply_preset("front")
	w.time_of_day = w.front_t
	check(absf(w.front_offset(Weather.FRONT_REF)) < 1.0, "Front steht zur angesagten Zeit über Borken")
	var ahead := Weather.FRONT_REF + w.front_dir * 30000.0
	var behind := Weather.FRONT_REF - w.front_dir * 12000.0
	check(w.front_factor(ahead) > 0.95 and w.front_factor(behind) < 0.15, "davor Thermik, dahinter nicht")
	check(w.front_factor(Weather.FRONT_REF - w.front_dir * 60000.0) > 0.8, "weit dahinter wieder Thermik")
	var turn := rad_to_deg(w.wind_at(ahead, 800.0).angle_to(w.wind_at(behind, 800.0)))
	in_range(turn, 45.0, 65.0, "Winddrehung nach rechts (Grad)")
	var f := ThermalField.new(t, w, 3)
	var m := make_model()
	m.position = Vector3(Weather.FRONT_REF.x, 800.0, Weather.FRONT_REF.y)
	f.track(m)
	f._rebuild_buckets()
	for i in 40:
		f.update(0.5)
	check(f.showers.size() >= 5, "Regenwolken entlang der Front: %d" % f.showers.size())
	for th in f.showers:
		check(absf(w.front_offset(th.source)) < 4000.0, "Schauer liegt an der Front (%.0f m)" % w.front_offset(th.source))
	# Aufwindband: im Mittel über 10 km Frontlänge
	var along := Vector2(-w.front_dir.y, w.front_dir.x)
	var up := 0.0
	var dn := 0.0
	for k in 21:
		var foot := Weather.FRONT_REF + along * (k - 10) * 500.0
		foot -= w.front_dir * w.front_offset(foot)
		for q in [[1200.0, 1], [-4000.0, 0]]:
			var p: Vector2 = foot + w.front_dir * float(q[0])
			var a := f.front_flow(Vector3(p.x, t.height_at(p.x, p.y) + 700.0, p.y), t.height_at(p.x, p.y))
			if q[1] == 1:
				up += a.y * 0.0 + a.z / 21.0
			else:
				dn += a.z / 21.0
	in_range(up, 2.0, 4.5, "Steigen vor der Front m/s")
	in_range(dn, -1.6, -0.5, "Sinken dahinter m/s")
	# die Front zieht weiter: Wolken bleiben bei ihr
	for i in 400:
		w.update(0.5)
		f.update(0.5)
	var near := 0
	for th in f.showers:
		near += 1 if absf(w.front_offset(th.source)) < 5000.0 else 0
	check(near >= 4 and near >= f.showers.size() - 2, "nach 200 s ziehen %d von %d Schauern mit der Front" % [near, f.showers.size()])


func test_power_lines() -> void:
	var t := Terrain.new()
	t.generate(4)
	var pw := t.power
	check(pw._cls.size() > 5000, "Leitungen geladen: %d Stücke" % pw._cls.size())
	var n := 0
	var kinds := {}
	for i in range(0, pw._pts.size() / 2 - 1, 997):
		if not pw._span_cls.has(i):
			continue
		n += 1
		var a := pw.point(i)
		var b := pw.point(i + 1)
		kinds[pw._span_cls[i]] = true
		check(pw.spans_near(a.lerp(b, 0.5), 5.0).has(i), "Spannfeld %d wird gefunden" % i)
		var mid := a.lerp(b, 0.45)
		var w := pw.wire_band(i, 0.45)
		check(pw.hit(Vector3(mid.x, (w.x + w.y) * 0.5, mid.y)) != "", "mitten in den Seilen %d" % i)
		check(w.x - t.height_at(mid.x, mid.y) > 6.0, "Seil hängt nicht am Boden (%d)" % i)
		var tower := pw.hit(Vector3(a.x, t.height_at(a.x, a.y) + 10.0, a.y))
		check(tower.contains("mast") or not pw.has_mast(i), "Mast steht im Weg (%d): %s" % [i, tower])
		# Warnung: aus 500 m Entfernung quer darauf zu, deutlich darüber keine
		var d := (b - a).normalized().orthogonal()
		var s := mid - d * 500.0
		var y := (w.x + w.y) * 0.5
		var al := pw.ahead(Vector3(s.x, y, s.y), Vector3(d.x, 0, d.y) * 50.0)
		check(not al.is_empty() and float(al.dist) < 520.0, "Warnung vor Spannfeld %d" % i)
		check(pw.ahead(Vector3(s.x, y + 400.0, s.y), Vector3(d.x, 0, d.y) * 50.0).is_empty(), "hoch darüber keine Warnung")
		check(pw.crosses(mid + d * 200.0, d) and not pw.hit(Vector3(mid.x, w.y + 30.0, mid.y)).contains("Strom"), "Feld dahinter: Leitung im Anflug")
	check(n > 30 and kinds.size() == 3, "%d Spannfelder aus %d Klassen geprüft" % [n, kinds.size()])
	# Flugplätze und ihre An- und Abflüge sind frei
	for af in t.airfields:
		var h := deg_to_rad(float(af.heading))
		var d := Vector2(sin(h), -cos(h))
		var c := Vector2(af.pos.x, af.pos.z)
		check(not pw.crosses(c, d, 1100.0, 1100.0), "%s: keine Leitung in der Anfluglinie" % af.name)


## Tiefflugstrecken: Der gerade Weg von Torpunkt zu Torpunkt ist frei von Gelände und Leitungen,
## und die Höhe reicht mit einem Segelflugzeug
func test_low_courses() -> void:
	var t := Terrain.new()
	t.generate(4)
	for id in ["hermann", "rursee", "rhein", "moehne", "baldeney"]:
		var g := GateRun.new()
		g.build(id, t, t.airfields[0])
		var pts: Array = [g.start_pos]
		for q in g.gates:
			pts.append(q.pos)
		var low := INF
		var bad := ""
		var len := 0.0
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var n := int(a.distance_to(b) / 15.0)
			len += a.distance_to(b)
			for k in n:
				var p := a.lerp(b, float(k) / n)
				low = minf(low, p.y - t.height_at(p.x, p.z))
				if bad == "":
					bad = t.power.hit(p, 18.0)
		check(low > 35.0, "%s: tiefster Punkt der Ideallinie %.0f m über Grund" % [id, low])
		check(bad == "", "%s: Ideallinie frei von Leitungen (%s)" % [id, bad])
		in_range(len / (float(pts[0].y) - float(pts[-1].y)), 12.0, 33.0, "%s: nötige Gleitzahl" % id)
		g.free()


func test_ridge_hour() -> void:
	var r := RidgeHour.new()
	r.setup(PackedVector2Array([Vector2(0, 0), Vector2(20000, 0)]), 15.0, func(_x: float, _z: float) -> float: return 1000.0)
	var x := 5000.0
	var v := 50.0
	var over := false
	for i in 900 * 2 + 10:
		x += v * 0.5
		if x > 18000.0 or x < 2000.0:
			v = -v
		over = r.update(0.5, Vector3(x, 1200.0, 300.0), false, false) or over
	check(over and r.done, "nach 15 Minuten beendet")
	in_range(r.dist / 1000.0, 43.5, 45.2, "50 m/s am Hang: gewertete km in 15 Minuten")
	check(r.turns == 2, "Wenden gezählt: %d" % r.turns)
	r.restart()
	for i in 100:
		r.update(0.5, Vector3(5000.0 + i * 25.0, 2200.0, 0.0), false, false)
	check(r.dist == 0.0 and r.time == 0.0, "1200 m über der Kante zählt nicht")
	for i in 200:
		# Kreisen bringt nichts
		r.update(0.5, Vector3(5000.0 + 100.0 * sin(i * 0.2), 1200.0, 100.0 * cos(i * 0.2)), false, false)
	check(r.dist < 250.0, "Kreisen zählt nicht (%.0f m)" % r.dist)
	check(r.update(0.5, Vector3(5000.0, 1200.0, 0.0), false, true), "Motor beendet die Wertung")


## Aufzeichnung: Wiedergabe trifft die geflogene Bahn, Packen ist verlustfrei
func test_flight_track() -> void:
	var g := Glider.new()
	var p := GliderParams.racer_15m()
	g.flight = make_model(p, 1500.0, 95.0)
	var tr := FlightTrack.new(0.25)
	var ap := Autopilot.new(g.flight, Polar.new(p))
	ap.target_ias = 95.0 / 3.6
	ap.target_bank = deg_to_rad(42.0)
	var truth: Array = []
	for i in 120 * 40:
		ap.update(1.0 / 120.0)
		g.flight.step(1.0 / 120.0)
		tr.add(i / 120.0, g)
		truth.append([i / 120.0, g.flight.position, g.flight.basis])
	in_range(tr.size(), 155, 163, "Punkte in 40 s")
	var e := 0.0
	var ea := 0.0
	var q := Glider.new()
	q.flight = FlightModel.new(p)
	for i in range(600, truth.size() - 200, 17):
		check(tr.apply(truth[i][0], q, 1.0 / 120.0), "Zeit liegt in der Aufzeichnung")
		e = maxf(e, q.flight.position.distance_to(truth[i][1]))
		ea = maxf(ea, q.flight.basis.get_rotation_quaternion().angle_to((truth[i][2] as Basis).get_rotation_quaternion()))
	check(e < 0.15, "größte Abweichung im engen Kreis %.3f m" % e)
	check(rad_to_deg(ea) < 1.0, "größte Lageabweichung %.2f Grad" % rad_to_deg(ea))
	check(not tr.apply(500.0, q, 1.0 / 120.0), "nach dem Ende nichts mehr")
	var u := FlightTrack.unpack(tr.pack())
	check(u.data == tr.data, "Packen verlustfrei")
	check(FlightTrack.unpack({"n": 80, "z": PackedByteArray([1, 2, 3])}).size() == 0, "kaputte Datei ergibt eine leere Spur")
	var c := tr.cut(10.0, 30.0, 0.5)
	in_range(c.t0(), -0.3, 0.3, "Ausschnitt beginnt bei 0")
	check(c.position_at(5.0).distance_to(tr.position_at(15.0)) < 1.0, "Ausschnitt liegt richtig")
	g.free()
	q.free()


func test_airspace_guide() -> void:
	var t := Terrain.new()
	t.generate(4)
	var air := t.airspace
	air.time = 13.0
	var tasks := Task.build_tasks(t)
	for k in [1, 2, 3, 6, 7]:
		air.released = {}
		air.release_points(tasks[k].points)
		var g := AirspaceGuide.new(air, t)
		g.reset(air.released)
		var direct := 0.0
		var flown := 0.0
		var inside := 0
		for i in tasks[k].points.size() - 1:
			var p: Vector2 = tasks[k].points[i].pos
			var q: Vector2 = tasks[k].points[i + 1].pos
			direct += p.distance_to(q)
			var side := 0.0
			for n in 600:
				if p.distance_to(q) < 600.0:
					break
				var r := g.route(p, q, 900.0, side)
				side = r[1]
				var st := ((r[0] as Vector2) - p).limit_length(500.0)
				p += st
				flown += st.length()
				inside += 1 if air.intruded(Vector3(p.x, 420.0, p.y), air.released) != "" else 0
			check(p.distance_to(q) < 600.0, "%s, Schenkel %d: Ziel wird erreicht" % [tasks[k].name, i])
		in_range(flown / direct, 0.95, 1.25, "%s: Umweg um Lufträume" % tasks[k].name)
		check(inside == 0, "%s: %d Schritte in geschlossenem Luftraum" % [tasks[k].name, inside])
	var g2 := AirspaceGuide.new(air, t)
	g2.reset({})
	var c: Dictionary = air.list.filter(func(a: Dictionary) -> bool: return a.name == "Düsseldorf/Köln-Bonn D")[0]
	var m := Vector2.ZERO
	for v: Vector2 in c.poly:
		m += v / (c.poly as PackedVector2Array).size()
	check(g2.cap(m, 800.0) < INF or g2.closed(m, 800.0), "unter Luftraum C gilt eine Höhengrenze")


## Künstliche Flüge mit bekannten Fehlern: die Auswertung findet genau diese
func test_flight_review() -> void:
	var polar := Polar.new(GliderParams.racer_15m())
	var v_opt := polar.speed_to_fly(2.0).x
	# Bausteine: [Art, Dauer, Wert, Fahrt]
	var make := func(parts: Array) -> Array:
		var s: Array = []
		var p := Vector3(0, 800, 0)
		var t := 0.0
		var hdg := 0.0
		for q in parts:
			for i in int(q[1]):
				var v: float = q[3]
				var climb: float = q[2] if q[0] == "kreis" else -polar.best_sink_at(v)
				if q[0] == "kreis":
					hdg += 15.0
				else:
					hdg = float(q[2])
				var d := Vector3(sin(deg_to_rad(hdg)), 0, -cos(deg_to_rad(hdg)))
				p += d * v + Vector3.UP * climb
				s.append([t, p, d * v, v, climb, 0])
				t += 1.0
		return s
	var kinds := func(r: Dictionary) -> Array: return (r.items as Array).map(func(q: Dictionary) -> String: return q.kind)
	var good := FlightReview.analyse(make.call([["gerade", 240, 0.0, v_opt], ["kreis", 300, 2.0, 25.0], ["gerade", 400, 0.0, v_opt], ["kreis", 300, 2.0, 25.0], ["gerade", 400, 0.0, v_opt]]), polar)
	check((good.climbs as Array).size() == 2, "zwei Bärte erkannt: %d" % (good.climbs as Array).size())
	check((good.items as Array).is_empty(), "sauberer Flug: nichts zu meckern %s" % str(kinds.call(good)))
	in_range(good.day, 1.9, 2.1, "mittleres Steigen")
	var slow := FlightReview.analyse(make.call([["kreis", 300, 2.0, 25.0], ["gerade", 900, 0.0, 26.0], ["kreis", 300, 2.0, 25.0]]), polar)
	check(kinds.call(slow).has("fahrt") and str(slow.items[0].title).contains("langsam"), "zu langsamer Vorflug erkannt %s" % str(kinds.call(slow)))
	var fast := FlightReview.analyse(make.call([["kreis", 300, 1.0, 25.0], ["gerade", 600, 0.0, 62.0], ["kreis", 300, 1.0, 25.0]]), polar)
	check(kinds.call(fast).has("fahrt") and str(fast.items[0].title).contains("schnell"), "zu schneller Vorflug erkannt")
	var bad := FlightReview.analyse(make.call([["kreis", 60, 3.0, 25.0], ["kreis", 240, 1.2, 25.0], ["gerade", 200, 0.0, v_opt], ["kreis", 200, 2.5, 25.0], ["kreis", 120, 0.3, 25.0]]), polar)
	check(kinds.call(bad).has("zentrieren") or kinds.call(bad).has("ausstieg"), "Nachlassen im Bart erkannt %s" % str(kinds.call(bad)))
	check(kinds.call(bad).has("ausstieg"), "zu langes Bleiben erkannt")
	var none := FlightReview.analyse(make.call([["kreis", 90, 0.0, 25.0], ["gerade", 200, 0.0, v_opt], ["kreis", 300, 2.0, 25.0]]), polar)
	check(kinds.call(none).has("suche"), "Kreisen ohne Gewinn erkannt")
	var way := FlightReview.analyse(make.call([["kreis", 300, 2.0, 25.0], ["gerade", 200, 50.0, v_opt], ["gerade", 200, -50.0, v_opt], ["gerade", 200, 50.0, v_opt], ["kreis", 300, 2.0, 25.0]]), polar)
	check(kinds.call(way).has("umweg"), "Umweg erkannt %s" % str(kinds.call(way)))
	# Hochziehen in den Bart ist kein Steigen, der Landeanflug kein Vorflug
	var zoom: Array = make.call([["gerade", 240, 0.0, v_opt], ["kreis", 300, 2.0, 25.0], ["gerade", 400, 0.0, v_opt], ["kreis", 300, 2.0, 25.0], ["gerade", 400, 0.0, v_opt]])
	for start: int in [240, 940]:
		var gain := (v_opt * v_opt - 25.0 * 25.0) / 19.62
		for k in range(start, zoom.size()):
			zoom[k][1].y += gain * clampf(float(k - start + 1) / 8.0, 0.0, 1.0)
	var zr := FlightReview.analyse(zoom, polar)
	check((zr.items as Array).is_empty(), "Hochziehen beim Einkreisen: kein Verlust %s" % str(kinds.call(zr)))
	var land: Array = make.call([["gerade", 240, 0.0, v_opt], ["kreis", 300, 2.0, 25.0], ["gerade", 400, 0.0, v_opt], ["kreis", 300, 2.0, 25.0], ["gerade", 200, 0.0, v_opt], ["gerade", 150, 180.0, 27.0]])
	for k in range(land.size() - 90, land.size()):
		land[k][4] = -3.5
		land[k].append(0.6)
	for k in range(land.size() - 5, land.size()):
		land[k][5] = 2
	var lr := FlightReview.analyse(land, polar)
	check((lr.items as Array).is_empty(), "Landeanflug mit Klappen: kein Verlust %s" % str(kinds.call(lr)))
	var gp := GliderParams.racer_15m()
	gp.set_ballast(150.0)
	var wet_v := Polar.new(gp).speed_to_fly(2.0).x
	var trk := FlightTrack.new()
	trk.masses = [[0.0, gp.mass], [2000.0, gp.empty_mass]]
	var was := gp.mass
	var pls := FlightReview.polars_of(trk, gp)
	check(gp.mass == was and pls.size() == 2 and wet_v > (pls[1][1] as Polar).speed_to_fly(2.0).x + 1.0, "Polare je geflogener Masse")
	check((FlightReview.analyse([], polar).items as Array).is_empty(), "leerer Flug stürzt nicht ab")
