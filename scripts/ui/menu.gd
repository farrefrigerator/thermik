class_name GameMenu
extends Control
## Hauptmenü, Pausenmenü und Einstellungen (inkl. freier Tastenbelegung).

signal start_requested(cfg: Dictionary)
signal resume_requested
signal replay_requested(t: float)
signal reset_requested
signal quit_requested
signal graphics_changed
signal lesson_requested(lid: String)
signal tasks_changed(select_name: String)
signal mp_start_requested
signal mp_lobby_requested
signal mp_leave_requested
signal save_requested(slot: String, title: String)
signal load_requested(slot: String)

var tasks: Array[Task] = []
var in_flight := false

var _main: PanelContainer
var _settings: PanelContainer
var _brief_panel: PanelContainer
var _ana_panel: PanelContainer
var _analysis: FlightAnalysis
var _ana_btn: Button
var _replay_btn: Button
var _lobby_panel: PanelContainer
var _lobby: LobbyPanel
var _mp_btn: Button
var _mp_lobby_btn: Button
var _mp_leave_btn: Button
var analysis_provider: Callable      ## liefert [Flugzeuge, Spieler] für die Flugauswertung
var _checks := {}                    ## Einstellungs-Schalter (für Realismus-Stufen)
var _briefing: WeatherBriefing
var day_seed := 1                   ## Wettertag (gleicher Seed = gleiches Wetter)
var _mode: OptionButton
var _task: OptionButton
var _weather: OptionButton
var _glider: OptionButton
var _npcs: SpinBox
var _time: OptionButton
var _ballast: OptionButton
var _launch: OptionButton
var _season: OptionButton
const SEASONS := ["Frühjahr (Raps, Thermik etwas schwächer)", "Sommer", "Herbst (abgeerntet, Thermik deutlich schwächer)"]
var editor_terrain: Terrain          ## für den Aufgabeneditor (setzt das Spiel)
var _badge_panel: PanelContainer
var _school_panel: PanelContainer
var _school_list: VBoxContainer
var _badge_text: Label
var _editor: TaskEditor
var _resume_btn: Button
var _reset_btn: Button
var reset_state: Callable            ## Beschriftung des Knopfs "Zurücksetzen", "" = geht gerade nicht (setzt das Spiel)
var landed: Callable                 ## true: Flug ist zu Ende, die Auswertung wird vorgewählt
var reset_first: Callable            ## true: Knopf vorwählen (nach Bruch oder Zieldurchgang), Eingabetaste genügt
var _start_btn: Button
var _records: Label
var _desc: Label
var _wait_action := ""
var _key_buttons := {}
var save_blocker: Callable           ## liefert "" (Speichern geht) oder den Grund (setzt das Spiel)
var _saves_panel: PanelContainer
var _saves_list: VBoxContainer
var _save_name: LineEdit
var _save_row: HBoxContainer
var _save_note: Label

const START_TIMES := [10.5, 11.5, 13.0, 15.0, 17.0]
const MODES := [["free", "Freier Streckenflug"], ["race", "Rennen (Wettbewerb, Tagespunkte)"], ["gp", "Grand Prix (gemeinsamer Start, Platzpunkte)"]]
const SPORT := ["pass", "kamm", "hermann", "rursee", "rhein", "moehne", "baldeney", "hang15", "hang60"]   ## Sportflüge (GateRun), nur im Einzelspiel
const LAUNCHES := [["tow", "F-Schlepp"], ["winch", "Windenstart"], ["self", "Eigenstart (nur Eigenstarter, sonst F-Schlepp)"], ["air", "In der Luft (schon ausgeklinkt)"]]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.04, 0.07, 0.45)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var th := Theme.new()
	th.default_font_size = 17
	theme = th
	day_seed = randi_range(1, 999999)
	_build_main()
	_build_settings()
	_build_briefing()
	_build_analysis()
	_build_lobby()
	_build_badges()
	_build_school()
	_build_saves()
	_settings.visible = false
	_brief_panel.visible = false
	_ana_panel.visible = false


func _panel(w: float) -> Array:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.12, 0.93)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(24)
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = Vector2(w, 0)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Der Container liegt bildschirmfüllend über dem anderen Panel und darf
	# keine Mausklicks abfangen (sonst ist das Hauptmenü nicht bedienbar).
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	return [pc, vb]


func _row(vb: VBoxContainer, label: String, ctrl: Control, width := 170.0) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(width, 0)
	hb.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctrl)
	vb.add_child(hb)


