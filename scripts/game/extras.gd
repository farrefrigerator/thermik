class_name FlightExtras
extends Node
## Alles, was den Flug umgibt und nicht in main.gd gehört: Verschmutzung der Flügel,
## Stromleitungen, Funk, Aufzeichnung für Wiederholung und Geist, Hangflugwertung, Leben am Platz.
## main ruft begin() nach jedem Start, tick() im Physiktakt und frame() je Bild.

var main: Node
var replay := Replay.new()
var ghost: GhostRun
var radio := Radio.new()
var life := FieldLife.new()
var obstacle := {}                   ## Stromleitung voraus: {t, dist, name, over}
var _ob_t := 0.0
var _ob_beep := 0.0
var _soil_t := 0.0
var _soil_said := 0


func setup(m: Node) -> void:
	main = m
	ghost = GhostRun.new(m)
	replay.name = "Replay"
	add_child(replay)
	replay.setup(m)
	life.name = "Platzleben"
	add_child(life)
	radio.retrieve = life.call_crew
	radio.name = "Funk"
	radio.clicks = func() -> void: main.fx.squelch()
	m.gate_run.gate_passed.connect(_on_gate)
	m.gate_run.finished.connect(_on_run_done)
	m.gate_run.hour_started.connect(func() -> void: ghost.go(replay.clock))
	m.gate_run.hour_done.connect(func(km: float) -> void: _keep(ghost.finish(-km, _own_track())))
	m.race.finished.connect(_on_race_done)


## Weggehen, bevor die Flugzeuge des alten Flugs verschwinden
func leave() -> void:
	if replay.active:
		replay.stop()
	ghost.drop()
	life.clear()
	main.cockpit.rescue(main)


func begin() -> void:
	if radio.get_parent() == null:
		main._ui.add_child(radio)
		radio.setup(main)
	radio.reset()
	replay.reset()
	life.begin(main)
	var type: String = main.player.flight.params.id
	_starts = 0
	_legs = 0
	if main.gate_run.id != "" and (main.gate_run.hour or not main.gate_run.gates.is_empty()):
		ghost.begin("%s_%s" % [main.gate_run.id, type])
	elif main.race.active and main.race.task:
		ghost.begin("rennen_%s_%s" % [main.race.task.name, type])
	else:
		ghost.begin("")
	obstacle = {}
	_soil_said = 0
	_air_in = 0.0
	_air_done = ""


## Eigenes Flugzeug wird hier gerechnet und gespielt
func flying() -> bool:
	return main.playing and main.player != null and main.player.player != null and not main.player.remote


func tick(dt: float) -> void:
	if main.playing and main.player:
		replay.record(dt)
		_ghost(dt)
		if flying():
			radio.update(dt)
	_soil_t += dt
	if _soil_t >= 0.5:
		_soil(_soil_t)
		_soil_t = 0.0
	if flying():
		_power(dt)
		_air_t += dt
		if _air_t >= 0.5:
			_airspace(_air_t)
			_air_t = 0.0


# ---------------- Luftraumverletzung im Rennen ----------------

const AIR_PENALTY := 300.0           ## s Strafzeit je Einflug ohne Freigabe
var _air_t := 0.0
var _air_in := 0.0
var _air_done := ""


## Mehr als fünf Sekunden ohne Freigabe drin: einmal je Einflug fünf Minuten auf die Zeit
func _airspace(dt: float) -> void:
	var pr: Dictionary = main.player.progress
	if not main.race_airspace or not bool(pr.get("started", false)) or bool(pr.get("finished", false)) or bool(pr.get("out", false)):
		return
	var a: String = main.terrain.airspace.intruded(main.player.flight.position, main.terrain.airspace.released)
	if a == "":
		_air_in = 0.0
		_air_done = ""
		return
	_air_in += dt
	if _air_in > 5.0 and _air_done == "":
		_air_done = a
		pr.air_pen = float(pr.get("air_pen", 0.0)) + AIR_PENALTY
		main.hud.message("Luftraumverletzung %s: 5 Minuten Strafzeit (Freigabe vorher über Funk, Taste %s)" % [a, Settings.key_for("radio")], 8.0)


# ---------------- Geist ----------------

var _starts := 0
var _legs := 0


func _own_track() -> FlightTrack:
	return replay.tracks.get(main.player.net_id)


func _on_gate(i: int, _ok: bool) -> void:
	if i == 0:
		ghost.go(replay.clock)
		main.gate_run.note = ""
	else:
		main.gate_run.note = ghost.split()


