class_name PowerLines
extends RefCounted
## Freileitungen (110, 220 und 380 kV) aus OpenStreetMap: Lage, Höhe der Seile, Berührung und
## die Warnung davor. Jeder Punkt einer Leitung ist ein echter Maststandort. Gebaut mit
## tools/map/5_power.py. Bau und Darstellung der Kacheln: _tile_data / _tile_nodes.

const MAST := [28.0, 40.0, 54.0]      ## Masthöhe je Klasse (m)
const LOW := [13.0, 17.0, 21.0]       ## unterstes Seil am Mast (m über Grund)
const ARM := [6.0, 8.5, 13.0]         ## halbe Breite der Traversen (m)
const SAG := 0.022                    ## Durchhang in Feldmitte, Anteil der Spannweite
const CELL := 1000.0                  ## Raster für die Suche in der Nähe
const NAMES := ["110-kV-Leitung", "220-kV-Leitung", "380-kV-Leitung"]

var terrain: Terrain
var _off: PackedInt32Array
var _start: PackedInt32Array
var _cls: PackedInt32Array
var _pts: PackedFloat32Array
var _grid := {}                       ## Rasterfeld -> Liste: Nummer des ersten Punkts je Spannfeld
var _span_cls := {}                   ## erster Punkt -> Klasse
var _mast_mesh: Array[ArrayMesh] = []
var _wire_mat: StandardMaterial3D
var _mast_mat: StandardMaterial3D


func setup(t: Terrain) -> void:
	terrain = t
	var b := Terrain._blob("power.bin")
	_off = b[0].to_int32_array()
	_start = b[1].to_int32_array()
	_cls = b[2].to_int32_array()
	_pts = b[3].to_float32_array()
	_thin()
	for k in _cls.size():
		for i in range(_start[k], _start[k + 1] - 1):
			var a := point(i)
			var c := point(i + 1)
			_span_cls[i] = _cls[k]
			# in jedes Feld eintragen, das der Kasten um das Spannfeld berührt
			var lo := (Vector2(minf(a.x, c.x), minf(a.y, c.y)) / CELL).floor()
			var hi := (Vector2(maxf(a.x, c.x), maxf(a.y, c.y)) / CELL).floor()
			for gx in range(int(lo.x), int(hi.x) + 1):
				for gy in range(int(lo.y), int(hi.y) + 1):
					var key := Vector2i(gx, gy)
					if not _grid.has(key):
						_grid[key] = []          # Array, kein Packed-Feld: das käme als Kopie heraus
					(_grid[key] as Array).append(i)


## Steht hier ein Mast? In Umspannwerken enden viele Leitungen dicht beieinander, dort bleibt
## nur je einer im Umkreis von 45 m stehen (sonst ein undurchdringlicher Mastenwald)
var _bare := {}                       ## Punkte ohne Mast

func has_mast(i: int) -> bool:
	return not _bare.has(i)


func _thin() -> void:
	var cells := {}
	for i in _pts.size() / 2:
		var p := point(i)
		var c := Vector2i((p / 45.0).floor())
		var free := true
		for gx in range(c.x - 1, c.x + 2):
			for gy in range(c.y - 1, c.y + 2):
				for k: int in cells.get(Vector2i(gx, gy), []):
					if free and point(k).distance_to(p) < 45.0:
						free = false
		if not free:
			_bare[i] = true
			continue
		if not cells.has(c):
			cells[c] = []
		(cells[c] as Array).append(i)


func point(i: int) -> Vector2:
	return Vector2(_pts[2 * i], _pts[2 * i + 1])


