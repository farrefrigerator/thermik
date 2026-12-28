class_name CloudLayer
extends Node3D
## Darstellung der Cumuluswolken (je Thermik mit Wolke ein Haufen Kugeln),
## kreisender Vögel in Bärten nahe der Kamera und der optionalen Thermikhilfe.

const MAX_PUFFS := 6000
var puff_cap := 4200               ## Grafikstufe: so viele Wolkenballen höchstens
var view_r := 42000.0              ## Sichtweite für Wolken (Grafikeinstellung)
const VIEW_R := 42000.0          ## Wolken weiter weg werden nicht gezeichnet
const MAX_RAIN := 24
const PUFFS_PER_CLOUD := 9
const MAX_BIRDS := 48
const HELP_MAX_THERMALS := 90
const HELP_SEGMENTS := 10
const HELP_RANGE := 9000.0

var field: ThermalField
var _mm: MultiMesh
var _mat: ShaderMaterial
var _birds: MultiMesh
var _help: MultiMesh
var _help_inst: MultiMeshInstance3D
var _rain: MultiMesh
var _offsets := {}          ## Thermik-ID -> Array[Vector4] (x, y, z, Radius) relativ
var _timer := 0.0
var _time := 0.0
var show_help := false


## Grafikstil: runde Ballen oder kantige Low-Poly-Wolken mit flacher Basis
func set_look(l: int) -> void:
	_mat.set_shader_parameter("lowpoly", l == 1)
	var s: SphereMesh = _mm.mesh
	s.radial_segments = 9 if l == 1 else 12
	s.rings = 5 if l == 1 else 7


func build(f: ThermalField) -> void:
	field = f
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 7
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = sphere
	_mm.instance_count = MAX_PUFFS
	_mm.visible_instance_count = 0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/cloud.gdshader")
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-Terrain.HALF * 1.3, -1000, -Terrain.HALF * 1.3), Vector3(Terrain.SIZE * 1.3, 12000, Terrain.SIZE * 1.3))
	add_child(mmi)

	# Vögel: flaches "V"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [Vector3(0, 0, -0.2), Vector3(-1, 0.15, 0.25), Vector3(0, 0, 0.25),
			Vector3(0, 0, -0.2), Vector3(0, 0, 0.25), Vector3(1, 0.15, 0.25)]:
		st.add_vertex(p)
	st.generate_normals()
	_birds = MultiMesh.new()
	_birds.transform_format = MultiMesh.TRANSFORM_3D
	_birds.mesh = st.commit()
	_birds.instance_count = MAX_BIRDS
	_birds.visible_instance_count = 0
	var bm := MeshKit.material(Color(0.1, 0.1, 0.1), 1.0)
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bmi := MultiMeshInstance3D.new()
	bmi.multimesh = _birds
	bmi.material_override = bm
	bmi.custom_aabb = AABB(Vector3(-Terrain.HALF * 1.3, -1000, -Terrain.HALF * 1.3), Vector3(Terrain.SIZE * 1.3, 6000, Terrain.SIZE * 1.3))
	add_child(bmi)

	# Regenvorhänge unter Schauern
	var rc := CylinderMesh.new()
	rc.top_radius = 1.0
	rc.bottom_radius = 0.8
	rc.height = 1.0
	rc.radial_segments = 28
	rc.rings = 1
	rc.cap_top = false
	rc.cap_bottom = false
	_rain = MultiMesh.new()
	_rain.transform_format = MultiMesh.TRANSFORM_3D
	_rain.use_colors = true
	_rain.mesh = rc
	_rain.instance_count = MAX_RAIN
	_rain.visible_instance_count = 0
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/rain.gdshader")
	var rmi := MultiMeshInstance3D.new()
	rmi.multimesh = _rain
	rmi.material_override = rm
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rmi.custom_aabb = AABB(Vector3(-Terrain.HALF * 1.3, -1000, -Terrain.HALF * 1.3), Vector3(Terrain.SIZE * 1.3, 12000, Terrain.SIZE * 1.3))
	add_child(rmi)

	# Thermikhilfe: halbtransparente Säulen
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 16
	cyl.rings = 1
	cyl.cap_top = false       # Abschnitte stoßen aneinander, Deckel gäben Streifen
	cyl.cap_bottom = false
	_help = MultiMesh.new()
	_help.transform_format = MultiMesh.TRANSFORM_3D
	_help.use_colors = true
	_help.mesh = cyl
	_help.instance_count = HELP_MAX_THERMALS * HELP_SEGMENTS * 2
	_help.visible_instance_count = 0
	var hm := StandardMaterial3D.new()
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.vertex_color_use_as_albedo = true
	hm.cull_mode = BaseMaterial3D.CULL_DISABLED
	hm.no_depth_test = false
	hm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	hm.disable_fog = true     # auch entfernte Bärte bleiben erkennbar
	hm.render_priority = 1
	_help_inst = MultiMeshInstance3D.new()
	_help_inst.multimesh = _help
	_help_inst.material_override = hm
	_help_inst.custom_aabb = AABB(Vector3(-Terrain.HALF * 1.3, -1000, -Terrain.HALF * 1.3), Vector3(Terrain.SIZE * 1.3, 6000, Terrain.SIZE * 1.3))
	add_child(_help_inst)


