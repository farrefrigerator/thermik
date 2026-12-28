class_name NetGame
extends Node
## Mehrspieler im Flug. Aufteilung:
##   Jeder rechnet sein eigenes Flugzeug (120 Hz, kein Eingabeverzug) und schickt
##   20-mal pro Sekunde den Zustand. Der Host rechnet zusätzlich die KI, die Uhr des
##   Rennens, die Tageszeit und den Thermikbestand und verteilt alles. Wer ein Flugzeug
##   rechnet, wertet es auch (Startlinie, Wendepunkte) und meldet den Fortschritt.
## Zustandspaket: f64 Absenderuhr, f32 Rennzeit, f32 Tageszeit, u8 Anzahl, je Flugzeug
##   u8 Nummer, 3 f32 Position, 4 f32 Lage, 3 f32 Geschwindigkeit, 8 f32 Werte, u8 Flags.

const SEND_HZ := 20.0
const THERMAL_EVERY := 8.0
const PROGRESS_EVERY := 1.0

var main: Node
var gliders: Array[Glider] = []
var owner_of := {}                 ## Netz-ID -> Peer, der das Flugzeug rechnet
var _send_t := 0.0
var _th_t := 0.0
var _prog_t := 0.0
var _chat: LineEdit
var _running := false


func begin(m: Node, gs: Array[Glider], owners: Dictionary) -> void:
	main = m
	gliders = gs
	owner_of = owners
	_running = true
	_send_t = 0.0
	_th_t = 0.0
	_prog_t = 0.0
	if not Net.states_received.is_connected(_on_states):
		Net.states_received.connect(_on_states)
		Net.thermals_received.connect(_on_thermals)
		Net.event_received.connect(_on_event)
		Net.peer_left.connect(_on_peer_left)
	if _chat == null:
		_build_chat()


func stop() -> void:
	_running = false
	close_chat()


func _index_of(net_id: String) -> int:
	for i in gliders.size():
		if gliders[i].net_id == net_id:
			return i
	return -1


# ------------------------------------------------------------------
# Senden
# ------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not _running or not Net.active:
		return
	_send_t += dt
	if _send_t >= 1.0 / SEND_HZ:
		_send_t = 0.0
		_send_states()
	_prog_t += dt
	if _prog_t >= PROGRESS_EVERY:
		_prog_t = 0.0
		_send_progress()
	if Net.hosting:
		_th_t += dt
		if _th_t >= THERMAL_EVERY:
			_th_t = 0.0
			Net.send_thermals(main.field.snapshot())


func _send_states() -> void:
	var own: Array[int] = []
	for i in gliders.size():
		if not gliders[i].remote:
			own.append(i)
	if own.is_empty():
		return
	var b := StreamPeerBuffer.new()
	b.put_double(Time.get_ticks_usec() / 1e6)
	b.put_float(main.race.race_time)
	b.put_float(main.weather.time_of_day)
	b.put_u8(own.size())
	for i in own:
		var g := gliders[i]
		var f := g.flight
		b.put_u8(i)
		b.put_float(f.position.x)
		b.put_float(f.position.y)
		b.put_float(f.position.z)
		var q := f.basis.orthonormalized().get_rotation_quaternion()
		b.put_float(q.x)
		b.put_float(q.y)
		b.put_float(q.z)
		b.put_float(q.w)
		b.put_float(f.velocity.x)
		b.put_float(f.velocity.y)
		b.put_float(f.velocity.z)
		for v in g.net_values():
			b.put_float(v)
		b.put_u8(g.net_flags())
	Net.send_state(b.data_array)


func _send_progress() -> void:
	if Net.hosting:
		# Host: Fortschritt und KI-Zustand aller Flugzeuge an alle
		var all := {}
		for g in gliders:
			all[g.net_id] = {"p": RaceManager.net_progress(g), "s": (g.launch_status() if g.launch and g.launch.phase != Launch.Phase.DONE else g.ai.status) if g.ai else g.net_status}
		Net.send_event("progs", all)
	else:
		var me: Glider = main.player
		Net.send_event("prog", {"id": me.net_id, "p": RaceManager.net_progress(me)})


## Meldung an alle (z. B. "Anna: Abflug", "Bruch", "im Ziel")
func say(text: String) -> void:
	Net.send_event("msg", {"t": text})


# ------------------------------------------------------------------
# Empfangen
# ------------------------------------------------------------------

