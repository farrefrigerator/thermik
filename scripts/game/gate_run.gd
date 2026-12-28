class_name GateRun
extends Node3D
## Sportliche Kurzflüge mit Start in der Luft: Überflug am Platz und Tiefflugstrecken durchs
## Gelände. Die Strecken haben Tore (Ringe), gewertet wird die Zeit vom ersten bis zum letzten
## Tor, jedes verfehlte Tor kostet Strafzeit. Wind und Wetter sind je Strecke fest, damit
## Bestzeiten vergleichbar bleiben. Neu starten im Menü (Esc).

signal message(text: String, seconds: float)
signal gate_passed(index: int, ok: bool)
signal hour_started
signal hour_done(km: float)
signal finished(seconds: float, missed: int)

const PENALTY := 10.0

## tps: [Ort oder [x, z], Mitte des Tors über Grund (m), Halbmesser (m)]. Orte aus der Karte.
const COURSES := {
	"pass": {"name": "Überflug am Platz", "weather": "normal", "wind": [250.0, 2.0],
		"text": "Start 4 km vor der Bahn in 520 m Höhe. Andrücken auf 200 bis 250 km/h, tief über die Bahn, hochziehen, Platzrunde, landen. Höchstfahrt 270 km/h (Clubklasse 248).", "tps": []},
	"kamm": {"name": "Tiefflug Teuto-Kamm", "weather": "wind", "wind": [], "ridge": [58.0, 78.0],
		"text": "20 km an der Luvkante des Teutoburger Waldes nach Südosten. Der Hang trägt: Höhe in Fahrt umsetzen und nah am Kamm bleiben.", "tps": []},
	"hermann": {"name": "Tiefflug Hermann", "weather": "normal", "wind": [215.0, 3.0], "above": 520.0,
		"text": "16 km über den Kamm nach Südosten: Stapelager Berge, Hermannsdenkmal und hinunter zu den Externsteinen. Auf dieser Linie trägt kein Hang: Starthöhe einteilen.",
		"tps": [["Stapelager Berge", 85.0, 120.0], [[76800.0, -55700.0], 90.0, 130.0], ["Hermannsdenkmal", 105.0, 120.0], [[83600.0, -51900.0], 290.0, 130.0], ["Externsteine", 160.0, 130.0]],
		"from": [68000.0, -59100.0]},
	"rursee": {"name": "Tiefflug Rursee (Eifel)", "weather": "normal", "wind": [250.0, 4.0], "above": 470.0,
		"text": "8 km durch das gewundene Tal der Rur: vom Obersee den Rursee hinab bis unter die Staumauer. Kein Hangwind: Starthöhe einteilen.",
		"tps": [[[-90529.0, 91677.0], 200.0, 130.0], [[-90225.0, 90266.0], 180.0, 130.0], [[-90697.0, 89141.0], 160.0, 130.0], [[-89796.0, 88032.0], 140.0, 130.0], [[-88355.0, 86952.0], 95.0, 130.0], [[-86185.0, 87534.0], 100.0, 130.0]],
		"from": [-91000.0, 94700.0]},
	"rhein": {"name": "Tiefflug Rhein (Siebengebirge)", "weather": "normal", "wind": [160.0, 3.0], "above": 900.0,
		"text": "20 km den Rhein hinab: an Drachenfels und Königswinter vorbei durch das Rheintal bis zur Kennedybrücke in Bonn. Kein Aufwind: Starthöhe einteilen.",
		"tps": [[[-32081.0, 92285.0], 230.0, 130.0], [[-32028.0, 89782.0], 190.0, 130.0], [[-32047.0, 87797.0], 160.0, 130.0], [[-32687.0, 85589.0], 130.0, 120.0], [[-33951.0, 83524.0], 110.0, 120.0], [[-34897.0, 81377.0], 100.0, 120.0], [[-37058.0, 79100.0], 100.0, 120.0], [[-39162.0, 76816.0], 110.0, 120.0]],
		"from": [-30151.0, 94453.0]},
	"moehne": {"name": "Tiefflug Möhnesee", "weather": "normal", "wind": [80.0, 3.0], "above": 640.0,
		"text": "11 km über den Möhnesee nach Westen, über die Staumauer und ins Möhnetal hinunter. Kein Aufwind: Starthöhe einteilen.",
		"tps": [[[32810.0, -6424.0], 170.0, 130.0], [[31200.0, -6339.0], 130.0, 120.0], [[29129.0, -6136.0], 105.0, 110.0], [[27461.0, -6605.0], 95.0, 100.0], [[25696.0, -7000.0], 125.0, 120.0], [[23032.0, -5366.0], 120.0, 120.0]],
		"from": [36200.0, -5500.0]},
	"baldeney": {"name": "Tiefflug Baldeneysee (Ruhr)", "weather": "normal", "wind": [80.0, 3.0], "above": 630.0,
		"text": "12 km die Ruhr hinab: über den Baldeneysee an der Villa Hügel vorbei, durch Werden bis zum Kettwiger See. Kein Aufwind: Starthöhe einteilen.",
		"tps": [[[-40947.0, 3809.0], 210.0, 130.0], [[-42526.0, 3447.0], 160.0, 120.0], [[-43848.0, 2597.0], 125.0, 110.0], [[-45351.0, 2885.0], 105.0, 110.0], [[-46361.0, 4503.0], 125.0, 110.0], [[-48108.0, 5694.0], 135.0, 120.0], [[-50222.0, 7581.0], 110.0, 120.0]],
		"from": [-37800.0, 4300.0]},
	"hang15": {"name": "Hangflug-Wertung 15 Minuten", "weather": "wind", "wind": [], "ridge": [4.0, 102.0], "minutes": 15.0,
		"text": "Wie weit kommst du in 15 Minuten am Teutoburger Wald? Gezählt wird der Weg entlang der Kante, hin und her, bis 700 m darüber. Die Uhr läuft, sobald du am Hang bist.", "tps": []},
	"hang60": {"name": "Hangflug-Wertung 1 Stunde", "weather": "wind", "wind": [], "ridge": [4.0, 102.0], "minutes": 60.0,
		"text": "Wie weit kommst du in einer Stunde am Teutoburger Wald? Gezählt wird der Weg entlang der Kante, hin und her, bis 700 m darüber. Die Uhr läuft, sobald du am Hang bist.", "tps": []},
}


