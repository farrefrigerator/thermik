class_name Task
extends RefCounted
## Streckenaufgabe: Startlinie, Wendepunkte (Zylinder), Ziellinie.

const TP_RADIUS := 500.0
const START_LINE := 6000.0
const FINISH_LINE := 2000.0

var name := ""
var description := ""
var points: Array[Dictionary] = []   ## {name, pos: Vector2}; [0] = Start, [-1] = Ziel
var weather_hint := ""               ## passendes Wetter (Menü wählt es vor), z. B. "wind"
var kind := "racing"                 ## "racing" (Wendepunkte) oder "aat" (Gebietsaufgabe)
var radii := PackedFloat32Array()    ## AAT: Gebietsradius je Punkt (0 an Start und Ziel)
var min_time := 0.0                  ## AAT: Mindestaufgabenzeit (s)
var start_below_base := 250.0        ## Abflug höchstens so weit unter der aktuellen Basis (m)
var finish_min_agl := 80.0           ## Ziellinie mindestens so hoch über Grund, sonst nur Streckenpunkte
var wind_from := -1.0                ## feste Windrichtung für diese Aufgabe (Grad), < 0 = Wetterlage
var ridge_line: PackedVector2Array   ## Hangkante (Luvseite) für Karte und KI, leer = keine


func add_point(n: String, p: Vector2, radius: float = 0.0) -> void:
	points.append({"name": n, "pos": p})
	radii.append(radius)


func is_aat() -> bool:
	return kind == "aat"


## AAT: kleinste und größte mögliche Strecke (über die nächsten bzw. fernsten Gebietsränder, grob)
func aat_distances() -> Vector2:
	var dmin := 0.0
	var dmax := 0.0
	for i in leg_count():
		var l := leg_length(i)
		dmin += maxf(l - radii[i] - radii[i + 1], 0.0)
		dmax += l + radii[i] + radii[i + 1]
	return Vector2(dmin, dmax)


func leg_count() -> int:
	return points.size() - 1


func leg_length(i: int) -> float:
	return (points[i]["pos"] as Vector2).distance_to(points[i + 1]["pos"])


func total_distance() -> float:
	var d := 0.0
	for i in leg_count():
		d += leg_length(i)
	return d


## Wohin der Wind weht (Einheitsvektor) für Hangaufgaben, sonst null
func ridge_wind_dir() -> Vector2:
	if wind_from < 0.0:
		return Vector2.ZERO
	var to := deg_to_rad(wind_from + 180.0)
	return Vector2(sin(to), -cos(to))


## Startraum vor dem Abflug: normal 3 km vor der Startlinie, am Hang auf der Kante davor
func start_area() -> Vector2:
	var p0: Vector2 = points[0]["pos"]
	if ridge_line.size() > 1:
		return _along(ridge_line, RIDGE_START_IN * 0.45)
	return p0 - leg_dir(0) * 3000.0


## Startaufstellung des i-ten Flugzeugs relativ zum Startraum (r = Zufall 0..1).
## Normal nebeneinander quer zur Strecke, am Hang hintereinander entlang der Kante.
func start_offset(i: int, n: int, r: float) -> Vector2:
	var d := leg_dir(0)
	if ridge_line.size() > 1:
		var u := ridge_wind_dir()
		return d * (float(i % 5) - 2.0) * 450.0 - u * (100.0 + 250.0 * float(i / 5)) - d * r * 200.0
	return Vector2(-d.y, d.x) * (float(i) - n * 0.5) * 350.0 - d * r * 1500.0


func leg_dir(i: int) -> Vector2:
	return ((points[i + 1]["pos"] as Vector2) - (points[i]["pos"] as Vector2)).normalized()


## Endpunkte einer Linie quer zum Schenkel (Start: erster Schenkel, Ziel: letzter)
func line_points(is_finish: bool) -> PackedVector2Array:
	var i := leg_count() - 1 if is_finish else 0
	var c: Vector2 = points[leg_count()]["pos"] if is_finish else points[0]["pos"]
	var d := leg_dir(i)
	var perp := Vector2(-d.y, d.x)
	var half := (FINISH_LINE if is_finish else START_LINE) * 0.5
	return PackedVector2Array([c - perp * half, c + perp * half])