func _puffs_for(th: Thermal) -> Array:
	if _offsets.has(th.id):
		return _offsets[th.id]
	var rng := RandomNumberGenerator.new()
	rng.seed = th.visual_seed
	var w := 320.0 + 650.0 * th.cloud_size
	var arr: Array[Vector4] = []
	var n := rng.randi_range(5, PUFFS_PER_CLOUD)
	for k in n:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * w * 0.33
		var rad := w * rng.randf_range(0.2, 0.34) * (1.0 - r / w * 0.6)
		var up := rng.randf_range(0.0, 0.45) * w * (1.0 - r / (w * 0.4))
		arr.append(Vector4(cos(a) * r, rad * 0.62 + maxf(up, 0.0), sin(a) * r, rad))
	_offsets[th.id] = arr
	return arr


func update_visuals(dt: float, cam_pos: Vector3) -> void:
	_time += dt
	_timer += dt
	if _timer < 0.1:
		_update_birds(cam_pos)
		return
	_timer = 0.0
	var w := field.weather
	var base := w.cloud_base
	_mat.set_shader_parameter("base_height", base)
	var k := 0
	var alive := {}
	var cam2 := Vector2(cam_pos.x, cam_pos.z)
	for th in field.thermals:
		var ce := th.cloud_envelope()
		if ce <= 0.02:
			continue
		alive[th.id] = true
		# große Karte: nur Wolken in Sichtweite (dahinter verschluckt sie der Dunst)
		if th.source.distance_squared_to(cam2) > view_r * view_r:
			continue
		var c := th.center_at(base, w)
		var puffs := _puffs_for(th)
		var grow := ce
		# Überentwicklung: breiter, Türme; Schauerwolken mit dunkler Basis
		var wide := 1.0 + 1.3 * w.spread + (0.4 if th.shower_age >= 0.0 else 0.0)
		var col := Color(0.55, 0.55, 0.6) if th.shower_age >= 0.0 else Color(1, 1, 1).lerp(Color(0.8, 0.8, 0.85), w.spread)
		for p: Vector4 in puffs:
			if k >= puff_cap:
				break
			# Wolke wächst nach oben und schrumpft beim Zerfall
			var r := p.w * (0.35 + 0.65 * grow) * sqrt(wide)
			var pos := Vector3(c.x + p.x * (0.6 + 0.4 * grow) * wide, base + p.y * grow + r * 0.05, c.y + p.z * (0.6 + 0.4 * grow) * wide)
			_mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(r, r * 0.72, r)), pos))
			col.a = fposmod(p.w * 0.137, 1.0)   # fester Zufallswert je Ballen (Form im Low-Poly-Stil)
			_mm.set_instance_color(k, col)
			k += 1
		# Turm: gestapelte, nach oben schmaler werdende Ballen
		var tower := w.tower * th.tower_frac * grow
		if th.shower_age >= 0.0:
			tower = maxf(tower, w.cloud_top - base)
			if w.front_t >= 0.0:
				tower = maxf(tower, 3500.0 + 1500.0 * fposmod(th.visual_seed * 0.137, 1.0))   # Wolkenwand der Front
		if tower > 500.0 and th.cloud_size > 0.6:
			# Quellturm: Etagen alle 380 m, je drei Ballen, oben schmaler; Schauer mit Amboss
			var wcl := 320.0 + 650.0 * th.cloud_size
			var levels := mini(int(tower / 380.0), 14)
			var trng := RandomNumberGenerator.new()
			trng.seed = th.visual_seed
			for lv in levels:
				var f := float(lv + 1) / float(levels)
				var anvil := lv == levels - 1 and th.shower_age >= 0.0
				for q in 3:
					if k >= puff_cap:
						break
					var r := wcl * 0.5 * (1.0 - 0.3 * f) * sqrt(wide) * trng.randf_range(0.85, 1.15)
					var a := trng.randf() * TAU
					var off := Vector2(cos(a), sin(a)) * wcl * 0.32 * (1.0 - 0.4 * f)
					if anvil:
						r *= 1.8
						off *= 3.0
					var pos := Vector3(c.x + off.x, base + 200.0 + tower * f, c.y + off.y)
					_mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(r, r * (0.4 if anvil else 0.9), r)), pos))
					_mm.set_instance_color(k, Color(1, 1, 1, fposmod(lv * 0.31 + q * 0.17, 1.0)))
					k += 1
	k = _conv_clouds(k, cam_pos)
	k = _wave_clouds(k, cam_pos)
	_mm.visible_instance_count = k
	_update_rain()
	# Puffer verstorbener Wolken aufräumen
	if _offsets.size() > field.thermals.size() * 2:
		for id in _offsets.keys():
			if not alive.has(id):
				_offsets.erase(id)
	_update_help(cam_pos)
	_update_birds(cam_pos)


