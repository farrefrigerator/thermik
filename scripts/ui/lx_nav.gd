class_name LxNav
extends Control
## Streckenflugrechner im Bildschirm unten rechts, aufgebaut und bedient wie ein LX80xx/90xx
## (LXNAV-Handbuch V8/V9): Hauptseiten Info, Near, Statistik, Platz, Wendepunkt, Aufgabe mit
## Unterseiten, frei belegbaren Zahlenfeldern, Endanflugsymbol, Zentrierhilfe, Seitenansicht,
## FLARM-Radar und Menü. Gerechnet wird in SoaringComputer und Navigator.
## Alle Maße in Geräteeinheiten (300 x 470), k ist die Vergrößerung.

const W := 300.0
const H := 470.0
const SX := 9.0                    ## Bildschirm: linker und oberer Rand, Breite, Höhe
const SY := 9.0
const SW := 282.0
const SH := 418.0
const HEAD := 21.0
const ROW := 33.0
const VIEWS := ["info", "near", "stat", "apt", "tp", "tsk"]
const VIEW_NAMES := {"info": "INFO", "near": "NEAR", "stat": "STATISTIK", "apt": "PLATZ", "tp": "WP", "tsk": "AUFG"}
const PAGES := {"info": 4, "near": 1, "stat": 4, "apt": 6, "tp": 6, "tsk": 6}
const CIRCLE_PAGE := 5
const BUTTONS := [["nav_mode", "MODE"], ["nav_up", "▲"], ["nav_down", "▼"], ["nav_ok", "MENÜ"], ["nav_zoom_in", "+"], ["nav_zoom_out", "–"]]
const BOX_DEFAULT := {
	"nav0": ["thermal", "brg", "dis", "alt", "reqe", "e"],
	"nav1": ["netto", "trk", "gs", "agl", "opt", "stf", "thermal", "brg", "dis", "alt", "reqe", "e"],
	"nav2": ["dis", "arr", "reqe"],
	"nav3": ["alt", "agl", "oat", "wind", "ete", "eta"],
	"nav4": ["dis", "brg", "arr", "ete", "eta", "towind"],
	"nav5": ["varm", "thermal", "gain", "alt", "mc", "revt"],
	"tsk0": ["thermal", "brg", "dis", "tdis", "reqe", "e"],
	"tsk1": ["tspeed", "ttime", "v60", "trest", "tdelta", "tvreq", "thermal", "brg", "dis", "tdis", "reqe", "mcreq"],
	"tsk2": ["tdis", "arr", "reqe"],
	"tsk3": ["alt", "agl", "oat", "wind", "ete", "eta"],
	"tsk4": ["tdis", "tspeed", "ttime"],
	"tsk5": ["varm", "thermal", "gain", "alt", "mc", "revt"],
}
const MENU_TIME := 15.0
const GREEN := Color(0.45, 1.0, 0.5)
const DIM := Color(0.62, 0.7, 0.76)
const AMBER := Color(1.0, 0.8, 0.3)

signal say(text: String)           ## kurze Meldung ins Bild
signal beep(seq: Array)
signal ask_clearance(a: Dictionary)   ## Freigabe über Funk erbitten

var map: MapView
var comp: SoaringComputer
var nav: Navigator
var air: Airspace
var glider: Glider
var gliders: Array[Glider] = []
var cfg := {"size": 0, "auto_circle": true, "voice": false, "sort": 0, "mc_off": 0.0, "bugs": 0.0, "reserve": 200.0, "air_day": 1, "boxes": {}, "map": {}}
var k := 1.0
var view := "apt"
var sub := {}                      ## Hauptseite -> Unterseite
var sel := 0                       ## Auswahl in Listen
var menu: Array[String] = []       ## offene Menüebenen
var msel := 0
var adj := false                   ## Wert wird verstellt
var layout := false                ## Felder belegen
var lsel := 0
var ledit := false
var radar_km := 5.0
var in_race := false

var _o: Control                    ## Zeichenebene über der Karte
var _font: Font
var _menu_t := 0.0
var _circ_off := false             ## Kreisflugseite für diesen Aufwind weggeblättert
var _was_circ := false
var _side := {}
var _side_t := 0.0
var _hist := []
var _hist_t := 0.0
var _mpp := 0.0


func setup(m: MapView) -> void:
	map = m
	_font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	var saved: Dictionary = Settings.get_opt("lx", {})
	for q in saved:
		if cfg.has(q) and typeof(cfg[q]) == typeof(saved[q]):
			cfg[q] = saved[q].duplicate(true) if saved[q] is Dictionary else saved[q]
	add_child(map)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for q in cfg.map:
		if map.opts.has(q):
			map.opts[q] = cfg.map[q]
	_o = Control.new()
	_o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_o)
	_o.draw.connect(_draw_screen)


## Neuer Flug
func bind(c: SoaringComputer, g: Glider, gs: Array[Glider], in_task: bool) -> void:
	comp = c
	nav = c.nav
	glider = g
	gliders = gs
	map.comp = c
	nav.bugs = float(cfg.bugs)
	nav.reserve = float(cfg.reserve)
	air = c.terrain.airspace
	air.day = int(cfg.air_day)
	in_race = in_task
	if in_task:
		nav.set_mode("tsk")
	view = nav.mode
	menu.clear()
	layout = false
	_circ_off = false
	_hist = []
	_side = {}


func save() -> void:
	cfg.map = map.opts.duplicate()
	Settings.set_opt("lx", cfg.duplicate(true))


func on() -> bool:
	return int(cfg.size) < 2


## Fläche des Geräts im Bild (für die übrigen Anzeigen, die ihm ausweichen)
func area() -> Vector2:
	return Vector2(W, H) * k if on() else Vector2(260, 260)


func _process(dt: float) -> void:
	if comp == null or map == null:
		return
	k = [1.0, 1.32, 1.0][int(cfg.size)]
	var view_size := get_viewport_rect().size
	size = area()
	position = view_size - size - Vector2(14, 14)
	_o.size = size
	map.bare = on()
	map.circling = comp.fc.circling
	# Handgriffe mit der Maus nur, wenn ein Zeiger zu sehen ist
	mouse_filter = Control.MOUSE_FILTER_STOP if on() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Control.MOUSE_FILTER_IGNORE
	if comp.fc.circling != _was_circ:
		_was_circ = comp.fc.circling
		_circ_off = false
	# Ziel von außen gewählt (Taste, große Karte): Seite folgt
	if view in ["apt", "tp", "tsk"] and view != nav.mode:
		view = nav.mode
	if not menu.is_empty() or layout:
		_menu_t += dt
		if _menu_t > MENU_TIME:
			_close()
	if comp.event != "":
		say.emit(comp.event)
		speak(comp.event)
		beep.emit([[880.0, 0.1], [1175.0, 0.18]])
		comp.event = ""
	var r := map_rect()
	map.visible = r.size.y > 1.0
	if map.visible:
		map.position = r.position
		map.size = r.size
	_side_t -= dt
	if _side_t <= 0.0 and on() and _nav_view() and page() == 2:
		_side_t = 0.5
		_side = side_profile()
	_hist_t -= dt
	if _hist_t <= 0.0 and on() and view == "stat" and page() == 3:
		_hist_t = 3.0
		_hist = history()
	queue_redraw()
	_o.queue_redraw()


# ------------------------------------------------------------------
# Seiten
# ------------------------------------------------------------------

func _nav_view() -> bool:
	return view in ["apt", "tp", "tsk"]


func page() -> int:
	if _nav_view() and comp.fc.circling and cfg.auto_circle and not _circ_off:
		return CIRCLE_PAGE
	return int(sub.get(view, 0))


func box_key() -> String:
	return ("tsk" if view == "tsk" else "nav") + str(page())


func boxes() -> Array:
	if not _nav_view():
		return []
	var key := box_key()
	return (cfg.boxes as Dictionary).get(key, BOX_DEFAULT[key])


## Kartenausschnitt der Seite (Bildpunkte, bezogen auf das Gerät)
func map_rect() -> Rect2:
	if not on():
		return Rect2(Vector2.ZERO, size)
	if not _nav_view() or page() in [3, 4]:
		return Rect2()
	var top := SY + HEAD
	var bottom := SY + SH - ROW * ceilf(boxes().size() / 3.0)
	if page() == 2:
		bottom -= 112.0
	elif page() == CIRCLE_PAGE:
		bottom -= 78.0
	return Rect2(Vector2(SX, top) * k, Vector2(SW, bottom - top) * k)


# ------------------------------------------------------------------
# Bedienung: MODE, AUF, AB, MENÜ/OK, ZOOM, Größe
# ------------------------------------------------------------------

## Tastendruck verarbeiten; true = verbraucht
func handle(event: InputEvent) -> bool:
	if comp == null:
		return false
	if event.is_action_pressed("nav_size"):
		cfg.size = (int(cfg.size) + 1) % 3
		_close()
		save()
		say.emit(["Streckenflugrechner", "Streckenflugrechner groß", "Nur Karte"][int(cfg.size)])
		return true
	for b in BUTTONS:
		# AUF, AB und ZOOM dürfen beim Halten weiterlaufen
		if event.is_action_pressed(b[0], b[0] in ["nav_up", "nav_down"]):
			press(b[0])
			return true
	return false


