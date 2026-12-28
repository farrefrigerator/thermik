class_name PlayChecks
extends RefCounted
## Prüfungen im laufenden Spiel für alles rund um den Flug (tests/play.sh, Teil "neu" und "geist"):
## Cockpit, Funk, Wiederholung, Auswertung, Leben am Platz, Rückholer, Luftraumstrafe, Geist.


static func extras(m: Node, ok: Callable, key: Callable, free: Dictionary) -> void:
	var tree := m.get_tree()
	var wait := func(sec: float) -> void: await tree.create_timer(sec).timeout
	Settings.options["cockpit_3d"] = true
	Settings.options["field_life"] = true
	Settings.options["airspace"] = true
	# Cockpit
	m.start_game(free)
	await wait.call(0.5)
	var idx: int = m.lx.get_index()
	m.camera.mode = CameraRig.Mode.COCKPIT
	await wait.call(0.3)
	ok.call(m.cockpit.visible and m.lx.get_parent() is SubViewport and m.hud.panel_3d, "Cockpit: Instrumente und Rechner im Brett")
	await key.call(KEY_5)
	ok.call(not m.lx.menu.is_empty(), "Rechner im Brett bedienbar")
	await key.call(KEY_2)
	ok.call(m.lx.menu.is_empty(), "und das Menü schließt wieder")
	Settings.options["cockpit_3d"] = false
	await wait.call(0.2)
	ok.call(not m.cockpit.visible and m.lx.get_parent() == m._ui, "Option aus: Einblendung wie früher")
	Settings.options["cockpit_3d"] = true
	await wait.call(0.2)
	m.start_game(free)
	m.camera.mode = CameraRig.Mode.COCKPIT
	await wait.call(0.3)
	ok.call(is_instance_valid(m.lx) and is_instance_valid(m.cockpit) and m.cockpit.glider == m.player, "Neuer Flug aus dem Cockpit heraus")
	m.camera.mode = CameraRig.Mode.CHASE
	await wait.call(0.2)
	ok.call(m.lx.get_parent() == m._ui and m.lx.get_index() == idx, "Außensicht: Rechner wieder an seinem Platz")
	# Funk
	var radio: Radio = m.extras.radio
	var dm: Dictionary = m.terrain.airspace.list.filter(func(q: Dictionary) -> bool: return q.name == "Münster-Osnabrück")[0]
	var at := (dm.box as Rect2).get_center()
	m.player.place(Vector3(at.x, 1000.0, at.y), 0.0, 30.0)
	await wait.call(0.3)
	var page: int = m.lx.page()
	await key.call(KEY_0)
	ok.call(radio.open, "Taste 0 öffnet das Funkmenü")
	var n := -1
	for i in radio._menu.size():
		if str(radio._menu[i][0]).begins_with("Freigabe erbitten") and str(radio._menu[i][0]).contains("Münster"):
			n = i
	ok.call(n >= 0, "Freigabe für Münster steht zur Wahl")
	if n >= 0:
		await key.call(KEY_1 + n)
	ok.call(not radio.open and radio.log.size() > 0 and radio.log[-1][3] and m.lx.page() == page and m.bladder.bag == 0.0, "Ziffer sendet und löst sonst nichts aus")
	Engine.time_scale = 6.0
	var cleared := false
	for i in 90:
		await wait.call(1.0)
		cleared = m.terrain.airspace.released.has(dm.id)
		if cleared:
			break
		if not radio._readback.is_empty():
			radio._read_back()               # Freigabe gilt erst mit dem Zurücklesen
			continue
		if i == 20:                      # Lotse will erst warten lassen: den Würfel überspringen
			radio._queue.clear()
			radio._grant(dm, radio._controller(dm))
	ok.call(cleared, "Freigabe über Funk kommt (%s)" % str(radio.log[-1][1]))
	Engine.time_scale = 1.0
	# Wiederholung aus dem Cockpit
	m.camera.mode = CameraRig.Mode.COCKPIT
	await wait.call(1.0)
	ok.call(m.extras.replay.start(), "Wiederholung startet")
	await tree.create_timer(0.5, true).timeout
	ok.call(m.extras.replay._puppets.size() > 0, "Doppelgänger fliegen")
	m.extras.replay.stop()
	m._resume()
	await wait.call(0.3)
	ok.call(m.playing and not tree.paused and m.cockpit.visible, "danach geht der Flug im Cockpit weiter")
	# Spielstand: Aufzeichnung, Funkfreigaben und Geistuhr kommen mit
	var len0: int = m.extras._own_track().size()
	var slot: String = m.save_game("", "Testspeicher")
	m.start_game(free)
	ok.call(m.extras._own_track() == null or m.extras._own_track().size() < len0, "neuer Flug beginnt mit leerer Aufzeichnung")
	ok.call(slot != "" and m.load_game(slot) and m.extras._own_track().size() >= len0 and not m.extras._own_track().masses.is_empty(), "Spielstand bringt die Aufzeichnung zurück (%d Punkte)" % len0)
	if slot != "":
		SaveGame.remove(slot)
	await wait.call(0.3)
	# Auswertung
	m.menu.show_menu(true)
	m.menu._open_analysis()
	ok.call(m.menu._analysis.track != null, "Auswertung kennt die Aufzeichnung")
	m.menu.hide()
	m._resume()


