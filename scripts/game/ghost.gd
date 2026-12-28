class_name GhostRun
extends RefCounted
## Geisterflug: die eigene Bestzeit fliegt halbdurchsichtig mit. Der Geist startet, wenn du
## durchs erste Tor (Tiefflugstrecke) oder über die Abfluglinie (Rennen) fliegst. Er hat keine
## Masse: weder FLARM noch Zusammenstoß. Je Strecke und Flugzeugtyp eine Datei.

static var dir := "user://geister"      ## Tests schreiben woanders hin

var main: Node
var key := ""
var best := {}                    ## {total, splits, track}
var body: Glider
var t := -1.0                     ## Zeit seit Tor 1 / Abflug, < 0: noch nicht gestartet
var splits: Array = []
var _from := 0.0                  ## Uhrzeit der Aufzeichnung beim Start der Wertung
var _tr: FlightTrack


func _init(m: Node) -> void:
	main = m


static func file_of(k: String) -> String:
	return "%s/%s.geist" % [dir, k.to_lower().validate_filename().replace(" ", "_")]


static func load_run(k: String) -> Dictionary:
	var f := FileAccess.open(file_of(k), FileAccess.READ)
	if f == null:
		return {}
	var v: Variant = f.get_var(false)
	if not (v is Dictionary) or not (v as Dictionary).has("track"):
		return {}
	var tr := FlightTrack.unpack(v.track)
	return {"total": float(v.total), "splits": v.splits, "track": tr} if tr.size() > 2 else {}


## Speichert den Lauf, wenn er schneller ist als der bisherige Geist
static func save_run(k: String, total: float, sp: Array, tr: FlightTrack) -> bool:
	var old := load_run(k)
	if tr.size() < 3 or (not old.is_empty() and float(old.total) <= total):
		return false
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(file_of(k), FileAccess.WRITE)
	if f == null:
		return false
	f.store_var({"total": total, "splits": sp, "track": tr.pack()}, false)
	return true


func begin(k: String) -> void:
	drop()
	key = k
	t = -1.0
	splits = []
	best = load_run(k) if k != "" and Settings.get_opt("ghost", true) else {}


func drop() -> void:
	if body and is_instance_valid(body):
		body.queue_free()
	body = null


## Wertung beginnt (Tor 1, Abflug; ein erneuter Abflug beginnt von vorn)
func go(rec_clock: float, elapsed := 0.0) -> void:
	_from = rec_clock - elapsed
	t = elapsed
	if elapsed == 0.0:
		splits = []
	if best.is_empty():
		return
	if body == null:
		body = Glider.new()
		body.name = "Geist"
		body.setup_puppet(main.player.flight.params, main.player.flight.ground_sampler, ("Bestwert %.1f km" % -float(best.total)) if float(best.total) < 0.0 else "Bestzeit " + RaceManager.fmt_time(best.total), Color(0.6, 0.85, 1.0))
		main.get_node("Game").add_child(body)
		body.make_ghost()


## Zwischenzeit; liefert den Vergleich mit der Bestzeit als Text ("" = keiner)
func split() -> String:
	splits.append(t)
	var i := splits.size() - 1
	var bs: Array = best.get("splits", [])
	if i >= bs.size():
		return ""
	var d := t - float(bs[i])
	return ("%.1f s %s" % [absf(d), "hinter" if d > 0.0 else "vor"]).replace(".", ",") + " deiner Bestzeit"


func update(dt: float) -> void:
	if t < 0.0:
		return
	t += dt
	if body == null:
		return
	var tr: FlightTrack = best.track
	body.visible = tr.apply(t, body, dt) and bool(Settings.get_opt("ghost", true))
	if body.visible:
		body._sync()


## Ziel erreicht: als neuen Geist merken, wenn schneller
func finish(total: float, track: FlightTrack) -> bool:
	if key == "" or t < 0.0 or track == null:
		return false
	var end := _from + t
	t = -1.0
	if body and is_instance_valid(body):
		body.visible = false
	if Records.frozen and dir == "user://geister":      # Prüfläufe fassen die echten Geister nicht an
		return false
	var saved := save_run(key, total, splits, track.cut(_from, end, 0.25 if end - _from < 1800.0 else 0.5))
	if saved and Settings.get_opt("ghost", true):
		drop()                    # beim nächsten Durchgang fliegt schon dieser Lauf
		best = load_run(key)
	return saved