func press(a: String) -> void:
	_menu_t = 0.0
	if a == "nav_zoom_in" or a == "nav_zoom_out":
		_zoom(a == "nav_zoom_in")
		return
	if not on():
		say.emit("Rechner ist ausgeblendet, Taste %s schaltet ihn ein" % Settings.key_for("nav_size"))
		return
	var d := -1 if a == "nav_up" else 1
	match a:
		"nav_mode":
			if layout:
				layout = false
				save()
			elif not menu.is_empty():
				_back()
			else:
				_next_view()
		"nav_up", "nav_down":
			if layout:
				if ledit:
					_cycle_box(d)
				else:
					lsel = posmod(lsel + d, boxes().size())
			elif not menu.is_empty():
				var it := _items(menu.back())
				if adj and msel < it.size() and it[msel].has("adj"):
					(it[msel].adj as Callable).call(-d)
				else:
					msel = posmod(msel + d, maxi(it.size(), 1))
			elif view == "near":
				sel = clampi(sel + d, 0, maxi(near_list().size() - 1, 0))
			else:
				var cur := page()
				if _nav_view() and comp.fc.circling:
					_circ_off = true
				sub[view] = posmod(cur + d, int(PAGES[view]))
		"nav_ok":
			if layout:
				ledit = not ledit
			elif menu.is_empty():
				_open("main")
			else:
				_choose()


func _next_view() -> void:
	view = VIEWS[(VIEWS.find(view) + 1) % VIEWS.size()]
	sel = 0
	if _nav_view():
		nav.set_mode(view)


func _zoom(closer: bool) -> void:
	if on() and _nav_view() and page() == 3:
		var steps := [1.0, 2.0, 5.0, 10.0]
		radar_km = steps[clampi(steps.find(radar_km) + (-1 if closer else 1), 0, 3)]
		return
	if map.opts.autozoom and on():
		map.opts.autozoom = false       # wie im Original: Zoomen von Hand beendet den Auto-Zoom
	map.meters_per_px = clampf(map.meters_per_px * (0.7 if closer else 1.43), 12.0, 900.0)


func _open(m: String) -> void:
	menu.append(m)
	msel = 0
	adj = false
	_menu_t = 0.0


func _back() -> void:
	if adj:
		adj = false
		return
	menu.pop_back()
	msel = 0


func _close() -> void:
	menu.clear()
	msel = 0
	adj = false
	layout = false
	ledit = false


func _choose() -> void:
	var it := _items(menu.back())
	if msel >= it.size():
		return
	if it[msel].has("adj"):
		adj = not adj
	elif it[msel].has("act"):
		(it[msel].act as Callable).call()


func _cycle_box(d: int) -> void:
	var ids: Array = SoaringComputer.BOXES.keys()
	var b: Array = boxes().duplicate()
	b[lsel] = ids[posmod(ids.find(b[lsel]) + d, ids.size())]
	cfg.boxes[box_key()] = b


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or comp == null:
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if menu.is_empty() and not layout:
			_zoom(mb.button_index == MOUSE_BUTTON_WHEEL_UP)
		else:
			press("nav_up" if mb.button_index == MOUSE_BUTTON_WHEEL_UP else "nav_down")
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		for i in BUTTONS.size():
			if _btn_rect(i).has_point(mb.position / k):
				press(BUTTONS[i][0])
	accept_event()


func _btn_rect(i: int) -> Rect2:
	var bw := SW / BUTTONS.size()
	return Rect2(SX + bw * i + 2.0, H - 37.0, bw - 4.0, 28.0)


# ------------------------------------------------------------------
# Menüs: je Zeile l (Text), v (Wert), act (OK führt aus) oder adj (OK, dann AUF/AB verstellt)
# ------------------------------------------------------------------

## Die Freigabe erteilt der Lotse, nicht der Rechner. Wer es einfacher mag, stellt es um.
func _ask_clearance(a: Dictionary) -> void:
	if Settings.get_opt("quick_clearance", false) and not in_race:
		air.released[a.id] = true
		air.alarm = {}
		say.emit("Freigabe erteilt: " + Airspace.title(a))
	else:
		ask_clearance.emit(a)


func _items(m: String) -> Array:
	var out: Array = []
	match m:
		"main":
			if air.on and not air.alarm.is_empty():
				var a: Dictionary = air.alarm.a
				if a.cls != "R":
					out.append({"l": "Freigabe anfragen: " + Airspace.title(a), "act": func() -> void:
						_ask_clearance(a)
						_close()})
				out.append({"l": "Warnung 5 min stumm", "act": func() -> void:
					air.muted[a.id] = Airspace.MUTE
					air.alarm = {}
					_close()})
			if view == "near":
				out.append({"l": "Dorthin fliegen", "act": func() -> void: _near_go(false)})
				out.append({"l": "An die Strecke anhängen", "act": func() -> void: _near_go(true)})
				out.append({"l": "Sortieren nach", "v": ["Ankunft", "Entfernung", "Name"][int(cfg.sort)], "act": func() -> void:
					cfg.sort = (int(cfg.sort) + 1) % 3
					save()})
			out.append({"l": "MacCready", "v": "%.1f m/s" % comp.mc, "adj": func(d: int) -> void: _set_mc(comp.mc + 0.1 * d)})
			var mp := comp.mc_proposal()
			if mp >= 0.0:
				out.append({"l": "MC aus letzten 4 Aufwinden", "v": "%.1f" % mp, "act": func() -> void:
					_set_mc(mp)
					_close()})
			if view == "tsk":
				out.append({"l": "Aufgabe bearbeiten", "v": "›", "act": func() -> void: _open("task")})
			else:
				out.append({"l": "Wendepunkt wählen" if view == "tp" else "Flugplatz wählen", "v": "›", "act": func() -> void: _open("wp" if view == "tp" else "apt")})
			out.append({"l": "Endanflug: Reserve, Mücken", "v": "›", "act": func() -> void: _open("glide")})
			out.append({"l": "Karte", "v": "›", "act": func() -> void: _open("map")})
			if air.on:
				out.append({"l": "Lufträume", "v": "›", "act": func() -> void: _open("air")})
			if map.opts.fai:
				out.append({"l": "FAI-Fläche Seite", "v": ["beide", "rechts", "links"][comp.fai_side], "act": func() -> void: comp.fai_side = {0: 1, 1: -1, -1: 0}[comp.fai_side]})
			out.append({"l": "Position merken", "act": func() -> void:
				mark()
				_close()})
			out.append({"l": "Stoppuhr", "v": ("läuft " if comp.watch_on else "") + SoaringComputer.hms(comp.watch), "act": _watch})
			if _nav_view():
				out.append({"l": "Felder dieser Seite belegen", "act": func() -> void:
					var keep := page()
					_close()
					sub[view] = keep
					layout = true
					lsel = 0})
			out.append({"l": "Gerät und Ton", "v": "›", "act": func() -> void: _open("dev")})
		"glide":
			out.append({"l": "Sicherheitshöhe am Ziel", "v": "%d m" % roundi(nav.reserve), "adj": func(d: int) -> void:
				nav.reserve = clampf(nav.reserve + 50.0 * d, 0.0, 500.0)
				cfg.reserve = nav.reserve
				save()})
			out.append({"l": "Sicherheits-MC (Aufschlag)", "v": "+%.1f m/s" % float(cfg.mc_off), "adj": func(d: int) -> void:
				cfg.mc_off = clampf(snappedf(float(cfg.mc_off) + 0.1 * d, 0.1), 0.0, 2.0)
				save()})
			out.append({"l": "Mücken (schlechteres Gleiten)", "v": "%d %%" % roundi(nav.bugs * 100.0), "adj": func(d: int) -> void:
				nav.bugs = clampf(snappedf(nav.bugs + 0.05 * d, 0.05), 0.0, 0.3)
				cfg.bugs = nav.bugs
				save()})
			out.append({"l": "Gleitzahl zum MC", "v": "%d bei %d km/h" % [roundi(comp.emc()), roundi(comp.stf(0.0).x * 3.6)]})
			out.append({"l": "Flächenbelastung", "v": "%.1f kg/m²" % (comp.f.params.mass / comp.f.params.wing_area)})
		"map":
			for q in [["north", "Norden immer oben"], ["circ_north", "Norden oben beim Kreisen"], ["autozoom", "Zoom auf das Ziel"], ["terrain", "Gelände"], ["places", "Orte und Wegpunkte"], ["range", "Gleitbereich"], ["fai", "FAI-Flächen"], ["opt", "Optimierte Strecke"], ["rings", "Entfernungskreise"], ["traffic", "FLARM-Verkehr"]]:
				var key: String = q[0]
				out.append({"l": q[1], "v": "ein" if map.opts[key] else "aus", "act": func() -> void:
					map.opts[key] = not map.opts[key]
					save()})
			out.append({"l": "Lufträume", "v": ["aus", "bis 2000 m", "alle"][int(map.opts.air)], "act": func() -> void:
				map.opts.air = (int(map.opts.air) + 1) % 3
				save()})
			out.append({"l": "Flugweg", "v": ["aus", "einfarbig", "Steigen", "Netto", "Höhe"][int(map.opts.trail)], "act": func() -> void:
				map.opts.trail = (int(map.opts.trail) + 1) % 5
				save()})
		"air":
			out.append({"l": "Wochentag (Betriebszeiten)", "v": Airspace.DAY_NAMES[air.day], "act": func() -> void:
				air.day = (air.day + 1) % 3
				cfg.air_day = air.day
				save()})
			for q in air.nearest(comp.f.position, 10):
				var a: Dictionary = q.a
				var free: bool = air.released.has(a.id)
				out.append({"l": ("✓ " if free else "") + Airspace.title(a), "v": "frei" if free else air_where(q), "act": func() -> void:
					if a.cls == "R" and not air.released.has(a.id):
						say.emit("Für Beschränkungsgebiete gibt es keine Freigabe")
					elif air.released.has(a.id):
						air.toggle_release(a)
					else:
						_ask_clearance(a)
						_close()})
		"dev":
			out.append({"l": "Kreisflugseite von allein", "v": "ein" if cfg.auto_circle else "aus", "act": func() -> void:
				cfg.auto_circle = not cfg.auto_circle
				save()})
			out.append({"l": "Variolautstärke", "v": "%d %%" % roundi(float(Settings.get_opt("vario_volume", 0.8)) * 100.0), "adj": func(d: int) -> void: Settings.set_opt("vario_volume", clampf(float(Settings.get_opt("vario_volume", 0.8)) + 0.05 * d, 0.0, 1.0))})
			for q in [["stf_tone", "Sollfahrtton"], ["vario_sink_tone", "Sinkton"]]:
				var key: String = q[0]
				out.append({"l": q[1], "v": "ein" if Settings.get_opt(key, true) else "aus", "act": func() -> void: Settings.set_opt(key, not Settings.get_opt(key, true))})
			out.append({"l": "Sprachausgabe", "v": "ein" if cfg.voice else "aus", "act": func() -> void:
				cfg.voice = not cfg.voice
				save()
				speak("Sprachausgabe ein")})
			out.append({"l": "Felder auf Werkseinstellung", "act": func() -> void:
				cfg.boxes = {}
				save()
				_close()})
		"apt", "wp", "add":
			for q in _targets(m):
				var e: Dictionary = q
				out.append({"l": e.name, "v": e.info, "act": func() -> void:
					var t := {"name": e.name, "pos": e.pos, "elev": e.elev, "field": e.field}
					if m == "add":
						nav.append(t)
						view = nav.mode
						say.emit("Strecke: " + nav.route_text())
					else:
						nav.go_to(t)
						view = nav.mode
						say.emit("Ziel: " + str(e.name))
					_close()})
		"task":
			if comp.on_task():
				var t := comp.race.task
				if t.is_aat():
					out.append({"l": "Punkte passend zur Mindestzeit", "act": func() -> void:
						comp.aat_optimize()
						_close()})
					if int(glider.progress.next) > comp.aat_leg:
						out.append({"l": "Weiter zum nächsten Gebiet", "act": func() -> void:
							comp.next_area()
							_close()})
					for i in range(comp.aat_leg, t.points.size() - 1):
						var n: int = i
						out.append({"l": "Punkt in %s" % t.points[i].name, "v": "%+d %%" % roundi(float(comp.aat_f.get(i, 0.0)) * 100.0), "adj": func(d: int) -> void:
							comp.aat_f[n] = clampf(snappedf(float(comp.aat_f.get(n, 0.0)) + 0.1 * d, 0.1), -1.0, 1.0)
							nav._t = 0.0})
				else:
					for i in range(int(glider.progress.next), t.points.size()):
						out.append({"l": "%d  %s" % [i, t.points[i].name], "v": "Aufgabe"})
			else:
				for i in nav.route.size():
					var n: int = i
					out.append({"l": "%d  %s" % [i + 1, nav.route[i].name], "v": "›", "act": func() -> void:
						sel = n
						_open("pt")})
				out.append({"l": "Punkt anhängen", "v": "›", "act": func() -> void: _open("add")})
				if nav.route.size() > 1:
					out.append({"l": "Strecke umkehren", "act": func() -> void:
						nav.route.reverse()
						nav._t = 0.0})
				if not nav.route.is_empty():
					out.append({"l": "Strecke löschen", "act": func() -> void:
						nav.route = []
						nav._t = 0.0
						_back()})
		"pt":
			if sel < nav.route.size():
				out.append({"l": "Als nächsten Punkt anfliegen", "act": func() -> void:
					nav.route = nav.route.slice(sel)
					nav._t = 0.0
					_close()})
				if sel > 0:
					out.append({"l": "Nach vorn schieben", "act": func() -> void:
						var q: Dictionary = nav.route[sel]
						nav.route.remove_at(sel)
						sel -= 1
						nav.route.insert(sel, q)
						nav._t = 0.0})
				out.append({"l": "Aus der Strecke streichen", "act": func() -> void:
					nav.route.remove_at(sel)
					nav._t = 0.0
					_back()})
	out.append({"l": "Zurück", "act": _back})
	return out


