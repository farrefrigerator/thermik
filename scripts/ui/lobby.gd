class_name LobbyPanel
extends VBoxContainer
## Mehrspieler-Lobby: Spiel eröffnen oder beitreten, Mitspieler sehen,
## Flugzeug wählen, und (als Host) Aufgabe und Wetter festlegen.

signal start_pressed
signal back_pressed

const START_TIMES := [10.5, 11.5, 13.0, 15.0, 17.0]

var tasks: Array[Task] = []

var _browse: VBoxContainer
var _room: VBoxContainer
var _name: LineEdit
var _color: OptionButton
var _games: ItemList
var _ip: LineEdit
var _status: Label
var _players: Label
var _addr: Label
var _glider: OptionButton
var _ballast: OptionButton
var _ready_box: CheckBox
var _host_box: VBoxContainer
var _mode: OptionButton
var _task: OptionButton
var _weather: OptionButton
var _npcs: SpinBox
var _time: OptionButton
var _launch: OptionButton
var _collide: CheckBox
var _seat: OptionButton
var _season: OptionButton
var _thermal_view: CheckBox
var _summary: Label
var _start: Button
var _refresh_t := 0.0
var _game_ips: Array[String] = []
var _updating := false


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "Mehrspieler im Netzwerk"
	title.add_theme_font_size_override("font_size", 28)
	add_child(title)
	_build_browse()
	_build_room()
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(680, 0)
	_status.modulate = Color(1.0, 0.9, 0.6)
	add_child(_status)
	Net.lobby_changed.connect(refresh)
	Net.status.connect(set_status)
	refresh()


func _row(vb: VBoxContainer, label: String, ctrl: Control) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(170, 0)
	hb.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctrl)
	vb.add_child(hb)


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------
# Spiel suchen oder eröffnen
# ------------------------------------------------------------------

func _build_browse() -> void:
	_browse = VBoxContainer.new()
	_browse.add_theme_constant_override("separation", 8)
	add_child(_browse)
	_name = LineEdit.new()
	_name.max_length = 16
	_name.placeholder_text = "Dein Name"
	var n := str(Settings.get_opt("mp_name", ""))
	_name.text = n if n != "" else OS.get_environment("USER" if OS.get_name() != "Windows" else "USERNAME").left(16)
	_row(_browse, "Name", _name)
	_color = OptionButton.new()
	for i in Net.COLOR_NAMES.size():
		_color.add_item(Net.COLOR_NAMES[i])
	_color.select(clampi(int(Settings.get_opt("mp_color", 0)), 0, Net.COLOR_NAMES.size() - 1))
	_row(_browse, "Farbe", _color)
	_browse.add_child(_button("Spiel eröffnen (ich bin Host)", _on_host))
	_browse.add_child(HSeparator.new())
	var gl := Label.new()
	gl.text = "Gefundene Spiele im Netzwerk (Doppelklick = beitreten):"
	_browse.add_child(gl)
	_games = ItemList.new()
	_games.custom_minimum_size = Vector2(0, 120)
	_games.item_selected.connect(func(i: int) -> void:
		if i < _game_ips.size():
			_ip.text = _game_ips[i])
	_games.item_activated.connect(func(i: int) -> void:
		if i < _game_ips.size():
			_ip.text = _game_ips[i]
			_on_join())
	_browse.add_child(_games)
	var hb := HBoxContainer.new()
	_ip = LineEdit.new()
	_ip.placeholder_text = "IP-Adresse des Hosts, z. B. 192.168.178.20"
	_ip.text = str(Settings.get_opt("mp_ip", ""))
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.text_submitted.connect(func(_t: String) -> void: _on_join())
	hb.add_child(_ip)
	var jb := Button.new()
	jb.text = "Beitreten"
	jb.pressed.connect(_on_join)
	hb.add_child(jb)
	_browse.add_child(hb)
	# zuletzt benutzte Adressen (z. B. Tailscale-Adressen fürs Spiel übers Internet)
	var recent: Array = Settings.get_opt("mp_recent", [])
	if not recent.is_empty():
		var rb := HBoxContainer.new()
		var rl := Label.new()
		rl.text = "Zuletzt:"
		rb.add_child(rl)
		for ip in recent:
			var b := Button.new()
			b.text = str(ip)
			b.pressed.connect(func() -> void:
				_ip.text = str(ip)
				_on_join())
			rb.add_child(b)
		_browse.add_child(rb)
	_browse.add_child(_button("Zurück", func() -> void: back_pressed.emit()))


