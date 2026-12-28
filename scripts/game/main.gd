extends Node3D
## Spielablauf: baut die Welt, verwaltet Flugzeuge, Modi, Eingaben und UI.
## Physik (Flugmodell, Thermik) ist in eigenen Klassen und läuft hier nur zusammen.

const NPC_ROSTER := [
	["Anna", "conservative", Color(0.2, 0.45, 0.95)],
	["Bernd", "expert", Color(0.15, 0.7, 0.3)],
	["Chris", "aggressive", Color(1.0, 0.55, 0.1)],
	["Dana", "beginner", Color(0.65, 0.35, 0.85)],
	["Emil", "expert", Color(0.1, 0.65, 0.65)],
	["Frieda", "aggressive", Color(0.95, 0.85, 0.15)],
	["Gustav", "conservative", Color(0.55, 0.38, 0.2)],
	["Hanna", "beginner", Color(1.0, 0.5, 0.7)],
	["Ilse", "expert", Color(0.3, 0.85, 0.95)],
	["Jonas", "aggressive", Color(0.6, 0.9, 0.2)],
	["Klara", "conservative", Color(0.2, 0.25, 0.55)],
	["Lukas", "beginner", Color(0.6, 0.6, 0.6)],
]

var terrain: Terrain
var weather: Weather
var field: ThermalField
var world: WorldBuilder
var sky: Sky3D
var clouds: CloudLayer
var camera: CameraRig
var hud: HUD
var map_small: MapView
var lx: LxNav                    ## Streckenflugrechner, enthält die kleine Karte
var map_big: MapView
var menu: GameMenu
var audio: VarioAudio
var fx: FxAudio
var _fx_launch_active := false
var race := RaceManager.new()
var tasks: Array[Task] = []
var player: Glider
var gliders: Array[Glider] = []
var cfg := {}
var playing := false

var _ui: CanvasLayer
var _loading: Label
var _track: MeshInstance3D
var _track_mesh: ImmediateMesh
var _show_track := true
var _labels_on := true
var _warp := 1
var _sky_t := 0.0
var _goal_t := 0.0
var _track_t := 0.0
var _player_start := Transform3D()
var _cam_free_idx := 0
var _day_scored := false
var _rng := RandomNumberGenerator.new()
var net_game: NetGame = null
var launcher: LaunchManager
var lesson: Lesson = null
# Doppelsitzer im Mehrspieler
var crew_role := ""                 ## "", "pilot" (rechnet das Flugzeug), "passenger" (hinten)
var crew_partner := 0               ## Peer des anderen Sitzes
var crew_ctrl := 0                  ## Peer, der gerade steuert
var _crew_send_t := 0.0
var _crew_in_t := 0.0
var _crew_fake := PackedFloat32Array()   ## nur für Tests: statt der Tasten
const CREW_ACTIONS := ["flap_neg", "flap_pos", "trim_set", "mc_up", "mc_down", "brake_out", "gear", "release", "ballast_dump", "mouse_stick"]
var _lesson_done := false
var _flarm_t := 0.0
var _flarm_beep_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().title = "Thermik"
	_ui = CanvasLayer.new()
	add_child(_ui)
	_loading = Label.new()
	_loading.text = "Welt wird erzeugt …"
	_loading.add_theme_font_size_override("font_size", 30)
	_loading.set_anchors_preset(Control.PRESET_CENTER)
	_ui.add_child(_loading)
	await get_tree().process_frame
	await get_tree().process_frame
	_build_world()


## Flugzeug für KI-Pilot i: im Rennen vor allem der Typ des Spielers, im freien Flug bunt gemischt
func _npc_type(i: int, own: GliderParams, mixed: bool) -> GliderParams:
	if mixed:
		return GliderParams.by_id(["racer15", "club", "ask13", "open25", "ka8", "motor18", "trainer2"][i % 7])
	return own if i % 3 != 2 else GliderParams.by_id("racer15" if own.id in ["club", "motor18", "open25"] else "club")


func _build_world() -> void:
	var t0 := Time.get_ticks_msec()
	_rng.randomize()
	terrain = Terrain.new()
	terrain.generate(int(Settings.get_opt("world_seed", 4)), Terrain.DEFAULT_RES)
	weather = Weather.new()
	weather.apply_preset(str(Settings.get_opt("weather", "normal")))
	field = ThermalField.new(terrain, weather, 11)

	var game := Node3D.new()
	game.name = "Game"
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	world = WorldBuilder.new()
	game.add_child(world)
	world.build(terrain)
	sky = Sky3D.new()
	add_child(sky)
	sky.build(weather)
	clouds = CloudLayer.new()
	game.add_child(clouds)
	clouds.build(field)
	_track_mesh = ImmediateMesh.new()
	_track = MeshInstance3D.new()
	_track.mesh = _track_mesh
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.0, 0.25, 0.1, 0.8)
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_track.material_override = tm
	_track.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(_track)
	launcher = LaunchManager.new()
	launcher.name = "Launcher"
	game.add_child(launcher)
	launcher.message.connect(_on_launch_message)
	_setup_sport()

	camera = CameraRig.new()
	camera.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(camera)
	camera.terrain = terrain
	audio = VarioAudio.new()
	audio.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(audio)
	fx = FxAudio.new()
	add_child(fx)

	tasks = Task.build_tasks(terrain)

	hud = HUD.new()
	_ui.add_child(hud)
	hud.weather = weather
	hud.camera = camera
	map_small = MapView.new()
	map_small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_small.setup(terrain)
	map_small.weather = weather
	map_small.field = field
	lx = LxNav.new()
	lx.setup(map_small)
	_ui.add_child(lx)
	lx.say.connect(func(t: String) -> void: hud.message(t, 2.5))
	lx.ask_clearance.connect(func(a: Dictionary) -> void: extras.radio._request(a))
	lx.beep.connect(func(seq: Array) -> void: audio.cue(seq))
	hud.lx = lx
	cockpit = CockpitPanel.new()
	cockpit.hud = hud
	cockpit.lx = lx
	cockpit.home = _ui
	add_child(cockpit)
	map_big = MapView.new()
	map_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_big.setup(terrain)
	map_big.weather = weather
	map_big.field = field
	map_big.big = true
	map_big.visible = false
	_ui.add_child(map_big)
	map_big.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	map_big.offset_left = -430
	map_big.offset_right = 430
	map_big.offset_top = -430
	map_big.offset_bottom = 430

	menu = GameMenu.new()
	menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_ui.add_child(menu)
	menu.editor_terrain = terrain
	menu.start_requested.connect(start_game)
	menu.tasks_changed.connect(_reload_custom_tasks)
	menu.analysis_provider = func() -> Array: return [gliders, player, extras.replay.tracks.get(player.net_id)]
	menu.replay_requested.connect(func(t: float) -> void:
		if is_mp():
			hud.message("Wiederholung geht erst nach dem Mehrspieler", 3.0)
		elif not extras.replay.start(t):
			hud.message("Noch nichts aufgezeichnet", 2.0))
	menu.resume_requested.connect(_resume)
	menu.reset_requested.connect(func() -> void:
		_resume()
		_reset_player())
	menu.reset_state = reset_label
	menu.reset_first = func() -> bool: return player.flight.crashed or gate_run.done or _lesson_done
	menu.landed = func() -> bool: return player.flight.on_ground and player.flight.stopped and player.recorder.distance > 3000.0
	menu.quit_requested.connect(func() -> void: get_tree().quit())
	menu.mp_start_requested.connect(start_mp_host)
	menu.lesson_requested.connect(start_lesson)
	menu.mp_lobby_requested.connect(mp_back_to_lobby)
	menu.mp_leave_requested.connect(mp_leave)
	menu.save_blocker = save_blocker
	menu.save_requested.connect(func(slot: String, title: String) -> void:
		var why := save_blocker()
		if why != "":
			hud.message(why, 3.0)
		elif save_game(slot, title) == "":
			hud.message("Speichern fehlgeschlagen", 3.0))
	menu.load_requested.connect(func(slot: String) -> void: load_game(slot))
	Net.start_received.connect(_on_mp_start_received)
	Net.session_ended.connect(_on_session_ended)
	Net.world_hash = _world_hash()   # nur eingebaute Aufgaben (eigene sind je Rechner verschieden)
	_reload_custom_tasks("")
	apply_graphics()
	menu.graphics_changed.connect(apply_graphics)
	get_window().size_changed.connect(_apply_render_scale)

	_loading.queue_free()
	print("Welt erzeugt in %d ms" % (Time.get_ticks_msec() - t0))
	_start_background()
	menu.show_menu(false)
	_auto_test()


var _builtin_tasks: Array[Task] = []


## Eingebaute plus eigene Aufgaben (Aufgabeneditor) in die Auswahl übernehmen
func _reload_custom_tasks(select_name: String) -> void:
	if _builtin_tasks.is_empty():
		_builtin_tasks = tasks.duplicate()
	var all: Array[Task] = _builtin_tasks.duplicate()
	for d in CustomTasks.load_all():
		var tk := Task.from_def(terrain, d)
		if tk:
			all.append(tk)
	tasks = all
	menu.set_tasks(tasks)
	if select_name != "":
		menu.select_task_named(select_name)


## Hintergrundbild für das Menü: Flug über dem Heimatplatz
func _start_background() -> void:
	start_game({"mode": "free", "task": 0, "weather": weather.preset, "glider": Settings.get_opt("glider", "racer15"),
		"npcs": int(Settings.get_opt("npc_count", 8)), "start_time": 11.5}, true)
	get_tree().paused = true
	camera.mode = CameraRig.Mode.FREE


## Prüfsumme von Gelände und Aufgaben: Mitspieler mit abweichender Welt werden gewarnt
func _world_hash() -> int:
	var h := 0
	for i in 16:
		for j in 16:
			var x := -Terrain.HALF + (float(i) + 0.5) * Terrain.SIZE / 16.0
			var z := -Terrain.HALF + (float(j) + 0.5) * Terrain.SIZE / 16.0
			h = hash([h, roundi(terrain.height_at(x, z) / 20.0)])
	for t in tasks:
		for pt in t.points:
			h = hash([h, roundi(pt.pos.x / 100.0), roundi(pt.pos.y / 100.0)])
	return h


## Grafikstufe und Sichtweite anwenden (Menü: Einstellungen)
const GFX := [
	# Name, Kantenglättung, Auflösung (3D), Schatten (Atlas, 0 = aus), Gelände fein bis, Bäume bis, Wolkenballen
	["Niedrig", Viewport.MSAA_DISABLED, 0.7, 0, 7000.0, 3500.0, 1500],
	["Mittel", Viewport.MSAA_2X, 0.85, 2048, 10000.0, 5500.0, 2800],
	["Hoch", Viewport.MSAA_2X, 1.0, 4096, 13000.0, 7000.0, 4200],
	["Sehr hoch", Viewport.MSAA_4X, 1.0, 4096, 17000.0, 9500.0, 6000],
]


func apply_graphics() -> void:
	var q: Array = GFX[clampi(int(Settings.get_opt("gfx_quality", 2)), 0, GFX.size() - 1)]
	var view := clampf(float(Settings.get_opt("view_km", 40.0)), 10.0, 60.0) * 1000.0
	var look := clampi(int(Settings.get_opt("gfx_look", 1)), 0, 1)
	var vp := get_viewport()
	vp.msaa_3d = q[1]
	_apply_render_scale()
	# Menü und Anzeigen wachsen mit dem Fenster (Grundgröße 1600 x 900), dazu der eigene Faktor
	get_window().content_scale_factor = clampf(float(Settings.get_opt("ui_scale", 1.0)), 0.6, 2.0)
	if sky and sky.sun:
		sky.sun.shadow_enabled = int(q[3]) > 0
		if int(q[3]) > 0:
			RenderingServer.directional_shadow_atlas_set_size(int(q[3]), true)
		sky.set_look(look, view, int(q[3]))
	if camera and camera.cam:
		camera.cam.far = view + 5000.0
	world.set_view(minf(float(q[4]), view), view, float(q[5]))
	world.set_look(look, int(q[3]) > 0)
	clouds.set_look(look)
	world.labels.density = clampi(int(Settings.get_opt("place_names", 1)), 0, 2)
	world.grass_on = int(Settings.get_opt("gfx_quality", 2)) >= 1
	clouds.puff_cap = int(q[6])
	clouds.view_r = minf(view, 60000.0)
	Engine.max_fps = int(Settings.get_opt("fps_limit", 0))


## Bildpunkte, die je Qualitätsstufe in 3D höchstens gerechnet werden (Millionen). Ein großes
## Fenster (besonders auf Retina-Bildschirmen) hat sonst ein Vielfaches davon und ruckelt;
## FSR rechnet dann kleiner und skaliert sauber hoch.
const RENDER_BUDGET := [1.0, 1.6, 2.4, 3.7]

func _apply_render_scale() -> void:
	var qi := clampi(int(Settings.get_opt("gfx_quality", 2)), 0, GFX.size() - 1)
	var sc := float(GFX[qi][2])
	var px := get_window().size
	var mp := float(px.x) * float(px.y) / 1.0e6
	if bool(Settings.get_opt("render_auto", true)) and mp > 0.1:
		sc = minf(sc, sqrt(float(RENDER_BUDGET[qi]) / mp))
	sc = clampf(sc, 0.4, 1.0)
	var vp := get_viewport()
	if absf(vp.scaling_3d_scale - sc) < 0.01:
		return
	vp.scaling_3d_scale = sc
	print("3D-Auflösung: Fenster %d x %d, Faktor %.2f" % [px.x, px.y, sc])
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if sc < 0.99 and RenderingServer.get_current_rendering_method() != "gl_compatibility" else Viewport.SCALING_3D_MODE_BILINEAR


func is_mp() -> bool:
	return net_game != null and net_game._running and Net.active


# ------------------------------------------------------------------
# Spielstart
# ------------------------------------------------------------------

