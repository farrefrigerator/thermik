class_name AirspaceGuide
extends RefCounted
## Wie die KI Lufträume beachtet. Was bis (fast) zum Boden reicht, wird umflogen: Alle solchen
## Gebiete werden mit Abstand vergrößert und verschmolzen, der Weg führt über die sichtbaren
## Ecken. Unter höher liegenden Lufträumen bleibt die KI unter der Untergrenze.
## Freigaben des Spielers gelten für die KI nicht, die Freigaben einer Aufgabe schon.

const MARGIN := 900.0             ## m Abstand zum Rand
const TIGHT := 120.0              ## m, wenn man selbst oder das Ziel näher am Rand liegt
const FLY_UNDER := 700.0          ## m über Grund, die unter einem Luftraum mindestens bleiben müssen

static var enabled := true

var air: Airspace
var terrain: Terrain
var free := {}                    ## id -> true: durch die Aufgabe freigegeben
var _shapes: Array = []           ## [{poly, box, hi}]
var _tight: Array = []            ## dieselben Gebiete mit kleinem Abstand
var _high: Array = []             ## Lufträume mit Untergrenze, unter der man durchfliegt
var _sectors: Array = []
var _next := -1.0                 ## Uhrzeit, ab der neu gerechnet wird


func _init(a: Airspace, t: Terrain) -> void:
	air = a
	terrain = t


func reset(released: Dictionary) -> void:
	free = released.duplicate()
	_next = -1.0


func _refresh() -> void:
	if _next >= 0.0 and air.time < _next and air.time > _next - 0.2:
		return
	_next = air.time + 0.1            # Betriebszeiten: alle sechs Minuten reicht
	_shapes.clear()
	_tight.clear()
	_high.clear()
	_sectors = air.list.filter(func(a: Dictionary) -> bool: return a.cls == "W" and air.active(a))
	for a in air.list:
		if not bool(Airspace.KINDS[a.cls][2]) or not air.active(a) or free.has(a.id):
			continue
		var c := (a.box as Rect2).get_center()
		var b := air.bounds(a, c)
		if b.x > terrain.height_at(c.x, c.y) + FLY_UNDER:
			_high.append(a)
			continue
		for m in [[_shapes, MARGIN], [_tight, TIGHT]]:
			var grown := Geometry2D.offset_polygon(a.poly, m[1], Geometry2D.JOIN_MITER)
			if not grown.is_empty():
				_merge(m[0], {"poly": grown[0], "hi": b.y})
	for s in _shapes + _tight:
		var box := Rect2(s.poly[0], Vector2.ZERO)
		for v: Vector2 in s.poly:
			box = box.expand(v)
		s.box = box


func _merge(list: Array, s: Dictionary) -> void:
	var i := 0
	while i < list.size():
		var o: Dictionary = list[i]
		if not Geometry2D.intersect_polygons(o.poly, s.poly).is_empty():
			for q in Geometry2D.merge_polygons(o.poly, s.poly):
				if not Geometry2D.is_polygon_clockwise(q):
					s.poly = q
					break
			s.hi = maxf(s.hi, o.hi)
			list.remove_at(i)
			i = 0
			continue
		i += 1
	list.append(s)


## Liegt der Punkt in einem Gebiet, das die KI in dieser Höhe umfliegt?
func closed(p: Vector2, y: float) -> bool:
	if not enabled:
		return false
	_refresh()
	for s in _shapes:
		if y < float(s.hi) + 80.0 and (s.box as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, s.poly):
			return true
	return false


## Höhe, unter der die KI hier bleiben muss (INF = frei). Offene Segelflugsektoren heben sie an.
func cap(p: Vector2, y: float) -> float:
	if not enabled:
		return INF
	_refresh()
	var c := INF
	for a in _high:
		if not Airspace.covers(a, p):
			continue
		var b := air.bounds(a, p)
		var lo := b.x
		if a.cls in ["C", "D"]:
			for q in _sectors:
				if lo >= float(q.lo) - 1.0 and lo < float(q.hi) and Airspace.covers(q, p):
					lo = q.hi
		if lo > y - 600.0 and b.y > y:
			c = minf(c, lo)
	return c