var id := ""
var gates: Array = []             ## [{name, pos (Vector3), r, n (Vector2 Flugrichtung)}]
var hour: RidgeHour = null        ## Hangflug-Wertung statt Toren
var next := 0
var note := ""                    ## Vergleich mit der Bestzeit (setzt der Geist beim Tordurchflug)
var missed := 0
var time := 0.0
var running := false
var done := false
var start_pos := Vector3.ZERO
var start_dir := Vector2.UP
var start_ias := 110.0 / 3.6
var wind_from := -1.0
var terrain: Terrain
var _rings: Array[MeshInstance3D] = []
var _mats: Array[StandardMaterial3D] = []
var _prev := Vector3.INF


static func title(course: String) -> String:
	return str(COURSES[course].name) if COURSES.has(course) else course


func build(course: String, t: Terrain, home: Dictionary) -> void:
	clear()
	id = course
	terrain = t
	var c: Dictionary = COURSES[course]
	var pts: Array = []                 # [Name, Vector2, Höhe über Grund, Halbmesser]
	if course == "pass":
		var h := deg_to_rad(float(home.heading))
		var d := Vector2(sin(h), -cos(h))
		if d.dot(Vector2(sin(deg_to_rad(250.0)), -cos(deg_to_rad(250.0)))) < 0.0:
			d = -d                      # gegen den festen Wind aus 250 Grad
		start_dir = d
		var s := Vector2(home.pos.x, home.pos.z) - d * 4000.0
		start_pos = Vector3(s.x, float(home.pos.y) + 520.0, s.y)
	elif c.has("ridge"):
		var line := Task.ridge_part(t, c.ridge[0], c.ridge[1])
		var total := Task._line_length(line)
		var dd := (line[line.size() - 1] - line[0]).normalized()
		wind_from = fposmod(rad_to_deg(atan2(-dd.y, -dd.x)), 360.0)
		if c.has("minutes"):
			# Start am Kamm bei Bielefeld, Platz in beide Richtungen
			hour = RidgeHour.new()
			hour.setup(line, float(c.minutes), t.height_at)
			var a := Task._along(line, 76000.0 - float(c.ridge[0]) * 1000.0)
			start_dir = (Task._along(line, 77000.0 - float(c.ridge[0]) * 1000.0) - a).normalized()
			start_pos = Vector3(a.x, t.height_at(a.x, a.y) + 330.0, a.y)
			restart()
			return
		var n := 9
		for i in n:
			var q := Task._along(line, 1500.0 + (total - 2000.0) * float(i) / (n - 1))
			# etwas zum Kamm hin: dort trägt es am besten
			var to_crest := Vector2(dd.y, -dd.x) * 150.0
			pts.append(["Kamm %d" % (i + 1), q + to_crest, 95.0, 120.0])
		var s2 := line[0] - dd * 1200.0
		start_dir = dd
		start_pos = Vector3(s2.x, t.height_at(line[0].x, line[0].y) + 330.0, s2.y)
	else:
		for q in c.tps:
			var p2 := _where(t, q[0])
			pts.append([str(q[0]) if q[0] is String else "Tor", p2, float(q[1]), float(q[2])])
		var from := _where(t, c.from)
		start_dir = (Vector2(pts[0][1]) - from).normalized()
		start_pos = Vector3(from.x, t.height_at(from.x, from.y) + float(c.above), from.y)
	for i in pts.size():
		var p: Vector2 = pts[i][1]
		var a: Vector2 = pts[i - 1][1] if i > 0 else Vector2(start_pos.x, start_pos.z)
		var b: Vector2 = pts[i + 1][1] if i + 1 < pts.size() else p + (p - a)
		var n2 := ((p - a).normalized() + (b - p).normalized()).normalized()
		gates.append({"name": pts[i][0], "pos": Vector3(p.x, t.height_at(p.x, p.y) + float(pts[i][2]), p.y), "r": float(pts[i][3]), "n": n2})
	_build_rings()
	restart()


