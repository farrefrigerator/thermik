class_name WorldBuilder
extends Node3D
## Baut aus den Geländedaten die sichtbare Welt. Das Gelände besteht aus flachen Gittern,
## die der Shader mit der Höhentextur verformt. Straßen, Häuser und Wald entstehen
## kachelweise um die Kamera (in Nebenthreads) und verschwinden dahinter wieder.

const CHUNK := 8000.0
const CHUNKS := int(Terrain.SIZE / CHUNK)

var terrain: Terrain
var labels: PlaceLabels                ## Namen in der Landschaft
var windsocks: Array[Node3D] = []
var terrain_material: ShaderMaterial   ## auch für Wolkenschatten
var traffic: Traffic                   ## Autos, Züge, Schiffe, Dampf


func build(t: Terrain) -> void:
	terrain = t
	_build_terrain()
	_build_outer_ground()
	_build_airfields()
	_build_wind_turbines()
	_build_layers()
	_build_landmarks()
	_build_grass()
	labels = PlaceLabels.new()
	add_child(labels)
	labels.build(t)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.build(t)


# ------------------------------------------------------------------
# Gelände
# ------------------------------------------------------------------

const LOD_NEAR := 13000.0     ## bis zu dieser Entfernung (Kachelmitte) volle Auflösung
const LOD_STEP := 4            ## grobe Kacheln: jeder vierte Gitterpunkt

var _near_chunks: Array[MeshInstance3D] = []
var _far_chunks: Array[MeshInstance3D] = []
var _airfield_mats: Array[StandardMaterial3D] = []
var _outer_mat: StandardMaterial3D
var tree_range := 7000.0        ## Bäume sichtbar bis (Grafikstufe)
var look := -1                  ## Grafikstil: 0 klassisch, 1 Low-Poly (-1: noch nicht gesetzt)


func _build_terrain() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("height_tex", terrain.height_texture())
	mat.set_shader_parameter("cover_tex", terrain.cover_texture())
	terrain_material = mat
	var per := int(CHUNK / terrain.cell)
	var fine := _grid_mesh(per, 1)
	var coarse := _grid_mesh(per, LOD_STEP)
	for cj in CHUNKS:
		for ci in CHUNKS:
			var org := Vector3(-Terrain.HALF + ci * CHUNK, 0.0, -Terrain.HALF + cj * CHUNK)
			# Höhenbereich der Kachel (grob abgetastet) für die Sichtprüfung
			var lo := INF
			var hi := -INF
			for j in range(0, per + 1, 8):
				for i in range(0, per + 1, 8):
					var h := terrain.heights[(cj * per + j) * (terrain.res + 1) + ci * per + i]
					lo = minf(lo, h)
					hi = maxf(hi, h)
			var box := AABB(Vector3(0, lo - 250.0, 0), Vector3(CHUNK, hi - lo + 500.0, CHUNK))
			for far in 2:
				var mi := MeshInstance3D.new()
				mi.mesh = coarse if far == 1 else fine
				mi.material_override = mat
				mi.position = org
				mi.custom_aabb = box
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
				if far == 1:
					# ohne Toleranz umschalten: sonst fehlen im Grenzbereich beide Stufen
					mi.visibility_range_begin = LOD_NEAR
					_far_chunks.append(mi)
				else:
					mi.visibility_range_end = LOD_NEAR
					_near_chunks.append(mi)


