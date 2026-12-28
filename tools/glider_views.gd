extends SceneTree
## Modellansichten aller Flugzeuge als ein Bild (zum Prüfen der 3D-Modelle):
## godot --path . -s tools/glider_views.gd -- --out=/pfad/bild.png [--only=ka8,ask13]
func _initialize() -> void:
	var out := "user://modelle.png"
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7).split(",")
	root.size = Vector2i(1500, 1000)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.70, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.85, 0.9)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0)
	root.add_child(sun)
	var n := 0
	for p in GliderParams.all_types():
		if not only.is_empty() and not only.has(p.id):
			continue
		for v in 2:
			var g := GliderVisual.new()
			root.add_child(g)
			g.build(p, Color(0.8, 0.15, 0.1))
			g.position = Vector3(-15.0 + v * 30.0, 0, 13.0 * n)
			g.rotation = Vector3(0.0, [2.3, -0.6][v], 0.0)
			var m := FlightModel.new(p)
			g.animate(m)
		n += 1
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(13.0 * n * 0.75, 26.0)
	cam.far = 400.0
	var mid := Vector3(0, 0, 6.5 * (n - 1))
	cam.position = mid + Vector3(0, 60, 80)
	cam.look_at_from_position(cam.position, mid)
	cam.current = true
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_png(out)
	quit()
