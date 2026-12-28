extends Node
## Autoload "Net": Mehrspieler im lokalen Netz.
## Verbindung über ENet (UDP, Port 47010), ein Spieler hostet, bis zu 7 treten bei.
## Der Host ruft sich jede Sekunde per Broadcast im Netz aus (Port 47011), damit die
## anderen ihn ohne IP-Eingabe finden. Hier liegen Verbindung, Lobby und der
## Nachrichtentransport; was die Nachrichten im Flug bedeuten, regelt NetGame.

signal lobby_changed
signal status(text: String)
signal start_received(cfg: Dictionary, thermals: PackedFloat64Array)
signal states_received(from: int, data: PackedByteArray)
signal thermals_received(data: PackedFloat64Array)
signal event_received(from: int, kind: String, data: Dictionary)
signal session_ended(reason: String)
signal peer_left(peer: int, pilot: String)

const PORT := 47010
const DISCOVERY_PORT := 47011
const MAX_PLAYERS := 8
const GAME_TAG := "thermik-lan"
const COLORS := [
	Color(0.9, 0.1, 0.1), Color(0.15, 0.45, 1.0), Color(0.1, 0.75, 0.25), Color(1.0, 0.6, 0.05),
	Color(0.7, 0.25, 0.9), Color(0.05, 0.8, 0.85), Color(1.0, 0.9, 0.1), Color(1.0, 0.45, 0.75),
]
const COLOR_NAMES := ["Rot", "Blau", "Grün", "Orange", "Lila", "Türkis", "Gelb", "Rosa"]

var version := "dev"              ## Programmstand (aus version.txt); muss bei allen gleich sein
var world_hash := 0               ## Prüfsumme von Gelände und Aufgaben (Abweichung = Warnung)
var active := false               ## verbunden (als Host oder Client)
var hosting := false
var in_game := false              ## ein Flug läuft (Beitreten dann nicht möglich)
var players := {}                 ## Peer-ID -> {name, color, glider, ballast, ready}
var settings := {}                ## Spieleinstellungen des Hosts
var found := {}                   ## Spiele im Netz: IP -> {name, players, state, version, seen}

var _bc: PacketPeerUDP
var _bc_t := 0.0
var _listen: PacketPeerUDP
var _my_info := {}
var _connecting := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists("res://version.txt"):
		version = FileAccess.get_file_as_string("res://version.txt").strip_edges()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1


func is_client() -> bool:
	return active and not hosting


# ------------------------------------------------------------------
# Verbinden und Trennen
# ------------------------------------------------------------------

func host(info: Dictionary) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		status.emit("Hosten nicht möglich (Port %d belegt? Läuft das Spiel schon einmal?)" % PORT)
		return false
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = true
	in_game = false
	_my_info = _clean_info(info)
	_my_info.ready = true
	players = {1: _my_info.duplicate()}
	_bc = PacketPeerUDP.new()
	_bc.set_broadcast_enabled(true)
	_bc_t = 99.0
	status.emit("Spiel eröffnet. Die anderen finden es unter \"Gefundene Spiele\" oder per IP %s" % ", ".join(local_ips()))
	lobby_changed.emit()
	return true


func join(ip: String, info: Dictionary) -> bool:
	leave()
	ip = ip.strip_edges()
	if not ip.is_valid_ip_address():
		var resolved := IP.resolve_hostname(ip, IP.TYPE_IPV4)
		if resolved == "":
			status.emit("Adresse \"%s\" nicht gefunden" % ip)
			return false
		ip = resolved
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		status.emit("Verbindung nicht möglich (%s)" % error_string(err))
		return false
	multiplayer.multiplayer_peer = peer
	active = true
	hosting = false
	in_game = false
	_connecting = true
	_my_info = _clean_info(info)
	_my_info.ready = false
	players = {}
	status.emit("Verbinde mit %s …" % ip)
	lobby_changed.emit()
	return true


func leave() -> void:
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var was := active
	active = false
	hosting = false
	in_game = false
	_connecting = false
	players = {}
	_bc = null
	if was:
		lobby_changed.emit()


## Eigene IPv4-Adressen im lokalen Netz (zum Ansagen an die Mitspieler)
func local_ips() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10.") or _is_172_private(a):
			out.append(a)
	return out


func _is_172_private(a: String) -> bool:
	if not a.begins_with("172."):
		return false
	var b := int(a.split(".")[1])
	return b >= 16 and b <= 31


func _clean_info(info: Dictionary) -> Dictionary:
	var name := str(info.get("name", "Pilot")).strip_edges().left(16)
	if name == "":
		name = "Pilot"
	return {"name": name, "color": clampi(int(info.get("color", 0)), 0, COLORS.size() - 1),
		"glider": str(info.get("glider", "racer15")), "ballast": clampf(float(info.get("ballast", 0.0)), 0.0, 1.0),
		"ready": bool(info.get("ready", false)), "seat": int(info.get("seat", 0))}