## Strecke, die noch zu fliegen ist, wenn als nächstes Punkt next angeflogen wird
func remaining(pos: Vector2, next: int) -> float:
	if next >= points.size():
		return 0.0
	var d := pos.distance_to(points[next]["pos"])
	for i in range(next, leg_count()):
		d += leg_length(i)
	return d


static func _segments_cross(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var r := b - a
	var s := d - c
	var den := r.cross(s)
	if absf(den) < 1e-9:
		return false
	var t := (c - a).cross(s) / den
	var u := (c - a).cross(r) / den
	return t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0


## Wurde die Linie zwischen prev und cur in Schenkelrichtung überflogen?
func crossed_line(prev: Vector2, cur: Vector2, is_finish: bool) -> bool:
	var lp := line_points(is_finish)
	if not _segments_cross(prev, cur, lp[0], lp[1]):
		return false
	var d := leg_dir(leg_count() - 1 if is_finish else 0)
	return (cur - prev).dot(d) > 0.0


# ------------------------------------------------------------------
# Aufgaben aus der Landschaft erzeugen
# ------------------------------------------------------------------

## Strecken ab Borken-Hoxfeld mit echten Orten
const ROUTES := [
	["Schnupperstrecke", ["Ahaus", "Coesfeld", "Dorsten"], "Kürzere Strecke durchs Westmünsterland zum Kennenlernen, etwa eineinhalb Stunden."],
	["Münsterland-Runde", ["Rheine", "Münster", "Haltern am See"], "Mittlere Strecke, gut an einem normalen Tag."],
	["Große NRW-Runde", ["Kleve", "Krefeld", "Hagen", "Soest", "Münster"], "Niederrhein, Ruhrgebiet, Sauerlandrand, Soester Börde: starker Tag, früher Start (10:30)."],
	["Zum Teutoburger Wald", ["Rheine", "Tecklenburg", "Halle (Westf.)", "Warendorf"], "Zur großen Kante und an ihrer Luvseite entlang. Am besten ein guter Thermiktag: Bei 'windig' trägt zwar der Hang, aber der Weg dorthin ist dann mühsam."],
	["Rhein und Ruhr", ["Wesel", "Düsseldorf", "Leverkusen", "Wuppertal", "Recklinghausen"], "Den Rhein hinauf bis vor Köln und über das Bergische Land und das Ruhrgebiet zurück."],
	["Diplom-Strecke", ["Rheine", "Paderborn", "Winterberg", "Olpe", "Köln", "Wesel"], "Über 450 km um ganz NRW. Nur an einem Rekordtag und mit frühem Start."],
]

static func build_tasks(t: Terrain) -> Array[Task]:
	var tasks: Array[Task] = []
	var home: Dictionary = t.airfields[0]
	var hp := Vector2(home.pos.x, home.pos.z)
	for r in ROUTES:
		var pts: Array[Vector2] = []
		for n in r[1]:
			var lm := t.find_landmark(n)
			if lm.is_empty():
				push_warning("Wendepunkt fehlt auf der Karte: " + str(n))
				continue
			pts.append(Vector2(lm.pos.x, lm.pos.z))
		if pts.size() < 2:
			continue
		var task := Task.new()
		task.description = r[2]
		task.add_point("Start " + str(home.name), hp + (pts[0] - hp).normalized() * 2500.0)
		for i in pts.size():
			task.add_point(r[1][i], pts[i])
		task.add_point("Ziel " + str(home.name), hp)
		task.name = "%s (%.0f km)" % [r[0], task.total_distance() / 1000.0]
		tasks.append(task)
		if tasks.size() == 4:
			tasks.append_array(build_ridge_tasks(t))
	var aat := build_aat_task(t, hp, str(home.name))
	if aat:
		tasks.append(aat)
	return tasks


## Gebietsaufgabe: drei Gebiete um Orte, Mindestzeit 1:45. Wie tief man hineinfliegt,
## entscheidet man nach dem Wetter.
static func build_aat_task(t: Terrain, hp: Vector2, hname: String) -> Task:
	var pts: Array = []
	for n in ["Rheine", "Gütersloh", "Unna", "Dülmen"]:
		var lm := t.find_landmark(n)
		if lm.is_empty():
			return null
		pts.append({"name": n, "pos": Vector2(lm.pos.x, lm.pos.z)})
	var task := Task.new()
	task.kind = "aat"
	task.min_time = 180.0 * 60.0
	task.description = "Gebietsaufgabe: vier Gebiete in fester Reihenfolge, Mindestzeit 3:00. Gewertet wird der Punkt in jedem Gebiet, der die längste Strecke ergibt; wer vor der Mindestzeit ankommt, bekommt sie trotzdem angerechnet."
	var first: Vector2 = pts[0].pos
	task.add_point("Start " + hname, hp + (first - hp).normalized() * 2500.0)
	var radii_km := [14.0, 18.0, 18.0, 14.0]
	for i in pts.size():
		task.add_point("Gebiet " + str(pts[i].name), pts[i].pos, radii_km[i] * 1000.0)
	task.add_point("Ziel " + hname, hp)
	var dd := task.aat_distances()
	task.name = "Gebietsaufgabe 3:00 (%.0f bis %.0f km)" % [dd.x / 1000.0, dd.y / 1000.0]
	return task


# ------------------------------------------------------------------
# Hangflug am Teutoburger Wald: Kante über 1000 m, von Hörstel bis Horn
# ------------------------------------------------------------------

const RIDGE_START_IN := 3000.0  ## Startlinie so weit auf der Kante (davor: Startraum am Hang)
const RIDGE_LUV := 420.0        ## m vor dem Kamm: dort steht der beste Aufwind


## Luvkante zwischen zwei Stellen (km ab Hörstel): Kammlinie nach Südwesten versetzt, geglättet
static func ridge_part(t: Terrain, km0: float, km1: float) -> PackedVector2Array:
	var crest := t.ridge_line
	var out := PackedVector2Array()
	var total := _line_length(crest)
	var s := clampf(km0 * 1000.0, 0.0, total)
	var end := clampf(km1 * 1000.0, 0.0, total)
	while s <= end:
		var a := _along(crest, maxf(s - 1200.0, 0.0))
		var b := _along(crest, minf(s + 1200.0, total))
		var d := (b - a).normalized()
		out.append(_along(crest, s) + Vector2(-d.y, d.x) * RIDGE_LUV)   # rechts der Laufrichtung: Südwesten
		s += 500.0
	return _smooth(_smooth(out))


static func build_ridge_tasks(t: Terrain) -> Array[Task]:
	var out: Array[Task] = []
	if t.ridge_line.size() < 20:
		return out
	for spec in [["Hangflugstrecke", 80.0, 92.0, 3, "Hangflug an der Luvkante des Teutoburger Waldes (blaue Linie auf der Karte) zwischen Bielefeld und Oerlinghausen: dreimal hin und zurück. Startplatz ist Oerlinghausen."],
			["Teuto-Marathon", 4.0, 102.0, 1, "Die ganze Kante von Hörstel bis kurz vor Horn und zurück, immer im Hangaufwind. Über Bielefeld ist der Kamm etwas niedriger."]]:
		var line := ridge_part(t, spec[1], spec[2])
		var d := (line[line.size() - 1] - line[0]).normalized()
		var luv := Vector2(-d.y, d.x)                      # zeigt nach Südwesten
		var task := Task.new()
		task.weather_hint = "wind"
		task.wind_from = fposmod(roundf(rad_to_deg(atan2(luv.x, -luv.y))), 360.0)
		task.ridge_line = line
		task.description = "%s Wind aus %03d°, der Hang trägt bis etwa 300 m über den Kamm. Vor dem Abflug am Hang hin und her fliegen." % [spec[4], roundi(task.wind_from)]
		var start := _along(line, RIDGE_START_IN) + luv * 50.0
		# Wende etwas vor dem Kantenende: ganz außen trägt der Hang schwächer
		var turn := _along(line, _line_length(line) - 1000.0) + luv * 50.0
		var hname := _ridge_name(t, start)
		task.add_point("Start " + hname, start)
		for lap in int(spec[3]):
			if lap > 0:
				task.add_point(hname + " (Wende)", start)
			task.add_point(_ridge_name(t, turn) + ("" if lap == 0 else " (%d. Runde)" % (lap + 1)), turn)
		task.add_point("Ziel " + hname, start)
		task.name = "%s (%.0f km)" % [spec[0], task.total_distance() / 1000.0]
		out.append(task)
	return out


static func _smooth(l: PackedVector2Array) -> PackedVector2Array:
	var out := l.duplicate()
	for i in range(1, l.size() - 1):
		out[i] = (l[i - 1] + l[i] * 2.0 + l[i + 1]) * 0.25
	return out


## Beste zusammenhängende Kante über alle Windrichtungen: das Fenster aus RIDGE_SPAN Schnitten
## mit der größten Summe der (gekappten) Flankenneigung.
## Startplatz der Aufgabe: bei Hangaufgaben der nächste Platz an der Kante, sonst 0 (EDLY)
func home_index(t: Terrain) -> int:
	if ridge_line.size() < 2:
		return 0
	var best := 0
	var bd := INF
	var luv := Vector2(sin(deg_to_rad(wind_from)), -cos(deg_to_rad(wind_from)))
	for i in t.airfields.size():
		var af: Dictionary = t.airfields[i]
		var off: Vector2 = Vector2(af.pos.x, af.pos.z) - points[0].pos
		# lieber auf der Luvseite: im Lee fällt die Luft
		var dd := off.length() + (0.0 if off.dot(luv) > -500.0 else 12000.0)
		if dd < bd and float(af.runway) > 400.0 and not bool(af.big):
			bd = dd
			best = i
	return best


## Punkt in Bogenlänge s entlang einer Linie
static func _along(l: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for i in l.size() - 1:
		var seg := l[i].distance_to(l[i + 1])
		if s <= acc + seg:
			return l[i].lerp(l[i + 1], (s - acc) / maxf(seg, 1.0))
		acc += seg
	return l[l.size() - 1]


static func _ridge_name(t: Terrain, p: Vector2) -> String:
	var best := ""
	var bd := INF
	for lm in t.landmarks:
		if lm.kind != "town":
			continue
		var d := Vector2(lm.pos.x, lm.pos.z).distance_to(p)
		if d < bd:
			bd = d
			best = str(lm.name)
	return ("Hang bei " + best) if bd < 9000.0 else "Hangende"


static func _line_length(l: PackedVector2Array) -> float:
	var d := 0.0
	for i in l.size() - 1:
		d += l[i].distance_to(l[i + 1])
	return d


# ------------------------------------------------------------------
# Eigene Aufgaben (Aufgabeneditor): als Wörterbuch speichern und wieder aufbauen
# ------------------------------------------------------------------

var custom := false                  ## vom Spieler angelegt
var def := {}                        ## Beschreibung, aus der die Aufgabe gebaut wurde


## Wörterbuch: {name, kind ("racing"/"aat"), tps: [[x, z, Name, Radius], ...], min_time (s)}.
## Start (2,5 km Richtung erster Wendepunkt) und Ziel liegen am Heimatflugplatz.
static func from_def(t: Terrain, d: Dictionary) -> Task:
	var tps: Array = d.get("tps", [])
	if tps.is_empty():
		return null
	var home: Dictionary = t.airfields[0]
	var hp := Vector2(home.pos.x, home.pos.z)
	var task := Task.new()
	task.custom = true
	task.def = d.duplicate(true)
	task.kind = "aat" if str(d.get("kind", "racing")) == "aat" else "racing"
	var first := Vector2(float(tps[0][0]), float(tps[0][1]))
	task.add_point("Start " + str(home.name), hp + (first - hp).normalized() * 2500.0)
	for tp in tps:
		task.add_point(str(tp[2]), Vector2(float(tp[0]), float(tp[1])), float(tp[3]) if task.kind == "aat" else 0.0)
	task.add_point("Ziel " + str(home.name), hp)
	if task.kind == "aat":
		task.min_time = float(d.get("min_time", 7200.0))
		var dd := task.aat_distances()
		task.name = "%s (AAT %s, %.0f bis %.0f km)" % [d.get("name", "Eigene Aufgabe"), RaceManager.fmt_time(task.min_time).substr(0, 4), dd.x / 1000.0, dd.y / 1000.0]
		task.description = "Eigene Gebietsaufgabe, Mindestzeit %s." % RaceManager.fmt_time(task.min_time)
	else:
		task.name = "%s (%.0f km)" % [d.get("name", "Eigene Aufgabe"), task.total_distance() / 1000.0]
		task.description = "Eigene Aufgabe mit %d Wendepunkten." % tps.size()
	return task