## Lage eines Luftraums zum Flugzeug: "drin", "3,2 km" oder "400 m höher"
static func air_where(q: Dictionary) -> String:
	if q.dist > 0.0:
		return "%.1f km" % (q.dist / 1000.0)
	return "drin" if q.dz == 0.0 else "%d m %s" % [absi(roundi(q.dz)), "höher" if q.dz > 0.0 else "tiefer"]


func _set_mc(v: float) -> void:
	if glider and glider.player:
		glider.player.mc = clampf(snappedf(v, 0.1), 0.0, 6.0)
		comp.mc = glider.player.mc


func _watch() -> void:
	if comp.watch_on:
		comp.watch_on = false
	elif comp.watch > 0.0:
		comp.watch = 0.0
	else:
		comp.watch_on = true


## Position als Wegpunkt merken; Name aus Uhrzeit und nächstem Ort
func mark() -> void:
	var p := Vector2(comp.f.position.x, comp.f.position.z)
	var n := "%s %s" % [comp.weather.time_string() if comp.weather else "Marke", comp.terrain.places.nearest_name(p)]
	nav.marks.push_front({"name": n, "pos": p, "elev": comp.terrain.height_at(p.x, p.y), "field": false})
	if nav.marks.size() > 20:
		nav.marks.pop_back()
	say.emit("Position gemerkt: " + n)


## Auswahlliste: Plätze nach Ankunftshöhe, Wendepunkte und Orte nach Entfernung
func _targets(m: String) -> Array:
	var out: Array = []
	var p := Vector2(comp.f.position.x, comp.f.position.z)
	if m != "wp":
		for q in near_list().slice(0, 25 if m == "apt" else 8):
			out.append({"name": str(q.name), "pos": q.pos, "elev": float(q.af.pos.y), "field": true, "info": "%.0f km %+d m" % [q.dist / 1000.0, roundi(q.arrive)], "d": q.dist})
	if m != "apt":
		var wps: Array = nav.marks.duplicate()
		var pl := comp.terrain.places
		for i in pl.in_rect(Rect2(p - Vector2.ONE * 60000.0, Vector2.ONE * 120000.0), 2):
			var e: Array = pl.list[i]
			if e[0] == "platz" or (e[0] != "tp" and int(e[4]) > 1):
				continue
			var q := Vector2(e[2], e[3])
			wps.append({"name": str(e[1]), "pos": q, "elev": comp.terrain.height_at(q.x, q.y), "field": false})
		for q in wps:
			var d := p.distance_to(q.pos)
			out.append({"name": q.name, "pos": q.pos, "elev": q.elev, "field": false, "info": "%.0f km %03d°" % [d / 1000.0, roundi(Navigator.bearing(p, q.pos)) % 360], "d": d})
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
		out = out.slice(0, 50)
	return out


func near_list() -> Array:
	var l: Array = nav.fields.duplicate()
	match int(cfg.sort):
		1: l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dist < b.dist)
		2: l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.name) < str(b.name))
	return l


func _near_go(add: bool) -> void:
	var l := near_list()
	if sel < l.size():
		var q: Dictionary = l[sel]
		var t := {"name": str(q.name), "pos": q.pos, "elev": float(q.af.pos.y), "field": true}
		if add:
			nav.append(t)
		else:
			nav.go_to(t)
		view = nav.mode
		say.emit("Ziel: " + str(q.name) if not add else "Strecke: " + nav.route_text())
	_close()


## Ansage über die Sprachausgabe des Systems (abschaltbar, Vorgabe aus)
func speak(text: String) -> void:
	if not cfg.voice or DisplayServer.get_name() == "headless":
		return
	var v := DisplayServer.tts_get_voices_for_language("de")
	if not v.is_empty():
		DisplayServer.tts_speak(text, v[0], int(100.0 * float(Settings.get_opt("master_volume", 0.8))))


# ------------------------------------------------------------------
# Daten für die Grafiken
# ------------------------------------------------------------------

