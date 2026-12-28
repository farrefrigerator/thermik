class_name Places
extends RefCounted
## Wegpunkte der Karte (Dörfer, Burgen, Kirchen, Seen, Wälder, Berge, Türme ...) und die
## einzeln gezeichneten Bauwerke, beides aus OpenStreetMap (tools/map/3_places.py), dazu die
## Wendepunkte der Platzmeisterschaft EDLY 2026. Reine Daten mit schneller Umkreissuche.

## Bauwerke in objects.bin (Reihenfolge wie in 3_places.py)
enum Obj { HALL, BARN, CHURCH, CASTLE, PALACE, RUIN, MILL, WATERTOWER, TOWER, MAST, STADIUM, BRIDGE, MONASTERY, DAM }

const OBJ_TILE := 4000.0
const CELL := 8000.0

## Art -> [Bezeichnung, Farbe auf Karte und Schild, Höhe des Schilds über Grund]
const KINDS := {
	"stadt": ["Stadt", Color(0.95, 0.95, 0.95), 130.0], "platz": ["Flugplatz", Color(1.0, 0.95, 0.7), 60.0],
	"mark": ["Wahrzeichen", Color(1.0, 0.86, 0.55), 200.0], "tp": ["Wendepunkt EDLY", Color(1.0, 0.62, 0.9), 110.0],
	"dorf": ["Dorf", Color(0.93, 0.93, 0.90), 70.0], "teil": ["Ortsteil", Color(0.86, 0.86, 0.84), 70.0],
	"burg": ["Burg", Color(1.0, 0.74, 0.50), 65.0], "schloss": ["Schloss", Color(1.0, 0.80, 0.58), 55.0],
	"kloster": ["Kloster", Color(0.97, 0.84, 0.64), 65.0], "kirche": ["Kirche", Color(0.94, 0.88, 0.74), 75.0],
	"turm": ["Turm", Color(0.94, 0.80, 0.76), 80.0], "muehle": ["Mühle", Color(0.95, 0.86, 0.68), 45.0],
	"see": ["See", Color(0.72, 0.87, 1.0), 35.0], "wald": ["Wald", Color(0.70, 0.92, 0.66), 55.0],
	"berg": ["Berg", Color(0.90, 0.88, 1.0), 60.0], "damm": ["Talsperre", Color(0.78, 0.86, 0.95), 45.0],
	"kreuz": ["Autobahn", Color(0.70, 0.82, 1.0), 45.0], "bruecke": ["Brücke", Color(0.82, 0.86, 0.92), 50.0],
	"bahnhof": ["Bahnhof", Color(0.88, 0.84, 0.84), 40.0], "stadion": ["Stadion", Color(0.80, 0.94, 0.80), 45.0],
	"grube": ["Tagebau, Steinbruch", Color(0.92, 0.80, 0.64), 50.0], "halde": ["Halde", Color(0.88, 0.80, 0.68), 60.0],
	"werk": ["Kraftwerk", Color(0.94, 0.82, 0.82), 130.0], "ziel": ["Ausflugsziel", Color(0.95, 0.88, 0.70), 50.0],
	"natur": ["Naturschutzgebiet", Color(0.74, 0.92, 0.72), 55.0],
}

## [Art, Name, x, z, Stufe (0 wichtig bis 4 nur nah), Zusatz]
var list: Array = []
var _grid := {}                          ## Vector2i -> Indizes, wichtigste zuerst
var _obj_off := PackedInt32Array()
var _obj := PackedFloat32Array()
var _lower: PackedStringArray = []       ## Namen klein geschrieben, für die Suche