func start_game(c: Dictionary, background := false) -> void:
	cfg = c
	if not c.get("lesson", false):
		lesson = null
		hud.lesson = null
	var mp: Dictionary = c.get("mp", {})
	var multi := not mp.is_empty()
	var launch_kind := str(c.get("launch", "air"))
	if launch_kind == "air" or background:
		launch_kind = ""
	var self_launch := launch_kind == "self"
	if self_launch:
		launch_kind = "tow"            # wer keinen Motor hat, wird geschleppt
	launcher.clear()
	extras.leave()
	if net_game and not multi:
		net_game.stop()
	for g in gliders:
		g.queue_free()
	gliders.clear()
	Engine.time_scale = 1.0
	_warp = 1
	weather.course = bool(c.get("course", false))
	weather.apply_preset(str(c.weather))
	weather.vary(int(c.get("day_seed", 0)))
	weather.time_of_day = float(c.start_time)
	# Jahreszeit: Feldfarben im Gelände-Shader, Thermikstärke (Herbst: tiefere Sonne)
	var season := int(c.get("season", Settings.get_opt("season", 1))) if not background else 1
	world.set_season(season)
	weather.thermal_strength *= [0.92, 1.0, 0.72][clampi(season, 0, 2)]
	weather.time_scale = float(c.get("time_scale", Settings.get_opt("time_scale", 2.0)))
	# Sportflug: festes Wetter und fester Start, damit Bestwerte vergleichbar sind
	gate_run.clear()
	low_pass.reset()
	var sport := str(c.get("sport", ""))
	if sport != "":
		terrain.home = 0
		gate_run.build(sport, terrain, terrain.home_field())
		var sc: Dictionary = GateRun.COURSES[sport]
		weather.apply_preset(str(sc.weather))
		weather.time_of_day = 14.0
		if gate_run.wind_from >= 0.0:
			weather.wind_from_deg = gate_run.wind_from
		if (sc.wind as Array).size() == 2:
			weather.wind_from_deg = float(sc.wind[0])
			weather.wind_speed = float(sc.wind[1])
		launch_kind = ""
		self_launch = false
	field.net_client = multi and not Net.hosting
	field.populate()
	var params := GliderParams.by_id(str(c.glider))
	var game := get_node("Game")
	var task: Task = null
	if c.mode != "free" and c.has("task_def") and not (c.task_def as Dictionary).is_empty():
		task = Task.from_def(terrain, c.task_def)   # eigene Aufgabe (auch vom Host übertragen)
	elif c.mode != "free" and tasks.size() > 0:
		task = tasks[clampi(int(c.task), 0, tasks.size() - 1)]
		if task.wind_from >= 0.0:
			# Hangflugstrecke: Wind steht quer auf der Kante
			weather.wind_from_deg = task.wind_from

	# Spieler (im Mehrspieler: alle Menschen, das eigene Flugzeug wird gesteuert)
	var owners := {}
	var slots: Array = mp.get("slots", [{"peer": 0, "name": "Du", "color": -1, "glider": str(c.glider), "ballast": float(c.get("ballast", 0.0))}])
	player = null
	for s in slots:
		var pid := int(s.peer)
		var g := Glider.new()
		g.name = "Player" if pid == 0 else "P_%d" % pid
		game.add_child(g)
		var col: Color = Color(0.9, 0.1, 0.1) if int(s.color) < 0 else Net.COLORS[int(s.color) % Net.COLORS.size()]
		if c.get("player_ai", false) and (pid == 0 or pid == Net.my_id()):
			# Gesamtsimulation: das eigene Flugzeug fliegt eine KI
			g.setup(GliderParams.by_id(str(s.glider)), field, terrain, false, str(s.name), col, AIPilot.personality("expert"), 4242)
		else:
			g.setup(GliderParams.by_id(str(s.glider)), field, terrain, true, str(s.name), col)
		g.net_id = "p%d" % pid
		owners[g.net_id] = pid
		g.crashed.connect(_on_crash)
		g.landed.connect(_on_landed)
		g.flight.params.set_ballast(g.flight.params.ballast_max * float(s.ballast))
		g.flight.dumping = false
		if (pid == 0 or pid == Net.my_id()) and g.player == null:
			player = g
		elif pid == 0 or pid == Net.my_id():
			player = g
			g.player.rudder_assist = Settings.get_opt("rudder_assist", true)
			g.player.pitch_assist = Settings.get_opt("pitch_assist", true)
			g.player.flare_assist = Settings.get_opt("flare_assist", true)
			g.player.invert_pitch = Settings.get_opt("invert_pitch", false)
			g.player.mouse_sensitivity = Settings.get_opt("mouse_sensitivity", 1.0)
			g.player.sticky = Settings.get_opt("sticky_stick", false)
			g.player.assist_strength = float(Settings.get_opt("rudder_assist_strength", 1.0))
			g.player.joy = Settings.get_opt("joy", {})
			g.player.mc = clampf(roundf(weather.thermal_strength * 0.4 * 2.0) / 2.0, 0.5, 3.0)
		else:
			g.make_remote()
		gliders.append(g)
	# Doppelsitzer: wer hinten sitzt, hat kein eigenes Flugzeug, sondern fliegt beim Piloten mit
	crew_role = ""
	crew_partner = 0
	var crew: Dictionary = mp.get("crew", {})
	for pass_id in crew.keys():
		var pil := int(crew[pass_id])
		if int(pass_id) == Net.my_id():
			crew_role = "passenger"
			crew_partner = pil
			for g in gliders:
				if g.net_id == "p%d" % pil:
					player = g
		elif pil == Net.my_id():
			crew_role = "pilot"
			crew_partner = int(pass_id)
	crew_ctrl = crew_partner if crew_role == "passenger" else Net.my_id()
	camera.seat_back = 1.0 if crew_role == "passenger" else 0.0
	# eigenes Flugzeug zuerst, damit Startplatz und Anzeigen wie im Einzelspiel bleiben
	gliders.erase(player)
	gliders.push_front(player)

	# KI
	var n := int(c.npcs) if sport == "" else 0
	for i in n:
		var r: Array = NPC_ROSTER[i % NPC_ROSTER.size()]
		var g := Glider.new()
		g.name = "NPC_%d" % i
		game.add_child(g)
		var pers := AIPilot.personality(r[1])
		g.setup(_npc_type(i, params, str(c.mode) == "free"),
			field, terrain, false, "%s (%s)" % [r[0], pers.label], r[2], pers, 1000 + i * 77)
		g.crashed.connect(_on_crash)
		g.landed.connect(_on_landed)
		g.net_id = "n%d" % i
		owners[g.net_id] = 1
		if multi and not Net.hosting:
			g.make_remote()   # die KI rechnet der Host
		gliders.append(g)
	for g in gliders:
		if g.ai:
			g.ai.others = gliders
			# KI tankt an kräftigen Tagen, Vorsichtige halb, Anfänger nie
			var frac := 0.0
			if weather.thermal_strength >= 3.0 and g.ai.pers.kind != "beginner":
				frac = 0.5 if g.ai.pers.kind == "conservative" else 1.0
			g.flight.params.set_ballast(g.flight.params.ballast_max * frac)

	# Startpositionen (Hangaufgaben starten an einem Platz an der Kante, sonst EDLY)
	terrain.home = task.home_index(terrain) if task else 0
	var home: Dictionary = terrain.home_field()
	var hp := Vector2(home.pos.x, home.pos.z)
	var wind := weather.wind_2d(500.0)
	if task:
		var d := task.leg_dir(0)
		var area := task.start_area()
		field.seed_area(area, 4, 2500.0)
		var perp := Vector2(-d.y, d.x)
		for i in gliders.size():
			var g := gliders[i]
			if launch_kind != "":
				# Start am Boden: Aufstellung macht die Startleitung
				if g.ai:
					g.ai.prestart = true
					g.ai.set_goal(area)
					g.ai.ridge_line = task.ridge_line
				continue
			var off := task.start_offset(i, gliders.size(), _rng.randf())
			var p2 := area + off
			var gh := terrain.height_at(p2.x, p2.y)
			# an der Hangkante (über 1000 m) nur wenig darüber, sonst liegt man schon in der Basis
			var above := 500.0 if task.ridge_line.size() > 1 else 950.0
			var alt: float = maxf(gh, home.pos.y) + above + (_rng.randf_range(-100.0, 100.0) if g != player else 0.0)
			var hdg := atan2(d.x, -d.y) + _rng.randf_range(-0.6, 0.6)
			g.place(Vector3(p2.x, alt, p2.y), hdg, 100.0 / 3.6)
			if g.ai:
				g.ai.prestart = true
				g.ai.set_goal(area)
				g.ai.ridge_line = task.ridge_line
		race.setup(task, gliders, terrain, weather)
		race.gp = c.mode == "gp"
		if not race.message.is_connected(_on_race_message):
			race.message.connect(_on_race_message)
		if not race.finished.is_connected(_on_finished):
			race.finished.connect(_on_finished)
	else:
		race.active = false
		race.task = null
		# nach dem Ausklinken über dem Heimatflugplatz, gegen den Wind
		var into := (-wind).normalized() if wind.length() > 0.5 else Vector2(0, -1)
		for i in gliders.size():
			var g := gliders[i]
			if launch_kind != "":
				if g.ai:
					_new_free_goal(g)
				continue
			var ang := TAU * float(i) / maxf(gliders.size(), 1.0)
			var p2 := hp + into * 800.0 + (Vector2(cos(ang), sin(ang)) * 1800.0 if g != player else Vector2.ZERO)
			var alt: float = home.pos.y + (650.0 if g == player else _rng.randf_range(600.0, 900.0))
			var hdg := atan2(into.x, -into.y) if g == player else ang + PI * 0.5
			g.place(Vector3(p2.x, alt, p2.y), hdg, 95.0 / 3.6)
			if g.ai:
				_new_free_goal(g)
		field.seed_area(hp + into * 1500.0, 2, 2000.0)
		if field.wave != null and launch_kind == "":
			_tow_into_wave(hp)
	if launch_kind != "":
		# Start am Boden: Windenstart oder F-Schlepp vom Heimatplatz
		var into2 := (-wind).normalized() if wind.length() > 0.5 else Vector2(0, -1)
		var tgt := task.start_area() if task else hp + into2 * 1500.0
		var rel_agl := clampf(weather.cloud_base - float(home.pos.y) - 250.0, 350.0, 600.0)
		var order: Array = _launch_order()
		var own: Array = []
		if self_launch:
			own = order.filter(func(x: Glider) -> bool: return x.flight.params.motor and x.ai == null and not x.net_id.begins_with("n"))
			order = order.filter(func(x: Glider) -> bool: return not own.has(x))
		launcher.setup(launch_kind, order, terrain, weather, home, tgt, rel_agl, bool(Settings.get_opt("launch_assist", true)))
		launcher.release_key = Settings.key_for("release")
		for i in own.size():
			_park_self_launch(own[i], i)
		field.seed_area(hp + into2 * 900.0, 2, 1500.0)   # Hausbart in Platznähe
		if task:
			race.setup(task, gliders, terrain, weather)
			race.gp = c.mode == "gp"
			race.relight = true
			race.gate_delay = launcher.estimated_end() + 120.0
	# Mehrspieler-Client: Startplätze wie beim Host
	if multi and not Net.hosting and c.has("places") and launch_kind == "":
		var places: Dictionary = c.places
		for g in gliders:
			if places.has(g.net_id):
				var pl: Array = places[g.net_id]
				g.place(pl[0], float(pl[1]), float(pl[2]))
				if g.progress.has("prev"):
					g.progress.prev = Vector2(g.flight.position.x, g.flight.position.z)
	if sport != "":
		player.place(gate_run.start_pos, atan2(gate_run.start_dir.x, -gate_run.start_dir.y), gate_run.start_ias)
	_player_start = Transform3D(player.flight.basis, player.flight.position)
	_day_scored = false
	world.update_forest(player.flight.position, true)
	if multi:
		if net_game == null:
			net_game = NetGame.new()
			net_game.name = "NetGame"
			net_game.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(net_game)
		# Reihenfolge der Flugzeuge muss überall gleich sein (Nummer im Zustandspaket):
		# nach Netz-ID sortiert für das Netz, die lokale Liste behält das eigene vorn
		var order := gliders.duplicate()
		order.sort_custom(func(a: Glider, b: Glider) -> bool: return a.net_id < b.net_id)
		var ord: Array[Glider] = []
		for g in order:
			ord.append(g)
		net_game.begin(self, ord, owners)

	hud.player = player
	hud.launcher = launcher
	if not player.flight.touched_down.is_connected(_on_touchdown_fx):
		player.flight.touched_down.connect(_on_touchdown_fx)
	hud.race = race if task else null
	hud.polar = Polar.new(player.flight.params)
	hud.terrain = terrain
	hud.home = terrain.home_field()
	hud.fc.reset()
	hud.nav.setup(terrain, weather)
	hud.gate_run = gate_run if sport != "" else null
	bladder.restart()
	_last_touch = -100.0
	extras.begin()
	hud.extras = extras
	hud.bladder = bladder
	hud.bladder_shown = bladder_on
	hud.comp.finish()
	hud.comp.reset()
	_reset_airspace(task)
	hud._feed(player.flight)
	lx.bind(hud.comp, player, gliders, task != null or sport != "")
	map_big.comp = hud.comp
	map_small.nav = hud.nav
	map_big.nav = hud.nav
	map_small.gates = gate_run.gates
	map_big.gates = gate_run.gates
	map_big.pan = Vector2.ZERO
	map_small.player = player
	map_small.gliders = gliders
	map_small.task = task
	map_small.race = race if task else null
	map_big.player = player
	map_big.gliders = gliders
	map_big.task = task
	map_big.race = map_small.race
	camera.set_target(player)
	if not background:
		camera.mode = CameraRig.Mode.CHASE
		camera.set_target(player)
	_labels_on = Settings.get_opt("show_labels", true)
	_apply_labels()
	if task or (multi and not bool(c.get("thermal_view", true))):
		_set_thermal_view(false)
	menu.visible = false
	get_tree().paused = false
	playing = not background
	if not background:
		if task or field.wave == null:
			if sport != "":
				hud.message("%s. %s" % [GateRun.title(sport), GateRun.COURSES[sport].text], 10.0)
			elif self_launch and player.flight.params.motor:
				hud.message("Eigenstart: Motor läuft an, Taste %s stellt ihn ab. Bei etwa 80 km/h abheben, mit 90 bis 100 km/h steigen." % Settings.key_for("motor"), 10.0)
			elif launch_kind != "":
				hud.message("%s%s. Rad ist ausgefahren, Taste %s klinkt aus." % ["Windenstart" if launch_kind == "winch" else "F-Schlepp",
					(", Startfenster öffnet in %d min" % ceili(race.gate_delay / 60.0)) if task else "", Settings.key_for("release")], 7.0)
			else:
				hud.message(("Rennen: %s. Startfenster öffnet in %d s." % [task.name, int(race.gate_delay)]) if task else "Ausgeklinkt. Viel Spaß beim Thermiksuchen!", 6.0)


var guide: AirspaceGuide               ## wie die KI Lufträume umfliegt
var race_airspace := false             ## Rennen ohne pauschale Freigabe des Kurses

## Freigaben für den neuen Flug: der Startplatz und, bei Rennen und Tiefflugstrecken, der Kurs
func _reset_airspace(task: Task) -> void:
	var air := terrain.airspace
	if guide == null:
		guide = AirspaceGuide.new(air, terrain)
	air.reset()
	air.release_at(Vector2(player.flight.position.x, player.flight.position.z))
	var path := PackedVector2Array()
	if task:
		for q in task.points:
			path.append(q.pos)
		if task.is_aat():
			for i in range(1, task.points.size() - 1):
				air.release_course(PackedVector2Array([task.points[i].pos, task.points[i].pos + Vector2(1, 0)]), task.radii[i])
		if task.ridge_line.size() > 1:
			air.release_course(task.ridge_line)
	for g in gate_run.gates:
		path.append(Vector2(g.pos.x, g.pos.z))
	race_airspace = task != null and not is_mp() and bool(Settings.get_opt("race_airspace", true)) and bool(Settings.get_opt("airspace", true)) and task.ridge_line.size() < 2
	if race_airspace:
		# Rennen mit Lufträumen: frei ist nur, was über einem Wendepunkt oder der Abfluglinie bis zum Boden reicht
		air.released.clear()
		air.release_at(Vector2(player.flight.position.x, player.flight.position.z))
		air.release_points(task.points)
	else:
		air.release_course(path)
	guide.reset(air.released)
	for g in gliders:
		if g.ai:
			g.ai.guide = guide


## Blase des Piloten (Gag): nicht auf den kurzen Sportstrecken und nicht in der Flugschule
func bladder_on() -> bool:
	return bool(Settings.get_opt("bladder", true)) and gate_run.id == "" and lesson == null and crew_role != "passenger"


func _update_bladder(dt: float) -> void:
	var on := bladder_on() and not player.flight.crashed
	if on and not (player.launch and player.launch.active()):
		bladder.update(dt, Settings.key_for("pee"))
	player.player.nerves = bladder.nerves if on else 0.0
	camera.fidget = player.player.nerves
	bladder.update_drops(dt, terrain.height_at, field.air_velocity, func(p: Vector2) -> String: return terrain.places.nearest_name(p))


func _press_bladder() -> void:
	if not bladder_on():
		hud.message("Die Blase hat hier Pause" if Settings.get_opt("bladder", true) else "Die Blase ist in den Einstellungen abgeschaltet", 2.0)
		return
	bladder.press(player.flight, player.launch != null and player.launch.active(), Settings.key_for("pee"))


## Eigenstarter an seine Startstelle stellen: neben der Schleppstrecke, Motor ausgefahren
func _park_self_launch(g: Glider, i: int) -> void:
	var perp := Vector2(-launcher.dir.y, launcher.dir.x)
	# auf der Bahn vor dem Schlepp, bei mehreren paarweise nebeneinander (Bahn 45 m breit)
	var side := 0.0 if launcher.busy() == false and i == 0 else (12.0 if i % 2 == 0 else -12.0)
	var p := launcher.center - launcher.dir * (330.0 - 60.0 * floorf(i / 2.0)) + perp * side
	g.flight.place_on_ground(Vector3(p.x, 0.0, p.y), atan2(launcher.dir.x, -launcher.dir.y))
	g.flight.motor_pos = 1.0
	g.flight.motor_on = not g.remote
	g.recorder.reset(g.flight.position)
	g._landed_reported = true
	if g.player:
		g.player.reset()
	g.reset_physics_interpolation()
	g._sync()


## Startreihenfolge am Boden: erst die Menschen (nach Netz-ID), dann die KI (nach Nummer).
## Hängt nur von den IDs ab, ist also auf allen Rechnern gleich.
func _launch_order() -> Array:
	var hum: Array = []
	var npc: Array = []
	for g in gliders:
		(hum if g.net_id.begins_with("p") else npc).append(g)
	hum.sort_custom(func(a: Glider, b: Glider) -> bool: return a.net_id < b.net_id)
	npc.sort_custom(func(a: Glider, b: Glider) -> bool: return int(a.net_id.substr(1)) < int(b.net_id.substr(1)))
	return hum + npc


## Steht das Flugzeug am Heimatplatz?
func _at_home(g: Glider) -> bool:
	var home: Dictionary = terrain.home_field()
	return Vector2(g.flight.position.x - home.pos.x, g.flight.position.z - home.pos.z).length() < 1200.0


func _on_launch_message(text: String, g: Glider) -> void:
	if g == player:
		hud.message(text, 5.0)


func _on_touchdown_fx(vz: float) -> void:
	fx.thump(absf(vz) / 3.0)
	if player.flight.belly or player.flight.time - _last_touch < 8.0:
		return
	_last_touch = player.flight.time
	hud.message(landing_text(-vz, player.flight.ias, player.flight.stall_ias(1.0)), 6.0)


var _last_touch := -100.0