func _build_main() -> void:
	var r := _panel(1000)
	_main = r[0]
	var vb: VBoxContainer = r[1]
	var title := Label.new()
	title.text = "Thermik"
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := Label.new()
	sub.text = "Segelflug-Streckensimulator: Nordrhein-Westfalen und Teutoburger Wald\nKartendaten © OpenStreetMap-Mitwirkende (ODbL), Höhen: Copernicus DEM © DLR e.V. / Airbus\nWendepunkte: Platzmeisterschaft EDLY 2026 (Worldwide Soaring Turnpoint Exchange)\nLufträume © DFS Deutsche Flugsicherung GmbH (CC BY 4.0), bearbeitet. Nicht für echte Flüge verwenden!"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(0.75, 0.85, 1.0)
	vb.add_child(sub)
	vb.add_child(HSeparator.new())
	# zwei Spalten: links die Einstellungen des Flugs, rechts die Knöpfe (passt so auch
	# ins Fenster, wenn viele Knöpfe dazukommen)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 28)
	vb.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(580, 0)
	left.add_theme_constant_override("separation", 10)
	cols.add_child(left)
	cols.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(340, 0)
	right.add_theme_constant_override("separation", 10)
	cols.add_child(right)
	vb = left

	_mode = OptionButton.new()
	for md in MODES:
		_mode.add_item(md[1])
	for sp in SPORT:
		_mode.add_item(GateRun.title(sp))
	_mode.item_selected.connect(func(_i: int) -> void: _update_desc())
	_row(vb, "Modus", _mode)
	_task = OptionButton.new()
	_task.item_selected.connect(func(_i: int) -> void:
		_apply_weather_hint()
		_update_desc())
	_row(vb, "Aufgabe", _task)
	var eb := HBoxContainer.new()
	var b_new := Button.new()
	b_new.text = "Neue Aufgabe zeichnen"
	b_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_new.pressed.connect(func() -> void: open_editor({}))
	eb.add_child(b_new)
	var b_edit := Button.new()
	b_edit.text = "Gewählte bearbeiten"
	b_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_edit.pressed.connect(func() -> void:
		if _task.selected >= 0 and _task.selected < tasks.size() and tasks[_task.selected].custom:
			open_editor(tasks[_task.selected].def)
		else:
			open_editor({}))
	eb.add_child(b_edit)
	var b_del := Button.new()
	b_del.text = "Eigene löschen"
	b_del.tooltip_text = "Löscht die gewählte eigene Aufgabe (die eingebauten bleiben)"
	b_del.pressed.connect(func() -> void:
		if _task.selected >= 0 and _task.selected < tasks.size() and tasks[_task.selected].custom:
			CustomTasks.remove(str(tasks[_task.selected].def.get("name", "")))
			tasks_changed.emit(""))
	eb.add_child(b_del)
	vb.add_child(eb)
	_weather = OptionButton.new()
	for k in Weather.PRESETS.keys():
		_weather.add_item(Weather.PRESETS[k].label)
		_weather.set_item_metadata(_weather.item_count - 1, k)
	_weather.item_selected.connect(func(i: int) -> void:
		day_seed = randi_range(1, 999999)
		if str(_weather.get_item_metadata(i)) == "front":
			_time.select(START_TIMES.find(13.0))      # sonst fliegt man stundenlang, bis sie da ist
		_update_desc())
	_row(vb, "Wetter", _weather)
	var wb := HBoxContainer.new()
	var bb := Button.new()
	bb.text = "Wetterbriefing"
	bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bb.pressed.connect(_open_briefing)
	wb.add_child(bb)
	var nb := Button.new()
	nb.text = "Neuer Wettertag"
	nb.tooltip_text = "Gleiche Wetterlage, aber neu gewürfelte Werte (Temperatur, Taupunkt, Inversion, Wind)"
	nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nb.pressed.connect(func() -> void:
		day_seed = randi_range(1, 999999)
		_open_briefing())
	wb.add_child(nb)
	vb.add_child(wb)
	_glider = OptionButton.new()
	for p in GliderParams.all_types():
		_glider.add_item(p.type_name)
		_glider.set_item_metadata(_glider.item_count - 1, p.id)
	_glider.item_selected.connect(func(_i: int) -> void: _update_desc())
	_row(vb, "Flugzeug", _glider)
	_ballast = OptionButton.new()
	_ballast.add_item("ohne Wasser")
	_ballast.add_item("halb")
	_ballast.add_item("voll (150 kg, Offene Klasse 190 kg)")
	_ballast.tooltip_text = "Wasserballast: schneller im Vorflug, aber schlechter im Steigen. Taste K lässt ab (nur einmal möglich, dauert etwa zwei Minuten). Clubklasse, Ka 8 und ASK 13 haben keine Tanks."
	_ballast.select(roundi(float(Settings.get_opt("ballast", 0.0)) * 2.0))
	_row(vb, "Wasserballast", _ballast)
	_launch = OptionButton.new()
	for i in LAUNCHES.size():
		_launch.add_item(LAUNCHES[i][1])
		if LAUNCHES[i][0] == Settings.get_opt("launch", "tow"):
			_launch.select(i)
	_launch.tooltip_text = "F-Schlepp: hinter dem Schleppflugzeug auf etwa 600 m. Windenstart: steil auf etwa 350 m, danach heißt es schnell Thermik finden.\nTaste %s klinkt aus. Wer vor dem Abflug wieder am Platz landet, kann neu starten." % Settings.key_for("release")
	_row(vb, "Start", _launch)
	_season = OptionButton.new()
	for sn in SEASONS:
		_season.add_item(sn)
	_season.select(clampi(int(Settings.get_opt("season", 1)), 0, 2))
	_row(vb, "Jahreszeit", _season)
	_npcs = SpinBox.new()
	_npcs.min_value = 0
	_npcs.max_value = 12
	_npcs.value = Settings.get_opt("npc_count", 8)
	_row(vb, "KI-Flugzeuge", _npcs)
	_time = OptionButton.new()
	for t in START_TIMES:
		_time.add_item("%02d:%02d Uhr" % [int(t), int(fmod(t, 1.0) * 60)])
	_time.select(1)
	_row(vb, "Startzeit", _time)
	# Beschreibung und Bestenlisten werden je nach Strecke lang: eigener Bildlauf statt Überlauf
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(510, 165)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(sc)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(info)
	_desc = Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.modulate = Color(0.8, 0.85, 0.9)
	_desc.custom_minimum_size = Vector2(480, 0)
	info.add_child(_desc)
	_records = Label.new()
	_records.modulate = Color(1.0, 0.9, 0.6)
	_records.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_records)
	var rs := Button.new()
	rs.text = "Gesamtwertung zurücksetzen"
	rs.pressed.connect(func() -> void:
		Records.reset_series()
		_update_desc())
	info.add_child(rs)
	vb = right
	_resume_btn = Button.new()
	_resume_btn.text = "Weiterfliegen"
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vb.add_child(_resume_btn)
	_reset_btn = Button.new()
	_reset_btn.text = "Flugzeug zurücksetzen"
	_reset_btn.pressed.connect(func() -> void: reset_requested.emit())
	vb.add_child(_reset_btn)
	_ana_btn = Button.new()
	_ana_btn.text = "Flugauswertung"
	_ana_btn.pressed.connect(_open_analysis)
	vb.add_child(_ana_btn)
	_replay_btn = Button.new()
	_replay_btn.text = "Flug nochmal ansehen"
	_replay_btn.pressed.connect(func() -> void: replay_requested.emit(-1.0))
	vb.add_child(_replay_btn)
	_start_btn = Button.new()
	_start_btn.text = "Starten"
	_start_btn.pressed.connect(_on_start)
	vb.add_child(_start_btn)
	_mp_btn = Button.new()
	_mp_btn.text = "Mehrspieler im Netzwerk (LAN)"
	_mp_btn.pressed.connect(show_lobby)
	vb.add_child(_mp_btn)
	_mp_lobby_btn = Button.new()
	_mp_lobby_btn.text = "Alle zurück in die Lobby (Flug beenden)"
	_mp_lobby_btn.pressed.connect(func() -> void: mp_lobby_requested.emit())
	vb.add_child(_mp_lobby_btn)
	_mp_leave_btn = Button.new()
	_mp_leave_btn.text = "Mehrspieler verlassen"
	_mp_leave_btn.pressed.connect(func() -> void: mp_leave_requested.emit())
	vb.add_child(_mp_leave_btn)
	var svb := Button.new()
	svb.text = "Spielstände (speichern und laden)"
	svb.pressed.connect(open_saves)
	vb.add_child(svb)
	var sch := Button.new()
	sch.text = "Flugschule (Übungen)"
	sch.pressed.connect(func() -> void:
		_fill_school()
		_main.visible = false
		_school_panel.visible = true)
	vb.add_child(sch)
	var bdg := Button.new()
	bdg.text = "Leistungsabzeichen (Silber, Gold, Diamant)"
	bdg.pressed.connect(func() -> void:
		_badge_text.text = Badges.overview()
		_main.visible = false
		_badge_panel.visible = true)
	vb.add_child(bdg)
	var sb := Button.new()
	sb.text = "Einstellungen und Tastenbelegung"
	sb.pressed.connect(func() -> void:
		_main.visible = false
		_settings.visible = true)
	vb.add_child(sb)
	var qb := Button.new()
	qb.text = "Beenden"
	qb.pressed.connect(func() -> void: quit_requested.emit())
	vb.add_child(qb)
	# Auswahl aus den Einstellungen übernehmen
	for i in _weather.item_count:
		if _weather.get_item_metadata(i) == Settings.get_opt("weather", "normal"):
			_weather.select(i)
			if str(_weather.get_item_metadata(i)) == "front":
				_time.select(START_TIMES.find(13.0))
	for i in _glider.item_count:
		if _glider.get_item_metadata(i) == Settings.get_opt("glider", "racer15"):
			_glider.select(i)


