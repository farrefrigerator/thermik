extends Node
## Autoload "Settings": Tastenbelegung (frei konfigurierbar) und Optionen.
## Gespeichert in user://settings.cfg

const PATH := "user://settings.cfg"

## [Aktion, Beschriftung, Standardtasten]
const ACTIONS := [
	["pitch_down", "Höhenruder: Nase runter (drücken)", [KEY_W]],
	["pitch_up", "Höhenruder: Nase hoch (ziehen)", [KEY_S]],
	["roll_left", "Querruder links", [KEY_A]],
	["roll_right", "Querruder rechts", [KEY_D]],
	["yaw_left", "Seitenruder links", [KEY_Q]],
	["yaw_right", "Seitenruder rechts", [KEY_E]],
	["trim_set", "Austrimmen: hält die gerade geflogene Fahrt", [KEY_T]],
	["trim_fwd", "Trimmung vorn (schneller)", [KEY_F]],
	["trim_back", "Trimmung hinten (langsamer)", [KEY_G]],
	["stick_center", "Knüppel mittig (bei \"Knüppel bleibt stehen\")", [KEY_COMMA]],
	["mouse_stick", "Maussteuerung ein/aus", [KEY_J]],
	["control", "Doppelsitzer: Steuer übernehmen bzw. übergeben", [KEY_PERIOD]],
	["brake_out", "Bremsklappen: tippen = aus/ein, halten = stufenlos aus", [KEY_B]],
	["brake_in", "Bremsklappen stufenlos einfahren (halten)", [KEY_V]],
	["gear", "Fahrwerk ein-/ausfahren", [KEY_U]],
	["wheel_brake", "Radbremse (halten)", [KEY_P]],
	["release", "Ausklinken (Winde, Schlepp) bzw. am Platz: neuer Start", [KEY_O]],
	["motor", "Motor (Eigenstarter): ausfahren und anlassen, abstellen und einfahren", [KEY_Z]],
	["flap_neg", "Wölbklappe Richtung negativ (schnell)", [KEY_UP]],
	["flap_pos", "Wölbklappe Richtung positiv (langsam)", [KEY_DOWN]],
	["mc_up", "MacCready erhöhen", [KEY_PAGEUP]],
	["mc_down", "MacCready verringern", [KEY_PAGEDOWN]],
	["ballast_dump", "Wasserballast ablassen ein/aus", [KEY_K]],
	["wipe", "Mückenputzer: Flügelnasen säubern", [KEY_9]],
	["radio", "Funk: Funkspruch auswählen und senden", [KEY_0]],
	["thermal_help", "Thermik sichtbar machen (nur freier Streckenflug)", [KEY_H]],
	["map", "Karte groß/klein (Klick = Ziel, Rechtsklick = anhängen)", [KEY_M]],
	["nav_next", "Ziel: nächster Platz im Gleitbereich (weiter drücken)", [KEY_Y]],
	["nav_mode", "Rechner: nächste Hauptseite (MODE), im Menü zurück", [KEY_2]],
	["nav_up", "Rechner: Unterseite, Auswahl oder Wert auf", [KEY_3]],
	["nav_down", "Rechner: Unterseite, Auswahl oder Wert ab", [KEY_4]],
	["nav_ok", "Rechner: Menü öffnen, Auswahl ausführen", [KEY_5]],
	["nav_zoom_in", "Rechner: Karte näher", [KEY_6]],
	["nav_zoom_out", "Rechner: Karte weiter", [KEY_7]],
	["nav_size", "Rechner: normal, groß, nur Karte", [KEY_8]],
	["track", "Flugspur ein/aus", [KEY_L]],
	["labels", "Namen der Flugzeuge ein/aus", [KEY_N]],
	["camera", "Kamera wechseln", [KEY_C]],
	["look", "Umsehen: halten und Maus bewegen (loslassen = zurück)", [KEY_ALT]],
	["sky_look", "In den Himmel schauen: halten (Wolken, Bärte finden)", [KEY_SPACE]],
	["cam_target", "Freie Kamera: nächstes Flugzeug", [KEY_TAB]],
	["cam_human", "Kamera: nächster Mitspieler bzw. zurück zu mir", [KEY_I]],
	["pee", "Für kleine Piloten: in die Tüte pinkeln, nochmal = Tüte abwerfen", [KEY_1]],
	["pause", "Pause", [KEY_BACKSPACE]],
	["time_warp", "Zeitraffer 1x / 2x / 4x", [KEY_X]],
	["quicksave", "Schnellspeichern", [KEY_F5]],
	["quickload", "Schnellladen", [KEY_F9]],
	["help", "Tastenbelegung zeigen/verbergen", [KEY_R]],
	["menu", "Menü (dort auch: Flugzeug zurücksetzen)", [KEY_ESCAPE]],
]

