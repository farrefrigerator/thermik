class_name Airspace
extends RefCounted
## Lufträume in NRW aus dem amtlichen Datensatz der DFS (CC BY 4.0, tools/map/4_airspace.py):
## Anzeige, Betriebszeiten, Freigaben und Warnung vor dem Einflug. Flugflächen gelten mit
## Standarddruck, wie überall im Simulator.
##
## Vereinfachungen: "HX" (Betrieb nach Bedarf) gilt bei Kontrollzonen und TMZ als werktags aktiv,
## bei Segelflugsektoren als am Wochenende aktiv. Gebiete "NOTAM" sind nicht aktiv. Der
## Simulator hat einen Transponder und hört mit, TMZ und RMZ dürfen deshalb durchflogen werden.

enum Day { WERKTAG, SAMSTAG, SONNTAG }

const DAY_NAMES := ["Werktag", "Samstag", "Sonntag"]
## Klasse -> [Bezeichnung, Farbe, vor Einflug warnen]
const KINDS := {
	"CTR": ["Kontrollzone", Color(0.85, 0.05, 0.45), true],
	"C": ["Luftraum C", Color(0.85, 0.16, 0.08), true],
	"D": ["Luftraum D", Color(0.1, 0.25, 0.9), true],
	"R": ["Beschränkungsgebiet", Color(0.6, 0.0, 0.05), true],
	"TMZ": ["Transponderpflicht", Color(0.25, 0.25, 0.3), false],
	"RMZ": ["Funkpflicht", Color(0.1, 0.45, 0.75), false],
	"W": ["Segelflugsektor", Color(0.0, 0.55, 0.15), false],
	"Q": ["Fallschirm, Hinweis", Color(0.55, 0.25, 0.75), false],
}
const LOOK := 45.0                 ## s, so weit wird vorausgerechnet
const LOOK_STEP := 3.0
const MUTE := 300.0                ## s, "stumm"
const COURSE_WIDTH := 3000.0       ## m, Freigabe entlang einer Aufgabe
const RIDGE_WIDTH := 3000.0        ## m um den angehobenen Kamm ...
const RIDGE_AGL := 600.0           ## ... und so hoch darüber gibt es keine Warnung

static var _raw := {}

var on := true                     ## Einstellung "Lufträume"
var list: Array[Dictionary] = []   ## {id, cls, name, when, lo, lo_agl, hi, hi_agl, poly, box, tris}
var day: int = Day.SAMSTAG
var time := 13.0                   ## Uhrzeit (h)
var released := {}                 ## id -> true: Freigabe für diesen Flug
var muted := {}                    ## id -> verbleibende Sekunden
var alarm := {}                    ## {a, inside, t}: dringendste Warnung oder leer
var violations: Array = []         ## [Name, Sekunden im Luftraum]
var event := ""                    ## Ansage, wird vom Rechner abgeholt

var _t := 0.0
var _terrain: Terrain
var _last_id := -1
var _last_inside := false
var _in := {}                      ## id -> Index in violations, solange man drin ist


func setup(t: Terrain) -> void:
	_terrain = t
	if _raw.is_empty():
		_raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/nrw/airspace.json"))
	for q in _raw.list:
		var p := PackedVector2Array()
		for i in range(0, q[8].size(), 2):
			p.append(Vector2(q[8][i], q[8][i + 1]))
		var box := Rect2(p[0], Vector2.ZERO)
		for v in p:
			box = box.expand(v)
		list.append({"id": list.size(), "cls": str(q[0]), "name": str(q[1]), "when": str(q[2]), "lo": float(q[3]), "lo_agl": bool(q[4]),
			"hi": float(q[5]), "hi_agl": bool(q[6]), "plan": q[7], "poly": p, "box": box, "tris": Geometry2D.triangulate_polygon(p)})


func date() -> String:
	return str(_raw.get("stand", ""))


func reset() -> void:
	released = {}
	muted = {}
	alarm = {}
	violations = []
	event = ""
	_last_id = -1
	_last_inside = false
	_in = {}


func state() -> Dictionary:
	return {"released": released.keys(), "violations": violations.duplicate(true)}


func set_state(d: Dictionary) -> void:
	reset()
	for i in d.get("released", []):
		released[int(i)] = true
	violations = (d.get("violations", []) as Array).duplicate(true)


# ------------------------------------------------------------------
# Abfragen
# ------------------------------------------------------------------

## Gerade in Betrieb? plan = je Werktag, Samstag, Sonntag [von, bis] in Ortszeit oder leer
func active(a: Dictionary) -> bool:
	var p: Array = a.plan[day]
	return not p.is_empty() and time >= float(p[0]) and time < float(p[1])


func warns(a: Dictionary) -> bool:
	return bool(KINDS[a.cls][2]) and active(a) and not released.has(a.id)


