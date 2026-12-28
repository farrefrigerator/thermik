class_name SaveGame
extends RefCounted
## Spielstände: beliebig viele Plätze unter user://spielstaende/<Nr>.sav.
## Gespeichert wird die Startkonfiguration (daraus baut das Spiel die Welt neu auf)
## und der laufende Zustand: Flugzeuge, KI, Wertung, Thermik, Uhrzeit.
## Die Zustände der Objekte werden allgemein über ihre Skriptvariablen erfasst
## (nur einfache Werte, keine Verweise auf Knoten oder Objekte).

const DIR := "user://spielstaende"
const VERSION := 2
const QUICK := "schnell"          ## Platz für Schnellspeichern (F5 / F9)


## Alle einfachen Skriptvariablen eines Objekts
static func capture(obj: Object, skip: Array = []) -> Dictionary:
	var d := {}
	if obj == null:
		return d
	for p in obj.get_property_list():
		if not (int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var n: String = p.name
		if n in skip:
			continue
		var v: Variant = obj.get(n)
		if _plain(v):
			d[n] = v
	return d


## Werte zurückschreiben (typisierte Felder werden passend befüllt)
static func restore(obj: Object, d: Dictionary) -> void:
	if obj == null:
		return
	for n in d.keys():
		if not (n in obj):
			continue
		var cur: Variant = obj.get(n)
		var v: Variant = d[n]
		if cur is Array and v is Array:
			(cur as Array).assign(v)
		elif typeof(cur) == typeof(v) or cur == null:
			obj.set(n, v)
		elif (typeof(cur) == TYPE_INT or typeof(cur) == TYPE_FLOAT) and (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT):
			obj.set(n, v)


## Lässt sich der Wert ohne Objektverweise speichern?
static func _plain(v: Variant) -> bool:
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return false
		TYPE_ARRAY:
			for e in v:
				if not _plain(e):
					return false
			return true
		TYPE_DICTIONARY:
			for k in v.keys():
				if not _plain(k) or not _plain(v[k]):
					return false
			return true
	return true


static func _path(slot: String) -> String:
	return "%s/%s.sav" % [DIR, slot]


## Neuer Platz: nächste freie Nummer
static func new_slot() -> String:
	var n := 1
	while FileAccess.file_exists(_path("%03d" % n)):
		n += 1
	return "%03d" % n


static func write(slot: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	data["version"] = VERSION
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	data["slot"] = slot
	var f := FileAccess.open(_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(data, false)
	f.close()
	return true


static func read(slot: String) -> Dictionary:
	var f := FileAccess.open(_path(slot), FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = f.get_var(false)
	f.close()
	if not (v is Dictionary) or int((v as Dictionary).get("version", 0)) != VERSION:
		return {}
	return v


static func remove(slot: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path(slot)))


static func exists(slot: String) -> bool:
	return FileAccess.file_exists(_path(slot))


## Kopfdaten aller Spielstände, neueste zuerst: [{slot, title, info, saved_at}]
static func list() -> Array:
	var out: Array = []
	var da := DirAccess.open(DIR)
	if da == null:
		return out
	for fn in da.get_files():
		if not fn.ends_with(".sav"):
			continue
		var d := read(fn.get_basename())
		if d.is_empty():
			continue
		out.append({"slot": fn.get_basename(), "title": str(d.get("title", "")),
			"info": str(d.get("info", "")), "saved_at": str(d.get("saved_at", ""))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.saved_at > b.saved_at)
	return out