## Aufgabeneditor über dem Menü öffnen
func open_editor(d: Dictionary) -> void:
	if editor_terrain == null:
		return
	if _editor == null:
		_editor = TaskEditor.new()
		_editor.setup(editor_terrain)
		add_child(_editor)
		_editor.saved.connect(func(dd: Dictionary) -> void:
			_editor.visible = false
			_main.visible = true
			tasks_changed.emit(str(dd.get("name", ""))))
		_editor.closed.connect(func() -> void:
			_editor.visible = false
			_main.visible = true)
	_editor.visible = true
	_main.visible = false
	_editor.edit(d)


func select_task_named(prefix: String) -> void:
	for i in tasks.size():
		if tasks[i].custom and str(tasks[i].def.get("name", "")) == prefix:
			_task.select(i)
			_mode.select(1)
			_update_desc()


func set_tasks(t: Array[Task]) -> void:
	tasks = t
	if _lobby:
		_lobby.set_tasks(t)
	_task.clear()
	for tk in tasks:
		_task.add_item(tk.name)
	_update_desc()


## Aufgaben mit eigenem Wetter (Hangflugstrecke: windig) wählen es vor; umstellen bleibt möglich.
func _apply_weather_hint() -> void:
	if _task.selected < 0 or _task.selected >= tasks.size():
		return
	var hint := tasks[_task.selected].weather_hint
	if hint == "":
		return
	for i in _weather.item_count:
		if _weather.get_item_metadata(i) == hint:
			_weather.select(i)


## Sportflug vorwählen (0 = Überflug am Platz)
func select_sport(i: int) -> void:
	_mode.select(MODES.size() + i)
	_mode.item_selected.emit(_mode.selected)


func _task_mode() -> bool:
	return _mode.selected >= 1 and _mode.selected < MODES.size()


## Gewählter Sportflug oder ""
func _sport() -> String:
	return SPORT[_mode.selected - MODES.size()] if _mode.selected >= MODES.size() else ""


