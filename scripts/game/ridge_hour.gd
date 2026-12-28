class_name RidgeHour
extends RefCounted
## Hangflug-Wertung: Wie viele Kilometer schafft man am Teutoburger Wald in fester Zeit? Gezählt
## wird der Weg entlang der Kante, hin und her, solange man am Hang bleibt. Die Uhr läuft ab
## dem ersten Meter. Kreisen und Aufkreuzen kosten nur Zeit.

const NEAR := 1500.0              ## m seitlicher Abstand zur Kante, in dem es zählt
const ABOVE := 700.0              ## m über der Kante, höher ist es kein Hangflug mehr
const TURN := 250.0               ## m, die man zurückfliegen muss, damit es als Wende gilt

var line := PackedVector2Array()
var crest: Callable               ## Geländehöhe (x, z)
var limit := 3600.0
var time := 0.0
var dist := 0.0                   ## gewertete Strecke (m)
var turns := 0
var counting := false
var done := false
var _s := NAN                     ## Lage auf der Kante (m)
var _ext := 0.0                   ## äußerster Punkt in der jetzigen Richtung
var _dir := 0.0


func setup(l: PackedVector2Array, minutes: float, ground: Callable) -> void:
	line = l
	crest = ground
	limit = minutes * 60.0


## (Abstand, Bogenlänge, Höhe der Kante)
func project(p: Vector2) -> Vector3:
	var best := Vector3(INF, 0.0, 0.0)
	var acc := 0.0
	var at := Vector2.ZERO
	for i in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		var d := p.distance_to(q)
		if d < best.x:
			best.x = d
			best.y = acc + line[i].distance_to(q)
			at = q
		acc += line[i].distance_to(line[i + 1])
	best.z = float(crest.call(at.x, at.y))
	return best


## true = Zeit abgelaufen oder Flug beendet (einmal)
func update(dt: float, pos: Vector3, on_ground: bool, motor: bool) -> bool:
	if done:
		return false
	var q := project(Vector2(pos.x, pos.z))
	counting = q.x < NEAR and pos.y - q.z < ABOVE and not on_ground
	if time > 0.0 or counting:
		time += dt
	if counting:
		if is_nan(_s):
			_ext = q.y
			_dir = 0.0
		elif _dir == 0.0:
			if absf(q.y - _ext) > 50.0:
				_dir = signf(q.y - _ext)
				dist += absf(q.y - _ext)
				_ext = q.y
		elif (q.y - _ext) * _dir > 0.0:
			dist += (q.y - _ext) * _dir
			_ext = q.y
		elif (_ext - q.y) * _dir > TURN:
			# gewendet: der Rückweg seit dem äußersten Punkt zählt mit
			dist += (_ext - q.y) * _dir
			_dir = -_dir
			_ext = q.y
			turns += 1
		_s = q.y
	else:
		_s = NAN                   # weg vom Hang: neu ansetzen, der Abstecher zählt nicht
	if time >= limit or time > 0.0 and (motor or on_ground):
		done = true
		counting = false
		return true
	return false


func state() -> Array:
	return [time, dist, turns, done, _s, _ext, _dir]


func set_state(a: Array) -> void:
	time = float(a[0])
	dist = float(a[1])
	turns = int(a[2])
	done = bool(a[3])
	_s = float(a[4])
	_ext = float(a[5])
	_dir = float(a[6])


func restart() -> void:
	set_state([0.0, 0.0, 0, false, NAN, 0.0, 0.0])


func speed() -> float:
	return dist / maxf(time, 1.0) * 3.6