## Seitenansicht: Gelände auf dem Weg zum nächsten Punkt (ohne Ziel: 20 km voraus)
func side_profile() -> Dictionary:
	var f := comp.f
	var p := Vector2(f.position.x, f.position.z)
	var r := nav.result
	var d := 20000.0
	var dir := Vector2.from_angle(deg_to_rad(f.track_deg() - 90.0))
	if not r.is_empty() and float(r.next_dist) > 500.0:
		d = r.next_dist
		dir = Vector2.from_angle(deg_to_rad(float(r.bearing) - 90.0))
	var g := PackedFloat32Array()
	var top := f.position.y
	for i in 71:
		var q := p + dir * d * i / 70.0
		var h := comp.terrain.height_at(q.x, q.y)
		g.append(h)
		top = maxf(top, h)
	# Lufträume auf dem Weg: [von, bis, unten, oben, Farbe, frei]
	var bands: Array = []
	if air.on:
		var way := Rect2(p, Vector2.ZERO).expand(p + dir * d).grow(10.0)
		for a in air.list:
			if not Airspace.KINDS[a.cls][2] or not air.active(a) or not (a.box as Rect2).intersects(way):
				continue
			var from := -1
			for i in 72:
				var hit := i < 71 and Airspace.covers(a, p + dir * d * i / 70.0)
				if hit and from < 0:
					from = i
				elif not hit and from >= 0:
					bands.append([d * from / 70.0, d * minf(i, 70.0) / 70.0, float(a.lo) + (g[from] if a.lo_agl else 0.0), float(a.hi), Airspace.KINDS[a.cls][1], air.released.has(a.id)])
					from = -1
	return {"d": d, "ground": g, "top": top + 150.0, "bands": bands}


## Höhenverlauf des Flugs: [Höhe, Grund, kreist] an höchstens 140 Stellen
func history() -> Array:
	var out: Array = []
	var pts := comp.rec.points
	var step := maxi(1, pts.size() / 140)
	for i in range(0, pts.size(), step):
		out.append([pts[i].y, comp.terrain.height_at(pts[i].x, pts[i].z), i < comp.rec.circ_flags.size() and comp.rec.circ_flags[i] == 1])
	return out


# ------------------------------------------------------------------
# Zeichnen
# ------------------------------------------------------------------

func _text(x: float, y: float, s: String, fs: float, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	_o.draw_string(_font, Vector2(x, y) * k, s, align, width * k if width > 0.0 else -1.0, roundi(fs * k), col)


func _out(x: float, y: float, s: String, fs: float, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	_o.draw_string_outline(_font, Vector2(x, y) * k, s, align, width * k if width > 0.0 else -1.0, roundi(fs * k), roundi(4.0 * k), Color(0, 0, 0, 0.85))
	_text(x, y, s, fs, col, align, width)


func _rect(x: float, y: float, w: float, h: float, col: Color) -> void:
	_o.draw_rect(Rect2(Vector2(x, y) * k, Vector2(w, h) * k), col)


func _line(a: Vector2, b: Vector2, col: Color, w := 1.0) -> void:
	_o.draw_line(a * k, b * k, col, w * k)


func _poly(pts: Array, col: Color) -> void:
	var q := PackedVector2Array()
	for p in pts:
		q.append((p as Vector2) * k)
	_o.draw_colored_polygon(q, col)


## Text auf eine Breite kürzen
func _fit(s: String, fs: float, width: float) -> String:
	if _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(fs * k)).x <= width * k:
		return s
	while s.length() > 2 and _font.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(fs * k)).x > width * k:
		s = s.substr(0, s.length() - 1)
	return s.strip_edges() + "…"