func _update_desc() -> void:
	var p := GliderParams.by_id(str(_glider.get_item_metadata(_glider.selected)))
	var s := p.description
	if _task_mode() and _task.selected >= 0 and _task.selected < tasks.size():
		var tk := tasks[_task.selected]
		var names: Array[String] = []
		for pt in tk.points.slice(1, tk.points.size() - 1):
			names.append(str(pt.name))
		s += "\nRennen: %s. Wendepunkte: %s." % [tk.description, ", ".join(names)]
	elif _sport() != "":
		s += "\n%s Festes Wetter, keine anderen Flugzeuge. Neu starten: im Flug %s, dann \"Zurück an den Start\"." % [GateRun.COURSES[_sport()].text, Settings.key_for("menu")]
		var b := Records.sport_best(_sport(), p.id)
		if not b.is_empty():
			s += "\nDein Bestwert mit diesem Flugzeug: %s" % b.info
		var rt := Records.ridge_text(_sport())
		if rt != "":
			s += "\nBestenliste:\n" + rt.get_slice("\n", 0) + ("\n" + "\n".join(rt.split("\n").slice(1, 5)) if rt.contains("\n") else "")
	else:
		s += "\nFreier Flug ab dem Heimatflugplatz, Startart siehe oben."
		if _weather and str(_weather.get_item_metadata(_weather.selected)) == "front":
			s += " Die Kaltfront kommt zwischen 14:30 und 16:30 Uhr am Platz an: davor beste Thermik, dann Schauer und Böen."
	if _mode.selected == 2:
		s += "\nGrand Prix: Startfenster öffnet für alle zugleich, die Zeit läuft ab dann für jeden. Wer zuerst im Ziel ist, gewinnt; Punkte nach Platz."
	_desc.text = s
	_task.disabled = not _task_mode()
	for o in [_weather, _launch, _time, _season]:
		if o:
			(o as OptionButton).disabled = _sport() != ""
	_records.text = Records.summary(tasks)


func show_menu(flying: bool) -> void:
	in_flight = flying
	visible = true
	_main.visible = true
	_settings.visible = false
	_brief_panel.visible = false
	_resume_btn.visible = flying
	var rt := str(reset_state.call()) if flying and reset_state.is_valid() else ""
	_reset_btn.visible = rt != ""
	_reset_btn.text = rt
	if rt != "" and reset_first.is_valid() and reset_first.call():
		_reset_btn.grab_focus.call_deferred()
	elif flying and landed.is_valid() and landed.call():
		_ana_btn.grab_focus.call_deferred()
	elif _reset_btn.has_focus():
		_reset_btn.release_focus()
	_ana_btn.visible = flying
	_replay_btn.visible = flying and not Net.active
	_ana_panel.visible = false
	_lobby_panel.visible = false
	_badge_panel.visible = false
	_school_panel.visible = false
	_saves_panel.visible = false
	_start_btn.text = "Neu starten" if flying else "Starten"
	# Im laufenden Mehrspielerflug: kein Einzelstart, dafür Lobby oder Verlassen
	var mp_flight := Net.active and flying
	_start_btn.visible = not mp_flight
	_mp_btn.visible = not mp_flight
	_mp_lobby_btn.visible = mp_flight and Net.hosting
	_mp_leave_btn.visible = mp_flight
	_mp_leave_btn.text = "Mehrspieler beenden (für alle)" if Net.hosting else "Mehrspieler verlassen"
	_update_desc()


## Mehrspieler-Lobby zeigen
func show_lobby() -> void:
	visible = true
	_main.visible = false
	_settings.visible = false
	_brief_panel.visible = false
	_ana_panel.visible = false
	_lobby_panel.visible = true
	_lobby.refresh()


func lobby_status(text: String) -> void:
	_lobby.set_status(text)


func _build_badges() -> void:
	var r := _panel(900)
	_badge_panel = r[0]
	var vb: VBoxContainer = r[1]
	var title := Label.new()
	title.text = "Leistungsabzeichen"
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)
	_badge_text = Label.new()
	_badge_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_badge_text.custom_minimum_size = Vector2(850, 0)
	_badge_text.add_theme_font_override("font", SystemFont.new())
	vb.add_child(_badge_text)
	var back := Button.new()
	back.text = "Zurück"
	back.pressed.connect(func() -> void:
		_badge_panel.visible = false
		_main.visible = true)
	vb.add_child(back)
	_badge_panel.visible = false


func _build_school() -> void:
	var r := _panel(820)
	_school_panel = r[0]
	var vb: VBoxContainer = r[1]
	var title := Label.new()
	title.text = "Flugschule"
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)
	var hint := Label.new()
	hint.text = "Übung wählen. Im Flug öffnet Esc das Menü, dort lässt sich die Übung wiederholen."
	hint.modulate = Color(0.8, 0.85, 0.9)
	vb.add_child(hint)
	_school_list = VBoxContainer.new()
	vb.add_child(_school_list)
	var back := Button.new()
	back.text = "Zurück"
	back.pressed.connect(func() -> void:
		_school_panel.visible = false
		_main.visible = true)
	vb.add_child(back)
	_school_panel.visible = false


func _fill_school() -> void:
	for c in _school_list.get_children():
		c.queue_free()
	for l in Lesson.LIST:
		var b := Button.new()
		var best := Lesson.best(str(l[0]))
		b.text = "%s%s" % [l[1], ("   (bestes Ergebnis %d Punkte)" % roundi(best)) if best > 0.0 else ("   (versucht)" if best == 0.0 else "")]
		b.tooltip_text = str(l[2])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var lid: String = l[0]
		b.pressed.connect(func() -> void:
			_school_panel.visible = false
			lesson_requested.emit(lid))
		_school_list.add_child(b)


func _build_lobby() -> void:
	var r := _panel(760)
	_lobby_panel = r[0]
	var vb: VBoxContainer = r[1]
	_lobby = LobbyPanel.new()
	vb.add_child(_lobby)
	_lobby.start_pressed.connect(func() -> void: mp_start_requested.emit())
	_lobby.back_pressed.connect(func() -> void:
		_lobby_panel.visible = false
		_main.visible = true)
	_lobby_panel.visible = false


