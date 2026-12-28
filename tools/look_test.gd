extends SceneTree
## Prüft die Umsehen-Taste: halten + Maus dreht die Sicht, Loslassen kehrt zurück.
## godot --path . -s tools/look_test.gd
func _key(pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ALT
	ev.keycode = KEY_ALT
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 240:
		await process_frame
		if main.get("menu") != null and main.menu.visible:
			break
	main.menu._start_btn.pressed.emit()
	for i in 30:
		await process_frame
	for mode_i in 3:
		var cam: Camera3D = main.camera.cam
		var b0 := cam.global_transform.basis.z
		_key(true)
		await process_frame
		for i in 10:
			var mm := InputEventMouseMotion.new()
			mm.relative = Vector2(40, -8)
			Input.parse_input_event(mm)
			await process_frame
		var b1 := cam.global_transform.basis.z
		print("%s: gedreht um %.0f°, Maus gefangen: %s" % [main.camera.mode_name(), rad_to_deg(b0.angle_to(b1)), Input.mouse_mode == Input.MOUSE_MODE_CAPTURED])
		_key(false)
		for i in 60:
			await process_frame
		var b2 := cam.global_transform.basis.z
		print("   nach Loslassen: look=%s, Abweichung zur Ausgangssicht %.1f°, Maus frei: %s" % [main.camera._look, rad_to_deg(b0.angle_to(b2)), Input.mouse_mode == Input.MOUSE_MODE_VISIBLE])
		main.camera.cycle_mode()
		for i in 20:
			await process_frame
	quit()