## Prüfung im laufenden Spiel (--play-test=taste|maus|rest, alle zusammen: tests/play.sh): Was die Klassentests nicht sehen, nämlich ob
## Tasten, Maus, Menü, Wertung und Gag wirklich angeschlossen sind.
func _play_test(part: String) -> void:
	var bad := [0]
	var ok := func(c: bool, t: String) -> void:
		print(("    ok   " if c else "    FEHLER ") + t)
		if not c:
			bad[0] += 1
	var key := func(code: int) -> void:
		for down in [true, false]:
			var ev := InputEventKey.new()
			ev.physical_keycode = code as Key
			ev.keycode = code as Key
			ev.pressed = down
			Input.parse_input_event(ev)
			await get_tree().process_frame
			await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	var free := {"mode": "free", "task": 0, "weather": "normal", "glider": "motor18", "npcs": 0, "start_time": 13.0, "launch": "air"}
	for with_mouse in {"taste": [false], "maus": [true]}.get(part, []):
		Settings.options["mouse_landing"] = with_mouse
		Settings.options["flare_assist"] = true
		start_game(free)
		var af := terrain.home_field()
		var hdg := deg_to_rad(float(af.heading))
		var dir := Vector3(sin(hdg), 0.0, -cos(hdg))
		_last_touch = 500.0 if with_mouse else -100.0      # wie nach einem früheren Flug
		start_game(free)
		player.place(af.pos - dir * 750.0 + Vector3.UP * 55.0, hdg, 95.0 / 3.6)
		var f := player.flight
		var pc := player.player
		f.gear_down = true
		f.gear_pos = 1.0
		f.cmd_airbrake = 0.4
		pc.ext_input = {} if with_mouse else {"_": 1.0}
		var seen := {"flare": false, "mouse": false, "vz": 99.0, "hop": 0.0, "msg": false}
		var td := func(v: float) -> void: seen.vz = minf(seen.vz, -v)
		f.touched_down.connect(td)
		var pull := false
		for i in 120 * 60:
			await get_tree().physics_frame
			var h := pc.wheel_height()
			var want := maxf((h - pc.closure() * 0.4) * 0.35, 0.4)
			seen.flare = seen.flare or pc.flare_on
			seen.mouse = seen.mouse or pc.mouse_landing
			seen.msg = seen.msg or str(hud._msgs).contains("Aufgesetzt mit")
			if f.on_ground:
				seen.hop = maxf(seen.hop, h)
				f.cmd_airbrake = 1.0
			if with_mouse and h < 10.0 and not f.on_ground:
				var ev := InputEventMouseMotion.new()
				ev.screen_relative = Vector2(0.0, clampf((pc.closure() - want) * 1.0, -4.0, 4.0))
				ev.relative = ev.screen_relative
				Input.parse_input_event(ev)
			elif not with_mouse:
				pull = h < 7.0 and not f.on_ground and pc.closure() > want + (0.0 if pull else 0.3)
				pc.ext_input = {"_": 1.0, "pitch_up": 1.0 if pull else 0.0}
			if f.crashed or f.stopped:
				break
		var nm := "Maus" if with_mouse else "Taste"
		ok.call(not f.crashed and f.stopped, "Landung mit %s ohne Bruch (%s)" % [nm, f.crash_reason])
		ok.call(seen.vz < 1.8, "Aufsetzen mit %s: %.1f m/s" % [nm, seen.vz])
		ok.call(seen.flare, "Abfanghilfe griff ein (%s)" % nm)
		ok.call(seen.mouse == with_mouse, "Maus übernimmt nur mit der Option (%s)" % nm)
		ok.call(not pc.mouse_landing, "Maus nach dem Ausrollen wieder frei")
		ok.call(seen.msg, "Landemeldung erscheint")
		f.touched_down.disconnect(td)
	if part == "geraet":
		await _play_lx(ok, key, free)
	elif part == "neu":
		await PlayChecks.extras(self, ok, key, free)
	elif part == "platz":
		await PlayChecks.field(self, ok, free)
	elif part == "geist":
		await PlayChecks.ghost(self, ok, free)
	if part != "rest":
		print("PLAYTEST %s" % ("OK" if bad[0] == 0 else "%d FEHLER" % bad[0]))
		get_tree().quit(mini(bad[0], 1))
		return
	Settings.options["mouse_landing"] = false
	# R zeigt nur die Tasten, Zurücksetzen geht über das Menü
	start_game(free)
	await get_tree().create_timer(1.0).timeout
	var p0 := player.flight.position
	hud.show_help = false
	await key.call(KEY_R)
	ok.call(hud.show_help and player.flight.position.distance_to(p0) < 60.0, "R zeigt die Tasten und setzt nichts zurück")
	await key.call(KEY_R)
	ok.call(not hud.show_help, "R blendet sie wieder aus")
	player.flight._crash("Probe")
	await key.call(KEY_ESCAPE)
	ok.call(menu.visible and menu._reset_btn.visible and menu._reset_btn.has_focus(), "Esc nach dem Bruch: Knopf Zurücksetzen vorgewählt")
	await key.call(KEY_ENTER)
	ok.call(not menu.visible and not player.flight.crashed, "Eingabetaste setzt zurück")
	# Blase
	bladder.level = 1.0
	await get_tree().create_timer(1.5).timeout
	ok.call(bladder.nerves > 0.0 and player.player.nerves > 0.0, "volle Blase macht nervös")
	bladder.level = 0.12
	await key.call(KEY_1)
	ok.call(bladder.peeing, "Taste 1: Tüte in Gebrauch")
	await get_tree().create_timer(2.0).timeout
	ok.call(bladder.bag > 0.0 and bladder.level < 0.02 and not bladder.peeing, "Tüte voll, Blase leer")
	player.place(player.flight.position * Vector3(1, 0, 1) + Vector3.UP * (terrain.height_at(player.flight.position.x, player.flight.position.z) + 60.0), 0.0, 30.0)
	await key.call(KEY_1)
	ok.call(bladder.bag == 0.0 and bladder._drops.size() == 1, "nochmal: Tüte fällt")
	await get_tree().create_timer(6.0).timeout
	ok.call(bladder._drops.is_empty() and bladder._splats.size() == 1, "Tüte am Boden aufgeschlagen")
	# Wertungen laufen auch außerhalb der Rennen
	free["sport"] = "kamm"
	start_game(free)
	await get_tree().create_timer(1.0).timeout
	ok.call(gate_run._prev != Vector3.INF, "Tiefflugtore werden im Sportflug ausgewertet")
	free.erase("sport")
	start_game(free)
	var home := terrain.home_field()
	var hh := deg_to_rad(float(home.heading))
	player.place(home.pos - Vector3(sin(hh), 0.0, -cos(hh)) * 500.0 + Vector3.UP * 25.0, hh, 200.0 / 3.6)
	player.player.trim_now()
	var st := 0
	for i in 240:
		await get_tree().physics_frame
		st = maxi(st, low_pass.state)
	ok.call(st > 0, "Überflug wird im freien Flug erkannt")
	print("PLAYTEST %s" % ("OK" if bad[0] == 0 else "%d FEHLER" % bad[0]))
	get_tree().quit(mini(bad[0], 1))


## Streckenflugrechner im laufenden Spiel, mit echten Tastendrücken
func _play_lx(ok: Callable, key: Callable, free: Dictionary) -> void:
	lx.cfg = {"size": 0, "auto_circle": true, "voice": false, "sort": 0, "mc_off": 0.0, "bugs": 0.0, "reserve": 200.0, "air_day": 1, "boxes": {}, "map": {}}
	start_game(free)
	await get_tree().create_timer(1.0).timeout
	ok.call(lx.visible and lx.view == "apt" and not hud.nav.result.is_empty(), "freier Flug: Platzseite mit Ziel")
	await key.call(KEY_4)
	ok.call(lx.page() == 1 and lx.boxes().size() == 12, "Taste 4: zweite Unterseite mit zwölf Feldern")
	await key.call(KEY_3)
	ok.call(lx.page() == 0, "Taste 3: zurück")
	var z := map_small.meters_per_px
	await key.call(KEY_6)
	ok.call(map_small.meters_per_px < z, "Taste 6: Karte näher")
	var mc := player.player.mc
	for c in [KEY_5, KEY_5, KEY_3, KEY_5, KEY_2]:
		await key.call(c)
	ok.call(is_equal_approx(player.player.mc, mc + 0.1) and lx.menu.is_empty(), "Menü: MacCready verstellt")
	await key.call(KEY_2)
	ok.call(lx.view == "tp" and hud.nav.mode == "tp", "Taste 2: Wendepunktseite")
	await key.call(KEY_5)
	await key.call(KEY_4)
	await key.call(KEY_5)
	await key.call(KEY_5)
	await get_tree().create_timer(0.6).timeout
	ok.call(hud.nav.route.size() == 1 and not hud.nav.result.is_empty(), "Wendepunkt über das Menü gewählt: %s" % hud.nav.route_text())
	var target := hud.nav.route_text()
	var slot := save_game("", "Testspeicher")
	start_game(free)
	ok.call(lx.view == "apt", "neuer Flug beginnt wieder am Platz")
	ok.call(slot != "" and load_game(slot), "Spielstand geschrieben und geladen")
	if slot != "":
		SaveGame.remove(slot)
	await get_tree().create_timer(0.6).timeout
	ok.call(hud.nav.mode == "tp" and hud.nav.route_text() == target and lx.view == "tp", "Spielstand bringt das Ziel zurück")
	for i in 2:
		await key.call(KEY_8)
	ok.call(not lx.on() and map_small.visible and not map_small.bare, "Taste 8: nur die Karte")
	await key.call(KEY_8)
	ok.call(lx.on(), "und wieder das Gerät")
	# Lufträume: Warnung, Freigabe über das Menü, Spielstand, Ausschalten
	Settings.options["airspace"] = true
	start_game(free)
	var air := terrain.airspace
	var dm: Dictionary = air.list.filter(func(q: Dictionary) -> bool: return q.name == "Münster-Osnabrück")[0]
	var at := (dm.box as Rect2).get_center()
	player.place(Vector3(at.x, 1000.0, at.y), 0.0, 30.0)
	await get_tree().create_timer(1.5).timeout
	ok.call(not air.alarm.is_empty() and air.alarm.inside and air.violations.size() == 1, "Warnung im Luftraum D Münster")
	await key.call(KEY_5)
	await key.call(KEY_5)
	await get_tree().create_timer(0.3).timeout
	ok.call(not air.released.has(dm.id) and str(extras.radio.log[-1][1]).contains("erbitte Durchflug"), "zweimal Taste 5 fragt über Funk an")
	Settings.options["quick_clearance"] = true
	await key.call(KEY_5)
	await key.call(KEY_5)
	await get_tree().create_timer(1.2).timeout
	Settings.options["quick_clearance"] = false
	ok.call(air.alarm.is_empty() and air.released.has(dm.id) and lx.menu.is_empty(), "Freigabe mit zweimal Taste 5")
	slot = save_game("", "Testspeicher")
	start_game(free)
	ok.call(air.released.is_empty(), "neuer Flug ohne Freigaben")
	ok.call(slot != "" and load_game(slot) and air.released.has(dm.id), "Freigabe steht im Spielstand")
	if slot != "":
		SaveGame.remove(slot)
	Settings.options["airspace"] = false
	air.released = {}
	await get_tree().create_timer(1.2).timeout
	ok.call(air.alarm.is_empty(), "Lufträume ausgeschaltet: still")
	Settings.options["airspace"] = true
	# Rennen: Aufgabe ist das Ziel, Ausweichplatz geht zwischendurch
	start_game({"mode": "race", "task": 0, "weather": "normal", "glider": "motor18", "npcs": 2, "start_time": 13.0, "launch": "air"})
	await get_tree().create_timer(1.0).timeout
	ok.call(lx.view == "tsk" and not hud.nav.result.is_empty() and hud.comp.on_task(), "Rennen: Rechner zeigt die Aufgabe")
	var first := str(hud.nav.result.get("next", ""))
	hud.nav.cycle_field()
	await get_tree().create_timer(0.6).timeout
	ok.call(hud.nav.mode == "apt" and str(hud.nav.result.get("next", "")) != first, "Ausweichplatz im Rennen")
	hud.nav.set_mode("tsk")
	await get_tree().create_timer(0.6).timeout
	ok.call(str(hud.nav.result.get("next", "")) == first, "zurück zur Aufgabe")
	# Sportflug: nächstes Tor ist das Ziel
	var sport := free.duplicate()
	sport["sport"] = "kamm"
	start_game(sport)
	await get_tree().create_timer(1.0).timeout
	ok.call(lx.view == "tsk" and not hud.nav.result.is_empty(), "Sportflug: Tore sind das Ziel")
	# am Hang, 30 m über Grund, Rad drin: still
	var f := player.flight
	f.gear_down = false
	f.gear_pos = 0.0
	player.place(Vector3(f.position.x, terrain.height_at(f.position.x, f.position.z) + 35.0, f.position.z), 0.0, 32.0)
	var warned := false
	for i in 60:
		await get_tree().physics_frame
		warned = warned or hud.gear_warning()
	ok.call(not warned, "keine Fahrwerkwarnung in Bodennähe ohne Klappen")


## Rückmeldung nach dem Aufsetzen: Sinken, Fahrt und was man beim nächsten Mal anders macht
static func landing_text(sink: float, ias: float, vmin: float) -> String:
	var t := "Aufgesetzt mit %.1f m/s Sinken bei %d km/h: " % [sink, roundi(ias * 3.6)]
	var fast := ias > vmin * 1.3
	if sink > 2.5:
		return t + ("hart, früher und kräftiger abfangen" if fast else "durchgesackt, zu hoch ausgehungert")
	if sink > 1.2:
		return t + "etwas fest"
	if fast:
		return t + "weich, aber schnell. Länger ausschweben, dabei nachziehen"
	return t + "saubere Landung"


## Option "Landen mit Maus oder Touchpad": nimmt den Knüppel im Endteil und gibt ihn nach dem
## Ausrollen, beim Durchstarten oder beim Umschalten der Option wieder her
func _update_mouse_landing(pp: PlayerController) -> void:
	var f := player.flight
	if not f.params.gear_retractable and f.agl < 40.0:
		var p2 := Vector2(f.position.x, f.position.z)
		var af := terrain.nearest_airfield(p2)
		pp.near_field = not af.is_empty() and p2.distance_to(Vector2(af.pos.x, af.pos.z)) < 1500.0
	if pp.mouse_landing:
		if not Settings.get_opt("mouse_landing", false) or f.crashed or f.on_ground or f.motor_rpm > 0.1 or pp.wheel_height() > 90.0:
			pp.mouse_landing = false
			pp.mouse_pos = Vector2.ZERO
	elif Settings.get_opt("mouse_landing", false) and not pp.mouse_stick and pp.ext_input.is_empty() and not menu.visible \
			and not map_big.visible and pp.wants_mouse_landing():
		pp.mouse_landing = true
		pp.mouse_pos = Vector2.ZERO
		hud.message("Maus führt den Knüppel: zu dir ziehen = Nase hoch, anhalten = bleibt", 4.0)


func _new_free_goal(g: Glider) -> void:
	var pos := Vector2(g.flight.position.x, g.flight.position.z)
	var cands: Array[Vector2] = []
	for lm in terrain.landmarks:
		cands.append(Vector2(lm.pos.x, lm.pos.z))
	for af in terrain.airfields:
		cands.append(Vector2(af.pos.x, af.pos.z))
	var fit := cands.filter(func(c: Vector2) -> bool: return pos.distance_to(c) > 7000.0 and pos.distance_to(c) < 26000.0 \
		and (guide == null or not guide.closed(c, 600.0)))
	g.ai.set_goal(fit[_rng.randi() % fit.size()] if not fit.is_empty() else cands[0])


# ------------------------------------------------------------------
# Laufzeit
# ------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if field == null or get_tree().paused:
		return
	weather.update(dt)
	field.update(dt)
	launcher.update(dt)
	if race.active and playing and race.task:
		# Countdown-Töne in den letzten fünf Sekunden vor Öffnung des Startfensters
		var cd_before := race.gate_countdown()
		var cd_after := maxf(cd_before - dt, 0.0)
		if cd_before > 0.0 and ceili(cd_after) != ceili(cd_before) and ceili(cd_before) <= 5:
			audio.cue([[1500.0, 0.7]] if cd_after <= 0.0 else [[1000.0, 0.12]])
	if race.active:
		race.update(dt)
		_check_day_end()
	# gilt in jeder Spielart, nicht nur im Rennen
	if player and player.player and not player.remote and playing:
		low_pass.update(dt, player.flight, terrain)
		if gate_run.id != "":
			gate_run.update(dt, player.flight.position, player.flight.on_ground, player.flight.motor_running())
		_check_trees()
		_update_bladder(dt)
	extras.tick(dt)
	if crew_role != "":
		_crew_tick(dt)
	if lesson and not _lesson_done and lesson.update(dt):
		_lesson_done = true
		Lesson.store(lesson.id, lesson.score)
		hud.message(lesson.result, 15.0)
		hud.message("%s, dann Eingabetaste: Übung wiederholen" % Settings.key_for("menu"), 15.0)
		audio.cue([[880.0, 0.15], [1175.0, 0.4]] if lesson.state == "geschafft" else [[440.0, 0.3], [330.0, 0.5]])
	_flarm_t += dt
	if _flarm_t >= 0.25:
		_update_flarm(_flarm_t)
		_flarm_t = 0.0
	_check_collisions()
	_goal_t += dt
	if _goal_t > 1.0:
		_goal_t = 0.0
		_update_ai_goals()


# ------------------------------------------------------------------
# Doppelsitzer: Steuerübergabe und Eingaben vom anderen Sitz
# ------------------------------------------------------------------

func crew_name(peer: int) -> String:
	return str(Net.players.get(peer, {}).get("name", "?"))


## Tasten im Doppelsitzer: Steuerübergabe; Flugzeugtasten nur, wer gerade steuert
func _crew_input(event: InputEvent) -> bool:
	if event.is_action_pressed("control"):
		var me := Net.my_id()
		var want := crew_partner if crew_ctrl == me else me
		if crew_role == "pilot":
			_set_crew_ctrl(want)
		else:
			Net.send_to("ctrl_req", {"peer": want}, crew_partner)
		return true
	for a in CREW_ACTIONS:
		if event.is_action(a) and not event.is_echo() and (event.is_pressed() or a == "brake_out"):
			if crew_ctrl != Net.my_id():
				if event.is_pressed():
					hud.message("%s steuert gerade (Taste %s = Steuer übernehmen)" % [crew_name(crew_ctrl), Settings.key_for("control")], 2.0)
				return true
			if crew_role == "passenger":
				if a != "mouse_stick":
					Net.send_to("press", {"a": a, "p": event.is_pressed()}, crew_partner)
				return true
			return false
	return false


func _set_crew_ctrl(peer: int) -> void:
	crew_ctrl = peer
	if player.player:
		player.player.ext_input = {} if peer == Net.my_id() else {"_": 1.0}
	hud.message("Steuer: %s fliegt" % crew_name(peer), 3.0)
	if crew_role == "pilot":
		Net.send_to("ctrl", {"peer": peer}, crew_partner)


## Ereignisse vom anderen Sitz (über NetGame)
func crew_event(kind: String, d: Dictionary) -> void:
	match kind:
		"ctrl_req":
			if crew_role == "pilot":
				_set_crew_ctrl(int(d.get("peer", Net.my_id())))
		"ctrl":
			if crew_role == "passenger":
				crew_ctrl = int(d.get("peer", crew_partner))
				hud.message("Steuer: %s fliegt" % crew_name(crew_ctrl), 3.0)
		"ctrl_in":
			if crew_role == "pilot" and crew_ctrl == crew_partner and player.player:
				player.player.ext_input = PlayerController.input_dict(d.get("a", PackedFloat32Array()))
				_crew_in_t = 0.0
		"press":
			if crew_role == "pilot" and crew_ctrl == crew_partner:
				var a := str(d.get("a", ""))
				if a == "gear" and bool(d.get("p", true)):
					var pf := player.flight
					if pf.params.gear_retractable and not pf.on_ground:
						pf.gear_down = not pf.gear_down
				elif a == "release" and bool(d.get("p", true)):
					_release_or_relaunch()
				elif player.player:
					var ev := InputEventAction.new()
					ev.action = a
					ev.pressed = bool(d.get("p", true))
					player.player.handle_event(ev)


