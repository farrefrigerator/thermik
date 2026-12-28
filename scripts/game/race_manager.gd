class_name RaceManager
extends RefCounted
## Wertung von Streckenflug und Rennen für alle Teilnehmer (Spieler und KI).
## Racing Task: Startlinie mit Startfenster und Höchsthöhe, Wendepunkt-Zylinder, Ziellinie.
## Gebietsaufgabe (AAT): Gebiete in fester Reihenfolge, Mindestzeit; je Gebiet zählt der
## Punkt, der die längste Strecke ergibt (dynamische Programmierung über die Positionen).
## Tageswertung bis 1000 Punkte relativ zum Sieger.

signal message(text: String, glider: Glider)
signal finished(glider: Glider)

const GATE_DELAY := 90.0          ## Sekunden bis das Startfenster öffnet
const FIX_SPACING := 250.0        ## AAT: Abstand gespeicherter Positionen im Gebiet
const PEN_BELLY := 50.0           ## Punktabzug: Bauchlandung nach dem Ziel (Fahrwerk vergessen)
const PEN_OUT := 100.0            ## Punktabzug: nach dem Ziel nicht am Zielflugplatz gelandet

var task: Task
var gliders: Array[Glider] = []
var race_time := 0.0              ## seit Beginn des Rennens
var gate_delay := GATE_DELAY      ## bis das Startfenster öffnet (mit Start am Boden länger)
var gp := false                   ## Grand Prix: Zeit für alle ab Öffnung, Punkte nach Platz
var relight := false              ## Start am Boden: wer vor dem ersten Wendepunkt am Startplatz landet, darf neu starten
var active := false
var terrain: Terrain
var weather: Weather


func setup(t: Task, gs: Array[Glider], terr: Terrain = null, wx: Weather = null) -> void:
	task = t
	gliders = gs
	terrain = terr
	weather = wx
	race_time = 0.0
	gate_delay = GATE_DELAY
	relight = false
	active = t != null
	for g in gliders:
		g.progress = {"next": 0, "started": false, "start_t": 0.0, "finish_t": 0.0,
			"finished": false, "out": false, "prev": Vector2(g.flight.position.x, g.flight.position.z),
			"best_dist": 0.0, "start_count": 0, "fixes": [], "aat_dist": 0.0, "aat_leg": 1,
			"aat_target": Vector2.INF, "plan_t": -999.0, "low_finish": false, "landed": false, "land": ""}
		if t and t.is_aat():
			var fx: Array = []
			for i in t.points.size():
				fx.append([])
			g.progress.fixes = fx


func gate_open() -> bool:
	return race_time >= gate_delay


func gate_countdown() -> float:
	return maxf(gate_delay - race_time, 0.0)


## Höchste erlaubte Abflughöhe über Meer: etwas unter der aktuellen Basis,
## mindestens 800 m über dem Gelände an der Startlinie
func start_limit() -> float:
	if task == null:
		return INF
	var p: Vector2 = task.points[0].pos
	var gh := terrain.height_at(p.x, p.y) if terrain else 300.0
	var base := weather.cloud_base if weather else gh + 1350.0
	return maxf(base - task.start_below_base, gh + 800.0)


func update(dt: float) -> void:
	if not active:
		return
	race_time += dt
	for g in gliders:
		# Mehrspieler: wer ein Flugzeug rechnet, wertet es auch; der Rest kommt übers Netz
		if not g.remote:
			_update_glider(g)


