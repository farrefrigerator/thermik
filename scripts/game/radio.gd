class_name Radio
extends Control
## Funk mit vorgefertigten Sprüchen (Taste 0, dann Ziffer). Was zur Lage passt, steht im Menü:
## Positionsmeldungen am Platz, Freigaben für Kontrollzonen und Lufträume, Wetterauskunft,
## Fragen an Mitflieger, Rückholer. Dazu melden sich die anderen von selbst.
## Vereinfachter Sprechfunk nach deutscher Praxis: Wer ruft, nennt Station, Kennzeichen,
## Position, Höhe und Absicht; Freigaben werden zurückgelesen.

const LINES := 4
const LINE_TIME := 16.0

var main: Node
var open := false
var call_sign := "D-4711"
var log: Array = []                ## [[wer, Text, Zeit, eigene?]]
var _menu: Array = []              ## [[Text im Menü, Callable]]
var _queue: Array = []             ## [[Zeitpunkt, Callable]]
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _chat_t := 40.0
var _readback := {}                ## {id, name, until, asked}
var _denied := {}                  ## id -> frühester neuer Versuch
var _asked := {}                   ## id -> bis dahin nicht noch einmal fragen
var _entered := {}                 ## id -> true: mit Freigabe drin gewesen
var _seen := {}                    ## Flugzeug -> zuletzt gemeldeter Zustand
var clicks: Callable               ## Sprechtaste (Ton), setzt das Spiel
var retrieve: Callable             ## Rückholer bestellen; liefert den Antworttext


func setup(m: Node) -> void:
	main = m
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()


## Gesprochenes sofort abbrechen (neuer Flug, Wiederholung)
func hush() -> void:
	if DisplayServer.get_name() != "headless" and DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		DisplayServer.tts_stop()


func reset() -> void:
	log.clear()
	_queue.clear()
	_asked.clear()
	hush()
	_readback = {}
	_denied = {}
	_entered = {}
	_seen = {}
	open = false
	_chat_t = _rng.randf_range(20.0, 45.0)
	call_sign = sign_of(main.player)
	queue_redraw()


## Kennzeichen: Motorsegler mit K, sonst vier Ziffern; je Flugzeug fest
static func sign_of(g: Glider) -> String:
	var h := absi(hash(g.pilot_name + g.flight.params.id))
	if g.flight.params.motor:
		return "D-K%s%s%s" % [char(65 + h % 26), char(65 + h / 26 % 26), char(65 + h / 676 % 26)]
	return "D-%04d" % (h % 9000 + 1000)


const ALPHA := ["Alfa", "Bravo", "Charlie", "Delta", "Echo", "Foxtrott", "Golf", "Hotel", "India", "Juliett", "Kilo", "Lima", "Mike",
	"November", "Oscar", "Papa", "Quebec", "Romeo", "Sierra", "Tango", "Uniform", "Victor", "Whiskey", "X-Ray", "Yankee", "Zulu"]