static func field(m: Node, ok: Callable, free: Dictionary) -> void:
	var tree := m.get_tree()
	var wait := func(sec: float) -> void: await tree.create_timer(sec).timeout
	Settings.options["field_life"] = true
	Settings.options["airspace"] = true
	var radio: Radio = m.extras.radio
	m.start_game(free)
	await wait.call(0.5)
	# Außenlandung und Rückholer
	m.camera.mode = CameraRig.Mode.CHASE
	m.player.flight.place_on_ground(Vector3(-55000, 0, -40000), 1.5)
	await wait.call(0.3)
	var names: Array = radio.options().map(func(o: Array) -> String: return o[0])
	ok.call(str(names).contains("Rückholer"), "Nach der Außenlandung: Rückholer rufen")
	radio._call_retrieve()
	Engine.time_scale = 6.0
	for i in 90:
		await wait.call(1.0)
		if m.extras.life.crew_state == "da":
			break
	ok.call(m.extras.life.crew_state == "da", "Rückholer kommt an")
	names = radio.options().map(func(o: Array) -> String: return o[0])
	ok.call(str(names).contains("Abbauen"), "Abbauen steht zur Wahl")
	for o in radio.options():
		if str(o[0]).begins_with("Abbauen"):
			(o[1] as Callable).call()
	await wait.call(5.0)
	Engine.time_scale = 1.0
	m.player.flight.place_on_ground(Vector3(-50000, 0, -30000), 1.5)
	radio._call_retrieve()
	m.extras.life.call_crew()
	m._reset_player()
	await wait.call(0.5)
	ok.call(m.extras.life.crew_state == "", "Zurücksetzen schickt den Rückholer heim")
	ok.call(m.extras.life.crew == null and not m.player.flight.on_ground, "und dann geht es von vorn los")
	# Leben am Platz beim Windenstart
	var wcfg := free.duplicate()
	wcfg.launch = "winch"
	wcfg.glider = "ka8"
	m.start_game(wcfg)
	await wait.call(4.0)
	ok.call(m.extras.life.people.size() > 15 and m.extras.life._lepo != null, "Leute, Autos und Lepo am Platz: %d" % m.extras.life.people.size())
	ok.call(m.extras.life._runner_l != null, "Helfer hält die Fläche")
	Engine.time_scale = 6.0
	for i in 120:
		await wait.call(1.0)
		if m.extras.life._lepo_t >= 0.0:
			break
	ok.call(m.extras.life._lepo_t >= 0.0, "Lepo fährt nach dem Start los")
	ok.call(not m.player.flight.crashed and m.player.flight.agl > 200.0, "Ka 8 an der Winde oben: %d m" % roundi(m.player.flight.agl))
	Engine.time_scale = 1.0
	# Strafzeit im Rennen
	Settings.options["race_airspace"] = true
	m.start_game({"mode": "race", "task": 0, "weather": "normal", "glider": "racer15", "npcs": 0, "start_time": 13.0, "launch": "air"})
	await wait.call(0.3)
	m.player.progress.started = true
	m.player.progress.start_t = m.race.race_time
	var dm: Dictionary = m.terrain.airspace.list.filter(func(q: Dictionary) -> bool: return q.name == "Münster-Osnabrück")[0]
	var at := (dm.box as Rect2).get_center()
	m.player.place(Vector3(at.x, 1000.0, at.y), 0.0, 30.0)
	await wait.call(7.0)
	ok.call(float(m.player.progress.get("air_pen", 0.0)) == FlightExtras.AIR_PENALTY, "Luftraum ohne Freigabe: fünf Minuten Strafe, nur einmal")
	m.race._finish(m.player)
	ok.call(m.race.task_time(m.player) > 300.0, "Strafe steht in der Zeit: %d s" % roundi(m.race.task_time(m.player)))


