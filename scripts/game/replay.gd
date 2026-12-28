class_name Replay
extends CanvasLayer
## Wiederholung des laufenden Flugs in 3D: Das Spiel steht, Doppelgänger fliegen die
## Aufzeichnung ab. Sonne, Wolken und Mitflieger stimmen mit der gezeigten Zeit überein.

const SPEEDS := [0.25, 0.5, 1.0, 2.0, 5.0, 15.0, 60.0]
const CLOUD_STEP := 60.0
const CLOUD_R := 40000.0

var main: Node
var active := false
var t := 0.0
var speed_i := 2
var running := true
# Aufzeichnung
var clock := 0.0
var tracks := {}                  ## Kennung -> FlightTrack
var _wx: Array = []               ## [[Zeit, Uhrzeit, Bärte (PackedFloat64Array wie im Spielstand)]]
var _wx_t := 0.0
# Wiedergabe
var _puppets := {}
var _keep := {}
var _wx_i := -1
var _bar: PanelContainer
var _slider: HSlider
var _info: Label
var _play: Button
var _speed: Label
var _cam_btn: Button
var _dragging := false


func setup(m: Node) -> void:
	main = m
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


# ---------------- Aufzeichnung ----------------

func reset() -> void:
	clock = 0.0
	tracks.clear()
	_wx.clear()
	_wx_t = 0.0


func record(dt: float) -> void:
	clock += dt
	for g: Glider in main.gliders:
		if g.left_game:
			continue
		var tr: FlightTrack = tracks.get(g.net_id)
		if tr == null:
			tr = FlightTrack.new(0.25 if g == main.player else 0.8)
			tracks[g.net_id] = tr
		tr.add(clock, g)
	_wx_t -= dt
	if _wx_t <= 0.0:
		_wx_t = CLOUD_STEP
		var near: Array[Thermal] = []
		var p: Vector3 = main.player.flight.position
		for th: Thermal in main.field.thermals:
			if th.makes_cloud() and th.source.distance_squared_to(Vector2(p.x, p.z)) < CLOUD_R * CLOUD_R:
				near.append(th)
		_wx.append([clock, main.weather.time_of_day, main.field.snapshot(near)])


func state() -> Dictionary:
	var d := {}
	for k in tracks:
		d[k] = (tracks[k] as FlightTrack).pack()
	var raw := var_to_bytes(_wx)
	return {"clock": clock, "tracks": d, "wx_n": raw.size(), "wx": raw.compress(FileAccess.COMPRESSION_ZSTD)}


func set_state(d: Dictionary) -> void:
	reset()
	clock = float(d.get("clock", 0.0))
	var tr: Dictionary = d.get("tracks", {})
	for k in tr:
		tracks[k] = FlightTrack.unpack(tr[k])
	if int(d.get("wx_n", 0)) > 0:
		var v: Variant = bytes_to_var((d.wx as PackedByteArray).decompress(int(d.wx_n), FileAccess.COMPRESSION_ZSTD))
		_wx = v if v is Array else []


func can_play() -> bool:
	return main.player != null and tracks.has(main.player.net_id) and (tracks[main.player.net_id] as FlightTrack).size() > 20


# ---------------- Bedienung ----------------

func _build() -> void:
	_bar = PanelContainer.new()
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_left = 40
	_bar.offset_right = -40
	_bar.offset_top = -118
	_bar.offset_bottom = -16
	add_child(_bar)
	var vb := VBoxContainer.new()
	_bar.add_child(vb)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 18)
	vb.add_child(_info)
	_slider = HSlider.new()
	_slider.step = 0.1
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.drag_started.connect(func() -> void: _dragging = true)
	_slider.drag_ended.connect(func(_c: bool) -> void: _dragging = false)
	_slider.value_changed.connect(func(v: float) -> void:
		if absf(v - t) > 0.15:
			t = v)
	vb.add_child(_slider)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	vb.add_child(hb)
	_button(hb, "-30 s", func() -> void: t -= 30.0)
	_play = _button(hb, "Pause", func() -> void: running = not running)
	_button(hb, "+30 s", func() -> void: t += 30.0)
	_button(hb, "langsamer", func() -> void: speed_i = maxi(speed_i - 1, 0))
	_speed = Label.new()
	_speed.custom_minimum_size = Vector2(70, 0)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(_speed)
	_button(hb, "schneller", func() -> void: speed_i = mini(speed_i + 1, SPEEDS.size() - 1))
	_button(hb, "nächster Bart", next_climb)
	_cam_btn = _button(hb, "Kamera", next_camera)
	var hint := Label.new()
	hint.text = "Leertaste Pause, Pfeile springen und Tempo, C Kamera, Maus ziehen und Rad: Blick"
	hint.modulate = Color(0.7, 0.75, 0.8)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.clip_text = true
	hb.add_child(hint)
	_button(hb, "Beenden (Esc)", stop)