func _draw() -> void:
	if comp == null or not on():
		return
	var body := StyleBoxFlat.new()
	body.bg_color = Color(0.09, 0.095, 0.1)
	body.border_color = Color(0.28, 0.29, 0.31)
	body.set_border_width_all(roundi(1.5 * k))
	body.set_corner_radius_all(roundi(9.0 * k))
	draw_style_box(body, Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(Vector2(SX, SY) * k, Vector2(SW, SH) * k), Color(0.03, 0.05, 0.07))
	for i in BUTTONS.size():
		var r := _btn_rect(i)
		draw_rect(Rect2(r.position * k, r.size * k), Color(0.17, 0.18, 0.2))
		draw_string(_font, Vector2(r.position.x, r.position.y + 12.0) * k, BUTTONS[i][1], HORIZONTAL_ALIGNMENT_CENTER, r.size.x * k, roundi(11.0 * k), Color(0.9, 0.93, 0.95))
		draw_string(_font, Vector2(r.position.x, r.position.y + 24.0) * k, Settings.key_for(BUTTONS[i][0]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x * k, roundi(10.0 * k), Color(0.55, 0.75, 0.9))


func _draw_screen() -> void:
	if comp == null or not on():
		return
	_draw_head()
	if _nav_view():
		_draw_nav()
	elif view == "near":
		_draw_near()
	elif view == "stat":
		_draw_stat()
	else:
		_draw_info()
	_draw_air_alarm()
	if not menu.is_empty():
		_draw_menu()


## Höhe des Warnbalkens; die Seiten rücken so weit nach unten
func _bar() -> float:
	return 34.0 if air.on and not air.alarm.is_empty() else 0.0


## Luftraumwarnung als Balken unter der Kopfzeile, wie die Meldung im Original
func _draw_air_alarm() -> void:
	if not air.on or air.alarm.is_empty():
		return
	var a: Dictionary = air.alarm.a
	var y := SY + HEAD
	_rect(SX, y, SW, 34.0, Color(0.75, 0.06, 0.05, 0.95) if air.alarm.inside else Color(0.95, 0.65, 0.05, 0.95))
	var col := Color.WHITE if air.alarm.inside else Color(0.08, 0.05, 0.0)
	_text(SX + 6.0, y + 14.0, _fit(("IM LUFTRAUM  " if air.alarm.inside else "In %d s:  " % roundi(air.alarm.t)) + Airspace.title(a), 13, SW - 12.0), 13, col)
	_text(SX + 6.0, y + 28.0, air.limits(a), 11.5, col)
	_text(SX, y + 28.0, "MENÜ: %s" % ("stumm" if a.cls == "R" else "anfragen, stumm"), 10.5, col, HORIZONTAL_ALIGNMENT_RIGHT, SW - 6.0)


func _draw_head() -> void:
	_rect(SX, SY, SW, HEAD, Color(0.1, 0.16, 0.22))
	var tag: String = VIEW_NAMES[view]
	var tw := _font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 8.0
	_rect(SX + 2.0, SY + 3.0, tw, HEAD - 6.0, Color(0.75, 0.15, 0.6) if _nav_view() else Color(0.2, 0.45, 0.7))
	_text(SX + 6.0, SY + 14.5, tag, 11)
	var name := ""
	if _nav_view():
		name = str(nav.result.next) if not nav.result.is_empty() else "kein Ziel"
	_text(SX + tw + 8.0, SY + 15.5, _fit(name, 13, SW - tw - 82.0), 13, GREEN)
	_text(SX, SY + 15.0, comp.weather.time_string() if comp.weather else "", 12, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, SW - 5.0)
	# Unterseite als Punkte
	var n := int(PAGES[view])
	for i in n:
		_o.draw_circle(Vector2(SX + SW - 40.0 - (n - i) * 5.0, SY + 11.0) * k, 1.7 * k, Color.WHITE if i == page() else Color(1, 1, 1, 0.3))


func _draw_boxes(b: Array, top: float) -> void:
	var cw := SW / 3.0
	_rect(SX, top, SW, SY + SH - top, Color(0.03, 0.05, 0.07))
	for i in b.size():
		var x := SX + cw * (i % 3)
		var y := top + ROW * (i / 3)
		var q := comp.box(b[i])
		_o.draw_rect(Rect2(Vector2(x, y) * k, Vector2(cw, ROW) * k), Color(0.25, 0.32, 0.38), false, 1.0)
		_text(x + 4.0, y + 11.0, q[0], 10, DIM)
		if q[2] != "":
			_text(x, y + 11.0, q[2], 9, Color(0.5, 0.57, 0.62), HORIZONTAL_ALIGNMENT_RIGHT, cw - 4.0)
		var fs := 17.0 if str(q[1]).length() < 8 else (13.0 if str(q[1]).length() < 11 else 11.0)
		_text(x, y + 28.0, _fit(q[1], fs, cw - 6.0), fs, q[3], HORIZONTAL_ALIGNMENT_CENTER, cw)
		if layout and i == lsel:
			_o.draw_rect(Rect2(Vector2(x + 1, y + 1) * k, Vector2(cw - 2, ROW - 2) * k), Color(1.0, 0.75, 0.2) if ledit else Color.WHITE, false, 2.5 * k)
	if layout:
		var id: String = b[lsel]
		_rect(SX, top - 34.0, SW, 34.0, Color(0.05, 0.08, 0.12, 0.95))
		_text(SX + 5.0, top - 20.0, _fit(str(SoaringComputer.BOXES[id][1]), 11.5, SW - 10.0), 11.5, AMBER)
		_text(SX + 5.0, top - 6.0, _fit("AUF/AB: %s   MENÜ: %s   MODE: fertig" % ["Inhalt" if ledit else "Feld", "übernehmen" if ledit else "ändern"], 10.5, SW - 10.0), 10.5, DIM)


func _draw_nav() -> void:
	var pg := page()
	var b := boxes()
	var top := SY + SH - ROW * ceilf(b.size() / 3.0)
	if pg == 3:
		_draw_radar(top)
	elif pg == 4:
		_draw_target(top)
	else:
		if pg == 2:
			_draw_side(Rect2(SX, top - 112.0, SW, 112.0))
			_overlay_map(top - 112.0)
		elif pg == CIRCLE_PAGE:
			_draw_thermals(Rect2(SX, top - 78.0, SW, 78.0), 5)
			_overlay_map(top - 78.0)
		else:
			_overlay_map(top)
	_draw_boxes(b, top)


## Über der Karte: relative Peilung, Endanflugsymbol, Wind mit Zentrierhilfe, Nordpfeil, Maßstab
func _overlay_map(bottom: float) -> void:
	var y0 := SY + HEAD + _bar()
	var r := nav.result
	if not r.is_empty():
		var d := roundi(wrapf(float(r.bearing) - comp.f.track_deg(), -180.0, 180.0))
		var s := "%d°" % absi(d)
		s = ("◀ " + s) if d < -2 else ((s + " ▶") if d > 2 else "▲ " + s)
		_out(SX, y0 + 16.0, s, 14, Color(1.0, 0.75, 0.95), HORIZONTAL_ALIGNMENT_CENTER, SW)
		_draw_final_glide(Vector2(SX + 4.0, y0 + 4.0))
	# Wind oder, beim Kreisen, Zentrierhilfe
	var c := Vector2(SX + SW - 34.0, y0 + 34.0)
	if comp.fc.circling and comp.fc.samples.size() >= 24:
		_draw_centering(c)
	else:
		_o.draw_circle(c * k, 21.0 * k, Color(1, 1, 1, 0.55))
	if nav.wind.length() > 0.4:
		var dir := map._dir2m(nav.wind.normalized())
		var tip := c + dir * 13.0
		_line(c - dir * 13.0, tip, Color(0.05, 0.05, 0.2), 2.5)
		_poly([tip + dir * 5.0, tip + dir.orthogonal() * 5.5, tip - dir.orthogonal() * 5.5], Color(0.05, 0.05, 0.2))
	_out(c.x - 34.0, c.y + 37.0, str(comp.box("wind")[1]), 11, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 66.0)
	# Nordpfeil und Maßstab
	var n := map._dir2m(Vector2(0, -1))
	var o := Vector2(SX + SW - 16.0, bottom - 18.0)
	_o.draw_circle(o * k, 12.0 * k, Color(1, 1, 1, 0.65))
	_poly([o + n * 11.0, o + n.rotated(2.6) * 7.0, o + n.rotated(-2.6) * 7.0], Color(0.85, 0.1, 0.1))
	_out(o.x - 25.0, o.y + 4.0, "N", 11)
	var km := 1.0
	for q in [1.0, 2.0, 5.0, 10.0, 20.0, 50.0]:
		km = q
		if q * 1000.0 / map.meters_per_px / k > 34.0:
			break
	var lp := km * 1000.0 / map.meters_per_px / k
	_line(Vector2(SX + 6.0, bottom - 6.0), Vector2(SX + 6.0 + lp, bottom - 6.0), Color.BLACK, 4.0)
	_line(Vector2(SX + 6.0, bottom - 6.0), Vector2(SX + 6.0 + lp, bottom - 6.0), Color.WHITE, 2.0)
	_out(SX + 7.0, bottom - 10.0, "%d km" % int(km), 10.5)


## Buchstabe vor dem MC: S vor dem Abflug, A mit Höhengrenze, T auf der Aufgabe
func glide_prefix() -> String:
	if nav.mode != "tsk" or not comp.on_task():
		return ""
	if bool(glider.progress.get("started", false)):
		return "T"
	return "A" if comp.race.start_limit() < INF else "S"


## Endanflugsymbol: Winkel je 5 % über (nach oben, grün) oder unter dem Gleitpfad, MC,
## Ankunftshöhe über der Sicherheitshöhe; gelb die Reserve über dem Gelände unterwegs
func _draw_final_glide(p: Vector2) -> void:
	var r := nav.result
	var arr: float = r.arrive
	var pre := glide_prefix()
	var dev: float = r.get("dev", 0.0)
	var low := pre == "A" or pre == "S"
	if low:
		# vor dem Abflug zählt der Abstand zur erlaubten Abflughöhe, 10 m je Winkel
		arr = comp.f.position.y - comp.race.start_limit()
		dev = arr / 2.0
	_rect(p.x, p.y, 64.0, 88.0, Color(0.02, 0.03, 0.05, 0.78))
	var c := p + Vector2(32.0, 30.0)
	if arr > -INF:
		var n := clampi(ceili(absf(dev) / 5.0), 0, 5)
		var good := (arr <= 0.0) if low else (arr >= 0.0)
		var col := GREEN if good else Color(1.0, 0.45, 0.35)
		var up := -1.0 if dev >= 0.0 else 1.0
		for i in 5:
			var y := c.y - up * 11.0 + up * i * 5.5
			var cc := col if i < n else Color(1, 1, 1, 0.13)
			_line(Vector2(c.x - 13.0, y - up * 5.0), Vector2(c.x, y), cc, 2.6)
			_line(Vector2(c.x, y), Vector2(c.x + 13.0, y - up * 5.0), cc, 2.6)
	var clear: float = r.get("clear", INF)
	if not low and clear < arr and clear < 400.0:
		_text(p.x, p.y + 11.0, "%+d" % roundi(clear), 11, AMBER if clear >= 0.0 else Color(1.0, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 64.0)
	var mc_col := AMBER if bool(r.get("mc_low", false)) else Color.WHITE
	var off: float = cfg.mc_off
	_text(p.x, p.y + 65.0, "%s%.1f%s" % [(pre + " ") if pre != "" else "", comp.mc, ("+%.1f" % off) if off > 0.0 else ""], 13 if off <= 0.0 else 11, mc_col, HORIZONTAL_ALIGNMENT_CENTER, 64.0)
	_text(p.x, p.y + 82.0, ("%+d" % roundi(arr)) if arr > -INF else "Wind!", 16, GREEN if (arr <= 0.0 if low else arr >= 0.0) else Color(1.0, 0.55, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 64.0)


## Zentrierhilfe: Steigen rund um den Kreis, eigenes Flugzeug links (Rechtskreis) oder rechts.
## Dicke = Steigen, Farbe gegen MC, schwarz die beste Stelle
func _draw_centering(c: Vector2) -> void:
	const N := 16
	var s := comp.fc.samples
	s = s.slice(maxi(s.size() - 110, 0))
	var mid := Vector2.ZERO
	for q in s:
		mid += Vector2(q.x, q.y)
	mid /= float(s.size())
	var f := comp.f
	var right := f.bank() > 0.0
	var me := (Vector2(f.position.x, f.position.z) - mid).angle()
	var home := PI if right else 0.0
	var sum := PackedFloat32Array()
	var cnt := PackedFloat32Array()
	sum.resize(N)
	cnt.resize(N)
	var own := minf(comp.polar.best_sink_at(maxf(f.ias, comp.polar.min_sink().x)) * maxf(f.load_factor, 1.0), 4.0) if _sink_t != Engine.get_process_frames() / 30 else _sink
	_sink_t = Engine.get_process_frames() / 30
	_sink = own
	for q in s:
		var a := (Vector2(q.x, q.y) - mid).angle() - me + home
		var i := posmod(roundi(a / TAU * N), N)
		sum[i] += q.z - own
		cnt[i] += 1.0
	var best := 0
	for i in N:
		sum[i] = sum[i] / cnt[i] if cnt[i] > 0.0 else -99.0
		if sum[i] > sum[best]:
			best = i
	_o.draw_circle(c * k, 31.0 * k, Color(1, 1, 1, 0.8))
	for i in N:
		if cnt[i] <= 0.0:
			continue
		var a := TAU * i / N
		_o.draw_circle((c + Vector2(cos(a), sin(a)) * 23.0) * k, clampf(2.2 + sum[i] * 0.9, 1.2, 6.5) * k, Color.BLACK if i == best else comp.climb_color(sum[i]).darkened(0.1))
	var x := c + Vector2(-23.0 if right else 23.0, 0.0)
	_poly([x + Vector2(0, -7), x + Vector2(-5, 5), x + Vector2(5, 5)], Color(0.1, 0.1, 0.5))


var _sink := 1.0
var _sink_t := -1


## Seitenansicht: Gelände auf dem Kurs, Gleitpfade mit MC (magenta), MC 0 (gelb), erflogen (grau)
func _draw_side(r: Rect2) -> void:
	_rect(r.position.x, r.position.y, r.size.x, r.size.y, Color(0.35, 0.55, 0.75))
	if _side.is_empty():
		return
	var top: float = _side.top
	var g: PackedFloat32Array = _side.ground
	var d: float = _side.d
	var pt := func(s: float, h: float) -> Vector2:
		return Vector2(r.position.x + clampf(s / d, 0.0, 1.0) * r.size.x, clampf(r.end.y - 4.0 - h / top * (r.size.y - 14.0), r.position.y, r.end.y))
	for b in _side.bands:
		var a0: Vector2 = pt.call(b[0], minf(b[3], top * 1.1))
		var a1: Vector2 = pt.call(b[1], b[2])
		if a1.y - a0.y > 1.0:
			var bc: Color = b[4]
			_rect(a0.x, a0.y, maxf(a1.x - a0.x, 2.0), a1.y - a0.y, Color(bc.r, bc.g, bc.b, 0.12 if b[5] else 0.32))
			_line(Vector2(a0.x, a1.y), a1, bc, 1.5)
	var poly := [Vector2(r.position.x, r.end.y)]
	for i in g.size():
		poly.append(pt.call(d * i / float(g.size() - 1), maxf(g[i], 0.0)))
	poly.append(r.end)
	_poly(poly, Color(0.45, 0.33, 0.2))
	for h in range(500, int(top), 500):
		var y: float = pt.call(0.0, float(h)).y
		_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.2))
		_text(r.end.x - 34.0, y - 1.0, str(h), 9, Color(1, 1, 1, 0.75))
	var h0 := comp.f.position.y
	var lines: Array = []
	var e := comp.glide_ratio()
	if not is_nan(e) and e > 3.0 and e < INF:
		lines.append([1.0 / e, Color(0.8, 0.8, 0.8)])
	var res := nav.result
	if not res.is_empty() and float(res.next_dist) > 500.0:
		var dir := Vector2.from_angle(deg_to_rad(float(res.bearing) - 90.0))
		for q in [[0.0, Color(1.0, 0.9, 0.2)], [comp.mc + float(cfg.mc_off), Color(1.0, 0.25, 0.85)]]:
			var sp := nav._speeds(comp.f, comp.polar, q[0])
			var gs := Navigator.ground_speed(sp.x, nav.wind, dir)
			if gs > 3.0:
				lines.append([sp.y / gs, q[1]])
	for q in lines:
		var end := minf(d, h0 / float(q[0]))
		_line(pt.call(0.0, h0), pt.call(end, h0 - end * float(q[0])), q[1], 1.8)
	var me: Vector2 = pt.call(0.0, h0) + Vector2(6.0, 0.0)
	_poly([me + Vector2(7, 0), me + Vector2(-5, -4), me + Vector2(-5, 4)], Color.WHITE)
	_out(r.position.x + 5.0, r.position.y + 11.0, "%.0f km, %s" % [d / 1000.0, "auf Kurs zum Ziel" if not res.is_empty() else "voraus"], 10)


## Letzte Aufwinde: Höhe von bis, Breite = Steigen je Höhenstufe, Farbe gegen MC
func _draw_thermals(r: Rect2, n: int) -> void:
	_rect(r.position.x, r.position.y, r.size.x, r.size.y, Color(0.06, 0.09, 0.12))
	var l: Array = comp.thermals.slice(maxi(comp.thermals.size() - n, 0))
	if not comp.cur.is_empty():
		l.append(comp.cur)
	l = l.slice(maxi(l.size() - n, 0))
	if l.is_empty():
		_text(r.position.x, r.get_center().y + 4.0, "noch kein Aufwind", 12, DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		return
	var lo := INF
	var hi := -INF
	for t in l:
		lo = minf(lo, minf(t.h0, t.h1))
		hi = maxf(hi, maxf(t.h0, t.h1))
	hi = maxf(hi, lo + 200.0)
	var y0 := r.end.y - 15.0
	var hh := r.size.y - 22.0
	_text(r.position.x + 2.0, r.position.y + 11.0, str(roundi(hi)), 9, DIM)
	_text(r.position.x + 2.0, y0, str(roundi(lo)), 9, DIM)
	var cw := (r.size.x - 34.0) / float(n)
	for i in l.size():
		var t: Dictionary = l[i]
		var x := r.position.x + 32.0 + cw * (i + 0.5)
		for b in t.bins:
			var v: float = t.bins[b][1] / maxf(t.bins[b][0], 0.1)
			var ya := y0 - (float(b) * SoaringComputer.BIN - lo) / (hi - lo) * hh
			var yb := y0 - ((float(b) + 1.0) * SoaringComputer.BIN - lo) / (hi - lo) * hh
			ya = clampf(ya, r.position.y + 2.0, y0)
			yb = clampf(yb, r.position.y + 2.0, y0)
			var w := clampf(v / 5.0, 0.04, 1.0) * cw * 0.8
			_rect(x - w * 0.5, yb, w, maxf(ya - yb - 0.6, 0.6), comp.climb_color(float(t.avg)))
		_text(x - cw * 0.5, r.end.y - 3.0, "%+.1f" % t.avg, 11, comp.climb_color(float(t.avg)), HORIZONTAL_ALIGNMENT_CENTER, cw)


func _draw_radar(bottom: float) -> void:
	var y0 := SY + HEAD
	_rect(SX, y0, SW, bottom - y0, Color(0.04, 0.07, 0.06))
	var c := Vector2(SX + SW * 0.5, (y0 + bottom) * 0.5)
	var rad := minf(SW, bottom - y0) * 0.5 - 8.0
	for q in [0.5, 1.0]:
		_o.draw_arc(c * k, rad * q * k, 0, TAU, 60, Color(0.3, 0.6, 0.4, 0.7), 1.0)
	_text(c.x + 3.0, c.y - rad + 11.0, "%s km" % str(radar_km).trim_suffix(".0"), 10, DIM)
	_poly([c + Vector2(0, -8), c + Vector2(-5, 6), c + Vector2(0, 3), c + Vector2(5, 6)], Color.WHITE)
	var f := comp.f
	var hd := deg_to_rad(f.heading_deg())
	var n := 0
	for g in gliders:
		if g == glider or g.left_game or g.flight.on_ground:
			continue
		var rel := g.flight.position - f.position
		var p := Vector2(rel.x, rel.z).rotated(-hd) / (radar_km * 1000.0) * rad
		if p.length() > rad:
			continue
		n += 1
		var a := deg_to_rad(g.flight.heading_deg()) - hd
		var fw := Vector2(sin(a), -cos(a))
		var col := Color(1.0, 0.3, 0.25) if absf(rel.y) < 100.0 and rel.length() < 800.0 else (Color(0.5, 0.75, 1.0) if rel.y > 0.0 else Color(1.0, 0.85, 0.45))
		var q := c + p
		_poly([q + fw * 7.0, q - fw * 5.0 + fw.orthogonal() * 4.5, q - fw * 5.0 - fw.orthogonal() * 4.5], col)
		_text(q.x + 7.0, q.y + 1.0, "%+d" % roundi(rel.y), 10, col)
		_text(q.x + 7.0, q.y + 11.0, "%+.1f" % g.flight.te_vario, 9, DIM)
	_text(SX + 5.0, y0 + 13.0, "FLARM  %d" % n, 11, GREEN)


## Zielseite: Bahn und Lage des Platzes, im Aufgabenmodus die Punkte der Aufgabe
func _draw_target(bottom: float) -> void:
	var y := SY + HEAD + 18.0 + _bar()
	if view == "tsk":
		var l: Array = comp.task_points()
		if l.is_empty():
			l = nav.route
		if l.is_empty():
			_text(SX + 8.0, y, "Keine Aufgabe. MENÜ, Aufgabe bearbeiten", 12, DIM)
			return
		var p := Vector2(comp.f.position.x, comp.f.position.z)
		for i in l.size():
			if y > bottom - 6.0:
				break
			var d := p.distance_to(l[i].pos)
			_text(SX + 8.0, y, _fit(str(l[i].name), 13, 168.0), 13, GREEN if i == 0 else Color.WHITE)
			_text(SX, y, "%.1f km  %03d°" % [d / 1000.0, roundi(Navigator.bearing(p, l[i].pos)) % 360], 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, SW - 8.0)
			p = l[i].pos
			y += 20.0
		return
	var t := comp._target()
	if t.is_empty():
		_text(SX + 8.0, y, "Kein Ziel. MENÜ, dann wählen", 12, DIM)
		return
	var af := comp.target_field()
	_text(SX + 8.0, y, _fit(str(t.name), 16, SW - 16.0), 16, GREEN)
	_text(SX + 8.0, y + 18.0, "%s%d m über Meer" % [(str(af.icao) + "   ") if not af.is_empty() and str(af.icao) != "" else "", roundi(float(t.elev))], 12, DIM)
	if af.is_empty():
		_text(SX + 8.0, y + 36.0, "Wegpunkt, kein Flugplatz", 12, DIM)
		return
	var c := Vector2(SX + SW * 0.5, (y + 40.0 + bottom) * 0.5)
	var rad := (bottom - y - 60.0) * 0.5
	var h := deg_to_rad(float(af.heading))
	var d := Vector2(sin(h), -cos(h)) * rad * 0.72
	_o.draw_circle(c * k, rad * k, Color(0.13, 0.27, 0.14))
	_line(c - d, c + d, Color(0.75, 0.78, 0.7), 13.0)
	_line(c - d * 0.9, c + d * 0.9, Color(1, 1, 1, 0.8), 1.0)
	_text(c.x - 4.0, c.y - rad + 12.0, "N", 11)
	# Bodenwind am Platz: Pfeil, wohin er weht
	var w := nav.wind
	if w.length() > 0.7:
		var o := c - w.normalized() * (rad - 14.0)
		_line(o, o + w.normalized() * 24.0, Color(0.5, 0.8, 1.0), 3.0)
		_poly([o + w.normalized() * 31.0, o + w.normalized() * 22.0 + w.normalized().orthogonal() * 6.0, o + w.normalized() * 22.0 - w.normalized().orthogonal() * 6.0], Color(0.5, 0.8, 1.0))
	_text(SX + 8.0, bottom - 22.0, "Bahn %s" % comp.box("rwy")[1], 13)
	_text(SX + 8.0, bottom - 7.0, "%d m lang" % roundi(af.runway), 12, DIM)
	# Landerichtung gegen den Wind
	var land := float(af.heading)
	if w.dot(Vector2(sin(h), -cos(h))) > 0.0:
		land = fposmod(land + 180.0, 360.0)
	_text(SX, bottom - 7.0, "Landen %03d°" % (roundi(land) % 360), 13, AMBER, HORIZONTAL_ALIGNMENT_RIGHT, SW - 8.0)


func _draw_near() -> void:
	var l := near_list()
	var y := SY + HEAD + 14.0 + _bar()
	var act := int(cfg.sort)
	for q in [[SX + 6.0, "Name", 2, HORIZONTAL_ALIGNMENT_LEFT, -1.0], [SX + 136.0, "Dis", 1, HORIZONTAL_ALIGNMENT_RIGHT, 40.0], [SX + 180.0, "Kurs", 9, HORIZONTAL_ALIGNMENT_RIGHT, 36.0], [SX + 220.0, "Ank.", 0, HORIZONTAL_ALIGNMENT_RIGHT, 56.0]]:
		_text(q[0], y, q[1], 11, AMBER if q[2] == act else DIM, q[3], q[4])
	sel = clampi(sel, 0, maxi(l.size() - 1, 0))
	var rows := 15 if _bar() == 0.0 else 13
	var from := clampi(sel - rows / 2, 0, maxi(l.size() - rows, 0))
	for i in range(from, mini(from + rows, l.size())):
		y += 20.0
		var q: Dictionary = l[i]
		if i == sel:
			_rect(SX + 2.0, y - 14.0, SW - 4.0, 19.0, Color(0.2, 0.35, 0.5))
		var ok := float(q.arrive) > 0.0
		_text(SX + 6.0, y, _fit(str(q.name), 12.5, 132.0), 12.5, Color.WHITE)
		_text(SX + 136.0, y, "%.1f" % (q.dist / 1000.0), 12.5, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 40.0)
		_text(SX + 180.0, y, "%03d°" % (roundi(q.bearing) % 360), 12.5, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 36.0)
		_text(SX + 220.0, y, "%+d" % roundi(q.arrive), 12.5, GREEN if ok else Color(1.0, 0.45, 0.4), HORIZONTAL_ALIGNMENT_RIGHT, 56.0)
	if sel < l.size():
		var af: Dictionary = l[sel].af
		_rect(SX, SY + SH - 62.0, SW, 62.0, Color(0.07, 0.11, 0.15))
		_text(SX + 6.0, SY + SH - 44.0, _fit("%s  %s" % [af.name, af.icao], 14, SW - 12.0), 14, GREEN)
		_text(SX + 6.0, SY + SH - 26.0, "Platz %d m, Bahn %02d, %d m lang" % [roundi(af.pos.y), posmod(roundi(float(af.heading) / 10.0) - 1, 36) + 1, roundi(af.runway)], 12)
		_text(SX + 6.0, SY + SH - 9.0, "MENÜ zweimal drücken: dorthin fliegen", 11, DIM)


func _rows(y: float, rows: Array) -> float:
	for q in rows:
		_text(SX + 8.0, y, q[0], 12.5, DIM)
		_text(SX, y, q[1], 14, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, SW - 8.0)
		y += 21.0
	return y


func _v(id: String) -> String:
	var q := comp.box(id)
	return (str(q[1]) + " " + str(q[2])).strip_edges()


func _draw_stat() -> void:
	var y := SY + HEAD + 18.0 + _bar()
	var rec := comp.rec
	match page():
		0:
			_text(SX + 8.0, y, "Flug", 14, AMBER)
			_draw_thermals(Rect2(SX, y + 8.0, SW, 150.0), SoaringComputer.KEEP)
			var opt: float = comp.opt.get("free_km", 0.0)
			y = _rows(y + 180.0, [["Flugzeit", _v("fltime")], ["Strecke optimiert", _v("opt")],
				["Schnitt", ("%d km/h" % roundi(opt / (rec._t / 3600.0))) if rec._t > 600.0 else "–"], ["Mittleres Steigen", _v("avgfl")],
				["Kurbelanteil", _v("circ")], ["Gleitzahl vor dem Aufwind", _v("eth")], ["Größte Höhe", "%d m" % roundi(rec.max_alt)]])
			if not comp.thermals.is_empty():
				var t: Dictionary = comp.thermals.back()
				if float(t.dis) > 0.0:
					_text(SX + 8.0, y + 4.0, "Letztes Gleiten: %.1f km, %d km/h, Umweg %d %%" % [t.dis / 1000.0, roundi(t.v * 3.6), roundi(t.over * 100.0)], 11, DIM)
		1:
			_text(SX + 8.0, y, "Letzte 60 Minuten", 14, AMBER)
			y = _rows(y + 26.0, [["Strecke optimiert", "%.1f km" % comp.opt60], ["Schnitt", _v("v60")], ["Kurbelanteil", _v("circ60")]])
			y += 14.0
			_text(SX + 8.0, y, "Aufgabe", 14, AMBER)
			if comp.on_task():
				_rows(y + 26.0, [["Zeit", _v("ttime")], ["Schnitt", _v("tspeed")], ["Rest", _v("tdis")], ["Ankunft", _v("eta")], ["MC nötig", _v("mcreq")]] \
					+ ([["Restzeit", _v("trest")], ["Zu früh / zu spät", _v("tdelta")], ["Nötiger Schnitt", _v("tvreq")], ["Kürzeste Strecke", _v("tmin")], ["Längste Strecke", _v("tmax")]] if comp.race.task.is_aat() else []))
			else:
				_text(SX + 8.0, y + 24.0, "Keine Aufgabe gestartet", 12, DIM)
		2:
			_text(SX + 8.0, y, "Wertung bis jetzt", 14, AMBER)
			var o := comp.opt
			y = _rows(y + 26.0, [["Punkte", _v("pts")], ["Freie Strecke", _v("opt")], ["FAI-Dreieck", _v("tri")], ["Hin und zurück", "%.1f km" % float(o.get("oar_km", 0.0))], ["Luftraumverletzungen", str(air.violations.size())]])
			var path: PackedVector2Array = o.get("free_path", PackedVector2Array())
			y += 10.0
			for i in range(1, path.size()):
				var d := path[i - 1].distance_to(path[i])
				if d > 100.0:
					_text(SX + 8.0, y, "Schenkel %d" % i, 12, DIM)
					_text(SX, y, "%.1f km  %03d°" % [d / 1000.0, roundi(Navigator.bearing(path[i - 1], path[i])) % 360], 12.5, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, SW - 8.0)
					y += 18.0
		3:
			_text(SX + 8.0, y, "Höhenverlauf", 14, AMBER)
			_draw_history(Rect2(SX + 4.0, y + 10.0, SW - 8.0, 200.0))
			_rows(y + 236.0, [["Höhe", _v("alt")], ["Größte Höhe", "%d m" % roundi(rec.max_alt)], ["Strecke über Grund", _v("flown")], ["Größte Entfernung", "%.1f km" % (rec.max_dist_from_start / 1000.0)], ["G größte / kleinste", "%s / %s" % [_v("gmax"), _v("gmin")]]])


func _draw_history(r: Rect2) -> void:
	_rect(r.position.x, r.position.y, r.size.x, r.size.y, Color(0.35, 0.55, 0.75))
	if _hist.size() < 3:
		return
	var top := 300.0
	for q in _hist:
		top = maxf(top, q[0] + 100.0)
	var pt := func(i: int, h: float) -> Vector2: return Vector2(r.position.x + r.size.x * i / float(_hist.size() - 1), r.end.y - maxf(h, 0.0) / top * r.size.y)
	var poly := [Vector2(r.position.x, r.end.y + 1.0)]
	for i in _hist.size():
		poly.append(pt.call(i, _hist[i][1]))
	poly.append(r.end + Vector2(0, 1))
	_poly(poly, Color(0.45, 0.33, 0.2))
	for h in range(500, int(top), 500):
		var y: float = pt.call(0, float(h)).y
		_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.2))
		_text(r.position.x + 2.0, y - 1.0, str(h), 9, Color(1, 1, 1, 0.8))
	for i in range(1, _hist.size()):
		_line(pt.call(i - 1, _hist[i - 1][0]), pt.call(i, _hist[i][0]), Color(1.0, 0.25, 0.2) if _hist[i][2] else Color.WHITE, 1.8)