func _on_start() -> void:
	var cfg := {
		"mode": MODES[_mode.selected][0] if _sport() == "" else "free",
		"sport": _sport(),
		"task": _task.selected,
		"weather": str(_weather.get_item_metadata(_weather.selected)),
		"glider": str(_glider.get_item_metadata(_glider.selected)),
		"npcs": int(_npcs.value),
		"start_time": START_TIMES[_time.selected],
		"day_seed": day_seed,
		"ballast": float(_ballast.selected) * 0.5,
		"launch": LAUNCHES[_launch.selected][0],
		"collisions": bool(Settings.get_opt("collisions", true)),
		"season": _season.selected,
		"course": bool(Settings.get_opt("day_course", true)),
	}
	Settings.options["season"] = cfg.season
	Settings.options["launch"] = cfg.launch
	Settings.options["ballast"] = cfg.ballast
	Settings.options["weather"] = cfg.weather
	Settings.options["glider"] = cfg.glider
	Settings.set_opt("npc_count", cfg.npcs)
	start_requested.emit(cfg)


# ------------------------------------------------------------------
# Einstellungen
# ------------------------------------------------------------------

func _build_briefing() -> void:
	var r := _panel(880)
	_brief_panel = r[0]
	var vb: VBoxContainer = r[1]
	var title := Label.new()
	title.text = "Wetterbriefing"
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)
	_briefing = WeatherBriefing.new()
	vb.add_child(_briefing)
	var back := Button.new()
	back.text = "Zurück"
	back.pressed.connect(func() -> void:
		_brief_panel.visible = false
		_main.visible = true)
	vb.add_child(back)


func _build_analysis() -> void:
	var r := _panel(900)
	_ana_panel = r[0]
	var vb: VBoxContainer = r[1]
	var title := Label.new()
	title.text = "Flugauswertung"
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)
	_analysis = FlightAnalysis.new()
	_analysis.watch.connect(func(t: float) -> void: replay_requested.emit(t))
	_analysis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(880, 640)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.add_child(_analysis)
	vb.add_child(sc)
	var back := Button.new()
	back.text = "Zurück"
	back.pressed.connect(func() -> void:
		_ana_panel.visible = false
		_main.visible = true)
	vb.add_child(back)


func _open_analysis() -> void:
	if not analysis_provider.is_valid():
		return
	var d: Array = analysis_provider.call()
	_analysis.track = d[2] if d.size() > 2 else null
	_analysis.show_flight(d[0], d[1])
	_main.visible = false
	_ana_panel.visible = true


func _open_briefing() -> void:
	var wx := str(_weather.get_item_metadata(_weather.selected))
	var wf := -1.0
	if _task_mode() and _task.selected >= 0 and _task.selected < tasks.size():
		wf = tasks[_task.selected].wind_from
	_briefing.show_day(wx, day_seed, wf)
	_main.visible = false
	_brief_panel.visible = true


