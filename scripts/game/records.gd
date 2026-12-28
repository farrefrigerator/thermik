class_name Records
extends RefCounted
## Persönliche Rekorde: Bestzeiten je Aufgabe, weiteste freie Strecke.

const PATH := "user://records.json"


static func load_all() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var f := FileAccess.open(PATH, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


## Testläufe schreiben nichts in die Bestwerte
static var frozen := false


static func save_all(d: Dictionary) -> void:
	if frozen:
		return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "  "))


## Gibt true zurück, wenn es ein neuer Rekord ist
static func submit_time(task_name: String, seconds: float, glider: String) -> bool:
	var d := load_all()
	var key := "zeit:" + task_name
	if not d.has(key) or float(d[key].t) > seconds:
		d[key] = {"t": seconds, "glider": glider, "date": Time.get_date_string_from_system()}
		save_all(d)
		return true
	return false


static func submit_distance(km: float, glider: String) -> bool:
	var d := load_all()
	if not d.has("strecke") or float(d["strecke"].km) < km:
		d["strecke"] = {"km": km, "glider": glider, "date": Time.get_date_string_from_system()}
		save_all(d)
		return true
	return false


## Gesamtwertung: Tagespunkte eines Wettbewerbstags dazuzählen
## Tag zur Serie addieren; Grand Prix hat eine eigene Serie (andere Punkte)
static func add_day(points: Dictionary, task_name: String, key: String = "serie") -> void:
	var d := load_all()
	var s: Dictionary = d.get(key, {"tage": 0, "punkte": {}, "aufgaben": []})
	s.tage = int(s.tage) + 1
	(s.aufgaben as Array).append(task_name)
	for k in points.keys():
		s.punkte[k] = int(s.punkte.get(k, 0)) + int(points[k])
	d[key] = s
	save_all(d)


## Freie Wertung: die besten fünf Flüge
static func submit_free(score: Dictionary, glider: String) -> int:
	var d := load_all()
	var list: Array = d.get("frei", [])
	var entry := {"p": float(score.points), "km": float(score.free_km), "bonus": str(score.bonus), "glider": glider,
		"datum": Time.get_date_string_from_system()}
	list.append(entry)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.p) > float(b.p))
	list = list.slice(0, 5)
	d["frei"] = list
	save_all(d)
	return list.find(entry) + 1


static func free_text() -> String:
	var list: Array = load_all().get("frei", [])
	if list.is_empty():
		return ""
	var parts: Array[String] = []
	for i in list.size():
		parts.append("%d. %.1f P (%.0f km, %s)" % [i + 1, float(list[i].p), float(list[i].km), list[i].datum])
	return "Freie Wertung: " + ", ".join(parts)


## Sportflüge: Bestwert je Strecke und Flugzeugtyp. better: true = neuer Bestwert.
## low = kleinere Werte sind besser (Zeiten), sonst größere (Punkte).
static func submit_sport(key: String, glider: String, value: float, low: bool, info: String = "") -> Dictionary:
	var d := load_all()
	var s: Dictionary = d.get("sport", {})
	var k := key + "|" + glider
	var old: Dictionary = s.get(k, {})
	var better := old.is_empty() or (value < float(old.w) if low else value > float(old.w))
	if better:
		s[k] = {"w": value, "info": info, "date": Time.get_date_string_from_system()}
		d["sport"] = s
		save_all(d)
	return {"better": better, "old": float(old.get("w", NAN))}


## Bestenliste der Hangflug-Wertung (alle Flugzeuge): die zehn weitesten. Liefert den Platz, 0 = nicht dabei
static func submit_ridge(key: String, km: float, glider: String, info: String) -> int:
	var d := load_all()
	var all: Dictionary = d.get("hang", {})
	var list: Array = all.get(key, [])
	var e := {"km": km, "glider": glider, "info": info, "date": Time.get_date_string_from_system()}
	list.append(e)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.km) > float(b.km))
	list = list.slice(0, 10)
	all[key] = list
	d["hang"] = all
	save_all(d)
	return list.find(e) + 1


static func ridge_text(key: String) -> String:
	var list: Array = (load_all().get("hang", {}) as Dictionary).get(key, [])
	var out: Array[String] = []
	for i in list.size():
		out.append("%d. %.1f km  %s, %s" % [i + 1, float(list[i].km), list[i].glider, list[i].date])
	return "\n".join(out)


static func sport_best(key: String, glider: String) -> Dictionary:
	return (load_all().get("sport", {}) as Dictionary).get(key + "|" + glider, {})


static func reset_series() -> void:
	var d := load_all()
	d.erase("serie")
	d.erase("gp_serie")
	save_all(d)


static func series_text(top: int = 5, key: String = "serie") -> String:
	var d := load_all()
	if not d.has(key):
		return ""
	var s: Dictionary = d[key]
	var names: Array = s.punkte.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return int(s.punkte[a]) > int(s.punkte[b]))
	var parts: Array[String] = []
	for i in mini(top, names.size()):
		parts.append("%d. %s %d" % [i + 1, names[i], int(s.punkte[names[i]])])
	if key == "gp_serie":
		return "Grand-Prix-Serie nach %d Rennen: %s" % [int(s.tage), ", ".join(parts)]
	return "Gesamtwertung nach %d Tag%s: %s" % [int(s.tage), "" if int(s.tage) == 1 else "en", ", ".join(parts)]


static func summary(tasks: Array[Task]) -> String:
	var d := load_all()
	var lines: Array[String] = []
	for key in ["serie", "gp_serie"]:
		var st := series_text(5, key)
		if st != "":
			lines.append(st)
	for t in tasks:
		var key := "zeit:" + t.name
		if d.has(key):
			lines.append("Bestzeit %s: %s" % [t.name, RaceManager.fmt_time(float(d[key].t))])
	var ft := free_text()
	if ft != "":
		lines.append(ft)
	if d.has("strecke"):
		lines.append("Weiteste freie Strecke: %.1f km" % float(d["strecke"].km))
	return "\n".join(lines)