## Tastenbelegung nach Themen, in der Reihenfolge, in der man sie im Flug sucht. Jede Zeile:
## [Aktionen (zusammengehörige teilen sich eine Zeile), kurze Beschriftung].
## Die Tests achten darauf, dass jede Aktion genau einmal vorkommt.
const GROUPS := [
	["Steuern", [
		[["pitch_down", "pitch_up"], "Nase runter / hoch, abfangen"],
		[["roll_left", "roll_right"], "Querruder links / rechts"],
		[["yaw_left", "yaw_right"], "Seitenruder links / rechts"],
		[["trim_set"], "Austrimmen (Fahrt halten)"],
		[["trim_fwd", "trim_back"], "Trimmen schnell / langsam"],
		[["stick_center"], "Knüppel mittig"],
		[["mouse_stick"], "Maussteuerung"],
		[["control"], "Doppelsitzer: Steuer übergeben"],
	]],
	["Start und Landung", [
		[["brake_out"], "Bremsklappen aus (halten)"],
		[["brake_in"], "Bremsklappen ein (halten)"],
		[["gear"], "Fahrwerk"],
		[["wheel_brake"], "Radbremse (halten)"],
		[["release"], "Ausklinken / neuer Start"],
		[["motor"], "Motor (Eigenstarter)"],
	]],
	["Streckenflug", [
		[["flap_neg", "flap_pos"], "Wölbklappe schnell / langsam"],
		[["mc_up", "mc_down"], "Sollfahrt (MacCready) + / -"],
		[["ballast_dump"], "Wasserballast ablassen"],
		[["wipe"], "Mückenputzer"],
		[["thermal_help"], "Thermik sichtbar machen"],
	]],
	["Funk", [
		[["radio"], "Funkspruch auswählen (dann Ziffer)"],
	]],
	["Karte und Ziel", [
		[["map"], "Große Karte (Klick = Ziel)"],
		[["nav_next"], "Nächster Platz als Ziel"],
		[["track"], "Flugspur"],
		[["labels"], "Namen der Flugzeuge"],
	]],
	["Streckenflugrechner", [
		[["nav_mode"], "Hauptseite (MODE) / zurück"],
		[["nav_up", "nav_down"], "Unterseite, Auswahl, Wert"],
		[["nav_ok"], "Menü / OK"],
		[["nav_zoom_in", "nav_zoom_out"], "Karte näher / weiter"],
		[["nav_size"], "Normal, groß, nur Karte"],
	]],
	["Sicht", [
		[["camera"], "Kamera wechseln"],
		[["look"], "Umsehen (halten + Maus)"],
		[["sky_look"], "Himmelsblick (halten)"],
		[["cam_target"], "Nächstes Flugzeug"],
		[["cam_human"], "Nächster Mitspieler / ich"],
	]],
	["Pilot", [
		[["pee"], "Pinkeln / Tüte abwerfen"],
	]],
	["Spiel", [
		[["pause"], "Pause"],
		[["time_warp"], "Zeitraffer"],
		[["quicksave", "quickload"], "Schnell speichern / laden"],
		[["help"], "Diese Übersicht"],
		[["menu"], "Menü, Flugzeug zurücksetzen"],
	]],
]


static func label_for(action: String) -> String:
	for a in ACTIONS:
		if a[0] == action:
			return a[1]
	return action

