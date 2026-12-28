class_name FreeScore
extends RefCounted
## Freie Streckenwertung nach Art von WeGlide "Free" (und dem klassischen OLC):
##   * freie Strecke: längster Weg durch bis zu 7 Punkte der Flugspur (6 Schenkel),
##     1 Punkt je km
##   * Bonus: größtes FAI-Dreieck (0,3 je km) oder Hin-und-Rück (0,2 je km), das größere
## Die Wendepunkte werden nachträglich aus der Spur gesucht. Dreieck und Hin-und-Rück
## gelten als geschlossen, wenn Anfang und Ende höchstens 20 % der Strecke auseinander
## liegen; die Lücke wird abgezogen. FAI-Dreieck: jeder Schenkel mindestens 28 %.
## Vereinfachungen: Spur ausgedünnt (für die Rechenzeit), keine Startüberhöhung.

const FREE_SAMPLES := 400
const SHAPE_SAMPLES := 110
const LEGS := 6


static func compute(track: Array) -> Dictionary:
	var out := {"free_km": 0.0, "tri_km": 0.0, "oar_km": 0.0, "points": 0.0, "bonus": "", "free_path": PackedVector2Array(), "shape_path": PackedVector2Array()}
	if track.size() < 3:
		return out
	var p := _thin(track, FREE_SAMPLES)
	_free(p, out)
	var q := _thin(track, SHAPE_SAMPLES)
	_triangle(q, out)
	_out_return(q, out)
	var tri_pts := 0.3 * float(out.tri_km)
	var oar_pts := 0.2 * float(out.oar_km)
	out.points = float(out.free_km) + maxf(tri_pts, oar_pts)
	if tri_pts > 0.0 or oar_pts > 0.0:
		out.bonus = "FAI-Dreieck" if tri_pts >= oar_pts else "Hin und zurück"
	return out


static func _thin(track: Array, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var step := maxf(float(track.size() - 1) / float(n - 1), 1.0)
	var f := 0.0
	while int(f) < track.size():
		var v: Vector4 = track[int(f)]
		out.append(Vector2(v.x, v.z))
		f += step
	var last: Vector4 = track[track.size() - 1]
	if out[out.size() - 1] != Vector2(last.x, last.z):
		out.append(Vector2(last.x, last.z))
	return out


## Längster Weg mit bis zu LEGS Schenkeln (dynamische Programmierung über die Punkte)
static func _free(p: PackedVector2Array, out: Dictionary) -> void:
	var n := p.size()
	var best := PackedFloat64Array()
	best.resize(n)
	best.fill(0.0)
	var back: Array = []
	for k in LEGS:
		var nb := PackedFloat64Array()
		nb.resize(n)
		var bk := PackedInt32Array()
		bk.resize(n)
		for j in n:
			var bv := -1.0
			var bi := 0
			for i in j:
				var v := best[i] + p[i].distance_to(p[j])
				if v > bv:
					bv = v
					bi = i
			nb[j] = maxf(bv, 0.0)
			bk[j] = bi
		best = nb
		back.append(bk)
	var end := 0
	for j in n:
		if best[j] > best[end]:
			end = j
	out.free_km = best[end] / 1000.0
	var path := PackedVector2Array([p[end]])
	var j := end
	for k in range(LEGS - 1, -1, -1):
		j = (back[k] as PackedInt32Array)[j]
		path.insert(0, p[j])
	out.free_path = path


## Größtes FAI-Dreieck: Ecken a < b < c in der Spur, Spur beginnt vor a und endet nach c
## nahe am Anfang (Lücke höchstens 20 %, wird abgezogen)
static func _triangle(p: PackedVector2Array, out: Dictionary) -> void:
	var n := p.size()
	var best := 0.0
	var bp := PackedVector2Array()
	# gap[a * n + c] = kleinster Abstand zwischen einem Punkt bis a und einem ab c
	var gap_t := PackedFloat32Array()
	gap_t.resize(n * n)
	for a in n:
		for c in range(n - 1, -1, -1):
			var g := p[a].distance_to(p[c])
			if a > 0:
				g = minf(g, gap_t[(a - 1) * n + c])
			if c < n - 1:
				g = minf(g, gap_t[a * n + c + 1])
			gap_t[a * n + c] = g
	for a in n:
		for b in range(a + 1, n):
			var ab := p[a].distance_to(p[b])
			for c in range(b + 1, n):
				var bc := p[b].distance_to(p[c])
				var ca := p[c].distance_to(p[a])
				var per := ab + bc + ca
				if per <= best or per < 1000.0:
					continue
				var m := minf(ab, minf(bc, ca))
				if m < 0.28 * per:
					continue
				var gap := gap_t[a * n + c]
				if gap > 0.2 * per:
					continue
				if per - gap > best:
					best = per - gap
					bp = PackedVector2Array([p[a], p[b], p[c], p[a]])
	out.tri_km = best / 1000.0
	out.shape_path = bp


## Hin-und-Rück: Wende b, Anfang i < b, Ende k > b nahe am Anfang
static func _out_return(p: PackedVector2Array, out: Dictionary) -> void:
	var n := p.size()
	var best := 0.0
	for b in n:
		for i in b:
			var d := p[i].distance_to(p[b])
			if 2.0 * d <= best:
				continue
			for k in range(b + 1, n):
				var gap := p[i].distance_to(p[k])
				if gap > 0.2 * 2.0 * d:
					continue
				var v := 2.0 * d - gap
				if v > best:
					best = v
	out.oar_km = best / 1000.0
