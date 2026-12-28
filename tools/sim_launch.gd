extends SceneTree
## Prüft Windenstart und F-Schlepp ohne Grafik.
## godot --headless --path . -s tools/sim_launch.gd -- [winch|tow] [anzahl] [wetter] [sekunden]
## Das erste Flugzeug ist ein "Spieler" mit Startassistent, die übrigen KI.
## TRACE=1 protokolliert das erste Flugzeug jede Sekunde.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var kind := args[0] if args.size() > 0 else "winch"
	var n := int(args[1]) if args.size() > 1 else 6
	var preset := args[2] if args.size() > 2 else "normal"
	var secs := float(args[3]) if args.size() > 3 else 400.0
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var weather := Weather.new()
	weather.apply_preset(preset)
	if args.size() > 4:
		weather.vary(int(args[4]))
	weather.time_of_day = 11.0
	var field := ThermalField.new(terrain, weather, 11)
	var home: Dictionary = terrain.airfields[0]
	var hp := Vector2(home.pos.x, home.pos.z)
	var gliders: Array[Glider] = []
	var kinds := ["expert", "conservative", "aggressive", "beginner"]
	for i in n:
		var g := Glider.new()
		root.add_child(g)
		var params := GliderParams.racer_15m() if i % 3 != 2 else GliderParams.club_class()
		if i == 0:
			g.setup(params, field, terrain, true, "Spieler", Color.RED)
			g.player.input_blocked = true   # keine Tasten im Test (Startassistent fliegt)
		else:
			g.setup(params, field, terrain, false, "KI %d" % i, Color.WHITE, AIPilot.personality(kinds[i % 4]), 100 + i)
		gliders.append(g)
	for g in gliders:
		if g.ai:
			g.ai.others = gliders
			g.ai.set_goal(hp + Vector2(3000, 0))
	var mgr := LaunchManager.new()
	root.add_child(mgr)
	var wind := weather.wind_2d(500.0)
	var tgt := hp + ((-wind).normalized() if wind.length() > 0.5 else Vector2.UP) * 1500.0
	mgr.setup(kind, gliders, terrain, weather, home, tgt, 600.0, true)
	var maxT := {}
	mgr.message.connect(func(t: String, g: Glider) -> void:
		print("  [%5.1f] %s: %s" % [mgr.clock, g.pilot_name, t]))
	print("Start: %s, %d Flugzeuge, Wind %.1f m/s, Platz %.0f m, geschätzt fertig nach %.0f s" % [kind, n, wind.length(), home.pos.y, mgr.estimated_end()])
	# MANUAL=<Höhenruder>: das erste Flugzeug fliegt ohne Startassistent mit festem Höhenruder
	if OS.get_environment("MANUAL") != "":
		var e := float(OS.get_environment("MANUAL"))
		var g0 := gliders[0]
		g0.test_hook = func(_dt: float) -> void:
			if g0.launch:
				g0.launch.auto = false
				if OS.get_environment("NOGUARD") != "":
					g0.launch.assist = false
			g0.flight.cmd_elevator = e
			g0.flight.cmd_aileron = 0.0
	var dt := 1.0 / 120.0
	var t := 0.0
	var tr := OS.get_environment("TRACE") != ""
	var tri := int(OS.get_environment("TRACE")) if tr else 0
	var next_tr := 0.0
	while t < secs:
		mgr.update(dt)
		for g in gliders:
			g._physics_process(dt)
			if g.launch and g.launch.phase == Launch.Phase.ACTIVE:
				maxT[g] = maxf(maxT.get(g, 0.0), g.launch.tension / g.launch.weak_link)
		field.update(dt)
		weather.update(dt)
		t += dt
		if tr and t >= next_tr:
			next_tr += float(OS.get_environment("TRACE_DT")) if OS.get_environment("TRACE_DT") != "" else 1.0
			var g := gliders[tri]
			var f := g.flight
			var l := g.launch
			var extra := " a=%.1f buf=%.2f st=%.2f n=%.2f" % [rad_to_deg(f.alpha), f.buffet, f.stall, f.load_factor]
			if l and l.tug:
				var hk := l.tug.hook()
				extra = " tug(%d agl=%.1f v=%.0f vy=%.1f th=%.1f bank=%.0f gas=%.1f w=%.1f) d=%.1f dy=%.1f vz=%.1f w=%.1f" % [l.tug.phase, l.tug.pos.y - TowPlane.GEAR_H - terrain.height_at(l.tug.pos.x, l.tug.pos.z), l.tug.speed * 3.6, l.tug.vy, rad_to_deg(l.tug.theta), rad_to_deg(l.tug.bank), l.tug.throttle, field.air_velocity(l.tug.pos).y, (hk - f.position - f.forward() * 2.0).length(), f.position.y - hk.y, f.velocity.y, f.air_velocity.y]
			print("T %5.1f ph=%s agl=%5.1f ias=%5.1f pitch=%5.1f bank=%5.1f T=%.2f WL ground=%s gear=%.1f%s" % [t, l.phase if l else -1, f.agl, f.ias * 3.6, rad_to_deg(f.pitch()), rad_to_deg(f.bank()), (l.tension / l.weak_link) if l else 0.0, f.on_ground, f.gear_pos, extra])
	print("=== nach %.0f s" % t)
	for g in gliders:
		var l := g.launch
		var f := g.flight
		print("  %-10s %-60s jetzt agl=%4.0f ias=%3.0f gear=%.1f max Seilkraft %.0f %% WL  %s" % [g.pilot_name,
			l.result if l else "-", f.agl, f.ias * 3.6, f.gear_pos, maxT.get(g, 0.0) * 100.0,
			("Bruch: " + f.crash_reason) if f.crashed else (g.ai.status if g.ai else "")])
	quit()
