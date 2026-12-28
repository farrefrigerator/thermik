class_name SoaringComputer
extends RefCounted
## Rechenkern des Streckenflugrechners, nach dem Vorbild der LXNAV-Geräte (LX80xx/90xx,
## Handbuch V8 und V9): alle Zahlenfelder ("NavBoxen"), Aufwindstatistik, Schnitt der letzten
## Stunde, laufende Streckenoptimierung im Hintergrund, FAI-Flächen und verschiebbare Punkte
## der Gebietsaufgabe. Gezeichnet und bedient wird das Gerät in scripts/ui/lx_nav.gd.

const BIN := 50.0                  ## m Höhenstufe der Aufwindstatistik
const KEEP := 6                    ## so viele Aufwinde zeigt die Übersicht
const OPT_EVERY := 15.0            ## s zwischen zwei Optimierungen
const FAI_MIN := 0.28              ## kürzester Schenkel eines FAI-Dreiecks

## Alle Zahlenfelder: Kennung -> [Titel im Feld, Erklärung beim Belegen]. Titel wie im Handbuch
const BOXES := {
	"alt": ["Höhe", "Höhe über dem Meer"], "agl": ["H.Grd", "Höhe über Grund"], "gnd": ["Grund", "Geländehöhe unter dem Flugzeug"],
	"fl": ["FL", "Flugfläche"], "ias": ["IAS", "angezeigte Fahrt"], "tas": ["TAS", "wahre Fahrt"], "gs": ["Vg", "Geschwindigkeit über Grund"],
	"trk": ["TRK", "Kurs über Grund"], "hdg": ["HDG", "Steuerkurs"],
	"vario": ["Vario", "Steigen, energiekompensiert"], "varm": ["VarM", "Steigen, Mittel über 20 s"], "netto": ["Netto", "Steigen der Luft"],
	"avgfl": ["AvgFL", "mittleres Steigen aller Aufwinde des Flugs"], "thermal": ["Aufwind", "Mittel des jetzigen oder letzten Aufwinds"],
	"gain": ["Hgew.", "Höhengewinn in diesem Aufwind"], "circ": ["Kreisfl", "Kurbelanteil des Flugs"], "circ60": ["60' Kreisf", "Kurbelanteil der letzten Stunde"],
	"revt": ["Kreiszeit", "Dauer eines Vollkreises"], "g": ["G", "Lastvielfaches"], "gmax": ["G max", "größtes Lastvielfaches"], "gmin": ["G min", "kleinstes Lastvielfaches"],
	"e": ["E", "erflogene Gleitzahl, letzte zwei Minuten geradeaus"], "emc": ["Emc", "Gleitzahl zum eingestellten MC"], "reqe": ["Esoll", "nötige Gleitzahl zum Ziel"],
	"the": ["Ethw", "Gleitzahl zum Ziel mit Wind"], "eth": ["E.Th", "Gleitzahl zwischen den letzten Aufwinden"],
	"reqalt": ["Hsoll", "nötige Höhe zum Ziel"], "arr": ["Ankunft", "Ankunftshöhe über der Sicherheitshöhe"], "arr0": ["AnkMc0", "Ankunftshöhe mit MC 0"],
	"mc": ["MC", "eingestellter MacCready-Wert"], "mcreq": ["MC Soll", "größter MC, mit dem die Höhe zum Ziel reicht"], "mcnow": ["MC 4 Aufw.", "Vorschlag: Mittel der letzten vier Aufwinde"],
	"stf": ["SF", "Sollfahrt"], "stfreq": ["SF soll", "Fahrt, die die Höhe bis zum Ziel gerade aufbraucht"],
	"flap": ["WK ist", "Wölbklappe"], "flapreq": ["WK soll", "beste Wölbklappe zur Fahrt"], "load": ["Fl.bel.", "Flächenbelastung"], "ballast": ["Ballast", "Wasser an Bord"], "bugs": ["Mücken", "eingestellte Verschlechterung"],
	"target": ["Ziel", "Name des Ziels"], "dis": ["Dis", "Entfernung zum Ziel oder nächsten Punkt"], "brg": ["Kurs", "Kurs zum Ziel"], "to": ["Korr", "Kurskorrektur zum Ziel"],
	"elev": ["Platzhöhe", "Höhe des Ziels"], "rwy": ["Bahn", "Bahnrichtung am Ziel"], "rwylen": ["Bahnlänge", "Bahnlänge am Ziel"],
	"ete": ["ETE", "Flugzeit bis zum Ziel, mit nötigem Kurbeln"], "eta": ["ETA", "Ankunftszeit"], "vmg": ["VMG", "Annäherung an das Ziel"], "xtrk": ["xTrk", "Ablage von der Kurslinie"],
	"wind": ["Wind", "Richtung und Stärke, mit der gerechnet wird"], "cwind": ["Windkomp.", "Rücken- (+) oder Gegenwind (-)"], "windx": ["WindX", "Seitenwind"], "towind": ["WindcZiel", "Rücken- oder Gegenwind auf dem Weg zum Ziel"],
	"time": ["Zeit", "Uhrzeit"], "fltime": ["Fl.zeit", "Flugzeit"], "motor": ["Motor", "Motorlaufzeit"], "fuel": ["Sprit", "Kraftstoff"], "watch": ["Stoppuhr", "Stoppuhr"],
	"oat": ["OAT", "Außentemperatur"], "pot": ["Pot. Temp.", "potentielle Temperatur"],
	"tdis": ["aDis", "Restdistanz der Aufgabe"], "tleg": ["Punkt", "wievielter Punkt der Aufgabe"], "ttime": ["aZeit", "Zeit auf der Aufgabe"], "trest": ["aRest", "Restzeit der Gebietsaufgabe"], "tdelta": ["aDelta", "Ankunft gegen Mindestzeit: - zu früh, + zu spät"],
	"tvreq": ["a.Vsoll", "nötiger Schnitt für die Restzeit"], "tspeed": ["Vaufg.", "Schnitt auf der Aufgabe"], "tmin": ["aMin", "kleinste mögliche Strecke"], "tmax": ["aMax", "größte mögliche Strecke"],
	"v60": ["60' V", "Schnitt der letzten Stunde"], "opt": ["Opt.", "freie Strecke, optimiert über sechs Schenkel"], "tri": ["Drk", "größtes FAI-Dreieck"], "pts": ["Punkte", "Wertung des Flugs bis jetzt"], "flown": ["Strecke", "geflogen über Grund"], "home": ["Heimat", "Entfernung zum Heimatplatz"],
	"near": ["Nächster", "nächster Flugplatz"], "neardis": ["N.Dis", "Entfernung zum nächsten Platz"], "reach": ["Plätze", "Plätze im Gleitbereich"], "place": ["Position", "nächster Ort"], "none": ["", "leeres Feld"],
	"aspup": ["LR.oben", "Höhe bis zum Luftraum über dir"], "asp": ["Luftraum", "nächster aktiver Luftraum"], "aspdis": ["LR.Dis", "Entfernung zum nächsten Luftraum in deiner Höhe"],
}

