class_name FlightComputer
extends RefCounted
## Bordrechner des Spielers: erkennt den Kreisflug, sammelt Steigwerte für den
## Thermikassistenten und schätzt den Wind aus der Kreisdrift (wie echte Rechner:
## über einen vollen Kreis gemittelt ist die Bewegung über Grund gleich dem Wind).

var circling := false
var wind_est := Vector2.ZERO       ## Richtung "wohin" (m/s)
var wind_est_valid := false
const LAYER := 300.0               ## m je Höhenstufe des Windprofils (wie beim LX)
var wind_layers := {}              ## Stufe -> gemessener Wind (Vector2, wohin)
var samples: Array[Vector3] = []   ## (x, z, Netto) der letzten Kreise

var _circ_t := 0.0
var _sample_t := 0.0
var _turn := 0.0
var _sum := Vector2.ZERO
var _n := 0.0                      ## s, nach Zeit gewichtet (Bildrate und Zeitraffer wechseln)
var _track := NAN


func update(f: FlightModel, netto: float, dt: float) -> void:
	if absf(f.bank()) > 0.3 and not f.on_ground:
		_circ_t = minf(_circ_t + dt, 30.0)
	else:
		_circ_t = maxf(_circ_t - dt * 2.0, 0.0)
	circling = _circ_t > 6.0
	_sample_t += dt
	if _sample_t >= 0.25:
		_sample_t = 0.0
		if circling:
			samples.append(Vector3(f.position.x, f.position.z, netto))
			if samples.size() > 160:
				samples.pop_front()
		elif _circ_t <= 0.0:
			samples.clear()
	var tr := deg_to_rad(f.track_deg())
	if circling:
		if not is_nan(_track):
			_turn += absf(wrapf(tr - _track, -PI, PI))
		_track = tr
		_sum += Vector2(f.velocity.x, f.velocity.z) * dt
		_n += dt
		if _turn >= TAU:
			var est := _sum / _n
			wind_est = est if not wind_est_valid else wind_est.lerp(est, 0.5)
			wind_est_valid = true
			var k := int(floorf(f.position.y / LAYER))
			wind_layers[k] = est if not wind_layers.has(k) else (wind_layers[k] as Vector2).lerp(est, 0.5)
			_turn = 0.0
			_sum = Vector2.ZERO
			_n = 0.0
	else:
		_track = NAN
		_turn = 0.0
		_sum = Vector2.ZERO
		_n = 0.0


## Mittlerer Wind von der Höhe alt abwärts, soweit gemessen: Der Endanflug führt durch alle
## Schichten darunter, nicht nur durch die, in der man gerade gekurbelt hat
func wind_below(alt: float) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for k in wind_layers:
		if float(k) * LAYER <= alt:
			sum += wind_layers[k]
			n += 1
	return sum / float(n) if n > 0 else wind_est


func reset() -> void:
	circling = false
	wind_layers.clear()
	wind_est_valid = false
	samples.clear()
	_circ_t = 0.0
