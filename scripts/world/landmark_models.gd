class_name LandmarkModels
extends RefCounted
## Einfache Low-Poly-Modelle der Wahrzeichen, damit man sich nach Sicht orientieren kann.
## Maße ungefähr wie in echt (m), Fußpunkt bei y = 0.

static var _mats := {}


static func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		_mats[c] = MeshKit.material(c, 0.9)
	return _mats[c]


static func _add(root: Node3D, m: Mesh, col: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(col)
	mi.position = pos
	mi.rotation = rot
	root.add_child(mi)


static func _box(root: Node3D, size: Vector3, col: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	var b := BoxMesh.new()
	b.size = size
	_add(root, b, col, pos, rot)


static func _cyl(root: Node3D, r0: float, r1: float, h: float, col: Color, y: float, x := 0.0, z := 0.0, seg := 10) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	_add(root, c, col, Vector3(x, y + h * 0.5, z))


static func _roof(root: Node3D, size: Vector3, col: Color, pos: Vector3, rot := 0.0) -> void:
	var p := PrismMesh.new()
	p.size = size
	_add(root, p, col, pos, Vector3(0, rot, 0))


## Ortskirche: Schiff mit Satteldach, Turm mit Spitze
static func church(k: float) -> Node3D:
	var n := Node3D.new()
	var wall := Color(0.74, 0.68, 0.58)
	var slate := Color(0.27, 0.29, 0.33)
	_box(n, Vector3(13, 12, 30) * k, wall, Vector3(0, 6, 8) * k)
	_roof(n, Vector3(14, 9, 31) * k, slate, Vector3(0, 16.5, 8) * k)
	_box(n, Vector3(8, 30, 8) * k, wall, Vector3(0, 15, -10) * k)
	_cyl(n, 6.0 * k, 0.0, 22.0 * k, slate, 30.0 * k, 0.0, -10.0 * k, 4)
	return n


static func cooling_tower(h: float, d: float) -> Node3D:
	var n := Node3D.new()
	var prof := PackedVector2Array()
	for i in 9:
		var t := i / 8.0
		prof.append(Vector2(t * h, d * 0.5 * (0.62 + 0.38 * pow(absf(t - 0.72) / 0.72, 1.7))))
	var m := MeshKit.lathe(prof, 16)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(Color(0.70, 0.69, 0.66))
	mi.rotation = Vector3(-PI / 2, 0, 0)
	n.add_child(mi)
	return n


static func chimney(h: float) -> Node3D:
	var n := Node3D.new()
	_cyl(n, h * 0.035 + 1.5, h * 0.02 + 1.0, h * 0.8, Color(0.72, 0.70, 0.67), 0.0, 0, 0, 8)
	_cyl(n, h * 0.02 + 1.0, h * 0.018 + 1.0, h * 0.1, Color(0.75, 0.2, 0.15), h * 0.8, 0, 0, 8)
	_cyl(n, h * 0.018 + 1.0, h * 0.017 + 1.0, h * 0.1, Color(0.9, 0.9, 0.88), h * 0.9, 0, 0, 8)
	return n


static func build(model: String) -> Node3D:
	var n := Node3D.new()
	var stone := Color(0.42, 0.40, 0.37)
	var slate := Color(0.30, 0.33, 0.36)
	var copper := Color(0.36, 0.58, 0.48)
	var light := Color(0.82, 0.82, 0.80)
	var steel := Color(0.46, 0.49, 0.52)
	match model:
		"dom":
			# Kölner Dom: zwei 157 m hohe Türme im Westen, langes Schiff mit Querhaus
			_box(n, Vector3(90, 43, 36), stone, Vector3(5, 21.5, 0))
			_roof(n, Vector3(37, 20, 91), slate, Vector3(5, 53, 0), PI * 0.5)
			_box(n, Vector3(30, 43, 82), stone, Vector3(22, 21.5, 0))
			_roof(n, Vector3(31, 20, 83), slate, Vector3(22, 53, 0))
			_cyl(n, 4.0, 0.0, 48.0, slate, 60.0, 22.0, 0.0, 6)
			for z in [-17.0, 17.0]:
				_box(n, Vector3(28, 60, 28), stone, Vector3(-52, 30, z))
				_box(n, Vector3(21, 38, 21), stone, Vector3(-52, 79, z))
				_cyl(n, 12.0, 0.0, 60.0, stone.darkened(0.1), 97.0, -52.0, z, 8)
		"hermann":
			# Hermannsdenkmal: Rundbau mit Kuppel, darauf Hermann mit erhobenem Schwert
			_cyl(n, 13.0, 11.0, 6.0, Color(0.66, 0.60, 0.50), 0.0)
			for k in 10:
				var a := TAU * k / 10.0
				_cyl(n, 1.4, 1.2, 14.0, Color(0.70, 0.64, 0.53), 6.0, cos(a) * 8.0, sin(a) * 8.0, 6)
			_cyl(n, 5.5, 5.5, 14.0, Color(0.55, 0.50, 0.43), 6.0)
			_cyl(n, 10.0, 9.0, 3.0, Color(0.66, 0.60, 0.50), 20.0)
			_cyl(n, 7.5, 2.0, 5.0, copper, 23.0)
			_cyl(n, 1.6, 2.4, 8.0, copper, 28.0, -1.0, 0, 6)
			_cyl(n, 2.6, 2.0, 7.0, copper, 36.0, 0, 0, 6)
			_cyl(n, 1.4, 1.2, 3.0, copper, 43.0, 0, 0, 6)
			_box(n, Vector3(1.2, 9, 1.2), copper, Vector3(3.2, 45, 0), Vector3(0, 0, -0.15))
			_box(n, Vector3(0.7, 9, 0.4), light, Vector3(3.9, 53, 0))
		"tower":
			_cyl(n, 9.0, 4.5, 150.0, light, 0.0)
			_cyl(n, 7.0, 16.0, 10.0, light, 150.0)
			_cyl(n, 16.0, 15.0, 9.0, steel, 160.0)
			_cyl(n, 13.0, 6.0, 7.0, light, 169.0)
			_cyl(n, 2.4, 0.6, 58.0, Color(0.85, 0.35, 0.28), 176.0, 0, 0, 6)
		"gasometer":
			_cyl(n, 34.0, 34.0, 112.0, Color(0.32, 0.31, 0.32), 0.0, 0, 0, 24)
			_cyl(n, 34.5, 6.0, 6.0, Color(0.27, 0.27, 0.28), 112.0, 0, 0, 24)
		"zeche":
			# Doppelbock-Fördergerüst Zeche Zollverein, Schacht XII
			var red := Color(0.50, 0.20, 0.16)
			for x in [-9.0, 9.0]:
				_box(n, Vector3(2, 58, 2), red, Vector3(x, 28, 0))
				_box(n, Vector3(2, 66, 2), red, Vector3(x, 27, 16), Vector3(-0.52, 0, 0))
				_box(n, Vector3(2, 66, 2), red, Vector3(x, 27, -16), Vector3(0.52, 0, 0))
			for y in [49.0, 57.0]:
				_box(n, Vector3(22, 2, 8), red, Vector3(0, y - 4, 0))
				for z in [-5.0, 5.0]:
					var w := CylinderMesh.new()
					w.top_radius = 3.6
					w.bottom_radius = 3.6
					w.height = 0.8
					w.radial_segments = 14
					_add(n, w, red.darkened(0.2), Vector3(0, y, z), Vector3(0, 0, PI / 2))
			_box(n, Vector3(70, 24, 24), Color(0.48, 0.25, 0.19), Vector3(0, 12, 50))
			_box(n, Vector3(24, 34, 60), Color(0.45, 0.23, 0.18), Vector3(-45, 17, 5))
		"tetra":
			# Halde mit begehbarer Pyramide aus Stahlrohren
			_cyl(n, 190.0, 95.0, 36.0, Color(0.33, 0.33, 0.25), -4.0, 0, 0, 14)
			var top := Vector3(0, 90, 0)
			var foot: Array[Vector3] = []
			for k in 3:
				foot.append(Vector3(cos(TAU * k / 3.0) * 35.0, 41, sin(TAU * k / 3.0) * 35.0))
			for k in 3:
				_strut(n, foot[k], top, steel)
				_strut(n, foot[k], foot[(k + 1) % 3], steel)
				_strut(n, foot[k].lerp(top, 0.5), foot[(k + 1) % 3].lerp(top, 0.5), steel)
		"arena":
			_box(n, Vector3(190, 38, 226), Color(0.20, 0.32, 0.62), Vector3(0, 19, 0))
			_box(n, Vector3(170, 8, 206), Color(0.80, 0.83, 0.87), Vector3(0, 42, 0))
			_box(n, Vector3(78, 1, 112), Color(0.30, 0.55, 0.25), Vector3(0, 46.5, 0))
		"stadion":
			for d in [Vector3(0, 17, 82), Vector3(0, 17, -82)]:
				_box(n, Vector3(150, 34, 38), Color(0.85, 0.85, 0.82), d)
			for d in [Vector3(66, 17, 0), Vector3(-66, 17, 0)]:
				_box(n, Vector3(36, 34, 150), Color(0.85, 0.85, 0.82), d)
			_box(n, Vector3(70, 1, 105), Color(0.30, 0.55, 0.25), Vector3(0, 1, 0))
			for x in [-1.0, 1.0]:
				for z in [-1.0, 1.0]:
					_cyl(n, 1.4, 1.0, 62.0, Color(0.95, 0.82, 0.10), 0.0, 88.0 * x, 104.0 * z, 6)
					_strut(n, Vector3(88 * x, 60, 104 * z), Vector3(40 * x, 36, 62 * z), Color(0.95, 0.82, 0.10))
		"kaiser":
			# Kaiser-Wilhelm-Denkmal an der Porta Westfalica: Kuppelbaldachin über Terrasse
			_cyl(n, 34.0, 32.0, 10.0, Color(0.62, 0.54, 0.44), -4.0, 0, 0, 16)
			for k in 6:
				var a := TAU * (k + 0.5) / 6.0
				_box(n, Vector3(5, 34, 5), Color(0.64, 0.56, 0.46), Vector3(cos(a) * 13, 23, sin(a) * 13), Vector3(0, -a, 0))
			_cyl(n, 19.0, 17.0, 6.0, Color(0.62, 0.54, 0.44), 40.0, 0, 0, 12)
			_cyl(n, 16.0, 4.0, 26.0, Color(0.58, 0.51, 0.42), 46.0, 0, 0, 12)
			_cyl(n, 3.0, 0.5, 12.0, Color(0.62, 0.54, 0.44), 72.0, 0, 0, 8)
			_cyl(n, 2.5, 1.5, 9.0, copper, 6.0, 0, 0, 6)
		"ruine":
			_box(n, Vector3(9, 26, 11), stone, Vector3(0, 13, 0))
			_box(n, Vector3(9, 9, 4), stone, Vector3(0, 28, 3.5))
			_box(n, Vector3(26, 8, 3), stone, Vector3(-14, 4, 8))
		"hochhaus":
			_cyl(n, 22.0, 22.0, 162.0, Color(0.55, 0.66, 0.76), 0.0, -7.0, 0, 14)
			_cyl(n, 22.0, 22.0, 156.0, Color(0.62, 0.72, 0.80), 0.0, 9.0, 0, 14)
		"kirche":
			return church(2.6)
		"schloss":
			var brick := Color(0.55, 0.27, 0.20)
			_box(n, Vector3(90, 16, 20), brick, Vector3(0, 8, 0))
			_roof(n, Vector3(22, 12, 92), slate, Vector3(0, 22, 0), PI * 0.5)
			for x in [-50.0, 50.0]:
				_box(n, Vector3(20, 14, 56), brick, Vector3(x, 7, 24))
				_roof(n, Vector3(22, 10, 58), slate, Vector3(x, 19, 24))
			_box(n, Vector3(230, 0.6, 230), Color(0.16, 0.33, 0.46), Vector3(0, 0.4, 10))
		"bruecke":
			# Müngstener Brücke: 107 m hoch über der Wupper, Bogen 170 m
			for k in 14:
				var a := PI * k / 14.0
				var b := PI * (k + 1) / 14.0
				_strut(n, Vector3(-cos(a) * 85.0, sin(a) * 66.0 + 20.0, 0), Vector3(-cos(b) * 85.0, sin(b) * 66.0 + 20.0, 0), steel, 3.5)
			_box(n, Vector3(465, 6, 6), steel, Vector3(0, 96, 0))
			for x in [-190.0, -140.0, -85.0, 85.0, 140.0, 190.0]:
				_box(n, Vector3(4, 92, 9), steel, Vector3(x, 47, 0))
		"felsen":
			for k in 5:
				var c := Color(0.52, 0.49, 0.42).darkened(0.05 * (k % 3))
				_cyl(n, 9.0 - k * 0.6, 5.0, 38.0 - absf(k - 1.5) * 5.0, c, -3.0, (k - 2) * 19.0, (k % 2) * 6.0, 6)
	return n


## Stab zwischen zwei Punkten
static func _strut(root: Node3D, a: Vector3, b: Vector3, col: Color, w := 1.6) -> void:
	var d := b - a
	var m := BoxMesh.new()
	m.size = Vector3(w, w, d.length())
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(col)
	mi.transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT), (a + b) * 0.5)
	root.add_child(mi)