var f: FlightModel
var nav: Navigator
var fc: FlightComputer
var polar: Polar
var rec: FlightRecorder
var race: RaceManager
var glider: Glider
var weather: Weather
var terrain: Terrain
var home := {}
var mc := 1.0
var netto := 0.0
var vario_avg := 0.0

var thermals: Array = []           ## letzte Aufwinde: {h0, h1, dur, avg, bins {Stufe: [Zeit, Steigsumme]}, x, z, e, v, dis, over}
var cur := {}                      ## laufender Aufwind
var g_max := 1.0
var g_min := 1.0
var watch := 0.0                   ## Stoppuhr (s)
var watch_on := false
var aat_leg := 1                   ## Gebiet, in das der Rechner gerade führt
var aat_f := {}                    ## Gebiet -> Lage des Punkts, -1 (vorn) bis 1 (hinten)
var fai_side := 0                  ## FAI-Fläche: 0 beide Seiten, 1 rechts, -1 links
var opt := {}                      ## Ergebnis der Optimierung (FreeScore.compute)
var opt60 := 0.0                   ## optimierte Strecke der letzten Stunde (km)
var opt60_t := 0.0                 ## Zeitspanne dazu (s)
var event := ""                    ## Ansage für die Sprachausgabe, wird vom Gerät abgeholt

var _glide: Array[Vector4] = []    ## Geradeausflug: x, Energiehöhe, z, Zeit
var _t := 0.0
var _sec := 0.0
var _opt_t := 5.0
var _opt_task := -1
var _opt_new := {}
var _last_exit := {}               ## Ende des letzten Aufwinds: x, z, Höhe, Zeit, IAS-Summe
var _was_final := false
var _was_in := false


func reset() -> void:
	thermals.clear()
	cur = {}
	_glide.clear()
	_last_exit = {}
	g_max = 1.0
	g_min = 1.0
	watch = 0.0
	watch_on = false
	aat_leg = 1
	aat_f = {}
	opt = {}
	opt60 = 0.0
	opt60_t = 0.0
	event = ""
	_t = 0.0
	_opt_t = 5.0
	_was_final = false
	_was_in = false


