class_name FieldLife
extends Node3D
## Leben am Heimatplatz: Startwagen, Helfer an der Fläche, Windenfahrer mit Blinklicht, der Lepo
## (holt nach jedem Windenstart die Seile), Zuschauer, die bei tiefen Überflügen winken, Autos und
## Anhänger an der Halle. Dazu der Rückholer nach einer Außenlandung.
## Nur Darstellung: nichts davon beeinflusst den Flug.

const REACH := 2600.0                 ## m, weiter weg wird nichts gezeigt

var main: Node
var home := Vector3.ZERO
var people: Array = []                ## [Knoten, Arm, Phase, winkt]
var crew: Node3D                      ## Rückholer: Auto mit Anhänger
var crew_state := ""                  ## "", "unterwegs", "da"
var _runner: Array = []
var _runner_l: Launch
var _lepo: Node3D
var _lepo_t := -1.0
var _winch_l: Launch
var _beacon: MeshInstance3D
var _crew_people: Array = []
var _path := PackedVector2Array()
var _crew_u := 0.0
var _dir := Vector2.UP
var _t := 0.0
var _rng := RandomNumberGenerator.new()
static var _mats := {}


static func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		_mats[c] = MeshKit.material(c, 0.8)
	return _mats[c]


static func _part(root: Node3D, size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(c)
	mi.position = pos
	mi.visibility_range_end = REACH
	root.add_child(mi)
	return mi


## Person, rund 1,75 m; liefert [Knoten, Arm]
static func person(shirt: Color, trousers: Color, hat := Color(0, 0, 0, 0)) -> Array:
	var n := Node3D.new()
	_part(n, Vector3(0.15, 0.85, 0.17), Vector3(-0.1, 0.42, 0), trousers)
	_part(n, Vector3(0.15, 0.85, 0.17), Vector3(0.1, 0.42, 0), trousers)
	_part(n, Vector3(0.44, 0.62, 0.25), Vector3(0, 1.15, 0), shirt)
	_part(n, Vector3(0.21, 0.26, 0.22), Vector3(0, 1.61, 0), Color(0.86, 0.68, 0.55))
	_part(n, Vector3(0.26, 0.08, 0.30), Vector3(0, 1.77, -0.02), hat if hat.a > 0.0 else Color(0.25, 0.17, 0.1))
	_part(n, Vector3(0.11, 0.6, 0.12), Vector3(-0.29, 1.13, 0), shirt)
	var arm := Node3D.new()
	arm.position = Vector3(0.29, 1.42, 0)
	n.add_child(arm)
	_part(arm, Vector3(0.11, 0.6, 0.12), Vector3(0, -0.28, 0), shirt)
	return [n, arm]


static func _wheels(n: Node3D, w: float, zs: Array) -> void:
	for z: float in zs:
		for sd in [-1.0, 1.0]:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.32
			cm.bottom_radius = 0.32
			cm.height = 0.2
			cm.radial_segments = 12
			mi.mesh = cm
			mi.rotation.z = PI / 2
			mi.position = Vector3(sd * w, 0.32, z)
			mi.material_override = _mat(Color(0.07, 0.07, 0.07))
			mi.visibility_range_end = REACH
			n.add_child(mi)


## Auto, Front nach -Z
static func car(c: Color, van := false) -> Node3D:
	var n := Node3D.new()
	var glass := Color(0.12, 0.16, 0.2)
	if van:
		_part(n, Vector3(1.9, 1.5, 4.9), Vector3(0, 1.15, 0), c)
		_part(n, Vector3(1.92, 0.5, 3.6), Vector3(0, 1.55, -0.4), glass)
	else:
		_part(n, Vector3(1.75, 0.62, 4.3), Vector3(0, 0.66, 0), c)
		_part(n, Vector3(1.55, 0.52, 2.2), Vector3(0, 1.2, 0.35), glass)
		_part(n, Vector3(1.5, 0.08, 1.9), Vector3(0, 1.48, 0.35), c)
	_part(n, Vector3(1.6, 0.14, 0.06), Vector3(0, 0.72, -2.17 if not van else -2.47), Color(0.95, 0.95, 0.85))
	_part(n, Vector3(1.6, 0.14, 0.06), Vector3(0, 0.72, 2.17 if not van else 2.47), Color(0.7, 0.08, 0.06))
	_wheels(n, 0.8, [-1.35, 1.35])
	return n


## Segelfluganhänger, Deichsel nach -Z
static func trailer() -> Node3D:
	var n := Node3D.new()
	var white := Color(0.93, 0.93, 0.91)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshKit.tapered_box(Vector3(0, 1.12, -4.1), Vector3(0, 0.95, 4.4), Vector2(1.45, 1.35), Vector2(0.95, 0.9))
	mi.material_override = _mat(white)
	mi.visibility_range_end = REACH
	n.add_child(mi)
	_part(n, Vector3(0.1, 0.1, 1.6), Vector3(0, 0.5, -4.8), Color(0.3, 0.3, 0.3))
	_part(n, Vector3(1.47, 0.07, 5.0), Vector3(0, 0.95, -1.4), Color(0.75, 0.15, 0.1))
	_wheels(n, 0.78, [0.3])
	return n


func clear() -> void:
	for c in get_children():
		c.queue_free()
	people.clear()
	_runner = []
	_runner_l = null
	_lepo = null
	_lepo_t = -1.0
	_winch_l = null
	_beacon = null
	crew = null
	crew_state = ""
	_crew_people.clear()


func _put(n: Node3D, p: Vector2, look: Vector2) -> void:
	add_child(n)
	n.position = Vector3(p.x, main.terrain.height_at(p.x, p.y), p.y)
	n.rotation.y = atan2(-look.x, -look.y)


func _folk(p: Vector2, look: Vector2, waves := true) -> Array:
	var shirts := [Color(0.85, 0.2, 0.15), Color(0.15, 0.35, 0.7), Color(0.95, 0.85, 0.3), Color(0.9, 0.9, 0.9), Color(0.2, 0.5, 0.25), Color(0.95, 0.5, 0.1)]
	var hats := [Color(0.92, 0.9, 0.82), Color(0.2, 0.3, 0.6), Color(0, 0, 0, 0)]
	var q := person(shirts[_rng.randi() % shirts.size()], Color(0.2, 0.22, 0.3) if _rng.randf() < 0.6 else Color(0.6, 0.55, 0.42), hats[_rng.randi() % hats.size()])
	_put(q[0], p, look)
	var e := [q[0], q[1], _rng.randf() * TAU, waves]
	people.append(e)
	return e


## Platz einrichten (nach dem Aufbau der Startaufstellung)
func begin(m: Node) -> void:
	main = m
	clear()
	if not Settings.get_opt("field_life", true) or (main.terrain.home_field() as Dictionary).is_empty():
		return
	var af: Dictionary = main.terrain.home_field()
	home = af.pos
	_rng.seed = hash(str(af.name))
	var ln: LaunchManager = main.launcher
	var h := deg_to_rad(float(af.heading))
	_dir = Vector2(sin(h), -cos(h))
	if ln.active():
		_dir = ln.dir
	elif _dir.dot(main.weather.wind_2d(home.y + 100.0)) > 0.0:
		_dir = -_dir
	var c := Vector2(home.x, home.z)
	var perp := Vector2(-_dir.y, _dir.x)
	# Startstelle: Startwagen, Kladde, wartende Leute auf der freien Seite der Bahn
	var s := c - _dir * 440.0 - perp * 38.0
	_put(car(Color(0.95, 0.75, 0.1), true), s, perp)
	_part(_table_at(s + _dir * 5.0), Vector3(1.6, 0.06, 0.8), Vector3(0, 0.74, 0), Color(0.6, 0.45, 0.3))
	for k in 6:
		_folk(s + _dir * (3.5 + k * 1.3) + perp * _rng.randf_range(-1.5, 2.5), perp.rotated(_rng.randf_range(-0.8, 0.8)))
	for k in 3:
		_folk(c - _dir * (440.0 - k * 9.0) + perp * (30.0 + k * 24.0), -perp)
	# Halle: Autos, Anhänger, Leute auf der Terrasse
	var b := Basis(Vector3.UP, -h)
	var at := func(x: float, z: float) -> Vector2:
		var q := b * Vector3(x, 0, z)
		return c + Vector2(q.x, q.z)
	var side := Vector2(cos(h), sin(h))
	var paints := [Color(0.7, 0.1, 0.1), Color(0.2, 0.25, 0.32), Color(0.85, 0.85, 0.85), Color(0.12, 0.3, 0.5), Color(0.5, 0.52, 0.55)]
	for k in 7:
		_put(car(paints[_rng.randi() % paints.size()], k == 3), at.call(128.0, 42.0 + k * 3.4), -side)
	for k in 6:
		_put(trailer(), at.call(150.0, 50.0 + k * 3.6), -side)
	for k in 7:
		_folk(at.call(118.0 + _rng.randf_range(-3, 3), -8.0 + k * 1.8), -side.rotated(_rng.randf_range(-0.7, 0.7)))
	# Winde: Fahrer und Blinklicht, dazu der Lepo
	if ln.kind == "winch":
		var w := ln.winch_point(0)
		var wp := Vector2(w.x, w.z)
		_folk(wp - _dir * 4.6 + perp * 0.8, -_dir, false)
		_beacon = _part(self, Vector3(0.35, 0.35, 0.35), Vector3(w.x, w.y + 1.9, w.z), Color(1.0, 0.6, 0.05))
		var bm := StandardMaterial3D.new()
		bm.albedo_color = Color(1.0, 0.6, 0.05)
		bm.emission_enabled = true
		bm.emission = Color(1.0, 0.55, 0.0)
		_beacon.material_override = bm
		_lepo = car(Color(0.2, 0.42, 0.25), true)
		_put(_lepo, wp - perp * 14.0, -_dir)
	# Helfer an der Fläche
	_runner = _folk(s + _dir * 14.0, perp, false)


func _table_at(p: Vector2) -> Node3D:
	var n := Node3D.new()
	_put(n, p, _dir)
	return n


func update(dt: float) -> void:
	if main == null:
		return
	_t += dt
	var cam: Vector3 = main.camera.cam.global_position
	if crew:
		var pp: Vector3 = main.player.flight.position
		if Vector2(pp.x, pp.z).distance_to(_path[1]) > 250.0:
			send_home()              # zurückgesetzt oder mit Motor weggeflogen
		else:
			_drive_crew(dt)
	var near := cam.distance_to(home) < REACH + 900.0
	if not near or people.is_empty():
		return
	_animate()
	_help_launch()
	_drive_lepo(dt)
	if _beacon:
		(_beacon.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0 if fmod(_t, 0.9) < 0.15 else 0.1


## Wer tief vorbeikommt, dem wird gewunken; sonst schauen die Leute dem Flugzeug nach
func _animate() -> void:
	var f: FlightModel = main.player.flight
	for e in people:
		var n: Node3D = e[0]
		var arm: Node3D = e[1]
		var d := f.position - n.position
		var low := bool(e[3]) and not f.on_ground and d.length() < 420.0 and f.agl < 160.0
		if low:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-d.x, -d.z), 0.08)
			arm.rotation.z = lerpf(arm.rotation.z, 2.6 + sin(_t * 9.0 + float(e[2])) * 0.4, 0.15)
		elif e != _runner:
			arm.rotation.z = lerpf(arm.rotation.z, 0.06 + 0.04 * sin(_t * 0.7 + float(e[2])), 0.08)