## Linsenwolken über den Wellenbergen, zerrissene Rotorwolken tief darunter
func _wave_clouds(k: int, cam_pos: Vector3) -> int:
	var wv := field.wave
	if wv == null:
		return k
	var cam := Vector2(cam_pos.x, cam_pos.z)
	var across := Vector2(-wv.u.y, wv.u.x)
	for c in wv.crests:
		if c.distance_to(cam) > 30000.0 or k >= MAX_PUFFS - 8:
			continue
		var hsh := absi(hash(c)) % 1000 / 1000.0
		var alt := 4300.0 + hsh * 900.0
		for q in 3:
			var p := c + across * (float(q) - 1.0) * 1100.0
			_mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(1300.0, 160.0, 1300.0)), Vector3(p.x, alt + q * 40.0, p.y)))
			_mm.set_instance_color(k, Color(1, 1, 1, hsh))
			k += 1
		# Rotorwolke: unter dem Wellenberg, knapp über Kammhöhe
		var rp := c - wv.u * wv.wavelength * 0.1
		_mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(500.0, 260.0, 500.0)), Vector3(rp.x, wv.rotor_top, rp.y)))
		_mm.set_instance_color(k, Color(0.75, 0.75, 0.8, hsh))
		k += 1
	return k


## Wolkenreihe über der Konvergenzlinie (rein optisch, Aufwind kommt aus dem Feld)
func _conv_clouds(k: int, cam_pos: Vector3) -> int:
	var w := field.weather
	if w.conv_strength <= 0.0 or w.day_factor() < 0.15:
		return k
	var n := Vector2(-w.conv_dir.y, w.conv_dir.x)
	if n.x < 0.0:
		n = -n
	var cam := Vector2(cam_pos.x, cam_pos.z)
	var on_line := cam - n * w.conv_offset_at(cam)
	var base := w.cloud_base - 60.0
	var c0 := roundi(on_line.dot(w.conv_dir) / 650.0)
	for i in range(c0 - 30, c0 + 31):
		if k >= puff_cap:
			break
		var along := float(i) * 650.0
		var hsh := absi(hash(i)) % 1000 / 1000.0
		if hsh < 0.15:
			continue   # Lücken in der Reihe
		var p := on_line + w.conv_dir * (along - on_line.dot(w.conv_dir)) + n * (hsh - 0.5) * 300.0
		var r := (260.0 + 260.0 * hsh) * w.day_factor()
		_mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(r, r * 0.75, r)), Vector3(p.x, base + r * 0.5, p.y)))
		_mm.set_instance_color(k, Color(1, 1, 1, hsh))
		k += 1
	return k


func _update_rain() -> void:
	var k := 0
	var w := field.weather
	for th in field.showers:
		if k >= MAX_RAIN:
			break
		var I := th.shower_intensity()
		var c := th.center_at(w.cloud_base, w)
		var top := w.cloud_base
		var bottom := th.ground_h - 50.0
		var h := top - bottom
		_rain.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(1100.0, h, 1100.0)), Vector3(c.x, bottom + h * 0.5, c.y)))
		_rain.set_instance_color(k, Color(0.30, 0.34, 0.41, 0.72 * I))
		k += 1
	_rain.visible_instance_count = k