func _crew_tick(dt: float) -> void:
	if crew_role == "passenger" and crew_ctrl == Net.my_id():
		_crew_send_t += dt
		if _crew_send_t >= 1.0 / 30.0:
			_crew_send_t = 0.0
			Net.send_fast("ctrl_in", {"a": _crew_fake if not _crew_fake.is_empty() else PlayerController.local_input()}, crew_partner)
	elif crew_role == "pilot" and crew_ctrl == crew_partner and player.player:
		# keine Eingaben mehr vom anderen Sitz (Verbindung weg): Knüppel loslassen
		_crew_in_t += dt
		if _crew_in_t > 1.0:
			player.player.ext_input = {"_": 1.0}
	var who := "" if crew_role == "" else ("Doppelsitzer mit %s: %s steuert (Taste %s)" % [crew_name(crew_partner), "du" if crew_ctrl == Net.my_id() else crew_name(crew_ctrl), Settings.key_for("control")])
	hud.crew_text = who


## Geräuschpegel aus dem Spielgeschehen
func _update_fx() -> void:
	var f := player.flight
	fx.muted = (get_tree().paused or not playing) and not extras.replay.active
	var cp := camera.cam.global_position if camera.cam else f.position
	var near := INF
	var own_motor := false
	for tg in launcher._tugs:
		if tg.phase != TowPlane.Phase.GONE:
			# im Leerlauf (steht vor dem Segler) nur leise
			near = minf(near, lerpf(1100.0, 0.0, clampf(tg.throttle * 1.5, 0.0, 1.0)) + tg.position.distance_to(cp))
	for gl in launcher._ghosts.keys():
		near = minf(near, (launcher._ghosts[gl] as TowPlane).position.distance_to(cp))
	fx.engine = clampf(1.0 - near / 1500.0, 0.0, 1.0)
	fx.engine = fx.engine * fx.engine
	var lau := player.launch
	var active := lau != null and lau.phase == Launch.Phase.ACTIVE
	fx.winch = 0.8 if active and lau.kind == Launch.Kind.WINCH else 0.0
	fx.winch_speed = lau.winch_speed if lau else 0.0
	if _fx_launch_active and not active:
		fx.click()
	_fx_launch_active = active
	# Motoren der Eigenstarter: der lauteste zählt, der eigene sitzt direkt hinter dem Kopf
	for g in gliders:
		if g.flight.motor_rpm > 0.02:
			var lv := (0.95 if g == player else pow(clampf(1.0 - g.position.distance_to(cp) / 1200.0, 0.0, 1.0), 2.0)) * clampf(g.flight.motor_rpm * 1.4, 0.25, 1.0)
			if lv > fx.engine:
				fx.engine = lv
				fx.engine_rpm = lerpf(0.35, 2.1, g.flight.motor_rpm) * (1.0 + 0.02 * (f.ias - 25.0) / 10.0)
				own_motor = true
	if not own_motor:
		fx.engine_rpm = 1.0
	if f.motor_note != "":
		hud.message(f.motor_note, 4.0)
		f.motor_note = ""
	f.motor_faults = bool(Settings.get_opt("motor_faults", true))
	fx.gear_motor = (f.motor_pos > 0.0 and f.motor_pos < 1.0) or f.gear_pos > 0.01 and f.gear_pos < 0.99
	fx.roll = Vector2(f.velocity.x, f.velocity.z).length() if f.on_ground and not f.crashed else 0.0
	fx.buffet = clampf(f.buffet * 1.2, 0.0, 1.0) if not f.on_ground else 0.0
	fx.flyby = float(camera.flyby.level)
	fx.flyby_pitch = float(camera.flyby.pitch)
	fx.rain = WingSoil.rain_at(field, f.position)


## FLARM für die eigenen Flugzeuge (Spieler, beim Host auch die KI), dazu der Warnton
func _update_flarm(dt: float) -> void:
	for g in gliders:
		if (g.remote and g != player) or g.flight.crashed:
			continue
		var best := {"level": 0, "t": INF}
		var near := {}
		var g_launch := g.launch != null and g.launch.active()
		for o in gliders:
			if o == g or o.left_game or not o.visible:
				continue
			# im Start (am Seil) keine Warnungen: die Bahnen liegen nebeneinander
			if g_launch or (o.launch != null and o.launch.active()) or o.net_launch > 0:
				continue
			var th := Flarm.threat(g, o)
			if int(th.level) > int(best.level) or (int(th.level) == int(best.level) and int(th.level) > 0 and float(th.t) < float(best.t)):
				best = th
			if float(th.dist) < 2000.0 and (near.is_empty() or float(th.dist) < float(near.dist)):
				near = th
		g.flarm = best
		g.traffic = near
		if g.ai:
			g.ai.flarm_level = int(best.level)
			g.ai.flarm_bearing = float(best.get("bearing", 0.0))
	# Warnton: je dringender, desto schneller
	_flarm_beep_t -= dt
	var lv := int(player.flarm.get("level", 0))
	if lv > 0 and playing and Settings.get_opt("flarm_sound", true) and _flarm_beep_t <= 0.0:
		audio.cue([[1800.0 + lv * 200.0, 0.12], [0.0, 0.05], [1800.0 + lv * 200.0, 0.12]] if lv >= 2 else [[1800.0, 0.15]])
		_flarm_beep_t = [1.2, 0.8, 0.45][lv - 1]


var low_pass := LowPass.new()
var gate_run := GateRun.new()
var cockpit: CockpitPanel               ## Instrumentenbrett in der Cockpitsicht
var bladder := Bladder.new()
var extras := FlightExtras.new()        ## Verschmutzung, Leitungen, Funk, Aufzeichnung ...


func _setup_sport() -> void:
	add_child(gate_run)
	add_child(bladder)
	extras.name = "Extras"
	add_child(extras)
	extras.setup(self)
	bladder.message.connect(func(t: String, s: float) -> void: hud.message(t, s))
	bladder.plop.connect(func() -> void: audio.cue([[420.0, 0.05], [240.0, 0.07], [150.0, 0.12]]))
	low_pass.message.connect(func(t: String, s: float) -> void: hud.message(t, s))
	low_pass.scored.connect(_on_pass_scored)
	gate_run.message.connect(func(t: String, s: float) -> void: hud.message(t, s))
	gate_run.finished.connect(_on_run_finished)
	gate_run.hour_done.connect(_on_hour_done)


func _on_pass_scored(r: Dictionary) -> void:
	var info := "%d Punkte (%d km/h, %d m hoch, +%d m)" % [r.points, roundi(float(r.v) * 3.6), roundi(r.h), roundi(r.gain)]
	var rec := Records.submit_sport("pass", player.flight.params.id, float(r.points), false, info)
	hud.message("Überflug gewertet%s: %d von 100 Punkten%s" % [" mit Landung" if r.landed else " ohne Landung", r.points, ". Neuer Bestwert!" if rec.better else " (Bestwert %d)" % roundi(rec.old)], 9.0)
	if rec.better:
		audio.cue([[784.0, 0.12], [988.0, 0.12], [1175.0, 0.3]])


func _on_hour_done(km: float) -> void:
	var info := "%.1f km in %s, %d Wenden" % [km, RaceManager.fmt_time(gate_run.hour.time), gate_run.hour.turns]
	var rec := Records.submit_sport(gate_run.id, player.flight.params.id, km, false, info)
	var place := Records.submit_ridge(gate_run.id, km, player.flight.params.type_name, info)
	hud.message("Hangflug-Wertung: %s. %s%s" % [info, "Neuer Bestwert!" if rec.better else "Bestwert %.1f km." % float(rec.old), " Platz %d deiner Bestenliste" % place if place > 0 else ""], 14.0)
	audio.cue([[880.0, 0.12], [1175.0, 0.12], [1568.0, 0.35]])


func _on_run_finished(seconds: float, missed: int) -> void:
	var info := RaceManager.fmt_time(seconds) + ((", %d Tore verfehlt" % missed) if missed > 0 else "")
	var rec := Records.submit_sport(gate_run.id, player.flight.params.id, seconds, true, info)
	hud.message("ZIEL! %s%s. Noch einmal: %s, dann Eingabetaste" % [info, ". Neue Bestzeit!" if rec.better else " (Bestzeit %s)" % RaceManager.fmt_time(rec.old), Settings.key_for("menu")], 12.0)
	audio.cue([[880.0, 0.12], [1175.0, 0.12], [1568.0, 0.35]])


## Bäume sind nicht nur Kulisse: im geschlossenen Wald ist unter den Wipfeln Schluss.
## Gilt nur für das eigene Flugzeug, in Platznähe nicht (dort ist gerodet).
func _check_trees() -> void:
	var f := player.flight
	if f.on_ground or f.crashed or f.agl > 9.0 or not bool(cfg.get("collisions", Settings.get_opt("collisions", true))):
		return
	if terrain.cover_at(f.position.x, f.position.z, 0) < 0.8:
		return
	var af := terrain.nearest_airfield(Vector2(f.position.x, f.position.z))
	if af.is_empty() or Vector2(f.position.x - af.pos.x, f.position.z - af.pos.z).length() > 1200.0:
		f._crash("Baumberührung")


## Zusammenstöße: geprüft werden nur Paare mit einem Menschen, und zwar vom Rechner,
## auf dem dieser Mensch fliegt (die KI untereinander fliegt durcheinander durch)
func _check_collisions() -> void:
	if not bool(cfg.get("collisions", Settings.get_opt("collisions", true))) or player == null or player.remote:
		return
	var f := player.flight
	if f.crashed or f.on_ground or (player.launch and player.launch.active()):
		return
	for o in gliders:
		if o == player or o.left_game or not o.visible or o.flight.on_ground:
			continue
		var d := o.flight.position - f.position
		if absf(d.y) < 2.5 and Vector2(d.x, d.z).length() < 10.0:
			f._crash("Zusammenstoß mit %s" % o.pilot_name)
			return


func _update_ai_goals() -> void:
	for g in gliders:
		if g.ai == null or g.flight.crashed:
			continue
		if launcher.active():
			if g.launch and g.launch.active():
				continue
			# vor dem Abflug wieder am Platz gelandet: neu starten
			if g.ai.state == AIPilot.State.LANDED and _at_home(g) and not (race.active and g.progress.get("started", false)) \
					and not g.progress.get("finished", false) and int(g.get_meta("relights", 0)) < 4:
				if launcher.request_relaunch(g):
					g.set_meta("relights", int(g.get_meta("relights", 0)) + 1)   # nach vier Versuchen gibt die KI auf
				continue
		if race.active and race.task:
			var pr := g.progress
			var t := race.task
			if pr.get("finished", false) or pr.get("out", false):
				# nach dem Ziel: am Zielflugplatz landen
				if pr.get("finished", false) and not g.ai.forced_land and not g.flight.on_ground:
					g.ai.land_at(race.goal_field())
				continue
			g.ai.start_limit = race.start_limit()
			if g.ai.prestart:
				# Abflugentscheidung: genug Höhe gemacht (unter der Höchsthöhe) oder zu lange gewartet
				var gh := terrain.height_at(g.flight.position.x, g.flight.position.z)
				var frac: float = g.ai.pers.start_frac
				var want := minf(gh + frac * (weather.cloud_base - gh) - 60.0, race.start_limit() - 150.0)
				var ready := g.flight.position.y >= want and g.flight.position.y <= race.start_limit() - 20.0
				if race.gp:
					# Grand Prix: die Uhr läuft für alle, also früher los, aber nicht ganz unten
					var want_gp := minf(gh + frac * 0.75 * (weather.cloud_base - gh) - 60.0, race.start_limit() - 150.0)
					ready = (g.flight.position.y >= want_gp or race.race_time > race.gate_delay + 240.0) and g.flight.position.y <= race.start_limit() - 20.0
				if race.gate_open() and (ready or race.race_time > race.gate_delay + 420.0) and g.flight.position.y <= race.start_limit():
					g.ai.prestart = false
					g.ai.start_run = true
					var g0 := race.goal_for(g)
					g.ai.set_goal(g0.pos, g0.final)
				continue
			var gl := race.goal_for(g)
			g.ai.set_goal(gl.pos, gl.final)
		else:
			if not g.ai.has_goal or Vector2(g.flight.position.x, g.flight.position.z).distance_to(g.ai.goal) < 1500.0:
				_new_free_goal(g)


func _process(dt: float) -> void:
	if field == null or player == null:
		return
	_update_mouse_mode()
	if player.player:
		# Steuerungseinstellungen gelten sofort (auch nach dem Menü im Flug)
		var pp := player.player
		pp.sticky = Settings.get_opt("sticky_stick", false)
		pp.assist_strength = float(Settings.get_opt("rudder_assist_strength", 1.0))
		pp.rudder_assist = Settings.get_opt("rudder_assist", true)
		pp.pitch_assist = Settings.get_opt("pitch_assist", true)
		pp.flare_assist = Settings.get_opt("flare_assist", true)
		_update_mouse_landing(pp)
		pp.joy = Settings.get_opt("joy", {})
	# Loslassen verpasst (z. B. Fenster hat den Fokus verloren): trotzdem zurück
	if camera.is_looking() and not Input.is_action_pressed("look"):
		_set_look(false)
	if camera.sky_look and (menu.visible or not Input.is_action_pressed("sky_look")) and not _sky_test:
		camera.sky_look = false
	clouds.update_visuals(dt, camera.cam.global_position if camera.cam else player.flight.position)
	_sky_t += dt
	if _sky_t > 0.5:
		_sky_t = 0.0
		var cp := camera.cam.global_position if camera.cam else player.flight.position
		world.set_cloud_shadows(field.shadows, Vector2(cp.x, cp.z), Settings.get_opt("cloud_shadows", true))
		sky.gloom = weather.front_gloom(Vector2(cp.x, cp.z))
		sky.update_sky()
		world.update_windsocks(weather, Vector2(cp.x, cp.z))
		world.update_forest(cp)
	var f := player.flight
	audio.vario = f.te_vario
	audio.airspeed = f.tas
	audio.airbrake = f.airbrake
	audio.stall = f.stall
	audio.gear_warn = hud.gear_warning() and playing
	_update_fx()
	world.update_grass(camera.cam.global_position if camera.cam else f.position)
	audio.muted = get_tree().paused or f.crashed or not playing or camera.mode == CameraRig.Mode.GROUND
	# Sollfahrtton nur im Streckenflug: tief am Boden, mit Motor und auf Sportstrecken stört er
	audio.stf_mode = Settings.get_opt("stf_tone", true) and not hud.circling and not f.motor_running() \
		and f.agl > 200.0 and gate_run.id == ""
	audio.stf_delta = hud.stf_delta
	map_small.wind_est = hud.wind_est if hud.wind_est_valid else Vector2.INF
	map_small.wind_exact = Settings.get_opt("wind_exact", false)
	hud.time_warp = _warp
	hud.panel_3d = playing and camera.mode == CameraRig.Mode.COCKPIT and camera.target == player and player.player != null \
		and camera.seat_back == 0.0 and bool(Settings.get_opt("cockpit_3d", true))
	world.show_labels(_labels_on and camera.mode != CameraRig.Mode.GROUND)
	cockpit.attach(player if hud.panel_3d else null)
	camera.board = hud.panel_3d
	camera.lean = 1.0 if hud.panel_3d and (not lx.menu.is_empty() or lx.layout) else 0.0
	hud.visible = playing
	lx.visible = playing and not hud.show_help     # die Tastenübersicht braucht den Platz
	_label_t -= dt
	if _label_t <= 0.0 and playing:
		_label_t = 0.2
		_declutter_labels()
	_track_t += dt
	if _track_t > 1.0:
		_track_t = 0.0
		_update_track()


var _label_t := 0.0


## Namensschilder der Flugzeuge: Nahe zuerst, überdeckte weglassen, den Zustand nur in der
## Nähe dazuschreiben. Die Ortsnamen halten sich an die belegten Flächen.
func _declutter_labels() -> void:
	var cam := camera.cam
	var taken: Array[Rect2] = []
	if cam == null:
		return
	var view := get_viewport().get_visible_rect().size
	var px := view.y / 900.0
	if _labels_on:
		var order: Array = []
		for g in gliders:
			if g.label and not g.is_player and not g.left_game:
				order.append([cam.global_position.distance_to(g.global_position), g])
		order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for q in order:
			var g: Glider = q[1]
			var show_it := false
			g.label_short = float(q[0]) > 1500.0
			if float(q[0]) < 12000.0 and not cam.is_position_behind(g.global_position):
				var s := cam.unproject_position(g.global_position)
				var w := (g.label_width() * 9.5 + 14.0) * px
				var h := (24.0 if g.label_short else 44.0) * px
				var box := Rect2(s - Vector2(w * 0.5, h + 4.0 * px), Vector2(w, h))
				show_it = true
				for t in taken:
					if t.intersects(box):
						show_it = false
						break
				if show_it:
					taken.append(box)
			g.show_label(show_it)
	world.labels.blockers = taken


func _update_track() -> void:
	_track_mesh.clear_surfaces()
	_track.visible = _show_track
	if not _show_track:
		return
	var pts := player.recorder.points
	if pts.size() < 2:
		return
	_track_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in range(maxi(0, pts.size() - 1500), pts.size()):
		_track_mesh.surface_add_vertex(Vector3(pts[i].x, pts[i].y, pts[i].z))
	_track_mesh.surface_add_vertex(player.flight.position)
	_track_mesh.surface_end()