## Hält die Fläche, bis das Seil strafft, läuft die ersten Meter mit und geht zurück
func _help_launch() -> void:
	if _runner.is_empty():
		return
	var n: Node3D = _runner[0]
	var arm: Node3D = _runner[1]
	for g in main.launcher.launches:
		if is_instance_valid(g) and (main.launcher.launches[g] as Launch).phase == Launch.Phase.READY:
			_runner_l = main.launcher.launches[g]
	if _runner_l == null:
		return
	if not is_instance_valid(_runner_l.glider):
		_runner_l = null
		return
	var g: Glider = _runner_l.glider
	var f := g.flight
	var tip := f.position + f.basis.x * -(f.params.span * 0.5 - 0.6) + f.forward() * -0.7
	var gone := f.position.distance_to(_runner_l.lane_pos)
	if gone < 22.0 and f.on_ground:
		n.position = Vector3(tip.x, main.terrain.height_at(tip.x, tip.z), tip.z)
		n.rotation.y = atan2(-_dir.x, -_dir.y)
		arm.rotation.x = 1.35 - 0.3
		arm.rotation.z = 0.0
		n.position.y += absf(sin(_t * 11.0)) * 0.07 if f.ias > 1.0 else 0.0
	else:
		arm.rotation.x = 0.0
		_runner_l = null