func setup(entries: Array, landmarks: Array[Dictionary], airfields: Array[Dictionary], off: PackedInt32Array, obj: PackedFloat32Array) -> void:
	_obj_off = off
	_obj = obj
	for af in airfields:
		list.append(["platz", str(af.name), af.pos.x, af.pos.z, 1, str(af.icao)])
	for lm in landmarks:
		match str(lm.kind):
			"town":
				var pop := int(lm.pop)
				list.append(["stadt", str(lm.name), lm.pos.x, lm.pos.z, 0 if pop >= 60000 else (1 if pop > 22000 else 2), "%d Einwohner" % pop])
			"peak":
				list.append(["berg", str(lm.name), lm.pos.x, lm.pos.z, 1, "%d m" % int(lm.pos.y)])
			"lake":
				list.append(["see", str(lm.name), lm.pos.x, lm.pos.z, 1, ""])
			"mark":
				list.append(["mark", str(lm.name), lm.pos.x, lm.pos.z, 1, ""])
	list.append_array(entries)
	for i in list.size():
		var e: Array = list[i]
		var k := Vector2i(floori(float(e[2]) / CELL), floori(float(e[3]) / CELL))
		if not _grid.has(k):
			_grid[k] = []
		(_grid[k] as Array).append(i)
		_lower.append(str(e[1]).to_lower())
	for k in _grid.keys():
		(_grid[k] as Array).sort_custom(func(a: int, b: int) -> bool: return list[a][4] < list[b][4])


## Einträge in einem Rechteck bis zur Stufe lvl
func in_rect(r: Rect2, lvl: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var a := Vector2i((r.position / CELL).floor())
	var b := Vector2i((r.end / CELL).floor())
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for i in _grid.get(Vector2i(x, y), []):
				var e: Array = list[i]
				if int(e[4]) > lvl:
					break      # nach Stufe sortiert
				if r.has_point(Vector2(e[2], e[3])):
					out.append(i)
	return out


## Nächster Eintrag im Umkreis; wichtigere Orte ziehen etwas stärker
func nearest(p: Vector2, radius: float, lvl := 4) -> int:
	var best := -1
	var bd := INF
	for i in in_rect(Rect2(p - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), lvl):
		var e: Array = list[i]
		var d := p.distance_to(Vector2(e[2], e[3])) * (1.0 + 0.25 * int(e[4]))
		if d < bd and d < radius * 2.0:
			bd = d
			best = i
	return best


## Namenssuche: Anfang des Namens zuerst, dann Wortteile; wichtige und nahe Treffer vorn
func nearest_name(p: Vector2) -> String:
	var i := nearest(p, 9000.0, 3)
	return str(list[i][1]) if i >= 0 else "irgendwo in der Pampa"


func search(text: String, near: Vector2, count := 30) -> PackedInt32Array:
	var q := text.strip_edges().to_lower()
	var hits: Array = []
	if q.length() < 2:
		return PackedInt32Array()
	for i in _lower.size():
		var at := _lower[i].find(q)
		if at < 0:
			continue
		var e: Array = list[i]
		hits.append([(0.0 if at == 0 else 3.0) + float(e[4]) + near.distance_to(Vector2(e[2], e[3])) / 60000.0, i])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := PackedInt32Array()
	for h in hits.slice(0, count):
		out.append(h[1])
	return out


func title(i: int) -> String:
	var e: Array = list[i]
	var kind: String = KINDS[e[0]][0]
	var extra := str(e[5])
	if e[0] == "tp":
		return "%s  ·  %s" % [e[1], extra]
	return "%s  ·  %s%s" % [e[1], kind, (", " + extra) if extra != "" else ""]


## Bauwerke einer 4-km-Kachel: Index des ersten und Anzahl, je 7 Werte in objects()
func object_range(tx: int, tz: int) -> Vector2i:
	var n := int(Terrain.SIZE / OBJ_TILE)
	if tx < 0 or tz < 0 or tx >= n or tz >= n or _obj_off.is_empty():
		return Vector2i.ZERO
	return Vector2i(_obj_off[tz * n + tx], _obj_off[tz * n + tx + 1])


func objects() -> PackedFloat32Array:
	return _obj


## Bis zu welcher Stufe Namen bei diesem Kartenmaßstab (m je Bildpunkt) erscheinen
static func level_for(mpp: float) -> int:
	if mpp > 170.0:
		return 0
	return 1 if mpp > 85.0 else (2 if mpp > 42.0 else (3 if mpp > 20.0 else 4))


## Kartensymbol nach Art
static func draw_icon(c: CanvasItem, kind: String, p: Vector2, s := 1.0) -> void:
	var ink := Color(0.22, 0.18, 0.18)
	match kind:
		"stadt":
			c.draw_circle(p, 4.0 * s, Color(0.35, 0.3, 0.3))
		"dorf", "teil":
			c.draw_circle(p, 2.2 * s, Color(0.42, 0.36, 0.35))
		"burg", "schloss":
			c.draw_rect(Rect2(p + Vector2(-4, -2) * s, Vector2(8, 6) * s), Color(0.62, 0.25, 0.12))
			for x in [-4.0, -1.0, 2.0]:
				c.draw_rect(Rect2(p + Vector2(x, -4.5) * s, Vector2(2, 3) * s), Color(0.62, 0.25, 0.12))
		"kirche", "kloster":
			c.draw_line(p + Vector2(0, -5) * s, p + Vector2(0, 4) * s, ink, 1.6)
			c.draw_line(p + Vector2(-3, -2.5) * s, p + Vector2(3, -2.5) * s, ink, 1.6)
		"see", "damm":
			c.draw_circle(p, 2.6 * s, Color(0.16, 0.42, 0.72))
		"wald", "natur":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5) * s, p + Vector2(-3.5, 3) * s, p + Vector2(3.5, 3) * s]), Color(0.10, 0.40, 0.16))
		"berg", "halde":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -4.5) * s, p + Vector2(-4, 3) * s, p + Vector2(4, 3) * s]), Color(0.36, 0.28, 0.24))
		"tp":
			c.draw_arc(p, 4.5 * s, 0, TAU, 12, Color(0.80, 0.05, 0.55), 1.8)
			c.draw_circle(p, 1.4 * s, Color(0.80, 0.05, 0.55))
		"mark", "ziel":
			c.draw_circle(p, 3.4 * s, Color(0.88, 0.52, 0.05))
		"kreuz":
			c.draw_line(p + Vector2(-3, -3) * s, p + Vector2(3, 3) * s, Color(0.12, 0.28, 0.66), 2.0)
			c.draw_line(p + Vector2(-3, 3) * s, p + Vector2(3, -3) * s, Color(0.12, 0.28, 0.66), 2.0)
		_:
			c.draw_rect(Rect2(p - Vector2(2.4, 2.4) * s, Vector2(4.8, 4.8) * s), ink)