func _update_glider(g: Glider) -> void:
	var pr := g.progress
	var pos := Vector2(g.flight.position.x, g.flight.position.z)
	var prev: Vector2 = pr.prev
	pr.prev = pos
	if pr.finished:
		_check_landing(g)
		return
	if pr.out:
		return
	if g.flight.crashed or (g.flight.on_ground and g.flight.stopped):
		# Neustart erlaubt: am Startplatz gelandet, erster Wendepunkt noch nicht erreicht
		if relight and pr.started and int(pr.next) <= 1 and not g.flight.crashed and terrain \
				and pos.distance_to(Vector2(terrain.home_field().pos.x, terrain.home_field().pos.z)) < 1200.0:
			pr.started = false
			pr.next = 0
			pr.best_dist = 0.0
			message.emit("%s: zurück am Startplatz, neuer Start möglich" % g.pilot_name, g)
			return
		if pr.started:
			pr.out = true
			var what := "Bruch" if g.flight.crashed else "Außenlandung"
			message.emit("%s: %s nach %.1f km" % [g.pilot_name, what, score_distance(g) / 1000.0], g)
		return
	# Motorlauf nach dem Abflug beendet die Wertung an dieser Stelle, wie eine Außenlandung
	if pr.started and g.flight.motor_running():
		pr.best_dist = score_distance(g)
		pr.out = true
		message.emit("%s: Motor läuft, Wertung endet nach %.1f km" % [g.pilot_name, pr.best_dist / 1000.0], g)
		return
	var next: int = pr.next
	# Abflug (auch erneuter Abflug ist erlaubt, solange das erste Ziel nicht erreicht ist)
	if next <= 1 and gate_open() and task.crossed_line(prev, pos, false):
		if g.flight.position.y > start_limit():
			if g.is_player:
				message.emit("Abflug zu hoch: %d m über der Höchsthöhe, zählt nicht" % roundi(g.flight.position.y - start_limit()), g)
			return
		pr.started = true
		pr.start_t = race_time
		pr.next = 1
		pr.start_count += 1
		pr.erase("air_pen")
		pr.aat_leg = 1
		pr.aat_target = Vector2.INF
		if task.is_aat():
			for i in pr.fixes.size():
				pr.fixes[i] = []
		message.emit("%s: Abflug%s" % [g.pilot_name, " (erneut)" if pr.start_count > 1 else ""], g)
		if g.ai:
			g.ai.prestart = false
			g.ai.start_run = false
		return
	if not pr.started:
		return
	var last := task.points.size() - 1
	if task.is_aat():
		_update_aat(g, pos, prev)
		return
	if next < last:
		var tp: Vector2 = task.points[next]["pos"]
		if pos.distance_to(tp) < Task.TP_RADIUS:
			pr.next = next + 1
			message.emit("%s: Wendepunkt %s erreicht" % [g.pilot_name, task.points[next]["name"]], g)
	elif next == last:
		var fp: Vector2 = task.points[last]["pos"]
		if task.crossed_line(prev, pos, true) or pos.distance_to(fp) < 400.0:
			_finish(g)
	pr.best_dist = maxf(pr.best_dist, score_distance(g))


func _finish(g: Glider) -> void:
	var pr := g.progress
	pr.finished = true
	pr.finish_t = race_time + float(pr.get("air_pen", 0.0))
	pr.low_finish = g.flight.agl < task.finish_min_agl
	var extra := "  (zu tief über der Linie: nur Streckenpunkte)" if pr.low_finish else ""
	message.emit("%s im Ziel: %s%s" % [g.pilot_name, fmt_time(pr.finish_t - pr.start_t), extra], g)
	finished.emit(g)


## Nach dem Ziel muss gelandet werden, und zwar am Zielflugplatz
func _check_landing(g: Glider) -> void:
	var pr := g.progress
	if pr.get("landed", false):
		return
	var f := g.flight
	if f.crashed:
		pr.landed = true
		pr.land = "crash"
		message.emit("%s: Bruch nach dem Ziel, Zielankunft zählt nicht" % g.pilot_name, g)
	elif f.on_ground and f.stopped:
		pr.landed = true
		var at := at_goal_field(Vector2(f.position.x, f.position.z))
		if f.belly:
			pr.land = "belly"
			message.emit("%s: Bauchlandung%s, %d Punkte Abzug" % [g.pilot_name, "" if at else " außerhalb des Platzes",
				roundi(PEN_BELLY + (0.0 if at else PEN_OUT))], g)
			if not at:
				pr.land = "belly_out"
		elif at:
			pr.land = "ok"
			message.emit("%s: gelandet am Zielflugplatz" % g.pilot_name, g)
		else:
			pr.land = "out"
			message.emit("%s: nach dem Ziel außen gelandet, %d Punkte Abzug" % [g.pilot_name, roundi(PEN_OUT)], g)


## Flugplatz am Ziel (der dem Zielpunkt nächste)
func goal_field() -> Dictionary:
	if terrain == null or task == null:
		return {}
	return terrain.nearest_airfield(task.points[task.points.size() - 1].pos)


func at_goal_field(p: Vector2) -> bool:
	var af := goal_field()
	if af.is_empty():
		return true
	return p.distance_to(Vector2(af.pos.x, af.pos.z)) < 1200.0


## Zielankunft zählt (nicht zu tief über die Linie, danach kein Bruch)
func finish_valid(g: Glider) -> bool:
	var pr := g.progress
	return pr.get("finished", false) and not pr.get("low_finish", false) and str(pr.get("land", "")) != "crash"