## Nächster Wegpunkt von p nach q außen herum. side (-1, 0, 1) = bisherige Seite, damit der Pilot
## nicht hin und her überlegt. Liefert [Punkt, Seite]; Seite 0 = der direkte Weg ist frei.
func route(p: Vector2, q: Vector2, y: float, side: float) -> Array:
	if not enabled:
		return [q, 0.0]
	_refresh()
	var use: Array = []
	for s in _shapes:
		if Geometry2D.is_point_in_polygon(p, s.poly) or Geometry2D.is_point_in_polygon(q, s.poly):
			for o in _tight:
				if (o.box as Rect2).intersects(s.box) and not Geometry2D.intersect_polygons(o.poly, s.poly).is_empty():
					use.append(o)
		else:
			use.append(s)
	var path := Rect2(p, Vector2.ZERO).expand(q).grow(10.0)
	var hit := {}
	var hd := INF
	for s in use:
		# hoch genug darüber: samt Gleitweg bis zur anderen Seite
		if y - (s.box as Rect2).size.length() / 28.0 > float(s.hi) + 80.0 or not (s.box as Rect2).intersects(path):
			continue
		if Geometry2D.is_point_in_polygon(p, s.poly):
			# schon drin: auf dem kürzesten Weg hinaus, ein Ziel voraus zählt etwas mit
			var bp := q
			var bd := INF
			for i in (s.poly as PackedVector2Array).size():
				var e := Geometry2D.get_closest_point_to_segment(p, s.poly[i], s.poly[(i + 1) % s.poly.size()])
				var c := p.distance_to(e) + e.distance_to(q) * 0.2
				if c < bd:
					bd = c
					bp = e
			return [bp + (bp - p).normalized() * 400.0, side]
		if Geometry2D.is_point_in_polygon(q, s.poly):
			continue              # das Ziel liegt drin: Umwege helfen nicht
		var d := _first_hit(p, q, s.poly)
		if d < hd:
			hd = d
			hit = s
	if hit.is_empty():
		return [q, 0.0]
	# Kürzester Weg um das getroffene Gebiet: zu einer sichtbaren Ecke, am Rand entlang bis zu
	# einer Ecke mit freier Sicht aufs Ziel. Die Kosten sind echte Weglängen, das führt auch
	# aus Buchten heraus.
	var poly: PackedVector2Array = hit.poly
	var n := poly.size()
	if not hit.has("out"):
		var o := PackedVector2Array()       # Ecken, 40 m nach außen gerückt
		for i in n:
			var v := poly[i]
			var e := ((v - poly[(i + 1) % n]).normalized() + (v - poly[i - 1]).normalized()).normalized()
			if Geometry2D.is_point_in_polygon(v + e * 5.0, poly):
				e = -e
			o.append(v + e * 40.0)
		hit.out = o
	var w: PackedVector2Array = hit.out
	var exits := PackedFloat32Array()
	for i in n:
		exits.append(w[i].distance_to(q) if _first_hit(w[i], q, poly) == INF else INF)
	var best := q
	var bs := INF
	var bside := 0.0
	for turn: int in [1, -1]:
		# Restweg von jeder Ecke, wenn man in dieser Richtung am Rand weitergeht (zweimal herum genügt)
		var rest := exits.duplicate()
		for k in 2 * n:
			var i := posmod(-turn * k, n)
			var j := posmod(i + turn, n)
			rest[i] = minf(rest[i], w[i].distance_to(w[j]) + rest[j])
		for i in n:
			var d := p.distance_to(w[i])
			var cost := d + rest[i] + (4000.0 if side != 0.0 and side != turn else 0.0)
			if d > 60.0 and cost < bs - 1.0 and _first_hit(p, w[i], poly) == INF:
				bs = cost
				best = w[i]
				bside = turn
	return [best, bside]


static func _first_hit(a: Vector2, b: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var x: Variant = Geometry2D.segment_intersects_segment(a, b, poly[i], poly[(i + 1) % poly.size()])
		if x != null:
			best = minf(best, a.distance_to(x))
	return best