## Unter- und Obergrenze in m über Meer an einer Stelle
func bounds(a: Dictionary, p: Vector2) -> Vector2:
	var g := _terrain.height_at(p.x, p.y) if a.lo_agl or a.hi_agl else 0.0
	return Vector2((g + float(a.lo)) if a.lo_agl else float(a.lo), (g + float(a.hi)) if a.hi_agl else float(a.hi))


static func covers(a: Dictionary, p: Vector2) -> bool:
	return (a.box as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, a.poly)


## Alle Lufträume über und unter einer Stelle, unterste zuerst
func column(p: Vector2) -> Array:
	var out := list.filter(func(a: Dictionary) -> bool: return covers(a, p))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.lo) < float(b.lo))
	return out


## Waagerechter Abstand zum Rand, 0 innerhalb
static func distance(a: Dictionary, p: Vector2) -> float:
	if covers(a, p):
		return 0.0
	var best := INF
	var q: PackedVector2Array = a.poly
	for i in q.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, q[i], q[(i + 1) % q.size()])))
	return best


## Nächste Lufträume mit Warnung: [{a, dist, dz}], dz = Höhenabstand (0 = gleiche Höhe, + = liegt darüber)
func nearest(pos: Vector3, n: int, all := false) -> Array:
	var p := Vector2(pos.x, pos.z)
	var out: Array = []
	for a in list:
		if not all and not (bool(KINDS[a.cls][2]) and active(a)):
			continue
		if not (a.box as Rect2).grow(40000.0).has_point(p):
			continue
		var b := bounds(a, p)
		out.append({"a": a, "dist": distance(a, p), "dz": b.x - pos.y if pos.y < b.x else minf(b.y - pos.y, 0.0)})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.dist + absf(x.dz) * 5.0 < y.dist + absf(y.dz) * 5.0)
	return out.slice(0, n)


## Höhe, bis zu der man an dieser Stelle steigen darf. Ein offener Segelflugsektor schiebt die
## Grenze von C und D auf seine Oberkante.
func ceiling(pos: Vector3) -> float:
	var p := Vector2(pos.x, pos.z)
	var secs := list.filter(func(a: Dictionary) -> bool: return a.cls == "W" and active(a) and covers(a, p))
	var c := INF
	for a in list:
		if not warns(a) or not covers(a, p):
			continue
		var b := bounds(a, p)
		var lo := b.x
		if a.cls in ["C", "D"]:
			for q in secs:
				if lo >= float(q.lo) - 1.0 and lo < float(q.hi):
					lo = q.hi
		if lo > pos.y and lo < b.y:
			c = minf(c, lo)
	return c


static func height_text(h: float, agl: bool) -> String:
	if h <= 0.0:
		return "Grund"
	return "%d m%s" % [roundi(h), " ü. Grund" if agl else ""]


func limits(a: Dictionary) -> String:
	if float(a.lo) > 0.0 and not a.lo_agl and not a.hi_agl:
		return "%d bis %d m" % [roundi(a.lo), roundi(a.hi)]
	return "%s bis %s" % [height_text(a.lo, a.lo_agl), height_text(a.hi, a.hi_agl)]


static func title(a: Dictionary) -> String:
	var n: String = a.name
	return n if a.cls in ["CTR", "TMZ", "RMZ", "R", "Q"] else ("Sektor " if a.cls == "W" else str(a.cls) + " ") + n


## Kurz genug für Listen, der Sektorbuchstabe am Ende bleibt lesbar
static func short(a: Dictionary) -> String:
	return title(a).replace("Düsseldorf/Köln-Bonn", "Düss./Köln").replace("Münster-Osnabrück", "Münster-Osn.")


# ------------------------------------------------------------------
# Freigaben
# ------------------------------------------------------------------

func toggle_release(a: Dictionary) -> void:
	if released.has(a.id):
		released.erase(a.id)
	else:
		released[a.id] = true


## Lufträume entlang einer Aufgabe gelten als freigegeben (die Aufgaben führen teils hindurch)
func release_course(path: PackedVector2Array, width := COURSE_WIDTH) -> int:
	var n := released.size()
	for a in list:
		if not KINDS[a.cls][2]:
			continue
		for i in path.size() - 1:
			if _near_path(a, path[i], path[i + 1], width):
				released[a.id] = true
				break
	return released.size() - n


## Rennen ohne pauschale Freigabe: frei ist nur, was über einem Wendepunkt fast bis zum Boden reicht
func release_points(points: Array) -> void:
	for q in points:
		var p: Vector2 = q.pos
		for a in column(p):
			if KINDS[a.cls][2] and bounds(a, p).x < _terrain.height_at(p.x, p.y) + AirspaceGuide.FLY_UNDER:
				released[a.id] = true


