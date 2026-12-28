class_name CustomTasks
extends RefCounted
## Eigene Aufgaben aus dem Aufgabeneditor, gespeichert in user://aufgaben.cfg

const PATH := "user://aufgaben.cfg"


static func load_all() -> Array:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return []
	var out: Array = cf.get_value("aufgaben", "liste", [])
	return out


static func save_all(defs: Array) -> void:
	var cf := ConfigFile.new()
	cf.set_value("aufgaben", "liste", defs)
	cf.save(PATH)


## Aufgabe speichern (gleicher Name ersetzt die alte)
static func store(d: Dictionary) -> void:
	var defs := load_all()
	for i in range(defs.size() - 1, -1, -1):
		if str(defs[i].get("name", "")) == str(d.get("name", "")):
			defs.remove_at(i)
	defs.append(d)
	save_all(defs)


static func remove(name: String) -> void:
	var defs := load_all()
	for i in range(defs.size() - 1, -1, -1):
		if str(defs[i].get("name", "")) == name:
			defs.remove_at(i)
	save_all(defs)
