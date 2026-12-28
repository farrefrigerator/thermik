class_name FlightTrack
extends RefCounted
## Feine Aufzeichnung eines Flugzeugs für Wiederholung und Geist: Ort, Lage, Geschwindigkeit,
## Ruder. Zwischen den Stützpunkten wird mit der Geschwindigkeit gekrümmt überblendet (Hermite),
## deshalb reichen zwei bis vier Punkte je Sekunde auch für enge Kreise.

const STRIDE := 20       ## t, Ort (3), Lage (4), Geschwindigkeit (3), Werte (8), Zustand
const MAX_SAMPLES := 90000

var data := PackedFloat32Array()
var interval := 0.25
var masses: Array = []           ## [[Zeit, Flugmasse kg]], neuer Eintrag nach je 15 kg Änderung (Wasser)
var _next := -INF


func _init(iv := 0.25) -> void:
	interval = iv


func clear() -> void:
	data.clear()
	masses.clear()
	_next = -INF


func size() -> int:
	return data.size() / STRIDE


func t0() -> float:
	return data[0] if not data.is_empty() else 0.0


func t1() -> float:
	return data[data.size() - STRIDE] if not data.is_empty() else 0.0


func add(t: float, g: Glider) -> void:
	if t < _next or size() >= MAX_SAMPLES:
		return
	_next = t + interval - 0.004
	var f := g.flight
	if masses.is_empty() or absf(float(masses[-1][1]) - f.params.mass) > 15.0:
		masses.append([t, f.params.mass])
	var q := f.basis.get_rotation_quaternion()
	data.append_array(PackedFloat32Array([t, f.position.x, f.position.y, f.position.z, q.x, q.y, q.z, q.w,
		f.velocity.x, f.velocity.y, f.velocity.z]))
	data.append_array(g.net_values())
	data.append(float(g.net_flags()))


func _find(t: float) -> int:
	var lo := 0
	var hi := size() - 1
	while hi - lo > 1:
		var m := (lo + hi) / 2
		if data[m * STRIDE] <= t:
			lo = m
		else:
			hi = m
	return lo


func _sample(i: int) -> Array:
	var o := i * STRIDE
	return [data[o], Vector3(data[o + 1], data[o + 2], data[o + 3]),
		Quaternion(data[o + 4], data[o + 5], data[o + 6], data[o + 7]).normalized(),
		Vector3(data[o + 8], data[o + 9], data[o + 10]), data.slice(o + 11, o + 19), int(data[o + 19])]


func position_at(t: float) -> Vector3:
	var i := _find(t)
	if i + 1 >= size():
		return _sample(i)[1]
	var a := _sample(i)
	var b := _sample(i + 1)
	return _hermite(a, b, clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4), 0.0, 1.0))


static func _hermite(a: Array, b: Array, f: float) -> Vector3:
	var h := float(b[0]) - float(a[0])
	var p: Vector3 = a[1]
	var q: Vector3 = b[1]
	# nach einem Sprung (Zurücksetzen, neuer Start) nicht quer durchs Land fliegen
	if h > 3.0 or p.distance_to(q) > 120.0 * maxf(h, 0.2):
		return p if f < 0.5 else q
	var f2 := f * f
	var f3 := f2 * f
	return p * (2.0 * f3 - 3.0 * f2 + 1.0) + (a[3] as Vector3) * h * (f3 - 2.0 * f2 + f) \
		+ q * (3.0 * f2 - 2.0 * f3) + (b[3] as Vector3) * h * (f3 - f2)


## Zustand zur Zeit t auf ein Darstellungsflugzeug übertragen. false: zu dieser Zeit gab es keins
func apply(t: float, g: Glider, dt: float) -> bool:
	if size() < 2 or t < t0() - 1.0 or t > t1() + 2.0:
		return false
	var i := _find(t)
	var a := _sample(i)
	var b := _sample(mini(i + 1, size() - 1))
	var f := clampf((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-4), 0.0, 1.0)
	g._apply_net_sample(a, b, f, 0.0)
	g.flight.position = _hermite(a, b, f)
	g.flight.step_visuals(int(b[5]), dt)
	if g.flight.ground_sampler.is_valid():
		g.flight.agl = g.flight.position.y - float(g.flight.ground_sampler.call(g.flight.position.x, g.flight.position.z))
	return true


## Ausschnitt mit neuer Zeitrechnung (Geist: 0 = erstes Tor bzw. Abflug)
func cut(from: float, to: float, iv: float) -> FlightTrack:
	var out := FlightTrack.new(iv)
	var last := -INF
	for i in size():
		var t := data[i * STRIDE]
		if t < from - interval or t > to + interval or t < last + iv - 0.01:
			continue
		last = t
		var o := out.data.size()
		out.data.append_array(data.slice(i * STRIDE, (i + 1) * STRIDE))
		out.data[o] = t - from
	return out


func pack() -> Dictionary:
	var raw := data.to_byte_array()
	return {"m": masses, "n": raw.size(), "iv": interval, "z": raw.compress(FileAccess.COMPRESSION_ZSTD) if raw.size() > 0 else PackedByteArray()}


static func unpack(d: Dictionary) -> FlightTrack:
	var t := FlightTrack.new(float(d.get("iv", 0.25)))
	var n := int(d.get("n", 0))
	if n > 0 and n % (STRIDE * 4) == 0 and n <= MAX_SAMPLES * STRIDE * 4:
		var raw := (d.z as PackedByteArray).decompress(n, FileAccess.COMPRESSION_ZSTD)
		if raw.size() == n:
			t.data = raw.to_float32_array()
			t.masses = d.get("m", [])
			t._next = t.t1() + t.interval
	return t