func spans_near(p: Vector2, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var lo := ((p - Vector2.ONE * r) / CELL).floor()
	var hi := ((p + Vector2.ONE * r) / CELL).floor()
	for gx in range(int(lo.x), int(hi.x) + 1):
		for gy in range(int(lo.y), int(hi.y) + 1):
			for i in _grid.get(Vector2i(gx, gy), []):
				if not out.has(i) and Geometry2D.get_closest_point_to_segment(p, point(i), point(i + 1)).distance_to(p) <= r:
					out.append(i)
	return out


## Seilhöhen über Meer im Spannfeld i an der Stelle t (0..1): x = unterstes, y = oberstes Seil
func wire_band(i: int, t: float) -> Vector2:
	var a := point(i)
	var b := point(i + 1)
	var c: int = _span_cls[i]
	var base := lerpf(terrain.height_at(a.x, a.y), terrain.height_at(b.x, b.y), t)
	var sag := SAG * a.distance_to(b) * 4.0 * t * (1.0 - t)
	var q := a.lerp(b, t)
	# über einer Kuppe hält die Leitung Abstand zum Boden
	var low := maxf(base + float(LOW[c]) - sag, terrain.height_at(q.x, q.y) + 7.0)
	return Vector2(low, maxf(base + float(MAST[c]) - sag * 0.8, low + 3.0))


## Berührt ein Flugzeug an pos (Spannweite span, Rumpfachse waagerecht dir) eine Leitung oder einen
## Mast? "" = nein, sonst der Grund.
func hit(pos: Vector3, span := 15.0) -> String:
	var p := Vector2(pos.x, pos.z)
	for i in spans_near(p, 20.0 + span * 0.5):
		var a := point(i)
		var b := point(i + 1)
		var c: int = _span_cls[i]
		for k in [i, i + 1]:
			var q := point(k)
			if has_mast(k) and p.distance_to(q) < 2.0 + span * 0.35 and pos.y < terrain.height_at(q.x, q.y) + MAST[c]:
				return "Strommast getroffen"
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1.0), 0.0, 1.0)
		if p.distance_to(a + ab * t) > float(ARM[c]) + 1.0:
			continue
		var w := wire_band(i, t)
		if pos.y > w.x - 1.2 and pos.y < w.y + 0.8:
			return "In die Stromleitung geflogen (%s)" % NAMES[c]
	return ""


## Leitung voraus: trifft die jetzige Flugbahn in den nächsten sec Sekunden ein Seil (mit
## margin Metern Sicherheit)? Liefert {t, dist, name} oder {}.
func ahead(pos: Vector3, vel: Vector3, sec := 12.0, margin := 25.0) -> Dictionary:
	var p := Vector2(pos.x, pos.z)
	var v := Vector2(vel.x, vel.z)
	if v.length() < 10.0:
		return {}
	var end := p + v * sec
	var best := {}
	for i in spans_near((p + end) * 0.5, v.length() * sec * 0.5 + 50.0):
		var x: Variant = Geometry2D.segment_intersects_segment(p, end, point(i), point(i + 1))
		if x == null:
			continue
		var q: Vector2 = x
		var tt := p.distance_to(q) / v.length()
		if not best.is_empty() and tt > float(best.t):
			continue
		var l := point(i).distance_to(point(i + 1))
		var w := wire_band(i, point(i).distance_to(q) / maxf(l, 1.0))
		var y := pos.y + vel.y * tt
		if y < w.y + margin:
			best = {"t": tt, "dist": p.distance_to(q), "name": NAMES[_span_cls[i]], "over": w.y - pos.y}
	return best


## Kreuzt eine Leitung die Landebahn von p in Richtung dir auf den letzten back und nächsten fwd Metern?
func crosses(p: Vector2, dir: Vector2, back := 450.0, fwd := 350.0) -> bool:
	var a := p - dir * back
	var b := p + dir * fwd
	for i in spans_near((a + b) * 0.5, (back + fwd) * 0.5 + 30.0):
		if Geometry2D.segment_intersects_segment(a, b, point(i), point(i + 1)) != null:
			return true
	return false


# ------------------------------------------------------------------
# Darstellung (Kacheln wie Straßen und Häuser, siehe WorldBuilder.TileLayer)
# ------------------------------------------------------------------

