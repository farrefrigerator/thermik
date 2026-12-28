class_name HUD
extends Control
## Minimalistische Anzeige: Fluginstrumente (Fahrt, Variometer, Höhe),
## Klappen, Faden, Sollfahrt, Aufgabe und Meldungen. Alles per _draw.

var player: Glider
var race: RaceManager
var weather: Weather
var polar: Polar
var camera: CameraRig
var free_mode := false
var time_warp := 1
var show_help := false
var map_small: MapView
var terrain: Terrain
var home: Dictionary = {}          ## Heimatflugplatz (für den Endanflugrechner im freien Flug)
var fc := FlightComputer.new()     ## Kreisflugerkennung, Thermikassistent, Windschätzung
var circling := false              ## Spieler kreist (für Thermikassistent und Sollfahrtton)
var stf_delta := 0.0               ## Fahrt minus Sollfahrt (m/s), + = zu schnell
var wind_est := Vector2.ZERO       ## aus dem Kreisflug geschätzter Wind (Richtung "wohin")
var wind_est_valid := false
var launcher: LaunchManager       ## Startleitung (Wartezeit bis zum eigenen Start)
var lesson: Lesson                ## laufende Flugschul-Übung
var extras: FlightExtras         ## Leitungswarnung, Funk (setzt das Spiel)
var crew_text := ""               ## Doppelsitzer: wer steuert
var bladder: Bladder = null
var bladder_shown: Callable
var gate_run: GateRun = null      ## Sportflug (Überflug am Platz, Tiefflugstrecke) oder null
var comp := SoaringComputer.new() ## Streckenflugrechner: Zahlenfelder, Aufwinde, Optimierung
var lx: LxNav                      ## sein Bildschirm (unten rechts)
var nav := Navigator.new()        ## Navigationsrechner: Ziel, Endanflug, Plätze im Gleitbereich

var _font: Font
var _msgs: Array = []            ## [Text, Restzeit]
var _vario_avg := 0.0
var _vario_hist: Array[float] = []
var _hist_t := 0.0
var _netto := 0.0
var _ld_avg := 0.0


var _help_btn: Button
var _flare_shown := false


func _ready() -> void:
	_font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Knopf unten in der Mitte: blendet die Tastenbelegung am rechten Rand ein und aus
	_help_btn = Button.new()
	_help_btn.text = "Tastenbelegung"
	_help_btn.focus_mode = Control.FOCUS_NONE   # Leertaste und Co. sollen ihn nicht auslösen
	_help_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_btn.add_theme_font_size_override("font_size", 14)
	_help_btn.pressed.connect(func() -> void: show_help = not show_help)
	add_child(_help_btn)


func message(text: String, dur := 5.0) -> void:
	# lange Meldungen umbrechen, sonst laufen sie quer über das ganze Bild
	while text.length() > 92:
		var at := text.rfind(" ", 88)
		if at < 30:
			break
		_msgs.append([text.substr(0, at), dur])
		text = text.substr(at + 1)
	_msgs.append([text, dur])
	while _msgs.size() > 6:
		_msgs.pop_front()


func _process(dt: float) -> void:
	for m in _msgs:
		m[1] -= dt
	_msgs = _msgs.filter(func(m: Array) -> bool: return m[1] > 0.0)
	if player:
		var f := player.flight
		_hist_t += dt
		if _hist_t >= 0.5:
			_hist_t = 0.0
			_vario_hist.append(f.te_vario)
			if _vario_hist.size() > 40:
				_vario_hist.pop_front()
			var s := 0.0
			for v in _vario_hist:
				s += v
			_vario_avg = s / _vario_hist.size()
		if polar:
			var sink := polar.sink(f.ias, roundi(f.flap_pos))
			if sink != INF:
				_netto = lerpf(_netto, f.te_vario + sink * sqrt(Atmosphere.RHO0 / f.density), clampf(dt, 0.0, 1.0))
		var vs := -f.velocity.y
		var ld := f.ground_speed() / vs if vs > 0.05 else 99.0
		_ld_avg = lerpf(_ld_avg, clampf(ld, 0.0, 99.0), clampf(dt * 0.3, 0.0, 1.0))
		# Polare folgt der Masse (Wasserballast)
		if polar == null or polar.params != f.params or absf(polar.params.mass - _polar_mass) > 3.0:
			polar = Polar.new(f.params)
			_polar_mass = f.params.mass
		fc.update(f, _netto, dt)
		circling = fc.circling
		wind_est = fc.wind_est
		wind_est_valid = fc.wind_est_valid
		if polar and player.player:
			_feed(f)
			stf_delta = f.ias - comp.stf().x
			nav.update(dt, f, polar, player.player.mc + (float(lx.cfg.mc_off) if lx else 0.0), fc, Settings.get_opt("wind_exact", false), home, _task_points())
			if nav.passed != "":
				message("%s erreicht, weiter nach %s" % [nav.passed, nav.route[0].name], 4.0)
				if lx:
					lx.speak("%s erreicht" % nav.passed)
				nav.passed = ""
			comp.update(dt)
	_best_t -= dt
	queue_redraw()


var _polar_mass := 0.0


## Dem Streckenflugrechner die Messwerte dieses Bilds geben
func _feed(f: FlightModel) -> void:
	comp.f = f
	comp.nav = nav
	comp.fc = fc
	comp.polar = polar
	comp.rec = player.recorder
	comp.race = race
	comp.glider = player
	comp.weather = weather
	comp.terrain = terrain
	comp.home = home
	comp.mc = player.player.mc if player.player else 1.0     # zuschauen: kein eigener MC
	comp.netto = _netto
	comp.vario_avg = _vario_avg
	if terrain and terrain.airspace:
		terrain.airspace.on = Settings.get_opt("airspace", true)


## Restliche Punkte der Aufgabe für den Rechner (leer = keine Aufgabe oder schon im Ziel)
func _task_points() -> Array:
	if gate_run and not gate_run.done:
		return gate_run.nav_points()
	return comp.task_points()


## Ist das Flugzeug im Reichweitenbereich seines Ziels? Text und Farbe für die Anzeige
func glide_text(r: Dictionary) -> Array:
	var arr: float = r.get("arrive", -INF)
	if arr == -INF:
		return ["Wind zu stark", Color(1.0, 0.6, 0.4)]
	if arr > 0.0 and r.get("blocked", false):
		return ["%+d m, Berg!" % roundi(arr), Color(1.0, 0.8, 0.35)]
	return ["%+d m" % roundi(arr), Color(0.5, 1.0, 0.5) if arr > 0.0 else Color(1.0, 0.7, 0.4)]


func wind_text() -> String:
	var w := nav.wind
	var from := roundi(fposmod(rad_to_deg(atan2(-w.x, w.y)), 360.0))
	var src: String = {"exact": "", "circle": "≈", "forecast": "Vorhersage "}[nav.wind_source]
	return "Wind %s%03d° %d km/h" % [src, from, roundi(w.length() * 3.6)]


func _text(pos: Vector2, s: String, fsize := 16, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, _width := -1.0) -> void:
	var width := -1.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		pos.x -= 600.0
		width = 1200.0
	draw_string_outline(_font, pos, s, align, width, fsize, 4, Color(0, 0, 0, 0.6 * col.a))
	draw_string(_font, pos, s, align, width, fsize, col)