func _update_birds(cam_pos: Vector3) -> void:
	var k := 0
	var w := field.weather
	var near := field.thermals_near(Vector2(cam_pos.x, cam_pos.z), 4000.0)
	for th in near:
		if th.strength * th.envelope() < 2.2 or k >= MAX_BIRDS:
			continue
		# Vögel nur in einem Teil der Bärte (deterministisch je Thermik)
		if th.visual_seed % 3 != 0:
			continue
		var top := th.top(w)
		for b in 4:
			if k >= MAX_BIRDS:
				break
			var h := th.ground_h + 250.0 + float((th.visual_seed >> (b * 3)) % 7) * 60.0
			h = minf(h, top - 100.0)
			var c := th.center_at(h, w)
			var ang := _time * (0.35 + 0.05 * b) + b * 1.7
			var r := 35.0 + 12.0 * b
			var pos := Vector3(c.x + cos(ang) * r, h + sin(_time * 0.2 + b) * 10.0, c.y + sin(ang) * r)
			var fwd := Vector3(-sin(ang), 0, cos(ang))
			var basis := Basis.looking_at(fwd, Vector3.UP).rotated(fwd, 0.5)
			var flap := 1.0 + 0.25 * sin(_time * 9.0 + b)
			_birds.set_instance_transform(k, Transform3D(basis.scaled(Vector3(0.8 * flap, 0.8, 0.8)), pos))
			k += 1
	_birds.visible_instance_count = k


## Farbe nach aktuellem Kernsteigen (m/s): blau schwach, grün, gelb, rot kräftig.
static func lift_color(s: float) -> Color:
	var stops := [
		[0.0, Color(0.25, 0.55, 1.0)],
		[1.0, Color(0.2, 0.85, 0.9)],
		[2.0, Color(0.3, 0.95, 0.3)],
		[3.0, Color(1.0, 0.9, 0.15)],
		[4.5, Color(1.0, 0.25, 0.1)],
	]
	if s <= stops[0][0]:
		return stops[0][1]
	for i in range(1, stops.size()):
		if s <= stops[i][0]:
			var a: Array = stops[i - 1]
			var b: Array = stops[i]
			return (a[1] as Color).lerp(b[1], (s - a[0]) / (b[0] - a[0]))
	return stops[stops.size() - 1][1]


## Thermikanzeige: jede Säule als Kette schräger Abschnitte, die der Windneigung folgt.
## Außen ein blasser Mantel (Bereich mit Steigen), innen der kräftigere Kern.
## Farbe = aktuelles Kernsteigen, Deckkraft folgt dem Lebenszyklus der Thermik.
func _update_help(cam_pos: Vector3) -> void:
	_help_inst.visible = show_help
	if not show_help:
		return
	var w := field.weather
	var day := w.day_factor()
	var near := field.thermals_near(Vector2(cam_pos.x, cam_pos.z), HELP_RANGE)
	near.sort_custom(func(a: Thermal, b: Thermal) -> bool:
		return a.source.distance_squared_to(Vector2(cam_pos.x, cam_pos.z)) < b.source.distance_squared_to(Vector2(cam_pos.x, cam_pos.z)))
	var k := 0
	var n := 0
	for th in near:
		var env := th.envelope()
		if env * day < 0.05:
			continue
		if n >= HELP_MAX_THERMALS:
			break
		n += 1
		var s := th.strength * env * day
		var col := lift_color(s)
		var bottom := th.ground_h + 60.0
		var top := th.ground_h + (th.top(w) - th.ground_h) * minf(th.cap_z, 1.0)
		var depth := maxf(top - th.ground_h, 200.0)
		var seg_h := (top - bottom) / float(HELP_SEGMENTS)
		for i in HELP_SEGMENTS:
			var y0 := bottom + seg_h * i
			var y1 := y0 + seg_h
			var c0 := th.center_at(y0, w)
			var c1 := th.center_at(y1, w)
			var p0 := Vector3(c0.x, y0, c0.y)
			var p1 := Vector3(c1.x, y1, c1.y)
			var axis := p1 - p0
			var zm := ((y0 + y1) * 0.5 - th.ground_h) / depth
			var rr := th.radius_at(zm)
			# zum Wolkenfuß hin ausblenden, wie das Steigen selbst
			var fade := 1.0 - smoothstep(0.85, 1.0, zm)
			var x_dir := axis.cross(Vector3.FORWARD).normalized()
			if x_dir.length_squared() < 0.5:
				x_dir = Vector3.RIGHT
			var z_dir := x_dir.cross(axis).normalized()
			var mid := (p0 + p1) * 0.5
			for layer in 2:
				# Mantel bis zum Rand des Steigens (Profil kreuzt bei 2,1 R die Null), Kern 0,6 R
				var rad := rr * (2.0 if layer == 0 else 0.6)
				var a := (0.07 + 0.08 * env) if layer == 0 else (0.22 + 0.3 * env)
				var b := Basis(x_dir * rad, axis, z_dir * rad)
				_help.set_instance_transform(k, Transform3D(b, mid))
				_help.set_instance_color(k, Color(col.r, col.g, col.b, a * (0.3 + 0.7 * fade)))
				k += 1
	_help.visible_instance_count = k