func _draw_info() -> void:
	var y := SY + HEAD + 18.0 + _bar()
	var f := comp.f
	match page():
		0:
			_text(SX + 8.0, y, "Position", 14, AMBER)
			var p := Vector2(f.position.x, f.position.z)
			var nm := comp.terrain.places.nearest_name(p)
			_text(SX + 8.0, y + 22.0, _fit("bei " + nm, 14, SW - 16.0), 14, GREEN)
			y = _rows(y + 48.0, [["Höhe", _v("alt")], ["Flugfläche", _v("fl")], ["Über Grund", _v("agl")], ["Gelände", _v("gnd")], ["Nächster Platz", _fit(_v("near"), 14, 150.0)], ["Entfernung", _v("neardis")], ["Heimatplatz", _v("home")]])
			y += 12.0
			_text(SX + 8.0, y, "Zeit", 14, AMBER)
			y = _rows(y + 24.0, [["Uhrzeit", _v("time")], ["Flugzeit", _v("fltime")], ["Stoppuhr", _v("watch")]])
			if f.params.motor:
				_rows(y, [["Motorlauf", _v("motor")], ["Kraftstoff", _v("fuel")]])
		1:
			_text(SX + 8.0, y, "Windprofil", 14, AMBER)
			var ks: Array = comp.fc.wind_layers.keys()
			if ks.is_empty():
				_text(SX + 8.0, y + 24.0, "Noch nichts gemessen: ein voller Kreis genügt.", 12, DIM)
				_text(SX + 8.0, y + 42.0, "Gerechnet wird mit der Vorhersage %s" % comp.box("wind")[1], 12, DIM)
				return
			ks.sort()
			ks.reverse()
			var own := int(floorf(f.position.y / FlightComputer.LAYER))
			y += 26.0
			for q in ks:
				var w: Vector2 = comp.fc.wind_layers[q]
				if q == own:
					_rect(SX + 2.0, y - 14.0, SW - 4.0, 20.0, Color(0.35, 0.3, 0.05))
				_text(SX + 8.0, y, "%d bis %d m" % [int(q) * 300, int(q) * 300 + 300], 12.5, AMBER if q == own else DIM)
				_text(SX, y, "%03d° / %d km/h" % [roundi(fposmod(rad_to_deg(atan2(-w.x, w.y)), 360.0)), roundi(w.length() * 3.6)], 13, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, SW - 8.0)
				var c := Vector2(SX + 150.0, y - 4.0)
				var d := w.normalized() * 7.0
				_line(c - d, c + d, Color(0.6, 0.85, 1.0), 2.0)
				_poly([c + d * 1.5, c + d * 0.4 + d.orthogonal() * 0.6, c + d * 0.4 - d.orthogonal() * 0.6], Color(0.6, 0.85, 1.0))
				y += 21.0
		2:
			_draw_forecast(y)
		3:
			_draw_air_page(y)