func _build_settings() -> void:
	var r := _panel(700)
	_settings = r[0]
	var outer: VBoxContainer = r[1]
	var title := Label.new()
	title.text = "Einstellungen"
	title.add_theme_font_size_override("font_size", 28)
	outer.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(650, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	scroll.add_child(vb)

	_slider(vb, "Gesamtlautstärke", "master_volume", 0.0, 1.0)
	_slider(vb, "Variometer", "vario_volume", 0.0, 1.0)
	_slider(vb, "Fahrtgeräusch", "wind_volume", 0.0, 1.0)
	_slider(vb, "Geräusche (Motor, Seil, Rollen, Regen)", "fx_volume", 0.0, 1.0)
	_slider(vb, "Sichtfeld (Grad)", "fov", 50.0, 95.0)
	var gq := OptionButton.new()
	for n in ["Niedrig (schwache Grafik, Laptops)", "Mittel", "Hoch", "Sehr hoch"]:
		gq.add_item(n)
	gq.select(clampi(int(Settings.get_opt("gfx_quality", 2)), 0, 3))
	gq.tooltip_text = "Schatten, Kantenglättung, Auflösung, Geländedetail, Bäume und Wolkenanzahl.\nRuckelt es, eine Stufe niedriger wählen oder die Sichtweite verkleinern."
	gq.item_selected.connect(func(i: int) -> void:
		Settings.options["gfx_quality"] = i
		graphics_changed.emit())
	_row(vb, "Grafikqualität", gq)
	var lk := OptionButton.new()
	for n in ["Klassisch", "Low-Poly"]:
		lk.add_item(n)
	lk.select(clampi(int(Settings.get_opt("gfx_look", 1)), 0, 1))
	lk.tooltip_text = "Low-Poly: kantige Wolken und Hügel, Hecken, Laubwald, kräftige Farben, Schatten von Bäumen und Bergen.\nKlassisch: weiche Formen und blasse Farben wie bisher."
	lk.item_selected.connect(func(i: int) -> void:
		Settings.options["gfx_look"] = i
		graphics_changed.emit())
	_row(vb, "Grafikstil", lk)
	var pn := OptionButton.new()
	for n in ["Wenige (Städte, Burgen, Seen)", "Normal", "Viele (auch Kirchen, Weiler, Hügel)"]:
		pn.add_item(n)
	pn.select(clampi(int(Settings.get_opt("place_names", 1)), 0, 2))
	pn.item_selected.connect(func(i: int) -> void:
		Settings.options["place_names"] = i
		graphics_changed.emit())
	_row(vb, "Ortsnamen im Flug", pn)
	var vs := HSlider.new()
	vs.min_value = 10.0
	vs.max_value = 60.0
	vs.step = 5.0
	vs.value = float(Settings.get_opt("view_km", 40.0))
	vs.custom_minimum_size = Vector2(250, 24)
	var vl := Label.new()
	vl.text = "%d km" % roundi(vs.value)
	vs.value_changed.connect(func(v: float) -> void:
		Settings.options["view_km"] = v
		vl.text = "%d km" % roundi(v)
		graphics_changed.emit())
	var vh := HBoxContainer.new()
	vs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vh.add_child(vs)
	vh.add_child(vl)
	_row(vb, "Sichtweite", vh)
	var fl := OptionButton.new()
	var limits := [0, 30, 60, 120]
	for v in limits:
		fl.add_item("unbegrenzt" if v == 0 else "%d Bilder/s" % v)
	fl.select(maxi(limits.find(int(Settings.get_opt("fps_limit", 0))), 0))
	fl.item_selected.connect(func(i: int) -> void:
		Settings.options["fps_limit"] = limits[i]
		graphics_changed.emit())
	_row(vb, "Bildrate begrenzen", fl)
	var us := HSlider.new()
	us.min_value = 0.7
	us.max_value = 1.6
	us.step = 0.05
	us.value = float(Settings.get_opt("ui_scale", 1.0))
	us.custom_minimum_size = Vector2(250, 24)
	var ul := Label.new()
	ul.text = "%d %%" % roundi(us.value * 100.0)
	us.drag_ended.connect(func(_c: bool) -> void:
		Settings.options["ui_scale"] = us.value
		graphics_changed.emit())
	us.value_changed.connect(func(v: float) -> void: ul.text = "%d %%" % roundi(v * 100.0))
	var uh := HBoxContainer.new()
	us.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uh.add_child(us)
	uh.add_child(ul)
	_row(vb, "Menü und Anzeigen", uh)
	_check(vb, "3D-Auflösung bei großem Fenster begrenzen (flüssiger)", "render_auto")
	_check(vb, "Bildrate (FPS) anzeigen", "show_fps")
	_check(vb, "Ausführlicher Textkasten in der Außenansicht (sonst kompakt)", "hud_full")
	_check(vb, "Zusammenstöße mit anderen Flugzeugen (sonst fliegt man hindurch)", "collisions")
	_check(vb, "FLARM-Warnton", "flarm_sound")
	_check(vb, "Lufträume anzeigen und vor dem Einflug warnen", "airspace")
	_check(vb, "Freigaben im Rechner sofort erteilen, ohne Funk (nicht im Rennen)", "quick_clearance")
	_check(vb, "Knüppel bleibt stehen, wo man ihn loslässt (Komma = mittig)", "sticky_stick")
	_check(vb, "Körpergefühl: Kopf bewegt sich mit Last und Kurve, Schütteln in Turbulenz", "camera_effects")
	_slider(vb, "Mausempfindlichkeit", "mouse_sensitivity", 0.3, 3.0)
	_slider(vb, "Zeitraffer Tagesablauf", "time_scale", 1.0, 10.0)
	_check(vb, "Seitenruder-Assistent (koordiniert Kurven automatisch)", "rudder_assist")
	var rl := OptionButton.new()
	for lv in REALISM:
		rl.add_item(lv.label)
	rl.select(int(Settings.get_opt("realism", 1)))
	rl.tooltip_text = "Einsteiger: alle Hilfen, exakter Wind, Thermikanzeige erlaubt.\nFortgeschritten: Wind nur geschätzt.\nRealistisch: ohne Ruder-Assistenten und ohne Thermikanzeige."
	rl.item_selected.connect(_apply_realism)
	_row(vb, "Realismus", rl)
	_check(vb, "Thermikanzeige (Taste H) im freien Flug erlauben", "thermal_view_allowed")
	_check(vb, "Im Rennen gelten Lufträume (sonst ist der ganze Kurs freigegeben)", "race_airspace")
	_check(vb, "Wetter im Tagesverlauf: Schirmbewölkung und Kaltfront können aufziehen (ab dem nächsten Start)", "day_course")
	_check(vb, "Mücken und Nässe auf den Flügeln verschlechtern die Leistung", "wing_soil")
	_check(vb, "Warnung vor Stromleitungen voraus", "obstacle_warn")
	_check(vb, "Geist: Auf Tiefflug- und Rennstrecken fliegt deine Bestzeit durchsichtig mit", "ghost")
	_check(vb, "Funk der anderen Piloten und der Flugleitung", "radio_chatter")
	_check(vb, "Funk wird vorgelesen", "radio_voice")
	_check(vb, "Funk als Text einblenden", "radio_text")
	_check(vb, "Instrumente im Cockpit eingebaut (sonst als Einblendung)", "cockpit_3d")
	_check(vb, "Betrieb am Startplatz: Leute, Autos, Winde", "field_life")
	_check(vb, "Startassistent: fliegt Windenstart und Schlepp, bis du selbst steuerst", "launch_assist")
	_check(vb, "Motor des Eigenstarters kann das Anspringen verweigern", "motor_faults")
	_check(vb, "Wolkenschatten am Boden", "cloud_shadows")
	_check(vb, "Sollfahrtton im Geradeausflug (piept = ziehen, brummt = drücken)", "stf_tone")
	_check(vb, "Wind exakt anzeigen (sonst wie im Bordrechner aus dem Kreisflug geschätzt)", "wind_exact")
	_check(vb, "Kreisflug-Assistent (Höhenruder: Zug im Kreis automatisch, wie ein leichter Handdruck)", "pitch_assist")
	_check(vb, "Abfanghilfe: beim Landen rundet die Taste \"ziehen\" sanft ab, die Nase bleibt danach stehen", "flare_assist")
	(_checks["flare_assist"] as CheckBox).tooltip_text = "Wirkt nur unter 15 m im Landeanflug (mit Bremsklappen ab 25 m). Von allein landet das Flugzeug nicht: Lässt die Fahrt nach, musst du nachziehen.\nAus: direkter Knüppel wie im übrigen Flug. Gedacht für Joysticks, mit Tasten ist das Abfangen dann sehr schwer."
	_check(vb, "Landen mit Maus oder Touchpad: übernimmt unter 60 m den Knüppel (zu dir ziehen = Nase hoch)", "mouse_landing")
	_check(vb, "Blase des Piloten (Gag): füllt sich im Flug, voll wird er nervös", "bladder")
	_check(vb, "Sinkton des Variometers", "vario_sink_tone")
	_check(vb, "Namen der Flugzeuge anzeigen", "show_labels")
	_check(vb, "Höhenruder invertieren", "invert_pitch")
	_build_joystick(vb)
	vb.add_child(HSeparator.new())
	var kt := Label.new()
	kt.text = "Tastenbelegung (Feld anklicken, dann neue Taste drücken)"
	kt.modulate = Color(1.0, 0.9, 0.6)
	vb.add_child(kt)
	for g in Settings.GROUPS:
		var gl := Label.new()
		gl.text = g[0]
		gl.add_theme_font_size_override("font_size", 20)
		gl.modulate = Color(0.7, 0.9, 1.0)
		vb.add_child(gl)
		for row in g[1]:
			for act in row[0]:
				var action: String = act
				var b := Button.new()
				b.text = Settings.key_for(action)
				b.pressed.connect(func() -> void:
					_refresh_keys()
					_wait_action = action
					b.text = "… Taste drücken …")
				_key_buttons[action] = b
				_row(vb, Settings.label_for(action), b, 560.0)
	var rb := Button.new()
	rb.text = "Standardbelegung wiederherstellen"
	rb.pressed.connect(func() -> void:
		Settings.reset_keys()
		_refresh_keys())
	vb.add_child(rb)
	var back := Button.new()
	back.text = "Zurück"
	back.pressed.connect(func() -> void:
		Settings.save_settings()
		_settings.visible = false
		_main.visible = true)
	outer.add_child(back)


func _slider(vb: VBoxContainer, label: String, key: String, lo: float, hi: float) -> void:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = (hi - lo) / 100.0
	s.value = float(Settings.get_opt(key, lo))
	s.custom_minimum_size = Vector2(250, 24)
	s.value_changed.connect(func(v: float) -> void: Settings.options[key] = v)
	_row(vb, label, s)


func _check(vb: VBoxContainer, label: String, key: String) -> void:
	var c := CheckBox.new()
	c.text = label
	c.button_pressed = bool(Settings.get_opt(key, false))
	c.toggled.connect(func(on: bool) -> void:
		Settings.options[key] = on
		if key == "render_auto":
			graphics_changed.emit())
	vb.add_child(c)
	_checks[key] = c


## Realismus-Stufe: setzt die einzelnen Hilfen auf einmal (danach einzeln änderbar)
const REALISM := [
	{"label": "Einsteiger", "wing_soil": false, "motor_faults": false, "rudder_assist_strength": 1.0, "flare_assist": true, "pitch_assist": true, "rudder_assist": true, "wind_exact": true, "thermal_view_allowed": true, "stf_tone": true, "launch_assist": true},
	{"label": "Fortgeschritten", "wing_soil": true, "motor_faults": true, "rudder_assist_strength": 0.5, "flare_assist": true, "pitch_assist": true, "rudder_assist": true, "wind_exact": false, "thermal_view_allowed": true, "stf_tone": true, "launch_assist": true},
	{"label": "Realistisch", "wing_soil": true, "motor_faults": true, "rudder_assist_strength": 0.0, "flare_assist": false, "pitch_assist": false, "rudder_assist": false, "wind_exact": false, "thermal_view_allowed": false, "stf_tone": true, "launch_assist": false},
]


func _apply_realism(i: int) -> void:
	var r: Dictionary = REALISM[i]
	Settings.options["realism"] = i
	for k in r.keys():
		if k == "label":
			continue
		Settings.options[k] = r[k]
		if _checks.has(k):
			(_checks[k] as CheckBox).set_pressed_no_signal(bool(r[k]))
	Settings.save_settings()


func _refresh_keys() -> void:
	for a in _key_buttons.keys():
		(_key_buttons[a] as Button).text = Settings.key_for(a)


func _input(event: InputEvent) -> void:
	if _wait_action != "" and event is InputEventKey and event.pressed:
		Settings.rebind(_wait_action, event.physical_keycode)
		_wait_action = ""
		_refresh_keys()
		get_viewport().set_input_as_handled()
	elif _wait_action != "" and event is InputEventJoypadButton and event.pressed:
		Settings.rebind(_wait_action, Settings.JOY_BASE - event.button_index)
		_wait_action = ""
		_refresh_keys()
		get_viewport().set_input_as_handled()


var _joy_live: Label


func _process(_dt: float) -> void:
	# Joystick-Seite: Achsen live anzeigen
	if _joy_live and _settings.visible:
		var pads := Input.get_connected_joypads()
		if pads.is_empty():
			_joy_live.text = "Kein Joystick erkannt (einstecken, dann erscheint er hier)."
		else:
			var dev := int((Settings.get_opt("joy", {}) as Dictionary).get("device", pads[0]))
			if not pads.has(dev):
				dev = pads[0]
			var parts: Array[String] = []
			for a in 8:
				parts.append("%d: %+.2f" % [a, Input.get_joy_axis(dev, a)])
			_joy_live.text = "%s\nAchsen  %s" % [Input.get_joy_name(dev), "   ".join(parts)]


## Joystick und Pedale: Achsen den Rudern zuordnen
func _build_joystick(vb: VBoxContainer) -> void:
	vb.add_child(HSeparator.new())
	var t := Label.new()
	t.text = "Joystick und Pedale (Achse bewegen, Nummer ablesen, zuordnen)"
	t.modulate = Color(1.0, 0.9, 0.6)
	vb.add_child(t)
	_joy_live = Label.new()
	_joy_live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_joy_live)
	var joy: Dictionary = (Settings.get_opt("joy", {}) as Dictionary).duplicate()
	var save := func() -> void:
		var pads := Input.get_connected_joypads()
		joy["device"] = pads[0] if not pads.is_empty() else 0
		Settings.options["joy"] = joy.duplicate()
	for fn in [["roll", "Querruder"], ["pitch", "Höhenruder"], ["yaw", "Seitenruder (Pedale)"], ["brake", "Bremsklappen (Schubhebel)"]]:
		var hb := HBoxContainer.new()
		var ob := OptionButton.new()
		ob.add_item("keine Achse")
		for a in 8:
			ob.add_item("Achse %d" % a)
		ob.select(int(joy.get(fn[0] + "_axis", -1)) + 1)
		var key: String = fn[0]
		ob.item_selected.connect(func(i: int) -> void:
			joy[key + "_axis"] = i - 1
			save.call())
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(ob)
		var inv := CheckBox.new()
		inv.text = "umkehren"
		inv.button_pressed = bool(joy.get(fn[0] + "_invert", false))
		inv.toggled.connect(func(on: bool) -> void:
			joy[key + "_invert"] = on
			save.call())
		hb.add_child(inv)
		_row(vb, fn[1], hb)
	for sl in [["deadzone", "Totzone", 0.0, 0.3, 0.05], ["expo", "Kurve (fein um die Mitte)", 0.0, 0.9, 0.3]]:
		var s := HSlider.new()
		s.min_value = sl[2]
		s.max_value = sl[3]
		s.step = 0.01
		s.value = float(joy.get(sl[0], sl[4]))
		s.custom_minimum_size = Vector2(250, 24)
		var k2: String = sl[0]
		s.value_changed.connect(func(v: float) -> void:
			joy[k2] = v
			save.call())
		_row(vb, sl[1], s)
	var hint := Label.new()
	hint.text = "Tasten des Joysticks lassen sich unten wie Tastaturtasten belegen (Feld anklicken, Joystick-Taste drücken)."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(0.8, 0.85, 0.9)
	vb.add_child(hint)


