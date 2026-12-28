class_name Navigator
extends RefCounted
## Navigationsrechner des Spielers: frei wählbares Ziel (Platz, Wendepunkt, Ort) oder eine
## ganze Strecke, Endanflug über alle restlichen Schenkel, Plätze im Gleitbereich und die
## Gleitweite rundum. Gerechnet wird wie in einem echten Bordrechner mit MacCready-Wert,
## Polare und dem GESCHÄTZTEN Wind (aus dem Kreisflug, vorher aus der Wettervorhersage),
## nicht mit dem wahren. Den kennt nur, wer "Wind exakt anzeigen" eingeschaltet hat.

const RESERVE := 200.0          ## m Sicherheitshöhe über dem Zielplatz (reicht für die Platzrunde)
const CLEAR := 100.0            ## m Abstand zum Gelände unterwegs
const TP_RADIUS := 1000.0       ## m: so nah gilt ein Punkt der freien Strecke als erreicht
const RANGE_DIRS := 48
const MAX_ROUTE := 12

var terrain: Terrain
var weather: Weather
var route: Array = []           ## freie Strecke: [{name, pos (Vector2), elev, field (bool)}], [0] = nächster Punkt
var fields: Array = []          ## Plätze in der Nähe: [{af, name, pos, dist, bearing, arrive}], beste Ankunft zuerst
var range_poly := PackedVector2Array()   ## Gleitweite (Weltkoordinaten x, z)
var result := {}                ## Endanflug: {label, dist, arrive, next, next_dist, bearing, blocked}
var wind := Vector2.ZERO        ## Wind, mit dem gerechnet wird (Richtung "wohin")
var wind_source := "forecast"   ## "exact", "circle", "forecast"
var mode := "apt"               ## "apt" Flugplatz, "tp" Wendepunkt, "tsk" Aufgabe oder eigene Strecke
var reserve := RESERVE          ## m Sicherheitshöhe, am Rechner einstellbar
var bugs := 0.0                 ## Mücken: um diesen Anteil schlechtere Gleitzahl (0 bis 0,3)
var marks: Array = []           ## unterwegs gemerkte Positionen (wie route-Einträge)
var _mem := {"apt": [], "tp": [], "tsk": []}   ## Ziel je Betriebsart, solange eine andere läuft
var _polar: Polar
var _v_best := 30.0             ## Fahrt des besten Gleitens (m/s IAS)
var passed := ""                ## eben erreichter Punkt (die Anzeige meldet ihn und leert das Feld)
var _t := 0.0
var _cycle := -1


func setup(t: Terrain, w: Weather) -> void:
	terrain = t
	weather = w
	route.clear()
	fields.clear()
	range_poly = PackedVector2Array()
	result = {}
	passed = ""
	mode = "apt"
	marks.clear()
	_mem = {"apt": [], "tp": [], "tsk": []}
	_t = 0.0
	_cycle = -1


## Betriebsart wechseln wie mit dem MODE-Schalter: Jede behält ihr eigenes Ziel
func set_mode(m: String) -> void:
	if m == mode:
		return
	_store()
	mode = m
	route = (_mem[m] as Array).duplicate(true)
	_cycle = -1
	_t = 0.0


func _store() -> void:
	_mem[mode] = route.duplicate(true)


## Neues Einzelziel, die Betriebsart richtet sich nach der Art des Ziels
func go_to(q: Dictionary) -> void:
	_store()
	mode = "apt" if bool(q.get("field", false)) else "tp"
	route = [q]
	_cycle = -1
	_t = 0.0


## Punkt an die Strecke hängen
func append(q: Dictionary) -> void:
	if route.size() >= MAX_ROUTE:
		return
	_store()
	route = route.duplicate(true)
	route.append(q)
	mode = "tsk" if route.size() > 1 else ("apt" if bool(q.get("field", false)) else "tp")
	_t = 0.0


func state() -> Dictionary:
	return {"mode": mode, "mem": _mem.duplicate(true), "marks": marks.duplicate(true), "reserve": reserve, "bugs": bugs}


func set_state(d: Dictionary) -> void:
	mode = str(d.get("mode", "tsk" if route.size() > 1 else "apt"))
	_mem = (d.get("mem", _mem) as Dictionary).duplicate(true)
	marks = (d.get("marks", []) as Array).duplicate(true)
	_t = 0.0


