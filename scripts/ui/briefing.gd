class_name WeatherBriefing
extends VBoxContainer
## Wetterbriefing vor dem Flug: Kennzahlen des Tages, Stundentabelle und Temp-Diagramm.
## Rechnet mit derselben Wetterklasse wie der Flug (gleiche Lage, gleicher Tages-Seed).

var weather: Weather
var _info: Label
var _table: Label
var _diagram: TempDiagram


func _init() -> void:
	add_theme_constant_override("separation", 8)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(820, 0)
	add_child(_info)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	add_child(hb)
	_table = Label.new()
	_table.add_theme_font_override("font", _mono())
	_table.add_theme_font_size_override("font_size", 14)
	hb.add_child(_table)
	_diagram = TempDiagram.new()
	_diagram.custom_minimum_size = Vector2(360, 330)
	hb.add_child(_diagram)


static func _mono() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Menlo", "Monaco", "Courier New", "monospace"])
	return f


## Briefing für eine Lage und einen Tages-Seed neu berechnen
func show_day(preset: String, day_seed: int, wind_from_override: float = -1.0) -> void:
	weather = Weather.new()
	weather.course = bool(Settings.get_opt("day_course", true))
	weather.apply_preset(preset)
	weather.vary(day_seed)
	if wind_from_override >= 0.0:
		weather.wind_from_deg = wind_from_override
	var w := weather
	# Thermikfenster: Aktivität über 0,3
	var t_start := -1.0
	var t_end := -1.0
	var best_t := 12.0
	var best_a := 0.0
	var t := 8.0
	while t <= 21.0:
		var s := w.state_at(t)
		if s.activity >= 0.3:
			if t_start < 0.0:
				t_start = t
			t_end = t
		if s.activity * maxf(s.depth, 0.0) > best_a:
			best_a = s.activity * maxf(s.depth, 0.0)
			best_t = t
		t += 0.25
	var s15 := w.state_at(15.0)
	var lines: Array[String] = []
	lines.append("%s, Tag Nr. %d. Sonnenaufgang 06:00, Sonnenuntergang 20:00 (bis dahin gelandet sein)." % [w.label(), day_seed % 1000])
	if t_start < 0.0:
		lines.append("Kaum nutzbare Thermik.")
	else:
		lines.append("Thermik nutzbar etwa %s bis %s Uhr, am besten gegen %s Uhr." % [Weather.clock(t_start), Weather.clock(t_end), Weather.clock(best_t)])
	if s15.blue:
		lines.append("Blauthermik: Die Luft ist zu trocken für Quellwolken (Kondensation erst in %d m, Thermik endet bei %d m). Bärte nur am Variometer, an Vögeln und kreisenden Flugzeugen erkennbar." % [roundi(s15.lcl), roundi(s15.top)])
	else:
		lines.append("Quellwolken, Basis am Nachmittag etwa %d m (Spreizung %.0f K). Thermik endet an der Inversion in %d m, Wolkenoberkante etwa %d m." % [roundi(s15.base), w.t_max - w.dewpoint, roundi(s15.top), roundi(s15.cloud_top)])
	lines.append("Boden %.0f °C (früh %.0f °C), Taupunkt %.0f °C. Typisches Steigen im Kern %.1f m/s, im Kreis etwa %.1f m/s." % [w.t_max, w.t_min, w.dewpoint, w.thermal_strength, w.thermal_strength * 0.6])
	var shear := (w.wind_2d(s15.base) - w.wind_2d(Weather.Z_REF + 300.0)).length() / maxf((s15.base - Weather.Z_REF - 300.0) / 1000.0, 0.3)
	lines.append("Wind aus %03d° mit %d km/h in 1000 m, dreht bis zur Basis auf %03d°.%s" % [roundi(w.wind_from_at(1000.0)), roundi(w.wind_2d(1000.0).length() * 3.6), roundi(w.wind_from_at(s15.base)), "  Kräftige Scherung: schwache Bärte werden zerrissen." if shear > 3.0 else ""])
	if w.cirrus_ref > 0.05:
		lines.append("Hohe Schirmbewölkung (%d %%) dämpft die Einstrahlung." % roundi(w.cirrus_ref * 100.0))
	for extra in w.briefing_notes():
		lines.append(extra)
	_info.text = "\n".join(lines)

	var tab := "Uhr    Boden  Basis   Wolken  Steigen  Wind\n"
	for h in [10, 11, 12, 13, 14, 15, 16, 17, 18, 19]:
		var s := w.state_at(float(h))
		var cl := "blau " if s.blue else "Cu   "
		if s.activity < 0.15:
			cl = "–    "
		var wd := w.wind_2d(1000.0)
		tab += "%02d:00  %4.0f°  %5d m  %s  %4.1f    %03d/%2d\n" % [h, s.ground_temp, roundi(s.base), cl, w.thermal_strength * 0.6 * s.activity, roundi(w.wind_from_at(1000.0)), roundi(wd.length() * 3.6)]
	tab += "\nSteigen = mittleres Steigen im Kreis (m/s)\nWind = Richtung/km/h in 1000 m"
	_table.text = tab
	_diagram.weather = w
	_diagram.queue_redraw()