func _draw() -> void:
	if player == null:
		return
	var f := player.flight
	var cockpit := camera != null and camera.mode == CameraRig.Mode.COCKPIT
	if cockpit and panel_3d:
		pass                # die Instrumente sitzen im Brett (CockpitPanel)
	elif cockpit:
		_draw_panel()
	else:
		if Settings.get_opt("hud_full", false):
			_draw_info()
		else:
			_draw_compact()
		_draw_gauge(Vector2(110, size.y - 110), 85.0, "vario")
		_draw_gauge(Vector2(300, size.y - 110), 85.0, "asi")
	if not (cockpit and panel_3d):
		_draw_yaw_string(Vector2(size.x * 0.5, 34))
		_draw_compass(Vector2(size.x * 0.5, 62))
	if not show_help:
		_draw_task()   # die Tastenbelegung nimmt denselben Platz am rechten Rand ein
	_draw_thermal_assistant()
	_draw_warnings()
	_draw_messages()
	if bladder and bladder_shown.is_valid() and bladder_shown.call():
		_draw_bladder(cockpit)
	if show_help:
		_draw_help()
	else:
		if Settings.get_opt("show_fps", true):
			_text(Vector2(size.x - 70, size.y - lx_area().y - 24.0), "%d FPS" % Engine.get_frames_per_second(), 12, Color(1, 1, 1, 0.5))
	if not cockpit:
		_text(Vector2(size.x * 0.5, size.y - 12), "%s-Kamera   ·   %s Menü" % [camera.mode_name() if camera else "", Settings.key_for("menu")], 13, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 0)
	# ohne sichtbaren Mauszeiger ist der Knopf nur ein Hinweis auf die Taste
	_help_btn.mouse_filter = Control.MOUSE_FILTER_STOP if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Control.MOUSE_FILTER_IGNORE
	_help_btn.text = "Tastenbelegung %s (%s)" % ["ausblenden" if show_help else "zeigen", Settings.key_for("help")]
	_help_btn.size = _help_btn.get_combined_minimum_size()
	_help_btn.position = Vector2(size.x * 0.5 - _help_btn.size.x * 0.5, size.y - 52.0)
	_help_btn.visible = not cockpit


var panel_3d := false            ## Instrumente und Rechner im Cockpit eingebaut (setzt das Spiel)


func lx_area() -> Vector2:
	if panel_3d and camera and camera.mode == CameraRig.Mode.COCKPIT:
		return Vector2(260, 60)
	return lx.area() if lx else Vector2(260, 260)


func _panel_bg(r: Rect2) -> void:
	draw_rect(r, Color(0.05, 0.07, 0.09, 0.55))


func _draw_info() -> void:
	var f := player.flight
	var x := 18.0
	var y := 30.0
	var lh := 22.0
	_panel_bg(Rect2(8, 8, 330, 318))
	_text(Vector2(x, y), "Fahrt  %3d km/h" % roundi(f.ias * 3.6), 20)
	y += lh + 4
	_text(Vector2(x, y), "Höhe  %4d m   Grund %4d m" % [roundi(f.position.y), roundi(f.agl)], 16)
	y += lh
	var vc := Color(0.5, 1.0, 0.5) if f.te_vario > 0.2 else (Color(1.0, 0.6, 0.5) if f.te_vario < -1.5 else Color.WHITE)
	_text(Vector2(x, y), "Vario %+.1f   Ø %+.1f   Netto %+.1f" % [f.te_vario, _vario_avg, _netto], 16, vc)
	y += lh
	_text(Vector2(x, y), "Kurs %03d°   Querlage %+3d°" % [roundi(f.heading_deg()), roundi(rad_to_deg(f.bank()))], 16)
	y += lh
	_text(Vector2(x, y), "Anstellwinkel %4.1f°   Gleitzahl %s" % [rad_to_deg(f.alpha), ("%2d" % roundi(_ld_avg)) if _ld_avg < 98 else "–"], 16)
	y += lh
	var flap_name := f.params.flap_names[clampi(roundi(f.flap_pos), 0, f.params.flap_count() - 1)]
	var stf := comp.stf() if polar else Vector2.ZERO
	var rec := f.params.flap_names[polar.best_flap(f.ias)] if (f.params.has_flaps and polar) else "–"
	_text(Vector2(x, y), "Wölbklappe %s  (empf. %s)" % [flap_name, rec] if f.params.has_flaps else "Wölbklappe –", 16)
	y += lh
	_text(Vector2(x, y), "Bremsklappen %3d %%   Trimm %d km/h" % [roundi(f.airbrake * 100.0), roundi(f.trimmed_ias() * 3.6)], 16, Color(1.0, 0.85, 0.4) if f.airbrake > 0.02 else Color.WHITE)
	y += lh
	if f.params.gear_retractable:
		var gtxt := "ausgefahren" if f.gear_pos > 0.99 else ("eingefahren" if f.gear_pos < 0.01 else "fährt …")
		if f.belly:
			gtxt = "eingefahren (Bauchlandung)"
		_text(Vector2(x, y), "Fahrwerk %s" % gtxt, 15, Color(0.6, 1.0, 0.6) if f.gear_pos > 0.99 else Color(0.8, 0.8, 0.8))
		y += lh
	if player.player:
		var d := stf.x - f.ias
		var arrow := "▲ langsamer" if d < -3.0 else ("▼ schneller" if d > 3.0 else "● passt")
		_text(Vector2(x, y), "MC %.1f  Sollfahrt %3d km/h %s" % [player.player.mc, roundi(stf.x * 3.6), arrow], 16, Color(0.75, 0.9, 1.0))
		y += lh
	if f.params.ballast_max > 0.0:
		var b := f.params.ballast()
		_text(Vector2(x, y), "Wasser %3d kg%s" % [roundi(b), ", lässt ab" if f.dumping else ""], 15, Color(0.6, 0.8, 1.0) if b > 0.5 else Color(0.6, 0.6, 0.6))
		y += lh
	if f.bugs > 0.05 or f.wet > 0.05:
		_text(Vector2(x, y), ("Flügel nass" if f.wet > 0.05 else "Mücken %d %%" % roundi(f.bugs * 100.0)) + ("  (wird geputzt)" if f.wiping > 0.0 else ""), 15, Color(1.0, 0.8, 0.5))
		y += lh
	var fg := nav.result
	if not fg.is_empty():
		var gt := glide_text(fg)
		_text(Vector2(x, y), "Endanflug %s %.0f km: %s" % [fg.label, fg.dist / 1000.0, gt[0]], 15, gt[1])
		y += lh
	if weather:
		var wtxt := wind_text()
		_text(Vector2(x, y), "%s   Uhr %s%s" % [wtxt, weather.time_string(), "  (%dx)" % time_warp if time_warp > 1 else ""], 15, Color(0.85, 0.85, 0.85))
		y += lh
	_text(Vector2(x, y), "Flugzeit %s   Strecke %.1f km" % [RaceManager.fmt_time(player.recorder._t), player.recorder.distance / 1000.0], 15, Color(0.85, 0.85, 0.85))


## Kompakte Anzeige (Standard): nur, was man im Streckenflug ständig braucht. Klappen,
## Rad, Wasser und Motor erscheinen, wenn sie vom Normalzustand abweichen.
func _draw_compact() -> void:
	var f := player.flight
	var x := 18.0
	var y := 32.0
	var rows: Array = [["%d m MSL" % roundi(f.position.y), "%d m Grund" % roundi(f.agl), 22, Color.WHITE]]
	if player.player and polar:
		var stf := comp.stf()
		var d := stf.x - f.ias
		rows.append(["Soll –" if _flare_shown else "Soll %d km/h %s" % [roundi(stf.x * 3.6), "▲" if d < -3.0 else ("▼" if d > 3.0 else "●")], "MC %.1f" % player.player.mc, 16, Color(0.75, 0.9, 1.0)])
	if f.params.has_flaps and polar:
		var cur := clampi(roundi(f.flap_pos), 0, f.params.flap_count() - 1)
		var rec := polar.best_flap(f.ias)
		rows.append(["Klappe %s%s" % [f.params.flap_names[cur], ("  → %s" % f.params.flap_names[rec]) if rec != cur else ""], "Trimm %d" % roundi(f.trimmed_ias() * 3.6), 16, Color.WHITE])
	else:
		rows.append(["Trimm %d km/h" % roundi(f.trimmed_ias() * 3.6), "", 16, Color.WHITE])
	var r := nav.result
	if not r.is_empty():
		var gt := glide_text(r)
		rows.append(["%s  %.0f km" % [_short(str(r.next), 16, 150.0), float(r.next_dist) / 1000.0], "%03d°" % roundi(r.bearing), 16, Color(0.6, 1.0, 0.7)])
		rows.append(["Ankunft%s" % ((" " + _short(str(r.label), 16, 90.0)) if int(r.legs) > 1 else ""), "–" if _flare_shown else gt[0], 16, Color.WHITE if _flare_shown else gt[1]])
	rows.append([wind_text(), "", 14, Color(0.85, 0.85, 0.85)])
	if weather:
		rows.append(["Uhr %s%s" % [weather.time_string(), "  (%dx)" % time_warp if time_warp > 1 else ""], RaceManager.fmt_time(player.recorder._t), 14, Color(0.85, 0.85, 0.85)])
	for e in _status_items():
		rows.append([e[0], "", 15, e[1]])
	_panel_bg(Rect2(8, 8, 262, 12.0 + 23.0 * rows.size() + 6.0))
	for q in rows:
		_text(Vector2(x, y), q[0], q[2], q[3])
		if q[1] != "":
			draw_string_outline(_font, Vector2(8, y), q[1], HORIZONTAL_ALIGNMENT_RIGHT, 252.0, 15, 4, Color(0, 0, 0, 0.6))
			draw_string(_font, Vector2(8, y), q[1], HORIZONTAL_ALIGNMENT_RIGHT, 252.0, 15, q[3])
		y += 23.0