func _on_states(from: int, data: PackedByteArray) -> void:
	if not _running:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	if data.size() < 17:
		return
	var t := b.get_double()
	var rt := b.get_float()
	var tod := b.get_float()
	var n := b.get_u8()
	if from == 1 and not Net.hosting:
		# Uhr des Rennens und Tageszeit kommen vom Host
		if main.race.active:
			main.race.race_time = rt if absf(main.race.race_time - rt) > 1.0 else lerpf(main.race.race_time, rt, 0.1)
		main.weather.time_of_day = tod
	for k in n:
		if b.get_available_bytes() < 74:
			return
		var i := b.get_u8()
		var pos := Vector3(b.get_float(), b.get_float(), b.get_float())
		var q := Quaternion(b.get_float(), b.get_float(), b.get_float(), b.get_float())
		var vel := Vector3(b.get_float(), b.get_float(), b.get_float())
		var vals := PackedFloat32Array()
		vals.resize(8)
		for j in 8:
			vals[j] = b.get_float()
		var flags := b.get_u8()
		if i >= gliders.size():
			continue
		var g := gliders[i]
		if not g.remote:
			continue
		# Ein Client darf nur sein eigenes Flugzeug melden
		if Net.hosting and int(owner_of.get(g.net_id, -1)) != from:
			continue
		g.push_net_state(t, pos, q.normalized(), vel, vals, flags)
	if Net.hosting and from != 1:
		# Weiterreichen an die übrigen Clients
		for pid in Net.players.keys():
			if pid != 1 and pid != from:
				Net.send_state(data, pid)


func _on_thermals(data: PackedFloat64Array) -> void:
	if _running and not Net.hosting:
		main.field.apply_snapshot(data)


func _on_event(from: int, kind: String, d: Dictionary) -> void:
	match kind:
		"prog":
			if Net.hosting and _running:
				var i := _index_of(str(d.get("id", "")))
				if i >= 0 and int(owner_of.get(gliders[i].net_id, -1)) == from:
					RaceManager.apply_net_progress(gliders[i], d.get("p", {}))
		"progs":
			if _running:
				for id in d.keys():
					var i := _index_of(str(id))
					if i >= 0 and gliders[i].remote:
						RaceManager.apply_net_progress(gliders[i], d[id].get("p", {}))
						gliders[i].net_status = str(d[id].get("s", ""))
		"msg":
			if Net.hosting:
				_relay(from, kind, d)
			if _running:
				main.hud.message(str(d.get("t", "")), 3.0)
		"chat":
			if Net.hosting:
				_relay(from, kind, d)
			main.hud.message("%s: %s" % [d.get("n", "?"), d.get("t", "")], 6.0)
		"left":
			_mark_left(str(d.get("id", "")), str(d.get("n", "")))
		"lobby":
			main.mp_back_to_lobby()
		"ctrl_in", "press", "ctrl_req", "ctrl":
			main.crew_event(kind, d)


func _relay(from: int, kind: String, d: Dictionary) -> void:
	for pid in Net.players.keys():
		if pid != 1 and pid != from:
			Net.send_event(kind, d, pid)


func _on_peer_left(peer: int, pilot: String) -> void:
	var id := "p%d" % peer
	_mark_left(id, pilot)
	if Net.hosting:
		Net.send_event("left", {"id": id, "n": pilot})


## Spieler hat das Spiel verlassen: Flugzeug ausblenden, im Rennen als ausgeschieden werten
func _mark_left(net_id: String, pilot: String) -> void:
	var i := _index_of(net_id)
	if i < 0:
		return
	var g := gliders[i]
	if g.left_game:
		return
	g.left_game = true
	g.visible = false
	g.flight.crashed = true
	if g.progress.has("out"):
		g.progress.out = true
	if _running:
		main.hud.message("%s hat das Spiel verlassen" % (pilot if pilot != "" else g.pilot_name), 4.0)


# ------------------------------------------------------------------
# Chat (Eingabetaste)
# ------------------------------------------------------------------

func _build_chat() -> void:
	_chat = LineEdit.new()
	_chat.placeholder_text = "Nachricht an alle, Eingabe = senden, Esc = abbrechen"
	_chat.custom_minimum_size = Vector2(520, 0)
	_chat.visible = false
	_chat.max_length = 120
	_chat.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_chat.offset_left = 20
	_chat.offset_right = 540
	_chat.offset_top = -330
	_chat.offset_bottom = -296
	_chat.text_submitted.connect(_on_chat_submit)
	_chat.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			close_chat()
			_chat.accept_event())
	main._ui.add_child(_chat)


func chat_open() -> bool:
	return _chat != null and _chat.visible


func open_chat() -> void:
	if _chat == null:
		return
	_chat.text = ""
	_chat.visible = true
	_chat.grab_focus()
	if main.player and main.player.player:
		main.player.player.input_blocked = true


func close_chat() -> void:
	if _chat == null:
		return
	_chat.visible = false
	_chat.release_focus()
	if main and main.player and main.player.player:
		main.player.player.input_blocked = false


func _on_chat_submit(text: String) -> void:
	text = text.strip_edges()
	close_chat()
	if text == "":
		return
	var me := str(Net.my_info().get("name", "Ich"))
	Net.send_event("chat", {"n": me, "t": text})
	main.hud.message("%s: %s" % [me, text], 6.0)
