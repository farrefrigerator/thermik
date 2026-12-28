extends SceneTree
## Hält sich die KI an Lufträume? Zwei Piloten fliegen quer über eine Kontrollzone hinweg auf
## ein Ziel zu, gezählt werden Sekunden in fremdem Luftraum.
## godot --headless --path . -s tools/sim_airspace.gd -- <CTR-Name> <an|aus> [Minuten] [Anflugwinkel]
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var terrain := Terrain.new()
	terrain.generate(4)
	var w := Weather.new()
	w.apply_preset("normal")
	w.time_of_day = 13.0
	var air := terrain.airspace
	air.time = 13.0
	var ctr: Dictionary = air.list.filter(func(a: Dictionary) -> bool: return a.name == args[0].replace("_", " "))[0]
	var c := (ctr.box as Rect2).get_center()
	var r := (ctr.box as Rect2).size.length() * 0.5 + 6000.0
	var dir := Vector2.from_angle(deg_to_rad(float(args[3]) if args.size() > 3 else 0.0))
	var guide := AirspaceGuide.new(air, terrain)
	guide.reset({})
	var field := ThermalField.new(terrain, w, 11)
	var gl: Array[Glider] = []
	for i in 2:
		var g := Glider.new()
		g.setup(GliderParams.racer_15m(), field, terrain, false, str(i), Color.WHITE, AIPilot.personality(["expert", "conservative"][i]), 100 + i)
		var p := c - dir * r + dir.orthogonal() * (i * 700.0)
		g.place(Vector3(p.x, 1300.0, p.y), atan2(dir.x, -dir.y), 100.0 / 3.6)
		if args[1] == "an":
			g.ai.guide = guide
		g.ai.set_goal(c + dir * (r + 6000.0))
		gl.append(g)
	field.populate()
	for g in gl:
		g.ai.others = gl
	var mins := float(args[2]) if args.size() > 2 else 15.0
	var dt := 1.0 / 30.0
	var intr := {}
	var near := [INF, INF]
	for k in int(mins * 60.0 / dt):
		for i in 2:
			var g := gl[i]
			g.ai.update(dt)
			g.flight.step(dt)
			if k % 30 == 0 and not g.flight.on_ground:
				var a := air.intruded(g.flight.position, {})
				if a != "":
					var key := "%d %s" % [i, a]
					intr[key] = int(intr.get(key, 0)) + 1
				near[i] = minf(near[i], Vector2(g.flight.position.x, g.flight.position.z).distance_to(g.ai.goal))
		field.update(dt)
		w.update(dt)
	print("%s %s: verletzt (s) %s, nächster Zielabstand %.1f / %.1f km (Start %.1f), Höhen %.0f / %.0f, Zustand %s / %s" % [args[0], args[1], intr, near[0] / 1000.0, near[1] / 1000.0, (2.0 * r + 6000.0) / 1000.0,
		gl[0].flight.position.y, gl[1].flight.position.y, gl[0].ai.status, gl[1].ai.status])
	quit()