const DIGITS := ["null", "eins", "zwo", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun"]


## Für die Sprachausgabe: Kennzeichen und Pisten buchstabieren
static func spoken(text: String) -> String:
	var out := text
	var re := RegEx.create_from_string("D-([A-Z0-9]{4})")
	for m in re.search_all(text):
		var s := "Delta"
		for ch in m.get_string(1):
			s += " " + (DIGITS[int(ch)] if ch.is_valid_int() else ALPHA[ch.unicode_at(0) - 65])
		out = out.replace(m.get_string(0), s)
	re = RegEx.create_from_string("Piste ([0-9])([0-9])")
	for m in re.search_all(text):
		out = out.replace(m.get_string(0), "Piste %s %s" % [DIGITS[int(m.get_string(1))], DIGITS[int(m.get_string(2))]])
	return out.replace("km/h", "Stundenkilometer").replace("m/s", "Meter pro Sekunde")


# ------------------------------------------------------------------
# Senden und Empfangen
# ------------------------------------------------------------------

func say(who: String, text: String, own := false) -> void:
	log.append([who, text, _t, own])
	if log.size() > 40:
		log.pop_front()
	queue_redraw()
	if clicks.is_valid():
		clicks.call()
	if Settings.get_opt("radio_voice", true) and main._warp <= 1 and not Settings.frozen and DisplayServer.get_name() != "headless":
		var v := DisplayServer.tts_get_voices_for_language("de")
		if not v.is_empty():
			var h := absi(hash(who))
			DisplayServer.tts_speak(spoken(text), v[h % v.size()], int(85.0 * float(Settings.get_opt("master_volume", 0.8)) * float(Settings.get_opt("fx_volume", 0.7))), 0.9 + 0.05 * float(h / 7 % 6), 1.15)


func _after(sec: float, f: Callable) -> void:
	_queue.append([_t + sec, f])


func _me(text: String) -> void:
	say(call_sign, text, true)


func update(dt: float) -> void:
	_t += dt
	for q in _queue.duplicate():
		if _t >= float(q[0]):
			_queue.erase(q)
			(q[1] as Callable).call()
	if not _readback.is_empty() and _t > float(_readback.until):
		_remind()
	_check_left()
	if Settings.get_opt("radio_chatter", true):
		_chatter(dt)
	if not log.is_empty() and _t - float(log[-1][2]) < LINE_TIME + 1.0 or open:
		queue_redraw()


# ------------------------------------------------------------------
# Menü
# ------------------------------------------------------------------

## true = Taste verbraucht
func handle(event: InputEvent) -> bool:
	if event.is_action_pressed("radio"):
		open = not open
		if open:
			_menu = options()
		queue_redraw()
		return true
	if not open or not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	var k: int = (event as InputEventKey).keycode
	if k >= KEY_KP_1 and k <= KEY_KP_9:
		k = KEY_1 + k - KEY_KP_1
	if k == KEY_ESCAPE:
		open = false
		queue_redraw()
		return true
	if k < KEY_1 or k > KEY_9:
		return false
	open = false
	queue_redraw()
	if k - KEY_1 < _menu.size():
		(_menu[k - KEY_1][1] as Callable).call()
	return true


static func compass(deg: float) -> String:
	return ["nördlich", "nordöstlich", "östlich", "südöstlich", "südlich", "südwestlich", "westlich", "nordwestlich"][roundi(fposmod(deg, 360.0) / 45.0) % 8]


## Bahnbezeichnung in Lande- und Startrichtung gegen den Wind
func runway(af: Dictionary) -> String:
	var h := deg_to_rad(float(af.heading))
	var d := Vector2(sin(h), -cos(h))
	var deg := float(af.heading)
	if d.dot(main.weather.wind_at(Vector2(af.pos.x, af.pos.z), float(af.pos.y) + 100.0)) > 0.0:
		deg += 180.0
	var n := roundi(fposmod(deg, 360.0) / 10.0)
	if RUNWAYS.has(af.get("icao", "")):       # amtliche Nummer (missweisend, oft gerundet)
		var low: int = RUNWAYS[af.icao]
		n = low if absf(wrapf(deg - low * 10.0, -180.0, 180.0)) < 90.0 else low + 18
	return "%02d" % (36 if n == 0 else n)


## Turm, wo eine Kontrollzone über dem Platz liegt, sonst Info
func station(af: Dictionary) -> String:
	var tower: bool = af.get("big", false)
	for a in main.terrain.airspace.column(Vector2(af.pos.x, af.pos.z)):
		tower = tower or a.cls == "CTR"
	var full := str(af.name).replace(" Airport", "").replace("NATO E-3A Airbase ", "").replace("Düsseldorf Mönch", "Mönch")
	return "%s %s" % [full.get_slice("-", 0).get_slice("/", 0), "Turm" if tower else "Info"]


## Wo in der Platzrunde? "" = zu weit weg
func pattern_leg(f: FlightModel, af: Dictionary) -> String:
	var h := float(runway(af)) * 10.0
	var a := deg_to_rad(h)
	var d := Vector2(sin(a), -cos(a))
	var rel := Vector2(f.position.x - af.pos.x, f.position.z - af.pos.z)
	if rel.length() > 2600.0 or f.position.y - float(af.pos.y) > 420.0:
		return ""
	var off := wrapf(f.track_deg() - h, -180.0, 180.0)
	if absf(off) < 35.0:
		return "Endanflug" if rel.dot(d) < 200.0 else "Abflug"
	if absf(off) > 145.0:
		return "Gegenanflug"
	return "Queranflug" if rel.dot(d) < 0.0 else "Position"


## Plätze, deren Bahnnummer von der gemessenen Richtung auf der Karte abweicht (OurAirports, gemeinfrei)
const RUNWAYS := {"EDXA": 7, "EDLB": 7, "EDKO": 7, "EDLE": 6, "EDLT": 10, "EDWN": 5, "ETNN": 6, "EDLP": 5, "EDVY": 5, "EDXE": 10, "EDLD": 8, "EDKN": 10}


func _where(f: FlightModel, af: Dictionary) -> String:
	var rel := Vector2(f.position.x - af.pos.x, f.position.z - af.pos.z)
	return "%s des Platzes, %d km, %d m" % [compass(rad_to_deg(atan2(rel.x, -rel.y))), maxi(roundi(rel.length() / 1000.0), 1), roundi(f.position.y / 50.0) * 50]


func options() -> Array:
	var out: Array = []
	var g: Glider = main.player
	var f := g.flight
	var p := Vector2(f.position.x, f.position.z)
	var af: Dictionary = main.terrain.nearest_airfield(p)
	if not _readback.is_empty():
		var rn: String = _readback.name
		out.append(["Freigabe zurücklesen: %s" % rn, _read_back])
	if f.on_ground:
		if g.launch and g.launch.active():
			out.append(["%s, startbereit" % station(af), func() -> void: _ready_call(af)])
		elif f.stopped and Vector2(af.pos.x, af.pos.z).distance_to(p) < 1300.0:
			out.append(["Piste verlassen", func() -> void:
				_me("%s, %s, Landung beendet, Piste %s frei" % [station(af), call_sign, runway(af)])
				_after(3.0, func() -> void: say(station(af), "%s, verstanden, willkommen am Platz" % call_sign))])
		elif f.stopped:
			if main.extras.life.crew_state == "da" and not main.race.active and main.reset_label() != "":
				out.append(["Abbauen, einladen und zurück zum Platz", func() -> void:
					_me("Alles klar, wir bauen ab")
					_after(3.0, func() -> void:
						main.extras.life.send_home()
						main._reset_player())])
			elif main.extras.life.crew_state == "da":
				out.append(["Abbauen und einladen, danke fürs Kommen", func() -> void:
					_me("Alles klar, wir bauen ab")
					_after(3.0, func() -> void:
						main.extras.life.send_home()
						main.hud.message("Eingeladen. Weiter geht es im Menü (Esc)", 6.0))])
			else:
				out.append(["Rückholer rufen: Außenlandung melden", _call_retrieve])
		return out
	var d := p.distance_to(Vector2(af.pos.x, af.pos.z))
	if d < 14000.0 and not af.is_empty():
		var leg := pattern_leg(f, af)
		if leg != "" and leg != "Position":
			out.append(["%s Piste %s, zur Landung" % [leg, runway(af)], func() -> void: _pattern(af, leg)])
		else:
			out.append(["%s: %s, zur Landung" % [station(af), _where(f, af)], func() -> void: _inbound(af)])
		out.append(["%s: tiefer Überflug Piste %s, danach Platzrunde" % [station(af), runway(af)], func() -> void: _low_pass(af)])
	# Lufträume: der vorausliegende oder der nächste, für den eine Freigabe fehlt
	var n := 0
	var list: Array = []
	if not main.terrain.airspace.alarm.is_empty():
		list.append(main.terrain.airspace.alarm.a)
	for q in main.terrain.airspace.nearest(f.position, 8):
		if not list.has(q.a) and float(q.dist) < 25000.0 and absf(float(q.dz)) < 1500.0:
			list.append(q.a)
	for a in list:
		if n >= 3:
			break
		if main.terrain.airspace.released.has(a.id):
			if _entered.has(a.id):
				out.append(["Verlassen melden: %s" % Airspace.short(a), func() -> void: _leave(a)])
				n += 1
			continue
		out.append(["Freigabe erbitten: %s (%s)" % [Airspace.short(a), main.terrain.airspace.limits(a)], func() -> void: _request(a)])
		n += 1
	out.append(["Langen Information: Wetterauskunft", _weather])
	var mate := _mate()
	if mate:
		out.append(["%s fragen: Wie steigt es bei dir?" % mate.pilot_name.get_slice(" (", 0), func() -> void: _ask(mate)])
	out.append(["An alle: Position und Steigen durchgeben", _report])
	return out.slice(0, 9)


func _ready_call(af: Dictionary) -> void:
	_me("%s, %s, startbereit an der Piste %s" % [station(af), call_sign, runway(af)])
	_after(2.5, func() -> void: say(station(af), "%s, verstanden, keine gemeldeten Bewegungen in der Platzrunde. Wind %s" % [call_sign, _wind_text(af)]))


func _wind_text(af: Dictionary) -> String:
	var w: Vector2 = main.weather.wind_at(Vector2(af.pos.x, af.pos.z), float(af.pos.y) + 10.0)
	return "%d Grad, %d km/h" % [roundi(fposmod(rad_to_deg(atan2(-w.x, w.y)), 360.0) / 10.0) * 10, roundi(w.length() * 3.6)]


## Verkehr am Platz: andere, die dort tief unterwegs sind
func _traffic_text(af: Dictionary) -> String:
	for o: Glider in main.gliders:
		if o == main.player or o.left_game or o.flight.crashed:
			continue
		if o.launch and o.launch.phase == Launch.Phase.ACTIVE:
			return "Achtung, %s gerade im Start" % ("Schlepp" if o.launch.kind == Launch.Kind.TOW else "Windenschlepp")
		var leg := pattern_leg(o.flight, af) if not o.flight.on_ground else ""
		if leg != "" and leg != "Position":
			return "Verkehr: ein Segelflugzeug im %s" % leg
	return "kein gemeldeter Verkehr"


func _inbound(af: Dictionary) -> void:
	var f: FlightModel = main.player.flight
	_me("%s, %s, Segelflugzeug, %s, zur Landung" % [station(af), call_sign, _where(f, af)])
	_after(3.5, func() -> void: say(station(af), "%s, Piste %s in Betrieb, Wind %s, %s" % [call_sign, runway(af), _wind_text(af), _traffic_text(af)]))


func _pattern(af: Dictionary, leg: String) -> void:
	_me("%s, %s, %s Piste %s, zur Landung%s" % [station(af), call_sign, leg, runway(af), ", Fahrwerk ausgefahren und verriegelt" if main.player.flight.gear_down else ""])
	# wer die Meldung hört, schaut hin: Vergessenes Rad fällt auf
	_after(2.5, func() -> void:
		var f: FlightModel = main.player.flight
		say(station(af), ("%s, Fahrwerk prüfen!" % call_sign) if f.params.gear_retractable and not f.gear_down else "%s, verstanden, Wind %s" % [call_sign, _wind_text(af)]))


func _low_pass(af: Dictionary) -> void:
	_me("%s, %s, %s, erbitte tiefen Überflug Piste %s mit anschließender Platzrunde" % [station(af), call_sign, _where(main.player.flight, af), runway(af)])
	_after(3.5, func() -> void:
		var tr := _traffic_text(af)
		if tr.begins_with("kein"):
			say(station(af), "%s, Platz ist frei, Überflug nach eigenem Ermessen, Wind %s" % [call_sign, _wind_text(af)])
		else:
			say(station(af), "%s, bitte warten: %s" % [call_sign, tr]))


# ---------------- Freigaben ----------------

func _controller(a: Dictionary) -> String:
	if a.cls == "CTR":
		return str(a.name).replace("CTR ", "").get_slice(" Sektor", 0) + " Turm"
	return "Langen Information" if a.cls == "R" else "Langen Radar"


func _request(a: Dictionary) -> void:
	if not main.extras.flying():
		main.hud.message("Funken kann nur, wer vorn sitzt und steuert", 4.0)
		return
	if _t < float(_asked.get(a.id, -1.0)):
		return                    # Antwort steht noch aus
	_asked[a.id] = _t + 8.0
	var f: FlightModel = main.player.flight
	var who := _controller(a)
	var where: String = main.terrain.places.nearest_name(Vector2(f.position.x, f.position.z))
	_me("%s, %s, Segelflugzeug %s, Position %s, %d m, erbitte Durchflug %s" % [who, call_sign, f.params.type_name.get_slice(" (", 0), where, roundi(f.position.y / 50.0) * 50, Airspace.title(a)])
	_after(_rng.randf_range(4.0, 7.0), func() -> void: _decide(a, who))


## Anteil der Zusagen: kleine Kontrollzonen gern, Luftraum C selten sofort
static func chance(a: Dictionary) -> float:
	match str(a.cls):
		"CTR": return 0.45 if str(a.name).contains("Düsseldorf") or str(a.name).contains("Köln/Bonn") else 0.85
		"D": return 0.75
		"C": return 0.35
	return 0.0


func _decide(a: Dictionary, who: String) -> void:
	if a.cls == "R":
		say(who, "%s, negativ, %s ist aktiv, bleiben Sie außerhalb" % [call_sign, Airspace.title(a)])
		return
	if _t < float(_denied.get(a.id, 0.0)) or _rng.randf() > chance(a) + (0.35 if _denied.has(a.id) else 0.0):
		if not _denied.has(a.id) or _t > float(_denied[a.id]):
			_denied[a.id] = _t + _rng.randf_range(90.0, 200.0)
			_after(float(_denied[a.id]) - _t + 1.0, func() -> void: _call_back(a, who))
		say(who, "%s, warten Sie außerhalb, %s, ich rufe zurück" % [call_sign, ["zwei Anflüge", "Verkehr im Abflug", "Instrumentenanflug läuft"][_rng.randi() % 3]])
		return
	_grant(a, who)


func _call_back(a: Dictionary, who: String) -> void:
	if main.terrain.airspace.released.has(a.id):
		return
	var f: FlightModel = main.player.flight
	if Airspace.distance(a, Vector2(f.position.x, f.position.z)) > 40000.0 or f.on_ground:
		return
	_grant(a, who)


func _grant(a: Dictionary, who: String) -> void:
	main.terrain.airspace.released[a.id] = true
	_denied.erase(a.id)
	_readback = {"id": a.id, "name": Airspace.title(a), "until": _t + 25.0, "asked": false, "who": who, "limits": main.terrain.airspace.limits(a)}
	say(who, "%s, Durchflug %s genehmigt, %s, melden Sie Verlassen" % [call_sign, Airspace.title(a), main.terrain.airspace.limits(a)])
	main.hud.message("Freigabe erhalten: zurücklesen mit Taste %s, dann 1" % Settings.key_for("radio"), 5.0)


func _read_back() -> void:
	if _readback.is_empty():
		return                    # Frist inzwischen abgelaufen
	_me("Durchflug %s genehmigt, %s, melde Verlassen, %s" % [_readback.name, _readback.limits, call_sign])
	var who: String = _readback.who
	_readback = {}
	_after(2.5, func() -> void: say(who, "%s, Rücklesung korrekt" % call_sign))


func _remind() -> void:
	if not bool(_readback.asked):
		_readback.asked = true
		_readback.until = _t + 25.0
		say(_readback.who, "%s, bitte Freigabe zurücklesen" % call_sign)
		return
	main.terrain.airspace.released.erase(_readback.id)
	say(_readback.who, "%s, keine Rücklesung, Freigabe %s ist aufgehoben, bleiben Sie außerhalb" % [call_sign, _readback.name])
	_readback = {}


func _leave(a: Dictionary) -> void:
	_me("%s, %s, %s verlassen" % [_controller(a), call_sign, Airspace.title(a)])
	main.terrain.airspace.released.erase(a.id)
	_entered.erase(a.id)
	_after(3.0, func() -> void: say(_controller(a), "%s, verstanden, Verlassen der Frequenz genehmigt, guten Flug" % call_sign))


## Durchflug bemerken, damit "Verlassen" erst danach angeboten wird
func _check_left() -> void:
	if fmod(_t, 2.0) > 0.02:
		return
	var f: FlightModel = main.player.flight
	var p := Vector2(f.position.x, f.position.z)
	for id in main.terrain.airspace.released:
		if not _entered.has(id) and Airspace.covers(main.terrain.airspace.list[id], p):
			_entered[id] = true


# ---------------- Auskunft, Mitflieger, Rückholer ----------------

func _weather() -> void:
	_me("Langen Information, %s, erbitte Wetterauskunft" % call_sign)
	_after(4.0, func() -> void: say("Langen Information", call_sign + ", " + weather_text()))


func weather_text() -> String:
	var w: Weather = main.weather
	var f: FlightModel = main.player.flight
	var p := Vector2(f.position.x, f.position.z)
	var t := "Basis %d m, " % (roundi(w.cloud_base / 50.0) * 50) if not w.blue_day else "wolkenlose Thermik bis %d m, " % (roundi(w.cloud_base / 50.0) * 50)
	var wind := w.wind_at(p, 1000.0)
	t += "Wind in 1000 m aus %d Grad mit %d km/h" % [roundi(fposmod(rad_to_deg(atan2(-wind.x, wind.y)), 360.0) / 10.0) * 10, roundi(wind.length() * 3.6)]
	var fd := w.front_offset(p)
	if fd < INF:
		t += (", Kaltfront %d km nordwestlich von Ihnen, zieht mit %d km/h heran" % [roundi(fd / 1000.0), roundi(Weather.FRONT_SPEED * 3.6)]) if fd > 0.0 else ", die Kaltfront ist bei Ihnen durch"
	elif w.shield_t >= 0.0 and w.time_of_day < w.shield_t + w.shield_len:
		t += ", von Westen zieht ab etwa %s Uhr hohe Bewölkung auf" % Weather.clock(w.shield_t)
	var near := INF
	var brg := 0.0
	for th: Thermal in main.field.showers:
		var d := th.source - p
		if d.length() < near:
			near = d.length()
			brg = rad_to_deg(atan2(d.x, -d.y))
	if near < 40000.0:
		t += ", Schauer %s von Ihnen in %d km" % [compass(brg), roundi(near / 1000.0)]
	return t


## Nächster Mitflieger in der Luft
func _mate() -> Glider:
	var best: Glider = null
	var bd := 60000.0
	for o: Glider in main.gliders:
		if o == main.player or o.left_game or o.flight.on_ground or o.flight.crashed or o.ai == null:
			continue
		var d := o.position.distance_to(main.player.position)
		if d < bd:
			bd = d
			best = o
	return best


func _ask(o: Glider) -> void:
	var n := o.pilot_name.get_slice(" (", 0)
	_me("%s, hier %s, wie steigt es bei dir?" % [n, call_sign])
	_after(3.0, func() -> void:
		if is_instance_valid(o):
			say(n, _mate_text(o)))


func _mate_text(o: Glider) -> String:
	var f := o.flight
	var at: String = main.terrain.places.nearest_name(Vector2(f.position.x, f.position.z))
	if o.is_circling():
		return "Ich kreise bei %s in %d m, %s" % [at, roundi(f.position.y / 50.0) * 50, ("%.1f m/s im Schnitt" % maxf(o.ai._climb_estimate, 0.2)).replace(".", ",")]
	return "Bin bei %s in %d m im Vorflug, die letzten Bärte gingen mit %s" % [at, roundi(f.position.y / 50.0) * 50, ("%.1f m/s" % maxf(o.ai._climb_estimate, 0.3)).replace(".", ",")]


func _report() -> void:
	var g: Glider = main.player
	var at: String = main.terrain.places.nearest_name(Vector2(g.flight.position.x, g.flight.position.z))
	_me("An alle, %s, %s, %d m, %s" % [call_sign, at, roundi(g.flight.position.y / 50.0) * 50,
		("Steigen %.1f m/s" % g.flight.te_vario).replace(".", ",") if g.is_circling() and g.flight.te_vario > 0.3 else "im Vorflug"])
	var o := _mate()
	if o and o.position.distance_to(g.position) < 25000.0:
		_after(3.0, func() -> void:
			if is_instance_valid(o):
				say(o.pilot_name.get_slice(" (", 0), "Danke. " + _mate_text(o)))


func _call_retrieve() -> void:
	var f: FlightModel = main.player.flight
	var at: String = main.terrain.places.nearest_name(Vector2(f.position.x, f.position.z))
	_me("Hier %s, außengelandet bei %s, alles in Ordnung, bitte holt mich ab" % [call_sign, at])
	_after(3.0, func() -> void:
		say("Rückholer", str(retrieve.call()) if retrieve.is_valid() else "Verstanden, wir fahren los"))


# ------------------------------------------------------------------
# Die anderen
# ------------------------------------------------------------------

func _chatter(dt: float) -> void:
	_chat_t -= dt
	if fmod(_t, 1.0) > dt:
		return
	# Ereignisse zuerst: Start, Platzrunde, Außenlandung
	for o: Glider in main.gliders:
		if o == main.player or o.left_game or (o.ai == null and o.net_status == ""):
			continue
		var f := o.flight
		var st := ""
		var af: Dictionary = main.terrain.nearest_airfield(Vector2(f.position.x, f.position.z))
		if af.is_empty():
			continue
		if o.launch and o.launch.phase == Launch.Phase.ACTIVE:
			st = "start"
		elif not f.on_ground and o.ai and o.ai.state == AIPilot.State.LANDING:
			st = pattern_leg(f, af)
		elif f.on_ground and f.stopped and not (o.launch and o.launch.active()):
			st = "steht"
		if st == str(_seen.get(o.net_id, "")) or st == "" and not _seen.has(o.net_id):
			continue
		var before := str(_seen.get(o.net_id, ""))
		_seen[o.net_id] = st
		# man hört, was in Reichweite ist
		if o.position.distance_to(main.player.position) > 35000.0:
			continue
		var cs := sign_of(o)
		var near_field := Vector2(f.position.x - af.pos.x, f.position.z - af.pos.z).length() < 3000.0
		if st == "start" and near_field:
			say(cs, "%s, %s, %s auf der Piste %s" % [station(af), cs, "Schlepp startet" if o.launch.kind == Launch.Kind.TOW else "Windenstart", runway(af)])
			_chat_t = maxf(_chat_t, 12.0)
		elif st in ["Gegenanflug", "Endanflug"]:
			say(cs, "%s, %s, %s Piste %s, zur Landung" % [station(af), cs, st, runway(af)])
			_chat_t = maxf(_chat_t, 12.0)
		elif st == "steht" and before != "" and not near_field:
			say(cs, "Hier %s, stehe auf einem Acker bei %s, alles heil" % [cs, main.terrain.places.nearest_name(Vector2(f.position.x, f.position.z))])
	if _chat_t > 0.0 or open:
		return
	_chat_t = _rng.randf_range(70.0, 170.0)
	var near: Array[Glider] = []
	for o: Glider in main.gliders:
		if o != main.player and o.ai and not o.flight.on_ground and o.position.distance_to(main.player.position) < 45000.0:
			near.append(o)
	if near.is_empty():
		return
	var o: Glider = near[_rng.randi() % near.size()]
	say(o.pilot_name.get_slice(" (", 0), _mate_text(o))


# ------------------------------------------------------------------
# Anzeige
# ------------------------------------------------------------------

func _draw() -> void:
	var f := ThemeDB.fallback_font
	var s := size.y / 900.0
	var fs := maxi(roundi(15.0 * s), 12)
	var x := 12.0 * s
	var y := 262.0 * s
	var w := 440.0 * s
	if open:
		draw_rect(Rect2(x - 4, y - 22 * s, w + 60 * s, (_menu.size() + 1) * 25 * s + 14 * s), Color(0.03, 0.07, 0.11, 0.86))
		draw_string(f, Vector2(x + 4, y), "FUNK  %s   Ziffer sendet, %s schließt" % [call_sign, Settings.key_for("radio")], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.55, 0.85, 1.0))
		for i in _menu.size():
			y += 25.0 * s
			draw_string(f, Vector2(x + 4, y), "%d  %s" % [i + 1, _menu[i][0]], HORIZONTAL_ALIGNMENT_LEFT, w + 50 * s, fs, Color.WHITE)
		y += 40.0 * s
	var show: Array = log.filter(func(q: Array) -> bool: return _t - float(q[2]) < LINE_TIME).slice(-LINES)
	for q in show:
		var a := clampf((LINE_TIME - (_t - float(q[2]))) / 3.0, 0.0, 1.0)
		var text := "%s: %s" % [q[0], q[1]] if not q[3] else "Du: " + str(q[1])
		var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y
		draw_rect(Rect2(x - 4, y - fs, w + 12, h + 5), Color(0.03, 0.07, 0.11, 0.6 * a))
		draw_multiline_string(f, Vector2(x + 2, y), text, HORIZONTAL_ALIGNMENT_LEFT, w, fs, -1, Color(0.65, 1.0, 0.75, a) if q[3] else Color(1.0, 0.95, 0.75, a))
		y += h + 9.0 * s


func _process(_dt: float) -> void:
	visible = main != null and main.playing and not main.hud.show_help and (open or Settings.get_opt("radio_text", true))