static func _where(t: Terrain, q: Variant) -> Vector2:
	if q is Array:
		return Vector2(q[0], q[1])
	var lm := t.find_landmark(str(q))
	return Vector2(lm.pos.x, lm.pos.z) if not lm.is_empty() else Vector2.ZERO


func clear() -> void:
	for r in _rings:
		r.queue_free()
	_rings.clear()
	_mats.clear()
	gates.clear()
	hour = null
	id = ""
	wind_from = -1.0


func _build_rings() -> void:
	for g in gates:
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = float(g.r) - 7.0
		tm.outer_radius = float(g.r)
		tm.rings = 40
		tm.ring_segments = 6
		mi.mesh = tm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		# Torus liegt in der Ebene x/z, seine Achse (y) zeigt in die Flugrichtung
		var n3 := Vector3(g.n.x, 0.0, g.n.y)
		mi.global_transform = Transform3D(Basis(n3.cross(Vector3.UP).normalized(), n3, Vector3.UP), g.pos)
		_rings.append(mi)
		_mats.append(mat)


func restart() -> void:
	next = 0
	missed = 0
	time = 0.0
	running = false
	done = false
	_prev = Vector3.INF
	if hour:
		hour.restart()
	_paint()


func state() -> Array:
	return [next, missed, time, running, done, hour.state() if hour else []]


func set_state(a: Array) -> void:
	next = int(a[0])
	missed = int(a[1])
	time = float(a[2])
	running = bool(a[3])
	done = bool(a[4])
	if hour and a.size() > 5 and (a[5] as Array).size() == 7:
		hour.set_state(a[5])
	_prev = Vector3.INF
	_paint()


func _paint() -> void:
	for i in _rings.size():
		_rings[i].visible = i >= next and i < next + 4
		_mats[i].albedo_color = Color(1.0, 0.45, 0.05, 0.95) if i == next else Color(1.0, 0.9, 0.35, 0.45)


## Restliche Tore für den Navigationsrechner
func nav_points() -> Array:
	var out: Array = []
	for i in range(next, gates.size()):
		var g: Dictionary = gates[i]
		out.append({"name": "Tor %d/%d" % [i + 1, gates.size()], "pos": Vector2(g.pos.x, g.pos.z), "elev": float(g.pos.y), "field": false, "gate": true})
	return out


func update(dt: float, p: Vector3, on_ground := false, motor := false) -> void:
	if hour and not done:
		var was := hour.time
		var over := hour.update(dt, p, on_ground, motor)
		time = hour.time
		running = time > 0.0
		if was == 0.0 and time > 0.0:
			hour_started.emit()
			message.emit("Die Uhr läuft: %d Minuten am Hang" % roundi(hour.limit / 60.0), 3.0)
		if over:
			done = true
			running = false
			hour_done.emit(hour.dist / 1000.0)
		return
	if done or gates.is_empty():
		return
	if running:
		time += dt
	if _prev == Vector3.INF:
		_prev = p
		return
	var g: Dictionary = gates[next]
	var n3 := Vector3(g.n.x, 0.0, g.n.y)
	var gp: Vector3 = g.pos
	var a := (_prev - gp).dot(n3)
	var b := (p - gp).dot(n3)
	if a < 0.0 and b >= 0.0:
		var hit := _prev.lerp(p, a / (a - b))
		var off := hit.distance_to(gp)
		if off <= float(g.r):
			_passed(true, off)
		elif off < 2500.0:
			_passed(false, off)
	_prev = p


func _passed(ok: bool, off: float) -> void:
	if next == 0:
		if not ok:
			message.emit("Tor 1 verfehlt (%d m daneben): Esc, \"Zurück an den Start\"" % roundi(off), 3.0)
			return
		running = true
	elif not ok:
		missed += 1
	gate_passed.emit(next, ok)
	next += 1
	var last := next >= gates.size()
	if ok and not last:
		message.emit("Tor %d von %d   %s%s" % [next, gates.size(), RaceManager.fmt_time(time) if next > 1 else "Zeit läuft", ("   " + note) if note != "" else ""], 2.5)
	elif not last:
		message.emit("Tor %d verfehlt (%d m daneben): +%d s" % [next, roundi(off), int(PENALTY)], 2.5)
	if last:
		done = true
		running = false
		finished.emit(time + PENALTY * missed, missed)
	_paint()
