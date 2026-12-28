class_name Traffic
extends Node3D
## Leben am Boden: Autos auf den Autobahnen, Züge, Schiffe auf Rhein, Weser und Kanälen und
## Dampf über den Kraftwerken. Alles folgt allein aus der Uhrzeit (kein gespeicherter
## Zustand): Fahrzeug k einer Bahn steht bei s = k * Abstand + Tempo * t. Die Positionen
## werden zweimal je Sekunde gerechnet, dazwischen schiebt der Shader die Fahrzeuge weiter.

const CHUNK := 1500.0          ## Bahnstücke dieser Länge werden ein- und ausgeblendet
const CAR_RANGE := 5500.0
const TRAIN_RANGE := 11000.0
const SHIP_RANGE := 12000.0
const MAX_CARS := 1400
const MAX_WAGONS := 260
const MAX_SHIPS := 60
const STEP := 0.5

var terrain: Terrain
var wind := Vector2.ZERO
var enabled := true
var _t := 0.0
var _acc := 0.0
var _near_t := 0.0
var _chunks: Array = []        ## [Mitte, Art, Bahn, s0, s1, erster Punkt, s des ersten Punkts]
var _grid := {}                ## Raster (12 km) -> Indizes in _chunks
var _near: Array = []
var _mm: Array[MultiMesh] = []
var _mat: ShaderMaterial
var _steam_mat: ShaderMaterial


func build(t: Terrain) -> void:
	terrain = t
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/vehicle.gdshader")
	var car := BoxMesh.new()
	car.size = Vector3(1, 1, 1)
	for spec in [MAX_CARS, MAX_WAGONS, MAX_SHIPS]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = car if _mm.size() < 2 else _ship_mesh()
		mm.instance_count = spec
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _mat
		mi.custom_aabb = AABB(Vector3(-Terrain.HALF, -500, -Terrain.HALF), Vector3(Terrain.SIZE, 3000, Terrain.SIZE))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		_mm.append(mm)
	_index_tracks()
	_build_steam()


## Bahnen in Stücke teilen und in ein Raster einsortieren
func _index_tracks() -> void:
	var pts := terrain.track_pts
	for k in terrain.track_kind.size():
		var s := 0.0
		var s0 := 0.0
		var i0 := terrain.track_start[k]
		var i1 := terrain.track_start[k + 1]
		var first := i0
		for i in range(i0 + 1, i1):
			s += Vector2(pts[2 * i] - pts[2 * i - 2], pts[2 * i + 1] - pts[2 * i - 1]).length()
			if s - s0 >= CHUNK or i == i1 - 1:
				var mid := (Vector2(pts[2 * first], pts[2 * first + 1]) + Vector2(pts[2 * i], pts[2 * i + 1])) * 0.5
				var key := Vector2i((mid / 12000.0).floor())
				if not _grid.has(key):
					_grid[key] = []
				(_grid[key] as Array).append(_chunks.size())
				_chunks.append([mid, terrain.track_kind[k], k, s0, s, first])
				first = i
				s0 = s


func _process(dt: float) -> void:
	if terrain == null or not enabled:
		return
	_t += dt
	_acc += dt
	_near_t -= dt
	_mat.set_shader_parameter("age", _acc)
	_steam_mat.set_shader_parameter("wind", wind)
	if _acc < STEP and _near_t > 0.0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := Vector2(cam.global_position.x, cam.global_position.z)
	if _near_t <= 0.0:
		_near_t = 2.0
		_near.clear()
		var ck := Vector2i((c / 12000.0).floor())
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for i in _grid.get(ck + Vector2i(dx, dz), []):
					var ch: Array = _chunks[i]
					if (ch[0] as Vector2).distance_to(c) < [CAR_RANGE, TRAIN_RANGE, SHIP_RANGE][ch[1]] + CHUNK:
						_near.append(ch)
	_acc = 0.0
	_mat.set_shader_parameter("age", 0.0)
	var n := [0, 0, 0]
	for ch in _near:
		_fill(ch, n)
	for k in 3:
		_mm[k].visible_instance_count = n[k]


## Fahrzeuge eines Bahnstücks setzen
func _fill(ch: Array, n: Array) -> void:
	var kind: int = ch[1]
	var track: int = ch[2]
	if kind == 0:
		_place(ch, n, 0, 62.0, 33.0, 1.0, track)
	elif kind == 1:
		# Züge: Lok und Wagen im Abstand von 26 m, alle 7 km, jede Bahn mit eigenem Versatz
		var cars := 5 + track % 5
		for w in cars:
			_place(ch, n, 1, 7000.0, 38.0, 1.0, track, w * 26.5)
	else:
		_place(ch, n, 2, 2600.0, 4.2, 1.0, track)
		_place(ch, n, 2, 3300.0, 3.0, -1.0, track + 5000)