var options := {
	"glider": "racer15",
	"weather": "normal",
	"npc_count": 8,
	"rudder_assist": true,
	"pitch_assist": true,
	"flare_assist": true,      ## Abfanghilfe für die Tastatur (und die Maus im Endteil)
	"bladder": true,           ## Gag: Blase des Piloten
	"mouse_landing": false,    ## im Endteil übernimmt Maus oder Touchpad den Knüppel
	"ballast": 0.0,
	"stf_tone": true,
	"wind_exact": false,
	"realism": 1,
	"thermal_view_allowed": true,
	"master_volume": 0.8,
	"vario_volume": 0.8,
	"wind_volume": 0.6,
	"fx_volume": 0.7,
	"vario_sink_tone": true,
	"show_labels": true,
	"mouse_sensitivity": 1.0,
	"invert_pitch": false,
	"start_time": 11.5,
	"time_scale": 2.0,
	"world_seed": 4,
	"cloud_shadows": true,
	"fov": 70.0,
	"gfx_quality": 2,
	"place_names": 1,         ## Namen in der Landschaft: 0 wenige, 1 normal, 2 viele
	"gfx_look": 1,            ## Grafikstil: 0 klassisch, 1 Low-Poly
	"camera_effects": true,
	"sticky_stick": false,
	"rudder_assist_strength": 1.0,
	"joy": {},
	"season": 1,
	"collisions": true,
	"flarm_sound": true,
	"view_km": 40.0,
	"ui_scale": 1.0,          ## Menü und Anzeigen zusätzlich größer oder kleiner (wachsen ohnehin mit dem Fenster)
	"render_auto": true,      ## 3D-Auflösung bei großen Fenstern begrenzen (flüssiger)
	"fps_limit": 0,
	"show_fps": true,
	"motor_faults": true,     ## Motor kann das Anspringen verweigern
	"hud_full": false,        ## ausführlicher Textkasten in der Außenansicht
	"launch": "tow",
	"launch_assist": true,
	"mp_name": "",
	"mp_color": 0,
	"mp_ip": "",
	"mp_recent": [],
	"airspace": true,         ## Lufträume anzeigen und vor dem Einflug warnen
	"quick_clearance": false, ## Freigabe im Rechner sofort, ohne Funkverkehr (nicht im Rennen)
	"race_airspace": true,    ## Rennen: Lufträume gelten, der Kurs ist nicht pauschal freigegeben
	"day_course": true,       ## Wetter im Tagesverlauf: Schirmbewölkung und Front können vorkommen
	"wing_soil": true,        ## Mücken und Nässe wirken auf das Flugzeug
	"obstacle_warn": true,    ## Warnung vor Stromleitungen voraus
	"ghost": true,            ## auf Tiefflug- und Rennstrecken fliegt die eigene Bestzeit mit
	"radio_text": true,       ## Funksprüche und Menü als Text
	"radio_chatter": true,    ## Funk der anderen am Platz und auf Strecke
	"radio_voice": true,      ## Funk wird gesprochen (sonst nur Text)
	"cockpit_3d": true,       ## Instrumente im Brett statt als Einblendung
	"field_life": true,       ## Leute, Autos und Betrieb am Startplatz
	"lx": {},                 ## Streckenflugrechner: Größe, Felder, Karte (siehe LxNav.cfg)
}

var _keys := {}


func _ready() -> void:
	for a in ACTIONS:
		_keys[a[0]] = (a[2] as Array).duplicate()
	load_settings()
	apply_input_map()


func apply_input_map() -> void:
	for a in ACTIONS:
		var name: String = a[0]
		if not InputMap.has_action(name):
			InputMap.add_action(name, 0.2)
		InputMap.action_erase_events(name)
		for k in _keys.get(name, []):
			if int(k) <= JOY_BASE:
				# Joystick-Taste (gespeichert als JOY_BASE - Nummer)
				var jb := InputEventJoypadButton.new()
				jb.button_index = JOY_BASE - int(k)
				InputMap.action_add_event(name, jb)
				continue
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(name, ev)


const JOY_BASE := -1000
const KEY_NAMES := {"Up": "↑", "Down": "↓", "Left": "←", "Right": "→", "PageUp": "Bild↑", "PageDown": "Bild↓",
	"Space": "Leertaste", "Backspace": "Rücktaste", "Escape": "Esc", "Comma": ",", "Period": ".", "Option": "Alt",
	"Enter": "Eingabe", "Minus": "-", "Plus": "+", "Shift": "Umschalt", "Ctrl": "Strg", "Delete": "Entf", "Insert": "Einfg",
	"Home": "Pos1", "End": "Ende"}