# ------------------------------------------------------------------
# Spielsuche im Netz
# ------------------------------------------------------------------

func start_discovery() -> void:
	if _listen != null:
		return
	_listen = PacketPeerUDP.new()
	if _listen.bind(DISCOVERY_PORT) != OK:
		# Port belegt (zweite Instanz auf demselben Rechner): dann eben nur per IP
		_listen = null


func stop_discovery() -> void:
	if _listen:
		_listen.close()
	_listen = null
	found.clear()


func _process(dt: float) -> void:
	if hosting and _bc != null:
		_bc_t += dt
		if _bc_t >= 1.0:
			_bc_t = 0.0
			_announce()
	if _listen != null:
		while _listen.get_available_packet_count() > 0:
			var pkt := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			var d: Variant = JSON.parse_string(pkt.get_string_from_utf8())
			if d is Dictionary and d.get("g", "") == GAME_TAG:
				found[ip] = {"name": str(d.get("name", "?")), "players": int(d.get("n", 1)),
					"state": str(d.get("s", "lobby")), "version": str(d.get("v", "")),
					"seen": Time.get_ticks_msec()}
		for ip in found.keys():
			if Time.get_ticks_msec() - int(found[ip].seen) > 4000:
				found.erase(ip)


func _announce() -> void:
	var msg := JSON.stringify({"g": GAME_TAG, "v": version, "name": str(_my_info.get("name", "Host")),
		"n": players.size(), "s": "game" if in_game else "lobby"}).to_utf8_buffer()
	var targets := ["255.255.255.255"]
	for a in local_ips():
		var p := a.split(".")
		targets.append("%s.%s.%s.255" % [p[0], p[1], p[2]])
	for t in targets:
		_bc.set_dest_address(t, DISCOVERY_PORT)
		_bc.put_packet(msg)


# ------------------------------------------------------------------
# Lobby
# ------------------------------------------------------------------

func my_info() -> Dictionary:
	return _my_info


## Eigene Angaben ändern (Flugzeug, Ballast, Farbe, bereit)
func set_my_info(info: Dictionary) -> void:
	for k in info.keys():
		_my_info[k] = info[k]
	_my_info = _clean_info(_my_info)
	if not active:
		return
	if hosting:
		_my_info.ready = true
		players[1] = _my_info.duplicate()
		_broadcast_lobby()
	else:
		_c_update.rpc_id(1, _my_info)


## Host: Spieleinstellungen ändern (Modus, Aufgabe, Wetter …)
func set_settings(s: Dictionary) -> void:
	if not hosting:
		return
	settings = s.duplicate()
	_broadcast_lobby()


func all_ready() -> bool:
	for id in players.keys():
		if not bool(players[id].ready):
			return false
	return true


func _broadcast_lobby() -> void:
	lobby_changed.emit()
	if hosting:
		_s_lobby.rpc(players, settings)


func _unique_name(want: String, id: int) -> String:
	var name := want
	var n := 2
	while true:
		var taken := false
		for pid in players.keys():
			if pid != id and str(players[pid].name) == name:
				taken = true
		if not taken:
			return name
		name = "%s %d" % [want, n]
		n += 1
	return name


func _on_peer_connected(_id: int) -> void:
	pass   # erst die Begrüßung (_c_hello) nimmt den Spieler auf


func _on_peer_disconnected(id: int) -> void:
	if not hosting or not players.has(id):
		return
	var name := str(players[id].name)
	players.erase(id)
	peer_left.emit(id, name)
	status.emit("%s hat das Spiel verlassen" % name)
	_broadcast_lobby()


func _on_connected() -> void:
	_connecting = false
	_c_hello.rpc_id(1, _my_info, version, world_hash, int(Settings.get_opt("world_seed", 4)))


func _on_connection_failed() -> void:
	leave()
	status.emit("Keine Verbindung zum Host. Firewall freigegeben? Gleiches Netzwerk?")


func _on_server_disconnected() -> void:
	var was_game := in_game
	leave()
	session_ended.emit("Verbindung zum Host verloren" if was_game else "Der Host hat das Spiel geschlossen")


