class_name FlightReview
extends RefCounted
## Wo ging im Streckenflug Zeit verloren? Wertet die eigene Aufzeichnung aus und schätzt je
## Ursache die verlorenen Sekunden: schlecht zentrierte und schwache Bärte, zu langes Bleiben,
## falsche Vorfluggeschwindigkeit, Umwege. Reine Rechnung, ohne Spielzustand (Tests).

const STEP := 1.0                 ## s Abtastung
const MIN_CLIMB := 45.0           ## s, kürzeres Kreisen ist nur ein Versuch

## samples: [[Zeit, Ort, Geschwindigkeit über Grund, Fahrt (IAS), Variometer, Zustand, Bremsklappen]] in STEP-Abständen
static func samples_of(tr: FlightTrack) -> Array:
	var out: Array = []
	var next := -INF
	for i in tr.size():
		var o := i * FlightTrack.STRIDE
		var t := tr.data[o]
		if t < next:
			continue
		next = t + STEP - 0.01
		out.append([t, Vector3(tr.data[o + 1], tr.data[o + 2], tr.data[o + 3]), Vector3(tr.data[o + 8], tr.data[o + 9], tr.data[o + 10]),
			tr.data[o + 11], tr.data[o + 12], int(tr.data[o + 19]), tr.data[o + 13]])
	return out


## Polaren zur jeweils geflogenen Masse: [[ab Zeit, Polar]]
static func polars_of(tr: FlightTrack, params: GliderParams) -> Array:
	var now := params.mass
	var out: Array = []
	for m in tr.masses:
		params.mass = float(m[1])
		out.append([float(m[0]), Polar.new(params)])
	params.mass = now
	return out if not out.is_empty() else [[-INF, Polar.new(params)]]


## Energiehöhe statt Höhe: Fahrt in Höhe umsetzen (Hochziehen in den Bart) ist kein Steigen
static func _energy(raw: Array) -> Array:
	var out: Array = []
	var h := 0.0
	for i in raw.size():
		var q: Array = raw[i].duplicate()
		var p: Vector3 = q[1]
		h = p.y if i == 0 else h + float(q[4]) * clampf(float(q[0]) - float(raw[i - 1][0]), 0.0, 3.0)
		q[1] = Vector3(p.x, h, p.z)
		out.append(q)
	return out


## Anflug: die letzten 300 m vor jedem Aufsetzen gehören nicht zum Streckenflug
static func _mark_landings(raw: Array, phase: PackedByteArray) -> void:
	for i in range(1, raw.size()):
		if int(raw[i][5]) & 2 and not (int(raw[i - 1][5]) & 2):
			var top := float(raw[i][1].y) + 300.0
			var k := i
			while k >= 0 and float(raw[k][1].y) < top and i - k < 600:
				phase[k] = 0
				k -= 1


## Liefert {items: [{kind, lost, t, title, tip}], climbs, cruise_t, circle_t, lost}
## polars: eine Polare oder eine Liste aus polars_of
static func analyse(raw: Array, polars: Variant) -> Dictionary:
	var pl: Array = polars if polars is Array else [[-INF, polars]]
	var s := _energy(raw)
	var phase := PackedByteArray()        # 0 = zählt nicht (Boden, Motor, Seil), 1 = Vorflug, 2 = Kreisen
	phase.resize(s.size())
	for i in s.size():
		if int(s[i][5]) & (1 | 2 | 4 | 48 | 64 | 128) or (s[i].size() > 6 and float(s[i][6]) > 0.03):
			continue
		var a := maxi(i - 4, 0)
		var b := mini(i + 4, s.size() - 1)
		var turn := 0.0
		for k in range(a, b):
			turn += _turn(s[k][2], s[k + 1][2])
		phase[i] = 2 if absf(turn) / maxf(float(s[b][0]) - float(s[a][0]), 1.0) > 6.0 else 1
	_mark_landings(raw, phase)
	var climbs := _climbs(s, phase)
	var items: Array = []
	# mittleres Steigen des Tages: Maß für "schwach" und für die Sollfahrt
	var gain := 0.0
	var tt := 0.0
	for c in climbs:
		gain += c.gain
		tt += c.dur
	var day := gain / tt if tt > 0.0 else 0.0
	for c in climbs:
		_judge_climb(s, c, day, items)
	var cruise := _judge_cruise(s, phase, climbs, day, pl, items)
	_judge_path(s, phase, climbs, cruise, day, items)
	items = items.filter(func(q: Dictionary) -> bool: return float(q.lost) >= 15.0)
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.lost) > float(b.lost))
	var lost := 0.0
	for q in items:
		lost += q.lost
	return {"items": items, "climbs": climbs, "day": day, "circle_t": tt, "cruise_t": cruise.t, "speed": cruise.d / maxf(cruise.t + tt, 1.0), "lost": lost}