## Abweichungen vom Normalzustand: [Text, Farbe]
func _status_items() -> Array:
	var f := player.flight
	var out: Array = []
	if f.airbrake > 0.02:
		out.append(["Bremsklappen %d %%" % roundi(f.airbrake * 100.0), Color(1.0, 0.85, 0.4)])
	if f.params.gear_retractable and f.gear_pos > 0.01:
		out.append(["Fahrwerk ausgefahren" if f.gear_pos > 0.99 else "Fahrwerk fährt …", Color(0.6, 1.0, 0.6)])
	if f.params.motor and f.motor_pos > 0.0:
		var st := "läuft" if f.motor_running() else ("springt nicht an!" if f.motor_dead else ("fährt …" if f.motor_pos < 1.0 else "steht, bremst"))
		out.append(["Motor %s  %.1f l" % [st, f.motor_fuel], Color(0.6, 1.0, 0.6) if f.motor_running() else Color(1.0, 0.7, 0.35)])
	elif f.params.motor:
		out.append(["Motor aus  %.1f l (%d min)" % [f.motor_fuel, int(f.motor_fuel / f.params.fuel_flow * 60.0)], Color(0.8, 0.85, 0.85)])
	if f.belly:
		out.append(["Bauchlandung", Color(1.0, 0.7, 0.4)])
	var b := f.params.ballast()
	if b > 0.5:
		out.append(["Wasser %d kg%s" % [roundi(b), ", lässt ab" if f.dumping else ""], Color(0.6, 0.8, 1.0)])
	return out