func _on_run_done(seconds: float, _missed: int) -> void:
	_keep(ghost.finish(seconds, _own_track()))


## Neue Bestzeit: beim nächsten Mal fliegt sie mit
func _keep(saved: bool) -> void:
	if saved and Settings.get_opt("ghost", true):
		main.hud.message("Dieser Flug fliegt beim nächsten Mal als Geist mit", 7.0)


func _on_race_done(g: Glider) -> void:
	if g == main.player:
		_keep(ghost.finish(main.race.task_time(g), _own_track()))


func _ghost(dt: float) -> void:
	if ghost.key == "":
		return
	ghost.update(dt)
	if main.gate_run.id != "":
		if ghost.t >= 0.0 and not main.gate_run.running and not main.gate_run.done:
			ghost.t = -1.0           # zurück an den Start
			if ghost.body:
				ghost.body.visible = false
		return
	# Rennen: Abflug und Wendepunkte am Fortschritt ablesen
	var pr: Dictionary = main.player.progress
	if bool(pr.get("started", false)) and int(pr.get("start_count", 0)) > _starts:
		_starts = int(pr.start_count)
		_legs = 1
		ghost.go(replay.clock)
	elif int(pr.get("next", 0)) > _legs and _legs > 0 and not bool(pr.get("finished", false)):
		_legs = int(pr.next)
		var s := ghost.split()
		if s != "":
			main.hud.message("Wendepunkt: " + s, 5.0)


func _process(dt: float) -> void:
	if main and main.playing and main.player and not replay.active:
		life.update(dt)


## Für den Spielstand
func state() -> Dictionary:
	return {"replay": replay.state(), "ghost_t": ghost.t, "splits": ghost.splits, "starts": _starts, "legs": _legs}


func set_state(d: Dictionary) -> void:
	if d.is_empty():
		return
	replay.set_state(d.get("replay", {}))
	_starts = int(d.get("starts", 0))
	_legs = int(d.get("legs", 0))
	if float(d.get("ghost_t", -1.0)) >= 0.0:
		ghost.go(replay.clock, float(d.ghost_t))
		ghost.splits = (d.get("splits", []) as Array).duplicate()


func soil_on() -> bool:
	return bool(Settings.get_opt("wing_soil", true)) and main.gate_run.id == "" and main.lesson == null


func _soil(dt: float) -> void:
	if not soil_on():
		return
	for g: Glider in main.gliders:
		if not g.remote:
			WingSoil.update(g.flight, main.field, dt, int(main.cfg.get("season", 1)))
			# wer Putzer hat und auf Strecke ist, putzt auch: KI bei jedem Viertel Dreck
			if g.ai and g.flight.bugs > 0.3 and g.flight.wiping <= 0.0 and g.ai.state == AIPilot.State.CRUISE:
				WingSoil.wipe(g.flight)
	if not flying():
		return
	var f: FlightModel = main.player.flight
	var step := 3 if f.wet > 0.4 else int(f.bugs / 0.34)
	if step > _soil_said:
		if f.wet > 0.4:
			main.hud.message("Flügel nass: sinkt mehr und reißt früher ab, 10 km/h schneller fliegen", 6.0)
		else:
			main.hud.message("Mücken auf den Flügeln: Gleitzahl %d %% schlechter%s" % [roundi(WingSoil.loss(f, main.hud.polar)),
				" (Taste %s putzt)" % Settings.key_for("wipe") if f.params.wipers else ""], 6.0)
	_soil_said = step


func wipe() -> void:
	main.hud.message(WingSoil.wipe(main.player.flight), 4.0)


# ---------------- Stromleitungen ----------------

func _power(dt: float) -> void:
	var f: FlightModel = main.player.flight
	var pw: PowerLines = main.terrain.power
	if pw == null or f.on_ground or f.crashed or f.agl > 260.0:
		obstacle = {}
		return
	if f.agl < 75.0 and bool(main.cfg.get("collisions", Settings.get_opt("collisions", true))):
		var why := pw.hit(f.position, f.params.span)
		if why != "":
			f._crash(why)
			return
	_ob_beep -= dt
	_ob_t -= dt
	if _ob_t > 0.0:
		return
	_ob_t = 0.2
	obstacle = pw.ahead(f.position, f.velocity) if Settings.get_opt("obstacle_warn", true) else {}
	if not obstacle.is_empty() and _ob_beep <= 0.0 and Settings.get_opt("flarm_sound", true):
		_ob_beep = 0.5 if float(obstacle.t) < 5.0 else 1.1
		main.audio.cue([[1350.0, 0.08], [0.0, 0.04], [1350.0, 0.08]])