# ------------------------------------------------------------------
# Spielstände
# ------------------------------------------------------------------

func _build_saves() -> void:
	var r := _panel(900)
	_saves_panel = r[0]
	var vb: VBoxContainer = r[1]
	var title := Label.new()
	title.text = "Spielstände"
	title.add_theme_font_size_override("font_size", 28)
	vb.add_child(title)
	var hint := Label.new()
	hint.text = "Im Flug: F5 speichert schnell, F9 lädt den Schnellspeicherstand."
	hint.modulate = Color(0.8, 0.85, 0.9)
	vb.add_child(hint)
	_save_row = HBoxContainer.new()
	_save_name = LineEdit.new()
	_save_name.placeholder_text = "Name (leer = Aufgabe)"
	_save_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_row.add_child(_save_name)
	var sb := Button.new()
	sb.text = "Als neuen Spielstand speichern"
	sb.pressed.connect(func() -> void:
		save_requested.emit("", _save_name.text.strip_edges())
		_save_name.text = ""
		_fill_saves())
	_save_row.add_child(sb)
	vb.add_child(_save_row)
	_save_note = Label.new()
	_save_note.modulate = Color(1.0, 0.8, 0.5)
	_save_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_save_note)
	vb.add_child(HSeparator.new())
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(850, 420)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_saves_list = VBoxContainer.new()
	_saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_saves_list)
	vb.add_child(sc)
	var back := Button.new()
	back.text = "Zurück"
	back.pressed.connect(func() -> void:
		_saves_panel.visible = false
		_main.visible = true)
	vb.add_child(back)
	_saves_panel.visible = false


