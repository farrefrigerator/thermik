class_name Lesson
extends RefCounted
## Flugschule: eine Übung mit Ausgangslage, Ziel, laufender Anzeige und Bewertung.
## Gerüst nach der BGA-Empfehlung für Simulatoren: kurz erklären, fliegen, an derselben
## Stelle sofort wiederholen (im Menü).

const LIST := [
	["fahrt", "1. Fahrt halten", "Halte 90 km/h (±5) im Geradeausflug, eine Minute lang. Fahrt über die Längsneigung steuern: Nase etwas tiefer = schneller. Danach mit der Trimmung den Knüppel entlasten."],
	["kurve", "2. Kurven mit 30° Querlage", "Fliege zwei Vollkreise mit 25 bis 35° Querlage und mittigem Faden (oben im Bild). Querruder und Seitenruder gemeinsam, im Kreis etwas ziehen."],
	["abriss", "3. Langsamflug und Strömungsabriss", "Langsam ziehen, bis die Strömung abreißt (Warnung). Sofort nachlassen, Nase unter den Horizont, Fahrt aufnehmen, abfangen. Ziel: weniger als 60 m Höhenverlust."],
	["trudeln", "4. Trudeln und Ausleiten", "Langsam werden, im Abriss Knüppel voll ziehen und Seitenruder voll treten: das Flugzeug trudelt. Nach einer Umdrehung ausleiten: Seitenruder voll gegen die Drehung, Knüppel nach vorn bis die Drehung stoppt, Seitenruder neutral, sanft abfangen."],
	["platzrunde", "5. Platzrunde und Landung", "Du bist im Gegenanflug. Querab der Landemarke: Bremsklappen bereit, Queranflug, Endanflug gegen den Wind, mit den Bremsklappen den Gleitwinkel steuern. Fahrwerk prüfen! Ziel: im ersten Drittel der Bahn aufsetzen und dort zum Stehen kommen."],
	["seilriss", "6. Seilriss im F-Schlepp", "Irgendwann zwischen 40 und 220 m reißt das Seil, jedes Mal in einer anderen Höhe. Sofort nachdrücken (Fahrt!), dann entscheiden: tief geradeaus auf ein Feld, ab etwa 100 m Umkehrkurve zum Platz. Ziel: heile Landung."],
	["winde", "7. Seilriss und Windenausfall", "Im steilen Steigflug reißt das Seil oder die Winde fällt aus, jedes Mal in einer anderen Höhe (15 bis 250 m). Sofort Knüppel nach vorn, bis die Nase deutlich unter dem Horizont ist und die Fahrt zurückkommt. Unter 50 m geradeaus landen, darüber verkürzte Platzrunde, ab etwa 150 m normale Platzrunde."],
	["aussen", "8. Außenlandung", "Du bist tief über unbekanntem Gelände. Wähle ein großes, ebenes Feld (das HUD zeigt die Beurteilung voraus), lande gegen den Wind. Ziel: gute Landung auf einem geeigneten Feld."],
	["thermik", "9. Thermik zentrieren", "Unter dir steht ein Bart. Einkreisen, wo es am stärksten steigt, und den Kreis zur stärkeren Seite verschieben. Ziel: 300 m Höhengewinn in fünf Minuten."],
]

var id := ""
var title := ""
var brief := ""
var state := "läuft"          ## "läuft", "geschafft", "nicht geschafft"
var result := ""
var score := 0.0              ## 0..100
var live := ""                ## laufende Anzeige im HUD
var t := 0.0

var _main: Node
var _ok_t := 0.0
var _turned := 0.0
var _prev_hdg := 0.0
var _h0 := 0.0
var _h_min := INF
var _was_stall := false
var _spun := false
var _spin_turn := 0.0
var _recover_h := NAN
var _target := Vector2.ZERO
var _land_dir := Vector2.UP
var _td_vz := 0.0
var _td_pos := Vector2.INF
var _beta_sum := 0.0
var _beta_n := 0
var _airborne := false
var _stall_t := 0.0


static func make(lid: String) -> Lesson:
	for l in LIST:
		if l[0] == lid:
			var x := Lesson.new()
			x.id = l[0]
			x.title = l[1]
			x.brief = l[2]
			return x
	return null