static func _turn(a: Vector3, b: Vector3) -> float:
	return rad_to_deg(wrapf(atan2(b.x, -b.z) - atan2(a.x, -a.z), -PI, PI))


## Kreisphasen: [{i0, i1, t, dur, gain, avg, best, first}]
static func _climbs(s: Array, phase: PackedByteArray) -> Array:
	var out: Array = []
	var i := 0
	while i < s.size():
		if phase[i] != 2:
			i += 1
			continue
		var j := i
		var gap := 0
		var last := i
		while j < s.size() and phase[j] != 0 and gap < 12:      # kurzes Geradeausfliegen beim Verlagern gehört dazu
			if phase[j] == 2:
				last = j
				gap = 0
			else:
				gap += 1
			j += 1
		var dur := float(s[last][0]) - float(s[i][0])
		if dur >= MIN_CLIMB:
			var g := float(s[last][1].y) - float(s[i][1].y)
			# bester zusammenhängender Vollkreis (rund 25 s)
			var best := -INF
			var bi := i
			for k in range(i, last - 24):
				var v := (float(s[k + 25][1].y) - float(s[k][1].y)) / maxf(float(s[k + 25][0]) - float(s[k][0]), 1.0)
				if v > best:
					best = v
					bi = k
			if g > 40.0:
				out.append({"i0": i, "i1": last, "t": float(s[i][0]), "dur": dur, "gain": g, "avg": g / dur, "best": maxf(best, g / dur), "bi": bi})
			else:
				out.append({"i0": i, "i1": last, "t": float(s[i][0]), "dur": dur, "gain": g, "avg": g / dur, "best": maxf(best, 0.0), "bi": bi})
		i = maxi(last, i) + 1
	return out