func _my_info() -> Dictionary:
	Settings.options["mp_name"] = _name.text.strip_edges()
	Settings.options["mp_color"] = _color.selected
	Settings.save_settings()
	return {"name": _name.text, "color": _color.selected,
		"glider": str(Settings.get_opt("glider", "racer15")), "ballast": float(Settings.get_opt("ballast", 0.0))}


func _on_host() -> void:
	if Net.host(_my_info()):
		_send_settings()


func _on_join() -> void:
	if _ip.text.strip_edges() == "":
		set_status("Bitte ein Spiel aus der Liste wählen oder die IP-Adresse des Hosts eingeben.")
		return
	Settings.set_opt("mp_ip", _ip.text.strip_edges())
	var recent: Array = (Settings.get_opt("mp_recent", []) as Array).duplicate()
	recent.erase(_ip.text.strip_edges())
	recent.push_front(_ip.text.strip_edges())
	Settings.set_opt("mp_recent", recent.slice(0, 5))
	Net.join(_ip.text, _my_info())


# ------------------------------------------------------------------
# Lobby (verbunden)
# ------------------------------------------------------------------

func _build_room() -> void:
	_room = VBoxContainer.new()
	_room.add_theme_constant_override("separation", 8)
	add_child(_room)
	_addr = Label.new()
	_addr.modulate = Color(0.75, 0.85, 1.0)
	_addr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room.add_child(_addr)
	_players = Label.new()
	_players.custom_minimum_size = Vector2(0, 90)
	_room.add_child(_players)
	_room.add_child(HSeparator.new())
	_glider = OptionButton.new()
	for p in GliderParams.all_types():
		_glider.add_item(p.type_name)
		_glider.set_item_metadata(_glider.item_count - 1, p.id)
	_glider.item_selected.connect(func(_i: int) -> void: _send_info())
	_row(_room, "Mein Flugzeug", _glider)
	_seat = OptionButton.new()
	_seat.tooltip_text = "Im Doppelsitzer eines Mitspielers hinten mitfliegen; die Steuerung lässt sich mit Taste %s übergeben." % Settings.key_for("control")
	_seat.item_selected.connect(func(i: int) -> void:
		if not _updating:
			Net.set_my_info({"seat": int(_seat.get_item_metadata(i))}))
	_row(_room, "Sitzplatz", _seat)
	_ballast = OptionButton.new()
	_ballast.add_item("ohne Wasser")
	_ballast.add_item("halb")
	_ballast.add_item("voll (150 kg, Offene Klasse 190 kg)")
	_ballast.item_selected.connect(func(_i: int) -> void: _send_info())
	_row(_room, "Wasserballast", _ballast)
	_ready_box = CheckBox.new()
	_ready_box.text = "Bereit"
	_ready_box.toggled.connect(func(_on: bool) -> void: _send_info())
	_room.add_child(_ready_box)
	_room.add_child(HSeparator.new())

	_host_box = VBoxContainer.new()
	_host_box.add_theme_constant_override("separation", 6)
	_room.add_child(_host_box)
	_mode = OptionButton.new()
	for md in GameMenu.MODES:
		_mode.add_item(md[1])
	_mode.item_selected.connect(func(_i: int) -> void: _send_settings())
	_row(_host_box, "Modus", _mode)
	_task = OptionButton.new()
	_task.item_selected.connect(func(_i: int) -> void:
		_apply_weather_hint()
		_send_settings())
	_row(_host_box, "Aufgabe", _task)
	_weather = OptionButton.new()
	for k in Weather.PRESETS.keys():
		_weather.add_item(Weather.PRESETS[k].label)
		_weather.set_item_metadata(_weather.item_count - 1, k)
	_weather.item_selected.connect(func(_i: int) -> void:
		_send_settings(true))
	_row(_host_box, "Wetter", _weather)
	_npcs = SpinBox.new()
	_npcs.min_value = 0
	_npcs.max_value = 12
	_npcs.value = mini(int(Settings.get_opt("npc_count", 8)), 12)
	_npcs.value_changed.connect(func(_v: float) -> void: _send_settings())
	_row(_host_box, "KI-Flugzeuge", _npcs)
	_launch = OptionButton.new()
	for lt in GameMenu.LAUNCHES:
		_launch.add_item(lt[1])
	_launch.item_selected.connect(func(_i: int) -> void: _send_settings())
	_row(_host_box, "Start", _launch)
	_season = OptionButton.new()
	for sn in GameMenu.SEASONS:
		_season.add_item(sn)
	_season.select(clampi(int(Settings.get_opt("season", 1)), 0, 2))
	_season.item_selected.connect(func(_i: int) -> void: _send_settings())
	_row(_host_box, "Jahreszeit", _season)
	_time = OptionButton.new()
	for t in START_TIMES:
		_time.add_item("%02d:%02d Uhr" % [int(t), int(fmod(t, 1.0) * 60)])
	_time.select(1)
	_time.item_selected.connect(func(_i: int) -> void: _send_settings())
	_row(_host_box, "Startzeit", _time)
	_thermal_view = CheckBox.new()
	_thermal_view.text = "Thermikanzeige (Taste H) im freien Flug erlauben"
	_thermal_view.button_pressed = true
	_thermal_view.toggled.connect(func(_on: bool) -> void: _send_settings())
	_host_box.add_child(_thermal_view)
	_collide = CheckBox.new()
	_collide.text = "Zusammenstöße zwischen Flugzeugen"
	_collide.button_pressed = bool(Settings.get_opt("collisions", true))
	_collide.toggled.connect(func(_on: bool) -> void: _send_settings())
	_host_box.add_child(_collide)
	_host_box.add_child(_button("Neuer Wettertag (gleiche Lage, neu gewürfelt)", func() -> void: _send_settings(true)))

	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.modulate = Color(0.8, 0.85, 0.9)
	_room.add_child(_summary)
	_start = _button("Starten", func() -> void: start_pressed.emit())
	_room.add_child(_start)
	_room.add_child(_button("Mehrspieler verlassen", func() -> void:
		Net.leave()
		set_status("")
		refresh()))


