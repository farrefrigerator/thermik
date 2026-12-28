class_name LowPass
extends RefCounted
## Schneller, tiefer Überflug am Flugplatz: erkennt ihn von selbst (in jedem Flug, an jedem
## Platz), misst Fahrt, Höhe, Lage zur Bahn und das Hochziehen und vergibt Punkte. Zur vollen
## Wertung gehört die Landung danach auf demselben Platz.
## 30 Fahrt, 20 Höhe, 10 Lage zur Bahnmitte, 20 Hochziehen, 20 Platzrunde mit Landung.

signal message(text: String, seconds: float)
signal scored(result: Dictionary)

enum State { IDLE, PASS, PULL, CIRCUIT }

const V_IN := 160.0 / 3.6         ## ab dieser Fahrt gilt es als Überflug
const H_IN := 60.0                ## m über Grund
const LATERAL := 110.0            ## m neben der Bahnmitte
const LANDING_TIME := 720.0       ## s Zeit für Platzrunde und Landung

var state := State.IDLE
var field := {}                   ## Platz des laufenden Überflugs
var result := {}                  ## {field, v, h, lat, gain, g, points, landed}
var _t := 0.0
var _n := 0
var _lat := 0.0
var _y0 := 0.0
var _vne := false


func reset() -> void:
	state = State.IDLE
	field = {}
	result = {}


## Lage zum Platz: x = längs der Bahn, y = quer dazu (m)
static func along(af: Dictionary, p: Vector3) -> Vector2:
	var h := deg_to_rad(float(af.heading))
	var d := Vector2(p.x - af.pos.x, p.z - af.pos.z)
	return Vector2(d.dot(Vector2(sin(h), -cos(h))), d.dot(Vector2(cos(h), sin(h))))


func update(dt: float, f: FlightModel, terrain: Terrain) -> void:
	_t += dt
	var h := f.agl - FlightModel.GEAR_HEIGHT
	match state:
		State.IDLE, State.CIRCUIT:
			if not f.on_ground and not f.crashed and h < H_IN and f.ias > V_IN:
				var af := terrain.nearest_airfield(Vector2(f.position.x, f.position.z))
				if not af.is_empty():
					var a := along(af, f.position)
					var trk := absf(sin(deg_to_rad(f.track_deg() - float(af.heading))))
					if absf(a.x) < float(af.length) * 0.5 + 200.0 and absf(a.y) < LATERAL and trk < 0.42:
						_begin(af, f, h)
						return
			if state == State.CIRCUIT:
				_wait_landing(f)
		State.PASS:
			var a := along(field, f.position)
			_n += 1
			_lat += absf(a.y)
			result.v = maxf(result.v, f.ias)
			result.g = maxf(result.g, f.load_factor)
			_vne = _vne or f.ias > f.params.vne * 1.01
			if h < float(result.h):
				result.h = h
			_y0 = minf(_y0, f.position.y)
			if f.crashed or f.on_ground:
				reset()
			elif h > H_IN + 15.0 or absf(a.x) > float(field.length) * 0.5 + 500.0 or absf(a.y) > LATERAL * 2.0:
				state = State.PULL
				_t = 0.0
		State.PULL:
			result.gain = maxf(result.gain, f.position.y - _y0)
			result.g = maxf(result.g, f.load_factor)
			if f.crashed:
				reset()
			elif _t > 25.0 or (_t > 2.0 and f.velocity.y < 0.3):
				_report()


func _begin(af: Dictionary, f: FlightModel, h: float) -> void:
	state = State.PASS
	field = af
	_t = 0.0
	_n = 0
	_lat = 0.0
	_y0 = f.position.y
	_vne = false
	result = {"field": str(af.name), "v": f.ias, "h": h, "lat": 0.0, "gain": 0.0, "g": f.load_factor, "points": 0, "landed": false}


## Punkte ohne Landung (0 bis 80)
static func points(v_kmh: float, h: float, lat: float, gain: float, over_vne: bool) -> int:
	var p := 0.0 if over_vne else 30.0 * clampf((v_kmh - 160.0) / 90.0, 0.0, 1.0)
	p += 20.0 * clampf((H_IN - h) / (H_IN - 10.0), 0.0, 1.0) * (1.0 if h > 3.0 else 0.5)
	p += 10.0 * clampf(1.0 - lat / 60.0, 0.0, 1.0)
	# Hochziehen: Anteil der Fahrt, der wieder zu Höhe wird (bis 100 km/h herunter)
	var v := v_kmh / 3.6
	var best := maxf((v * v - 27.8 * 27.8) / (2.0 * 9.81), 20.0)
	p += 20.0 * clampf(gain / (best * 0.85), 0.0, 1.0)
	return roundi(p)


func _report() -> void:
	state = State.CIRCUIT
	_t = 0.0
	result.lat = _lat / maxf(_n, 1.0)
	result.points = points(float(result.v) * 3.6, result.h, result.lat, result.gain, _vne)
	var txt := "Überflug %s: %d km/h in %d m Höhe, %d m neben der Mitte, hochgezogen +%d m (%.1f g)" % [
		result.field, roundi(float(result.v) * 3.6), roundi(result.h), roundi(result.lat), roundi(result.gain), result.g]
	if _vne:
		txt += ". Über der Höchstfahrt: keine Fahrtpunkte"
	message.emit(txt, 9.0)
	message.emit("%d von 80 Punkten. Jetzt Platzrunde und Landung für weitere 20" % result.points, 9.0)


func _wait_landing(f: FlightModel) -> void:
	if f.crashed or _t > LANDING_TIME:
		_finish()
	elif f.on_ground and f.stopped:
		var a := along(field, f.position)
		if not f.belly and absf(a.x) < float(field.length) * 0.5 + 250.0 and absf(a.y) < 160.0:
			result.landed = true
			result.points = int(result.points) + 20
		_finish()


func _finish() -> void:
	var r := result
	state = State.IDLE
	result = {}
	field = {}
	if not r.is_empty():
		scored.emit(r)