# ------------------------------------------------------------------
# Serienmodelle für die vielen Einzelbauwerke (als MultiMesh gezeichnet)
# ------------------------------------------------------------------

## Modell zu einem Netz mit Eckfarben zusammenfassen und auf 1 x 1 x 1 bringen (Fuß y = 0,
## lange Seite längs X). dims: Maße des Modells in m.
static func unit_mesh(n: Node3D, dims: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var k := Transform3D(Basis().scaled(Vector3.ONE / dims), Vector3.ZERO)
	for c in n.get_children():
		var mi := c as MeshInstance3D
		var tr := k * mi.transform
		var nb := tr.basis.inverse().transposed()
		var col: Color = (mi.material_override as StandardMaterial3D).albedo_color
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var order: Variant = arr[Mesh.ARRAY_INDEX]
			for i in (order if order != null else range(v.size())):
				st.set_color(col)
				st.set_normal((nb * nn[i]).normalized())
				st.add_vertex(tr * v[i])
	n.free()
	return st.commit()


## Netze je Serienmodell: Name -> ArrayMesh in Einheitsgröße
static func series() -> Dictionary:
	var d := {}
	var stone := Color(0.60, 0.55, 0.47)
	var brick := Color(0.56, 0.30, 0.23)
	var tile := Color(0.60, 0.26, 0.18)
	var slate := Color(0.29, 0.31, 0.35)
	var white := Color(0.86, 0.84, 0.78)
	var green := Color(0.32, 0.55, 0.27)
	var n: Node3D

	# Kirche: Schiff längs X, Turm mit Spitze im Westen (-X); 42 x 54 x 15 m
	n = Node3D.new()
	_box(n, Vector3(32, 14, 13), Color(0.70, 0.60, 0.50), Vector3(5, 7, 0))
	_roof(n, Vector3(14, 10, 33), slate, Vector3(5, 19, 0), PI * 0.5)
	_box(n, Vector3(6, 11, 9), Color(0.70, 0.60, 0.50), Vector3(20, 5.5, 0))
	_box(n, Vector3(9, 32, 9), Color(0.67, 0.57, 0.47), Vector3(-15, 16, 0))
	_cyl(n, 6.6, 0.0, 22.0, slate, 32.0, -15.0, 0.0, 4)
	d.church = unit_mesh(n, Vector3(42, 54, 15))

	# Burg: Ringmauer mit vier Ecktürmen, Palas und Bergfried; 60 x 34 x 60 m
	n = Node3D.new()
	for s in [-1.0, 1.0]:
		_box(n, Vector3(54, 10, 3), stone, Vector3(0, 5, 27 * s))
		_box(n, Vector3(3, 10, 54), stone, Vector3(27 * s, 5, 0))
		for q in [-1.0, 1.0]:
			_cyl(n, 5.5, 5.0, 16.0, stone.darkened(0.06), 0.0, 25.5 * s, 25.5 * q, 8)
			_cyl(n, 6.2, 0.0, 7.0, tile, 16.0, 25.5 * s, 25.5 * q, 8)
	_box(n, Vector3(30, 14, 12), stone.lightened(0.1), Vector3(4, 7, -17))
	_roof(n, Vector3(13, 7, 31), tile, Vector3(4, 17.5, -17), PI * 0.5)
	_box(n, Vector3(10, 28, 10), stone.darkened(0.1), Vector3(-13, 14, 8))
	_cyl(n, 7.6, 0.0, 8.0, slate, 28.0, -13.0, 8.0, 4)
	d.castle = unit_mesh(n, Vector3(60, 36, 60))

	# Schloss: drei Flügel um einen Ehrenhof, Eckpavillons, Mittelturm; 70 x 26 x 54 m
	n = Node3D.new()
	_box(n, Vector3(62, 13, 13), brick, Vector3(0, 6.5, -18))
	_roof(n, Vector3(14, 8, 64), slate, Vector3(0, 17, -18), PI * 0.5)
	for s in [-1.0, 1.0]:
		_box(n, Vector3(12, 11, 38), brick, Vector3(27 * s, 5.5, 6))
		_roof(n, Vector3(13, 7, 39), slate, Vector3(27 * s, 14.5, 6))
		_box(n, Vector3(13, 15, 13), brick.lightened(0.05), Vector3(28 * s, 7.5, -18))
		_cyl(n, 9.6, 0.0, 9.0, slate, 15.0, 28.0 * s, -18.0, 4)
	_box(n, Vector3(10, 18, 14), white, Vector3(0, 9, -17))
	_cyl(n, 7.0, 1.5, 7.0, slate, 18.0, 0.0, -17.0, 4)
	d.palace = unit_mesh(n, Vector3(70, 26, 54))
	n = Node3D.new()
	_box(n, Vector3(1, 1, 1), Color(0.18, 0.36, 0.48), Vector3(0, 0.5, 0))
	d.moat = unit_mesh(n, Vector3.ONE)

	# Ruine: Mauerreste und ein halber Turm
	n = Node3D.new()
	_box(n, Vector3(40, 7, 3), stone, Vector3(-4, 3.5, 20))
	_box(n, Vector3(3, 12, 26), stone, Vector3(-24, 6, 6))
	_box(n, Vector3(22, 5, 3), stone, Vector3(8, 2.5, -20))
	_box(n, Vector3(10, 21, 4), stone.darkened(0.08), Vector3(12, 10.5, 4))
	_box(n, Vector3(4, 15, 10), stone.darkened(0.08), Vector3(18, 7.5, 8))
	d.ruin = unit_mesh(n, Vector3(56, 24, 50))

	# Holländermühle mit vier Flügeln; 26 x 30 x 26 m
	n = Node3D.new()
	_cyl(n, 5.2, 3.4, 15.0, white, 0.0, 0, 0, 8)
	_cyl(n, 3.8, 1.2, 4.0, Color(0.32, 0.24, 0.19), 15.0, 0, 0, 8)
	for k in 4:
		_box(n, Vector3(1.9, 12, 0.3), Color(0.45, 0.33, 0.24), Vector3(sin(TAU * k / 4 + 0.5) * 6.5, 17 + cos(TAU * k / 4 + 0.5) * 6.5, -5), Vector3(0, 0, -TAU * k / 4 - 0.5))
	d.mill = unit_mesh(n, Vector3(26, 30, 26))

	n = Node3D.new()
	_cyl(n, 3.6, 3.0, 27.0, brick, 0.0)
	_cyl(n, 3.2, 7.0, 4.0, brick, 27.0)
	_cyl(n, 7.0, 7.0, 7.0, white.darkened(0.1), 31.0)
	_cyl(n, 7.4, 0.8, 4.0, slate, 38.0)
	d.watertower = unit_mesh(n, Vector3(14, 42, 14))

	n = Node3D.new()
	_box(n, Vector3(5, 23, 5), stone, Vector3(0, 11.5, 0))
	_box(n, Vector3(6.6, 3, 6.6), stone.darkened(0.1), Vector3(0, 24.5, 0))
	d.lookout = unit_mesh(n, Vector3(6.6, 26, 6.6))
	d.tv = unit_mesh(build("tower"), Vector3(32, 234, 32))

	n = Node3D.new()
	for k in 5:
		_cyl(n, 1.5, 1.5, 20.0, Color(0.80, 0.20, 0.15) if k % 2 == 0 else Color(0.92, 0.92, 0.9), 20.0 * k, 0, 0, 4)
	d.mast = unit_mesh(n, Vector3(3, 100, 3))

	n = Node3D.new()
	_box(n, Vector3(72, 0.6, 108), green, Vector3(0, 0.5, 0))
	for s in [-1.0, 1.0]:
		_box(n, Vector3(20, 16, 150), Color(0.80, 0.80, 0.79), Vector3(50 * s, 8, 0))
		_box(n, Vector3(80, 13, 18), Color(0.74, 0.74, 0.74), Vector3(0, 6.5, 66 * s))
	n.rotation = Vector3.ZERO
	d.arena = _turned(n, Vector3(150, 16, 120))
	n = Node3D.new()
	_box(n, Vector3(106, 0.7, 68), green, Vector3(0, 0.35, 0))
	_box(n, Vector3(70, 7, 8), Color(0.78, 0.78, 0.77), Vector3(0, 3.5, -44))
	var ring := CylinderMesh.new()
	ring.top_radius = 0.5
	ring.bottom_radius = 0.5
	ring.height = 0.5
	ring.radial_segments = 20
	var track := MeshInstance3D.new()
	track.mesh = ring
	track.material_override = _mat(Color(0.62, 0.30, 0.22))
	track.transform = Transform3D(Basis().scaled(Vector3(176, 1, 92)), Vector3(0, 0.2, 0))
	n.add_child(track)
	d.field = unit_mesh(n, Vector3(176, 7, 96))

	n = Node3D.new()
	_box(n, Vector3(1, 1, 1), Color(0.62, 0.62, 0.61), Vector3(0, 0.5, 0))
	d.block = unit_mesh(n, Vector3.ONE)

	# Kloster: Kirche und drei Flügel um den Kreuzgang; 60 x 40 x 60 m
	n = Node3D.new()
	_box(n, Vector3(50, 15, 13), white, Vector3(3, 7.5, -22))
	_roof(n, Vector3(14, 10, 51), slate, Vector3(3, 20, -22), PI * 0.5)
	_box(n, Vector3(8, 24, 8), white, Vector3(-25, 12, -22))
	_cyl(n, 6.0, 0.0, 15.0, slate, 24.0, -25.0, -22.0, 4)
	_box(n, Vector3(48, 9, 9), white, Vector3(2, 4.5, 24))
	_roof(n, Vector3(10, 5, 49), tile, Vector3(2, 11.5, 24), PI * 0.5)
	for x in [-20.0, 24.0]:
		_box(n, Vector3(9, 9, 36), white, Vector3(x, 4.5, 2))
		_roof(n, Vector3(10, 5, 37), tile, Vector3(x, 11.5, 2))
	d.monastery = unit_mesh(n, Vector3(60, 40, 60))
	return d


## Wie unit_mesh, aber das Modell liegt längs Z und wird um 90° gedreht
static func _turned(n: Node3D, dims: Vector3) -> ArrayMesh:
	var r := Basis(Vector3.UP, PI * 0.5)
	for c in n.get_children():
		var mi := c as MeshInstance3D
		mi.transform = Transform3D(r, Vector3.ZERO) * mi.transform
	return unit_mesh(n, dims)