## Ausgangslage herstellen (Flugzeug platzieren, ggf. Start am Boden)
func setup(m: Node) -> void:
	_main = m
	state = "läuft"
	t = 0.0
	result = ""
	live = ""
	var g: Glider = m.player
	var f := g.flight
	var terr: Terrain = m.terrain
	var af: Dictionary = terr.airfields[0]
	var hp := Vector2(af.pos.x, af.pos.z)
	var wind: Vector2 = m.weather.wind_2d(300.0)
	var into := (-wind).normalized() if wind.length() > 0.5 else Vector2(0, -1)
	match id:
		"fahrt", "kurve", "abriss":
			var p := hp + into * 3000.0
			g.place(Vector3(p.x, terr.height_at(p.x, p.y) + 900.0, p.y), atan2(into.x, -into.y), (110.0 if id == "fahrt" else 90.0) / 3.6)
		"trudeln":
			var p := hp + into * 3000.0
			g.place(Vector3(p.x, terr.height_at(p.x, p.y) + 1500.0, p.y), atan2(into.x, -into.y), 85.0 / 3.6)
		"platzrunde":
			var h := deg_to_rad(float(af.heading))
			var d := Vector2(sin(h), -cos(h))
			if d.dot(wind) > 0.0:
				d = -d                     # Landerichtung gegen den Wind
			var perp := Vector2(-d.y, d.x)
			_target = hp - d * 300.0     # Landemarke im ersten Drittel der Bahn
			_land_dir = d
			var p := hp + perp * 600.0 + d * 200.0
			g.place(Vector3(p.x, af.pos.y + 280.0, p.y), atan2(-d.x, d.y), 95.0 / 3.6)
			f.gear_down = true
			f.gear_pos = 1.0
		"seilriss", "winde":
			m.launcher.clear()
			m.launcher.setup("tow" if id == "seilriss" else "winch", [g], terr, m.weather, af, hp + into * 2000.0, 500.0, false)
			# jedes Mal eine andere Höhe: tief (geradeaus landen), mittel (verkürzte Runde), hoch (Platzrunde)
			var r := randf()
			var lau_fail: float
			if id == "seilriss":
				lau_fail = randf_range(40.0, 100.0) if r < 0.4 else randf_range(100.0, 220.0)
			else:
				lau_fail = randf_range(15.0, 50.0) if r < 0.3 else (randf_range(50.0, 150.0) if r < 0.75 else randf_range(150.0, 250.0))
			m.set_meta("lesson_fail_agl", lau_fail)
			m.set_meta("lesson_fail_kind", "Seil gerissen!" if id == "seilriss" or randf() < 0.5 else "Windenausfall!")
		"aussen":
			var p := _field_area(terr)
			g.place(Vector3(p.x, terr.height_at(p.x, p.y) + 420.0, p.y), atan2(into.x, -into.y), 95.0 / 3.6)
			f.gear_down = true
			f.gear_pos = 1.0
		"thermik":
			var p := hp + into * 4000.0
			var th: Thermal = m.field.add_thermal(p, 3.0, 160.0)
			th.age = th.life * 0.35
			var c := th.center_at(terr.height_at(p.x, p.y) + 600.0, m.weather)
			g.place(Vector3(c.x + 350.0, terr.height_at(p.x, p.y) + 600.0, c.y), atan2(-1.0, 0.0), 90.0 / 3.6)
	_h0 = f.position.y
	_h_min = f.position.y
	_prev_hdg = f.heading_deg()
	_turned = 0.0
	_ok_t = 0.0
	_was_stall = false
	_spun = false
	_spin_turn = 0.0
	_recover_h = NAN
	_td_vz = 0.0
	_td_pos = Vector2.INF
	_beta_sum = 0.0
	_beta_n = 0
	_airborne = not f.on_ground
	_stall_t = 0.0
	if not f.touched_down.is_connected(_on_touchdown):
		f.touched_down.connect(_on_touchdown)


func _on_touchdown(vz: float) -> void:
	_td_vz = vz
	if _main and _main.player:
		var f: FlightModel = _main.player.flight
		_td_pos = Vector2(f.position.x, f.position.z)


## Ebenes, geeignetes Ackerland weit weg von Flugplätzen
func _field_area(terr: Terrain) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var best := Vector2.ZERO
	var bs := -1.0
	for k in 300:
		var h: Vector3 = terr.home_field().pos
		var p := Vector2(h.x, h.z) + Vector2(rng.randf_range(-30000, 30000), rng.randf_range(-30000, 30000))
		var af := terr.nearest_airfield(p)
		if not af.is_empty() and p.distance_to(Vector2(af.pos.x, af.pos.z)) < 8000.0:
			continue
		if terr.mountain_mask(p.x, p.y) > 0.1 or terr.is_water(p.x, p.y):
			continue
		var fr := terr.field_rating(p.x, p.y, Vector2.UP)
		var s := float(fr.suit) - terr.gradient(p.x, p.y, 300.0).length() * 5.0
		if s > bs:
			bs = s
			best = p
	return best