func open_saves() -> void:
	_main.visible = false
	_saves_panel.visible = true
	_fill_saves()


func _fill_saves() -> void:
	var why := str(save_blocker.call()) if save_blocker.is_valid() else "Kein laufender Flug"
	var can_save := why == ""
	_save_row.visible = in_flight
	for c in _save_row.get_children():
		if c is Button:
			(c as Button).disabled = not can_save
		elif c is LineEdit:
			(c as LineEdit).editable = can_save
	_save_note.text = "" if can_save or not in_flight else why
	_save_note.visible = _save_note.text != ""
	for c in _saves_list.get_children():
		c.queue_free()
	var all := SaveGame.list()
	if all.is_empty():
		var l := Label.new()
		l.text = "Noch keine Spielstände."
		_saves_list.add_child(l)
		return
	for e in all:
		var hb := HBoxContainer.new()
		var l := Label.new()
		var name_txt := str(e.title)
		if str(e.slot) == SaveGame.QUICK:
			name_txt = "[Schnellspeicher] " + name_txt
		l.text = "%s\n%s, gespeichert %s" % [name_txt, e.info, str(e.saved_at).replace("T", " ").substr(0, 16)]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hb.add_child(l)
		var slot: String = e.slot
		var lb := Button.new()
		lb.text = "Laden"
		lb.disabled = Net.active
		lb.pressed.connect(func() -> void:
			_saves_panel.visible = false
			load_requested.emit(slot))
		hb.add_child(lb)
		if in_flight and can_save:
			var ob := Button.new()
			ob.text = "Überschreiben"
			ob.pressed.connect(func() -> void:
				save_requested.emit(slot, _save_name.text.strip_edges())
				_fill_saves())
			hb.add_child(ob)
		var db := Button.new()
		db.text = "Löschen"
		db.pressed.connect(func() -> void:
			if db.text == "Löschen":
				db.text = "Wirklich löschen?"
			else:
				SaveGame.remove(slot)
				_fill_saves())
		hb.add_child(db)
		_saves_list.add_child(hb)
		_saves_list.add_child(HSeparator.new())