func land_penalty(g: Glider) -> float:
	match str(g.progress.get("land", "")):
		"belly":
			return PEN_BELLY
		"belly_out":
			return PEN_BELLY + PEN_OUT
		"out":
			return PEN_OUT
	return 0.0


# ------------------------------------------------------------------
# Gebietsaufgabe
# ------------------------------------------------------------------

func _update_aat(g: Glider, pos: Vector2, prev: Vector2) -> void:
	var pr := g.progress
	var last := task.points.size() - 1
	var next: int = pr.next
	# Positionen in allen bereits erreichten bzw. aktuellen Gebieten sammeln
	for i in range(1, mini(next + 1, last)):
		if pos.distance_to(task.points[i].pos) <= task.radii[i]:
			var arr: Array = pr.fixes[i]
			if arr.is_empty() or (arr[arr.size() - 1] as Vector2).distance_to(pos) > FIX_SPACING:
				arr.append(pos)
				if arr.size() > 400:
					# ausdünnen: jeden zweiten Punkt verwerfen (Rechenzeit der Wertung)
					var thin: Array = []
					for k in arr.size():
						if k % 2 == 0 or k == arr.size() - 1:
							thin.append(arr[k])
					pr.fixes[i] = thin
	if next < last:
		if pos.distance_to(task.points[next].pos) <= task.radii[next]:
			pr.next = next + 1
			(pr.fixes[next] as Array).append(pos)
			message.emit("%s: %s erreicht" % [g.pilot_name, task.points[next].name], g)
	elif task.crossed_line(prev, pos, true) or pos.distance_to(task.points[last].pos) < 400.0:
		pr.aat_dist = _aat_best(g, true)
		_finish(g)
		return
	if race_time - float(pr.get("dp_t", -99.0)) > 5.0:
		pr.dp_t = race_time
		pr.aat_dist = _aat_best(g, false)


## Längste Strecke durch die erreichten Gebiete (je Gebiet ein gespeicherter Punkt).
## closed = bis zum Ziel, sonst bis zum letzten erreichten Gebiet.
func _aat_best(g: Glider, closed: bool) -> float:
	var pr := g.progress
	var last := task.points.size() - 1
	var reached: int = mini(int(pr.next) - 1, last - 1)
	if reached < 1:
		return 0.0
	var start: Vector2 = task.points[0].pos
	var prev_pts: Array = [start]
	var prev_best := PackedFloat32Array([0.0])
	for i in range(1, reached + 1):
		var cand: Array = pr.fixes[i]
		if cand.is_empty():
			cand = [task.points[i].pos]
		var best := PackedFloat32Array()
		best.resize(cand.size())
		for a in cand.size():
			var bv := -INF
			for b in prev_pts.size():
				bv = maxf(bv, prev_best[b] + (prev_pts[b] as Vector2).distance_to(cand[a]))
			best[a] = bv
		prev_pts = cand
		prev_best = best
	var out := 0.0
	var fin: Vector2 = task.points[last].pos
	for a in prev_pts.size():
		out = maxf(out, prev_best[a] + ((prev_pts[a] as Vector2).distance_to(fin) if closed else 0.0))
	return out


## Wohin die KI fliegen soll: nächster Wendepunkt bzw. geplanter Punkt im Gebiet
func goal_for(g: Glider) -> Dictionary:
	var pr := g.progress
	var last := task.points.size() - 1
	if not pr.started:
		# erst über die Startlinie, und zwar in Flugrichtung: wer schon jenseits steht,
		# fliegt zurück hinter die Linie
		var p0: Vector2 = task.points[0].pos
		var d := task.leg_dir(0)
		var me := Vector2(g.flight.position.x, g.flight.position.z)
		var side := (me - p0).dot(d)
		var lateral := (me - p0).cross(d)
		var along := Vector2(-d.y, d.x) * clampf(-lateral, -2000.0, 2000.0)
		# jenseits der Linie (oder seitlich außerhalb): zurück hinter die Linie, sonst darüber
		if side > 200.0 or absf(lateral) > Task.START_LINE * 0.45:
			return {"pos": p0 - d * 2500.0 + along, "final": false}
		return {"pos": p0 + d * 1500.0 + along, "final": false}
	var nx: int = clampi(int(pr.next), 1, last)
	if not task.is_aat():
		return {"pos": task.points[nx].pos, "final": nx == last}
	var leg: int = clampi(int(pr.aat_leg), 1, last)
	var pos := Vector2(g.flight.position.x, g.flight.position.z)
	# Gebiet erreicht und Zielpunkt angeflogen: weiter zum nächsten
	if leg < last and int(pr.next) > leg and pr.aat_target != Vector2.INF and pos.distance_to(pr.aat_target) < 600.0:
		pr.aat_leg = leg + 1
		leg += 1
		pr.aat_target = Vector2.INF
	if leg >= last:
		return {"pos": task.points[last].pos, "final": true}
	if pr.aat_target == Vector2.INF or race_time - float(pr.plan_t) > 60.0:
		pr.aat_target = _plan_aat(g, leg)
		pr.plan_t = race_time
	return {"pos": pr.aat_target, "final": false}