## Geist auf der Tiefflugstrecke: erster Lauf wird gespeichert, beim zweiten fliegt er mit
static func ghost(m: Node, ok: Callable, free: Dictionary) -> void:
	var tree := m.get_tree()
	GhostRun.dir = "user://test_geister"
	Settings.options["ghost"] = true
	var cfg := free.duplicate()
	cfg.sport = "kamm"
	for run in 2:
		if run == 0:
			m.start_game(cfg)
		else:
			m._reset_player()             # Zurück an den Start, ohne neuen Flug
		await tree.create_timer(0.4).timeout
		for g in m.gate_run.gates:
			var d: Vector2 = g.n
			m.player.place((g.pos as Vector3) - Vector3(d.x, 0, d.y) * 25.0 + Vector3.UP * 5.0, atan2(d.x, -d.y), 45.0)
			m.gate_run._prev = Vector3.INF
			await tree.create_timer(1.0 if run == 0 else 0.9).timeout
			if run == 1 and m.gate_run.next == 2:
				ok.call(m.extras.ghost.body != null and m.extras.ghost.body.visible, "Geist fliegt mit")
				ok.call(m.gate_run.note != "", "Vergleich am Tor: " + m.gate_run.note)
		ok.call(m.extras.ghost.body == null or not m.extras.ghost.body.visible, "Geist verschwindet nach dem Ziel")
		ok.call(m.gate_run.done, "Lauf %d im Ziel" % (run + 1))
	var f := GhostRun.file_of("kamm_motor18")
	ok.call(FileAccess.file_exists(f), "Geist gespeichert")
	for q in DirAccess.get_files_at(GhostRun.dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GhostRun.dir + "/" + q))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GhostRun.dir))


## Künstlicher Flug mit Fehlern für das Bild der Auswertung (--autotest --analysis --demo)
static func demo_flight(m: Node) -> void:
	var tr: FlightTrack = m.extras._own_track()
	var g: Glider = m.player
	var f := g.flight
	var pos := f.position
	var t := m.extras.replay.clock as float
	var hdg := 0.0
	for q in [["g", 300, 0.0, 26.0], ["k", 70, 0.6, 26.0], ["k", 330, 2.3, 26.0], ["k", 110, 0.4, 26.0], ["g", 420, 40.0, 27.0], ["g", 260, -40.0, 27.0],
			["k", 420, 1.4, 26.0], ["g", 500, 10.0, 60.0], ["k", 120, 0.1, 26.0], ["g", 200, 10.0, 40.0], ["k", 300, 2.6, 26.0]]:
		for i in int(q[1]):
			t += 1.0
			hdg = hdg + 15.0 if q[0] == "k" else float(q[2])
			var up: float = q[2] if q[0] == "k" else -m.hud.polar.best_sink_at(q[3])
			var d := Vector3(sin(deg_to_rad(hdg)), 0, -cos(deg_to_rad(hdg)))
			pos += d * float(q[3]) + Vector3.UP * up
			f.position = pos
			f.velocity = d * float(q[3]) + Vector3.UP * up
			f.ias = q[3]
			f.te_vario = up
			f.agl = 800.0
			f.on_ground = false
			tr.add(t, g)
			g.recorder.update(1.0, f, q[0] == "k")