func state() -> Dictionary:
	return {"thermals": thermals.duplicate(true), "aat_leg": aat_leg, "aat_f": aat_f.duplicate(), "watch": watch,
		"watch_on": watch_on, "g_max": g_max, "g_min": g_min, "fai_side": fai_side, "t": _t}


func set_state(d: Dictionary) -> void:
	thermals = (d.get("thermals", []) as Array).duplicate(true)
	aat_leg = int(d.get("aat_leg", 1))
	aat_f = (d.get("aat_f", {}) as Dictionary).duplicate()
	watch = float(d.get("watch", 0.0))
	watch_on = bool(d.get("watch_on", false))
	g_max = float(d.get("g_max", 1.0))
	g_min = float(d.get("g_min", 1.0))
	fai_side = int(d.get("fai_side", 0))
	_t = float(d.get("t", 0.0))


func update(dt: float) -> void:
	_t += dt
	if watch_on:
		watch += dt
	if not f.on_ground:
		g_max = maxf(g_max, f.load_factor)
		g_min = minf(g_min, f.load_factor)
	_update_thermal(dt)
	_sec += dt
	if _sec >= 1.0:
		_sec = 0.0
		_second()
	_opt_t -= dt
	_update_opt()
	if terrain and terrain.airspace:
		var air := terrain.airspace
		if weather:
			air.time = weather.time_of_day
		air.update(dt, f.position, f.velocity, vario_avg, fc.circling, nav.wind, not f.on_ground and not f.crashed)
		if air.event != "" and event == "":
			event = air.event
			air.event = ""


func _second() -> void:
	if fc.circling or f.on_ground or f.motor_running():
		_glide.clear()
	else:
		_glide.append(Vector4(f.position.x, f.position.y + f.tas * f.tas / (2.0 * Atmosphere.G), f.position.z, _t))
		if _glide.size() > 120:
			_glide.pop_front()
	# Meldung, sobald die Höhe zum fernen Ziel reicht
	var r := nav.result
	var fin: bool = not r.is_empty() and float(r.arrive) > 0.0 and not f.on_ground
	if fin and not _was_final and _t > 60.0 and float(r.dist) > 8000.0:
		event = "Endanflug erreicht"
	if fin or (not r.is_empty() and float(r.arrive) < -60.0):
		_was_final = fin
	_update_aat()


# ------------------------------------------------------------------
# Aufwinde
# ------------------------------------------------------------------

func _update_thermal(dt: float) -> void:
	if fc.circling and not f.motor_running() and not f.on_ground:
		if cur.is_empty():
			cur = {"h0": f.position.y, "h1": f.position.y, "dur": 0.0, "avg": 0.0, "bins": {}, "x": f.position.x, "z": f.position.z,
				"e": 0.0, "v": 0.0, "dis": 0.0, "over": 0.0}
			if not _last_exit.is_empty() and _t - float(_last_exit.t) > 20.0:
				var a := Vector2(_last_exit.x, _last_exit.z)
				var d := a.distance_to(Vector2(f.position.x, f.position.z))
				var loss := float(_last_exit.h) - f.position.y
				cur.dis = d
				cur.e = d / loss if loss > 10.0 else INF
				cur.v = float(_last_exit.ias) / maxf(float(_last_exit.n), 1.0)
				cur.over = maxf(float(_last_exit.way) / maxf(d, 1.0) - 1.0, 0.0)
		cur.dur += dt
		cur.h1 = f.position.y
		cur.avg = (float(cur.h1) - float(cur.h0)) / maxf(float(cur.dur), 1.0)
		var k := int(floorf(f.position.y / BIN))
		var b: Array = cur.bins.get(k, [0.0, 0.0])
		b[0] += dt
		b[1] += f.te_vario * dt
		cur.bins[k] = b
	else:
		if not cur.is_empty():
			if cur.dur > 40.0 and float(cur.h1) - float(cur.h0) > 30.0:
				thermals.append(cur)
				while thermals.size() > 12:
					thermals.pop_front()
				_last_exit = {"x": f.position.x, "z": f.position.z, "h": f.position.y, "t": _t, "ias": 0.0, "n": 0.0, "way": 0.0}
			cur = {}
		if not _last_exit.is_empty():
			_last_exit.ias += f.ias * dt
			_last_exit.n += dt
			_last_exit.way += Vector2(f.velocity.x, f.velocity.z).length() * dt


## Mittleres Steigen des jetzigen oder letzten Aufwinds
func thermal_avg() -> float:
	if not cur.is_empty() and cur.dur > 5.0:
		return cur.avg
	return float(thermals[thermals.size() - 1].avg) if not thermals.is_empty() else 0.0