## Kachel im Nebenthread: [Mastpuffer je Klasse, Linienpunkte der Seile]
func tile_data(key: Vector2i) -> Array:
	var n := int(Terrain.SIZE / Terrain.TILE)
	var t := key.y * n + key.x
	var bufs: Array = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var wires := PackedVector3Array()
	if key.x < 0 or key.y < 0 or key.x >= n or key.y >= n:
		return [bufs, wires]
	for k in range(_off[t], _off[t + 1]):
		var c := _cls[k]
		for i in range(_start[k], _start[k + 1]):
			var p := point(i)
			var d := (point(mini(i + 1, _start[k + 1] - 1)) - point(maxi(i - 1, _start[k]))).normalized()
			var b := Basis(Vector3.UP, -atan2(d.x, -d.y)).scaled(Vector3.ONE * float(MAST[c]))
			var y := terrain.height_at(p.x, p.y)
			if has_mast(i):
				bufs[c].append_array([b.x.x, b.y.x, b.z.x, p.x, b.x.y, b.y.y, b.z.y, y, b.x.z, b.y.z, b.z.z, p.y, 0.62, 0.65, 0.66, 1.0])
			if i == _start[k + 1] - 1:
				continue
			var a := p
			var e := point(i + 1)
			var side := (e - a).normalized().orthogonal() * float(ARM[c])
			# sechs Leiterseile in zwei Ebenen und das Erdseil an der Spitze
			for w in [[-1.0, 0.0], [1.0, 0.0], [-0.55, 0.0], [0.55, 0.0], [-0.7, 0.45], [0.7, 0.45], [0.0, 1.0]]:
				var prev := Vector3.ZERO
				for m in 9:
					var f := m / 8.0
					var band := wire_band(i, f)
					var q := a.lerp(e, f) + side * float(w[0])
					var v := Vector3(q.x, lerpf(band.x, band.y, float(w[1])), q.y)
					if m > 0:
						wires.append(prev)
						wires.append(v)
					prev = v
	return [bufs, wires]


func tile_nodes(_key: Vector2i, d: Array) -> Array:
	var out := []
	if _mast_mat == null:
		_mast_mat = MeshKit.material(Color.WHITE, 0.8)
		_mast_mat.vertex_color_use_as_albedo = true
		_mast_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_wire_mat = StandardMaterial3D.new()
		_wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_wire_mat.albedo_color = Color(0.16, 0.17, 0.19, 0.75)
		_wire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_wire_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA   # weit weg nur Flimmern
		_wire_mat.distance_fade_min_distance = 4500.0
		_wire_mat.distance_fade_max_distance = 1800.0
		for c in 3:
			_mast_mesh.append(_mast(c))
	for c in 3:
		var buf: PackedFloat32Array = d[0][c]
		if buf.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mast_mesh[c]
		mm.instance_count = buf.size() / 16
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mast_mat
		out.append(mmi)
	var pts: PackedVector3Array = d[1]
	if not pts.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pts
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _wire_mat
		out.append(mi)
	return out


## Gittermast der Höhe 1: vier Stiele, Streben und Traversen aus schmalen Streifen
func _mast(c: int) -> ArrayMesh:
	var h: float = MAST[c]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := 0.09
	var top := 0.018
	var bar := func(a: Vector3, b: Vector3, w: float) -> void:
		var d := (b - a).normalized()
		var s1 := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized() * w
		var s2 := d.cross(s1).normalized() * w
		for s: Vector3 in [s1, s2]:
			for v: Vector3 in [a - s, a + s, b + s, a - s, b + s, b - s]:
				st.add_vertex(v)
	var at := func(y: float) -> float: return lerpf(foot, top, minf(y / 0.9, 1.0))
	var ys := [0.0, 0.22, 0.42, 0.60, 0.76, 0.90]
	for k in ys.size() - 1:
		var r0: float = at.call(ys[k])
		var r1: float = at.call(ys[k + 1])
		var q := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for m in 4:
			var u: Vector2 = q[m]
			var n: Vector2 = q[(m + 1) % 4]
			bar.call(Vector3(u.x * r0, ys[k], u.y * r0), Vector3(u.x * r1, ys[k + 1], u.y * r1), 0.006)
			bar.call(Vector3(u.x * r0, ys[k], u.y * r0), Vector3(n.x * r1, ys[k + 1], n.y * r1), 0.0035)
	bar.call(Vector3(0, 0.88, 0), Vector3(0, 1.0, 0), 0.007)
	var lo: float = LOW[c] / h + 0.05
	var arm: float = ARM[c] / h
	for a in [[lo, 1.0], [lerpf(lo, 1.0, 0.47), 0.72]]:
		for side in [-1.0, 1.0]:
			bar.call(Vector3(0, a[0], 0), Vector3(side * arm * a[1], a[0], 0), 0.008)
			bar.call(Vector3(0, a[0] + 0.07, 0), Vector3(side * arm * a[1], a[0], 0), 0.005)
	st.generate_normals()
	return st.commit()