func _button(to: Control, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	to.add_child(b)
	return b


func next_climb() -> void:
	for c: Vector4 in main.player.recorder.climbs:
		# in climbs steht die Zeit am Ende des Kreisens, auf der Uhr des Flugschreibers
		var at: float = c.w - main.player.recorder._t + clock - 45.0
		if at > t + 20.0:
			t = at
			return
	main.hud.message("Kein weiterer Bart", 1.5)


func next_camera() -> void:
	main.camera.cycle_mode()


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if not event.pressed:
			return
		match event.keycode:
			KEY_ESCAPE: stop()
			KEY_SPACE: running = not running
			KEY_LEFT: t -= 10.0
			KEY_RIGHT: t += 10.0
			KEY_UP: speed_i = mini(speed_i + 1, SPEEDS.size() - 1)
			KEY_DOWN: speed_i = maxi(speed_i - 1, 0)
			KEY_C: next_camera()


func _unhandled_input(event: InputEvent) -> void:
	if active and event is InputEventMouse:
		main.camera.handle_event(event)
		get_viewport().set_input_as_handled()


# ---------------- Wiedergabe ----------------

func start(at := -1.0) -> bool:
	if active or not can_play():
		return false
	active = true
	visible = true
	running = true
	speed_i = 2
	_wx_i = -1
	_keep = {"playing": main.playing, "menu": main.menu.visible, "paused": get_tree().paused, "tod": main.weather.time_of_day,
		"thermals": main.field.thermals, "mode": main.camera.mode, "target": main.camera.target, "help": main.clouds.show_help,
		"warp": Engine.time_scale}
	get_tree().paused = true
	Engine.time_scale = 1.0
	main.playing = false
	main.menu.visible = false
	main.clouds.show_help = false
	for g: Glider in main.gliders:
		g.visible = false
		var tr: FlightTrack = tracks.get(g.net_id)
		if tr == null or tr.size() < 2:
			continue
		var p := Glider.new()
		p.setup_puppet(g.flight.params, g.flight.ground_sampler, g.pilot_name, g.accent)
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		p.show_label(g != main.player)
		add_child(p)
		_puppets[g.net_id] = p
	var own: FlightTrack = tracks[main.player.net_id]
	t = at if at >= 0.0 else own.t0()
	main.extras.radio.hush()
	_slider.min_value = own.t0()
	_slider.max_value = own.t1()
	main.camera.mode = CameraRig.Mode.CHASE
	main.camera.set_target(_puppets[main.player.net_id])
	_show(0.0)
	return true


func stop() -> void:
	if not active:
		return
	active = false
	visible = false
	for p in _puppets.values():
		(p as Glider).queue_free()
	_puppets.clear()
	for g: Glider in main.gliders:
		g.visible = not g.left_game
	main.weather.time_of_day = _keep.tod
	main.field.thermals = _keep.thermals
	main.field._rebuild_shadows()
	main.clouds.show_help = _keep.help
	main.camera.mode = _keep.mode
	main.camera.set_target(_keep.target if is_instance_valid(_keep.target) else main.player)
	main.playing = _keep.playing
	Engine.time_scale = _keep.warp
	get_tree().paused = true
	main.menu.show_menu(main.playing)
	main.world.update_forest(main.player.flight.position, true)


func _process(dt: float) -> void:
	if not active:
		return
	if running and not _dragging:
		t += dt * float(SPEEDS[speed_i])
	_show(dt)


func _show(dt: float) -> void:
	var own: FlightTrack = tracks[main.player.net_id]
	t = clampf(t, own.t0(), own.t1())
	for k in _puppets:
		var p: Glider = _puppets[k]
		p.visible = (tracks[k] as FlightTrack).apply(t, p, dt)
		if p.visible:
			p._sync()
	_weather()
	_slider.set_value_no_signal(t)
	_play.text = "Pause" if running else "Weiter"
	var sp: float = SPEEDS[speed_i]
	_speed.text = ("%d x" % int(sp)) if sp >= 1.0 else ("%.2f x" % sp).replace(".", ",")
	_cam_btn.text = "Kamera: " + main.camera.mode_name()
	var f: FlightModel = (_puppets[main.player.net_id] as Glider).flight
	_info.text = "Wiederholung  %s von %s     %s Uhr     %d m MSL, %d m über Grund     %d km/h     %+.1f m/s" % [
		RaceManager.fmt_time(t - own.t0()), RaceManager.fmt_time(own.t1() - own.t0()), main.weather.time_string(),
		roundi(f.position.y), roundi(maxf(f.agl, 0.0)), roundi(f.ias * 3.6), f.te_vario]


## Wolken und Sonnenstand der gezeigten Zeit
func _weather() -> void:
	if _wx.is_empty():
		return
	var i := clampi(int(_wx.bsearch_custom(t, func(a: Variant, b: Variant) -> bool:
		return (float(a[0]) if a is Array else float(a)) < (float(b[0]) if b is Array else float(b)))) - 1, 0, _wx.size() - 1)
	var w: Array = _wx[i]
	var scale: float = main.weather.time_scale
	main.weather.time_of_day = float(w[1]) + maxf(t - float(w[0]), 0.0) * scale / 3600.0
	if i != _wx_i:
		# eigene Kopien: die Bärte des angehaltenen Flugs bleiben, wie sie sind
		var known: Array[Thermal] = []
		if _wx_i >= 0:
			known = main.field.thermals
		_wx_i = i
		main.field.thermals = main.field.from_snapshot(w[2], known)
		for th: Thermal in main.field.thermals:
			th.set_meta("s", [th.source, th.age, th.shower_age])
		main.field._rebuild_shadows()
	var d := maxf(t - float(w[0]), 0.0)
	for th: Thermal in main.field.thermals:
		var s: Array = th.get_meta("s")
		th.source = (s[0] as Vector2) + main.field.drift_velocity(s[0]) * d
		th.age = float(s[1]) + d
		th.shower_age = float(s[2]) + d if float(s[2]) >= 0.0 else -1.0