## Vorschlag für den MacCready-Wert: Mittel der letzten vier Aufwinde (nach Höhe und Zeit)
func mc_proposal() -> float:
	var h := 0.0
	var t := 0.0
	for th in thermals.slice(maxi(thermals.size() - 4, 0)):
		h += float(th.h1) - float(th.h0)
		t += float(th.dur)
	return clampf(snappedf(h / t, 0.1), 0.0, 6.0) if t > 0.0 else -1.0


## Farbe eines Steigwerts gegen den MC: rot besser, gelb passend, blau schlechter
func climb_color(v: float) -> Color:
	return Color(1.0, 0.35, 0.3) if v >= mc + 0.5 else (Color(0.4, 0.65, 1.0) if v <= mc - 0.5 else Color(1.0, 0.85, 0.3))


# ------------------------------------------------------------------
# Leistung
# ------------------------------------------------------------------

func stf(n: float = NAN) -> Vector2:
	return nav.speed_to_fly(polar, mc, netto if is_nan(n) else n)


## Erflogene Gleitzahl der letzten zwei Geradeausminuten, mit Fahrt als Höhe verrechnet
func glide_ratio() -> float:
	if _glide.size() < 20:
		return NAN
	var a := _glide[0]
	var b := _glide[_glide.size() - 1]
	var loss := a.y - b.y
	var d := Vector2(b.x - a.x, b.z - a.z).length()
	return d / loss if absf(loss) > 1.0 else INF


func emc() -> float:
	var v := nav.speed_to_fly(polar, mc).x
	return v / polar.best_sink_at(v) * (1.0 - nav.bugs)


## Flugzeit bis zum Ziel: Gleiten mit der Sollfahrt, fehlende Höhe wird mit dem MC erkurbelt
func ete() -> float:
	var r := nav.result
	if r.is_empty() or r.time == INF:
		return INF
	return float(r.time) + maxf(-float(r.arrive), 0.0) / maxf(mc, 0.3)


# ------------------------------------------------------------------
# Streckenoptimierung (läuft in einem eigenen Faden, das Bild wartet nie darauf)
# ------------------------------------------------------------------

func _update_opt() -> void:
	if _opt_task >= 0:
		if WorkerThreadPool.is_task_completed(_opt_task):
			WorkerThreadPool.wait_for_task_completion(_opt_task)
			_opt_task = -1
			opt = _opt_new.all
			opt60 = _opt_new.h
			opt60_t = _opt_new.t
		return
	if _opt_t > 0.0 or rec == null or rec.points.size() < 30:
		return
	_opt_t = OPT_EVERY
	var parts: Array = rec.soaring_parts()
	_opt_task = WorkerThreadPool.add_task(_optimize.bind(parts), false, "Streckenoptimierung")


func _optimize(parts: Array) -> void:
	var best := FreeScore.compute([])
	for q in parts:
		var s := FreeScore.compute(q)
		if float(s.points) > float(best.points):
			best = s
	var out := {"all": best, "h": 0.0, "t": 0.0}
	if not parts.is_empty():
		var last: Array = parts[parts.size() - 1]
		var end: Vector4 = last[last.size() - 1]
		var hour: Array = last.filter(func(v: Vector4) -> bool: return v.w > end.w - 3600.0)
		if hour.size() > 2:
			out.h = FreeScore.compute(hour).free_km
			out.t = end.w - (hour[0] as Vector4).w
	_opt_new = out


## Beim Beenden oder Flugwechsel: laufende Rechnung abwarten
func finish() -> void:
	if _opt_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_opt_task)
		_opt_task = -1


# ------------------------------------------------------------------
# FAI-Flächen
# ------------------------------------------------------------------