## Ist jemand an pos in einem Luftraum, für den er eine Freigabe bräuchte? free = freigegebene ids
func intruded(pos: Vector3, free: Dictionary) -> String:
	for a in list:
		if KINDS[a.cls][2] and not free.has(a.id) and active(a) and _hit(a, pos):
			return title(a)
	return ""


static func _near_path(a: Dictionary, p: Vector2, q: Vector2, width: float) -> bool:
	if not (a.box as Rect2).grow(width).intersects(Rect2(p, Vector2.ZERO).expand(q).grow(1.0)):
		return false
	if covers(a, p) or covers(a, q):
		return true
	var poly: PackedVector2Array = a.poly
	for i in poly.size():
		var c := Geometry2D.get_closest_points_between_segments(p, q, poly[i], poly[(i + 1) % poly.size()])
		if c[0].distance_to(c[1]) < width:
			return true
	return false


## Start in einer Kontrollzone: der Turm weiß Bescheid
func release_at(p: Vector2) -> void:
	for a in list:
		if a.cls in ["CTR", "R"] and covers(a, p):
			released[a.id] = true


# ------------------------------------------------------------------
# Warnung
# ------------------------------------------------------------------

func _sector_open(p: Vector2, h: float) -> bool:
	for a in list:
		if a.cls == "W" and active(a) and h >= a.lo and h <= a.hi and covers(a, p):
			return true
	return false


## Der Kamm des Teutoburger Waldes ist im Spiel rund 1000 m höher als in echt. Auf echten
## Höhen läge der Hangflug dort mitten in Lufträumen, die in Wirklichkeit weit darüber sind.
func on_raised_ridge(pos: Vector3) -> bool:
	if pos.y - _terrain.height_at(pos.x, pos.z) > RIDGE_AGL:
		return false
	var p := Vector2(pos.x, pos.z)
	var r := _terrain.ridge_line
	for i in r.size() - 1:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, r[i], r[i + 1])) < RIDGE_WIDTH:
			return true
	return false


func _hit(a: Dictionary, pos: Vector3) -> bool:
	var p := Vector2(pos.x, pos.z)
	if not covers(a, p):
		return false
	var b := bounds(a, p)
	if pos.y < b.x or pos.y > b.y:
		return false
	return not (a.cls in ["C", "D"] and _sector_open(p, pos.y)) and not on_raised_ridge(pos)


## Zweimal je Sekunde: Ist man in einem Luftraum, oder in den nächsten 45 Sekunden?
func update(dt: float, pos: Vector3, vel: Vector3, climb: float, circling: bool, wind: Vector2, airborne: bool) -> void:
	_t += dt
	if _t < 0.5:
		return
	var step := _t
	_t = 0.0
	for k in muted.keys():
		muted[k] -= step
		if muted[k] <= 0.0:
			muted.erase(k)
	var best := {}
	var now := {}
	if on and airborne:
		# beim Kreisen zählt die Drift, nicht die augenblickliche Flugrichtung
		var v := Vector3(wind.x, 0.0, wind.y) if circling else Vector3(vel.x, 0.0, vel.z)
		v.y = clampf(climb, -3.0, 4.0)
		var reach := Rect2(Vector2(pos.x, pos.z), Vector2.ZERO).expand(Vector2(pos.x + v.x * LOOK, pos.z + v.z * LOOK)).grow(1.0)
		for a in list:
			if not (a.box as Rect2).intersects(reach) or not warns(a):
				continue
			if _hit(a, pos):
				now[a.id] = true
				if not _in.has(a.id):
					_in[a.id] = violations.size()
					violations.append([title(a), 0.0])
				violations[_in[a.id]][1] += step
				if not muted.has(a.id) and (best.is_empty() or not best.inside):
					best = {"a": a, "inside": true, "t": 0.0}
				continue
			if muted.has(a.id) or (not best.is_empty() and best.inside):
				continue
			var s := LOOK_STEP
			while s <= LOOK and (best.is_empty() or s < float(best.t)):
				if _hit(a, pos + v * s):
					best = {"a": a, "inside": false, "t": s}
					break
				s += LOOK_STEP
	for k in _in.keys():
		if not now.has(k):
			_in.erase(k)
	if not best.is_empty() and (int(best.a.id) != _last_id or (best.inside and not _last_inside)):
		event = ("Im Luftraum: %s, %s" if best.inside else "Luftraum voraus: %s, %s") % [title(best.a), limits(best.a)]
		_last_id = best.a.id
		_last_inside = best.inside
	if best.is_empty() and not alarm.is_empty():
		_calm = 0.0
	alarm = best
	if best.is_empty():
		_calm += step
		if _calm > 30.0:         # erst nach einer Ruhezeit wieder neu ansagen, sonst plappert es am Rand
			_last_id = -1
			_last_inside = false


var _calm := 0.0