## Symbole und Namen eines Kartenausschnitts, wichtigste zuerst und ohne Überlappung.
## to_map: Weltpunkt (x, z) -> Bildpunkt
func draw_map(c: CanvasItem, font: Font, view: Rect2, screen: Rect2, mpp: float, to_map: Callable, fs := 12, blocked: Array[Rect2] = []) -> void:
	var ids := Array(in_rect(view, level_for(mpp)))
	ids.sort_custom(func(a: int, b: int) -> bool: return list[a][4] < list[b][4])
	var taken: Array[Rect2] = blocked.duplicate()      # Plätze der Flugplatznamen
	for i in ids.slice(0, 700):
		var e: Array = list[i]
		if e[0] == "platz":
			continue                       # zeichnet die Karte selbst mit Pistenrichtung
		var p: Vector2 = to_map.call(Vector2(e[2], e[3]))
		if not screen.has_point(p):
			continue
		var w := font.get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var box := Rect2(p + Vector2(6, -fs * 0.5), Vector2(w, fs + 1.0))
		var free := true
		for t in taken:
			if t.intersects(box):
				free = false
				break
		if not free and int(e[4]) > 2:
			continue
		draw_icon(c, e[0], p)
		if free:
			taken.append(box)
			c.draw_string_outline(font, p + Vector2(7, fs * 0.36), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0.93, 0.95, 0.88, 0.75))
			c.draw_string(font, p + Vector2(7, fs * 0.36), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.10, 0.10, 0.12))