func _unhandled_input(event: InputEvent) -> void:
	if menu == null or extras.replay.active:
		return
	if event.is_action_pressed("menu"):
		if menu.visible:
			if playing:
				_resume()
		else:
			# Im Mehrspieler läuft die Welt weiter
			get_tree().paused = not is_mp()
			camera.set_look_hold(false)
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			menu.show_menu(playing)
		return
	if menu.visible:
		return
	if is_mp() and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		net_game.open_chat()
		get_viewport().set_input_as_handled()
		return
	if playing and crew_role != "passenger" and extras.radio.handle(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action("sky_look") and not event.is_echo():
		camera.sky_look = event.is_pressed()
		return
	if crew_role != "" and _crew_input(event):
		return
	if event.is_action("look") and not event.is_echo():
		_set_look(event.is_pressed())
		return
	# kleine Karte: Mausrad über der Karte zoomt
	if lx.visible and lx.handle(event):
		return
	if lx.visible and not lx.on() and event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN) \
			and map_small.get_global_rect().has_point(event.position):
		map_small.meters_per_px = clampf(map_small.meters_per_px * (0.7 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.43), 12.0, 300.0)
		return
	if map_big.visible and event is InputEventMouse and _map_mouse(event):
		return
	if camera.is_looking() and event is InputEventMouseMotion:
		camera.handle_event(event)   # Maus dreht nur die Sicht, nicht den Knüppel
		return
	if event.is_action_pressed("help"):
		hud.show_help = not hud.show_help
	elif event.is_action_pressed("quicksave"):
		quick_save()
	elif event.is_action_pressed("quickload"):
		if Net.active:
			hud.message("Im Mehrspieler gibt es keine Spielstände", 2.0)
		elif not SaveGame.exists(SaveGame.QUICK):
			hud.message("Noch kein Schnellspeicherstand (F5 speichert)", 2.0)
		else:
			load_game(SaveGame.QUICK)
	elif event.is_action_pressed("pause") and is_mp():
		hud.message("Im Mehrspieler gibt es keine Pause", 1.5)
	elif event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused
		if get_tree().paused:
			hud.message("PAUSE (weiter mit %s)" % Settings.key_for("pause"), 1.5)
	elif event.is_action_pressed("camera"):
		camera.cycle_mode()
		if camera.mode != CameraRig.Mode.FREE:
			camera.set_target(player)
		hud.message("Kamera: " + camera.mode_name(), 1.5)
	elif event.is_action_pressed("cam_target"):
		# Im Mehrspieler auch in Verfolger- und Cockpitsicht: anderen zuschauen
		if (camera.mode == CameraRig.Mode.FREE or is_mp()) and gliders.size() > 0:
			for k in gliders.size():
				_cam_free_idx = (_cam_free_idx + 1) % gliders.size()
				if not gliders[_cam_free_idx].left_game:
					break
			camera.set_target(gliders[_cam_free_idx])
			hud.message("Kamera folgt: " + gliders[_cam_free_idx].pilot_name, 2.0)
	elif event.is_action_pressed("stick_center"):
		if player.player:
			player.player.center_stick()
			hud.message("Knüppel mittig", 1.0)
	elif event.is_action_pressed("cam_human"):
		# nächster Mitspieler (Mensch); nach dem letzten wieder das eigene Flugzeug
		var humans: Array[Glider] = []
		for g in gliders:
			if g.net_id.begins_with("p") and not g.left_game:
				humans.append(g)
		var cur := humans.find(camera.target)
		var nxt: Glider = humans[(cur + 1) % humans.size()] if humans.size() > 1 else player
		if camera.mode == CameraRig.Mode.COCKPIT and nxt != player:
			camera.mode = CameraRig.Mode.CHASE
		camera.set_target(nxt)
		hud.message("Kamera: " + ("eigenes Flugzeug" if nxt == player else nxt.pilot_name), 1.5)
	elif event.is_action_pressed("map"):
		map_big.visible = not map_big.visible
		map_big.pan = Vector2.ZERO
		_map_drag = -1.0
	elif event.is_action_pressed("nav_next"):
		if hud.nav.cycle_field() == "":
			if not hud._task_points().is_empty():
				hud.nav.set_mode("tsk")
				hud.message("Rechner: zurück zur Aufgabe", 2.0)
			else:
				hud.message("Ziel: Heimatplatz %s" % hud.home.name, 2.0)
		else:
			var tg: Dictionary = hud.nav.route[0]
			for q in hud.nav.fields:
				if q.name == tg.name:
					hud.message("Ziel: %s, %.0f km, Peilung %03d°, Ankunft %+d m" % [q.name, q.dist / 1000.0, roundi(q.bearing), roundi(q.arrive)], 3.0)
	elif event.is_action_pressed("labels"):
		_labels_on = not _labels_on
		_apply_labels()
	elif event.is_action_pressed("track"):
		_show_track = not _show_track
		_update_track()
	elif event.is_action_pressed("time_warp") and is_mp():
		hud.message("Im Mehrspieler gibt es keinen Zeitraffer", 1.5)
	elif event.is_action_pressed("time_warp") and player.launch and player.launch.active():
		hud.message("Während des Starts kein Zeitraffer", 1.5)
	elif event.is_action_pressed("time_warp"):
		_warp = 1 if _warp >= 4 else _warp * 2
		Engine.time_scale = float(_warp)
		hud.message("Zeitraffer %dx" % _warp, 1.5)
	elif event.is_action_pressed("mouse_stick"):
		player.player.mouse_stick = not player.player.mouse_stick
		player.player.mouse_pos = Vector2.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if player.player.mouse_stick else Input.MOUSE_MODE_VISIBLE
		hud.message("Maussteuerung %s (Mitteltaste = Knüppel mittig)" % ("an" if player.player.mouse_stick else "aus"), 2.5)
	elif event.is_action_pressed("thermal_help"):
		if race.active:
			hud.message("Thermik sichtbar machen geht nur im freien Streckenflug", 2.0)
		elif is_mp() and not bool(cfg.get("thermal_view", true)):
			hud.message("Der Host hat die Thermikanzeige ausgeschaltet", 2.0)
		elif not Settings.get_opt("thermal_view_allowed", true):
			hud.message("Thermikanzeige ist in der Stufe Realistisch aus (Einstellungen)", 2.5)
		else:
			_set_thermal_view(not clouds.show_help)
			hud.message("Thermik sichtbar %s" % ("an" if clouds.show_help else "aus"), 1.5)
	elif event.is_action_pressed("ballast_dump"):
		var pf := player.flight
		if pf.params.ballast() <= 0.5:
			hud.message("Kein Wasser an Bord", 1.5)
		else:
			pf.dumping = not pf.dumping
			hud.message("Wasser ablassen %s (%d kg an Bord)" % ["ein" if pf.dumping else "aus", roundi(pf.params.ballast())], 2.0)
	elif event.is_action_pressed("gear"):
		var pf := player.flight
		if not pf.params.gear_retractable:
			hud.message("Festes Fahrwerk", 1.5)
		elif pf.on_ground:
			hud.message("Am Boden bleibt das Rad draußen", 1.5)
		else:
			pf.gear_down = not pf.gear_down
			hud.message("Fahrwerk %s" % ("ausgefahren" if pf.gear_down else "eingefahren"), 1.5)
	elif event.is_action_pressed("release"):
		_release_or_relaunch()
	elif event.is_action_pressed("pee"):
		_press_bladder()
	elif event.is_action_pressed("wipe"):
		if player.player:
			extras.wipe()
	elif event.is_action_pressed("motor"):
		if player.player:
			hud.message(player.flight.toggle_motor(), 3.0)
	elif event.is_action_pressed("trim_set"):
		if player.player:
			player.player.handle_event(event)
			if not player.flight.on_ground:
				hud.message("Getrimmt auf %d km/h" % roundi(player.flight.trimmed_ias() * 3.6), 1.5)
	elif event.is_action_pressed("mc_up") or event.is_action_pressed("mc_down"):
		player.player.handle_event(event)
		hud.message("MacCready %.1f m/s" % player.player.mc, 1.2)
	else:
		if player and player.player:
			player.player.handle_event(event)
		camera.handle_event(event)


var _map_drag := -1.0            ## auf der großen Karte gezogene Strecke (Bildpunkte), -1 = keine Taste


## Maus auf der großen Karte: Mausrad zoomt um den Zeiger, Ziehen verschiebt, Klick wählt
## das Ziel, Rechtsklick hängt einen Punkt an die Strecke an. true = Ereignis verbraucht
func _map_mouse(event: InputEventMouse) -> bool:
	if player.player and player.player.mouse_stick:
		return false
	var at: Vector2 = event.position - map_big.get_global_rect().position
	var inside := Rect2(Vector2.ZERO, map_big.size).has_point(at)
	if event is InputEventMouseMotion:
		if _map_drag >= 0.0:
			_map_drag += event.relative.length()
			if _map_drag > 6.0:
				map_big.pan_by(event.relative)
		return true
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if mb.pressed and inside:
			map_big.zoom_at(at, 1.5 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.5)
		return true
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
		return true
	if mb.pressed:
		_map_drag = 0.0 if inside else -1.0
		return true
	var clicked := _map_drag >= 0.0 and _map_drag <= 6.0 and inside
	_map_drag = -1.0
	if not clicked:
		return true
	if race.active:
		hud.message("Im Rennen gibt die Aufgabe die Strecke vor", 2.0)
		return true
	var q := hud.nav.pick(map_big.to_world(at), 14.0 * map_big.meters_per_px, mb.button_index == MOUSE_BUTTON_RIGHT)
	hud.message(("Strecke: %s" % hud.nav.route_text()) if hud.nav.route.size() > 1 else "Ziel: %s" % q.name, 2.5)
	return true


## Thermikanzeige (3D-Säulen und Karte); im Rennen immer aus.
func _set_thermal_view(on: bool) -> void:
	on = on and not race.active
	clouds.show_help = on
	map_small.show_thermals = on
	map_big.show_thermals = on


## Wellenlage: Schlepp ins nächste kräftige Wellenband in Reichweite des Heimatplatzes.
## Die KI wird mit verteilt, alle mit Nase in den Wind.
func _tow_into_wave(hp: Vector2) -> void:
	var wv := field.wave
	var alt := wv.wave_bottom + 900.0
	# Die Welle steht im Lee des Teutoburger Waldes, nicht über dem Startplatz
	var rl := terrain.ridge_line
	hp = rl[int(rl.size() * 0.45)] + wv.u * 9000.0
	var best := hp
	var bw := -INF
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for k in 1500:
		var p := hp + Vector2(r.randf_range(-16000, 16000), r.randf_range(-16000, 16000))
		var gh := terrain.height_at(p.x, p.y)
		# hoch genug über Grund (über dem Rotor), lieber über flachem, tieferem Land
		var w := wv.w_at(Vector3(p.x, maxf(alt, gh + 1000.0) + 500.0, p.y)) - p.distance_to(hp) / 12000.0 - maxf(gh - 900.0, 0.0) / 400.0
		if w > bw:
			bw = w
			best = p
	var hdg := atan2(-wv.u.x, wv.u.y)
	var across := Vector2(-wv.u.y, wv.u.x)
	for i in gliders.size():
		var g := gliders[i]
		# Spieler in die Mitte des Bands, die KI abwechselnd links und rechts daneben
		var slot := float((i + 1) / 2) * (1.0 if i % 2 == 1 else -1.0)
		var p := best + across * slot * 500.0
		var a := maxf(alt, terrain.height_at(p.x, p.y) + 1000.0)
		g.place(Vector3(p.x, a + (0.0 if g == player else _rng.randf_range(-150.0, 250.0)), p.y), hdg, 100.0 / 3.6)
	hud.message("Schlepp in die Welle: ausgeklinkt im Steigband, Nase in den Wind", 5.0)


var _sky_test := false          ## Autotest hält den Himmelsblick ohne Taste


func _set_look(on: bool) -> void:
	if on == camera.is_looking():
		return
	camera.look_sensitivity = 0.004 * float(Settings.get_opt("mouse_sensitivity", 1.0))
	camera.set_look_hold(on)
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_restore_mouse_mode()


func _restore_mouse_mode() -> void:
	_update_mouse_mode()


## Mauszeiger: im Menü sichtbar, im Flug ausgeblendet (Maussteuerung und Umsehen: gefangen).
## Wird jedes Bild geprüft, damit kein Pfad den Zeiger versehentlich sichtbar lässt.
func _update_mouse_mode() -> void:
	var want := Input.MOUSE_MODE_VISIBLE
	if playing and not menu.visible and not (map_big.visible and not (player and player.player and player.player.mouse_stick) and not camera.is_looking()):
		var stick := player != null and player.player != null and (player.player.mouse_stick or player.player.mouse_landing)
		want = Input.MOUSE_MODE_CAPTURED if (stick or camera.is_looking()) else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _apply_labels() -> void:
	for g in gliders:
		g.show_label(_labels_on)
	world.show_labels(_labels_on)


func _resume() -> void:
	menu.visible = false
	get_tree().paused = false
	if player and player.player and player.player.mouse_stick:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Taste "Ausklinken": im Start ausklinken, am Heimatplatz stehend einen neuen Start anfordern
func _release_or_relaunch() -> void:
	if player.launch and player.launch.active():
		if player.launch.phase == Launch.Phase.READY:
			hud.message("Noch nicht eingehängt, gleich geht es los", 1.5)
		else:
			player.launch.release()
		return
	if not launcher.active():
		hud.message("Kein Start am Boden (Startart im Menü wählen)", 2.0)
		return
	var f := player.flight
	if f.params.motor and f.on_ground and str(cfg.get("launch", "")) == "self":
		hud.message("Eigenstart: Motor mit Taste %s anlassen" % Settings.key_for("motor"), 3.0)
		return
	if race.active and player.progress.get("started", false):
		hud.message("Schon abgeflogen: neuer Start nicht mehr möglich", 2.0)
	elif f.crashed or not f.on_ground or not f.stopped or not _at_home(player):
		hud.message("Neuer Start nur, wenn du am Heimatplatz stehst", 2.0)
	elif launcher.request_relaunch(player):
		hud.message("Neuer Start in %d s" % ceili(launcher.waiting_time(player)), 3.0)


## Flugschule: Übung starten (freier Flug ohne KI, ruhiges Wetter)
func start_lesson(lid: String) -> void:
	start_game({"mode": "free", "task": 0, "weather": "normal", "glider": Settings.get_opt("glider", "racer15"),
		"npcs": 0, "start_time": 13.0, "day_seed": 7, "launch": "air", "lesson": true})
	lesson = Lesson.make(lid)
	_lesson_done = false
	lesson.setup(self)
	hud.lesson = lesson
	_player_start = Transform3D(player.flight.basis, player.flight.position)
	camera.set_target(player)
	hud.message(lesson.title + ": " + lesson.brief, 14.0)
	_restore_mouse_mode()


## Beschriftung des Menüknopfs zum Zurücksetzen, "" = gerade nicht möglich. Nur im Menü, nicht
## auf einer Taste: Ein versehentlicher Druck hat sonst den ganzen Flug gekostet.
func reset_label() -> String:
	if not playing or player == null or crew_role == "passenger" or (is_mp() and race.active):
		return ""
	if lesson:
		return "Übung wiederholen"
	if gate_run.id != "":
		return "Zurück an den Start"
	return "Flugzeug zurücksetzen (Flug von vorn)"


func _reset_player() -> void:
	if lesson:
		start_lesson(lesson.id)   # Übung von vorn
		return
	var pos := _player_start.origin
	var fwd := -_player_start.basis.z
	if launcher.active() and str(cfg.get("launch", "")) == "self" and player.flight.params.motor:
		_park_self_launch(player, 0)
		if race.active:
			player.progress.merge({"next": 0, "started": false, "out": false, "finished": false, "best_dist": 0.0,
				"prev": Vector2(player.flight.position.x, player.flight.position.z)}, true)
		camera.set_target(player)
		hud.message("Zurück am Platz, Motor läuft an", 2.5)
		return
	if launcher.active():
		# Start am Boden: zurück an den Platz und neu starten
		if player.launch:
			player.launch.phase = Launch.Phase.DONE
			if player.launch.tug:
				player.launch.tug.release()
		player.flight.place_on_ground(pos, atan2(fwd.x, -fwd.z))
		player.recorder.reset(player.flight.position)
		player._landed_reported = true
		if race.active:
			player.progress.next = 0
			player.progress.started = false
			player.progress.out = false
			player.progress.finished = false
			player.progress.best_dist = 0.0
			player.progress.prev = Vector2(pos.x, pos.z)
		launcher.request_relaunch(player)
		camera.set_target(player)
		hud.message("Zurück am Platz, neuer Start in %d s" % ceili(launcher.waiting_time(player)), 2.5)
		return
	player.place(pos, atan2(fwd.x, -fwd.z), 95.0 / 3.6)
	low_pass.reset()
	gate_run.restart()
	if race.active:
		player.progress.next = 0
		player.progress.started = false
		player.progress.out = false
		player.progress.finished = false
		player.progress.best_dist = 0.0
		player.progress.prev = Vector2(pos.x, pos.z)
	camera.set_target(player)
	hud.message("Zurückgesetzt", 1.5)


# ------------------------------------------------------------------
# Ereignisse
# ------------------------------------------------------------------

## Wettbewerbstag zu Ende (alle im Ziel oder gelandet): Tagespunkte und Gesamtwertung
func _check_day_end() -> void:
	if _day_scored or race.task == null:
		return
	var me_done: bool = (player.progress.get("finished", false) and player.progress.get("landed", false)) \
		or player.progress.get("out", false) or player.flight.crashed
	if not (race.all_done() or (me_done and race.race_time > 5.0 * 3600.0)):
		return
	_day_scored = true
	var pts := race.day_points()
	Records.add_day(pts, race.task.name, "gp_serie" if race.gp else "serie")
	var rk := race.ranking()
	var place := rk.find(player) + 1
	hud.message("Tageswertung: Platz %d von %d, %d Punkte (Sieger %s mit %d)" % [place, rk.size(), int(pts.get(player.pilot_name, 0)), rk[0].pilot_name, int(pts.get(rk[0].pilot_name, 0))], 14.0)
	hud.message(Records.series_text(3, "gp_serie" if race.gp else "serie"), 14.0)