## Wie tief ins Gebiet? So, dass man knapp nach der Mindestzeit ankommt (geschätztes Tempo)
func _plan_aat(g: Glider, leg: int) -> Vector2:
	var pr := g.progress
	var last := task.points.size() - 1
	var pos := Vector2(g.flight.position.x, g.flight.position.z)
	var elapsed := race_time - float(pr.start_t) if pr.started else 0.0
	var flown := maxf(float(pr.aat_dist), 0.0)
	var v := 70.0 / 3.6
	if elapsed > 900.0 and flown > 5000.0:
		v = clampf(score_distance(g) / elapsed, 45.0 / 3.6, 140.0 / 3.6)
	var want := task.min_time + 300.0
	var best := task.points[leg].pos as Vector2
	var best_err := INF
	for f in [1.0, 0.7, 0.4, 0.1, -0.2, -0.5, -0.8]:
		var pts := _aat_points(leg, f, pos)
		var d := pos.distance_to(pts[0])
		for k in range(1, pts.size()):
			d += (pts[k - 1] as Vector2).distance_to(pts[k])
		d += (pts[pts.size() - 1] as Vector2).distance_to(task.points[last].pos)
		var t_end := elapsed + d / v
		# lieber etwas zu spät als zu früh (zu früh kostet Strecke bei gleicher Zeit)
		var err := absf(t_end - want) * (2.0 if t_end < task.min_time else 1.0)
		if err < best_err:
			best_err = err
			best = pts[0]
	return best


## Geplante Punkte in Gebiet leg und den folgenden, Tiefe f (1 = weit hinten, -1 = vorn)
func _aat_points(leg: int, f: float, from: Vector2) -> Array:
	var last := task.points.size() - 1
	var out: Array = []
	var prevp := from
	for i in range(leg, last):
		var c: Vector2 = task.points[i].pos
		var nxt: Vector2 = task.points[i + 1].pos
		# "hinten" = weg von der Linie Vorgänger -> Nachfolger, also in Richtung des Umwegs
		var dir := ((c - prevp).normalized() + (c - nxt).normalized()).normalized()
		if dir == Vector2.ZERO:
			dir = (c - prevp).normalized()
		var p := c + dir * task.radii[i] * 0.85 * f
		out.append(p)
		prevp = p
	return out


# ------------------------------------------------------------------
# Wertung
# ------------------------------------------------------------------

## Bisher gewertete Strecke (für Außenlander und Rangliste)
func score_distance(g: Glider) -> float:
	var pr := g.progress
	if not pr.get("started", false):
		return 0.0
	if pr.out and (g.flight.motor_time > 0.0 and g.flight.params.motor):
		return float(pr.get("best_dist", 0.0))    # mit Motor weitergeflogen
	if task.is_aat():
		if pr.finished:
			return float(pr.aat_dist)
		# Strecke durch erreichte Gebiete plus Fortschritt zum nächsten Gebiet
		var pos := Vector2(g.flight.position.x, g.flight.position.z)
		var nx: int = clampi(int(pr.next), 1, task.points.size() - 1)
		var base := float(pr.aat_dist)
		var from: Vector2 = task.points[nx - 1].pos if nx - 1 > 0 else task.points[0].pos
		var to: Vector2 = task.points[nx].pos
		var leg := maxf(from.distance_to(to) - task.radii[nx], 1.0)
		var prog := clampf(leg - maxf(pos.distance_to(to) - task.radii[nx], 0.0), 0.0, leg)
		return maxf(base + prog, pr.get("best_dist", 0.0))
	if pr.finished:
		return task.total_distance()
	var next: int = pr.next
	var p2 := Vector2(g.flight.position.x, g.flight.position.z)
	var done := 0.0
	for i in range(0, next - 1):
		done += task.leg_length(i)
	var l := task.leg_length(next - 1)
	var to_next := p2.distance_to(task.points[next]["pos"])
	return maxf(done + clampf(l - to_next, 0.0, l), pr.get("best_dist", 0.0))


