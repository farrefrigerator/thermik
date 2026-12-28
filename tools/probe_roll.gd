extends SceneTree
func rev(p: GliderParams, ias_kmh: float) -> float:
	var m := FlightModel.new(p)
	m.reset(Vector3(0, 1500, 0), 0.0, ias_kmh / 3.6)
	var ap := Autopilot.new(m)
	ap.target_ias = ias_kmh / 3.6
	ap.target_bank = deg_to_rad(45.0)
	var dt := 1.0 / 120.0
	for i in int(15.0 / dt):
		ap.update(dt)
		m.step(dt)
	var e := m.cmd_elevator
	var t := 0.0
	while t < 12.0:
		m.cmd_aileron = -1.0
		m.cmd_rudder = m.coordination_rudder()
		m.cmd_elevator = e
		m.step(dt)
		t += dt
		if rad_to_deg(m.bank()) <= -45.0:
			return t
	return -1.0
func _initialize():
	var args := OS.get_cmdline_user_args()
	for typ in ["racer15", "club", "trainer2", "ka8", "ask13", "open25", "motor18"]:
		var line: String = typ
		for c in [[1.0, 1.0]]:
			var p := GliderParams.by_id(typ)
			p.roll_da *= c[0]
			p.yaw_dr *= c[1]
			line += "   da x%.1f dr x%.2f: %.1f s (90 km/h) %.1f s (110)" % [c[0], c[1], rev(p, 90.0), rev(p, 110.0)]
		print(line)
	quit()