## Lufträume über und unter dem Flugzeug als Säulen, darunter Namen, Höhen und Zeiten
func _draw_air_page(y: float) -> void:
	_text(SX + 8.0, y, "Lufträume an dieser Stelle", 14, AMBER)
	_text(SX, y, Airspace.DAY_NAMES[air.day], 12, DIM, HORIZONTAL_ALIGNMENT_RIGHT, SW - 8.0)
	if not air.on:
		_text(SX + 8.0, y + 24.0, "In den Einstellungen ausgeschaltet", 12, DIM)
		return
	var f := comp.f
	var p := Vector2(f.position.x, f.position.z)
	var l := air.column(p).slice(0, 9)
	var r := Rect2(SX + 34.0, y + 12.0, SW - 42.0, 170.0)
	var top := 3100.0
	_rect(r.position.x, r.position.y, r.size.x, r.size.y, Color(0.35, 0.55, 0.75))
	for h in range(500, 3001, 500):
		var yy := r.end.y - h / top * r.size.y
		_line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), Color(1, 1, 1, 0.25))
		_text(SX + 4.0, yy + 4.0, str(h), 9.5, DIM)
	var bw := minf(r.size.x / maxf(l.size(), 1.0), 60.0)
	for i in l.size():
		var a: Dictionary = l[i]
		var b := air.bounds(a, p)
		var y0 := r.end.y - minf(b.y, top) / top * r.size.y
		var y1 := r.end.y - b.x / top * r.size.y
		var col: Color = Airspace.KINDS[a.cls][1]
		_rect(r.position.x + bw * i + 2.0, y0, bw - 4.0, y1 - y0, Color(col.r, col.g, col.b, 0.75 if air.warns(a) else (0.4 if air.active(a) else 0.12)))
		_text(r.position.x + bw * i, (y0 + y1) * 0.5 + 4.0, "ED-R" if a.cls == "R" else ("SEG" if a.cls == "W" else str(a.cls)), 10, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, bw)
	var gy := r.end.y - maxf(comp.terrain.height_at(p.x, p.y), 0.0) / top * r.size.y
	_rect(r.position.x, gy, r.size.x, r.end.y - gy, Color(0.45, 0.33, 0.2, 0.85))
	var me := r.end.y - clampf(f.position.y / top, 0.0, 1.0) * r.size.y
	_line(Vector2(r.position.x, me), Vector2(r.end.x, me), Color(1.0, 0.95, 0.2), 2.0)
	y = r.end.y + 17.0
	if l.is_empty():
		_text(SX + 8.0, y, "Hier ist alles frei bis 3000 m", 12.5, GREEN)
		y += 18.0
	for a in l:
		if y > SY + SH - 24.0:
			break
		_text(SX + 8.0, y, _fit(Airspace.short(a), 12, 128.0), 12, Color.WHITE if air.active(a) else Color(0.5, 0.55, 0.6))
		_text(SX + 140.0, y, _fit(air.limits(a), 11.5, 98.0), 11.5, DIM)
		_text(SX, y, "frei" if air.released.has(a.id) else ("" if air.active(a) else "ruht"), 11, GREEN if air.released.has(a.id) else DIM, HORIZONTAL_ALIGNMENT_RIGHT, SW - 6.0)
		y += 16.5
	_text(SX + 8.0, SY + SH - 7.0, "Verletzungen in diesem Flug: %d" % air.violations.size(), 11.5, GREEN if air.violations.is_empty() else Color(1.0, 0.5, 0.4))


