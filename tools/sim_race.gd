extends SceneTree
## Simuliert ein Rennen nur mit KI (ohne Grafik), um Taktik und Physik zu prüfen.
## godot --headless --path . -s tools/sim_race.gd -- [aufgabe] [wetter] [minuten] [anzahl] [intervall]
## Mit TRACE=0,3 (Umgebungsvariable) werden diese Flugzeuge alle 5 s protokolliert.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var task_idx := int(args[0]) if args.size() > 0 else 1
	var preset := args[1] if args.size() > 1 else "normal"
	var minutes := float(args[2]) if args.size() > 2 else 120.0
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var weather := Weather.new()
	weather.apply_preset(preset)
	weather.time_of_day = 12.0
	var seed_arg := int(args[5]) if args.size() > 5 else 0
	var field := ThermalField.new(terrain, weather, 11 + seed_arg * 101)
	var tasks := Task.build_tasks(terrain)
	var task := tasks[task_idx]
	if task.wind_from >= 0.0:
		weather.wind_from_deg = task.wind_from
	print("Aufgabe: ", task.name, "  Wetter: ", weather.label())
	var kinds := ["conservative", "expert", "aggressive", "beginner", "expert", "aggressive", "conservative", "beginner"]
	var n_gl := int(args[3]) if args.size() > 3 else kinds.size()
	var every := float(args[4]) if args.size() > 4 else 600.0
	kinds = kinds.slice(0, n_gl)
	var gliders: Array[Glider] = []
	var d := task.leg_dir(0)
	var area := task.start_area()
	field.seed_area(area, 4, 2500.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in kinds.size():
		var g := Glider.new()
		var pers := AIPilot.personality(kinds[i])
		g.setup(GliderParams.racer_15m() if i % 3 != 2 else GliderParams.club_class(), field, terrain, false, "%d %s" % [i, pers.label], Color.WHITE, pers, 1000 + i * 77 + seed_arg * 7)
		var p2 := area + task.start_offset(i, kinds.size(), rng.randf())
		var gh := terrain.height_at(p2.x, p2.y)
		g.place(Vector3(p2.x, gh + 950.0, p2.y), atan2(d.x, -d.y), 100.0 / 3.6)
		g.ai.prestart = true
		g.ai.set_goal(area)
		g.ai.ridge_line = task.ridge_line
		gliders.append(g)
	for g in gliders:
		g.ai.others = gliders
	# AIR=1: Lufträume gelten, Einflüge werden gezählt (AIR=0: zählen, aber niemand weicht aus)
	var air := terrain.airspace
	var guide: AirspaceGuide = null
	var intr := {}
	if OS.has_environment("AIR"):
		air.time = 12.0
		air.release_points(task.points)
		guide = AirspaceGuide.new(air, terrain)
		guide.reset(air.released)
		print("freigegeben: ", air.list.filter(func(a: Dictionary) -> bool: return air.released.has(a.id)).map(func(a: Dictionary) -> String: return Airspace.title(a)))
		if OS.get_environment("AIR") == "1":
			for g in gliders:
				g.ai.guide = guide
	var race := RaceManager.new()
	race.setup(task, gliders, terrain, weather)
	race.message.connect(func(t: String, _g: Glider) -> void: print("  [%s] %s" % [RaceManager.fmt_time(race.race_time), t]))
	var dt := 1.0 / 30.0
	var t := 0.0
	var next_print := every
	var goal_t := 0.0
	var t0 := Time.get_ticks_msec()
	while t < minutes * 60.0:
		for g in gliders:
			g.ai.update(dt)
			g.flight.step(dt)
			g.recorder.update(dt, g.flight, g.is_circling())
		field.update(dt)
		weather.update(dt)
		race.update(dt)
		goal_t += dt
		if goal_t > 1.0:
			goal_t = 0.0
			if guide:
				air.time = weather.time_of_day
				for g in gliders:
					var where := air.intruded(g.flight.position, air.released) if not g.flight.on_ground else ""
					if where != "":
						var k := "%s: %s" % [g.pilot_name, where]
						intr[k] = int(intr.get(k, 0)) + 1
			for g in gliders:
				var pr := g.progress
				if pr.finished or pr.out or g.flight.crashed:
					continue
				g.ai.start_limit = race.start_limit()
				if g.ai.prestart:
					var gh := terrain.height_at(g.flight.position.x, g.flight.position.z)
					var want := minf(gh + float(g.ai.pers.start_frac) * (weather.cloud_base - gh) - 60.0, race.start_limit() - 150.0)
					var ready := g.flight.position.y >= want and g.flight.position.y <= race.start_limit() - 20.0
					if race.gate_open() and (ready or race.race_time > race.gate_delay + 420.0) and g.flight.position.y <= race.start_limit():
						g.ai.prestart = false
						g.ai.start_run = true
						var g0 := race.goal_for(g)
						g.ai.set_goal(g0.pos, g0.final)
					continue
				var gl := race.goal_for(g)
				g.ai.set_goal(gl.pos, gl.final)
		t += dt
		var tr := OS.get_environment("TRACE")
		if tr != "" and fmod(t, 5.0) < dt:
			for idx in tr.split(","):
				var g := gliders[int(idx)]
				if g.flight.crashed or g.ai.state == AIPilot.State.LANDED:
					continue
				var fp := Vector2(g.flight.position.x, g.flight.position.z)
				var rp := g.ai._ridge_project(fp) if g.ai.ridge_line.size() > 1 else Vector2.ZERO
				print("T %s #%s pre=%s lim=%.0f %-16s pos=(%6.0f,%6.0f) agl=%4.0f vario=%+.1f netto=%+.1f ias=%3.0f hdg=%03.0f/%03.0f ridge d=%4.0f s=%5.0f clr=%4.0f" % [RaceManager.fmt_time(t), idx, g.ai.prestart, g.ai.start_limit, g.ai.status, fp.x, fp.y, g.flight.agl, g.flight.te_vario, g.ai._netto, g.flight.ias * 3.6, g.flight.heading_deg(), g.ai._c_hdg, rp.x, rp.y, g.ai._clearance()])
		if t >= next_print:
			next_print += every
			print("--- %s (Basis %.0f m, Uhr %s)" % [RaceManager.fmt_time(t), weather.cloud_base, weather.time_string()])
			for g in race.ranking():
				var nx := int(g.progress.get("next", 0))
				var tpd := Vector2(g.flight.position.x, g.flight.position.z).distance_to(task.points[clampi(nx, 0, task.points.size() - 1)].pos)
				print("   %-22s %-28s h=%4.0f agl=%4.0f  %.1f km  WP%d in %.1f km  Ziel-%.1f km  tgt %s" % [g.pilot_name, g.ai.status, g.flight.position.y, g.flight.agl, race.score_distance(g) / 1000.0, nx, tpd / 1000.0, Vector2(g.flight.position.x, g.flight.position.z).distance_to(g.ai.goal) / 1000.0, g.ai._target != null])
		var all_done := true
		for g in gliders:
			if not (g.progress.finished or g.progress.out or g.flight.crashed):
				all_done = false
		if all_done:
			break
	print("=== Ergebnis nach %s (Rechenzeit %.0f s)" % [RaceManager.fmt_time(t), (Time.get_ticks_msec() - t0) / 1000.0])
	for g in race.ranking():
		var pr := g.progress
		var res := ""
		if pr.finished:
			res = "Ziel %s, %.0f km/h" % [RaceManager.fmt_time(race.task_time(g)), task.total_distance() / race.task_time(g) * 3.6]
		elif pr.out:
			res = "außen %.1f km" % (race.score_distance(g) / 1000.0)
		elif g.flight.crashed:
			res = "Bruch: " + g.flight.crash_reason
		else:
			res = "unterwegs %.1f km" % (race.score_distance(g) / 1000.0)
		print("   %-22s %s  Bärte %d" % [g.pilot_name, res, g.recorder.climbs.size()])
	if guide:
		print("Lufträume verletzt (s): ", intr)
	quit()