func _on_crash(g: Glider, reason: String) -> void:
	if g == player:
		hud.message(("Bruch: %s. Tab = anderen zuschauen" if is_mp() and race.active else "Bruch: %s. Esc, dann Eingabetaste = zurücksetzen") % reason, 8.0)
		hud.message("Beim Aufschlag: " + g.flight.crash_details, 8.0)
		_save_flight()
	else:
		hud.message("%s: %s" % [g.pilot_name, reason], 4.0)
	_net_say("%s: %s" % [g.pilot_name, reason])


func _on_landed(g: Glider) -> void:
	var p := Vector2(g.flight.position.x, g.flight.position.z)
	var af := terrain.nearest_airfield(p)
	var at_field := not af.is_empty() and p.distance_to(Vector2(af.pos.x, af.pos.z)) < 1200.0
	if g == player:
		if at_field:
			hud.message("Gelandet in %s. Gut gemacht!" % af.name, 8.0)
			if g.recorder.distance > 3000.0 and gate_run.id == "":
				hud.message("%s: Wo ging Zeit verloren? Flug ansehen" % Settings.key_for("menu"), 9.0)
		else:
			hud.message("Außenlandung nach %.1f km Flugstrecke. %s" % [g.recorder.distance / 1000.0, landing_verdict(g)], 10.0)
			hud.message("Taste %s: Rückholer rufen   ·   %s: Flugauswertung" % [Settings.key_for("radio"), Settings.key_for("menu")], 12.0)
		if gate_run.id != "":
			return               # Sportflug mit geschenkter Starthöhe: keine Strecke, keine Abzeichen
		if not race.active:
			if Records.submit_distance(g.recorder.max_dist_from_start / 1000.0, g.flight.params.type_name):
				hud.message("Neuer Rekord: größter Abstand vom Start!", 6.0)
			if g.recorder.distance > 5000.0:
				var fs := g.recorder.free_score()
				var place := Records.submit_free(fs, g.flight.params.type_name)
				hud.message("Freie Wertung: %.1f km frei%s, %.1f Punkte%s" % [float(fs.free_km),
					(" + " + str(fs.bonus)) if fs.bonus != "" else "", float(fs.points), ("  (Platz %d deiner Bestenliste)" % place) if place > 0 else ""], 10.0)
		# Leistungsabzeichen: eine im Ziel beendete Aufgabe zählt als Strecke bzw. Zielflug
		var tkm := 0.0
		if race.active and race.finish_valid(g):
			tkm = race.score_distance(g) / 1000.0
		for b in Badges.check_flight(g, tkm, tkm > 0.0):
			hud.message("Leistungsabzeichen erreicht: %s!" % b, 10.0)
			audio.cue([[784.0, 0.15], [988.0, 0.15], [1175.0, 0.15], [1568.0, 0.5]])
		_save_flight()
	else:
		hud.message("%s ist %s gelandet" % [g.pilot_name, ("in " + str(af.name)) if at_field else "außen"], 3.0)
	_net_say("%s ist %s gelandet" % [g.pilot_name, ("in " + str(af.name)) if at_field else "außen"])


## Bewertung einer Außenlandung: Feld (Bewuchs, Gefälle in Landerichtung) und Wind
func landing_verdict(g: Glider) -> String:
	var f := g.flight
	var p := Vector2(f.position.x, f.position.z)
	var dir := Vector2(f.forward().x, f.forward().z).normalized()
	var fr := terrain.field_rating(p.x, p.y, dir)
	var wind := weather.wind_2d(f.position.y)
	var head := -wind.dot(dir)
	var notes: Array[String] = [str(fr.name)]
	var q: float = fr.suit
	if float(fr.slope) < -0.03:
		notes.append("bergab gelandet")
	elif float(fr.slope) > 0.04:
		notes.append("bergauf, kurzer Ausrollweg")
	if head < -2.0:
		notes.append("mit Rückenwind")
		q -= 0.25
	elif head > 2.0:
		notes.append("gegen den Wind")
	var verdict := "Saubere Außenlandung" if q > 0.7 else ("Geglückt, aber holprig" if q > 0.4 else "Schaden am Flugzeug")
	return "%s (%s)." % [verdict, ", ".join(notes)]


func _on_race_message(text: String, g: Glider) -> void:
	if g == player or text.contains("Ziel") or text.contains("Abflug"):
		hud.message(text, 4.0 if g == player else 2.5)
	if g == player:
		# Signalton: Wendepunkt bzw. Abflug zweitönig, Ziel dreitönig
		if text.contains(" im Ziel"):
			audio.cue([[880.0, 0.15], [0.0, 0.05], [1175.0, 0.15], [0.0, 0.05], [1568.0, 0.4]])
		elif text.contains("Wendepunkt") or text.contains("Gebiet") or text.contains(": Abflug"):
			audio.cue([[880.0, 0.15], [0.0, 0.05], [1175.0, 0.3]])
	if (text.contains("Ziel") or text.contains("Abflug")) and not text.begins_with("Abflug zu hoch"):
		_net_say(text)


## Mehrspieler: Meldung über eigene Flugzeuge (Spieler, beim Host auch KI) an alle
func _net_say(text: String) -> void:
	if is_mp():
		net_game.say(text)


# ------------------------------------------------------------------
# Mehrspieler
# ------------------------------------------------------------------

## Host: Flug für alle starten. Startplätze und Thermik gehen an die Clients.
func start_mp_host() -> void:
	if not Net.hosting:
		return
	var st := Net.settings
	var ids := Net.players.keys()
	ids.sort()
	# Doppelsitzer: wer "hinten bei X" gewählt hat und X fliegt einen Doppelsitzer, bekommt
	# kein eigenes Flugzeug (höchstens eine Person hinten)
	var crew := {}
	for id in ids:
		var seat := int(Net.players[id].get("seat", 0))
		if seat != 0 and Net.players.has(seat) and GliderParams.by_id(str(Net.players[seat].glider)).seats > 1 \
				and int(Net.players[seat].get("seat", 0)) == 0 and not crew.values().has(seat):
			crew[id] = seat
	var slots: Array = []
	for id in ids:
		if crew.has(id):
			continue
		var p: Dictionary = Net.players[id]
		var nm := str(p.name)
		for pid in crew.keys():
			if int(crew[pid]) == id:
				nm += " + " + str(Net.players[pid].name)
		slots.append({"peer": id, "name": nm, "color": p.color, "glider": p.glider, "ballast": p.ballast})
	var me: Dictionary = Net.players[1]
	var c := {"mode": st.get("mode", "free"), "task": int(st.get("task", 0)), "weather": st.get("weather", "normal"),
		"day_seed": int(st.get("day_seed", 1)), "course": bool(st.get("course", false)), "npcs": int(st.get("npcs", 0)), "start_time": float(st.get("start_time", 11.5)),
		"time_scale": float(st.get("time_scale", 2.0)), "thermal_view": bool(st.get("thermal_view", true)),
		"launch": str(st.get("launch", "tow")), "collisions": bool(st.get("collisions", true)), "season": int(st.get("season", 1)),
		"task_def": tasks[clampi(int(st.get("task", 0)), 0, tasks.size() - 1)].def if st.get("mode", "free") != "free" else {},
		"glider": me.glider, "ballast": me.ballast, "mp": {"slots": slots, "crew": crew}}
	start_game(c)
	var places := {}
	for g in gliders:
		var fwd := g.flight.forward()
		places[g.net_id] = [g.flight.position, atan2(fwd.x, -fwd.z), maxf(g.flight.ias, 90.0 / 3.6)]
	c["places"] = places
	Net.host_start(c, field.snapshot())
	_restore_mouse_mode()


func _on_mp_start_received(c: Dictionary, thermals: PackedFloat64Array) -> void:
	start_game(c)
	field.apply_snapshot(thermals)
	_restore_mouse_mode()


## Zurück in die Lobby (Host über das Menü, Clients auf Nachricht des Hosts)
func mp_back_to_lobby() -> void:
	if Net.hosting:
		Net.host_back_to_lobby()
	if net_game:
		net_game.stop()
	playing = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show_lobby()


func mp_leave() -> void:
	Net.leave()
	_after_mp("")


func _on_session_ended(reason: String) -> void:
	_after_mp(reason)


func _after_mp(reason: String) -> void:
	if net_game:
		net_game.stop()
	if cfg.has("mp"):
		playing = false
		_start_background()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if reason != "":
		menu.show_lobby()
		menu.lobby_status(reason)
	else:
		menu.show_menu(false)


func _on_finished(g: Glider) -> void:
	if g == player:
		var t := race.task_time(g)
		hud.message("ZIEL! Zeit %s, Rang %d. Jetzt in %s landen (Fahrwerk!)" % [RaceManager.fmt_time(t), race.rank_of(g), race.goal_field().get("name", "")], 10.0)
		if Records.submit_time(race.task.name, t, g.flight.params.type_name):
			hud.message("Neue persönliche Bestzeit!", 8.0)
		_save_flight()


func _save_flight() -> void:
	if Settings.frozen:
		return
	DirAccess.make_dir_recursive_absolute("user://flights")
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	player.recorder.save("user://flights/flug_%s.igc" % stamp, "Spieler", player.flight.params.type_name)


# ------------------------------------------------------------------
# Spielstände
# ------------------------------------------------------------------

## Warum gerade nicht gespeichert werden kann ("" = es geht)
func save_blocker() -> String:
	if not playing or player == null:
		return "Kein laufender Flug"
	if is_mp() or Net.active:
		return "Im Mehrspieler gibt es keine Spielstände"
	if lesson != null:
		return "In der Flugschule gibt es keine Spielstände"
	if launcher.busy():
		return "Während der Starts am Boden kann nicht gespeichert werden (warten, bis alle in der Luft sind)"
	return ""


const _PC_SKIP := ["rudder_assist", "pitch_assist", "flare_assist", "mouse_landing", "invert_pitch", "mouse_sensitivity", "sticky",
	"assist_strength", "joy", "ext_input", "input_blocked"]

## Laufendes Spiel in einen Platz schreiben (slot "" = neuer Platz). Gibt den Platz zurück, "" bei Fehler.
func save_game(slot: String = "", title: String = "") -> String:
	if save_blocker() != "":
		return ""
	if slot == "":
		slot = SaveGame.new_slot()
	var c := cfg.duplicate(true)
	if race.task and race.task.custom:
		c["task_def"] = race.task.def
	var gs := []
	for g in gliders:
		var d := {
			"id": g.net_id,
			"flight": SaveGame.capture(g.flight, ["ext_force"]),
			"ballast": g.flight.params.ballast(),
			"progress": g.progress.duplicate(true),
			"landed_reported": g._landed_reported,
			"relights": int(g.get_meta("relights", 0)),
			"recorder": SaveGame.capture(g.recorder),
		}
		if g.ai:
			d["ai"] = SaveGame.capture(g.ai)
			d["ap"] = SaveGame.capture(g.ai.ap)
			d["ai_target"] = g.ai._target.id if g.ai._target != null else -1
		if g.player:
			d["pc"] = SaveGame.capture(g.player, _PC_SKIP)
		gs.append(d)
	var info := "%s, %s" % [weather.time_string(), player.flight.params.type_name]
	if race.active and race.task:
		var pr := player.progress
		if pr.get("finished", false):
			info += ", im Ziel"
		elif pr.get("started", false):
			info += ", abgeflogen, Wendepunkt %d" % int(pr.get("next", 0))
		else:
			info += ", vor dem Abflug"
		info += ", Platz %d von %d" % [race.rank_of(player), gliders.size()]
	else:
		info += ", %.0f km geflogen" % (player.recorder.distance / 1000.0)
	if title == "":
		title = ("%s: %s" % ["Grand Prix" if race.gp else "Rennen", race.task.name]) if race.active and race.task else "Freier Streckenflug"
	var data := {
		"title": title,
		"info": info,
		"cfg": c,
		"time_of_day": weather.time_of_day,
		"field": field.snapshot(),
		"field_time": field._time,
		"field_next_id": field._next_id,
		"field_target": field.target_count,
		"field_areas": field._areas.keys(),
		"race": {"race_time": race.race_time, "gate_delay": race.gate_delay, "gp": race.gp,
			"relight": race.relight, "active": race.active},
		"launch_kind": launcher.kind,
		"launch_clock": launcher.clock,
		"day_scored": _day_scored,
		"route": hud.nav.route.duplicate(true),
		"nav": hud.nav.state(),
		"computer": hud.comp.state(),
		"airspace": terrain.airspace.state(),
		"gate_run": gate_run.state() if gate_run.id != "" else [],
		"bladder": bladder.state(),
		"player_start": _player_start,
		"extras": extras.state(),
		"gliders": gs,
	}
	return slot if SaveGame.write(slot, data) else ""


## Spielstand laden: Welt aus der Startkonfiguration neu aufbauen, dann den Zustand übernehmen
func load_game(slot: String) -> bool:
	var data := SaveGame.read(slot)
	if data.is_empty():
		hud.message("Spielstand nicht lesbar", 3.0)
		return false
	if Net.active:
		hud.message("Erst den Mehrspieler verlassen", 3.0)
		return false
	start_game(data.cfg)
	weather.time_of_day = float(data.time_of_day)
	field.hold = true
	field._areas.clear()
	field._area_list.clear()
	for k in data.field_areas:
		field._areas[k] = true
		field._area_list.append(k)
	field.apply_snapshot(data.field)
	field._time = float(data.field_time)
	field._next_id = int(data.field_next_id)
	field.target_count = int(data.field_target)
	var rd: Dictionary = data.race
	race.race_time = float(rd.race_time)
	if (data.get("bladder", []) as Array).size() == 3:
		bladder.set_state(data.bladder)
	if gate_run.id != "" and (data.get("gate_run", []) as Array).size() >= 5:
		gate_run.set_state(data.gate_run)
	race.gate_delay = float(rd.gate_delay)
	race.gp = bool(rd.gp)
	race.relight = bool(rd.relight)
	race.active = bool(rd.active) and race.task != null
	if str(data.launch_kind) != "":
		launcher.drop_pending(float(data.launch_clock))
	var by_id := {}
	for th in field.thermals:
		by_id[th.id] = th
	for d in data.gliders:
		var g: Glider = null
		for x in gliders:
			if x.net_id == str(d.id):
				g = x
		if g == null:
			continue
		g.launch = null
		g.flight.ext_force_fn = Callable()
		g.flight.ext_force = Vector3.ZERO
		g.flight.params.set_ballast(float(d.ballast))
		SaveGame.restore(g.flight, d.flight)
		g.progress = (d.progress as Dictionary).duplicate(true)
		g._landed_reported = bool(d.landed_reported)
		g.set_meta("relights", int(d.relights))
		SaveGame.restore(g.recorder, d.recorder)
		if g.ai and d.has("ai"):
			SaveGame.restore(g.ai, d.ai)
			SaveGame.restore(g.ai.ap, d.ap)
			g.ai._target = by_id.get(int(d.ai_target), null)
			g.ai.others = gliders
		if g.player and d.has("pc"):
			SaveGame.restore(g.player, d.pc)
		g._sync()
	field.hold = false
	_day_scored = bool(data.day_scored)
	_player_start = data.player_start
	hud.fc.reset()
	hud.nav.route = (data.get("route", []) as Array).duplicate(true)
	hud.nav.set_state(data.get("nav", {}))
	if race.task != null and not data.has("nav"):
		hud.nav.mode = "tsk"
	hud.comp.set_state(data.get("computer", {}))
	if data.has("airspace"):
		terrain.airspace.set_state(data.airspace)
	extras.set_state(data.get("extras", {}))
	lx.view = hud.nav.mode
	world.update_forest(player.flight.position, true)
	camera.set_target(player)
	_update_track()
	hud.message("Spielstand geladen: %s (%s)" % [data.title, data.info], 5.0)
	_restore_mouse_mode()
	return true


func quick_save() -> void:
	var why := save_blocker()
	if why != "":
		hud.message(why, 3.0)
		return
	if save_game(SaveGame.QUICK, "") != "":
		hud.message("Schnell gespeichert (F9 lädt)", 2.0)
	else:
		hud.message("Speichern fehlgeschlagen", 3.0)


# ------------------------------------------------------------------
# Automatischer Kurztest (Start mit --autotest): fliegt einige Sekunden,
# speichert Bildschirmfotos und beendet sich.
# ------------------------------------------------------------------

