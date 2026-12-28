extends Node
## Tests für Anzeige, Ton und Streckenflugrechner. Sie brauchen die Einstellungen (Autoload
## Settings) und laufen deshalb als Szene:  godot --headless --path . res://tests/ui_tests.tscn

var _pass := 0
var _fail := 0
var _current := ""


func _ready() -> void:
	Settings.frozen = true
	for t in ["test_gear_warning", "test_wind_sound", "test_lx_nav", "test_radio", "test_ghost"]:
		_current = t
		var before := _pass + _fail
		var bad := _fail
		var ms := Time.get_ticks_msec()
		call(t)
		check(_pass + _fail > before, "Test hat nichts geprüft")
		print(("  ok    " if _fail == bad else "  FEHLER ") + t + "  (%.1f s)" % ((Time.get_ticks_msec() - ms) / 1000.0))
	print("\n%d Prüfungen bestanden, %d fehlgeschlagen" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		_pass += 1
	else:
		_fail += 1
		printerr("    [%s] %s" % [_current, msg])


func in_range(x: float, lo: float, hi: float, what: String) -> void:
	check(x >= lo and x <= hi, "%s = %.3f (erwartet %.3f bis %.3f)" % [what, x, lo, hi])


func make_terrain() -> Terrain:
	var t := Terrain.new()
	t.generate(4)
	return t


func make_computer(p: GliderParams, t: Terrain, w: Weather, pos: Vector3, kmh: float) -> SoaringComputer:
	var c := SoaringComputer.new()
	var g := Glider.new()
	g.flight = FlightModel.new(p)
	g.flight.ground_sampler = t.height_at
	g.flight.reset(pos, 0.0, kmh / 3.6)
	g.recorder.reset(pos)
	c.glider = g
	c.f = g.flight
	c.rec = g.recorder
	c.fc = FlightComputer.new()
	c.nav = Navigator.new()
	c.nav.setup(t, w)
	c.polar = Polar.new(p)
	c.weather = w
	c.terrain = t
	c.home = t.airfields[0]
	return c


## Fahrwerkwarnung wie beim LX: nur unter 200 m mit offenen Klappen. Hangflug bleibt still
func test_gear_warning() -> void:
	var g := Glider.new()
	g.flight = FlightModel.new(GliderParams.self_launcher())
	var h := HUD.new()
	h.player = g
	var f := g.flight
	f.reset(Vector3(0, 300, 0), 0.0, 110.0 / 3.6)
	f.on_ground = false
	f.gear_pos = 0.0
	for c in [[30.0, 0.0, false, "Hangflug 30 m über dem Boden"], [5.0, 0.0, false, "tiefer Überflug"], [150.0, 0.5, true, "Klappen offen in 150 m"],
			[350.0, 0.5, false, "Klappen offen in 350 m"], [150.0, 0.05, false, "Klappen fast zu"]]:
		f.agl = c[0]
		f.airbrake = c[1]
		check(h.gear_warning() == c[2], "%s: Fahrwerkwarnung %s" % [c[3], "an" if c[2] else "aus"])
	f.agl = 100.0
	f.airbrake = 0.5
	f.gear_pos = 1.0
	check(not h.gear_warning(), "Rad draußen: keine Warnung")
	check(not h.brake_warning(), "Klappen im Anflug sind erlaubt")
	f.motor_rpm = 1.0
	check(h.brake_warning(), "Klappen offen bei laufendem Motor: Warnung")
	h.free()
	g.free()


## Fahrtgeräusch bis über VNE: keine Einzelstöße (Knistern), kein Übersteuern, keine Sprünge
func test_wind_sound() -> void:
	for v in [30.0, 55.0, 70.0, 77.0, 85.0]:
		var a := VarioAudio.new()
		a._rng.seed = 5
		a.airspeed = v
		var peak := 0.0
		var x := PackedFloat32Array()
		for i in 60:
			if i == 30:
				a.airbrake = 1.0        # Klappen auf: Pegel muss gleiten
			for q in a.wind_samples(735, 1.0):
				x.append(q.y)
				peak = maxf(peak, absf(q.y))
		check(peak <= 0.701, "%d km/h: Spitze %.2f, nichts wird abgeschnitten" % [roundi(v * 3.6), peak])
		in_range(burst_ratio(x.slice(11000, 22000)), 0.0, 2.2, "%d km/h: lautestes Millisekundenstück gegen den Durchschnitt" % roundi(v * 3.6))
		a.free()


## Verhältnis der lautesten 3 ms zur mittleren Lautstärke im hohen Bereich (Differenzsignal,
## dort sitzt Knistern): gleichmäßiges Rauschen bleibt unter 2, Einzelstöße treiben es hoch
func burst_ratio(x: PackedFloat32Array) -> float:
	var n := 66
	var all := 0.0
	var top := 0.0
	var k := 0
	while (k + 1) * n < x.size():
		var e := 0.0
		for i in n:
			var d := x[k * n + i + 1] - x[k * n + i]
			e += d * d
		all += e
		top = maxf(top, e)
		k += 1
	return sqrt(top / maxf(all / k, 1e-12))


## Gerät bedienen: alle Seiten und Menüs aufrufen, Werte verstellen, Felder belegen
func test_lx_nav() -> void:
	var t := make_terrain()
	var w := Weather.new()
	w.apply_preset("normal")
	var st: Node = get_node("/root/Settings")
	st.frozen = true
	st.options["lx"] = {}
	var c := make_computer(GliderParams.self_launcher(), t, w, t.airfields[0].pos + Vector3(9000.0, 900.0, 0.0), 110.0)
	c.glider.player = PlayerController.new(c.f)
	c.nav.update(1.0, c.f, c.polar, 1.0, c.fc, false, c.home, [])
	var m := MapView.new()
	m.setup(t)
	var lx := LxNav.new()
	lx.setup(m)
	lx.bind(c, c.glider, [c.glider] as Array[Glider], false)
	check(lx.view == "apt", "freier Flug beginnt auf der Platzseite")
	var seen := []
	for i in 6:
		seen.append(lx.view)
		for q in int(LxNav.PAGES[lx.view]):
			for id in lx.boxes():
				check(SoaringComputer.BOXES.has(id), "Feld %s gibt es" % id)
			lx.press("nav_down")
		lx.press("nav_mode")
	seen.sort()
	check(seen == ["apt", "info", "near", "stat", "tp", "tsk"], "MODE geht durch alle sechs Hauptseiten")
	check(lx.view == "apt", "und wieder zurück")
	# MacCready: MENÜ, MENÜ, AUF, AUF, MENÜ
	var mc0 := c.glider.player.mc
	for a in ["nav_ok", "nav_ok", "nav_up", "nav_up", "nav_ok"]:
		lx.press(a)
	in_range(c.glider.player.mc, mc0 + 0.19, mc0 + 0.21, "MC über das Menü verstellt")
	lx.press("nav_mode")
	check(lx.menu.is_empty(), "MODE verlässt das Menü")
	# Near: zweiten Platz anfliegen
	lx.view = "near"
	lx.press("nav_down")
	var want := str(lx.near_list()[1].name)
	lx.press("nav_ok")
	lx.press("nav_ok")
	check(c.nav.mode == "apt" and str(c.nav.route[0].name) == want and lx.view == "apt", "Near führt zu %s" % want)
	# Feld umbelegen, nur diese Seite ändert sich
	lx.sub["apt"] = 0
	lx.layout = true
	lx.lsel = 1
	var before: Array = lx.boxes().duplicate()
	for a in ["nav_ok", "nav_down", "nav_ok", "nav_mode"]:
		lx.press(a)
	check(lx.boxes()[1] != before[1] and lx.boxes()[0] == before[0] and not lx.layout, "Feld neu belegt: %s statt %s" % [lx.boxes()[1], before[1]])
	check(LxNav.BOX_DEFAULT.nav0[1] == "brg", "Werkseinstellung bleibt unberührt")
	# jedes Menü baut sich auf und jeder Umschalter lässt sich drücken
	for name in ["main", "glide", "map", "air", "dev", "apt", "wp", "add", "task", "pt"]:
		var n := lx._items(name).size()
		check(n >= 1, "Menü %s mit %d Zeilen" % [name, n])
	for name in ["map", "air", "dev"]:
		for i in lx._items(name).size() - 1:
			lx._close()
			lx._open(name)
			lx.msel = i
			lx.press("nav_ok")
			lx.press("nav_up")
	# Strecke zusammenstellen, umkehren, streichen
	lx._close()
	c.nav.clear()
	for i in 3:
		lx._open("add")
		lx.msel = i
		lx.press("nav_ok")
	check(c.nav.route.size() == 3 and lx.view == "tsk", "Strecke aus drei Punkten")
	var first := str(c.nav.route[0].name)
	lx._open("task")
	lx.msel = 4
	lx.press("nav_ok")
	check(str(c.nav.route[2].name) == first, "Strecke umgekehrt")
	lx.msel = 0
	lx.press("nav_ok")
	lx.msel = 1
	lx.press("nav_ok")
	check(c.nav.route.size() == 2, "Punkt gestrichen")
	lx.mark()
	check(c.nav.marks.size() == 1, "Position gemerkt")
	# Seitenansicht reicht bis zum Ziel
	var s := lx.side_profile()
	check((s.ground as PackedFloat32Array).size() == 71 and s.d > 0.0, "Geländeschnitt berechnet")
	check(not st._keys.is_empty(), "Einstellungen vorhanden")
	lx.free()
	c.glider.free()


func test_radio() -> void:
	check(Radio.spoken("D-4711, Piste 29, Wind 250 Grad, 15 km/h").begins_with("Delta vier sieben eins eins, Piste zwo neun"), "Kennzeichen und Piste gesprochen: " + Radio.spoken("D-4711, Piste 29"))
	check(Radio.spoken("D-KABC") == "Delta Kilo Alfa Bravo Charlie", "Motorsegler buchstabiert")
	check(Radio.compass(0.0) == "nördlich" and Radio.compass(225.0) == "südwestlich" and Radio.compass(350.0) == "nördlich", "Himmelsrichtungen")
	var t := Terrain.new()
	t.generate(4)
	for a in t.airspace.list:
		if Airspace.KINDS[a.cls][2]:
			check(Radio.chance(a) > 0.0 or a.cls == "R", "%s: Freigabe möglich" % a.name)


## Geist: nur schnellere Läufe ersetzen den alten
func test_ghost() -> void:
	var g := Glider.new()
	g.flight = FlightModel.new(GliderParams.racer_15m())
	var c := FlightTrack.new(0.5)
	for i in 40:
		g.flight.position = Vector3(i * 15.0, 500.0, 0.0)
		g.flight.velocity = Vector3(30.0, 0.0, 0.0)
		c.add(i * 0.5, g)
	GhostRun.dir = "user://test_geister"
	var f := GhostRun.file_of("probe_racer15")
	if FileAccess.file_exists(f):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	check(GhostRun.save_run("probe_racer15", 20.0, [5.0, 12.0], c), "erster Lauf wird Geist")
	check(not GhostRun.save_run("probe_racer15", 21.0, [], c), "langsamerer Lauf ersetzt ihn nicht")
	check(GhostRun.save_run("probe_racer15", 19.0, [4.0], c), "schnellerer schon")
	var b := GhostRun.load_run("probe_racer15")
	check(float(b.total) == 19.0 and (b.track as FlightTrack).size() == c.size(), "Geist gelesen")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GhostRun.dir))
	GhostRun.dir = "user://geister"
	g.free()
