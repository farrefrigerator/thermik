class_name MeshKit
extends RefCounted
## Kleine Helfer, um aus Grundformen einfache 3D-Modelle zu bauen.


## Prisma mit rechteckigem Querschnitt, das sich zwischen zwei Mittelpunkten verjüngt.
## size = (Tiefe entlang Z, Dicke entlang Y) am jeweiligen Ende. Der Querschnitt liegt
## immer in der lokalen Y-Z-Ebene bzw. für vertikale Teile (vertical=true) in der X-Z-Ebene.
static func tapered_box(a: Vector3, b: Vector3, size_a: Vector2, size_b: Vector2, vertical := false) -> ArrayMesh:
	var corners: Array[Vector3] = []
	for e in 2:
		var c := a if e == 0 else b
		var s := size_a if e == 0 else size_b
		var hz := s.x * 0.5
		var ht := s.y * 0.5
		if not vertical:
			corners.append(c + Vector3(0, -ht, -hz))
			corners.append(c + Vector3(0, ht, -hz))
			corners.append(c + Vector3(0, ht, hz))
			corners.append(c + Vector3(0, -ht, hz))
		else:
			corners.append(c + Vector3(-ht, 0, -hz))
			corners.append(c + Vector3(ht, 0, -hz))
			corners.append(c + Vector3(ht, 0, hz))
			corners.append(c + Vector3(-ht, 0, hz))
	var faces := [
		[0, 1, 2, 3], [7, 6, 5, 4],      # Enden
		[0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := (a + b) * 0.5
	for f in faces:
		var p0: Vector3 = corners[f[0]]
		var p1: Vector3 = corners[f[1]]
		var p2: Vector3 = corners[f[2]]
		var p3: Vector3 = corners[f[3]]
		var n := (p1 - p0).cross(p2 - p0).normalized()
		var fc := (p0 + p1 + p2 + p3) * 0.25
		var flip := n.dot(fc - center) < 0.0
		if flip:
			n = -n
		st.set_normal(n)
		if not flip:
			for p in [p0, p2, p1, p0, p3, p2]:
				st.add_vertex(p)
		else:
			for p in [p0, p1, p2, p0, p2, p3]:
				st.add_vertex(p)
	return st.commit()


## Rotationskörper entlang Z: profile = Liste (z, Radius). squash skaliert die Höhe.
static func lathe(profile: PackedVector2Array, segments: int = 14, squash := 1.0, y_offsets: PackedFloat32Array = PackedFloat32Array()) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for k in profile.size():
		var ring: Array[Vector3] = []
		var z := profile[k].x
		var r := profile[k].y
		var yo := y_offsets[k] if k < y_offsets.size() else 0.0
		for i in segments:
			var a := TAU * float(i) / segments
			ring.append(Vector3(cos(a) * r, sin(a) * r * squash + yo, z))
		rings.append(ring)
	for k in profile.size() - 1:
		var r0: Array = rings[k]
		var r1: Array = rings[k + 1]
		for i in segments:
			var j := (i + 1) % segments
			var a0: Vector3 = r0[i]
			var a1: Vector3 = r0[j]
			var b0: Vector3 = r1[i]
			var b1: Vector3 = r1[j]
			for p in [a0, b0, a1, a1, b0, b1]:
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()


## Rumpf aus Querschnitten: je Schnitt (z, halbe Breite, Unterkante, Oberkante). edge steuert die
## Kanten: 2 = Ellipse, größer = kastenförmig (Stahlrohrrumpf mit Stoffbespannung).
static func loft(sections: Array, edge := 2.0, segments := 16) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if edge > 2.5:
		st.set_smooth_group(-1)
	var rings: Array = []
	for s: Vector4 in sections:
		var ring: Array[Vector3] = []
		for i in segments:
			var a := TAU * (float(i) + 0.5) / segments
			var ca := cos(a)
			var sa := sin(a)
			var r := pow(pow(absf(ca), edge) + pow(absf(sa), edge), -1.0 / edge)
			ring.append(Vector3(ca * r * s.y, (s.z + s.w) * 0.5 + sa * r * (s.w - s.z) * 0.5, s.x))
		rings.append(ring)
	for k in rings.size() - 1:
		for i in segments:
			var j := (i + 1) % segments
			for p in [rings[k][i], rings[k + 1][i], rings[k][j], rings[k][j], rings[k + 1][i], rings[k + 1][j]]:
				st.add_vertex(p)
	# Enden schließen
	for k in [0, rings.size() - 1]:
		var s: Vector4 = sections[k]
		var c := Vector3(0.0, (s.z + s.w) * 0.5, s.x)
		for i in segments:
			var j := (i + 1) % segments
			for p in ([c, rings[k][i], rings[k][j]] if k == 0 else [c, rings[k][j], rings[k][i]]):
				st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func material(color: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m
