class_name FlightAnalysis
extends VBoxContainer
## Flugauswertung: Barogramm (Höhe über der Zeit) und Kennzahlen aller Piloten.

signal watch(t: float)             ## Stelle in der Wiederholung zeigen

var track: FlightTrack              ## eigene Aufzeichnung (setzt das Spiel)
var _table: Label
var _lessons: VBoxContainer
var _baro: Barogram


func _init() -> void:
	add_theme_constant_override("separation", 10)
	_baro = Barogram.new()
	_baro.custom_minimum_size = Vector2(860, 260)
	add_child(_baro)
	_lessons = VBoxContainer.new()
	_lessons.add_theme_constant_override("separation", 3)
	add_child(_lessons)
	_table = Label.new()
	_table.add_theme_font_override("font", WeatherBriefing._mono())
	_table.add_theme_font_size_override("font_size", 14)
	add_child(_table)


func show_flight(gliders: Array, player: Glider) -> void:
	_baro.gliders = gliders
	_baro.player = player
	_baro.queue_redraw()
	var t := "%-26s %7s %8s %6s %9s %6s %9s %5s\n" % ["Pilot", "Zeit", "Strecke", "Kreis", "Steigen", "Gleitz", "Vorflug", "Bärte"]
	var rows: Array = []
	for g in gliders:
		rows.append([g, (g as Glider).recorder.stats()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1].distance) > float(b[1].distance))
	for r in rows:
		var g: Glider = r[0]
		var s: Dictionary = r[1]
		t += "%-26s %7s %5.1f km %4d %% %+5.1f m/s %6s %4d km/h %5d\n" % [
			(g.pilot_name + (" (du)" if g == player and g.pilot_name != "Du" else "")).substr(0, 26),
			RaceManager.fmt_time(float(s.time)).substr(0, 7),
			float(s.distance) / 1000.0,
			roundi(float(s.circ_frac) * 100.0),
			float(s.avg_climb),
			("%d" % roundi(float(s.cruise_ld))) if float(s.cruise_ld) > 0.0 else "–",
			roundi(float(s.cruise_speed) * 3.6),
			int(s.thermals)]
	if player and player.recorder.points.size() > 10:
		var fs := player.recorder.free_score()
		t += "\nFreie Wertung (wie WeGlide): %.1f km frei%s = %.1f Punkte" % [float(fs.free_km),
			("  +  %s %.1f km" % [fs.bonus, float(fs.tri_km) if fs.bonus == "FAI-Dreieck" else float(fs.oar_km)]) if fs.bonus != "" else "", float(fs.points)]
	t += "\nKreis = Anteil Kreisflug   Steigen = mittleres Steigen im Kreis   Gleitz = Gleitzahl im Vorflug\nVorflug = Schnitt über Grund im Geradeausflug. Gute Streckenflieger kreisen wenig, steigen gut und gleiten weit."
	_table.text = t
	_show_lessons(player)


## Die teuersten Fehler zuerst, jeweils mit Tipp und Sprung in die Wiederholung
func _show_lessons(player: Glider) -> void:
	for c in _lessons.get_children():
		c.queue_free()
	_baro.marks = []
	if track == null or player == null:
		return
	var r := FlightReview.analyse(FlightReview.samples_of(track), FlightReview.polars_of(track, player.flight.params))
	var head := Label.new()
	head.add_theme_font_size_override("font_size", 18)
	if (r.items as Array).is_empty():
		head.text = "Wo ging Zeit verloren? Nichts Auffälliges, sauber geflogen." if (r.climbs as Array).size() > 1 else "Wo ging Zeit verloren? Dafür ist der Flug noch zu kurz (mindestens zwei Bärte)."
		_lessons.add_child(head)
		return
	head.text = "Wo ging Zeit verloren? Geschätzt %s in %s Streckenflug" % [FlightReview._dur(r.lost), FlightReview._dur(float(r.circle_t) + float(r.cruise_t))]
	_lessons.add_child(head)
	for i in mini((r.items as Array).size(), 5):
		var q: Dictionary = r.items[i]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var b := Button.new()
		b.text = "%d  ansehen" % (i + 1)
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void: watch.emit(maxf(float(q.t) - 10.0, 0.0)))
		hb.add_child(b)
		var l := Label.new()
		l.text = "%s verloren: %s\n%s" % [FlightReview._dur(q.lost), q.title, q.tip]
		l.add_theme_font_size_override("font_size", 14)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(l)
		_lessons.add_child(hb)
		_baro.marks.append([float(q.t) - track.t1() + player.recorder._t, i + 1])