## Temp-Diagramm: Temperatur (x) über Höhe (y)
class TempDiagram:
	extends Control
	var weather: Weather
	const Z_MAX := 4000.0
	const T_MIN := -15.0
	const T_MAX := 35.0

	func _p(temp: float, z: float) -> Vector2:
		var m := 34.0
		return Vector2(m + (temp - T_MIN) / (T_MAX - T_MIN) * (size.x - m - 8.0), size.y - 22.0 - z / Z_MAX * (size.y - 30.0))

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.1, 0.9))
		if weather == null:
			return
		var w := weather
		var f := ThemeDB.fallback_font
		for z in range(0, int(Z_MAX) + 1, 1000):
			draw_line(_p(T_MIN, z), _p(T_MAX, z), Color(1, 1, 1, 0.1))
			draw_string(f, _p(T_MIN, z) + Vector2(-32, 4), "%d" % z, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.7))
		for tc in range(-10, 36, 10):
			draw_line(_p(tc, 0), _p(tc, Z_MAX), Color(1, 1, 1, 0.08))
			draw_string(f, _p(tc, 0) + Vector2(-8, 16), "%d°" % tc, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.7))
		# Umgebung (Morgen-Temp)
		var env := PackedVector2Array()
		var z := Weather.Z_REF
		while z <= Z_MAX:
			env.append(_p(w.env_temp(z), z))
			z += 50.0
		draw_polyline(env, Color(1.0, 0.35, 0.3), 2.0)
		# Trockenadiabate vom Nachmittag bis zur Obergrenze bzw. Basis
		var s := w.state_at(15.0)
		var tg: float = s.ground_temp + 1.0
		var top: float = s.base
		draw_line(_p(tg, Weather.Z_REF), _p(tg - Weather.DRY * (top - Weather.Z_REF) / 1000.0, top), Color(1.0, 0.75, 0.2), 2.0)
		# Taupunktlinie der aufsteigenden Luft (etwa 1,8 K/km)
		draw_line(_p(w.dewpoint, Weather.Z_REF), _p(w.dewpoint - 1.8 * (s.lcl - Weather.Z_REF) / 1000.0, s.lcl), Color(0.4, 0.7, 1.0), 2.0)
		# Wolke (feuchtadiabatisch) bis zur Oberkante
		if not s.blue:
			var tb: float = tg - Weather.DRY * (top - Weather.Z_REF) / 1000.0
			draw_line(_p(tb, top), _p(tb - Weather.MOIST * (s.cloud_top - top) / 1000.0, minf(s.cloud_top, Z_MAX)), Color(0.85, 0.85, 0.9), 2.0)
			draw_line(_p(T_MIN, top), _p(T_MAX, top), Color(0.9, 0.9, 1.0, 0.5), 1.0)
			draw_string(f, _p(T_MAX, top) + Vector2(-70, -4), "Basis %d" % roundi(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.9, 1.0))
		else:
			draw_string(f, _p(T_MAX, top) + Vector2(-110, -4), "Obergrenze %d" % roundi(top), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.8, 0.4))
		draw_line(_p(T_MIN, w.inversion), _p(T_MAX, w.inversion), Color(1.0, 0.4, 0.3, 0.35), 1.0)
		draw_string(f, _p(T_MIN, w.inversion) + Vector2(4, -4), "Inversion", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.5, 0.45))
		draw_string(f, Vector2(40, 14), "rot Temp früh  gelb Aufstieg 15 Uhr  blau Taupunkt", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.8, 0.8, 0.8))