func _place(ch: Array, n: Array, layer: int, gap: float, v: float, way: float, seed_val: int, lag := 0.0) -> void:
	var mm := _mm[layer]
	var pts := terrain.track_pts
	var s0: float = ch[3]
	var s1: float = ch[4]
	# Fahrzeug k steht bei k * gap + way * v * t + Versatz
	var off := fposmod(seed_val * 977.0, gap) + way * v * _t - lag
	var k := ceili((s0 - off) / gap)
	var i: int = ch[5]
	var a := Vector2(pts[2 * i], pts[2 * i + 1])
	var b := Vector2(pts[2 * i + 2], pts[2 * i + 3])
	var acc := s0
	var seg := a.distance_to(b)
	while true:
		var jit := 0.0
		if layer == 0:
			jit = (Terrain.field_hash(k, seed_val) - 0.5) * gap * 0.9
		var s := k * gap + off + jit
		if k * gap + off >= s1:
			return
		s = clampf(s, s0, s1)
		if s < acc:
			s = acc
		while s > acc + seg and acc + seg < s1 - 0.01:
			acc += seg
			i += 1
			a = b
			b = Vector2(pts[2 * i + 2], pts[2 * i + 3])
			seg = a.distance_to(b)
		if n[layer] >= mm.instance_count:
			return
		var h := Terrain.field_hash(k * 7 + 1, seed_val)
		if layer == 0 and h > 0.86:
			k += 1      # Lücken im Verkehr
			continue
		var d := (b - a) / maxf(seg, 0.01)
		var side := Vector2(-d.y, d.x)
		var p := a + d * (s - acc)
		var size := Vector3(1.9, 1.5, 4.6)
		var col := Color.from_hsv(h * 5.0 - floorf(h * 5.0), 0.55 if h < 0.35 else 0.05, 0.25 + 0.7 * fposmod(h * 13.0, 1.0))
		var lift := 1.7
		if layer == 0:
			var truck := h > 0.7
			p += side * (3.2 if truck else (-0.8 if h > 0.35 else 3.0))
			if truck:
				size = Vector3(2.5, 3.8, 15.0)
		elif layer == 1:
			size = Vector3(3.0, 3.9, 25.0)
			lift = 1.9
			col = Color(0.80, 0.08, 0.08) if seed_val % 3 != 0 else (Color(0.90, 0.91, 0.92) if seed_val % 2 == 0 else Color(0.35, 0.38, 0.42))
		else:
			p += side * 26.0 * way * (0.35 if s1 - s0 < 1.0 else 1.0)
			size = Vector3(10.0, 6.0, 95.0)
			lift = 1.2
			col = Color(0.20, 0.24, 0.32) if h < 0.5 else Color(0.36, 0.16, 0.13)
		var fw := Vector3(d.x, 0, d.y) * way
		var y0 := terrain.height_at(p.x, p.y)
		var y1 := terrain.height_at(p.x + d.x * 20.0, p.y + d.y * 20.0)
		var vel := Vector3(d.x * v * way, (y1 - y0) / 20.0 * v * way, d.y * v * way)
		var bas := Basis(Vector3(-fw.z, 0, fw.x) * size.x, Vector3.UP * size.y, -fw * size.z)
		mm.set_instance_transform(n[layer], Transform3D(bas, Vector3(p.x, y0 + lift + (size.y * 0.5 if layer < 2 else 0.0), p.y)))
		mm.set_instance_color(n[layer], col)
		mm.set_instance_custom_data(n[layer], Color(vel.x, vel.y, vel.z, 0))
		n[layer] += 1
		k += 1


## Binnenschiff in Einheitsgröße (Rumpf, Ladung, Steuerhaus achtern), Bug bei -Z
func _ship_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in [[Vector3(1, 0.4, 0.86), Vector3(0, 0.2, 0.07)], [Vector3(0.6, 0.4, 0.12), Vector3(0, 0.2, -0.42)],
			[Vector3(0.74, 0.24, 0.62), Vector3(0, 0.5, -0.05)], [Vector3(0.8, 0.75, 0.1), Vector3(0, 0.75, 0.42)]]:
		var b := BoxMesh.new()
		b.size = part[0]
		st.append_from(b, 0, Transform3D(Basis(), part[1]))
	return st.commit()


## Dampf über Kühltürmen: je Turm eine Säule aus Ballen, Aufstieg und Drift im Shader
func _build_steam() -> void:
	_steam_mat = ShaderMaterial.new()
	_steam_mat.shader = load("res://shaders/steam.gdshader")
	const PUFFS := 18
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 8
	ball.rings = 4
	var list := terrain.cooling_towers
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = ball
	mm.instance_count = list.size() * PUFFS
	for i in list.size():
		var c: Array = list[i]
		for k in PUFFS:
			var top := Vector3(c[0], terrain.height_at(c[0], c[1]) + float(c[2]), c[1])
			mm.set_instance_transform(i * PUFFS + k, Transform3D(Basis().scaled(Vector3.ONE * float(c[3]) * 0.30), top))
			mm.set_instance_color(i * PUFFS + k, Color(float(k) / PUFFS, fmod(i * 0.37 + k * 0.61, 1.0), 0, 1))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _steam_mat
	mi.custom_aabb = AABB(Vector3(-Terrain.HALF, -500, -Terrain.HALF), Vector3(Terrain.SIZE, 3000, Terrain.SIZE))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