func _auto_test() -> void:
	var args := OS.get_cmdline_user_args()
	Settings.frozen = not args.is_empty()      # Testläufe: Einstellungen, Bestwerte und Flüge bleiben unberührt
	Records.frozen = Settings.frozen
	if args.has("--briefshot"):
		await get_tree().create_timer(1.0).timeout
		menu._open_briefing()
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png("user://autotest_briefing.png")
		get_tree().quit()
		return
	if args.has("--lobbyshot"):
		# Spielsuche zeigen, dann beitreten und die Lobby fotografieren
		menu.show_lobby()
		await get_tree().create_timer(3.5).timeout
		get_viewport().get_texture().get_image().save_png("user://autotest_lobby_browse.png")
		Net.join("127.0.0.1", {"name": "Gast", "color": 2, "glider": "club"})
		await get_tree().create_timer(2.0).timeout
		get_viewport().get_texture().get_image().save_png("user://autotest_lobby_room.png")
		Net.set_my_info({"ready": true})
		await get_tree().create_timer(6.0).timeout
		get_viewport().get_texture().get_image().save_png("user://autotest_mp_flight.png")
		Net.leave()
		get_tree().quit()
		return
	for a in args:
		if a.begins_with("--auto-race="):
			_auto_race(a.substr(12).split(","))
			return
		if a.begins_with("--lesson-test="):
			_lesson_test(a.substr(14))
			return
		if a.begins_with("--play-test="):
			_play_test(a.substr(12))
			return
		if a == "--save-test":
			_save_test()
			return
	if args.has("--editorshot"):
		await get_tree().create_timer(1.0).timeout
		var hp := Vector2(terrain.airfields[0].pos.x, terrain.airfields[0].pos.z)
		menu.open_editor({"name": "Test", "kind": "aat", "min_time": 9000.0, "tps": [[hp.x + 25000, hp.y - 20000, "A", 15000.0], [hp.x - 20000, hp.y - 25000, "B", 12000.0], [hp.x - 15000, hp.y + 20000, "C", 15000.0]]})
		var ed: TaskEditor = get_tree().root.find_children("*", "TaskEditor", true, false)[0]
		ed._search.text = "burg "
		ed._on_search("burg ")
		ed._show_hit(0)
		await get_tree().create_timer(0.8).timeout
		get_viewport().get_texture().get_image().save_png("user://autotest_editor.png")
		get_tree().quit()
		return
	if args.has("--menushot"):
		if args.has("--menusport"):
			menu.select_sport(1)
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png("user://autotest_menu.png")
		get_tree().quit()
		return
	for a in args:
		if a == "--mp-host" or a.begins_with("--mp-join"):
			_mp_autotest(args)
			return
	if not args.has("--autotest"):
		return
	var mode := "race" if args.has("--race") or args.has("--ridge") else "free"
	var task_idx := 1
	var wx := "normal"
	if args.has("--ridge"):
		# Hangflugstrecke mit ihrem Wetter
		for i in tasks.size():
			if tasks[i].ridge_line.size() > 1:
				task_idx = i
				wx = tasks[i].weather_hint
	var st := 13.0
	var launch := "air"
	var out := "autotest_"           # --out=name: eigene Bildnamen, damit mehrere Läufe nebeneinander gehen
	var kind := "racer15"
	var sport := ""
	var speed := 100.0
	for a in args:
		if a.begins_with("--out="):
			out = a.substr(6) + "_"
		if a.begins_with("--glider="):
			kind = a.substr(9)
		if a.begins_with("--sport="):
			sport = a.substr(8)
		if a.begins_with("--speed="):
			speed = float(a.substr(8))
		if a.begins_with("--gfx="):
			Settings.options["gfx_quality"] = int(a.substr(6))
			apply_graphics()
		if a.begins_with("--look="):
			Settings.options["gfx_look"] = int(a.substr(7))
			apply_graphics()
		if a.begins_with("--view="):
			Settings.options["view_km"] = float(a.substr(7))
			apply_graphics()
		if a.begins_with("--launch="):
			launch = a.substr(9)
		if a.begins_with("--weather="):
			wx = a.substr(10)
		elif a.begins_with("--task="):
			task_idx = int(a.substr(7))
		elif a.begins_with("--time="):
			st = float(a.substr(7))
	start_game({"mode": mode, "task": task_idx, "weather": wx, "glider": kind, "npcs": 8, "start_time": st, "launch": launch, "sport": sport})
	if args.has("--ridge"):
		mode = "ridge"
	if args.has("--circle"):
		# Spieler kreist im nächsten Bart (Thermikassistent, Windschätzung sichtbar)
		var th := field.nearest_thermal(player.flight.position)
		th.age = th.life * 0.4
		var c := th.center_at(player.flight.position.y, weather)
		player.flight.reset(Vector3(c.x + 60.0, player.flight.position.y, c.y), 0.0, 90.0 / 3.6)
		var ap := Autopilot.new(player.flight)
		ap.target_ias = 88.0 / 3.6
		ap.target_bank = deg_to_rad(38.0)
		player.test_autopilot = ap
	# nebenher arbeitet jemand am Rechner: Tastendrücke gehören nicht in den Bildlauf
	get_window().set_flag(Window.FLAG_NO_FOCUS, true)
	get_viewport().set_disable_input(true)
	var shots := [["chase", 3.0], ["cockpit", 2.0], ["free", 2.0], ["map", 1.5]]
	if args.has("--circle"):
		shots = [["chase", 45.0], ["cockpit", 1.0]]
	if launch != "air":
		shots = [["chase", 4.0], ["chase", 14.0], ["chase", 12.0], ["cockpit", 6.0], ["free", 1.0], ["map", 1.0]]
	for a in args:
		# --at=<Ort>,<Höhe über Grund>,<Kurs>: Bildschirmfotos an einem beliebigen Ort der Karte
		if a.begins_with("--at="):
			var w := a.substr(5).split(",")
			var lm := terrain.find_landmark(w[0].replace("_", " "))
			if not lm.is_empty():
				var hd := deg_to_rad(float(w[2]))
				var q: Vector3 = lm.pos - Vector3(sin(hd), 0, -cos(hd)) * float(w[1]) * 2.2
				player.place(Vector3(q.x, maxf(terrain.height_at(q.x, q.z), lm.pos.y) + float(w[1]), q.z), hd, speed / 3.6)
			if speed > 130.0 and player.player:
				player.player.trim_now()
				world.update_forest(player.flight.position, true)
		if a.begins_with("--pos="):          # x,z,Höhe über Grund,Kurs
			var w := a.substr(6).split(",")
			var gh := terrain.height_at(float(w[0]), float(w[1]))
			player.place(Vector3(float(w[0]), gh + float(w[2]), float(w[1])), deg_to_rad(float(w[3])), speed / 3.6)
			world.update_forest(player.flight.position, true)
		if a.begins_with("--nav="):
			for n in a.substr(6).split(","):
				var lm := terrain.find_landmark(n.replace("_", " "))
				if not lm.is_empty():
					hud.nav.append({"name": n.replace("_", " "), "pos": Vector2(lm.pos.x, lm.pos.z), "elev": float(lm.pos.y), "field": false})
		if a.begins_with("--zoom="):
			map_big.zoom = float(a.substr(7))
		if a.begins_with("--shots="):
			shots = []
			for q in a.substr(8).split(","):
				shots.append([q.get_slice(":", 0), float(q.get_slice(":", 1))])
	if args.has("--sky"):
		_sky_test = true
		camera.sky_look = true
	if args.has("--help-panel"):
		hud.show_help = true
	if args.has("--approach"):
		# kurzer Endteil am Heimatplatz, Rad und Klappen draußen; dazu volle Blase und volle Tüte
		var af := terrain.home_field()
		var hd := deg_to_rad(float(af.heading))
		player.place(af.pos - Vector3(sin(hd), 0.0, -cos(hd)) * 560.0 + Vector3.UP * 24.0, hd, 95.0 / 3.6)
		player.flight.gear_down = true
		player.flight.gear_pos = 1.0
		player.flight.cmd_airbrake = 0.4
		bladder.level = 1.0
		bladder.nerves = 0.5
		bladder.bag = 0.8
	if args.has("--flightmenu") or args.has("--settingsmenu"):
		menu.show_menu(true)
		if args.has("--settingsmenu"):
			menu._main.visible = false
			menu._settings.visible = true
			await get_tree().process_frame
			await get_tree().process_frame
			var sc: ScrollContainer = menu._settings.find_children("*", "ScrollContainer", true, false)[0]
			sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value) - 1700
	if args.has("--thermals"):
		# Thermikanzeige einschalten (im Rennen bleibt sie gesperrt)
		_set_thermal_view(true)
		print("Thermikanzeige: ", clouds.show_help)
	if args.has("--long"):
		Engine.time_scale = 4.0
		shots = [["chase", 45.0], ["free", 30.0], ["map", 1.0]]
	if args.has("--lxsheet"):
		await _lx_sheet(out)
		get_tree().quit()
		return
	for a in args:
		if a.begins_with("--lxsize="):
			lx.cfg.size = int(a.substr(9))
		elif a.begins_with("--lxpage="):          # z. B. info:3 oder apt:0:air
			var q := a.substr(9).split(":")
			lx.view = q[0]
			lx.sub[q[0]] = int(q[1])
			if q.size() > 2:
				lx._open(q[2])
		elif a.begins_with("--mapzoom="):
			map_big.zoom = float(a.substr(10))
	if args.has("--soundcheck"):
		# Aussetzer im Fahrtgeräusch zählen: schnell und tief über das Land, wie in echt
		var s0 := audio._wind_pb.get_skips()
		var s1 := audio._vario_pb.get_skips()
		var top := 0.0
		var t0 := Time.get_ticks_msec()
		var tl := t0
		var last := s0
		while Time.get_ticks_msec() - t0 < 20000:
			await get_tree().process_frame
			top = maxf(top, player.flight.ias)
			var now := Time.get_ticks_msec()
			if audio._wind_pb.get_skips() != last or now - tl > 60:
				print("  %.2f s: Bild %d ms, Aussetzer %d / %d, frei %d" % [(now - t0) / 1000.0, now - tl, audio._wind_pb.get_skips() - s0, audio._vario_pb.get_skips() - s1, audio._wind_pb.get_frames_available()])
				last = audio._wind_pb.get_skips()
			tl = now
		print("Tonaussetzer in 20 s: Fahrt %d, Vario %d, bis %d km/h" % [audio._wind_pb.get_skips() - s0, audio._vario_pb.get_skips() - s1, roundi(top * 3.6)])
		get_tree().quit()
		return
	for s in shots:
		match s[0]:
			"ground":
				camera.mode = CameraRig.Mode.GROUND
				camera._stand = Vector3.INF
				camera.set_target(player)
			"field", "hangar", "winch":     # Leben am Platz aus der Nähe
				var c2 := Camera3D.new()
				add_child(c2)
				c2.fov = 55.0
				c2.far = 30000.0
				var hf := terrain.home_field()
				var hp := Vector2(hf.pos.x, hf.pos.z)
				var d2 := extras.life._dir
				var n2 := Vector2(-d2.y, d2.x)
				var at := hp - d2 * 425.0 - n2 * 62.0
				var to := hp - d2 * 440.0
				if s[0] == "hangar":
					var hb := Basis(Vector3.UP, -deg_to_rad(float(hf.heading)))
					var q1 := hb * Vector3(95, 0, 75)
					var q2 := hb * Vector3(140, 0, 30)
					at = hp + Vector2(q1.x, q1.z)
					to = hp + Vector2(q2.x, q2.z)
				elif s[0] == "winch":
					var wp := launcher.winch_point(0)
					to = Vector2(wp.x, wp.z)
					at = to - d2 * 18.0 + n2 * 14.0
				c2.position = Vector3(at.x, terrain.height_at(at.x, at.y) + 4.0, at.y)
				c2.look_at(Vector3(to.x, terrain.height_at(to.x, to.y) + 1.0, to.y))
				c2.make_current()
			"crew":              # Außenlandung: Rückholer kommt
				camera.mode = CameraRig.Mode.CHASE
				camera.set_target(player)
				player.flight.place_on_ground(player.flight.position, deg_to_rad(player.flight.heading_deg()))
				print("RÜCKHOLER: ", extras.life.call_crew())
				await get_tree().create_timer(46.0).timeout
				print("RÜCKHOLER Zustand: ", extras.life.crew_state)
			"radio":             # Funkmenü offen
				camera.mode = CameraRig.Mode.COCKPIT
				camera.set_target(player)
				var ev := InputEventAction.new()
				ev.action = "radio"
				ev.pressed = true
				print("FUNK Menü: ", extras.radio.handle(ev), " Punkte: ", extras.radio.options().map(func(o: Array) -> String: return o[0]))
			"replay":            # Wiederholung ab 2 s nach dem Start des Flugs, danach zurück ins Spiel
				var n0 := player.flight.position
				var ok := extras.replay.start()
				await get_tree().create_timer(2.0, true).timeout
				get_viewport().get_texture().get_image().save_png("user://%sreplay.png" % out)
				print("REPLAY gestartet %s, t=%.1f, Doppelgänger %d, eigenes Flugzeug steht: %s" % [ok, extras.replay.t, extras.replay._puppets.size(), n0.distance_to(player.flight.position) < 1.5])
				extras.replay.stop()
				_resume()
				print("REPLAY beendet, spielt weiter: ", playing and not get_tree().paused)
			"cockpit":
				camera.mode = CameraRig.Mode.COCKPIT
				camera.set_target(player)
			"free":
				camera.mode = CameraRig.Mode.FREE
				camera.set_target(gliders[mini(3, gliders.size() - 1)])
			"map":
				camera.mode = CameraRig.Mode.CHASE
				camera.set_target(player)
				map_big.visible = true
		var fr0 := Engine.get_frames_drawn()
		var ms0 := Time.get_ticks_msec()
		await get_tree().create_timer(float(s[1])).timeout
		print("FPS %s: %.0f" % [s[0], (Engine.get_frames_drawn() - fr0) * 1000.0 / maxf(Time.get_ticks_msec() - ms0, 1.0)])
		var img := get_viewport().get_texture().get_image()
		var path := "user://%s%s%s.png" % [out, (mode + "_" + s[0]) if out == "autotest_" else "%d_%s" % [shots.find(s), s[0]], ("_" + launch + str(shots.find(s))) if launch != "air" and out == "autotest_" else ""]
		img.save_png(path)
		print("Bild gespeichert: ", ProjectSettings.globalize_path(path))
	if args.has("--analysis"):
		if args.has("--demo"):
			PlayChecks.demo_flight(self)
		get_tree().paused = true
		menu.show_menu(true)
		menu._open_analysis()
		await get_tree().create_timer(0.5, true).timeout
		get_viewport().get_texture().get_image().save_png("user://autotest_analysis.png")
	var near_n := 0
	for th in field.thermals_near(Vector2(player.flight.position.x, player.flight.position.z), 15000.0):
		near_n += 1 if th.cloud_envelope() > 0.1 else 0
	print("Autotest: Bärte %d, aktive Fläche %d km², Wolken im Umkreis von 15 km: %d, Basis %d m, blau %s" % [field.thermals.size(), int(field.active_area() / 1e6), near_n, int(weather.cloud_base), weather.blue_day])
	print("Autotest: Schauer %d, Wolkenschatten %d, Überentwicklung %.2f" % [field.showers.size(), field.shadows.size(), weather.spread])
	print("Autotest: Spieler Höhe %.0f m, Fahrt %.0f km/h, KI-Zustände:" % [player.flight.position.y, player.flight.ias * 3.6])
	for g in gliders:
		if g.ai:
			print("  %s: %s  h=%.0f" % [g.pilot_name, g.ai.status, g.flight.position.y])
	get_tree().quit()


## Alle Seiten und Menüs des Streckenflugrechners auf ein Blatt (user://<name>lx.png)
func _lx_sheet(out: String) -> void:
	lx.map.opts.fai = true
	lx.map.opts.opt = true
	Engine.time_scale = 8.0
	await get_tree().create_timer(40.0 if race.active else 200.0).timeout
	Engine.time_scale = 1.0
	if race.active:          # so tun, als wäre der Abflug schon geschehen
		player.progress.started = true
		player.progress.next = 1
		player.progress.start_t = race.race_time
	hud.comp._opt_t = 0.0
	await get_tree().create_timer(1.0).timeout
	for q in hud.fc.wind_layers:
		print("Wind Stufe %d: gemessen %s, wahr %s" % [q, hud.fc.wind_layers[q], weather.wind_2d(q * 300.0 + 150.0)])
	var shots: Array = []
	for v in ["apt", "tsk", "tp"]:
		for q in 6:
			shots.append([v, q, ""])
	for q in 4:
		shots.append(["stat", q, ""])
	for q in 3:
		shots.append(["info", q, ""])
	shots.append(["near", 0, ""])
	for m in ["main", "apt", "wp", "glide", "map", "dev", "task"]:
		shots.append(["apt" if m != "task" else "tsk", 0, m])
	var w := int(ceilf(lx.area().x)) + 8
	var h := int(ceilf(lx.area().y)) + 8
	var sheet := Image.create(w * 11, h * 3, false, Image.FORMAT_RGB8)
	lx.cfg.auto_circle = false
	for i in shots.size():
		lx._close()
		lx.view = shots[i][0]
		lx.sub[lx.view] = shots[i][1]
		if lx._nav_view():
			hud.nav.set_mode(lx.view)
		if shots[i][2] != "":
			lx._open(shots[i][2])
		lx._side_t = 0.0
		lx._hist_t = 0.0
		await get_tree().create_timer(0.7).timeout
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var f := float(img.get_width()) / get_viewport().get_visible_rect().size.x
		img = img.get_region(Rect2i((lx.position * f).floor(), (lx.size * f).ceil()))
		img.resize(w - 8, h - 8, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(0, 0, w - 8, h - 8), Vector2i((i % 11) * w, (i / 11) * h))
	sheet.save_png("user://%slx.png" % out)


# ------------------------------------------------------------------
# Mehrspieler-Selbsttest: zwei Prozesse auf einem Rechner
#   godot --path . -- --mp-host [--mp-race] [--mp-seconds=40]
#   godot --path . -- --mp-join=127.0.0.1 [--mp-seconds=40]
# Beide geben alle 5 s (gleiche Wanduhr) Positionen aus, zum Vergleichen.
# ------------------------------------------------------------------