## Vorhersagewind: auf 10 Grad und 5 km/h gerundet, wie er im Briefing steht
func forecast_wind() -> Vector2:
	if weather == null:
		return Vector2.ZERO
	var w := weather.wind_2d(1000.0)
	if w.length() < 0.7:
		return Vector2.ZERO
	var a := roundf(rad_to_deg(w.angle()) / 10.0) * 10.0
	var v := roundf(w.length() * 3.6 / 5.0) * 5.0 / 3.6
	return Vector2.from_angle(deg_to_rad(a)) * v


func update(dt: float, f: FlightModel, polar: Polar, mc: float, fc: FlightComputer, exact: bool, home: Dictionary, task_points: Array) -> void:
	if terrain == null or polar == null:
		return
	if exact and weather:
		wind = weather.wind_at(Vector2(f.position.x, f.position.z), f.position.y)
		wind_source = "exact"
	elif fc != null and fc.wind_est_valid:
		wind = fc.wind_below(f.position.y)
		wind_source = "circle"
	else:
		wind = forecast_wind()
		wind_source = "forecast"
	var p := Vector2(f.position.x, f.position.z)
	if _polar != polar:
		_polar = polar
		_v_best = polar.best_glide().x
	if (mode != "tsk" or task_points.is_empty()) and route.size() > 1 and p.distance_to(route[0].pos) < TP_RADIUS:
		passed = str(route[0].name)
		route.pop_front()
		_t = 0.0
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	var pts: Array = task_points if mode == "tsk" and not task_points.is_empty() else route
	if pts.is_empty() and mode == "apt" and not home.is_empty():
		pts = [{"name": str(home.icao) if str(home.get("icao", "")) != "" else str(home.name),
			"pos": Vector2(home.pos.x, home.pos.z), "elev": float(home.pos.y), "field": true}]
	result = glide(f, polar, mc, pts)
	if not result.is_empty():
		_details(f, polar, mc, pts)
	_update_fields(f, polar, mc)
	_update_range(f, polar, mc)


## Geschwindigkeit über Grund auf dem Kurs dir (Einheitsvektor) bei Eigengeschwindigkeit v.
## Mit Vorhaltewinkel: Der Seitenwind kostet auch Fahrt. 0 = kommt nicht gegen den Wind an.
static func ground_speed(v: float, w: Vector2, dir: Vector2) -> float:
	var cross := w.x * dir.y - w.y * dir.x
	if absf(cross) >= v:
		return 0.0
	return maxf(sqrt(v * v - cross * cross) + w.dot(dir), 0.0)


## [wahre Fahrt, wahres Sinken] für den Vorflug nach MacCready in dieser Höhe
func _speeds(f: FlightModel, polar: Polar, mc: float) -> Vector2:
	var v := speed_to_fly(polar, mc).x
	var k := sqrt(Atmosphere.RHO0 / maxf(f.density, 0.5))
	return Vector2(v * k, polar.sink(v, polar.best_flap(v)) * k / (1.0 - bugs))


## Sollfahrt mit Mückenpolare: v / (s/(1-b) - n + mc) ist dieselbe Aufgabe wie mit sauberer
## Polare und um (1-b) kleinerem Steigen
func speed_to_fly(polar: Polar, mc: float, netto := 0.0) -> Vector2:
	return polar.speed_to_fly(mc * (1.0 - bugs), netto * (1.0 - bugs))


## Höhe, die in der Überfahrt steckt: alles über der Fahrt des besten Gleitens lässt sich
## hochziehen. Die Ankunftshöhe zählt sie mit und springt so beim Schnellfliegen nicht
func energy_height(f: FlightModel) -> float:
	var k := Atmosphere.RHO0 / maxf(f.density, 0.5)
	return maxf(f.ias * f.ias - _v_best * _v_best, 0.0) * k / (2.0 * Atmosphere.G)