static func _num(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")


static func _judge_climb(s: Array, c: Dictionary, day: float, items: Array) -> void:
	var t: float = c.t
	if float(c.gain) < 40.0:
		items.append({"kind": "suche", "lost": float(c.dur) - (maxf(float(c.gain), 0.0) / day if day > 0.0 else 0.0), "t": t, "title": "Gekreist fast ohne Gewinn (%d m in %s)" % [roundi(c.gain), _dur(c.dur)],
			"tip": "Nach einem Kreis ohne Steigen weiterfliegen. Ein Bart, der nach 30 Sekunden nicht trägt, wird selten noch gut."})
		return
	# Einstieg: Zeit, bis 70 % des besten Steigens erreicht sind
	var i0: int = c.i0
	var good := i0
	for k in range(i0, mini(int(c.i1) - 12, i0 + 240)):
		var v := (float(s[k + 12][1].y) - float(s[k][1].y)) / 12.0
		if v >= float(c.best) * 0.7:
			good = k
			break
		good = k
	var t_in := float(s[good][0]) - t
	var h_in := float(s[good][1].y) - float(s[i0][1].y)
	var in_lost := t_in - maxf(h_in, 0.0) / maxf(float(c.best), 0.3)
	if in_lost > 25.0:
		items.append({"kind": "einstieg", "lost": in_lost, "t": t, "title": "Bart erst nach %s zentriert" % _dur(t_in),
			"tip": "Beim Einflug warten, bis das Steigen nachlässt, dann eindrehen. Wird es auf einer Kreisseite besser, dort kurz aufrichten und den Kreis dorthin verlagern."})
	# Ausstieg: letzte Minuten deutlich unter dem Durchschnitt
	var i1: int = c.i1
	var cut := i1
	for k in range(i1, maxi(good, i1 - 400), -1):
		if k - 25 < good:
			break
		var v := (float(s[k][1].y) - float(s[k - 25][1].y)) / maxf(float(s[k][0]) - float(s[k - 25][0]), 1.0)
		if v > float(c.avg) * 0.6:
			break
		cut = k - 25
	var t_out := float(s[i1][0]) - float(s[cut][0])
	var out_lost := t_out - (float(s[i1][1].y) - float(s[cut][1].y)) / maxf(maxf(day, float(c.avg)), 0.3)
	if out_lost > 25.0:
		items.append({"kind": "ausstieg", "lost": out_lost, "t": s[cut][0], "title": "%s zu lange oben geblieben" % _dur(t_out),
			"tip": "Das Steigen war auf unter 60 %% des Durchschnitts (%s m/s) gefallen. Dann ist der nächste Bart die bessere Wahl." % _num(c.avg)})
	# Mitte: Durchschnitt gegen den besten Vollkreis (75 % davon sind gut geflogen)
	var mid_t := maxf(float(s[cut][0]) - float(s[good][0]), 1.0)
	var mid_h := float(s[cut][1].y) - float(s[good][1].y)
	var goal := maxf(float(c.best) * 0.75, 0.3)
	var mid_lost := mid_t - maxf(mid_h, 0.0) / goal
	if mid_lost > 20.0:
		items.append({"kind": "zentrieren", "lost": mid_lost, "t": s[good][0], "title": "Nicht im Kern gekreist: %s statt möglicher %s m/s" % [_num(mid_h / mid_t), _num(c.best)],
			"tip": "Im besten Kreis stieg es mit %s m/s. Enger kreisen (40 bis 45 Grad), Fahrt ruhig halten und immer wieder zur stärkeren Seite verlagern." % _num(c.best)})
	elif day > 0.0 and float(c.avg) < day * 0.6 and float(c.gain) > 100.0:
		items.append({"kind": "schwach", "lost": float(c.dur) - float(c.gain) / day, "t": t, "title": "Schwachen Bart genommen: %s m/s (Schnitt des Fluges %s)" % [_num(c.avg), _num(day)],
			"tip": "Mit genug Höhe weiterfliegen und auf den besseren Bart warten. Nur tief ist jeder Bart recht."})


## Vorfluggeschwindigkeit gegen MacCready mit dem Steigen des nächsten Barts
static func _judge_cruise(s: Array, phase: PackedByteArray, climbs: Array, day: float, pl: Array, items: Array) -> Dictionary:
	var d := 0.0
	var t := 0.0
	var ci := 0
	var acc := {"slow": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], "fast": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]}    # Verlust, Zeit, Summe v, Summe Soll, teuerste Stelle, gleitender Verlust, größter
	var v_avg := float(s[0][3]) if not s.is_empty() else 0.0
	var w_avg := 0.0
	var pi := 0
	var burn := 0.0            ## im Vorflug verlorene Energiehöhe
	for i in range(1, s.size()):
		var dt := clampf(float(s[i][0]) - float(s[i - 1][0]), 0.0, 3.0)
		v_avg = lerpf(v_avg, s[i][3], clampf(dt / 4.0, 0.0, 1.0))
		if phase[i] != 1:
			continue
		var gs := Vector2(s[i][2].x, s[i][2].z).length()
		while pi + 1 < pl.size() and float(s[i][0]) >= float(pl[pi + 1][0]):
			pi += 1
		var polar: Polar = pl[pi][1]
		d += gs * dt
		burn -= float(s[i][4]) * dt
		t += dt
		while ci < climbs.size() and int(climbs[ci].i1) < i:
			ci += 1
		var mc := day
		if ci < climbs.size():
			if i >= int(climbs[ci].i0):
				continue
			mc = maxf(float(climbs[ci].avg), 0.0)
		if mc < 0.3 or v_avg < 18.0:
			continue
		var sk := polar.best_sink_at(v_avg)
		if sk == INF:
			continue
		var netto := clampf(float(s[i][4]) + sk, -4.0, 4.0)
		w_avg = lerpf(w_avg, netto, clampf(dt / 4.0, 0.0, 1.0))
		var vo := polar.speed_to_fly(mc, w_avg).x
		var so := polar.best_sink_at(vo)
		# gleicher Weg, Höhenunterschied in Steigzeit umgerechnet
		var own := dt - (w_avg - sk) * dt / mc
		var dt2 := v_avg * dt / vo
		var opt := dt2 - (w_avg - so) * dt2 / mc
		var a: Array = acc["slow" if v_avg < vo else "fast"]
		var l := clampf(own - opt, 0.0, dt * 2.0)
		if absf(v_avg - vo) > 4.0:
			a[0] += l
			a[1] += dt
			a[2] += v_avg * dt
			a[3] += vo * dt
			a[5] = a[5] * exp(-dt / 40.0) + l
			if a[5] > a[6]:
				a[6] = a[5]
				a[4] = s[i][0]
	for k in acc:
		var a: Array = acc[k]
		if float(a[0]) < 20.0:
			continue
		items.append({"kind": "fahrt", "lost": a[0], "t": maxf(float(a[4]) - 30.0, 0.0),
			"title": "Vorflug zu %s: im Schnitt %d statt %d km/h" % ["langsam" if k == "slow" else "schnell", roundi(a[2] / a[1] * 3.6), roundi(a[3] / a[1] * 3.6)],
			"tip": ("Auf %s des Vorflugs. " % _dur(a[1])) + ("Im Sinken andrücken, der Sollfahrtgeber zeigt es an. Den MacCready-Wert auf das zuletzt erreichte Steigen stellen." if k == "slow" else "Zu schnelles Gleiten kostet Höhe, die erst wieder erkurbelt werden muss. MacCready niedriger stellen und im Steigen Fahrt herausnehmen.")})
	return {"d": d, "t": t, "sink": maxf(burn / maxf(t, 1.0), 0.0)}


