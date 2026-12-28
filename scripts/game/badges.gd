class_name Badges
extends RefCounted
## FAI-Leistungsabzeichen für Segelflug (Sporting Code Sektion 3, Werte geprüft am 16.12.2026):
##   Silber: 5 Stunden Dauer, 50 km Strecke, 1000 m Höhengewinn
##   Gold:   5 Stunden Dauer, 300 km Strecke, 3000 m Höhengewinn
##   Diamanten: Zielflug 300 km (Hin-und-Rück oder Dreieck), Strecke 500 km, 5000 m Höhengewinn
## Im Spiel vereinfacht: Strecke und Zielflug zählen aus der freien Wertung oder aus einer
## geflogenen Aufgabe (Ankunft im Ziel), die Ausschreibung vorab entfällt.
## Gespeichert in den Rekorden unter "abzeichen": Schlüssel -> Datum.

const LIST := [
	["silber_dauer", "Silber: Dauer", "5 Stunden Flugzeit", "dauer", 5.0 * 3600.0],
	["silber_strecke", "Silber: Strecke", "50 km Strecke", "strecke", 50.0],
	["silber_hoehe", "Silber: Höhe", "1000 m Höhengewinn", "hoehe", 1000.0],
	["gold_dauer", "Gold: Dauer", "5 Stunden Flugzeit", "dauer", 5.0 * 3600.0],
	["gold_strecke", "Gold: Strecke", "300 km Strecke", "strecke", 300.0],
	["gold_hoehe", "Gold: Höhe", "3000 m Höhengewinn", "hoehe", 3000.0],
	["diamant_ziel", "Diamant: Zielflug", "300 km Dreieck oder Hin und zurück", "ziel", 300.0],
	["diamant_strecke", "Diamant: Strecke", "500 km Strecke", "strecke", 500.0],
	["diamant_hoehe", "Diamant: Höhe", "5000 m Höhengewinn (Welle)", "hoehe", 5000.0],
]


## Kennzahlen eines Flugs: Dauer (s), Strecke (km), Zielflug (km), Höhengewinn (m)
static func measure(g: Glider, task_km: float = 0.0, task_closed: bool = false) -> Dictionary:
	var out := {"dauer": 0.0, "strecke": task_km, "ziel": task_km if task_closed else 0.0, "hoehe": 0.0}
	# nur Abschnitte ohne Motorlauf zählen
	for pts in g.recorder.soaring_parts():
		out.dauer = maxf(float(out.dauer), float(pts[pts.size() - 1].w) - float(pts[0].w))
		var lo := INF
		for p in pts:
			lo = minf(lo, float(p.y))
			out.hoehe = maxf(float(out.hoehe), float(p.y) - lo)
		if pts.size() > 10:
			var fs := FreeScore.compute(pts)
			out.strecke = maxf(float(out.strecke), float(fs.free_km))
			out.ziel = maxf(float(out.ziel), maxf(float(fs.tri_km), float(fs.oar_km)))
	return out


## Nach einem Flug prüfen; liefert die neu erreichten Abzeichen (Namen)
static func check_flight(g: Glider, task_km: float = 0.0, task_closed: bool = false) -> Array[String]:
	var m := measure(g, task_km, task_closed)
	var d := Records.load_all()
	var have: Dictionary = d.get("abzeichen", {})
	var best: Dictionary = d.get("abzeichen_best", {})
	for k in ["dauer", "strecke", "ziel", "hoehe"]:
		best[k] = maxf(float(best.get(k, 0.0)), float(m[k]))
	var new: Array[String] = []
	for b in LIST:
		if have.has(b[0]):
			continue
		if float(m[b[3]]) >= float(b[4]):
			have[b[0]] = Time.get_date_string_from_system()
			new.append(str(b[1]))
	d["abzeichen"] = have
	d["abzeichen_best"] = best
	Records.save_all(d)
	return new


## Übersicht für das Menü
static func overview() -> String:
	var d := Records.load_all()
	var have: Dictionary = d.get("abzeichen", {})
	var best: Dictionary = d.get("abzeichen_best", {})
	var lines: Array[String] = []
	for b in LIST:
		var done := have.has(b[0])
		lines.append("%s  %-22s %-38s %s" % ["✔" if done else "·", b[1], b[2], ("erreicht am " + str(have[b[0]])) if done else ""])
	lines.append("")
	lines.append("Bisher beste Werte: Flugzeit %s, Strecke %.0f km, Zielflug %.0f km, Höhengewinn %d m" % [
		RaceManager.fmt_time(float(best.get("dauer", 0.0))), float(best.get("strecke", 0.0)), float(best.get("ziel", 0.0)), roundi(float(best.get("hoehe", 0.0)))])
	lines.append("Strecke und Zielflug zählen aus der freien Wertung oder aus einer geflogenen Aufgabe; Höhengewinn = vom tiefsten zum danach höchsten Punkt (5000 m gehen nur in der Welle).")
	return "\n".join(lines)