## Endanflug über alle Punkte: Ankunftshöhe über dem letzten Punkt (nach Abzug der Reserve)
func glide(f: FlightModel, polar: Polar, mc: float, pts: Array) -> Dictionary:
	if pts.is_empty():
		return {}
	var sp := _speeds(f, polar, mc)
	var p := Vector2(f.position.x, f.position.z)
	var last: Dictionary = pts[pts.size() - 1]
	var out := {"label": str(last.name), "next": str(pts[0].name), "next_dist": p.distance_to(pts[0].pos),
		"bearing": bearing(p, pts[0].pos), "dist": 0.0, "arrive": -INF, "blocked": false, "legs": pts.size(),
		"time": INF, "need": INF, "avail": 0.0, "slopes": []}
	var need := 0.0
	var time := 0.0
	var alt := f.position.y
	out.avail = alt + energy_height(f) - float(last.elev) - (0.0 if last.get("gate", false) else reserve)
	for q in pts:
		var d := p.distance_to(q.pos)
		out.dist += d
		if d > 1.0 and need < INF:
			var gs := ground_speed(sp.x, wind, (q.pos - p) / d)
			if gs < 3.0 or sp.y == INF:
				need = INF
			else:
				out.slopes.append(sp.y / gs)
				time += d / gs
				if not out.blocked and _blocked(p, q.pos, alt - need, sp.y / gs):
					out.blocked = true
				need += d / gs * sp.y
		elif d <= 1.0:
			out.slopes.append(0.0)
		p = q.pos
	if need < INF:
		out.arrive = out.avail - need
		out.need = need
		out.time = time
	return out


## Was das Endanflugsymbol und die Felder rund um das Ziel zusätzlich brauchen
func _details(f: FlightModel, polar: Polar, mc: float, pts: Array) -> void:
	var r := result
	var zero := glide(f, polar, 0.0, pts)
	r.arrive0 = zero.arrive
	# Abweichung vom Gleitpfad in Prozent (ein Winkel im Symbol = 5 %)
	r.dev = (float(r.avail) / maxf(float(r.need), 1.0) - 1.0) * 100.0 if r.need < INF else -INF
	r.req_ld = float(r.dist) / float(r.avail) if r.avail > 1.0 else INF
	# Zu kleiner MC gegen den Wind: Mit mehr MC käme man höher an
	r.mc_low = float(glide(f, polar, mc + 0.3, pts).arrive) > float(r.arrive) + 1.0
	# Größter MC, mit dem die Höhe gerade noch reicht
	r.mc_req = -1.0
	if float(r.arrive0) >= 0.0:
		var lo := 0.0
		var hi := 6.0
		for i in 7:
			var m := (lo + hi) * 0.5
			if float(glide(f, polar, m, pts).arrive) >= 0.0:
				lo = m
			else:
				hi = m
		r.mc_req = lo
	r.ok_at = _reach_point(f, pts, r)
	r.ok0_at = _reach_point(f, pts, zero)
	# Engste Stelle über dem Gelände auf dem Weg
	r.clear = INF
	r.clear_at = Vector2.INF
	var p := Vector2(f.position.x, f.position.z)
	var h := f.position.y
	if r.need < INF:
		for i in mini(pts.size(), (r.slopes as Array).size()):
			var q: Vector2 = pts[i].pos
			var d := p.distance_to(q)
			var s := 500.0
			while s < d - (2000.0 if i == pts.size() - 1 else 0.0):
				var a := p.lerp(q, s / d)
				var m := h - s * float(r.slopes[i]) - terrain.height_at(a.x, a.y) - CLEAR
				if m < r.clear:
					r.clear = m
					r.clear_at = a
				s += 750.0
			h -= d * float(r.slopes[i])
			p = q


## Punkt auf dem Weg, ab dem die jetzige Höhe zum Ziel reicht (INF = sie reicht schon oder nie)
func _reach_point(f: FlightModel, pts: Array, r: Dictionary) -> Vector2:
	if r.need == INF or r.arrive >= 0.0 or r.avail <= 0.0 or (r.slopes as Array).size() != pts.size():
		return Vector2.INF
	var left: float = r.avail
	for i in range(pts.size() - 1, -1, -1):
		var a: Vector2 = pts[i - 1].pos if i > 0 else Vector2(f.position.x, f.position.z)
		var b: Vector2 = pts[i].pos
		var leg := a.distance_to(b) * float(r.slopes[i])
		if leg >= left:
			return b.lerp(a, left / leg)
		left -= leg
	return Vector2.INF


## Steht auf dem Gleitweg Gelände im Weg? (die letzten 2 km gehören zum Zielplatz)
func _blocked(a: Vector2, b: Vector2, h: float, slope: float) -> bool:
	var d := a.distance_to(b)
	var s := 500.0
	while s < d - 2000.0:
		var q := a.lerp(b, s / d)
		if h - s * slope < terrain.height_at(q.x, q.y) + CLEAR:
			return true
		s += 750.0
	return false