func key_for(action: String) -> String:
	var ks: Array = _keys.get(action, [])
	if ks.is_empty():
		return "—"
	if int(ks[0]) <= JOY_BASE:
		return "Joystick-Taste %d" % (JOY_BASE - int(ks[0]))
	# Gespeichert ist die Lage der Taste (US-Belegung), angezeigt wird, was auf der Tastatur steht
	var label := DisplayServer.keyboard_get_label_from_physical(int(ks[0]) as Key) if DisplayServer.get_name() != "headless" else int(ks[0])
	var t := OS.get_keycode_string(label if label != 0 else int(ks[0]))
	return KEY_NAMES.get(t, t)


## Liegt die Taste schon auf einer anderen Aktion?
func _in_use(keycode: int, except: String) -> bool:
	for k in _keys.keys():
		if k != except and (_keys[k] as Array).has(keycode):
			return true
	return false


func rebind(action: String, keycode: int) -> void:
	# Taste ggf. von anderer Aktion lösen, damit keine Doppelbelegung entsteht
	for a in _keys.keys():
		var arr: Array = _keys[a]
		arr.erase(keycode)
	_keys[action] = [keycode]
	apply_input_map()
	save_settings()


func reset_keys() -> void:
	for a in ACTIONS:
		_keys[a[0]] = (a[2] as Array).duplicate()
	apply_input_map()
	save_settings()


func get_opt(key: String, default: Variant = null) -> Variant:
	return options.get(key, default)


func set_opt(key: String, value: Variant) -> void:
	options[key] = value
	save_settings()


## Selbsttests und Bildaufnahmen verstellen Optionen, sollen aber nichts davon speichern
var frozen := false


func save_settings() -> void:
	if frozen:
		return
	var cf := ConfigFile.new()
	for k in options.keys():
		cf.set_value("options", k, options[k])
	for k in _keys.keys():
		cf.set_value("keys", k, _keys[k])
	cf.save(PATH)


func load_settings(path := PATH) -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	for k in options.keys():
		if cf.has_section_key("options", k):
			options[k] = cf.get_value("options", k)
	for k in _keys.keys():
		if cf.has_section_key("keys", k):
			var v: Variant = cf.get_value("keys", k)
			if v is Array:
				_keys[k] = v
	# Früher setzte R das Flugzeug zurück und F1 zeigte die Tasten. Zurücksetzen gibt es nur
	# noch im Menü, R zeigt die Tasten, sofern dort nichts Eigenes liegt.
	if cf.has_section_key("keys", "reset"):
		if _keys["help"] == [KEY_F1] and not _in_use(KEY_R, "help"):
			_keys["help"] = [KEY_R]
	# Neue Aktion auf einer Taste, die schon selbst belegt wurde: dann bleibt die neue frei
	if cf.has_section("keys") and not cf.has_section_key("keys", "pee") and _in_use(KEY_1, "pee"):
		_keys["pee"] = []
	for a in ACTIONS:
		if a[0] in ["wipe", "radio"] and cf.has_section("keys") and not cf.has_section_key("keys", a[0]) and _in_use(int(a[2][0]), a[0]):
			_keys[a[0]] = []
		if str(a[0]).begins_with("nav_") and a[0] != "nav_next" and cf.has_section("keys") and not cf.has_section_key("keys", a[0]) \
				and _in_use(int(a[2][0]), a[0]):
			_keys[a[0]] = []
	# Einstellungen von vor dem Himmelsblick: dort lag die Pause auf der Leertaste.
	# Eine selbst gewählte Belegung der Leertaste bleibt, der Himmelsblick ist dann frei.
	if cf.has_section("keys") and not cf.has_section_key("keys", "sky_look"):
		if _keys["pause"] == [KEY_SPACE]:
			_keys["pause"] = [KEY_BACKSPACE]
		for k in _keys.keys():
			if k != "sky_look" and (_keys[k] as Array).has(KEY_SPACE):
				_keys["sky_look"] = []
			if k != "pause" and (_keys[k] as Array).has(KEY_BACKSPACE):
				_keys["pause"] = []