func _mp_autotest(args: PackedStringArray) -> void:
	var secs := 40.0
	for a in args:
		if a.begins_with("--mp-seconds="):
			secs = float(a.substr(13))
	if args.has("--mp-host"):
		Net.host({"name": "Hosti", "color": 0, "glider": "trainer2" if args.has("--mp-crew") else ("motor18" if args.has("--mp-self") else "racer15")})
		var st := {"mode": "race" if args.has("--mp-race") else "free", "task": 1, "weather": "normal", "day_seed": 4242,
			"npcs": 3, "start_time": 12.0, "thermal_view": true, "time_scale": 2.0,
			"launch": "tow" if args.has("--mp-tow") else ("winch" if args.has("--mp-winch") else ("self" if args.has("--mp-self") else "air"))}
		if args.has("--mp-custom"):
			# eigene Aufgabe (wie aus dem Editor), muss beim Client ankommen, obwohl er sie nicht kennt
			var hp := Vector2(terrain.airfields[0].pos.x, terrain.airfields[0].pos.z)
			var tdef := {"name": "MP-Probe", "kind": "racing", "tps": [[hp.x + 18000.0, hp.y + 3000.0, "Ost", 0.0], [hp.x + 6000.0, hp.y + 20000.0, "Süd", 0.0]]}
			var tk := Task.from_def(terrain, tdef)
			tasks.append(tk)
			st.task = tasks.size() - 1
			st.mode = "gp"
		Net.set_settings(st)
		var t0 := Time.get_ticks_msec()
		while not (Net.players.size() >= 2 and Net.all_ready()):
			await get_tree().create_timer(0.2, true).timeout
			if Time.get_ticks_msec() - t0 > 30000:
				print("MPTEST host: kein Client bereit")
				get_tree().quit(1)
				return
		print("MPTEST host: Spieler ", Net.players)
		start_mp_host()
	else:
		var ip := "127.0.0.1"
		for a in args:
			if a.begins_with("--mp-join="):
				ip = a.substr(10)
		Net.join(ip, {"name": "Clienta", "color": 1, "glider": "motor18" if args.has("--mp-self") else "club"})
		var t0 := Time.get_ticks_msec()
		while Net.players.is_empty():
			await get_tree().create_timer(0.2, true).timeout
			if Time.get_ticks_msec() - t0 > 20000:
				print("MPTEST client: keine Verbindung")
				get_tree().quit(1)
				return
		Net.set_my_info({"ready": true, "seat": 1 if args.has("--mp-crew") else 0})
		while not is_mp():
			await get_tree().create_timer(0.1, true).timeout
			if Time.get_ticks_msec() - t0 > 40000:
				print("MPTEST client: kein Start")
				get_tree().quit(1)
				return
	var who := "host" if Net.hosting else "client"
	print("MPTEST %s: Flug läuft, %d Flugzeuge, ich = %s, Rolle %s, Aufgabe %s, GP %s, Start %s" % [who, gliders.size(), player.net_id, crew_role,
		race.task.name if race.task else "-", race.gp, launcher.kind])
	if crew_role == "passenger":
		# Steuer übernehmen, 4 s rechts rollen, dann loslassen
		get_tree().create_timer(5.0).timeout.connect(func() -> void:
			Net.send_to("ctrl_req", {"peer": Net.my_id()}, crew_partner)
			_crew_fake = PackedFloat32Array([0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0]))
		get_tree().create_timer(9.0).timeout.connect(func() -> void:
			_crew_fake = PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
	if crew_role != "":
		for k in 6:
			get_tree().create_timer(3.0 + k * 2.0).timeout.connect(func() -> void:
				print("MPCREW %s t=%d steuert=%s Querlage=%d" % [who, 3 + k * 2, crew_name(crew_ctrl), roundi(rad_to_deg(player.flight.bank()))]))
	if Net.hosting:
		# Chat und Meldung testen
		await get_tree().create_timer(2.0, true).timeout
		Net.send_event("chat", {"n": "Hosti", "t": "Hallo"})
	var end := Time.get_unix_time_from_system() + secs
	while Time.get_unix_time_from_system() < end:
		var now := Time.get_unix_time_from_system()
		var nxt := ceilf((now + 0.2) / 10.0) * 10.0
		await get_tree().create_timer(maxf(nxt - now, 0.05), true).timeout
		var line := "MPTEST %s t=%d race=%.1f tod=%.3f th=%d idsum=%d |" % [who, int(nxt) % 1000, race.race_time, weather.time_of_day,
			field.thermals.size(), _id_sum()]
		var ord := net_game.gliders
		for g in ord:
			line += " %s(%s)=%.0f,%.0f,%.0f%s%s" % [g.net_id, "R" if g.remote else "L", g.flight.position.x, g.flight.position.y,
				g.flight.position.z, " st" if g.progress.get("started", false) else "", (" L%d" % g.net_launch) if g.remote and g.net_launch > 0 else ""]
		print(line)
	print("MPTEST %s: fertig" % who)
	if not Net.hosting:
		Net.leave()
	await get_tree().create_timer(1.0, true).timeout
	get_tree().quit()


func _id_sum() -> int:
	var s := 0
	for th in field.thermals:
		s += th.id
	return s


# ------------------------------------------------------------------
# Flugschule automatisch durchfliegen (Test): ein "Schüler" fliegt jede Übung nach Lehrbuch
#   godot --headless --path . -- --lesson-test=all   (oder eine ID, z. B. trudeln)
# ------------------------------------------------------------------

var _bot := {}

## Schneller als Echtzeit, aber mit unverändertem Physik-Zeitschritt (1/120 s): mehr Schritte
## pro Sekunde statt größerer Schritte, damit Seil, Autopilot und KI genauso rechnen wie im Spiel
func _fast_forward(f: float) -> void:
	Engine.time_scale = f
	Engine.physics_ticks_per_second = roundi(120.0 * f)
	Engine.max_physics_steps_per_frame = maxi(16, roundi(16.0 * f))


func _lesson_test(which: String) -> void:
	var ids: Array = []
	for l in Lesson.LIST:
		if which == "all" or which == l[0]:
			ids.append(l[0])
	_fast_forward(8.0)
	for lid in ids:
		start_lesson(lid)
		_fast_forward(8.0)      # start_game setzt den Zeitraffer zurück
		_bot = {"phase": 0, "ap": Autopilot.new(player.flight), "ai": AIPilot.new(player.flight, AIPilot.personality("expert"), field, terrain, 5)}
		var ai: AIPilot = _bot.ai
		ai.others = [player]
		match lid:
			"platzrunde":
				ai.land_at(terrain.airfields[0])
			"aussen":
				ai._begin_landing()
			"thermik":
				ai.set_goal(Vector2(player.flight.position.x, player.flight.position.z) + Vector2(40000, 0))
		player.test_hook = _bot_step
		var t0 := Time.get_ticks_msec()
		while not _lesson_done and lesson.t < 700.0:
			await get_tree().physics_frame
		print("LEKTION %-12s %-16s %5.0f s  %s" % [lid, lesson.state, lesson.t, lesson.result])
		player.test_hook = Callable()
	_fast_forward(1.0)
	get_tree().quit()


func _bot_step(dt: float) -> void:
	var f := player.flight
	var ap: Autopilot = _bot.ap
	var ai: AIPilot = _bot.ai
	match lesson.id:
		"fahrt":
			ap.target_ias = 90.0 / 3.6
			ap.update(dt)
		"kurve":
			ap.target_ias = 90.0 / 3.6
			ap.target_bank = deg_to_rad(30.0)
			ap.update(dt)
		"abriss":
			if _bot.phase == 0:
				# langsam werden (etwa 2 km/h pro Sekunde), bis die Strömung abreißt
				ap.target_ias = maxf(f.ias - 0.6, 15.0)
				ap.target_bank = 0.0
				ap.update(dt)
				if f.ias < 70.0 / 3.6:
					f.cmd_elevator = 1.0
				if f.stall > 0.5 and f.ias < 75.0 / 3.6:
					_bot.phase = 1
					ap.reset_integrators()
			else:
				ap.target_ias = 95.0 / 3.6
				ap.target_bank = 0.0
				ap.update(dt)
		"trudeln":
			if _bot.phase == 0:
				f.cmd_elevator = 1.0
				f.cmd_rudder = 1.0 if f.stall > 0.3 else 0.0
				f.cmd_aileron = 0.0
				if lesson._spin_turn > 360.0:
					_bot.phase = 1
			elif _bot.phase == 1:
				f.cmd_rudder = -1.0
				f.cmd_elevator = -0.4
				f.cmd_aileron = 0.0
				if not f.spinning:
					_bot.phase = 2
					ap.reset_integrators()
			else:
				ap.target_ias = 120.0 / 3.6
				ap.target_bank = 0.0
				ap.update(dt)
		"seilriss", "winde":
			if player.launch and player.launch.active():
				player.launch.auto = true
			else:
				# wie gelehrt: nachdrücken, Fahrt halten; tief geradeaus landen, hoch umkehren
				# zum Platz (gegen den Wind landen wäre besser, für den Test reicht der Platz)
				if not _bot.has("fail_agl"):
					ap.reset_integrators()   # sonst gilt noch die Sollfahrt aus dem Stand vor dem Start
					# umkehren nur, wenn der Platz im Gleitflug sicher erreichbar ist (Gleitzahl ~15 mit Kurve)
					var hp0: Vector3 = terrain.airfields[0].pos
					var dist := Vector2(hp0.x - f.position.x, hp0.z - f.position.z).length()
					_bot.fail_agl = f.agl if f.agl * 15.0 > dist + 600.0 else 0.0
				ap.target_bank = 0.0
				if float(_bot.fail_agl) > 100.0 and f.agl > 40.0:
					var hp: Vector3 = terrain.airfields[0].pos
					var to := Vector2(hp.x - f.position.x, hp.z - f.position.z)
					if to.length() > 400.0:
						ap.target_bank = ap.bank_for_heading(rad_to_deg(atan2(to.x, -to.y)), 35.0)
				ap.target_ias = 95.0 / 3.6
				ap.target_airbrake = 0.0 if f.agl > 60.0 else 0.6
				ap.target_vs = -maxf(f.agl * 0.3, 0.3) if f.agl < 10.0 else NAN
				if f.on_ground:
					ap.target_airbrake = 1.0
				ap.update(dt)
		_:
			ai.update(dt)


# ------------------------------------------------------------------
# Gesamtsimulation: ein ganzer Wettbewerbstag im echten Spielablauf, alle Flugzeuge KI
#   godot --headless --path . -- --auto-race=<race|gp|free>,<Aufgabe>,<tow|winch|air>,<Minuten>[,<Wetter>,<Tag>]
# ------------------------------------------------------------------

func _auto_race(a: PackedStringArray) -> void:
	var mode := a[0] if a.size() > 0 else "race"
	var tidx := int(a[1]) if a.size() > 1 else 0
	var lk := a[2] if a.size() > 2 else "tow"
	var minutes := float(a[3]) if a.size() > 3 else 180.0
	var wx := a[4] if a.size() > 4 else "normal"
	var day := int(a[5]) if a.size() > 5 else 1
	var c := {"mode": mode, "task": tidx, "weather": wx, "glider": "racer15", "npcs": 7, "start_time": 11.0,
		"day_seed": day, "launch": lk, "player_ai": true, "collisions": true}
	start_game(c)
	var t0 := Time.get_ticks_msec()
	print("AUTO %s, Aufgabe %s, Start %s, Wetter %s/%d, %d Flugzeuge" % [mode, race.task.name if race.task else "-", lk, wx, day, gliders.size()])
	race.message.connect(func(t: String, _g: Glider) -> void: print("  [%s] %s" % [RaceManager.fmt_time(race.race_time), t]))
	launcher.message.connect(func(t: String, g: Glider) -> void:
		if t.contains("Sollbruch") or t.contains("ausgeklinkt:") or t.contains("Bruch"):
			print("  [Start] %s: %s" % [g.pilot_name, t]))
	for g in gliders:
		g.crashed.connect(func(gg: Glider, r: String) -> void: print("  [%s] BRUCH %s: %s (%s)" % [RaceManager.fmt_time(race.race_time), gg.pilot_name, r, gg.flight.crash_details]))
		g.landed.connect(func(gg: Glider) -> void:
			var p := Vector2(gg.flight.position.x, gg.flight.position.z)
			var fr := terrain.field_rating(p.x, p.y, Vector2.UP)
			var af := terrain.nearest_airfield(p)
			print("  [%s] gelandet %s: %s (%s)%s" % [RaceManager.fmt_time(race.race_time), gg.pilot_name,
				"Flugplatz " + str(af.name) if p.distance_to(Vector2(af.pos.x, af.pos.z)) < 1200.0 else "außen", fr.name, " BAUCH" if gg.flight.belly else ""]))
	_fast_forward(8.0)
	var elapsed := 0.0
	var trace := OS.get_environment("TRACE_LAUNCH") != ""
	while elapsed < minutes * 60.0:
		if trace and elapsed < 200.0:
			await get_tree().create_timer(1.0).timeout
			elapsed += 1.0
			for g in gliders:
				var l := g.launch
				if l and l.phase == Launch.Phase.ACTIVE:
					var f := g.flight
					print("    T%3d %-12s agl=%4.0f ias=%3.0f pitch=%4.0f bank=%4.0f T=%3d%% ws=%.1f auto=%s ap_p=%.2f elev=%.2f" % [roundi(elapsed), g.pilot_name.substr(0, 12), f.agl, f.ias * 3.6, rad_to_deg(f.pitch()), rad_to_deg(f.bank()), roundi(l.tension / l.weak_link * 100.0), l.winch_speed, l.auto, l.ap.target_pitch if l.ap else -1.0, f.elevator])
			continue
		await get_tree().create_timer(30.0).timeout   # Spielzeit (der Zeitgeber läuft mit dem Zeitraffer)
		elapsed += 30.0
		if race.active and _day_scored:
			break
		if mode == "free" and elapsed > minutes * 60.0 * 0.98:
			break
	_fast_forward(1.0)
	print("AUTO Ende nach %s Spielzeit (Rechenzeit %d s)" % [RaceManager.fmt_time(elapsed), (Time.get_ticks_msec() - t0) / 1000])
	if race.active:
		var pts := race.day_points()
		for g in race.ranking():
			var pr := g.progress
			print("   %-26s %-10s %6.1f km  Landung %-6s  %4d P   %s" % [g.pilot_name,
				"Ziel " + RaceManager.fmt_time(race.task_time(g)) if pr.get("finished", false) else ("außen" if pr.get("out", false) else ("Bruch" if g.flight.crashed else "unterwegs")),
				race.score_distance(g) / 1000.0, str(pr.get("land", "")), int(pts.get(g.pilot_name, 0)), g.ai.status if g.ai else ""])
		print("AUTO alle fertig: %s, Tag gewertet: %s" % [race.all_done(), _day_scored])
	else:
		for g in gliders:
			var fs := g.recorder.free_score() if g.recorder.points.size() > 10 else {"points": 0.0, "free_km": 0.0}
			print("   %-26s frei %.1f km, %.1f P, %s" % [g.pilot_name, float(fs.free_km), float(fs.points), g.ai.status if g.ai else ""])
	get_tree().quit()


# ------------------------------------------------------------------
# Test der Spielstände (Start mit --save-test): Rennen mit Schlepp, nach den Starts
# speichern, weiterfliegen, laden und vergleichen.
#   godot --headless --path . -- --save-test
# ------------------------------------------------------------------

func _save_test() -> void:
	var ok := true
	start_game({"mode": "race", "task": 0, "weather": "normal", "glider": "motor18", "npcs": 5, "start_time": 11.0,
		"day_seed": 3, "launch": "tow", "player_ai": true, "collisions": true})
	var b0 := save_blocker()
	print("SAVE Sperre während der Starts: '%s'" % b0)
	ok = ok and b0 != ""
	_fast_forward(8.0)
	var waited := 0.0
	while launcher.busy() and waited < 900.0:
		await get_tree().create_timer(10.0).timeout
		waited += 10.0
	await get_tree().create_timer(240.0).timeout
	_fast_forward(1.0)
	# Motorzustand und Route müssen den Spielstand überstehen
	player.flight.motor_fuel = 3.25
	player.flight.motor_time = 42.0
	player.flight.motor_dead = true
	hud.nav.pick(Vector2(player.flight.position.x + 9000.0, player.flight.position.z), 10.0, false)
	var goal: Vector2 = hud.nav.route[0].pos
	var slot := save_game("", "Testspeicher")
	print("SAVE Platz '%s' nach %.0f s Startphase" % [slot, waited])
	ok = ok and slot != ""
	var ref := {}
	for g in gliders:
		ref[g.net_id] = [g.flight.position, g.flight.velocity, g.progress.get("next", 0), g.recorder.points.size(), g.ai.state if g.ai else -1]
	var tod := weather.time_of_day
	var rt := race.race_time
	var nth := field.thermals.size()
	_fast_forward(8.0)
	await get_tree().create_timer(120.0).timeout
	_fast_forward(1.0)
	ok = load_game(slot) and ok
	var pf := player.flight
	var motor_ok := pf.motor_fuel == 3.25 and pf.motor_time == 42.0 and pf.motor_dead and hud.nav.route.size() == 1 and (hud.nav.route[0].pos as Vector2).distance_to(goal) < 1.0
	print("SAVE Motor und Route erhalten: %s" % motor_ok)
	ok = ok and motor_ok
	var maxd := 0.0
	for g in gliders:
		var r: Array = ref[g.net_id]
		maxd = maxf(maxd, g.flight.position.distance_to(r[0]))
		if g.progress.get("next", 0) != r[2] or g.recorder.points.size() != r[3] or (g.ai and g.ai.state != r[4]):
			print("SAVE Abweichung bei %s" % g.pilot_name)
			ok = false
	print("SAVE geladen: größte Positionsabweichung %.3f m, Uhrzeit %.4f/%.4f, Rennzeit %.1f/%.1f, Bärte %d/%d" % [maxd, weather.time_of_day, tod, race.race_time, rt, field.thermals.size(), nth])
	ok = ok and maxd < 0.01 and absf(weather.time_of_day - tod) < 1e-4 and absf(race.race_time - rt) < 0.01 and field.thermals.size() == nth
	ok = ok and not launcher.busy() and launcher.active()
	# nach dem Laden weiterfliegen: keine Fehler, keine Brüche durch den Ladevorgang
	var crashes := 0
	for g in gliders:
		g.crashed.connect(func(_g: Glider, _r: String) -> void: crashes += 1)
	_fast_forward(8.0)
	await get_tree().create_timer(300.0).timeout
	_fast_forward(1.0)
	print("SAVE nach dem Laden 5 min weiter: %d Brüche, Rennzeit %s" % [crashes, RaceManager.fmt_time(race.race_time)])
	ok = ok and crashes == 0
	SaveGame.remove(slot)
	print("SAVE TEST %s" % ("OK" if ok else "FEHLER"))
	get_tree().quit()
