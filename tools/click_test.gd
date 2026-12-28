extends SceneTree
## Prüft, ob ein echter Mausklick auf "Starten" im Hauptmenü ankommt.
## godot --path . -s tools/click_test.gd
func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 240:
		await process_frame
		if main.get("menu") != null and main.menu.visible and main.menu._start_btn.is_visible_in_tree():
			break
	await process_frame
	var btn: Button = main.menu._start_btn
	var c := btn.get_global_rect().get_center()
	print("Menü sichtbar: ", main.menu.visible, "  Knopf bei ", c)
	var hits := [0]
	btn.pressed.connect(func() -> void: hits[0] += 1)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = c
		ev.global_position = c
		root.push_input(ev)
		await process_frame
	await process_frame
	print("KLICK ANGEKOMMEN: ", hits[0] > 0, "   Menü danach sichtbar: ", main.menu.visible)
	quit()