## Analoge Rundinstrumente
func _draw_gauge(c: Vector2, r: float, kind: String) -> void:
	var f := player.flight
	draw_circle(c, r + 4, Color(0.05, 0.05, 0.05, 0.85))
	draw_arc(c, r + 4, 0, TAU, 48, Color(0.5, 0.5, 0.5), 2.0)
	if kind == "vario":
		# ±5 m/s auf 270°: 0 links (9 Uhr)
		for i in range(-5, 6):
			var o := c + Vector2(-cos(float(i) / 5.0 * deg_to_rad(135.0)), -sin(float(i) / 5.0 * deg_to_rad(135.0))) * r
			var inn := c + (o - c) * (0.82 if i % 5 == 0 else 0.88)
			draw_line(inn, o, Color.WHITE, 2.0)
			if absi(i) == 1 or absi(i) == 3 or absi(i) == 5:
				_text(c + (o - c) * 0.68 + Vector2(-6, 6), str(absi(i)), 14)
		var avg_a := clampf(_vario_avg / 5.0, -1.0, 1.0) * deg_to_rad(135.0)
		var ap := c + Vector2(-cos(avg_a), -sin(avg_a)) * r * 0.97
		draw_circle(ap, 5.0, Color(1.0, 0.6, 0.0))
		# blaue Marke: MacCready-Wert, grünes T: Mittel des letzten Aufwinds (wie im LX-Vario)
		if player.player and comp.f:
			var ma := clampf(player.player.mc / 5.0, -1.0, 1.0) * deg_to_rad(135.0)
			var md := Vector2(-cos(ma), -sin(ma))
			draw_colored_polygon(PackedVector2Array([c + md * r * 0.84, c + md * r + md.orthogonal() * 5.0, c + md * r - md.orthogonal() * 5.0]), Color(0.3, 0.65, 1.0))
			if not comp.thermals.is_empty() or not comp.cur.is_empty():
				var ta := clampf(comp.thermal_avg() / 5.0, -1.0, 1.0) * deg_to_rad(135.0)
				_text(c + Vector2(-cos(ta), -sin(ta)) * r * 1.0 + Vector2(-4, 5), "T", 14, Color(0.4, 1.0, 0.45))
		var va := clampf(f.te_vario / 5.0, -1.05, 1.05) * deg_to_rad(135.0)
		var tip := c + Vector2(-cos(va), -sin(va)) * r * 0.86
		draw_line(c, tip, Color(1.0, 1.0, 0.9), 4.0)
		draw_circle(c, 6.0, Color(0.3, 0.3, 0.3))
		_text(c + Vector2(0, r * 0.45), "m/s", 12, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0)
		_text(c + Vector2(0, -r * 0.32), "VARIO", 11, Color(0.7, 0.7, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 0)
	elif kind == "asi":
		# 40..280 km/h auf 300°
		var to_ang := func(v: float) -> float: return deg_to_rad(-120.0 + (clampf(v, 40.0, 280.0) - 40.0) / 240.0 * 300.0)
		var vs := polar.stall_speed(roundi(f.flap_pos)) * 3.6 if polar else 70.0
		_arc_band(c, r * 0.93, to_ang.call(vs), to_ang.call(vs + 30.0), Color(0.9, 0.8, 0.1))
		_arc_band(c, r * 0.93, to_ang.call(vs + 30.0), to_ang.call(f.params.vne * 3.6 * 0.8), Color(0.2, 0.75, 0.3))
		_arc_band(c, r * 0.93, to_ang.call(f.params.vne * 3.6 * 0.8), to_ang.call(f.params.vne * 3.6), Color(0.95, 0.65, 0.1))
		for v in range(40, 281, 20):
			var a: float = to_ang.call(float(v))
			var o := c + Vector2(sin(a), -cos(a)) * r
			draw_line(c + (o - c) * 0.84, o, Color.WHITE, 2.0)
			if v % 40 == 0:
				_text(c + (o - c) * 0.66 + Vector2(-10, 5), str(v), 12)
		if player.player and comp.f and not _flare_shown:
			var sa: float = to_ang.call(comp.stf().x * 3.6)     # blaue Marke: Sollfahrt
			var sd := Vector2(sin(sa), -cos(sa))
			draw_colored_polygon(PackedVector2Array([c + sd * r * 0.84, c + sd * r + sd.orthogonal() * 5.0, c + sd * r - sd.orthogonal() * 5.0]), Color(0.3, 0.65, 1.0))
		var a2: float = to_ang.call(f.ias * 3.6)
		draw_line(c, c + Vector2(sin(a2), -cos(a2)) * r * 0.86, Color(1.0, 1.0, 0.9), 4.0)
		draw_circle(c, 6.0, Color(0.3, 0.3, 0.3))
		_text(c + Vector2(0, r * 0.5), "km/h", 12, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0)
	elif kind == "alt":
		for i in 10:
			var a := TAU * i / 10.0
			var o := c + Vector2(sin(a), -cos(a)) * r
			draw_line(c + (o - c) * 0.84, o, Color.WHITE, 2.0)
			_text(c + (o - c) * 0.66 + Vector2(-4, 5), str(i), 13)
		var h := f.position.y
		var a100 := TAU * fmod(h, 1000.0) / 1000.0
		var a1000 := TAU * fmod(h, 10000.0) / 10000.0
		draw_line(c, c + Vector2(sin(a1000), -cos(a1000)) * r * 0.5, Color(1, 1, 1), 6.0)
		draw_line(c, c + Vector2(sin(a100), -cos(a100)) * r * 0.85, Color(1, 1, 0.9), 3.0)
		_text(c + Vector2(0, r * 0.45), "%d m" % roundi(h), 13, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0)
	elif kind == "compass":
		var hd := deg_to_rad(f.heading_deg())
		for i in 36:
			var a := TAU * i / 36.0 - hd
			var o := c + Vector2(sin(a), -cos(a)) * r
			draw_line(c + (o - c) * (0.85 if i % 3 == 0 else 0.92), o, Color.WHITE, 2.0)
			if i % 9 == 0:
				_text(c + (o - c) * 0.68 + Vector2(-5, 6), ["N", "O", "S", "W"][i / 9], 15, Color(1, 0.9, 0.6))
		draw_line(c + Vector2(0, -r), c + Vector2(0, -r * 0.6), Color(1, 0.4, 0.2), 3.0)
		_text(c + Vector2(0, 6), "%03d°" % roundi(f.heading_deg()), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0)


## Thermikassistent: Steigwerte der letzten Kreise um die Kreismitte, Flugrichtung oben.
## Der Pfeil zeigt zur Seite mit dem stärkeren Steigen (dorthin verlegen).
func _draw_thermal_assistant() -> void:
	var _ta := fc.samples
	if lx and lx.on():
		return             # die Zentrierhilfe steht im Rechner
	if not circling or _ta.size() < 24:
		return
	var f := player.flight
	var c := Vector2(size.x - 150.0, size.y - 455.0)
	var rad := 105.0
	draw_circle(c, rad + 8.0, Color(0.05, 0.07, 0.09, 0.6))
	draw_arc(c, rad + 8.0, 0, TAU, 40, Color(1, 1, 1, 0.3), 1.5)
	var n := mini(_ta.size(), 120)
	var pts := _ta.slice(_ta.size() - n)
	var mean := Vector2.ZERO
	for s: Vector3 in pts:
		mean += Vector2(s.x, s.y)
	mean /= float(n)
	var span := 1.0
	for s: Vector3 in pts:
		span = maxf(span, Vector2(s.x, s.y).distance_to(mean))
	var scale := rad * 0.8 / span
	var rot := -deg_to_rad(f.heading_deg())
	var avg := 0.0
	for s: Vector3 in pts:
		avg += s.z
	avg /= float(n)
	var lift_c := Vector2.ZERO
	var wsum := 0.0
	for s: Vector3 in pts:
		var d := (Vector2(s.x, s.y) - mean).rotated(rot) * scale
		var col := Color(0.3, 1.0, 0.4) if s.z > avg else Color(1.0, 0.45, 0.35)
		draw_circle(c + d, 2.0 + clampf(absf(s.z - avg) * 2.5, 0.0, 7.0), Color(col.r, col.g, col.b, 0.8))
		if s.z > avg:
			lift_c += d * (s.z - avg)
			wsum += s.z - avg
	# eigenes Flugzeug
	var me := (Vector2(f.position.x, f.position.z) - mean).rotated(rot) * scale
	draw_colored_polygon(PackedVector2Array([c + me + Vector2(0, -8), c + me + Vector2(-5, 6), c + me + Vector2(5, 6)]), Color(1, 1, 1))
	if wsum > 0.0:
		var tip := lift_c / wsum
		if tip.length() > 8.0:
			tip = tip.normalized() * minf(tip.length(), rad * 0.9)
			draw_line(c, c + tip, Color(1.0, 0.85, 0.2), 4.0)
			draw_circle(c + tip, 6.0, Color(1.0, 0.85, 0.2))
	_text(c + Vector2(0, rad + 26.0), "Thermikassistent  Ø %+.1f m/s" % avg, 13, Color(0.9, 0.9, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 0)


func _arc_band(c: Vector2, r: float, a0: float, a1: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 16
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		pts.append(c + Vector2(sin(a), -cos(a)) * r)
	draw_polyline(pts, col, 6.0)


const PANEL_W := 590.0
const PANEL_H := 262.0

## Cockpit: schmaler Instrumentenpilz wie im echten Segelflugzeug, links und rechts bleibt
## die Sicht nach unten frei. In der Mitte der Streckenflugrechner.
func _draw_panel() -> void:
	var f := player.flight
	var cx := size.x * 0.5
	var top := size.y - PANEL_H
	var hw := PANEL_W * 0.5
	var shape := PackedVector2Array()
	for k in 25:
		var a := PI * float(k) / 24.0
		shape.append(Vector2(cx - cos(a) * hw, top + 60.0 - pow(sin(a), 0.55) * 60.0))
	shape.append(Vector2(cx + hw, size.y - 92.0))
	shape.append(Vector2(cx + hw * 0.74, size.y + 4.0))
	shape.append(Vector2(cx - hw * 0.74, size.y + 4.0))
	shape.append(Vector2(cx - hw, size.y - 92.0))
	draw_colored_polygon(shape, Color(0.13, 0.135, 0.145))
	draw_polyline(shape, Color(0.05, 0.05, 0.055), 5.0, true)
	_draw_gauge(Vector2(cx - 205.0, top + 86.0), 66.0, "asi")
	_draw_gauge(Vector2(cx + 205.0, top + 86.0), 66.0, "vario")
	_draw_gauge(Vector2(cx - 158.0, top + 208.0), 46.0, "alt")
	_draw_computer(Rect2(cx - 97.0, top + 22.0, 194.0, 226.0))
	# Hebelstellungen rechts unten
	var flap_name := f.params.flap_names[clampi(roundi(f.flap_pos), 0, f.params.flap_count() - 1)] if f.params.has_flaps else ""
	var rec := f.params.flap_names[polar.best_flap(f.ias)] if (f.params.has_flaps and polar) else ""
	var y := top + 176.0
	var x := cx + 112.0
	if flap_name != "":
		_text(Vector2(x, y), "Klappe %s%s" % [flap_name, (" → " + rec) if rec != flap_name else ""], 13, Color(0.92, 0.92, 0.85))
		y += 17.0
	_text(Vector2(x, y), "Trimm %d" % roundi(f.trimmed_ias() * 3.6), 13, Color(0.92, 0.92, 0.85))
	for e in _status_items().slice(0, 3):
		y += 17.0
		_text(Vector2(x, y), _short(str(e[0]).replace("Bremsklappen", "Klappen").replace("Fahrwerk ausgefahren", "Rad draußen"), 13, 122.0), 13, e[1])


## Bildschirm des Streckenflugrechners: Pfeil und Entfernung zum Ziel, Ankunftshöhe,
## Sollfahrt, mittleres Steigen und Wind
func _draw_computer(r: Rect2) -> void:
	var f := player.flight
	draw_rect(r.grow(5.0), Color(0.03, 0.03, 0.035))
	draw_rect(r, Color(0.06, 0.10, 0.13))
	var x := r.position.x + 9.0
	var y := r.position.y + 20.0
	var w := r.size.x - 18.0
	var line := func(y: float, l: String, v: String, col: Color, fs := 15) -> void:
		draw_string(_font, Vector2(x, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.65, 0.75, 0.8))
		draw_string(_font, Vector2(x, y), v, HORIZONTAL_ALIGNMENT_RIGHT, w, fs, col)
	var n := nav.result
	if not n.is_empty():
		draw_string(_font, Vector2(x, y), _short(str(n.next), 15, w - 34.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.6, 1.0, 0.7))
		# Pfeil: Kursänderung zum Ziel, oben = geradeaus
		var a := deg_to_rad(float(n.bearing) - f.track_deg())
		var c := Vector2(r.end.x - 20.0, y - 1.0)
		var d := Vector2(sin(a), -cos(a))
		draw_colored_polygon(PackedVector2Array([c + d * 13.0, c + d.rotated(2.5) * 10.0, c - d * 3.0, c + d.rotated(-2.5) * 10.0]), Color(0.6, 1.0, 0.7))
		y += 25.0
		line.call(y, "Entfernung", "%.1f km" % (float(n.next_dist) / 1000.0), Color.WHITE, 17)
		y += 22.0
		var gt := glide_text(n)
		line.call(y, "Ankunft" if int(n.legs) < 2 else "Ankunft Ende", "–" if _flare_shown else gt[0], Color.WHITE if _flare_shown else gt[1], 17)
		y += 22.0
	line.call(y, "Plätze erreichbar", str(nav.reachable()), Color.WHITE)
	y += 22.0
	if player.player and polar:
		var stf := comp.stf().x
		var dv := stf - f.ias
		line.call(y, "Soll (MC %.1f)" % player.player.mc, "–" if _flare_shown else "%s %d" % ["▲" if dv < -3.0 else ("▼" if dv > 3.0 else "●"), roundi(stf * 3.6)], Color(0.7, 0.9, 1.0))
		y += 22.0
	line.call(y, "Ø Steigen", "%+.1f" % _vario_avg, Color.WHITE)
	y += 22.0
	line.call(y, "Über Grund", "%d m" % roundi(f.agl), Color(1.0, 0.8, 0.4) if f.agl < 300.0 and not f.on_ground else Color.WHITE)
	y += 22.0
	var from := roundi(fposmod(rad_to_deg(atan2(-nav.wind.x, nav.wind.y)), 360.0))
	line.call(y, "Wind" + (" (Vorh.)" if nav.wind_source == "forecast" else ""), "%03d°/%d" % [from, roundi(nav.wind.length() * 3.6)], Color.WHITE)
	y += 22.0
	if weather:
		line.call(y, "Uhr", weather.time_string() + (" %dx" % time_warp if time_warp > 1 else ""), Color(0.8, 0.8, 0.8))


## Wollfaden auf der Haube: zeigt den Schiebewinkel
## Kompassband: Kurs ±60 Grad, Strich alle 10 Grad, Himmelsrichtungen, Peilung zum Ziel
func _draw_compass(c: Vector2) -> void:
	var f := player.flight
	var hdg := f.heading_deg()
	var w := 360.0
	var px_per_deg := w / 120.0
	draw_rect(Rect2(c.x - w * 0.5, c.y - 12, w, 22), Color(0.05, 0.07, 0.09, 0.45))
	var names := {0: "N", 45: "NO", 90: "O", 135: "SO", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	var d0 := floori((hdg - 60.0) / 5.0) * 5
	var d := d0
	while d <= hdg + 60.0:
		var x := c.x + (float(d) - hdg) * px_per_deg
		if absf(x - c.x) <= w * 0.5:
			var dd := posmod(d, 360)
			var major := dd % 10 == 0
			draw_line(Vector2(x, c.y + 10), Vector2(x, c.y + (2 if major else 5)), Color(1, 1, 1, 0.8), 1.0)
			if names.has(dd):
				_text(Vector2(x, c.y + 1), names[dd], 13, Color(1, 0.9, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 0)
			elif dd % 30 == 0:
				_text(Vector2(x, c.y + 1), str(dd / 10), 11, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0)
		d += 5
	draw_line(Vector2(c.x, c.y - 12), Vector2(c.x, c.y + 10), Color(1, 0.35, 0.3), 2.0)
	# Peilung zum nächsten Wendepunkt als grünes Dreieck
	if not nav.result.is_empty() and float(nav.result.next_dist) > 300.0:
		var b := float(nav.result.bearing)
		var off := wrapf(b - hdg, -180.0, 180.0)
		var x := c.x + clampf(off, -60.0, 60.0) * px_per_deg
		draw_colored_polygon(PackedVector2Array([Vector2(x, c.y + 10), Vector2(x - 6, c.y + 18), Vector2(x + 6, c.y + 18)]), Color(0.4, 1.0, 0.5) if absf(off) <= 60.0 else Color(0.4, 1.0, 0.5, 0.4))


func _draw_yaw_string(c: Vector2) -> void:
	var b := player.flight.beta
	var dev := clampf(-rad_to_deg(b) * 4.0, -60.0, 60.0)
	draw_line(c, c + Vector2(dev * 0.6, 26), Color(1.0, 0.55, 0.2), 3.0)
	draw_circle(c, 3.0, Color(0.9, 0.9, 0.9))
	draw_line(c + Vector2(-30, 26), c + Vector2(30, 26), Color(1, 1, 1, 0.25), 1.0)


func _draw_task() -> void:
	var x := size.x - 330.0
	var y := 30.0
	var lh := 20.0
	if race and race.task:
		var t := race.task
		var pr := player.progress
		var lines: Array[String] = []
		lines.append(t.name)
		if not pr.get("started", false):
			if not race.gate_open():
				lines.append("Startfenster öffnet in %d s" % ceili(race.gate_countdown()))
			else:
				lines.append("Startlinie offen: Abflug über die grüne Linie")
			var sp: Vector2 = t.points[0].pos
			var d := Vector2(player.flight.position.x, player.flight.position.z).distance_to(sp)
			lines.append("Startlinie %.1f km, Peilung %03d°" % [d / 1000.0, _bearing(sp)])
			var lim := race.start_limit()
			lines.append("Abflug höchstens %d m%s" % [roundi(lim), "  (zu hoch!)" if player.flight.position.y > lim else ""])
		elif pr.get("finished", false):
			lines.append("IM ZIEL  %s  %.0f km/h%s" % [RaceManager.fmt_time(race.task_time(player)), race.score_speed(player) * 3.6, "  (zu tief)" if pr.get("low_finish", false) else ""])
			if not pr.get("landed", false):
				lines.append("Jetzt landen in %s" % race.goal_field().get("name", "?"))
			else:
				lines.append({"ok": "Gelandet am Zielplatz", "out": "Außen gelandet (-%d Punkte)" % roundi(RaceManager.PEN_OUT),
					"belly": "Bauchlandung (-%d Punkte)" % roundi(RaceManager.PEN_BELLY), "belly_out": "Bauchlandung außen (-%d Punkte)" % roundi(RaceManager.PEN_OUT + RaceManager.PEN_BELLY),
					"crash": "Bruch: Zielankunft ungültig"}.get(str(pr.get("land", "")), ""))
		elif pr.get("out", false):
			lines.append("Außenlandung, %.1f km" % (race.score_distance(player) / 1000.0))
		elif t.is_aat():
			var nx: int = clampi(int(pr.next), 1, t.points.size() - 1)
			var tp: Vector2 = t.points[nx].pos
			var pos := Vector2(player.flight.position.x, player.flight.position.z)
			var tt := race.task_time(player)
			if nx < t.points.size() - 1:
				var inside := pos.distance_to(tp) <= t.radii[nx]
				lines.append("%s%s" % [t.points[nx].name, "  (drin)" if inside else ""])
				lines.append("Mitte %.1f km, Peilung %03d°, Radius %.0f km" % [pos.distance_to(tp) / 1000.0, _bearing(tp), t.radii[nx] / 1000.0])
			else:
				lines.append("Alle Gebiete erreicht: zum Ziel")
				lines.append("Ziel %.1f km, Peilung %03d°" % [pos.distance_to(tp) / 1000.0, _bearing(tp)])
			var rest := t.min_time - tt
			lines.append("Zeit %s   %s" % [RaceManager.fmt_time(tt), ("Mindestzeit noch %s" % RaceManager.fmt_time(rest)) if rest > 0.0 else "Mindestzeit erreicht"])
			lines.append("gewertet %.1f km" % (race.score_distance(player) / 1000.0))
		else:
			var nx: int = pr.next
			var tp: Vector2 = t.points[nx].pos
			var pos := Vector2(player.flight.position.x, player.flight.position.z)
			lines.append("Nächster WP: %s" % t.points[nx].name)
			lines.append("Entfernung %.1f km   Peilung %03d°" % [pos.distance_to(tp) / 1000.0, _bearing(tp)])
			lines.append("Rest %.1f km   Zeit %s" % [t.remaining(pos, nx) / 1000.0, RaceManager.fmt_time(race.task_time(player))])
			var tt := race.task_time(player)
			if tt > 30.0:
				lines.append("Schnitt %.0f km/h" % (race.score_distance(player) / tt * 3.6))
		var rk := race.ranking()
		lines.append("Rang %d von %d" % [rk.find(player) + 1, rk.size()])
		_panel_bg(Rect2(x - 10, 8, 330, minf(lh * (lines.size() + rk.size() * 0.85) + 26, size.y - lx_area().y - 34.0)))
		for i in lines.size():
			_text(Vector2(x, y), lines[i], 17 if i == 0 else 15, Color(1, 0.85, 0.95) if i == 0 else Color.WHITE)
			y += lh
		y += 4
		for i in rk.size():
			if y > size.y - lx_area().y - 30.0:
				break
			var g := rk[i]
			var s := "%d. %s" % [i + 1, g.pilot_name]
			var info := ""
			if g.progress.get("finished", false):
				info = RaceManager.fmt_time(race.task_time(g))
			elif g.progress.get("out", false):
				info = "aus %.1f km" % (race.score_distance(g) / 1000.0)
			elif g.progress.get("started", false):
				info = "%.1f km" % (race.score_distance(g) / 1000.0)
			else:
				info = "vor Start"
			var col := Color(1.0, 0.9, 0.5) if g == player else Color(0.85, 0.85, 0.85)
			_text(Vector2(x, y), s, 13, col)
			_text(Vector2(x + 190, y), info, 13, col)
			y += lh * 0.85
	else:
		if gate_run:
			var best := Records.sport_best(gate_run.id, player.flight.params.id) if _best_t < 0.0 else _best
			_best = best
			_best_t = 2.0
			var gl: Array = [[GateRun.title(gate_run.id), 17, Color(1, 0.85, 0.95)]]
			if gate_run.hour:
				var hr := gate_run.hour
				gl.append(["%.1f km in %s   Schnitt %d km/h" % [hr.dist / 1000.0, RaceManager.fmt_time(hr.time), roundi(hr.speed())], 15, Color.WHITE])
				gl.append([("noch %s, %d Wenden" % [RaceManager.fmt_time(maxf(hr.limit - hr.time, 0.0)), hr.turns]) if hr.counting or hr.time == 0.0 or hr.done else "zählt nicht: zurück an die Kante, höchstens 700 m darüber", 14, Color(0.85, 0.9, 1.0) if hr.counting or hr.done else Color(1.0, 0.7, 0.4)])
			if not gate_run.gates.is_empty():
				gl.append(["Tor %d von %d   Zeit %s%s" % [mini(gate_run.next + 1, gate_run.gates.size()), gate_run.gates.size(), RaceManager.fmt_time(gate_run.time), ("   +%d s" % int(gate_run.missed * GateRun.PENALTY)) if gate_run.missed > 0 else ""], 15, Color.WHITE])
			gl.append([_short("Bestwert: " + str(best.get("info", "noch keiner")), 14, 312.0), 14, Color(1.0, 0.9, 0.6)])
			_panel_bg(Rect2(x - 10, 8, 330, 14.0 + lh * gl.size()))
			for q in gl:
				_text(Vector2(x, y), q[0], q[1], q[2])
				y += lh
			return
		var lines: Array = [["Freier Streckenflug", 17, Color(1, 0.85, 0.95)],
			["Strecke %.1f km   max. Abstand %.1f km" % [player.recorder.distance / 1000.0, player.recorder.max_dist_from_start / 1000.0], 15, Color.WHITE]]
		if nav.route.is_empty():
			lines.append(["Ziel wählen: %s (Platz) oder Karte %s" % [Settings.key_for("nav_next"), Settings.key_for("map")], 14, Color(0.8, 0.85, 0.9)])
		else:
			lines.append([_short("→ " + nav.route_text(), 15, 312.0), 15, Color(0.6, 1.0, 0.7)])
			if nav.route.size() > 1:
				lines.append(["noch %.0f km über %d Punkte" % [float(nav.result.get("dist", 0.0)) / 1000.0, nav.route.size()], 15, Color.WHITE])
		_panel_bg(Rect2(x - 10, 8, 330, 14.0 + lh * lines.size()))
		for q in lines:
			_text(Vector2(x, y), q[0], q[1], q[2])
			y += lh


var _best := {}
var _best_t := -1.0


func _bearing(p: Vector2) -> int:
	var d := p - Vector2(player.flight.position.x, player.flight.position.z)
	return roundi(fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0))


const GEAR_WARN_AGL := 200.0

## Fahrwerkwarnung wie bei einem LX-Rechner, an den Rad und Bremsklappen angeschlossen sind:
## nur unter 200 m, Klappen offen, Rad drin. Tief am Hang mit Klappen drin bleibt sie still.
func gear_warning() -> bool:
	var f := player.flight
	if f.on_ground or not f.params.gear_retractable or f.gear_pos > 0.5 or f.crashed:
		return false
	if player.launch and player.launch.active():
		return false
	return f.airbrake > 0.15 and f.agl < GEAR_WARN_AGL


## Bremsklappen offen, wo sie nichts zu suchen haben: beim Start am Seil oder mit Motor
func brake_warning() -> bool:
	var f := player.flight
	if f.crashed or f.airbrake < 0.05 or f.tas < 8.0:
		return false
	return (player.launch != null and player.launch.active()) or f.motor_running()


## Start am Boden: Wartezeit, Seilkraft, Hinweise
func _draw_launch() -> void:
	var c := Vector2(size.x * 0.5, 96.0)
	var l := player.launch
	var key := Settings.key_for("release")
	if l == null or l.phase == Launch.Phase.DONE:
		var wt := launcher.waiting_time(player) if launcher else -1.0
		if wt >= 0.0:
			_text(c, "Warten auf den Start: noch %d s" % ceili(wt), 18, Color(1.0, 0.95, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 0)
		elif launcher and launcher.active() and player.flight.on_ground and player.flight.stopped and not player.flight.crashed \
				and not (race and race.active and player.progress.get("started", false)) and not player.progress.get("finished", false):
			var hp := Vector2(home.pos.x, home.pos.z) if not home.is_empty() else Vector2.INF
			if Vector2(player.flight.position.x, player.flight.position.z).distance_to(hp) < 1200.0:
				_text(c, "Am Platz: Taste %s = neuer Start" % key, 18, Color(1.0, 0.95, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 0)
		return
	var name := l.kind_name()
	if l.phase == Launch.Phase.READY:
		_text(c, "%s: Seil wird eingehängt, Start in %d s" % [name, ceili(l.start_t - launcher.clock)], 18, Color(1.0, 0.95, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 0)
		return
	var frac := l.tension / maxf(l.weak_link, 1.0)
	var col := Color(0.6, 1.0, 0.6) if frac < 0.7 else (Color(1.0, 0.8, 0.3) if frac < 0.9 else Color(1, 0.35, 0.3))
	var line := "%s   Seilkraft %.1f kN (Sollbruchstelle %.1f kN)   %s = ausklinken" % [name, l.tension / 1000.0, l.weak_link / 1000.0, key]
	_text(c, line, 18, col, HORIZONTAL_ALIGNMENT_CENTER, 0)
	if l.kind == Launch.Kind.TOW and l.tug:
		var dy := player.flight.position.y - l.tug.hook().y
		var hint := "zu hoch!" if dy > 10.0 else ("zu tief (Wirbelschleppe)" if dy < -6.0 else "Position gut")
		_text(c + Vector2(0, 22), "Höhe zum Schlepper %+d m: %s" % [roundi(dy), hint], 16, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if l.auto and l.assist:
		_text(c + Vector2(0, 44), "Startassistent fliegt. Knüppel bewegen = selbst fliegen", 15, Color(0.75, 0.9, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0)


## FLARM-Anzeige: Ring aus zwölf Leuchten (Uhrzeigerrichtung), grün = Verkehr in der Nähe,
## gelb, orange, rot = Warnstufe 1 bis 3; darunter Richtung und Höhenunterschied
func _draw_flarm() -> void:
	var cockpit := camera != null and camera.mode == CameraRig.Mode.COCKPIT
	var c := Vector2(size.x * 0.5 - PANEL_W * 0.5 - 90.0, size.y - 84.0) if cockpit else Vector2(size.x - lx_area().x - 160.0, size.y - 80.0)
	var r := 34.0
	var th: Dictionary = player.flarm
	var tr: Dictionary = player.traffic
	if cockpit and panel_3d:
		var lvl := int(th.get("level", 0))
		if lvl >= 2:
			var cl := posmod(roundi(float(th.bearing) / 30.0), 12)
			_text(Vector2(size.x * 0.5, size.y * 0.3 - 80.0), "VERKEHR!  %d Uhr" % (12 if cl == 0 else cl), 26, [Color(1.0, 0.55, 0.1), Color(1.0, 0.2, 0.15)][lvl - 2], HORIZONTAL_ALIGNMENT_CENTER, 0)
		return
	draw_circle(c, r + 14.0, Color(0.05, 0.07, 0.09, 0.55))
	var lv := int(th.get("level", 0))
	var active := -1
	var col := Color(0.25, 0.9, 0.35)
	var info := {}
	if lv > 0:
		info = th
		col = [Color(1.0, 0.9, 0.2), Color(1.0, 0.55, 0.1), Color(1.0, 0.2, 0.15)][lv - 1]
	elif not tr.is_empty():
		info = tr
	if not info.is_empty():
		active = posmod(roundi(float(info.bearing) / 30.0), 12)
	var blink := lv < 3 or fmod(Time.get_ticks_msec() / 150.0, 2.0) < 1.0
	for k in 12:
		var a := deg_to_rad(k * 30.0 - 90.0)
		var p := c + Vector2(cos(a), sin(a)) * r
		var on := k == active and blink
		draw_circle(p, 5.0 if on else 3.5, col if on else Color(0.3, 0.3, 0.32))
	# Höhe: Pfeil nach oben/unten in der Mitte
	if not info.is_empty():
		var dv := float(info.dv)
		var up := dv > 0.0
		var y0 := 8.0 if up else -8.0
		if absf(dv) > 15.0:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -y0), c + Vector2(-7, y0), c + Vector2(7, y0)]), col)
		else:
			draw_circle(c, 4.0, col)
		var clock := posmod(roundi(float(info.bearing) / 30.0), 12)
		var txt := "%d Uhr, %s, %d m %s" % [12 if clock == 0 else clock, ("%.1f km" % (float(info.dist) / 1000.0)) if float(info.dist) >= 1000.0 else ("%d m" % roundi(float(info.dist))),
			roundi(absf(dv)), "höher" if up else "tiefer"]
		_text(c + Vector2(0, r + 30.0), txt, 13, col if lv > 0 else Color(0.8, 0.9, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0)
	_text(c + Vector2(0, -r - 18.0), "FLARM", 12, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if lv >= 2:
		_text(Vector2(size.x * 0.5, size.y * 0.3 - 80.0), "VERKEHR!  %d Uhr" % (12 if active == 0 else active), 26, col, HORIZONTAL_ALIGNMENT_CENTER, 0)


func _draw_warnings() -> void:
	var f := player.flight
	var c := Vector2(size.x * 0.5, size.y * 0.3)
	if f.crashed:
		_text(c, "BRUCH: " + f.crash_reason, 30, Color(1, 0.3, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0)
		_text(c + Vector2(0, 66), "Beim Aufschlag: " + f.crash_details, 16, Color(1, 0.85, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0)
		_text(c + Vector2(0, 36), "%s, dann Eingabetaste: zurücksetzen" % Settings.key_for("menu"), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0)
		return
	if f.stall > 0.3 and not (f.on_ground and f.ias < 14.0):
		_text(c, "STRÖMUNGSABRISS", 30, Color(1, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0)
	elif not f.on_ground and (f.buffet > 0.3 or (polar and f.ias < polar.stall_speed(roundi(f.flap_pos)) * sqrt(maxf(f.load_factor, 1.0)) * 1.07)):
		_text(c, "Überziehwarnung", 24, Color(1, 0.75, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if f.ias > f.params.vne * 1.01:
		_text(c + Vector2(0, 34), "VNE ÜBERSCHRITTEN" if f.flutter < 0.1 else "FLATTERN! Fahrt wegnehmen", 26, Color(1, 0.3, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if gear_warning() and fmod(Time.get_ticks_msec() / 350.0, 2.0) < 1.3:
		_text(c + Vector2(0, -44), "FAHRWERK!  (Taste %s)" % Settings.key_for("gear"), 30, Color(1, 0.3, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if brake_warning():
		_text(c + Vector2(0, -44), "BREMSKLAPPEN OFFEN!  (Taste %s)" % Settings.key_for("brake_in"), 28, Color(1, 0.45, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0)
	# ohne Gerät im Bild bleibt der Hinweis hier stehen, sonst steht er im Streckenflugrechner
	if terrain and terrain.airspace and not terrain.airspace.alarm.is_empty() and (lx == null or not lx.on()):
		var al := terrain.airspace.alarm
		_text(c + Vector2(0, 66), ("Im Luftraum %s (%s)" if al.inside else "Luftraum voraus: %s (%s)") % [Airspace.title(al.a), terrain.airspace.limits(al.a)], 18, Color(1, 0.45, 0.35) if al.inside else Color(1, 0.8, 0.35), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if extras and not extras.obstacle.is_empty():
		var ob: Dictionary = extras.obstacle
		var hot := float(ob.t) < 6.0
		_text(c + Vector2(0, -78), "STROMLEITUNG VORAUS, %d m%s" % [roundi(float(ob.dist) / 10.0) * 10, "  (Seil %d m über dir)" % roundi(ob.over) if float(ob.over) > 3.0 else ""], 26 if hot else 21, Color(1, 0.3, 0.25) if hot else Color(1, 0.8, 0.35), HORIZONTAL_ALIGNMENT_CENTER, 0)
	_draw_launch()
	_draw_flarm()
	if crew_text != "":
		_text(Vector2(size.x * 0.5, 124.0), crew_text, 16, Color(0.75, 0.9, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0)
	if lesson:
		var lc := Vector2(size.x * 0.5, 150.0)
		draw_rect(Rect2(lc.x - 420, lc.y - 22, 840, 54), Color(0.05, 0.07, 0.09, 0.6))
		_text(lc, lesson.title + ("  (" + lesson.state + ")" if lesson.state != "läuft" else ""), 18, Color(1, 0.9, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 0)
		_text(lc + Vector2(0, 22), lesson.live if lesson.live != "" else lesson.result.substr(0, 110), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0)
	# Außenlandung nach Lehrbuch: Feld wählen ab 450 m, fest entschieden ab 300 m
	if not f.on_ground and terrain and f.agl < 450.0 and f.agl > 20.0 and _vario_avg < 0.5 and gate_run == null \
			and f.ias < 140.0 / 3.6 and not f.motor_running() and nav.reachable() == 0 and not _near_airfield():
		var dir := Vector2(f.velocity.x, f.velocity.z).normalized()
		var ahead := Vector2(f.position.x, f.position.z) + dir * clampf(f.agl * 4.0, 300.0, 1500.0)
		var fr := terrain.field_rating(ahead.x, ahead.y, dir)
		var q: float = fr.suit
		var verdict := "gut" if q > 0.7 else ("mäßig" if q > 0.4 else "ungeeignet")
		var head := "Unter 300 m: jetzt landen, Feld festlegen" if f.agl < 300.0 else "Unter 450 m: Außenlandefeld aussuchen"
		_text(c + Vector2(0, 100), head, 20, Color(1.0, 0.75, 0.35) if f.agl < 300.0 else Color(1.0, 0.9, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 0)
		_text(c + Vector2(0, 124), "Feld voraus: %s, %s" % [fr.name, verdict], 16, Color(0.9, 0.9, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 0)
	var pc := player.player
	_flare_shown = pc != null and (pc.flare_on or ((pc.landing_config() or pc.too_fast()) and pc.wheel_height() < 25.0))
	if _flare_shown:
		_draw_flare(pc)
	# Bodennähe: klein unter dem Kompass, nicht in der Bildmitte (im Tiefflug steht es dauernd da)
	elif not f.on_ground and f.agl < 120.0 and not (player.launch and player.launch.active()):
		_text(Vector2(size.x * 0.5, 98.0), "%d m über Grund" % roundi(f.agl - FlightModel.GEAR_HEIGHT), 17, Color(1, 0.6, 0.35) if f.agl < 20.0 else Color(1, 0.88, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 0)


## Füllstand der Blase: kleine Blase mit Pegel, daneben die Tüte, wenn eine voll ist
func _draw_bladder(cockpit: bool) -> void:
	var c := Vector2(418.0, size.y - 40.0) if not cockpit else Vector2(34.0, 60.0)
	var r := 17.0
	var lv := clampf(bladder.level, 0.0, 1.0)
	if lv >= 1.0:
		c += Vector2(sin(Time.get_ticks_msec() * 0.03), cos(Time.get_ticks_msec() * 0.041)) * (1.0 + 2.5 * bladder.nerves)
	draw_rect(Rect2(c.x, c.y - 13.0, r + (112.0 if lv >= 1.0 else 58.0), 26.0), Color(0.05, 0.07, 0.09, 0.55))
	draw_circle(c, r + 4.0, Color(0.05, 0.07, 0.09, 0.6))
	draw_line(c + Vector2(0, r - 1.0), c + Vector2(0, r + 6.0), Color(0.9, 0.75, 0.75), 4.0)
	# Pegel als Kreisabschnitt
	if lv > 0.01:
		var col := Color(0.95, 0.85, 0.25) if lv < Bladder.URGE else (Color(1.0, 0.65, 0.2) if lv < 1.0 else Color(1.0, 0.35, 0.25))
		if lv >= 0.995:
			draw_circle(c, r - 2.0, col)
		else:
			var a := acos(clampf(1.0 - 2.0 * lv, -1.0, 1.0))    # halber Öffnungswinkel, von unten gemessen
			var pts := PackedVector2Array()
			for i in 17:
				var w := PI * 0.5 - a + 2.0 * a * i / 16.0
				pts.append(c + Vector2(cos(w), sin(w)) * (r - 2.0))
			draw_colored_polygon(pts, col)
	draw_arc(c, r, 0.0, TAU, 28, Color(0.95, 0.75, 0.75), 2.0, true)
	var txt := "läuft ..." if bladder.peeing else ("voll! Taste %s" % Settings.key_for("pee") if lv >= 1.0 else "%d %%" % roundi(lv * 100.0))
	_text(c + Vector2(r + 9.0, 5.0), txt, 14, Color(1.0, 0.75, 0.65) if lv >= 1.0 else Color.WHITE)
	if bladder.bag > 0.0 and not bladder.peeing:
		var b := c + Vector2(r + (126.0 if lv >= 1.0 else 72.0), 2.0)
		draw_colored_polygon(PackedVector2Array([b + Vector2(-8, -4), b + Vector2(8, -4), b + Vector2(10, 11), b + Vector2(-10, 11)]), Color(0.95, 0.85, 0.25, 0.9))
		draw_line(b + Vector2(-5, -8), b + Vector2(5, -8), Color(0.9, 0.9, 0.9), 3.0)
		_text(b + Vector2(15.0, 5.0), "Taste %s: abwerfen" % Settings.key_for("pee") if lv < 1.0 else "", 14, Color(0.75, 0.9, 1.0))


## Endteil: Radhöhe und Sinken groß genug, um sie beim Blick auf die Bahn mitzulesen, und der
## Augenblick zum Abfangen. Am Bildschirm fehlt das Höhengefühl, das man in echt hat.
func _draw_flare(pc: PlayerController) -> void:
	var c := Vector2(size.x * 0.5, 104.0)
	var h := maxf(pc.wheel_height(), 0.0)
	var sink := pc.closure()
	var col := Color(0.55, 1.0, 0.6) if sink < 1.2 else (Color(1.0, 0.85, 0.4) if sink < 2.5 else Color(1.0, 0.45, 0.35))
	draw_rect(Rect2(c.x - 128.0, c.y - 25.0, 256.0, 34.0), Color(0.05, 0.07, 0.09, 0.55))
	_text(c + Vector2(-118.0, 0.0), "Rad", 14, Color(0.8, 0.85, 0.9))
	_text(c + Vector2(-84.0, 0.0), ("%.1f m" % h) if h < 9.95 else ("%d m" % roundi(h)), 24)
	_text(c + Vector2(14.0, 0.0), "%s %.1f m/s" % ["↓" if sink >= 0.0 else "↑", absf(sink)], 21, col)
	var hint := ""
	if pc.too_fast():
		hint = "Zu schnell zum Landen"
	elif pc.flare_on:
		hint = "Abfanghilfe"
	elif pc.flare_assist and sink > 1.0 and pc.time_to_ground() < 2.6:
		hint = "Maus zu dir ziehen" if pc.mouse_landing else "Abfangen: %s drücken, bis es kaum noch sinkt" % Settings.key_for("pitch_down" if pc.invert_pitch else "pitch_up")
	if hint != "":
		_text(c + Vector2(0.0, 30.0), hint, 14 if pc.flare_on else 20, Color(0.75, 0.9, 1.0) if pc.flare_on else Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 0)


func _near_airfield() -> bool:
	var p := Vector2(player.flight.position.x, player.flight.position.z)
	var af := terrain.nearest_airfield(p)
	return not af.is_empty() and p.distance_to(Vector2(af.pos.x, af.pos.z)) < 2500.0


func _draw_messages() -> void:
	var y := 128.0 if crew_text == "" and lesson == null else 206.0
	if _flare_shown:
		y += 36.0
	for m in _msgs:
		var a := clampf(m[1], 0.0, 1.0)
		_text(Vector2(size.x * 0.5, y), m[0], 19, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, 0)
		y += 26


## Tastenbelegung nach Themen in zwei Spalten rechts; Mitte und linke Seite bleiben frei zum
## Weiterfliegen. Zusammengehörige Tasten stehen in einer Zeile.
func _draw_help() -> void:
	var cw := 352.0
	var w := cw * 2.0 + 24.0
	var total := 0
	for g in Settings.GROUPS:
		total += g[1].size() + 2
	# Themen auf zwei Spalten verteilen, ohne eines zu trennen
	var split := 0
	var acc := 0
	for g in Settings.GROUPS:
		if acc >= total / 2:
			break
		acc += g[1].size() + 2
		split += 1
	var rows := maxi(acc, total - acc)
	var lh := clampf((size.y - 80.0) / float(rows), 15.0, 23.0)
	var fs := int(clampf(lh - 7.0, 11.0, 15.0))
	var r := Rect2(size.x - w - 10.0, 10.0, w, lh * rows + 58.0)
	draw_rect(r, Color(0.04, 0.05, 0.07, 0.88))
	_text(r.position + Vector2(14.0, 26.0), "Tastenbelegung", 18, Color(1, 0.9, 0.6))
	_text(r.position + Vector2(170.0, 25.0), "%s schließt. Ändern: %s, Einstellungen" % [Settings.key_for("help"), Settings.key_for("menu")], 13, Color(0.8, 0.8, 0.8))
	for c in 2:
		var x := r.position.x + 14.0 + c * cw
		var y := r.position.y + 36.0 + lh
		for g in (Settings.GROUPS.slice(0, split) if c == 0 else Settings.GROUPS.slice(split)):
			_text(Vector2(x, y), str(g[0]).to_upper(), fs, Color(1, 0.9, 0.6))
			draw_line(Vector2(x, y + 5.0), Vector2(x + cw - 24.0, y + 5.0), Color(1, 0.9, 0.6, 0.35), 1.0)
			y += lh + 2.0
			for row in g[1]:
				var kx := x
				for act in row[0]:
					kx = _keycap(Vector2(kx, y), Settings.key_for(act), fs)
				var tx := maxf(x + 96.0, kx + 6.0)
				_text(Vector2(tx, y), _short(str(row[1]), fs, x + cw - 18.0 - tx), fs)
				y += lh
			y += lh - 2.0


## Taste als kleines Kästchen; liefert die x-Position dahinter
func _keycap(p: Vector2, s: String, fs: int) -> float:
	var tw := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var bw := maxf(tw + 10.0, fs + 8.0)
	var box := Rect2(p.x, p.y - fs - 0.5, bw, fs + 5.0)
	draw_rect(box, Color(0.2, 0.26, 0.33, 0.95))
	draw_rect(box, Color(0.55, 0.7, 0.85, 0.8), false, 1.0)
	draw_string(_font, Vector2(p.x + (bw - tw) * 0.5, p.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.85, 0.95, 1.0))
	return p.x + bw + 4.0


## Text auf die Spaltenbreite kürzen
func _short(s: String, fs: int, width: float) -> String:
	if _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= width:
		return s
	while s.length() > 4 and _font.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		s = s.substr(0, s.length() - 1)
	return s.strip_edges() + "…"