## Flaches Gitter einer Kachel (Schrittweite step) mit Schürze am Rand (UV.x = 1).
## Dreiecke wie in Terrain.height_at: Diagonale von (i,j) nach (i+1,j+1).
func _grid_mesh(per: int, step: int) -> ArrayMesh:
	var w := per / step + 1
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in w:
		for i in w:
			verts.append(Vector3(i * step * terrain.cell, 0.0, j * step * terrain.cell))
			uvs.append(Vector2.ZERO)
	for j in w - 1:
		for i in w - 1:
			var a := j * w + i
			idx.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
	var border: Array[int] = []
	for i in w:
		border.append(i)
	for j in range(1, w):
		border.append(j * w + w - 1)
	for i in range(w - 2, -1, -1):
		border.append((w - 1) * w + i)
	for j in range(w - 2, 0, -1):
		border.append(j * w)
	border.append(0)
	var base := verts.size()
	for k in border:
		verts.append(verts[k])
		uvs.append(Vector2(1.0, 0.0))
	for k in border.size() - 1:
		var a := border[k]
		var b := border[k + 1]
		idx.append_array([a, b, base + k + 1, a, base + k + 1, base + k, a, base + k + 1, b, a, base + k, base + k + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Umland außerhalb der Karte, damit der Horizont nicht abreißt (verschwindet im Dunst)
func _build_outer_ground() -> void:
	_outer_mat = MeshKit.material(Color(0.47, 0.57, 0.36), 1.0)
	var far := 80000.0
	var h := Terrain.HALF
	for r in [Rect2(-h - far, -h - far, 2.0 * (h + far), far), Rect2(-h - far, h, 2.0 * (h + far), far),
			Rect2(-h - far, -h, far, 2.0 * h), Rect2(h, -h, far, 2.0 * h)]:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = r.size
		mi.mesh = pm
		mi.position = Vector3(r.position.x + r.size.x * 0.5, 15.0, r.position.y + r.size.y * 0.5)
		mi.material_override = _outer_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Grafikstil umschalten (auch im Flug). shadows: Berge, Bäume und Häuser werfen Schatten
func set_look(l: int, shadows: bool) -> void:
	var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l == 1 and shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in _near_chunks:
		c.cast_shadow = cast
	_forest.set_cast(cast)
	_houses.set_cast(cast)
	_objects.set_cast(cast)
	if l == look:
		return
	look = l
	terrain_material.set_shader_parameter("lowpoly", l == 1)
	_airfield_mats[0].albedo_color = Color(0.40, 0.52, 0.24) if l == 1 else Color(0.5, 0.66, 0.36)
	_airfield_mats[1].albedo_color = Color(0.52, 0.62, 0.32) if l == 1 else Color(0.62, 0.74, 0.46)
	_outer_mat.albedo_color = Color(0.42, 0.45, 0.24) if l == 1 else Color(0.47, 0.57, 0.36)
	_line_mat.albedo_color = Color(1, 1, 1) if l == 1 else Color(1.25, 1.25, 1.25)
	_forest.clear()      # sieht je Stil anders aus und entsteht um die Kamera neu


func set_season(season: int) -> void:
	terrain_material.set_shader_parameter("season", season)
	_tree_shader_mat.set_shader_parameter("season", season)
	_grass_mat.set_shader_parameter("season", season)


## Grafikeinstellungen: Detailgrenze des Geländes, Sichtweite, Wald und Häuser
func set_view(lod_near: float, view_end: float, trees: float) -> void:
	for c in _near_chunks:
		c.visibility_range_end = lod_near
	for c in _far_chunks:
		c.visibility_range_begin = lod_near
		c.visibility_range_end = view_end
	tree_range = trees
	_forest.set_reach(trees)
	_houses.set_reach(trees * 0.8)
	_objects.set_reach(trees * 1.15)
	_lines.set_reach(minf(trees * 1.9, view_end))
	_power.set_reach(clampf(trees * 1.3, 8000.0, 11000.0))


# ------------------------------------------------------------------
# Kachelschichten: Wald, Häuser, Linien
# ------------------------------------------------------------------

## Eine Schicht aus Kacheln, die um die Kamera entstehen. Daten rechnet compute(key) im
## Nebenthread (nur lesen!), create(key, data) hängt sie im Hauptthread in die Szene.
class TileLayer extends Node3D:
	var tile := 4000.0
	var reach := 7000.0
	var compute: Callable
	var create: Callable              ## liefert Array[GeometryInstance3D]
	var max_jobs := 2
	var _tiles := {}                  ## Kachel -> Array der Knoten (null: in Arbeit)
	var _jobs := {}                   ## Aufgabe -> [Kachel, Generation, Ergebnis]
	var _gen := 0
	var _cast := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func set_cast(c: int) -> void:
		_cast = c as GeometryInstance3D.ShadowCastingSetting
		for k in _tiles.keys():
			for n in (_tiles[k] if _tiles[k] != null else []):
				n.cast_shadow = _cast

	func set_reach(r: float) -> void:
		reach = r
		for k in _tiles.keys():
			for n in (_tiles[k] if _tiles[k] != null else []):
				n.visibility_range_end = r

	func clear() -> void:
		_gen += 1
		for k in _tiles.keys():
			_drop(k)
		_tiles.clear()

	func _drop(k: Vector2i) -> void:
		for n in (_tiles[k] if _tiles[k] != null else []):
			n.queue_free()
		_tiles.erase(k)

	func update(cam: Vector2, all: bool) -> void:
		var count := ceili(Terrain.SIZE / tile)
		var c := Vector2i(((cam + Vector2.ONE * Terrain.HALF) / tile).floor())
		var span := ceili((reach + tile) / tile)
		var lim := reach + tile * 0.75
		var want: Array[Vector3] = []
		for tj in range(maxi(c.y - span, 0), mini(c.y + span + 1, count)):
			for ti in range(maxi(c.x - span, 0), mini(c.x + span + 1, count)):
				if _tiles.has(Vector2i(ti, tj)):
					continue
				var d := _dist(Vector2i(ti, tj), cam)
				if d <= lim:
					want.append(Vector3(d, ti, tj))
		want.sort()
		for w in want:
			if not all and _jobs.size() >= max_jobs:
				break
			var key := Vector2i(int(w.y), int(w.z))
			_tiles[key] = null
			var job := [key, _gen, null]
			_jobs[WorkerThreadPool.add_task(_run.bind(job), false, name)] = job
		# weit zurückliegende Kacheln abbauen, sonst wächst der Speicher auf der großen Karte
		for k in _tiles.keys():
			if _tiles[k] != null and _dist(k, cam) > lim + tile * 1.5:
				_drop(k)
		collect(all)

	func _dist(k: Vector2i, cam: Vector2) -> float:
		return (Vector2(k) * tile + Vector2.ONE * (tile * 0.5 - Terrain.HALF)).distance_to(cam)

	func _run(job: Array) -> void:
		job[2] = compute.call(job[0])

	## Fertige Kacheln übernehmen; wait: auf alle warten. Sonst höchstens eine je Bild.
	func collect(wait: bool) -> void:
		for id in _jobs.keys():
			if not wait and not WorkerThreadPool.is_task_completed(id):
				continue
			WorkerThreadPool.wait_for_task_completion(id)
			var job: Array = _jobs[id]
			_jobs.erase(id)
			if job[1] == _gen:
				var nodes: Array = create.call(job[0], job[2])
				for n in nodes:
					n.cast_shadow = _cast
					n.visibility_range_end = reach
					n.visibility_range_end_margin = 400.0
					add_child(n)
				_tiles[job[0]] = nodes
			if not wait:
				return

	func finish() -> void:
		for id in _jobs.keys():
			WorkerThreadPool.wait_for_task_completion(id)
		_jobs.clear()


var _forest := TileLayer.new()
var _houses := TileLayer.new()
var _lines := TileLayer.new()
var _objects := TileLayer.new()   ## einzelne echte Bauwerke
var _power := TileLayer.new()     ## Freileitungen
var _obj_mat: StandardMaterial3D
var _obj_meshes := {}
var _cone: CylinderMesh
var _leaf: SphereMesh
var _tree_mat: Material
var _tree_shader_mat: ShaderMaterial
var _house_mat: ShaderMaterial
var _house_mesh: ArrayMesh
var _block_mesh: ArrayMesh
var _line_mat: StandardMaterial3D
var _cities: Array = []          ## [Ort, Kernradius, Einwohner] für hohe Häuser im Zentrum


func _build_layers() -> void:
	_cone = CylinderMesh.new()
	_cone.top_radius = 0.0
	_cone.bottom_radius = 1.0
	_cone.height = 1.0
	_cone.radial_segments = 6
	_cone.rings = 1
	_leaf = SphereMesh.new()
	_leaf.radius = 1.0
	_leaf.height = 1.0
	_leaf.radial_segments = 6
	_leaf.rings = 3
	_tree_mat = MeshKit.material(Color(0.17, 0.3, 0.16), 0.95)
	_tree_shader_mat = ShaderMaterial.new()
	_tree_shader_mat.shader = load("res://shaders/tree.gdshader")
	_house_mat = ShaderMaterial.new()
	_house_mat.shader = load("res://shaders/house.gdshader")
	_house_mesh = _make_house(true)
	_block_mesh = _make_house(false)
	_obj_meshes = LandmarkModels.series()
	_obj_mat = MeshKit.material(Color.WHITE, 0.9)
	_obj_mat.vertex_color_use_as_albedo = true
	_obj_mat.vertex_color_is_srgb = true
	_line_mat = MeshKit.material(Color.WHITE, 0.9)
	_line_mat.vertex_color_use_as_albedo = true
	_line_mat.vertex_color_is_srgb = true
	for lm in terrain.landmarks:
		if lm.kind == "town" and int(lm.pop) >= 60000:
			_cities.append([Vector2(lm.pos.x, lm.pos.z), 350.0 + 1.5 * sqrt(float(lm.pop)), int(lm.pop)])
	for l in [[_forest, "Wald", 4000.0, _forest_data, _forest_nodes, 3], [_houses, "Häuser", 2000.0, _house_data, _house_nodes, 2],
			[_objects, "Bauwerke", Places.OBJ_TILE, _object_data, _object_nodes, 2],
			[_lines, "Linien", Terrain.TILE, _line_data, _line_nodes, 2],
			[_power, "Stromleitungen", Terrain.TILE, terrain.power.tile_data, terrain.power.tile_nodes, 1]]:
		var tl: TileLayer = l[0]
		tl.name = l[1]
		tl.tile = l[2]
		tl.compute = l[3]
		tl.create = l[4]
		tl.max_jobs = l[5]
		add_child(tl)


## Aus dem Spiel regelmäßig aufrufen. all = alle fehlenden Kacheln in Reichweite sofort.
var _grass: MultiMeshInstance3D
var _grass_mat: ShaderMaterial
var grass_on := true

const GRASS_N := 200              ## Büschel je Kante des Rasters
const GRASS_EXTENT := 300.0       ## m


## Gras im Nahbereich (siehe shaders/grass.gdshader)
func _build_grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := TAU * k / 5.0
		var o := Vector3(cos(a), 0.0, sin(a)) * 0.28
		var side := Vector3(-sin(a), 0.0, cos(a)) * 0.16
		st.add_vertex(o * 0.5 - side)
		st.add_vertex(o * 0.5 + side)
		st.add_vertex(o * 1.6 + Vector3.UP * (0.75 + 0.25 * (k % 2)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = GRASS_N * GRASS_N
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in GRASS_N * GRASS_N:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color((i % GRASS_N + rng.randf()) / GRASS_N, (i / GRASS_N + rng.randf()) / GRASS_N, rng.randf(), rng.randf()))
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = load("res://shaders/grass.gdshader")
	_grass_mat.set_shader_parameter("height_tex", terrain_material.get_shader_parameter("height_tex"))
	_grass_mat.set_shader_parameter("cover_tex", terrain_material.get_shader_parameter("cover_tex"))
	_grass_mat.set_shader_parameter("extent", GRASS_EXTENT)
	_grass = MultiMeshInstance3D.new()
	_grass.multimesh = mm
	_grass.material_override = _grass_mat
	_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass.custom_aabb = AABB(Vector3(-130000, -500, -130000), Vector3(260000, 4000, 260000))
	_grass.visible = false
	add_child(_grass)


## Gras läuft mit der Kamera mit, ab 150 m Höhe ist es unsichtbar und abgeschaltet
func update_grass(cam: Vector3) -> void:
	if _grass == null:
		return
	_grass.visible = grass_on and cam.y - terrain.height_at(cam.x, cam.z) < 150.0
	if not _grass.visible:
		return
	_grass_mat.set_shader_parameter("center", Vector2(cam.x, cam.z))
	var af := terrain.nearest_airfield(Vector2(cam.x, cam.z))
	if not af.is_empty():
		var h := deg_to_rad(float(af.heading))
		_grass_mat.set_shader_parameter("strip", Vector4(af.pos.x, af.pos.z, sin(h), cos(h)))
		_grass_mat.set_shader_parameter("strip_size", Vector2(45.0, float(af.length)))


func update_forest(cam: Vector3, all := false) -> void:
	var c := Vector2(cam.x, cam.z)
	for l in [_lines, _objects, _houses, _forest, _power]:
		l.update(c, all)


func _process(_dt: float) -> void:
	for l in [_lines, _objects, _houses, _forest, _power]:
		l.collect(false)
	if _shadow_job >= 0 and WorkerThreadPool.is_task_completed(_shadow_job):
		_finish_shadows()


func _exit_tree() -> void:
	# keine Aufgabe darf den Weltaufbau überleben
	for l in [_lines, _objects, _houses, _forest, _power]:
		l.finish()
	if _shadow_job >= 0:
		WorkerThreadPool.wait_for_task_completion(_shadow_job)
		_shadow_job = -1


func _near_airfield(x: float, z: float, r: float) -> bool:
	for af in terrain.airfields:
		if absf(af.pos.x - x) < r and absf(af.pos.z - z) < r and Vector2(af.pos.x - x, af.pos.z - z).length() < r:
			return true
	return false


# ---------------- Wald ----------------

## Bäume einer Kachel als Instanzpuffer: [Nadelbäume, Laubbäume] (Nebenthread)
func _forest_data(key: Vector2i) -> Array:
	var style := maxi(look, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.seed_value * 17 + 3 + key.x * 1009 + key.y * 7919
	var spacing := 40.0 if style == 1 else 75.0
	var jitter := spacing * 0.42
	var bufs: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	var x0 := -Terrain.HALF + key.x * _forest.tile
	var z0 := -Terrain.HALF + key.y * _forest.tile
	var n := int(_forest.tile / spacing)
	for i in n:
		for j in n:
			var px := x0 + i * spacing + rng.randf_range(-jitter, jitter)
			var pz := z0 + j * spacing + rng.randf_range(-jitter, jitter)
			var f := terrain.forest_amount(px, pz)
			var dice := rng.randf()
			var hedge := false
			if f <= 0.45 or dice >= f:
				# Low-Poly: einzelne Bäume in Hecken, Gärten und Parks
				if style != 1 or f > 0.45 or dice > 0.30 or terrain.is_water(px, pz):
					continue
				var town := terrain.urban_amount(px, pz)
				hedge = (town > 0.3 and dice < 0.10) or (town <= 0.3 and terrain.field_cell(px, pz).z < 9.0 and terrain.cover_at(px, pz, 3) < 0.1)
				if not hedge:
					continue
			if terrain._on_airfield(px, pz):
				continue
			var h := terrain.height_at(px, pz)
			if terrain.normal_at(px, pz).y <= 0.72:
				continue
			var s := rng.randf_range(10.0, 20.0)
			var w := s * 0.38
			var kind := 0
			if style == 1:
				# unten Laubwald, in den Mittelgebirgen überwiegend Fichte
				kind = 0 if not hedge and rng.randf() < 0.15 + 0.7 * smoothstep(220.0, 600.0, h) else 1
				if hedge:
					s *= rng.randf_range(0.4, 0.75)
				if kind == 1:
					w = s * (rng.randf_range(0.5, 0.65) if hedge else rng.randf_range(0.85, 1.25))
				else:
					s *= 1.25
			var a := rng.randf() * TAU
			var c := cos(a) * w
			var d := sin(a) * w
			bufs[kind].append_array([c, 0.0, d, px, 0.0, s, 0.0, h + s * 0.5 - 1.0, -d, 0.0, c, pz,
					rng.randf(), rng.randf(), float(kind), 1.0])
	return bufs


func _forest_nodes(_key: Vector2i, bufs: Array) -> Array:
	return _multis(bufs, [_cone, _leaf], _tree_shader_mat if look == 1 else _tree_mat)


func _multis(bufs: Array, meshes: Array, mat: Material) -> Array:
	var out := []
	for kind in bufs.size():
		var buf: PackedFloat32Array = bufs[kind]
		if buf.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[kind]
		mm.instance_count = buf.size() / 16
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		out.append(mmi)
	return out


# ---------------- Häuser ----------------

const BLOCK := 400.0            ## Quartier mit eigener Straßenrichtung

## Häuser einer Kachel: [Häuser mit Satteldach, Blöcke mit Flachdach] (Nebenthread)
func _house_data(key: Vector2i) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain.seed_value * 31 + key.x * 4001 + key.y * 7
	var gable := PackedFloat32Array()
	var flat := PackedFloat32Array()
	var x0 := -Terrain.HALF + key.x * _houses.tile
	var z0 := -Terrain.HALF + key.y * _houses.tile
	var near_cities := _cities.filter(func(c: Array) -> bool: return (c[0] as Vector2).distance_to(Vector2(x0, z0)) < float(c[1]) + 3500.0)
	var taken := _occupied(key)
	var n := int(_houses.tile / BLOCK)
	for bi in n:
		for bj in n:
			var mid := Vector2(x0 + (bi + 0.5) * BLOCK, z0 + (bj + 0.5) * BLOCK)
			var town := 0.0
			for d in [Vector2.ZERO, Vector2(-130, -130), Vector2(130, -130), Vector2(-130, 130), Vector2(130, 130)]:
				town = maxf(town, terrain.urban_amount(mid.x + d.x, mid.y + d.y))
			var ang := rng.randf() * PI
			var ax := Vector2(cos(ang), sin(ang))
			var ay := Vector2(-ax.y, ax.x)
			if town > 0.2:
				# Straßen alle 84 m, beidseits eine Häuserzeile
				var v := -BLOCK * 0.6
				while v < BLOCK * 0.6:
					for side in [-15.0, 15.0]:
						var u := -BLOCK * 0.6 + rng.randf() * 10.0
						while u < BLOCK * 0.6:
							var p: Vector2 = mid + ax * u + ay * (v + side)
							u += rng.randf_range(17.0, 27.0)
							if absf(p.x - mid.x) > BLOCK * 0.5 or absf(p.y - mid.y) > BLOCK * 0.5:
								continue
							if rng.randf() > terrain.urban_amount(p.x, p.y) * 1.15 - 0.1 or terrain.cover_at(p.x, p.y, 2) > 0.1:
								continue
							if taken.has(Vector2i((p / OCC).floor())):
								continue
							var core := 0.0
							var pop := 0
							for c in near_cities:
								var k := 1.0 - (c[0] as Vector2).distance_to(p) / float(c[1])
								if k > core:
									core = k
									pop = c[2]
							var h := terrain.height_at(p.x, p.y)
							if core > 0.0 and rng.randf() < 0.35 + core:
								# Innenstadt: Blöcke, in Großstädten einzelne Hochhäuser
								var hh := rng.randf_range(12.0, 22.0)
								if pop > 250000 and rng.randf() < 0.012 * core * core:
									hh = rng.randf_range(40.0, 85.0)
								_push(flat, p, ang, h, Vector3(rng.randf_range(16.0, 24.0), hh, rng.randf_range(13.0, 17.0)), rng, 0.0)
								u += 4.0
							else:
								_push(gable, p, ang + (PI * 0.5 if rng.randf() < 0.3 else 0.0), h, Vector3(rng.randf_range(9.0, 15.0), rng.randf_range(7.0, 10.5), rng.randf_range(8.0, 11.0)), rng, 0.0)
					v += 84.0
	return [gable, flat]


func _push(buf: PackedFloat32Array, p: Vector2, ang: float, h: float, size: Vector3, rng: RandomNumberGenerator, ind: float) -> void:
	var c := cos(ang)
	var s := sin(ang)
	buf.append_array([c * size.x, 0.0, -s * size.z, p.x, 0.0, size.y, 0.0, h - 1.0, s * size.x, 0.0, c * size.z, p.y,
			rng.randf(), rng.randf(), ind, 1.0])


const OCC := 16.0               ## Raster (m), in dem echte Gebäude den Platz belegen

## Rasterfelder dieser Häuserkachel, auf denen schon ein echtes Bauwerk steht
func _occupied(key: Vector2i) -> Dictionary:
	var out := {}
	var ob := terrain.places.objects()
	var r := terrain.places.object_range(key.x / 2, key.y / 2)     # Häuserkachel = 1/4 Bauwerkskachel
	for i in range(r.x, r.y):
		var o := i * 7
		var kind := int(ob[o])
		if kind == Places.Obj.BRIDGE or kind == Places.Obj.DAM:
			continue
		var ax := Vector2(cos(ob[o + 3]), sin(ob[o + 3]))
		var ay := Vector2(-ax.y, ax.x)
		var hw := ob[o + 4] * 0.5 + 7.0
		var hd := ob[o + 5] * 0.5 + 7.0
		var u := -hw
		while u <= hw:
			var v := -hd
			while v <= hd:
				out[Vector2i(((Vector2(ob[o + 1], ob[o + 2]) + ax * u + ay * v) / OCC).floor())] = true
				v += OCC * 0.7
			u += OCC * 0.7
	return out


func _house_nodes(_key: Vector2i, bufs: Array) -> Array:
	return _multis(bufs, [_house_mesh, _block_mesh], _house_mat)


## Einheitshaus (1 x 1 x 1, Fuß bei y = 0); UV.x = 1 markiert Dachflächen
func _make_house(gable: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := 0.62 if gable else 1.0
	var c := [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]
	var quad := func(a: Vector3, b: Vector3, d: Vector3, f: Vector3, roof: float) -> void:
		var nn := (b - a).cross(d - a).normalized()
		for v in [a, d, b, a, f, d]:
			st.set_normal(nn)
			st.set_uv(Vector2(roof, 0))
			st.add_vertex(v)
	var up := Vector3(0, e, 0)
	for k in 4:
		var a: Vector3 = c[k]
		var b: Vector3 = c[(k + 1) % 4]
		quad.call(b, a, a + up, b + up, 0.0)
	if gable:
		var r0 := Vector3(-0.54, 1, 0)
		var r1 := Vector3(0.54, 1, 0)
		quad.call(Vector3(0.54, e - 0.04, -0.56), Vector3(-0.54, e - 0.04, -0.56), r0, r1, 1.0)
		quad.call(Vector3(-0.54, e - 0.04, 0.56), Vector3(0.54, e - 0.04, 0.56), r1, r0, 1.0)
		for x in [-0.5, 0.5]:
			var t := [Vector3(x, e, -0.5), Vector3(x, e, 0.5), Vector3(x, 1, 0)]
			if x < 0.0:
				t.reverse()
			for v in t:
				st.set_normal(Vector3(signf(x), 0, 0))
				st.set_uv(Vector2.ZERO)
				st.add_vertex(v)
	else:
		quad.call(c[1] + up, c[0] + up, c[3] + up, c[2] + up, 1.0)
	return st.commit()


# ---------------- Einzelne Bauwerke ----------------

## Echte Gebäude, Kirchen, Burgen, Brücken einer Kachel als Instanzpuffer je Modell (Nebenthread)
func _object_data(key: Vector2i) -> Dictionary:
	var bufs := {}
	var ob := terrain.places.objects()
	var r := terrain.places.object_range(key.x, key.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = key.x * 911 + key.y * 13
	var put := func(kind: String, p: Vector2, ang: float, y: float, size: Vector3, col: Color, tilt := 0.0) -> void:
		if not bufs.has(kind):
			bufs[kind] = PackedFloat32Array()
		var b := Basis(Vector3.UP, -ang) * Basis(Vector3.BACK, tilt) * Basis().scaled(size)
		bufs[kind].append_array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, y, b.x.z, b.y.z, b.z.z, p.y, col.r, col.g, col.b, 1.0])
	for i in range(r.x, r.y):
		var o := i * 7
		var kind := int(ob[o])
		var p := Vector2(ob[o + 1], ob[o + 2])
		var ang := ob[o + 3]
		var w := ob[o + 4]
		var d := ob[o + 5]
		var ht := ob[o + 6]
		var y := terrain.height_at(p.x, p.y)
		# am Hang steht das Gebäude auf dem tiefsten Punkt seines Grundrisses
		var ax := Vector2(cos(ang), sin(ang))
		if kind <= Places.Obj.CHURCH:
			for q in [ax * w * 0.4, -ax * w * 0.4]:
				y = minf(y, terrain.height_at(p.x + q.x, p.y + q.y))
		var tint := Color.WHITE * rng.randf_range(0.88, 1.06)
		match kind:
			Places.Obj.HALL:
				put.call("hall", p, ang, y - 1.0, Vector3(w, ht + 1.0, d), Color(rng.randf(), rng.randf(), 1.0 if ht < 12.5 else 0.0))
			Places.Obj.BARN:
				put.call("barn", p, ang, y - 1.0, Vector3(w, ht + 2.0, d), Color(rng.randf() * 0.7, rng.randf(), 0.0))
			Places.Obj.CHURCH:
				if d > w:
					ang += PI * 0.5
					var t := w
					w = d
					d = t
				if cos(ang) < 0.0:
					ang += PI                       # Turm im Westen
				put.call("church", p, ang, y - 1.0, Vector3(w, ht + 1.0, clampf(d, w * 0.25, w * 0.6)), tint)
			Places.Obj.CASTLE:
				put.call("castle", p, ang, y - 1.5, Vector3(w, clampf(w * 0.6, 26.0, 44.0), maxf(d, w * 0.6)), tint)
			Places.Obj.PALACE:
				put.call("palace", p, ang, y - 1.0, Vector3(w, clampf(w * 0.36, 17.0, 32.0), maxf(d, w * 0.55)), tint)
				# Wasserschloss: im flachen Land mit Gräfte, wenn die Karte dort nicht schon Wasser hat
				var wet := 0.0
				for q in [ax * w * 0.8, -ax * w * 0.8, ax.orthogonal() * w * 0.7, -ax.orthogonal() * w * 0.7]:
					wet = maxf(wet, terrain.cover_at(p.x + q.x, p.y + q.y, 2))
				if wet < 0.3 and y < 140.0 and terrain.gradient(p.x, p.y, 60.0).length() < 0.02:
					put.call("moat", p, ang, y - 0.7, Vector3(w + 34.0, 1.1, maxf(d, w * 0.55) + 34.0), Color.WHITE)
			Places.Obj.RUIN:
				put.call("ruin", p, ang, y - 1.0, Vector3(w, 22.0, maxf(d, w * 0.6)), tint)
			Places.Obj.MONASTERY:
				put.call("monastery", p, ang, y - 1.0, Vector3(w, 38.0, maxf(d, w * 0.7)), tint)
			Places.Obj.MILL:
				put.call("mill", p, 0.6, y, Vector3(26, 30, 26), tint)
			Places.Obj.WATERTOWER:
				put.call("watertower", p, 0.0, y - 0.5, Vector3(14, ht, 14), tint)
			Places.Obj.TOWER:
				if ht >= 60.0:
					put.call("tv", p, 0.0, y - 0.5, Vector3(ht * 0.14, ht, ht * 0.14), tint)
				else:
					put.call("lookout", p, 0.0, y - 0.5, Vector3(7.5, ht, 7.5), tint)
			Places.Obj.MAST:
				put.call("mast", p, 0.0, y - 0.5, Vector3(4.0, ht, 4.0), Color.WHITE)
			Places.Obj.STADIUM:
				if d > w:
					ang += PI * 0.5
					var t2 := w
					w = d
					d = t2
				put.call("arena" if ht > 10.0 else "field", p, ang, y, Vector3(w, 22.0 if ht > 10.0 else 7.0, d), Color.WHITE)
			Places.Obj.BRIDGE:
				# Fahrbahn zwischen den Ufern, über Wasser hoch genug für Schiffe; Pfeiler alle 55 m
				var a := p - ax * w * 0.5
				var b := p + ax * w * 0.5
				var ya := terrain.height_at(a.x, a.y) + 1.0
				var yb := terrain.height_at(b.x, b.y) + 1.0
				var over := terrain.is_water(p.x, p.y)
				var lift := maxf(y + (11.0 if over else 5.0) - (ya + yb) * 0.5, 0.0)
				var ym := (ya + yb) * 0.5 + lift
				put.call("block", p, ang, ym, Vector3(w, 2.4, d), tint, atan2(yb - ya, w))
				var piers := int(w / 55.0)
				for k in range(1, piers):
					var q := a.lerp(b, float(k) / piers)
					var gy := terrain.height_at(q.x, q.y) - 3.0
					var top := lerpf(ya, yb, float(k) / piers) + lift
					if top - gy > 2.0:
						put.call("block", q, ang, gy, Vector3(4.0, top - gy, d * 0.7), tint)
				if over and w > 380.0:
					for k in [0.33, 0.67]:            # große Rheinbrücken: Pylone
						var q := a.lerp(b, k)
						put.call("block", q, ang, terrain.height_at(q.x, q.y) - 3.0, Vector3(6.0, 62.0, 6.0), tint)
			Places.Obj.DAM:
				var hi := y
				for q in [ax * w * 0.45, -ax * w * 0.45]:
					hi = maxf(hi, terrain.height_at(p.x + q.x, p.y + q.y))
				put.call("block", p, ang, y - 25.0, Vector3(w, minf(hi - y, 40.0) + 27.0, d), tint)
	return bufs


func _object_nodes(_key: Vector2i, bufs: Dictionary) -> Array:
	var out := []
	for kind in bufs.keys():
		if kind == "hall":
			out.append_array(_multis([bufs[kind]], [_block_mesh], _house_mat))
		elif kind == "barn":
			out.append_array(_multis([bufs[kind]], [_house_mesh], _house_mat))
		else:
			out.append_array(_multis([bufs[kind]], [_obj_meshes[kind]], _obj_mat))
	return out


# ---------------- Straßen, Bahnen, Flüsse ----------------

const LINE_STYLE := {              ## Breite (m), Höhe über Grund, Farbe
	Terrain.Line.MOTORWAY: [13.0, 1.5, Color(0.47, 0.47, 0.49)],
	Terrain.Line.TRUNK: [9.0, 1.4, Color(0.50, 0.49, 0.47)],
	Terrain.Line.PRIMARY: [7.5, 1.3, Color(0.54, 0.53, 0.50)],
	Terrain.Line.RAIL: [5.0, 1.6, Color(0.33, 0.28, 0.25)],
	Terrain.Line.RIVER: [14.0, 0.9, Color(0.16, 0.33, 0.46)],
	Terrain.Line.CANAL: [36.0, 1.0, Color(0.16, 0.34, 0.47)],
}

func _line_data(key: Vector2i) -> Array:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for l in terrain.tile_lines(key.x, key.y):
		var style: Array = LINE_STYLE[l[0]]
		var half: float = style[0] * 0.5
		var src: PackedVector2Array = l[1]
		var pts := PackedVector2Array()
		for k in src.size() - 1:
			var n := maxi(int(src[k].distance_to(src[k + 1]) / 40.0), 1)
			for m in n:
				pts.append(src[k].lerp(src[k + 1], float(m) / n))
		pts.append(src[src.size() - 1])
		var base := verts.size()
		for k in pts.size():
			var t := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized().orthogonal() * half
			for q in [pts[k] + t, pts[k] - t]:
				verts.append(Vector3(q.x, terrain.height_at(q.x, q.y) + float(style[1]), q.y))
				cols.append(style[2])
			if k > 0:
				# breite Flüsse und Seen zeichnet schon das Gelände
				if int(l[0]) >= Terrain.Line.RIVER and terrain.is_water(pts[k].x, pts[k].y) and terrain.is_water(pts[k - 1].x, pts[k - 1].y):
					continue
				var o := base + 2 * k
				idx.append_array([o - 2, o, o - 1, o - 1, o, o + 1])
	if idx.is_empty():
		return []
	var nrm := PackedVector3Array()
	nrm.resize(verts.size())
	nrm.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


func _line_nodes(_key: Vector2i, arr: Array) -> Array:
	if arr.is_empty():
		return []
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _line_mat
	return [mi]


# ------------------------------------------------------------------
# Flugplätze, Windräder, Wahrzeichen, Beschriftung
# ------------------------------------------------------------------

func _build_airfields() -> void:
	var grass := MeshKit.material(Color(0.5, 0.66, 0.36), 0.9)
	var strip := MeshKit.material(Color(0.62, 0.74, 0.46), 0.9)
	_airfield_mats = [grass, strip]
	for m in _airfield_mats:
		# gemähte Bahnen und Flecken, sonst sieht man über der Piste keine Fahrt
		m.albedo_texture = _mown_texture()
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE / 32.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var boards: Array[Transform3D] = []
	var hangar := MeshKit.material(Color(0.78, 0.78, 0.76), 0.7)
	var roof := MeshKit.material(Color(0.45, 0.32, 0.28), 0.8)
	var orange := MeshKit.material(Color(1.0, 0.45, 0.05), 0.6)
	var asphalt := MeshKit.material(Color(0.36, 0.37, 0.39), 0.85)
	for af in terrain.airfields:
		var root := Node3D.new()
		var first := get_child_count()
		var pos: Vector3 = af.pos
		root.position = pos
		root.rotation.y = -deg_to_rad(float(af.heading))
		add_child(root)
		# Piste (heller Grasstreifen) mit Schwellenmarken
		var rw := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(45.0, 0.3, float(af.length))
		rw.mesh = bm
		rw.material_override = asphalt if af.big else strip
		rw.position = Vector3(0, 0.1, 0)
		root.add_child(rw)
		for e in [-1.0, 1.0]:
			for k in 4:
				var mk := MeshInstance3D.new()
				var mb := BoxMesh.new()
				mb.size = Vector3(3.0, 0.32, 14.0)
				mk.mesh = mb
				mk.material_override = MeshKit.material(Color(0.95, 0.95, 0.92), 0.8)
				mk.position = Vector3(-15.0 + k * 10.0, 0.12, e * (float(af.length) * 0.5 - 20.0))
				root.add_child(mk)
		# Randmarkierung alle 50 m, weiß-rote Reiter wie am Segelflugplatz
		var bl := int(float(af.length) / 100.0)
		for k in range(-bl, bl + 1):
			for sd in [-1.0, 1.0]:
				boards.append(root.transform * Transform3D(Basis.IDENTITY, Vector3(sd * 24.0, 0.25, k * 50.0)))
		var apron := MeshInstance3D.new()
		var ab := BoxMesh.new()
		ab.size = Vector3(110.0, 0.25, 160.0)
		apron.mesh = ab
		apron.material_override = grass
		# Vorfeld und Hallen neben der Piste (die Startaufstellung steht am Pistenanfang)
		apron.position = Vector3(110.0, 0.08, 0)
		root.add_child(apron)
		for k in 2:
			var hg := MeshInstance3D.new()
			var hb := BoxMesh.new()
			hb.size = Vector3(30.0, 9.0, 40.0)
			hg.mesh = hb
			hg.material_override = hangar
			hg.position = Vector3(150.0, 4.5, -40.0 + k * 55.0)
			root.add_child(hg)
			var rf := MeshInstance3D.new()
			var pmh := PrismMesh.new()
			pmh.size = Vector3(32.0, 4.0, 41.0)
			rf.mesh = pmh
			rf.material_override = roof
			rf.position = Vector3(150.0, 11.0, -40.0 + k * 55.0)
			root.add_child(rf)
		# Windsack
		var ws := Node3D.new()
		ws.position = pos + Vector3(0, 0, 0) + (Basis(Vector3.UP, -deg_to_rad(float(af.heading))) * Vector3(70.0, 0, 130.0))
		add_child(ws)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.15
		cm.bottom_radius = 0.15
		cm.height = 8.0
		pole.mesh = cm
		pole.position = Vector3(0, 4.0, 0)
		pole.material_override = hangar
		ws.add_child(pole)
		var sock := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.7
		sc.bottom_radius = 0.3
		sc.height = 4.0
		sock.mesh = sc
		sock.material_override = orange
		sock.rotation = Vector3(PI / 2, 0, 0)
		sock.position = Vector3(0, 7.6, 2.0)
		var sock_pivot := Node3D.new()
		sock_pivot.name = "Pivot"
		ws.add_child(sock_pivot)
		sock_pivot.add_child(sock)
		windsocks.append(ws)
		for k in range(first, get_child_count()):
			for mi in get_child(k).find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).visibility_range_end = 14000.0
	_build_boards(boards)


## Windsäcke und Windräder nach dem aktuellen Wind ausrichten
func _build_boards(at: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var pm := PrismMesh.new()
	pm.size = Vector3(0.9, 0.7, 2.4)
	mm.mesh = pm
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = MeshKit.material(Color(0.96, 0.94, 0.90), 0.8)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static var _mown: ImageTexture = null


## Gemähtes Gras, Kachel 32 m: Mähstreifen von 4 m, Flecken und Halme
static func _mown_texture() -> ImageTexture:
	if _mown:
		return _mown
	const N := 512
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var coarse := PackedFloat32Array()
	for i in 32 * 32:
		coarse.append(rng.randf())
	var data := PackedByteArray()
	data.resize(N * N * 3)
	for y in N:
		for x in N:
			var stripe := 1.0 if (x / 64) % 2 == 0 else 0.90
			var spot := coarse[(y / 16) * 32 + x / 16]
			var v := stripe * (0.86 + 0.16 * spot) * (0.88 + 0.16 * rng.randf())
			var i := (y * N + x) * 3
			data[i] = int(clampf(v * (0.96 + 0.08 * spot), 0.0, 1.0) * 255.0)
			data[i + 1] = int(clampf(v, 0.0, 1.0) * 255.0)
			data[i + 2] = int(clampf(v * 0.94, 0.0, 1.0) * 255.0)
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RGB8, data)
	img.generate_mipmaps()
	_mown = ImageTexture.create_from_image(img)
	return _mown


func update_windsocks(weather: Weather, at := Vector2.ZERO) -> void:
	var w := weather.wind_at(at, 400.0)
	var ang := atan2(w.x, w.y)   # +Z-Achse in Windrichtung drehen
	for ws in windsocks:
		var pv: Node3D = ws.get_node("Pivot")
		pv.rotation.y = ang
	_turbine_mat.set_shader_parameter("yaw", ang)
	_turbine_mat.set_shader_parameter("spin", clampf(weather.wind_2d(100.0).length() / 8.0, 0.1, 1.6))
	traffic.wind = weather.wind_at(at, 200.0)


var _turbine_mat: ShaderMaterial

## Rund 4900 echte Windräder: je 16-km-Kachel ein MultiMesh, Drehung im Shader
func _build_wind_turbines() -> void:
	_turbine_mat = ShaderMaterial.new()
	_turbine_mat.shader = load("res://shaders/turbine.gdshader")
	var mesh := _turbine_mesh()
	var cells := {}
	var w := terrain.wind_turbines
	for i in w.size() / 3:
		var p := Vector2(w[3 * i], w[3 * i + 1])
		var key := Vector2i((p / 16000.0).floor())
		if not cells.has(key):
			cells[key] = PackedFloat32Array()
		var k := w[3 * i + 2] / 100.0
		var buf: PackedFloat32Array = cells[key]
		buf.append_array([k, 0, 0, p.x, 0, k, 0, terrain.height_at(p.x, p.y), 0, 0, k, p.y, fmod(i * 0.618, 1.0), 0, 0, 1])
		cells[key] = buf
	for key in cells.keys():
		var node: MultiMeshInstance3D = _multis([cells[key]], [mesh], _turbine_mat)[0]
		node.visibility_range_end = 32000.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## Turm (UV.x = 0), Gondel (1, dreht in den Wind), Rotorblätter (2, drehen sich); Nabe bei 100 m
func _turbine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(m: Mesh, tr: Transform3D, flag: float) -> void:
		var arr := m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var order: Variant = arr[Mesh.ARRAY_INDEX]
		for i in (order if order != null else range(v.size())):
			st.set_uv(Vector2(flag, 0))
			st.set_normal((tr.basis * n[i]).normalized())
			st.add_vertex(tr * v[i])
	var tower := CylinderMesh.new()
	tower.top_radius = 1.3
	tower.bottom_radius = 2.8
	tower.height = 104.0
	tower.radial_segments = 6
	tower.rings = 1
	tower.cap_bottom = false
	add.call(tower, Transform3D(Basis(), Vector3(0, 48, 0)), 0.0)
	var gondola := BoxMesh.new()
	gondola.size = Vector3(4, 4, 11)
	add.call(gondola, Transform3D(Basis(), Vector3(0, 101, 1)), 1.0)
	for k in 3:
		var b := Basis(Vector3.BACK, TAU * k / 3.0)
		add.call(MeshKit.tapered_box(Vector3(0, 1.5, 0), Vector3(0, 46, 0), Vector2(0.9, 3.4), Vector2(0.4, 0.9), true), Transform3D(b, Vector3(0, 101, -5.5)), 2.0)
	return st.commit()


func _build_landmarks() -> void:
	for lm in terrain.landmarks:
		if lm.kind == "mark":
			_place(LandmarkModels.build(str(lm.model)), lm.pos, 0.0, 26000.0)
	for c in terrain.cooling_towers:
		_place(LandmarkModels.cooling_tower(float(c[2]), float(c[3])), Vector3(c[0], terrain.height_at(c[0], c[1]), c[1]), 0.0, 40000.0)
	for c in terrain.chimneys:
		_place(LandmarkModels.chimney(float(c[2])), Vector3(c[0], terrain.height_at(c[0], c[1]), c[1]), 0.0, 24000.0)


func _place(n: Node3D, pos: Vector3, rot: float, reach: float) -> float:
	n.position = pos
	n.rotation.y = rot
	add_child(n)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = reach
	return pos.y


func show_labels(on: bool) -> void:
	labels.visible = on


## Wolkenschatten als Bild um die Kamera. Früher lief im Gelände-Shader je Bildpunkt eine
## Schleife über 128 Kreise, das kostete fast die halbe Grafikzeit.
const SHADOW_PX := 640
const SHADOW_CELL := 75.0       ## Meter je Bildpunkt (48 km Kantenlänge)

var _shadow_job := -1
var _shadow_out := [PackedByteArray(), Vector2.ZERO]
var _shadow_tex: ImageTexture


func set_cloud_shadows(list: Array[Vector4], cam: Vector2, on: bool) -> void:
	if terrain_material == null:
		return
	if _shadow_job >= 0:
		if not WorkerThreadPool.is_task_completed(_shadow_job):
			return
		_finish_shadows()
	var discs := PackedVector4Array(list) if on else PackedVector4Array()
	var org := ((cam / SHADOW_CELL).floor() - Vector2.ONE * SHADOW_PX * 0.5) * SHADOW_CELL
	_shadow_job = WorkerThreadPool.add_task(_paint_shadows.bind(discs, org), false, "Wolkenschatten")


## Fertiges Bild übernehmen (Bild und Ursprung im selben Augenblick)
func _finish_shadows() -> void:
	WorkerThreadPool.wait_for_task_completion(_shadow_job)
	_shadow_job = -1
	var img := Image.create_from_data(SHADOW_PX, SHADOW_PX, false, Image.FORMAT_R8, _shadow_out[0])
	if _shadow_tex == null:
		_shadow_tex = ImageTexture.create_from_image(img)
		terrain_material.set_shader_parameter("shadow_tex", _shadow_tex)
		terrain_material.set_shader_parameter("shadow_size", SHADOW_PX * SHADOW_CELL)
	else:
		_shadow_tex.update(img)
	terrain_material.set_shader_parameter("shadow_origin", _shadow_out[1])


## Läuft im Nebenthread: weiche Kreise, wo sie sich überlappen zählt der dunklere
func _paint_shadows(discs: PackedVector4Array, org: Vector2) -> void:
	var data := PackedByteArray()
	data.resize(SHADOW_PX * SHADOW_PX)
	for s in discs:
		var cx := (s.x - org.x) / SHADOW_CELL - 0.5
		var cy := (s.y - org.y) / SHADOW_CELL - 0.5
		var r := s.z / SHADOW_CELL
		for y in range(maxi(ceili(cy - r), 0), mini(floori(cy + r) + 1, SHADOW_PX)):
			for x in range(maxi(ceili(cx - r), 0), mini(floori(cx + r) + 1, SHADOW_PX)):
				var d := sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy))
				var v := int(255.0 * clampf(s.w * (1.0 - smoothstep(r * 0.6, r, d)), 0.0, 1.0))
				var i := y * SHADOW_PX + x
				if v > data[i]:
					data[i] = v
	_shadow_out = [data, org]