## Der Lepo zieht nach jedem Windenstart die Seile wieder zur Startstelle aus und fährt zurück
func _drive_lepo(dt: float) -> void:
	if _lepo == null:
		return
	for g in main.launcher.launches:
		if not is_instance_valid(g):
			continue
		var l: Launch = main.launcher.launches[g]
		if l.kind == Launch.Kind.WINCH and l.phase == Launch.Phase.ACTIVE:
			_winch_l = l
	if _winch_l and _winch_l.phase == Launch.Phase.DONE:
		_winch_l = null
		if _lepo_t < 0.0:
			_lepo_t = 0.0
	if _lepo_t < 0.0:
		return
	_lepo_t += dt
	var ln: LaunchManager = main.launcher
	if not ln.active():
		return
	var perp := Vector2(-_dir.y, _dir.x)
	var a3 := ln.winch_point(0)
	var b3 := ln.lane_point(0)
	var a := Vector2(a3.x, a3.z) - perp * 14.0
	var b := Vector2(b3.x, b3.z) - perp * 14.0
	var leg := a.distance_to(b) / 15.0
	var u := clampf(_lepo_t / leg, 0.0, 1.0) if _lepo_t < leg + 6.0 else 1.0 - clampf((_lepo_t - leg - 6.0) / leg, 0.0, 1.0)
	var back := _lepo_t > leg + 6.0
	var p := a.lerp(b, u)
	_lepo.position = Vector3(p.x, main.terrain.height_at(p.x, p.y), p.y)
	var d := (_dir if back else -_dir)
	_lepo.rotation.y = lerp_angle(_lepo.rotation.y, atan2(-d.x, -d.y), clampf(dt * 3.0, 0.0, 1.0))
	if _lepo_t > leg * 2.0 + 7.0:
		_lepo_t = -1.0