## Vorhersage für den Tag: Arbeitshöhe je Stunde (Meteogramm), blau ohne Wolken
func _draw_forecast(y: float) -> void:
	_text(SX + 8.0, y, "Vorhersage Thermikhöhe", 14, AMBER)
	var w := comp.weather
	if w == null:
		return
	var r := Rect2(SX + 30.0, y + 12.0, SW - 38.0, 230.0)
	_rect(r.position.x, r.position.y, r.size.x, r.size.y, Color(0.08, 0.12, 0.16))
	if _fore.is_empty() or _fore_for != w.label():
		_fore_for = w.label()
		_fore = []
		for h in range(9, 21):
			_fore.append([h, w.state_at(h + 0.5)])
	var top := 1000.0
	for q in _fore:
		top = maxf(top, maxf(float(q[1].top), float(q[1].base)) + 200.0)
	var bw := r.size.x / _fore.size()
	for i in _fore.size():
		var s: Dictionary = _fore[i][1]
		var h := float(s.top) if s.blue else float(s.base)
		var hh := h / top * r.size.y
		_rect(r.position.x + bw * i + 1.0, r.end.y - hh, bw - 2.0, hh, Color(0.35, 0.6, 0.95) if s.blue else Color(0.95, 0.65, 0.25))
		if not s.blue:
			_rect(r.position.x + bw * i + 1.0, r.end.y - hh - 6.0, bw - 2.0, 6.0, Color(0.9, 0.93, 0.95))
		_text(r.position.x + bw * i, r.end.y + 13.0, str(_fore[i][0]), 10, DIM, HORIZONTAL_ALIGNMENT_CENTER, bw)
	for h in range(500, int(top), 500):
		var yy := r.end.y - h / top * r.size.y
		_line(Vector2(r.position.x, yy), Vector2(r.end.x, yy), Color(1, 1, 1, 0.18))
		_text(SX + 3.0, yy + 4.0, str(h), 9.5, DIM)
	var tx := r.position.x + clampf((w.time_of_day - 9.0) / 12.0, 0.0, 1.0) * r.size.x
	_line(Vector2(tx, r.position.y), Vector2(tx, r.end.y), Color(1, 0.3, 0.3), 1.5)
	_text(SX + 8.0, r.end.y + 34.0, _fit(w.label(), 12, SW - 16.0), 12)
	_text(SX + 8.0, r.end.y + 52.0, "Orange mit Wolken, blau: Blauthermik", 10.5, DIM)


var _fore := []
var _fore_for := ""


func _draw_menu() -> void:
	var it := _items(menu.back())
	msel = clampi(msel, 0, it.size() - 1)
	var rows := mini(it.size(), 13)
	var h := rows * 21.0 + 28.0
	var y := SY + SH - h
	_rect(SX, y, SW, h, Color(0.04, 0.07, 0.1, 0.96))
	_line(Vector2(SX, y), Vector2(SX + SW, y), Color(0.4, 0.65, 0.85), 1.5)
	var from := clampi(msel - rows / 2, 0, maxi(it.size() - rows, 0))
	var yy := y + 17.0
	for i in range(from, from + rows):
		var q: Dictionary = it[i]
		if i == msel:
			_rect(SX + 2.0, yy - 14.5, SW - 4.0, 20.0, Color(0.6, 0.42, 0.05) if adj else Color(0.18, 0.36, 0.54))
		var v := str(q.get("v", ""))
		var vw := _font.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		_text(SX + 8.0, yy, _fit(str(q.l), 13, SW - 24.0 - vw), 13, Color.WHITE if q.has("act") or q.has("adj") else DIM)
		_text(SX, yy, v, 13, AMBER, HORIZONTAL_ALIGNMENT_RIGHT, SW - 8.0)
		yy += 21.0
	var can: bool = it[msel].has("adj")
	_text(SX + 8.0, SY + SH - 6.0, "AUF/AB verstellen, MENÜ fertig" if adj else ("MENÜ, dann AUF/AB verstellen" if can else "AUF/AB wählen, MENÜ ausführen, MODE zurück"), 10.5, DIM)
