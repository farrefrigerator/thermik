extends SceneTree
## Flug geradeaus am Rand eines Barts vorbei: hebt sich der Flügel zum Bart hin?
func _initialize():
	var t := Terrain.new()
	t.generate(4, Terrain.DEFAULT_RES)
	var w := Weather.new()
	w.apply_preset("normal")
	w.time_of_day = 13.5
	var f := ThermalField.new(t, w, 3)
	f.clear()
	f.turbulence_amp = 0.0
	var gh := t.height_at(0, 0)
	var th := f.add_thermal(Vector2(0, 0), 3.0, 150.0)
	th.age = th.life * 0.5
	f._rebuild_buckets()
	var m := FlightModel.new(GliderParams.racer_15m())
	m.air_sampler = f.air_velocity
	# Bart liegt rechts: 160 m östlich der Flugbahn nach Norden
	var c := th.center_at(gh + 600.0, w)
	m.reset(Vector3(c.x - 170.0, gh + 600.0, c.y + 600.0), 0.0, 95.0 / 3.6)
	var dt := 1.0 / 120.0
	var maxb := 0.0
	var minb := 0.0
	for i in int(25.0 / dt):
		m.cmd_aileron = 0.0
		m.cmd_rudder = 0.0
		m.cmd_elevator = 0.0
		m.step(dt)
		maxb = maxf(maxb, rad_to_deg(m.bank()))
		if i % 240 == 0:
			print("  t=%4.1f y=%5.0f Abstand=%4.0f Steigen Mitte=%+.2f rechts-links=%+.2f Querlage=%+.1f" % [i * dt, m.position.z, Vector2(m.position.x, m.position.z).distance_to(c), m.air_velocity.y, m.tip_gust, rad_to_deg(m.bank())])
		minb = minf(minb, rad_to_deg(m.bank()))
	print("Bart rechts der Bahn: Querlage zwischen %.1f° und %.1f°  (negativ = linker Flügel tief, rechter gehoben)" % [minb, maxb])
	quit()