# ------------------------------------------------------------------
# Rückholer
# ------------------------------------------------------------------

## Anfahrt suchen: aus der Richtung, in der am wenigsten Wald, Wasser und Häuser liegen
func approach(p: Vector2) -> PackedVector2Array:
	var t: Terrain = main.terrain
	var best := INF
	var out := PackedVector2Array()
	for k in 24:
		var d := Vector2.from_angle(TAU * k / 24.0)
		var cost := 0.0
		for i in range(2, 22):
			var q := p + d * (i * 20.0)
			cost += 40.0 if t.is_water(q.x, q.y) else t.forest_amount(q.x, q.y) * 6.0 + t.urban_amount(q.x, q.y) * 2.0 + t.gradient(q.x, q.y, 40.0).length() * 4.0
		if cost < best:
			best = cost
			out = PackedVector2Array([p + d * 420.0, p + d * 18.0])
	return out


## Funkruf nach der Außenlandung: Auto mit Anhänger fährt los
func call_crew() -> String:
	if not Settings.get_opt("field_life", true):
		return "Verstanden, das dauert. Setz dich im Menü zurück an den Platz"
	if crew_state == "unterwegs":
		return "Wir sind schon unterwegs"
	if crew_state == "da":
		return "Wir stehen neben dir und bauen in Ruhe ab"
	var f: FlightModel = main.player.flight
	var p := Vector2(f.position.x, f.position.z)
	_path = approach(p)
	_crew_u = 0.0
	crew = Node3D.new()
	add_child(crew)
	var c := car(Color(0.15, 0.3, 0.55))
	crew.add_child(c)
	var tr := trailer()
	tr.position.z = 7.9
	crew.add_child(tr)
	crew_state = "unterwegs"
	_place_crew()
	return "Verstanden, wir waren schon hinter dir her und sind gleich am Feld"


func send_home() -> void:
	if crew:
		crew.queue_free()
	crew = null
	crew_state = ""
	for e in _crew_people:
		people.erase(e)
		(e[0] as Node3D).queue_free()
	_crew_people.clear()


func _place_crew() -> void:
	var q := _path[0].lerp(_path[1], _crew_u)
	var d := (_path[1] - _path[0]).normalized()
	var t: Terrain = main.terrain
	var y0 := t.height_at(q.x, q.y)
	var y1 := t.height_at(q.x - d.x * 8.0, q.y - d.y * 8.0)
	crew.position = Vector3(q.x, y0, q.y)
	crew.rotation = Vector3(atan2(y0 - y1, 8.0), atan2(-d.x, -d.y), 0)


func _drive_crew(dt: float) -> void:
	if crew_state != "unterwegs":
		return
	var rest := _path[0].distance_to(_path[1]) * (1.0 - _crew_u)
	var v := clampf(rest * 0.35, 1.2, 12.0)
	_crew_u = minf(_crew_u + v * dt / _path[0].distance_to(_path[1]), 1.0)
	_place_crew()
	if _crew_u >= 1.0:
		crew_state = "da"
		var d := (_path[1] - _path[0]).normalized()
		for sd in [-1.6, 1.6]:
			_crew_people.append(_folk(_path[1] + d * 1.5 + d.orthogonal() * sd, d))
		main.extras.radio.say("Rückholer", "Da sind wir. Schöner Acker! Sag Bescheid, wenn wir abbauen sollen")