class Barogram:
	extends Control
	var gliders: Array = []
	var player: Glider
	var marks: Array = []             ## [Zeit, Nummer] der Fehler

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.1, 0.9))
		var f := ThemeDB.fallback_font
		var t_max := 60.0
		var h_max := 500.0
		var h_min := 1e9
		for g in gliders:
			var pts: Array[Vector4] = (g as Glider).recorder.points
			if pts.size() > 0:
				t_max = maxf(t_max, pts[pts.size() - 1].w)
			for p in pts:
				h_max = maxf(h_max, p.y)
				h_min = minf(h_min, p.y)
		if h_min > h_max:
			return
		h_min = maxf(floorf(h_min / 500.0) * 500.0 - 200.0, 0.0)
		h_max = ceilf(h_max / 500.0) * 500.0
		var m := Vector2(46, 14)
		var w := size.x - m.x - 10.0
		var hh := size.y - m.y - 24.0
		var to := func(t: float, h: float) -> Vector2:
			return Vector2(m.x + t / t_max * w, m.y + hh - (h - h_min) / (h_max - h_min) * hh)
		var z := h_min
		while z <= h_max:
			draw_line(to.call(0.0, z), to.call(t_max, z), Color(1, 1, 1, 0.08))
			draw_string(f, Vector2(4, (to.call(0.0, z) as Vector2).y + 4), "%d" % roundi(z), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.7))
			z += 500.0
		var step := 600.0 if t_max > 3600.0 else 300.0
		var tt := 0.0
		while tt <= t_max:
			draw_string(f, (to.call(tt, h_min) as Vector2) + Vector2(-10, 16), "%d min" % roundi(tt / 60.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.7))
			tt += step
		for g in gliders:
			if g == player:
				continue
			_curve(g, to, Color((g as Glider).accent, 0.35), 1.0)
		if player:
			_curve(player, to, Color(1.0, 0.35, 0.2), 2.0)
		var seen: Array[float] = []
		for q in marks:
			var x: float = (to.call(maxf(float(q[0]), 0.0), h_min) as Vector2).x
			draw_line(Vector2(x, m.y), Vector2(x, m.y + hh), Color(1.0, 0.85, 0.3, 0.5))
			var row := 0                  # nahe Marken untereinander statt übereinander
			for o in seen:
				if absf(o - x) < 17.0:
					row += 1
			seen.append(x)
			var my := m.y + 8 + row * 18
			draw_circle(Vector2(x, my), 8.0, Color(1.0, 0.85, 0.3))
			draw_string(f, Vector2(x - 4, my + 4), str(q[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.BLACK)
		draw_string(f, Vector2(m.x + 6, 12), "Barogramm: Höhe über der Zeit (rot = du, Kreisflug dicker)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.85, 0.85))

	func _curve(g: Glider, to: Callable, col: Color, width: float) -> void:
		var pts: Array[Vector4] = g.recorder.points
		if pts.size() < 2:
			return
		var flags := g.recorder.circ_flags
		for i in range(1, pts.size()):
			var circ := i < flags.size() and flags[i] == 1
			draw_line(to.call(pts[i - 1].w, pts[i - 1].y), to.call(pts[i].w, pts[i].y), col, width * (2.0 if circ else 1.0))
