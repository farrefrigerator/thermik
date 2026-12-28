class_name FlightRecorder
extends RefCounted
## Zeichnet die Flugspur auf (alle 2 s) und speichert sie als IGC-ähnliche Textdatei.

const INTERVAL := 2.0

var points: Array[Vector4] = []     ## (x, Höhe, z, Zeit)
var distance := 0.0                 ## geflogene Strecke über Grund
var max_dist_from_start := 0.0
var climbs: Array[Vector4] = []     ## erkannte Bärte: (x, z, mittleres Steigen, Zeit)
var circ_flags := PackedByteArray()  ## je Punkt: 1 = kreist
var motor_flags := PackedByteArray() ## je Punkt: 1 = Motor läuft (zählt für keine Wertung)
var motor_dist := 0.0               ## davon mit Motor geflogen (m)
var circ_time := 0.0                ## Zeit im Kreisflug (s)
var circ_gain := 0.0                ## Höhengewinn im Kreisflug (m, netto)
var cruise_time := 0.0
var cruise_dist := 0.0              ## Strecke im Geradeausflug (m)
var cruise_loss := 0.0              ## Höhenverlust im Geradeausflug (m, netto)
var max_alt := 0.0
var _t := 0.0
var _acc := 0.0
var _start := Vector3.ZERO
var _last := Vector3.INF
var _circ_h0 := NAN
var _circ_t0 := 0.0
var _circ_pos := Vector2.ZERO
var _circ_n := 0


func reset(start: Vector3) -> void:
	points.clear()
	climbs.clear()
	circ_flags.clear()
	motor_flags.clear()
	motor_dist = 0.0
	circ_time = 0.0
	circ_gain = 0.0
	cruise_time = 0.0
	cruise_dist = 0.0
	cruise_loss = 0.0
	max_alt = 0.0
	distance = 0.0
	max_dist_from_start = 0.0
	_t = 0.0
	_acc = 0.0
	_start = start
	_last = Vector3.INF
	_circ_h0 = NAN


func update(dt: float, m: FlightModel, circling: bool) -> void:
	_t += dt
	_acc += dt
	if _acc < INTERVAL:
		return
	_acc = 0.0
	var p := m.position
	points.append(Vector4(p.x, p.y, p.z, _t))
	circ_flags.append(1 if circling else 0)
	var powered := m.motor_running()
	motor_flags.append(1 if powered else 0)
	if points.size() > 20000:
		points.remove_at(0)
		circ_flags.remove_at(0)
		motor_flags.remove_at(0)
	max_alt = maxf(max_alt, p.y)
	if _last != Vector3.INF and not m.on_ground:
		var dxy := Vector2(p.x - _last.x, p.z - _last.z).length()
		distance += dxy
		if powered:
			motor_dist += dxy
		elif circling:
			circ_time += INTERVAL
			circ_gain += p.y - _last.y
		else:
			cruise_time += INTERVAL
			cruise_dist += dxy
			cruise_loss += _last.y - p.y
	_last = p
	if powered:
		_start = p           # nach dem Motorlauf beginnt ein neuer Segelflug
		circling = false
	max_dist_from_start = maxf(max_dist_from_start, Vector2(p.x - _start.x, p.z - _start.z).length())
	# Bärte erkennen: Kreisphasen mit Höhengewinn
	if circling:
		if is_nan(_circ_h0):
			_circ_h0 = p.y
			_circ_t0 = _t
			_circ_pos = Vector2.ZERO
			_circ_n = 0
		_circ_pos += Vector2(p.x, p.z)
		_circ_n += 1
	elif not is_nan(_circ_h0):
		var dur := _t - _circ_t0
		if dur > 40.0:
			var climb := (p.y - _circ_h0) / dur
			if climb > 0.3:
				var c := _circ_pos / maxf(_circ_n, 1)
				climbs.append(Vector4(c.x, c.y, climb, _t))
		_circ_h0 = NAN


## Spur in Abschnitte ohne Motorlauf zerlegt. Gewertet wird nur, was gesegelt ist.
func soaring_parts() -> Array:
	var out: Array = []
	var cur: Array = []
	for i in points.size():
		if i < motor_flags.size() and motor_flags[i] == 1:
			if cur.size() > 1:
				out.append(cur)
			cur = []
		else:
			cur.append(points[i])
	if cur.size() > 1:
		out.append(cur)
	return out


## Freie Wertung des besten Abschnitts ohne Motor
func free_score() -> Dictionary:
	var best := FreeScore.compute([])
	for part in soaring_parts():
		var s := FreeScore.compute(part)
		if float(s.points) > float(best.points):
			best = s
	return best


## Kennzahlen für die Flugauswertung
func stats() -> Dictionary:
	var air := circ_time + cruise_time
	return {
		"time": _t,
		"distance": distance,
		"circ_frac": circ_time / maxf(air, 1.0),
		"avg_climb": circ_gain / circ_time if circ_time > 30.0 else 0.0,
		"cruise_ld": cruise_dist / cruise_loss if cruise_loss > 50.0 else 0.0,
		"cruise_speed": cruise_dist / cruise_time if cruise_time > 30.0 else 0.0,
		"thermals": climbs.size(),
		"max_alt": max_alt,
	}


func save(path: String, pilot: String, glider: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_line("AXXXTHERMIK")
	f.store_line("HFPLTPILOT:%s" % pilot)
	f.store_line("HFGTYGLIDERTYPE:%s" % glider)
	f.store_line("LTHERMIK Koordinaten: x (Ost, m), z (Süd, m), Höhe (m), Zeit (s)")
	for pt in points:
		f.store_line("B;%.0f;%.0f;%.0f;%.1f" % [pt.x, pt.z, pt.y, pt.w])
	f.close()
