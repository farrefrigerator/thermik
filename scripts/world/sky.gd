class_name Sky3D
extends Node3D
## Himmel, Sonne, Nebel/Dunst und Tageszeitenwechsel.

var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var weather: Weather
var _cirrus: MeshInstance3D
## Einfache Grafik (OpenGL) rechnet in Bildschirmfarben und braucht deshalb weniger Licht
var _simple := RenderingServer.get_current_rendering_method() == "gl_compatibility"
var gloom := 0.0               ## Finsternis unter einer Front 0..1
var look := 0                  ## Grafikstil: 0 klassisch, 1 Low-Poly


func build(w: Weather) -> void:
	weather = w
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.72)
	sky_mat.sky_horizon_color = Color(0.68, 0.78, 0.88)
	sky_mat.ground_horizon_color = Color(0.66, 0.74, 0.8)
	sky_mat.ground_bottom_color = Color(0.45, 0.52, 0.45)
	sky_mat.sun_angle_max = 20.0
	sky_mat.sun_curve = 0.1
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.7
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.78, 0.86)
	env.fog_density = 0.00006
	env.fog_aerial_perspective = 0.55
	env.fog_sky_affect = 0.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 350.0
	sun.light_energy = 1.25
	add_child(sun)
	# Cirrusschirm: hohe, dünne Schicht (Deckkraft nach Lage)
	var pm := PlaneMesh.new()
	pm.size = Vector2(140000, 140000)
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.004
	fn.fractal_octaves = 4
	nt.noise = fn
	nt.seamless = true
	nt.width = 512
	nt.height = 512
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.albedo_texture = nt
	cm.uv1_scale = Vector3(9, 9, 9)
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.disable_fog = true
	_cirrus = MeshInstance3D.new()
	_cirrus.mesh = pm
	_cirrus.material_override = cm
	_cirrus.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cirrus.position = Vector3(0, 9000, 0)
	add_child(_cirrus)
	update_sky()


## Grafikstil: Farbabstimmung, Dunst und Reichweite der Schatten (shadow_atlas 0: nur nah)
func set_look(l: int, view: float, shadow_atlas: int) -> void:
	look = l
	if look == 1:
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.adjustment_saturation = 1.18
		env.adjustment_contrast = 1.06
		# Klare Sicht in der Nähe, zur Sichtgrenze hin ganz im Dunst
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_density = 1.0
		env.fog_depth_begin = 1500.0
		env.fog_depth_end = view
		env.fog_depth_curve = 1.4
		# Schatten von Bergen, Wald und Häusern; die erste Stufe bleibt eng am Flugzeug
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 7000.0 if shadow_atlas >= 4096 else (4000.0 if shadow_atlas > 0 else 350.0)
		sun.directional_shadow_split_1 = 0.02
		sun.directional_shadow_split_2 = 0.12
		sun.directional_shadow_split_3 = 0.4
	else:
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.adjustment_saturation = 1.05
		env.adjustment_contrast = 1.0
		# Dunst so, dass das Gelände an der Sichtgrenze verschwindet (95 %)
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_density = 3.0 / view
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 350.0
		sun.directional_shadow_split_1 = 0.1
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.5
	update_sky()


func update_sky() -> void:
	var d := weather.sun_direction()
	sun.look_at_from_position(Vector3.ZERO, -d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	var elev := clampf(d.y, -0.1, 1.0)
	var warm := 1.0 - smoothstep(0.05, 0.45, elev)
	sun.light_color = Color(1.0, 0.97, 0.92).lerp(Color(1.0, 0.68, 0.42), warm)
	sun.light_energy = lerpf(0.2, 1.3, smoothstep(-0.05, 0.3, elev))
	sky_mat.sky_horizon_color = Color(0.68, 0.78, 0.88).lerp(Color(0.95, 0.72, 0.55), warm * 0.7)
	sky_mat.sky_top_color = Color(0.22, 0.42, 0.72).lerp(Color(0.18, 0.25, 0.45), warm * 0.6)
	env.fog_light_color = Color(0.7, 0.78, 0.86).lerp(Color(0.85, 0.7, 0.6), warm * 0.6)
	env.ambient_light_energy = lerpf(0.35, 0.9, smoothstep(-0.05, 0.4, elev))
	if look == 1:
		# Low-Poly: kräftigere, wärmere Sonne, tieferes Blau, heller Horizont
		sun.light_color = Color(1.0, 0.94, 0.84).lerp(Color(1.0, 0.60, 0.32), warm)
		sun.light_energy = lerpf(0.25, 1.15 if _simple else 2.5, smoothstep(-0.05, 0.3, elev))
		sky_mat.sky_top_color = Color(0.16, 0.36, 0.70).lerp(Color(0.30, 0.25, 0.48), warm * 0.8)
		sky_mat.sky_horizon_color = Color(0.74, 0.82, 0.88).lerp(Color(0.98, 0.68, 0.48), warm * 0.85)
		env.fog_light_color = Color(0.70, 0.79, 0.87).lerp(Color(0.92, 0.66, 0.52), warm * 0.8)
		env.ambient_light_energy = lerpf(0.4, 0.6 if _simple else 0.85, smoothstep(-0.05, 0.4, elev))
		# Himmel unterhalb des Horizonts wie der Dunst, sonst bleibt abends ein blauer Streifen
		sky_mat.ground_horizon_color = env.fog_light_color
	else:
		sky_mat.ground_horizon_color = Color(0.66, 0.74, 0.8)
	if gloom > 0.0:
		# unter der Frontbewölkung: grauer Himmel, fahles Licht
		var grey := Color(0.42, 0.46, 0.52)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(grey * 0.8, gloom * 0.85)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(grey, gloom * 0.7)
		env.fog_light_color = env.fog_light_color.lerp(grey, gloom * 0.6)
		sun.light_energy *= 1.0 - 0.6 * gloom
	var ci := clampf(weather.cirrus + weather.spread * 0.3, 0.0, 1.0)
	_cirrus.visible = ci > 0.02
	(_cirrus.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.7 * ci)
	sun.light_energy *= 1.0 - 0.35 * ci