func set_tasks(t: Array[Task]) -> void:
	tasks = t
	_task.clear()
	for tk in tasks:
		_task.add_item(tk.name)


func _apply_weather_hint() -> void:
	if _task.selected < 0 or _task.selected >= tasks.size():
		return
	var hint := tasks[_task.selected].weather_hint
	for i in _weather.item_count:
		if hint != "" and _weather.get_item_metadata(i) == hint:
			_weather.select(i)


func _send_info() -> void:
	if _updating:
		return
	var gid := str(_glider.get_item_metadata(_glider.selected))
	Settings.options["glider"] = gid
	Settings.options["ballast"] = float(_ballast.selected) * 0.5
	Net.set_my_info({"glider": gid, "ballast": float(_ballast.selected) * 0.5, "ready": _ready_box.button_pressed})


func _send_settings(new_day := false) -> void:
	if _updating or not Net.hosting:
		return
	var s := Net.settings.duplicate()
	if new_day or not s.has("day_seed"):
		s.day_seed = randi_range(1, 999999)
	s.course = bool(Settings.get_opt("day_course", true))
	s.mode = GameMenu.MODES[_mode.selected][0]
	s.task = maxi(_task.selected, 0)
	s.weather = str(_weather.get_item_metadata(_weather.selected))
	s.npcs = int(_npcs.value)
	s.start_time = START_TIMES[_time.selected]
	s.thermal_view = _thermal_view.button_pressed
	s.launch = GameMenu.LAUNCHES[maxi(_launch.selected, 0)][0]
	s.task_name = tasks[s.task].name if s.task < tasks.size() else ""
	s.collisions = _collide.button_pressed
	s.season = _season.selected
	s.time_scale = float(Settings.get_opt("time_scale", 2.0))
	Settings.options["weather"] = s.weather
	Settings.options["npc_count"] = s.npcs
	Net.set_settings(s)


func set_status(text: String) -> void:
	if _status:
		_status.text = text


# ------------------------------------------------------------------
# Anzeige
# ------------------------------------------------------------------