## Bereich, in dem der dritte Punkt eines FAI-Dreiecks liegen muss (jeder Schenkel mindestens
## 28 % der Summe), zum Schenkel a-b. side = 1 rechts, -1 links von a nach b
static func fai_area(a: Vector2, b: Vector2, side: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := a.distance_to(b)
	if c < 1000.0:
		return out
	var ex := (b - a) / c
	var ey := Vector2(-ex.y, ex.x) * float(side)     # z zeigt nach Süden: (-y, x) ist rechts
	var p0 := c / (1.0 - 2.0 * FAI_MIN)               # beide anderen Schenkel 28 %
	var p1 := c / FAI_MIN                             # der eigene Schenkel ist der 28-%-Schenkel
	var pt := func(p: float, da: float) -> Vector2:   # da = Abstand zu a, Rest zu b
		var db := p - c - da
		var x := (da * da - db * db + c * c) / (2.0 * c)
		return a + ex * x + ey * sqrt(maxf(da * da - x * x, 0.0))
	const N := 14
	for i in N + 1:
		var p := lerpf(p0, p1, float(i) / N)
		out.append(pt.call(p, FAI_MIN * p))
	for i in range(1, N + 1):
		out.append(pt.call(p1, lerpf(FAI_MIN * p1, p1 - c - FAI_MIN * p1, float(i) / N)))
	for i in range(1, N):
		var p := lerpf(p1, p0, float(i) / N)
		out.append(pt.call(p, p - c - FAI_MIN * p))
	return out


## Grundschenkel für die FAI-Fläche: vom Abflug zum gewählten Punkt, sonst zum fernsten Punkt
## der bisherigen Flugspur
func fai_base() -> PackedVector2Array:
	if rec == null or rec.points.is_empty():
		return PackedVector2Array()
	var a := Vector2(rec._start.x, rec._start.z)
	var b := a
	if nav.mode != "apt" and not nav.route.is_empty():
		b = nav.route[0].pos
	else:
		var step := maxi(1, rec.points.size() / 300)
		for i in range(0, rec.points.size(), step):
			var q := Vector2(rec.points[i].x, rec.points[i].z)
			if a.distance_to(q) > a.distance_to(b):
				b = q
	return PackedVector2Array([a, b]) if a.distance_to(b) > 5000.0 else PackedVector2Array()


# ------------------------------------------------------------------
# Aufgabe und Gebietsaufgabe
# ------------------------------------------------------------------

func on_task() -> bool:
	return race != null and race.task != null and glider != null and glider.progress.has("next") and not bool(glider.progress.get("finished", false))


## Restliche Punkte der Aufgabe. In der Gebietsaufgabe liegen sie dort, wohin man sie geschoben hat
func task_points() -> Array:
	if not on_task():
		return []
	var t := race.task
	var last := t.points.size() - 1
	var first: int = clampi(int(glider.progress.next), 0, last)
	if t.is_aat() and bool(glider.progress.get("started", false)):
		first = clampi(aat_leg, 1, last)
	var out: Array = []
	var goal := race.goal_field()
	for i in range(first, last + 1):
		var q := aat_point(i)
		out.append({"name": ("#" if t.is_aat() and i > 0 and i < last else "") + str(t.points[i].name), "pos": q,
			"elev": terrain.height_at(q.x, q.y), "field": i == last and not goal.is_empty(), "idx": i})
	return out


## Punkt im Gebiet i: Mitte, verschoben in Richtung des Umwegs (weg von der geraden Verbindung)
func aat_point(i: int) -> Vector2:
	var t := race.task
	var c: Vector2 = t.points[i].pos
	if not t.is_aat() or i <= 0 or i >= t.points.size() - 1:
		return c
	return c + _aat_dir(i) * t.radii[i] * 0.95 * float(aat_f.get(i, 0.0))


func _aat_dir(i: int) -> Vector2:
	var t := race.task
	var c: Vector2 = t.points[i].pos
	var d: Vector2 = ((c - t.points[i - 1].pos).normalized() + (c - t.points[i + 1].pos).normalized()).normalized()
	return d if d != Vector2.ZERO else (c - t.points[i - 1].pos).normalized()


func _update_aat() -> void:
	if not on_task() or not race.task.is_aat():
		return
	var last := race.task.points.size() - 1
	var nx := int(glider.progress.next)
	if not bool(glider.progress.get("started", false)):
		aat_leg = 1
		return
	aat_leg = clampi(aat_leg, 1, maxi(mini(nx, last), 1))
	if aat_leg < last and nx > aat_leg:
		var p := Vector2(f.position.x, f.position.z)
		# weiter, sobald der gesetzte Punkt erreicht ist oder man das Gebiet wieder verlässt
		var inside := p.distance_to(race.task.points[aat_leg].pos) <= race.task.radii[aat_leg]
		if p.distance_to(aat_point(aat_leg)) < 800.0 or (_was_in and not inside):
			next_area()
			return
		_was_in = inside


func next_area() -> void:
	if on_task() and int(glider.progress.next) > aat_leg:
		aat_leg += 1
		_was_in = false
		event = "Nächstes Gebiet" if aat_leg < race.task.points.size() - 1 else "Kurs zum Ziel"
		nav._t = 0.0


## Restzeit der Gebietsaufgabe (s), negativ = Mindestzeit vorbei
func aat_rest() -> float:
	return race.task.min_time - race.task_time(glider) if on_task() and race.task.is_aat() else NAN


## Punkte aller restlichen Gebiete so schieben, dass man knapp nach der Mindestzeit ankommt
func aat_optimize() -> void:
	if not on_task() or not race.task.is_aat():
		return
	var best := 0.0
	var err := INF
	var rest := aat_rest() + 180.0
	for k in 21:
		var q := -1.0 + 0.1 * k
		for i in range(aat_leg, race.task.points.size() - 1):
			aat_f[i] = q
		var r := nav.glide(f, polar, mc, task_points())
		var e := absf(float(r.time) + maxf(-float(r.arrive), 0.0) / maxf(mc, 0.3) - rest)
		if e < err:
			err = e
			best = q
	for i in range(aat_leg, race.task.points.size() - 1):
		aat_f[i] = best
	nav._t = 0.0


func _aat_span(q: float) -> float:
	var keep := aat_f.duplicate()
	for i in range(aat_leg, race.task.points.size() - 1):
		aat_f[i] = q
	var d := 0.0
	var p := Vector2(f.position.x, f.position.z)
	for x in task_points():
		d += p.distance_to(x.pos)
		p = x.pos
	aat_f = keep
	return d


# ------------------------------------------------------------------
# Zahlenfelder
# ------------------------------------------------------------------

static func hms(t: float) -> String:
	if t == INF or is_nan(t):
		return "–"
	var s := int(absf(t))
	return "%s%d:%02d" % ["-" if t < 0.0 else "", s / 3600, (s / 60) % 60] if s >= 3600 else "%s%d:%02d" % ["-" if t < 0.0 else "", s / 60, s % 60]


static func _ld(e: float) -> String:
	return "–" if is_nan(e) else ("∞" if e > 99.0 or e < -99.0 else "%d" % roundi(e))


static func _km(m: float) -> String:
	return "%.1f" % (m / 1000.0) if m < 99950.0 else "%d" % roundi(m / 1000.0)


## [Titel, Wert, Einheit, Farbe] eines Zahlenfelds
func box(id: String) -> Array:
	var white := Color(0.95, 0.97, 1.0)
	var green := Color(0.45, 1.0, 0.5)
	var red := Color(1.0, 0.5, 0.4)
	var v := "–"
	var u := ""
	var col := white
	var r := nav.result
	var has := not r.is_empty()
	var p := Vector2(f.position.x, f.position.z)
	var gsv := Vector2(f.velocity.x, f.velocity.z)
	match id:
		"alt": v = str(roundi(f.position.y)); u = "m"
		"agl":
			v = str(roundi(f.agl)); u = "m"
			if f.agl < 300.0 and not f.on_ground: col = Color(1.0, 0.8, 0.4)
		"gnd": v = str(roundi(f.position.y - f.agl)); u = "m"
		"fl": v = "%03d" % roundi(f.position.y / 30.48)
		"ias": v = str(roundi(f.ias * 3.6)); u = "km/h"
		"tas": v = str(roundi(f.tas * 3.6)); u = "km/h"
		"gs": v = str(roundi(gsv.length() * 3.6)); u = "km/h"
		"trk": v = "%03d" % (roundi(f.track_deg()) % 360); u = "°"
		"hdg": v = "%03d" % (roundi(f.heading_deg()) % 360); u = "°"
		"vario": v = "%+.1f" % f.te_vario; u = "m/s"
		"varm": v = "%+.1f" % vario_avg; u = "m/s"
		"netto": v = "%+.1f" % netto; u = "m/s"
		"avgfl": v = "%+.1f" % (rec.circ_gain / rec.circ_time) if rec.circ_time > 30.0 else "–"; u = "m/s"
		"thermal":
			if not cur.is_empty() or not thermals.is_empty():
				v = "%+.1f" % thermal_avg(); u = "m/s"; col = climb_color(thermal_avg())
		"gain": v = "%+d" % roundi(float(cur.h1) - float(cur.h0)) if not cur.is_empty() else "–"; u = "m"
		"circ": v = str(roundi(100.0 * rec.circ_time / maxf(rec.circ_time + rec.cruise_time, 1.0))); u = "%"
		"circ60":
			var n := mini(rec.circ_flags.size(), 1800)
			v = str(roundi(100.0 * rec.circ_flags.slice(rec.circ_flags.size() - n).count(1) / maxf(n, 1.0))); u = "%"
		"revt":
			var w := absf(Atmosphere.G * tan(f.bank()) / maxf(f.tas, 10.0))
			v = str(roundi(TAU / w)) if fc.circling and w > 0.05 else "–"; u = "s"
		"g": v = "%.1f" % f.load_factor
		"gmax": v = "%.1f" % g_max
		"gmin": v = "%.1f" % g_min
		"e": v = _ld(glide_ratio())
		"emc": v = _ld(emc())
		"reqe":
			if has:
				v = _ld(r.get("req_ld", INF))
				col = green if float(r.arrive) > 0.0 else white
		"the": v = _ld(float(r.dist) / float(r.need)) if has and float(r.need) < INF and float(r.need) > 1.0 else "–"
		"eth": v = _ld(thermals[thermals.size() - 1].e) if not thermals.is_empty() and float(thermals[thermals.size() - 1].dis) > 0.0 else "–"
		"reqalt": v = str(roundi(f.position.y - float(r.arrive))) if has and r.arrive > -INF else "–"; u = "m"
		"arr", "arr0":
			var a: float = r.get("arrive" if id == "arr" else "arrive0", -INF)
			if a > -INF:
				v = "%+d" % roundi(a); u = "m"; col = green if a > 0.0 else red
		"mc": v = "%.1f" % mc; u = "m/s"
		"mcreq": v = "%.1f" % float(r.mc_req) if has and float(r.get("mc_req", -1.0)) >= 0.0 else "–"; u = "m/s"
		"mcnow": v = "%.1f" % mc_proposal() if mc_proposal() >= 0.0 else "–"; u = "m/s"
		"stf": v = str(roundi(stf().x * 3.6)); u = "km/h"
		"stfreq": v = str(roundi(nav.speed_to_fly(polar, float(r.mc_req)).x * 3.6)) if has and float(r.get("mc_req", -1.0)) >= 0.0 else "–"; u = "km/h"
		"flap": v = f.params.flap_names[clampi(roundi(f.flap_pos), 0, f.params.flap_count() - 1)] if f.params.has_flaps else "–"
		"flapreq":
			if f.params.has_flaps:
				var b := polar.best_flap(f.ias)
				v = f.params.flap_names[b]
				col = green if b == roundi(f.flap_pos) else Color(1.0, 0.6, 1.0)
		"load": v = "%.1f" % (f.params.mass / f.params.wing_area); u = "kg/m²"
		"ballast": v = str(roundi(f.params.ballast())); u = "kg"
		"bugs": v = str(roundi(nav.bugs * 100.0)); u = "%"
		"target": v = str(r.next) if has else "–"; col = green
		"dis": v = _km(r.next_dist) if has else "–"; u = "km"
		"brg": v = "%03d" % (roundi(r.bearing) % 360) if has else "–"; u = "°"
		"to":
			if has:
				var d := roundi(wrapf(float(r.bearing) - f.track_deg(), -180.0, 180.0))
				v = "%d°%s" % [absi(d), " R" if d > 0 else (" L" if d < 0 else "")]
		"elev", "rwy", "rwylen":
			var af := target_field()
			if id == "elev":
				v = str(roundi(float(_target().get("elev", 0.0)))) if has else "–"; u = "m"
			elif not af.is_empty():
				var h := roundi(float(af.heading) / 10.0)
				var lo := posmod(h - 1, 36) + 1
				var hi := posmod(h + 17, 36) + 1
				v = "%02d/%02d" % [mini(lo, hi), maxi(lo, hi)] if id == "rwy" else str(roundi(af.runway))
				u = "" if id == "rwy" else "m"
		"ete": v = hms(ete())
		"eta": v = Weather.clock(weather.time_of_day + ete() / 3600.0) if weather and ete() < 36000.0 else "–"
		"vmg":
			if has:
				v = str(roundi(gsv.dot(Vector2.from_angle(deg_to_rad(float(r.bearing) - 90.0))) * 3.6)); u = "km/h"
		"xtrk":
			var x := cross_track()
			if not is_nan(x):
				v = "%.1f %s" % [absf(x) / 1000.0, "R" if x > 0.0 else "L"]; u = "km"
		"wind": v = "%03d/%d" % [roundi(fposmod(rad_to_deg(atan2(-nav.wind.x, nav.wind.y)), 360.0)), roundi(nav.wind.length() * 3.6)]; u = "" if nav.wind_source != "forecast" else "V"
		"cwind", "windx":
			var dir := Vector2.from_angle(deg_to_rad(f.heading_deg() - 90.0))
			var c := nav.wind.dot(dir) if id == "cwind" else nav.wind.dot(Vector2(-dir.y, dir.x))
			v = "%+d" % roundi(c * 3.6) if id == "cwind" else "%d %s" % [absi(roundi(c * 3.6)), "v.L" if c > 0.0 else "v.R"]
			u = "km/h"
		"towind": v = "%+d" % roundi(nav.wind.dot(Vector2.from_angle(deg_to_rad(float(r.bearing) - 90.0))) * 3.6) if has else "–"; u = "km/h"
		"time": v = weather.time_string() if weather else "–"
		"fltime": v = hms(rec._t)
		"motor": v = hms(f.motor_time)
		"fuel": v = "%.1f" % f.motor_fuel if f.params.motor else "–"; u = "l"
		"watch": v = hms(watch)
		"oat", "pot":
			if weather:
				var t := weather.env_temp(f.position.y)
				v = "%.1f" % (t if id == "oat" else (t + 273.15) * pow(1.0 - 2.25577e-5 * f.position.y, -1.5024) - 273.15); u = "°C"
		"tdis": v = _km(r.dist) if has else "–"; u = "km"
		"tleg":
			if on_task():
				v = "%d/%d" % [clampi(aat_leg if race.task.is_aat() else int(glider.progress.next), 0, race.task.points.size() - 1), race.task.points.size() - 1]
			elif has:
				v = "noch %d" % int(r.legs)
		"ttime": v = hms(race.task_time(glider)) if _started() else "–"
		"trest":
			if _started() and race.task.is_aat():
				v = hms(aat_rest())
		"tdelta":
			if _started() and race.task.is_aat() and ete() < INF:
				var d := ete() - aat_rest()
				v = hms(d); col = red if d < 0.0 else green
		"tvreq":
			if _started() and race.task.is_aat() and aat_rest() > 60.0 and has:
				v = str(roundi(float(r.dist) / aat_rest() * 3.6)); u = "km/h"
		"tspeed": v = str(roundi(race.score_distance(glider) / race.task_time(glider) * 3.6)) if _started() and race.task_time(glider) > 30.0 else "–"; u = "km/h"
		"tmin", "tmax":
			if on_task() and race.task.is_aat():
				v = _km(_aat_span(-1.0 if id == "tmin" else 1.0)); u = "km"
		"v60": v = str(roundi(opt60 / (opt60_t / 3600.0))) if opt60_t > 600.0 else "–"; u = "km/h"
		"opt": v = "%.1f" % float(opt.get("free_km", 0.0)); u = "km"
		"tri": v = "%.1f" % float(opt.get("tri_km", 0.0)); u = "km"
		"pts": v = "%.0f" % float(opt.get("points", 0.0))
		"flown": v = _km(rec.distance); u = "km"
		"home": v = _km(p.distance_to(Vector2(home.pos.x, home.pos.z))) if not home.is_empty() else "–"; u = "km"
		"near", "neardis":
			var best := {}
			for q in nav.fields:
				if best.is_empty() or float(q.dist) < float(best.dist):
					best = q
			if not best.is_empty():
				v = str(best.name) if id == "near" else _km(best.dist)
				u = "" if id == "near" else "km"
		"reach": v = str(nav.reachable())
		"aspup":
			var c := terrain.airspace.ceiling(f.position) if terrain and terrain.airspace else INF
			if c < 3100.0:
				v = "%d" % roundi(c - f.position.y)
				u = "m"
				if c - f.position.y < 150.0:
					col = Color(1.0, 0.8, 0.3)
		"asp", "aspdis":
			for q in (terrain.airspace.nearest(f.position, 8) if terrain and terrain.airspace else []):
				if id == "asp" or q.dz == 0.0:
					v = Airspace.title(q.a) if id == "asp" else _km(q.dist)
					u = "" if id == "asp" else "km"
					break
		"place": v = terrain.places.nearest_name(p) if terrain else "–"
		"none": v = ""
	if v == "–":
		u = ""
	return [str((BOXES[id] as Array)[0]) if BOXES.has(id) else id, v, u, col]


func _started() -> bool:
	return on_task() and bool(glider.progress.get("started", false))


## Zielpunkt, zu dem der Rechner gerade führt (Eintrag mit name, pos, elev, field)
func _target() -> Dictionary:
	if nav.mode == "tsk":
		var tp := task_points()
		if not tp.is_empty():
			return tp[0]
	if not nav.route.is_empty():
		return nav.route[0]
	if nav.mode == "apt" and not home.is_empty():
		return {"name": str(home.name), "pos": Vector2(home.pos.x, home.pos.z), "elev": float(home.pos.y), "field": true}
	return {}


## Flugplatz am Ziel, {} wenn dort keiner ist
func target_field() -> Dictionary:
	var t := _target()
	if t.is_empty() or terrain == null:
		return {}
	var af := terrain.nearest_airfield(t.pos)
	return af if not af.is_empty() and Vector2(af.pos.x, af.pos.z).distance_to(t.pos) < 1500.0 else {}


## Ablage von der Linie letzter Punkt -> nächster Punkt (m, + = rechts davon)
func cross_track() -> float:
	if not _started() or nav.mode != "tsk":
		return NAN
	var i := clampi(aat_leg if race.task.is_aat() else int(glider.progress.next), 1, race.task.points.size() - 1)
	var a := aat_point(i - 1)
	var d := (aat_point(i) - a).normalized()
	return d.cross(Vector2(f.position.x, f.position.z) - a)
