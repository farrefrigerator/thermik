extends SceneTree
## Listet die erzeugten Aufgaben mit Wendepunkten und Geländehöhen.
## godot --headless --path . -s tools/list_tasks.gd
func _initialize() -> void:
	var t := Terrain.new()
	t.generate(4, Terrain.DEFAULT_RES)
	for tk in Task.build_tasks(t):
		var s := tk.name + ": "
		for p in tk.points:
			s += "%s (%.0f m)  " % [p.name, t.height_at(p.pos.x, p.pos.y)]
		print(s)
	quit()