## Jede Physikstufe; liefert true, wenn die Übung beendet ist
func update(dt: float) -> bool:
	if state != "läuft":
		return true
	t += dt
	var g: Glider = _main.player
	var f := g.flight
	var dh := wrapf(f.heading_deg() - _prev_hdg, -180.0, 180.0)
	_prev_hdg = f.heading_deg()
	_turned += dh
	_h_min = minf(_h_min, f.position.y)
	if not f.on_ground and f.agl > 10.0:
		_airborne = true
	if f.crashed:
		return _done(false, "Bruch: %s (%s)" % [f.crash_reason, f.crash_details])
	match id:
		"fahrt":
			var ok := absf(f.ias * 3.6 - 90.0) <= 5.0
			if ok:
				_ok_t += dt
			live = "Fahrt %d km/h, im Toleranzband %d von 60 s" % [roundi(f.ias * 3.6), roundi(_ok_t)]
			if _ok_t >= 60.0:
				return _done(true, "Eine Minute im Band in %d s Gesamtzeit." % roundi(t), clampf(100.0 * 60.0 / t + 20.0, 0.0, 100.0))
			if t > 240.0:
				return _done(false, "In vier Minuten nur %d s im Band. Tipp: kleine Knüppelbewegungen, Trimmung nutzen." % roundi(_ok_t))
		"kurve":
			var bank := absf(rad_to_deg(f.bank()))
			if bank >= 25.0 and bank <= 35.0 and absf(rad_to_deg(f.beta)) < 6.0:
				_ok_t += absf(dh)
			_beta_sum += absf(rad_to_deg(f.beta))
			_beta_n += 1
			live = "Querlage %d°, Schiebewinkel %d°, sauber gekreist %d von 720°" % [roundi(bank), roundi(rad_to_deg(f.beta)), roundi(_ok_t)]
			if _ok_t >= 720.0:
				var beta := _beta_sum / maxf(_beta_n, 1.0)
				return _done(true, "Zwei saubere Kreise, Faden im Mittel %.1f° neben der Mitte, %d m Höhe verloren." % [beta, roundi(_h0 - f.position.y)], clampf(100.0 - beta * 8.0, 30.0, 100.0))
			if t > 300.0:
				return _done(false, "Nicht geschafft. Tipp: mit dem Seitenruder-Assistenten beginnen, Querlage am Horizont ablesen.")
		"abriss":
			# nur ein Abriss aus dem Langsamflug zählt (Ziehen bei hoher Fahrt ist eine andere Übung)
			if f.stall > 0.5 and not _was_stall and f.ias < 75.0 / 3.6:
				_was_stall = true
				_recover_h = f.position.y
			if _was_stall:
				_stall_t += dt
				_h_min = minf(_h_min, f.position.y)
				var loss := _recover_h - _h_min
				live = "Abriss! Nachlassen, Fahrt aufnehmen. Höhenverlust bisher %d m" % roundi(loss)
				if _stall_t > 1.5 and f.stall < 0.05 and f.ias > 80.0 / 3.6 and f.velocity.y > -1.0:
					return _done(loss < 60.0, "Abgefangen mit %d m Höhenverlust (Ziel unter 60 m)." % roundi(loss), clampf(100.0 - loss, 0.0, 100.0))
			else:
				live = "Langsam ziehen: Fahrt %d km/h" % roundi(f.ias * 3.6)
				_recover_h = f.position.y
				_h_min = f.position.y
			if t > 180.0:
				return _done(false, "Kein Abriss in drei Minuten. Knüppel langsam ganz nach hinten ziehen.")
		"trudeln":
			if f.spinning:
				_spun = true
				_spin_turn += absf(dh)
				live = "Trudeln: %d° gedreht. Nach einer Umdrehung ausleiten!" % roundi(_spin_turn)
				_recover_h = f.position.y
			elif _spun:
				live = "Ausgeleitet: abfangen, Fahrt unter VNE halten."
				if f.pitch() > deg_to_rad(-5.0) and f.velocity.y > -2.0:
					var loss := _h0 - f.position.y
					return _done(f.ias < f.params.vne, "Trudeln mit %d° Drehung, insgesamt %d m Höhe verloren." % [roundi(_spin_turn), roundi(loss)], clampf(120.0 - loss / 6.0, 0.0, 100.0))
			else:
				live = "Langsam werden, im Abriss voll ziehen und voll treten (Fahrt %d km/h)" % roundi(f.ias * 3.6)
			if f.agl < 200.0:
				return _done(false, "Unter 200 m über Grund: Übung abgebrochen. Früher ausleiten!")
		"platzrunde", "aussen", "seilriss", "winde":
			if id == "seilriss" or id == "winde":
				if g.launch and g.launch.phase == Launch.Phase.ACTIVE and f.agl > float(_main.get_meta("lesson_fail_agl", 100.0)):
					g.launch.fail(str(_main.get_meta("lesson_fail_kind", "Seil gerissen!")))
				live = "Startphase: Seilriss kommt unangekündigt" if g.launch and g.launch.active() else "Ohne Seil: Fahrt halten, Landefeld wählen, landen."
			elif id == "platzrunde":
				live = "Entfernung zur Landemarke %.1f km, Höhe %d m über Grund, Fahrwerk %s" % [Vector2(f.position.x, f.position.z).distance_to(_target) / 1000.0, roundi(f.agl), "draußen" if f.gear_pos > 0.5 else "DRIN!"]
			else:
				live = "Höhe %d m über Grund: Feld wählen und landen" % roundi(f.agl)
			if _airborne and f.on_ground and f.stopped and not (g.launch and g.launch.active()):
				var p := Vector2(f.position.x, f.position.z)
				var fr: Dictionary = _main.terrain.field_rating(p.x, p.y, Vector2(f.forward().x, f.forward().z).normalized())
				var af: Dictionary = _main.terrain.nearest_airfield(p)
				var at_field: bool = not af.is_empty() and p.distance_to(Vector2(af.pos.x, af.pos.z)) < 1200.0
				var soft := absf(_td_vz) < 2.5
				if f.belly:
					return _done(false, "Bauchlandung: Fahrwerk vergessen.")
				if id == "platzrunde":
					var tdp := _td_pos if _td_pos != Vector2.INF else p
					var d := tdp.distance_to(_target)
					var along := (tdp - _target).dot(_land_dir)
					return _done(at_field and d < 400.0, "Aufgesetzt %d m %s der Landemarke, Sinken beim Aufsetzen %.1f m/s." % [roundi(d), "hinter" if along > 0.0 else "vor", absf(_td_vz)], clampf(100.0 - d / 4.0 - maxf(absf(_td_vz) - 1.0, 0.0) * 20.0, 0.0, 100.0))
				# nach einer Startunterbrechung zählt jede heile Landung (geradeaus ins Feld ist richtig)
				var good := at_field or float(fr.suit) > 0.6 or ((id == "seilriss" or id == "winde") and float(fr.suit) > 0.2)
				return _done(good and soft, "Gelandet %s (%s), Sinken %.1f m/s." % ["auf dem Flugplatz" if at_field else "im Feld", fr.name, absf(_td_vz)], (100.0 if at_field else float(fr.suit) * 100.0) - maxf(absf(_td_vz) - 1.0, 0.0) * 20.0)
		"thermik":
			var gain := f.position.y - _h0
			live = "Höhengewinn %+d m von 300 m, Zeit %d von 300 s, Vario %+.1f" % [roundi(gain), roundi(t), f.te_vario]
			if gain >= 300.0:
				return _done(true, "300 m in %d s, also %.1f m/s im Schnitt." % [roundi(t), gain / t], clampf(gain / t / 2.0 * 100.0, 0.0, 100.0))
			if t > 300.0:
				return _done(false, "In fünf Minuten %+d m. Tipp: beim stärksten Steigen kurz flacher, dann wieder eindrehen." % roundi(gain))
	return false


func _done(ok: bool, text: String, sc: float = 0.0) -> bool:
	state = "geschafft" if ok else "nicht geschafft"
	score = clampf(sc, 10.0, 100.0) if ok else 0.0
	result = "%s: %s%s" % [title, ("Geschafft, %d Punkte. " % roundi(score)) if ok else "Nicht geschafft. ", text]
	live = ""
	return true


## Bestwerte je Übung
static func best(lid: String) -> float:
	return float(Records.load_all().get("flugschule", {}).get(lid, -1.0))


static func store(lid: String, sc: float) -> void:
	var d := Records.load_all()
	var fs: Dictionary = d.get("flugschule", {})
	fs[lid] = maxf(float(fs.get(lid, 0.0)), sc)
	d["flugschule"] = fs
	Records.save_all(d)