func task_time(g: Glider) -> float:
	var pr := g.progress
	if gp:
		# gemeinsame Startzeit: Öffnung des Startfensters
		if pr.finished:
			return float(pr.finish_t) - gate_delay
		return maxf(race_time - gate_delay, 0.0) if pr.started else 0.0
	if pr.finished:
		var t: float = pr.finish_t - pr.start_t
		return maxf(t, task.min_time) if task.is_aat() else t
	if pr.started:
		return race_time - pr.start_t
	return 0.0


## Wertungsgeschwindigkeit (m/s) für Zielankünfte
func score_speed(g: Glider) -> float:
	if not g.progress.get("finished", false):
		return 0.0
	return score_distance(g) / maxf(task_time(g), 1.0)


## Tagespunkte (vereinfacht nach FAI): Zielankünfte 400 + 600 · v/v_max, wer zu tief
## durchs Ziel geht oder außen landet, bekommt nur Streckenpunkte 400 · d/d_max.
func day_points() -> Dictionary:
	if gp:
		return gp_points()
	return _fai_points()


## Grand Prix: Zielankünfte nach Zeit; je geschlagenem Zielankömmling ein Punkt,
## der Sieger einen Punkt extra. Wer nicht ankommt, bekommt nichts.
func gp_points() -> Dictionary:
	var fin: Array[Glider] = []
	for g in gliders:
		if finish_valid(g):
			fin.append(g)
	fin.sort_custom(func(a: Glider, b: Glider) -> bool: return float(a.progress.finish_t) < float(b.progress.finish_t))
	var out := {}
	for g in gliders:
		out[g.pilot_name] = 0
	for i in fin.size():
		out[fin[i].pilot_name] = fin.size() - 1 - i + (1 if i == 0 else 0)
	return out


func _fai_points() -> Dictionary:
	var vmax := 0.0
	var dmax := 1.0
	for g in gliders:
		if finish_valid(g):
			vmax = maxf(vmax, score_speed(g))
		dmax = maxf(dmax, score_distance(g))
	var out := {}
	for g in gliders:
		var p := 0.0
		if finish_valid(g) and vmax > 0.0:
			p = 400.0 + 600.0 * score_speed(g) / vmax
		else:
			p = 400.0 * minf(score_distance(g) / dmax, 1.0)
		out[g.pilot_name] = maxi(roundi(p - land_penalty(g)), 0)
	return out


## Rangliste: Zielankünfte nach Geschwindigkeit, danach nach geflogener Strecke
func ranking() -> Array[Glider]:
	var r := gliders.duplicate()
	r.sort_custom(func(a: Glider, b: Glider) -> bool:
		var fa := finish_valid(a)
		var fb := finish_valid(b)
		if fa != fb:
			return fa
		if fa:
			if gp:
				return float(a.progress.finish_t) < float(b.progress.finish_t)
			return score_speed(a) > score_speed(b)
		var da := score_distance(a)
		var db := score_distance(b)
		if absf(da - db) > 1.0:
			return da > db
		return a.flight.position.y > b.flight.position.y)
	var out: Array[Glider] = []
	for g in r:
		out.append(g)
	return out


## Mehrspieler: der Teil des Fortschritts, den andere zum Anzeigen und Werten brauchen
const NET_KEYS := ["next", "started", "start_t", "finish_t", "finished", "out", "best_dist",
	"aat_dist", "aat_leg", "low_finish", "start_count", "landed", "land"]

static func net_progress(g: Glider) -> Dictionary:
	var d := {}
	for k in NET_KEYS:
		if g.progress.has(k):
			d[k] = g.progress[k]
	return d


static func apply_net_progress(g: Glider, d: Dictionary) -> void:
	for k in NET_KEYS:
		if d.has(k):
			g.progress[k] = d[k]


func rank_of(g: Glider) -> int:
	return ranking().find(g) + 1


## Alle fertig (im Ziel, außengelandet oder Bruch)?
func all_done() -> bool:
	for g in gliders:
		var pr := g.progress
		if g.flight.crashed or pr.get("out", false):
			continue
		# im Ziel zählt erst die Landung danach
		if not (pr.get("finished", false) and pr.get("landed", false)):
			return false
	return true


static func fmt_time(t: float) -> String:
	var s := int(t)
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