func refresh() -> void:
	if _browse == null:
		return
	_updating = true
	var connected := Net.active
	_browse.visible = not connected
	_room.visible = connected
	if connected:
		if Net.hosting:
			_addr.text = "Du bist Host. Adresse für die anderen: %s (Port %d)" % [", ".join(Net.local_ips()), Net.PORT]
		else:
			_addr.text = "Verbunden mit dem Spiel von %s" % _host_name()
		var lines: Array[String] = []
		var ids := Net.players.keys()
		ids.sort()
		for id in ids:
			var p: Dictionary = Net.players[id]
			var gp := GliderParams.by_id(str(p.glider))
			var mark := "Host" if id == 1 else ("bereit" if p.ready else "wartet")
			if int(p.get("seat", 0)) != 0 and Net.players.has(int(p.seat)):
				mark += ", hinten bei " + str(Net.players[int(p.seat)].name)
			lines.append("%s %s  (%s, %s)%s  [%s]" % ["▶" if id == Net.my_id() else "  ", p.name, Net.COLOR_NAMES[int(p.color)],
				gp.type_name, ", Wasser %d %%" % roundi(float(p.ballast) * 100.0) if float(p.ballast) > 0.0 else "", mark])
		_players.text = "Spieler (%d von %d):\n%s" % [Net.players.size(), Net.MAX_PLAYERS, "\n".join(lines)]
		var me := Net.my_info()
		# Sitzplatz: eigenes Flugzeug oder hinten in einem Doppelsitzer
		_seat.clear()
		_seat.add_item("Eigenes Flugzeug")
		_seat.set_item_metadata(0, 0)
		for pid in ids:
			var pp: Dictionary = Net.players[pid]
			if pid != Net.my_id() and GliderParams.by_id(str(pp.glider)).seats > 1 and int(pp.get("seat", 0)) == 0:
				_seat.add_item("Hinten im Doppelsitzer bei %s" % pp.name)
				_seat.set_item_metadata(_seat.item_count - 1, pid)
		for i in _seat.item_count:
			if int(_seat.get_item_metadata(i)) == int(me.get("seat", 0)):
				_seat.select(i)
		_glider.disabled = int(me.get("seat", 0)) != 0
		for i in _glider.item_count:
			if _glider.get_item_metadata(i) == str(me.get("glider", "racer15")):
				_glider.select(i)
		_ballast.select(roundi(float(me.get("ballast", 0.0)) * 2.0))
		_ready_box.visible = not Net.hosting
		_ready_box.set_pressed_no_signal(bool(me.get("ready", false)))
		_host_box.visible = Net.hosting
		_summary.text = _settings_text()
		_start.visible = Net.hosting
		var n_ready := 0
		for id in Net.players.keys():
			if bool(Net.players[id].ready):
				n_ready += 1
		_start.disabled = not Net.all_ready() or Net.in_game
		_start.text = "Starten" if Net.all_ready() else "Starten (%d von %d bereit)" % [n_ready, Net.players.size()]
		if Net.hosting and Net.settings.is_empty():
			_updating = false
			_init_host_controls()
			_send_settings(true)
			return
	_updating = false


func _init_host_controls() -> void:
	_updating = true
	for i in _weather.item_count:
		if _weather.get_item_metadata(i) == Settings.get_opt("weather", "normal"):
			_weather.select(i)
	for i in GameMenu.LAUNCHES.size():
		if GameMenu.LAUNCHES[i][0] == Settings.get_opt("launch", "tow"):
			_launch.select(i)
	_updating = false


func _host_name() -> String:
	return str(Net.players[1].name) if Net.players.has(1) else "…"


func _settings_text() -> String:
	var s := Net.settings
	if s.is_empty():
		return "Warte auf die Einstellungen des Hosts …"
	var wx: Dictionary = Weather.PRESETS.get(str(s.get("weather", "normal")), {})
	var t := "Modus: %s" % {"race": "Rennen", "gp": "Grand Prix", "free": "Freier Streckenflug"}.get(str(s.get("mode", "free")), "?")
	if s.get("mode", "free") != "free":
		t += ", Aufgabe: %s" % str(s.get("task_name", "?"))
	var st := float(s.get("start_time", 11.5))
	var lname := "?"
	for lt in GameMenu.LAUNCHES:
		if lt[0] == str(s.get("launch", "tow")):
			lname = lt[1]
	t += ", Start: %s" % lname
	t += "\nWetter: %s (Tag Nr. %d), Start %02d:%02d Uhr, %d KI-Flugzeuge" % [wx.get("label", "?"), int(s.get("day_seed", 0)) % 1000,
		int(st), int(fmod(st, 1.0) * 60), int(s.get("npcs", 0))]
	if not bool(s.get("thermal_view", true)):
		t += "\nThermikanzeige aus"
	if Net.hosting:
		t += "\nGestartet wird, sobald alle bereit sind."
	else:
		t += "\nDer Host startet, sobald alle bereit sind."
	return t


func _process(dt: float) -> void:
	if not is_visible_in_tree() or Net.active:
		return
	_refresh_t += dt
	if _refresh_t < 0.5:
		return
	_refresh_t = 0.0
	Net.start_discovery()
	var ips: Array[String] = []
	for ip in Net.found.keys():
		ips.append(ip)
	ips.sort()
	if ips == _game_ips and _games.item_count == ips.size():
		for i in ips.size():
			_games.set_item_text(i, _game_text(ips[i]))
		return
	_game_ips = ips
	_games.clear()
	for ip in ips:
		_games.add_item(_game_text(ip))


func _game_text(ip: String) -> String:
	var g: Dictionary = Net.found[ip]
	var st := "läuft schon" if g.state == "game" else "offen"
	var v := "" if g.version == Net.version else "  (andere Version!)"
	return "%s  (%s)  %d Spieler, %s%s" % [g.name, ip, g.players, st, v]