@rpc("any_peer", "call_remote", "reliable")
func _c_hello(info: Dictionary, ver: String, whash: int, wseed: int) -> void:
	if not hosting:
		return
	var id := multiplayer.get_remote_sender_id()
	var reason := ""
	if ver != version:
		reason = "Andere Programmversion (Host %s, du %s). Bitte denselben Spielordner verwenden." % [version, ver]
	elif wseed != int(Settings.get_opt("world_seed", 4)):
		reason = "Andere Landschaft eingestellt (world_seed). Bitte dieselben Einstellungen verwenden."
	elif in_game:
		reason = "Das Spiel läuft schon. Warte, bis der Host zurück in die Lobby geht, dann erneut beitreten."
	elif players.size() >= MAX_PLAYERS:
		reason = "Das Spiel ist voll (%d Spieler)." % MAX_PLAYERS
	if reason != "":
		_s_reject.rpc_id(id, reason)
		# kurz warten, damit die Nachricht noch ankommt
		get_tree().create_timer(0.5, true).timeout.connect(func() -> void:
			if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
				(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id))
		return
	var c := _clean_info(info)
	c.name = _unique_name(c.name, id)
	c.ready = false
	players[id] = c
	status.emit("%s ist beigetreten" % c.name)
	if whash != world_hash:
		status.emit("Achtung: Bei %s weicht die Landschaft leicht ab (anderes Betriebssystem?). Aufgaben prüfen." % c.name)
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _c_update(info: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not hosting or not players.has(id):
		return
	var c := _clean_info(info)
	c.name = _unique_name(c.name, id)
	players[id] = c
	_broadcast_lobby()


@rpc("authority", "call_remote", "reliable")
func _s_reject(reason: String) -> void:
	leave()
	status.emit("Beitritt abgelehnt: " + reason)


@rpc("authority", "call_remote", "reliable")
func _s_lobby(p: Dictionary, s: Dictionary) -> void:
	var first := players.is_empty()
	players = p
	settings = s
	if players.has(my_id()):
		# Der Host kann den Namen eindeutig gemacht haben
		_my_info.name = players[my_id()].name
	if first:
		status.emit("Verbunden. Flugzeug wählen und \"Bereit\" anhaken.")
	lobby_changed.emit()


# ------------------------------------------------------------------
# Spielablauf
# ------------------------------------------------------------------

## Host: Flug starten (cfg mit Startplätzen, dazu der Thermikbestand)
func host_start(cfg: Dictionary, thermals: PackedFloat64Array) -> void:
	if not hosting:
		return
	in_game = true
	_s_start.rpc(cfg, thermals)


## Host: alle zurück in die Lobby (neuer Flug möglich, Nachzügler können beitreten)
func host_back_to_lobby() -> void:
	if not hosting:
		return
	in_game = false
	for id in players.keys():
		if id != 1:
			players[id].ready = false
	send_event("lobby", {})
	_broadcast_lobby()


@rpc("authority", "call_remote", "reliable")
func _s_start(cfg: Dictionary, thermals: PackedFloat64Array) -> void:
	in_game = true
	start_received.emit(cfg, thermals)


## Flugzustände: Client -> Host, Host -> alle (oder gezielt an einen)
func send_state(data: PackedByteArray, to: int = 0) -> void:
	if not active or _connecting:
		return
	if hosting:
		if to != 0:
			_states.rpc_id(to, data)
		else:
			_states.rpc(data)
	else:
		_states.rpc_id(1, data)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _states(data: PackedByteArray) -> void:
	states_received.emit(multiplayer.get_remote_sender_id(), data)


func send_thermals(data: PackedFloat64Array) -> void:
	if hosting:
		_thermals.rpc(data)


@rpc("authority", "call_remote", "reliable", 2)
func _thermals(data: PackedFloat64Array) -> void:
	thermals_received.emit(data)


## Ereignisse (Fortschritt, Meldungen, Chat …). Client -> Host; Host -> alle oder einen.
func send_event(kind: String, data: Dictionary, to: int = 0) -> void:
	if not active or _connecting:
		return
	if hosting:
		if to != 0:
			_event.rpc_id(to, kind, data)
		else:
			_event.rpc(kind, data)
	else:
		_event.rpc_id(1, kind, data)


## Unzuverlässige Ereignisse (Steuereingaben im Doppelsitzer, 30-mal pro Sekunde).
## to = Ziel-Peer; Clients schicken an den Host, der leitet weiter.
func send_fast(kind: String, data: Dictionary, to: int) -> void:
	if not active or _connecting:
		return
	if hosting:
		_fast.rpc_id(to, kind, data, to)
	else:
		_fast.rpc_id(1, kind, data, to)


@rpc("any_peer", "call_remote", "unreliable_ordered", 3)
func _fast(kind: String, data: Dictionary, to: int) -> void:
	if hosting and to != 1:
		_fast.rpc_id(to, kind, data, to)
		return
	event_received.emit(multiplayer.get_remote_sender_id(), kind, data)


## Zuverlässiges Ereignis an einen bestimmten Peer (über den Host weitergeleitet)
func send_to(kind: String, data: Dictionary, to: int) -> void:
	var d := data.duplicate()
	d["_to"] = to
	if hosting:
		if to == 1:
			event_received.emit(1, kind, d)
		else:
			_event.rpc_id(to, kind, d)
	else:
		_event.rpc_id(1, kind, d)


@rpc("any_peer", "call_remote", "reliable")
func _event(kind: String, data: Dictionary) -> void:
	if hosting and data.has("_to") and int(data["_to"]) != 1:
		_event.rpc_id(int(data["_to"]), kind, data)
		return
	var from := multiplayer.get_remote_sender_id()
	if not hosting and from != 1:
		return
	if kind == "lobby" and not hosting:
		in_game = false
	event_received.emit(from, kind, data)
