class_name Flarm
extends RefCounted
## Kollisionswarnung nach Art von FLARM: Beide Flugzeuge werden mit ihrer aktuellen
## Geschwindigkeit, Steigrate und Kurvenrate 20 Sekunden in die Zukunft gerechnet
## (Kreisbahn statt Gerade, damit Kreisen im selben Bart keinen Fehlalarm gibt).
## Kommen sie sich dabei näher als der Schutzraum, wird gewarnt, je nach verbleibender
## Zeit in drei Stufen (wie ältere FLARM-Geräte: unter 18, 13 und 8 Sekunden).

const HORIZON := 20.0
const STEP := 0.5
const PROTECT_H := 40.0          ## m waagerecht
const PROTECT_V := 25.0          ## m senkrecht
const RANGE := 3000.0            ## m, weiter weg wird nicht gerechnet
const LEVEL_T := [18.0, 13.0, 8.0]


## Warnung für "own" gegenüber "other". Liefert {level 0..3, t (s), bearing (Grad relativ
## zur eigenen Flugrichtung, + rechts), dv (m, + = anderer höher), dist (m)}
static func threat(own: Glider, other: Glider) -> Dictionary:
	var a := own.flight
	var b := other.flight
	var rel := b.position - a.position
	var dist := rel.length()
	var out := {"level": 0, "t": INF, "bearing": _rel_bearing(a, rel), "dv": rel.y, "dist": dist}
	if dist > RANGE or a.on_ground or b.on_ground or b.crashed:
		return out
	var wa := deg_to_rad(own.turn_rate())
	var wb := deg_to_rad(other.turn_rate())
	var va := Vector2(a.velocity.x, a.velocity.z)
	var vb := Vector2(b.velocity.x, b.velocity.z)
	var pa := Vector2(a.position.x, a.position.z)
	var pb := Vector2(b.position.x, b.position.z)
	var t := 0.0
	while t <= HORIZON:
		var qa := _arc(pa, va, wa, t)
		var qb := _arc(pb, vb, wb, t)
		var dy := (b.position.y + b.velocity.y * t) - (a.position.y + a.velocity.y * t)
		if qa.distance_to(qb) < PROTECT_H and absf(dy) < PROTECT_V:
			out.t = t
			for k in range(LEVEL_T.size() - 1, -1, -1):
				if t <= LEVEL_T[k]:
					out.level = k + 1
					break
			return out
		t += STEP
	return out


## Position nach t Sekunden auf einer Kreisbahn (Kurvenrate w in rad/s)
static func _arc(p: Vector2, v: Vector2, w: float, t: float) -> Vector2:
	if absf(w) < 0.01:
		return p + v * t
	# Kurs dreht mit w (Kurs rechts herum positiv, in x/z: Drehung um -w)
	var ang := w * t
	var c := cos(ang)
	var s := sin(ang)
	# Integral der gedrehten Geschwindigkeit
	var ix := (s * v.x - (1.0 - c) * v.y) / w
	var iy := (s * v.y + (1.0 - c) * v.x) / w
	return p + Vector2(ix, iy)


static func _rel_bearing(a: FlightModel, rel: Vector3) -> float:
	var brg := rad_to_deg(atan2(rel.x, -rel.z))
	return wrapf(brg - a.heading_deg(), -180.0, 180.0)
