class_name Bladder
extends Node3D
## Kleiner Gag: Die Blase des Piloten füllt sich im Flug. Ist sie voll, wird er nervös und
## zappelt am Knüppel. Eine Taste: in die Tüte pinkeln, noch einmal drücken: Tüte abwerfen.

signal message(text: String, secs: float)
signal plop                        ## Tüte am Boden aufgeschlagen

const FILL_TIME := 25.0 * 60.0     ## s von leer bis voll (Flugzeit, mit Zeitraffer entsprechend schneller)
const PEE_TIME := 9.0              ## s für eine volle Blase
const NERVES_TIME := 240.0         ## s von "voll" bis ganz nervös
const URGE := 0.75                 ## ab hier meldet sich die Blase

const NERVOUS := ["Du rutschst auf dem Sitz hin und her ...", "Nicht an Wasser denken. Nicht an die Talsperre da unten.",
	"Der Knüppel zittert. Nein, das bist du.", "Warum plätschert der Bach da unten so laut?",
	"Noch ein Bart, dann aber wirklich.", "Beine überkreuzen geht hier drin nicht."]

var level := 0.0                   ## 0 leer, 1 voll
var nerves := 0.0                  ## 0 ruhig, 1 ganz nervös (bewegt Knüppel und Pedale)
var peeing := false
var bag := 0.0                     ## Inhalt der Tüte (0 = keine volle Tüte an Bord)
var _told := 0
var _nag := 0.0
var _joke := 0
var _drops: Array = []             ## fallende Tüten: [Knoten, Geschwindigkeit]
var _splats: Array = []


func restart(start_level := -1.0) -> void:
	level = start_level if start_level >= 0.0 else randf_range(0.10, 0.35)
	nerves = 0.0
	peeing = false
	bag = 0.0
	_told = 0
	_nag = 0.0
	_joke = randi() % NERVOUS.size()
	for d in _drops:
		d[0].queue_free()
	for s in _splats:
		s.queue_free()
	_drops.clear()
	_splats.clear()


func update(dt: float, key: String) -> void:
	if peeing:
		var d := minf(dt / PEE_TIME, level)
		level -= d
		bag += d
		nerves = move_toward(nerves, 0.0, dt / 4.0)
		if level <= 0.001:
			level = 0.0
			peeing = false
			_told = 0
			message.emit("Aaah. Tüte ist zu. Taste %s wirft sie ab" % key, 5.0)
		return
	level = minf(level + dt / FILL_TIME, 1.0)
	if level >= 1.0:
		nerves = minf(nerves + dt / NERVES_TIME, 1.0)
		_nag -= dt
		if _nag <= 0.0:
			_nag = 40.0
			message.emit(("Blase voll! Taste %s hilft" % key) if _told < 2 else NERVOUS[_joke % NERVOUS.size()], 5.0)
			_told = 2
			_joke += 1
	else:
		nerves = move_toward(nerves, 0.0, dt / 4.0)
		if level > URGE and _told == 0:
			_told = 1
			message.emit("Die Blase meldet sich (Taste %s)" % key, 4.0)


## Tastendruck. f: das Flugzeug, busy: gerade keine Hand frei (Windenstart, Schlepp)
func press(f: FlightModel, busy: bool, key: String) -> void:
	if peeing:
		message.emit("Moment noch ...", 1.5)
	elif bag > 0.0:
		if f.on_ground:
			bag = 0.0
			message.emit("Tüte ordentlich in den Mülleimer geworfen", 3.0)
		else:
			_drop(f)
	elif f.crashed:
		return
	elif level < 0.08:
		message.emit("Gerade kommt nichts", 2.0)
	elif f.on_ground:
		if f.stopped:
			level = 0.0
			nerves = 0.0
			_told = 0
			message.emit("Kurz hinter den Anhänger. Erledigt", 3.0)
		else:
			message.emit("Erst ausrollen!", 2.0)
	elif busy:
		message.emit("Jetzt nicht, erst ausklinken!", 2.0)
	else:
		peeing = true
		message.emit("Tüte raus, laufen lassen ...", 3.0)


func _drop(f: FlightModel) -> void:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.16 + 0.06 * clampf(bag, 0.0, 1.0)
	m.height = m.radius * 2.4
	m.radial_segments = 10
	m.rings = 6
	mi.mesh = m
	mi.material_override = _material()
	add_child(mi)
	mi.position = f.position + f.basis * Vector3(-0.6, -0.2, 0.4)
	_drops.append([mi, f.velocity + f.basis * Vector3(-3.0, 0.5, 0.0)])
	bag = 0.0
	message.emit("Tüte abgeworfen" if f.agl > 150.0 else "Tüte abgeworfen. Hoffentlich steht da keiner", 3.0)


func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.85, 0.25, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.25
	return mat


## Fall der Tüten: Luftwiderstand bremst sie auf etwa 90 km/h. place: Vector2 -> nächster Ort
func update_drops(dt: float, ground: Callable, air: Callable, place: Callable) -> void:
	for i in range(_drops.size() - 1, -1, -1):
		var n: MeshInstance3D = _drops[i][0]
		var p := n.position
		var rel: Vector3 = _drops[i][1] - (air.call(p) as Vector3)
		_drops[i][1] += (Vector3(0.0, -FlightModel.G, 0.0) - rel * rel.length() * FlightModel.G / 625.0) * dt
		p += _drops[i][1] * dt
		var gh: float = ground.call(p.x, p.z)
		if p.y > gh:
			n.position = p
			n.rotate_x(dt * 5.0)
			continue
		_drops.remove_at(i)
		n.queue_free()
		var s := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.3
		cm.bottom_radius = 1.5
		cm.height = 0.06
		cm.radial_segments = 12
		s.mesh = cm
		s.material_override = _material()
		add_child(s)
		s.position = Vector3(p.x, gh + 0.04, p.z)
		_splats.append(s)
		if _splats.size() > 12:
			(_splats.pop_front() as Node).queue_free()
		message.emit("Platsch! Treffer bei %s" % place.call(Vector2(p.x, p.z)), 4.0)
		plop.emit()


func state() -> Array:
	return [level, nerves, bag]


func set_state(a: Array) -> void:
	restart(float(a[0]))
	nerves = float(a[1])
	bag = float(a[2])
