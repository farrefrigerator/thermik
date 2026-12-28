class_name Polar
extends RefCounted
## Geschwindigkeitspolare, berechnet aus denselben Beiwerten wie das Flugmodell.
## Stationärer Gleitflug: CL = n·W/(q·S), Sinken = V·CD/CL·n (IAS, Meereshöhe).
## Für jede Wölbklappenstufe eine Tabelle in 1-km/h-Schritten.

const V_MIN_KMH := 50
const V_MAX_KMH := 290

var params: GliderParams
var _tables: Array[PackedFloat32Array] = []


func _init(p: GliderParams) -> void:
	params = p
	for f in p.flap_count():
		var t := PackedFloat32Array()
		t.resize(V_MAX_KMH - V_MIN_KMH + 1)
		for i in t.size():
			t[i] = sink_exact(float(V_MIN_KMH + i) / 3.6, float(f), 0.0, 1.0)
		_tables.append(t)


## Sinkgeschwindigkeit (positiv = sinken) bei IAS v (m/s). INF, wenn nicht flugfähig.
func sink_exact(v: float, flap_pos: float, brake: float, n: float) -> float:
	var q := 0.5 * Atmosphere.RHO0 * v * v
	var c_l := n * params.weight() / (q * params.wing_area)
	if c_l > params.clmax_at(flap_pos, brake) * 0.97:
		return INF
	var c_d := params.drag_for_cl(c_l, flap_pos, brake)
	return v * c_d / c_l * n


## Tabellenwert (schnell), flap = Stufenindex
func sink(v: float, flap: int) -> float:
	var k := v * 3.6 - V_MIN_KMH
	if k < 0.0 or k > V_MAX_KMH - V_MIN_KMH:
		return INF
	var t := _tables[clampi(flap, 0, _tables.size() - 1)]
	var i := int(k)
	if i >= t.size() - 1:
		return t[t.size() - 1]
	if t[i] == INF or t[i + 1] == INF:
		return INF
	return lerpf(t[i], t[i + 1], k - float(i))


## Beste Wölbklappenstufe für eine Geschwindigkeit (ohne Landestufe)
func best_flap(v: float) -> int:
	var best := params.neutral_flap
	var bs := INF
	for f in usable_flaps():
		var s := sink(v, f)
		if s < bs:
			bs = s
			best = f
	return best


func usable_flaps() -> Array[int]:
	var r: Array[int] = []
	for f in params.flap_count():
		if params.flap_names[f] != "L":
			r.append(f)
	return r


func best_sink_at(v: float) -> float:
	return sink(v, best_flap(v))


## Sollfahrt nach MacCready: maximiert V / (Sinken(V) - Netto + MC).
## Rückgabe: Vector2(IAS m/s, Klappenstufe)
func speed_to_fly(mc: float, netto: float = 0.0) -> Vector2:
	var best_v := 25.0
	var best_f := params.neutral_flap
	var best_score := -INF
	for f in usable_flaps():
		var t := _tables[f]
		for i in range(0, t.size(), 2):
			var s := t[i]
			if s == INF:
				continue
			var v := float(V_MIN_KMH + i) / 3.6
			var denom := s - netto + mc
			var score: float
			if denom <= 0.01:
				score = -v   # steigende Luft stärker als MC: so langsam wie möglich
				score += 1e6
			else:
				score = v / denom
			if score > best_score:
				best_score = score
				best_v = v
				best_f = f
	return Vector2(best_v, best_f)


func min_sink() -> Vector2:
	var bv := 0.0
	var bs := INF
	for i in range(0, V_MAX_KMH - V_MIN_KMH + 1):
		var v := float(V_MIN_KMH + i) / 3.6
		var s := best_sink_at(v)
		if s < bs:
			bs = s
			bv = v
	return Vector2(bv, bs)


## Vector2(IAS bei bester Gleitzahl, beste Gleitzahl)
func best_glide() -> Vector2:
	var bv := 0.0
	var bld := 0.0
	for i in range(0, V_MAX_KMH - V_MIN_KMH + 1):
		var v := float(V_MIN_KMH + i) / 3.6
		var s := best_sink_at(v)
		if s > 0.0 and v / s > bld:
			bld = v / s
			bv = v
	return Vector2(bv, bld)


## Mindestgeschwindigkeit (Abriss) im Geradeausflug
func stall_speed(flap: int, brake: float = 0.0) -> float:
	var clmax := params.clmax_at(float(flap), brake)
	return sqrt(2.0 * params.weight() / (Atmosphere.RHO0 * params.wing_area * clmax))
