extends SceneTree
## Lässt die KI an zufälligen Orten aus 300 m über Grund landen und zählt Brüche.
func _initialize() -> void:
	var terrain := Terrain.new()
	terrain.generate(4, Terrain.DEFAULT_RES)
	var weather := Weather.new()
	weather.apply_preset("normal")
	weather.time_of_day = 19.5   # kaum Thermik
	var field := ThermalField.new(terrain, weather, 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var ok := 0
	var crash := 0
	var reasons := {}
	for k in 30:
		var x := rng.randf_range(-20000, 20000)
		var z := rng.randf_range(-20000, 20000)
		var m := FlightModel.new(GliderParams.racer_15m())
		m.air_sampler = field.air_velocity
		m.ground_sampler = terrain.height_at
		m.reset(Vector3(x, terrain.height_at(x, z) + 320.0, z), rng.randf() * TAU, 100.0 / 3.6)
		var p := AIPilot.new(m, AIPilot.personality("expert"), field, terrain, k)
		p.set_goal(Vector2(x + 20000, z))
		var dt := 1.0 / 60.0
		for i in int(400.0 / dt):
			p.update(dt)
			m.step(dt)
			if m.crashed or p.state == AIPilot.State.LANDED:
				break
		var landed_ok := p.state == AIPilot.State.LANDED and not m.crashed
		if landed_ok:
			for i in int(120.0 / dt):
				p.update(dt)
				m.step(dt)
			if m.crashed:
				print("NACH DER LANDUNG Bruch: ", m.crash_reason, " on_ground=", m.on_ground)
		if m.crashed:
			crash += 1
			reasons[m.crash_reason] = reasons.get(m.crash_reason, 0) + 1
			print("Bruch bei (%.0f, %.0f): %s  Gelände-Steigung %.2f Wasser %s" % [m.position.x, m.position.z, m.crash_reason, terrain.gradient(m.position.x, m.position.z, 40).length(), terrain.is_water(m.position.x, m.position.z)])
		elif p.state == AIPilot.State.LANDED:
			ok += 1
	print("gelandet %d, Bruch %d, %s" % [ok, crash, reasons])
	quit()