## Umwege: geflogener Vorflug gegen den geraden Weg zwischen den Bärten (Abweichung über 8 %)
static func _judge_path(s: Array, phase: PackedByteArray, climbs: Array, cruise: Dictionary, day: float, items: Array) -> void:
	var v := float(cruise.d) / maxf(float(cruise.t), 1.0)
	if v < 5.0:
		return
	var from := 0
	var ends: Array = climbs.map(func(c: Dictionary) -> Array: return [c.i0, c.i1])
	ends.append([s.size() - 1, s.size() - 1])
	for e in ends:
		var way := 0.0
		var far := 0.0
		for i in range(from + 1, int(e[0]) + 1):
			if phase[i] == 1:
				way += Vector2(s[i][1].x - s[i - 1][1].x, s[i][1].z - s[i - 1][1].z).length()
			far = maxf(far, Vector2(s[i][1].x - s[from][1].x, s[i][1].z - s[from][1].z).length())
		var a := Vector2(s[from][1].x, s[from][1].z)
		var b := Vector2(s[int(e[0])][1].x, s[int(e[0])][1].z)
		var gap := a.distance_to(b)
		# Wendepunkt dazwischen: der Weg über den fernsten Punkt ist kein Umweg
		var fair := maxf(gap, 2.0 * far - gap) if far > gap * 1.15 else gap
		# Flugzeit und die Zeit, die dabei verlorene Höhe wieder zu erkurbeln
		var lost := (way - fair * 1.08) / v * (1.0 + (float(cruise.sink) / day if day > 0.3 else 0.0))
		if way > 4000.0 and lost > 30.0:
			items.append({"kind": "umweg", "lost": lost, "t": s[from][0], "title": "Umweg: %s km geflogen, %s km Luftlinie" % [_num(way / 1000.0), _num(fair / 1000.0)],
				"tip": "Bis zu 15 Grad Abweichung zu einer guten Wolke kosten fast nichts, 30 Grad schon ein Siebtel der Zeit. Weiter vorausschauen und die übernächste Wolke mitplanen."})
		from = int(e[1])


static func _dur(sec: float) -> String:
	return "%d s" % roundi(sec) if sec < 90.0 else "%d min %02d s" % [int(sec) / 60, int(sec) % 60]


static func text_of(q: Dictionary) -> String:
	return "%s  %s" % [("-" + _dur(q.lost)).rpad(13), q.title]