func _update_fields(f: FlightModel, polar: Polar, mc: float) -> void:
	var p := Vector2(f.position.x, f.position.z)
	var sp := _speeds(f, polar, mc)
	fields.clear()
	for af in terrain.airfields:
		var q := Vector2(af.pos.x, af.pos.z)
		var d := p.distance_to(q)
		if d > 70000.0:
			continue
		var arrive := f.position.y + energy_height(f) - float(af.pos.y) - reserve
		if d > 1.0:
			var gs := ground_speed(sp.x, wind, (q - p) / d)
			if gs < 3.0:
				continue
			arrive -= d / gs * sp.y
			if arrive > 0.0 and _blocked(p, q, f.position.y, sp.y / gs):
				arrive = -1.0
		fields.append({"af": af, "name": str(af.name), "pos": q, "dist": d, "bearing": bearing(p, q), "arrive": arrive})
	fields.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.arrive > b.arrive)


## Gleitweite in alle Richtungen: so weit reicht die Höhe bis CLEAR über dem Gelände
func _update_range(f: FlightModel, polar: Polar, mc: float) -> void:
	range_poly.clear()
	if f.on_ground or f.agl < CLEAR:
		return
	var p := Vector2(f.position.x, f.position.z)
	var sp := _speeds(f, polar, mc)
	for k in RANGE_DIRS:
		var dir := Vector2.from_angle(TAU * float(k) / RANGE_DIRS)
		var gs := ground_speed(sp.x, wind, dir)
		var s := 0.0
		if gs > 3.0:
			var slope := sp.y / gs
			while s < 90000.0:
				var q := p + dir * (s + 600.0)
				if f.position.y - (s + 600.0) * slope < terrain.height_at(q.x, q.y) + CLEAR:
					break
				s += 600.0
		range_poly.append(p + dir * maxf(s, 60.0))


func reachable() -> int:
	var n := 0
	for q in fields:
		n += 1 if q.arrive > 0.0 else 0
	return n


static func bearing(a: Vector2, b: Vector2) -> float:
	var d := b - a
	return fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)


# ------------------------------------------------------------------
# Ziel wählen
# ------------------------------------------------------------------

## Nächster Eintrag: erst die Plätze mit der besten Ankunftshöhe, dann wieder der Heimatplatz
func cycle_field() -> String:
	var n := mini(fields.size(), 8)
	if n == 0:
		return ""
	_cycle += 1
	if _cycle >= n:
		clear()
		return ""
	var q: Dictionary = fields[_cycle]
	var c := _cycle
	go_to({"name": q.name, "pos": q.pos, "elev": float(q.af.pos.y), "field": true})
	_cycle = c
	return str(q.name)


func clear() -> void:
	_store()
	mode = "apt"
	route = []
	_cycle = -1
	_t = 0.0


## Punkt der Welt auswählen: der nächste Platz oder Wegpunkt im Umkreis r, sonst die Stelle selbst.
## append = an die Strecke anhängen, sonst neues Einzelziel.
func pick(at: Vector2, r: float, append: bool) -> Dictionary:
	var best := {}
	var bd := r
	for af in terrain.airfields:
		var d := at.distance_to(Vector2(af.pos.x, af.pos.z))
		if d < bd:
			bd = d
			best = {"name": str(af.name), "pos": Vector2(af.pos.x, af.pos.z), "elev": float(af.pos.y), "field": true}
	if best.is_empty():
		var br := INF
		for lvl in 5:
			for i in terrain.places.in_rect(Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2.0), lvl):
				var e: Array = terrain.places.list[i]
				var q := Vector2(e[2], e[3])
				var d := at.distance_to(q)
				# wichtigere Orte (kleine Stufe) werden bevorzugt
				if d < r and d + lvl * r * 0.25 < br:
					br = d + lvl * r * 0.25
					best = {"name": str(e[1]), "pos": q, "elev": terrain.height_at(q.x, q.y), "field": false}
	if best.is_empty():
		best = {"name": "Punkt", "pos": at, "elev": terrain.height_at(at.x, at.y), "field": false}
	_cycle = -1
	if append and route.size() < MAX_ROUTE:
		self.append(best)
	else:
		go_to(best)
	return best


func route_text() -> String:
	var names: Array[String] = []
	for q in route:
		names.append(str(q.name))
	return " → ".join(names)
