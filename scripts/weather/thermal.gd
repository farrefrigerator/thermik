class_name Thermal
extends RefCounted
## Eine einzelne Thermiksäule mit Lebenszyklus und zugehöriger Cumuluswolke.
##
## Horizontales Profil (r = Abstand / Radius in dieser Höhe):
##   w(r) = W · ( 0,8·exp(-r²) + 0,2·exp(-(r/2,2)²) - 0,15·exp(-(r - 2,6)² / 0,5) )
## also kräftiger Kern, ein breiter Saum mit schwachem Steigen bis gut 2 R und
## dahinter ein Abwindring. Der Radius wächst mit der Höhe (oben gut doppelt so breit
## wie unten). Senkrecht: unten schwach, ab etwa 20 % der Schichthöhe voll; die
## obere Hälfte ist je Bart verschieden (top_gain), unter Wolken kommt Wolkensog dazu.
## Die Säule neigt sich mit dem Wind, die Wolke sitzt auf ihrer Spitze.

var id := 0
var source := Vector2.ZERO      ## Auslösepunkt am Boden (driftet langsam)
var ground_h := 0.0             ## Geländehöhe an der Quelle
var strength := 2.5             ## Kernsteigen auf dem Höhepunkt (m/s)
var radius := 110.0             ## Kernradius in halber Säulenhöhe (m)
var life := 900.0               ## Lebensdauer der Thermik (s)
var age := 0.0
var has_cloud := true
var cloud_extra := 240.0        ## Wolke lebt nach dem Ende der Thermik noch so lange
var cloud_size := 1.0
var top_offset := 0.0           ## Blauthermik endet unterhalb der Basis
var visual_seed := 0
var top_gain := 1.0             ## Stärke in der oberen Hälfte relativ zur Mitte (0,6 bis 1,3)
var cap_z := 1.0                ## Windscherung: Bart reißt oberhalb dieses Anteils der Schichthöhe ab
var shade := 0.0                ## Abschattung des Auslösegebiets durch andere Wolken (0..1, geglättet)
var tower_frac := 0.3           ## Anteil der möglichen Turmhöhe, den diese Wolke erreicht
var will_shower := false        ## wird zum Schauer, wenn sie reif ist
var shower_age := -1.0          ## Sekunden seit Schauerbeginn (< 0: kein Schauer)
const SHOWER_LIFE := 1500.0


## Schauerintensität 0..1 (Regen und Abwind)
func shower_intensity() -> float:
	if shower_age < 0.0:
		return 0.0
	return smoothstep(0.0, 240.0, shower_age) * (1.0 - smoothstep(SHOWER_LIFE * 0.6, SHOWER_LIFE, shower_age))


## Radius der Böenfront (m): breitet sich mit etwa 6 m/s aus
func gust_radius() -> float:
	return 600.0 + 6.0 * maxf(shower_age, 0.0)


## Sichtbarer Wolkenradius (für Schatten und Darstellung)
func cloud_radius(spread: float) -> float:
	var ce := cloud_envelope()
	return (320.0 + 650.0 * cloud_size) * 0.45 * (0.6 + 0.4 * ce) * (1.0 + 1.3 * spread) * (1.4 if shower_age >= 0.0 else 1.0)


## Radius in relativer Höhe z (0 = Boden, 1 = Basis)
func radius_at(z: float) -> float:
	return radius * (0.62 + 0.68 * clampf(z, 0.0, 1.0))


## Horizontales Profil, r in Vielfachen des Radius
static func profile(r: float) -> float:
	return 0.8 * exp(-r * r) + 0.2 * exp(-r * r / 4.84) - 0.15 * exp(-(r - 2.6) * (r - 2.6) / 0.5)


## Wird eine Wolke gebildet? Ein von Scherung abgerissener Bart erreicht die Basis nicht.
func makes_cloud() -> bool:
	return has_cloud and cap_z > 0.9


func envelope() -> float:
	if life <= 0.0:
		return 0.0
	var x := age / life
	if x <= 0.0 or x >= 1.0:
		return 0.0
	return smoothstep(0.0, 0.15, x) * (1.0 - smoothstep(0.72, 1.0, x))


## Wolkengröße 0..1: entsteht, wenn die Thermik reif ist, und zerfällt nach ihr.
func cloud_envelope() -> float:
	if not makes_cloud():
		return 0.0
	if shower_age >= 0.0:
		return 1.0 - smoothstep(SHOWER_LIFE * 0.75, SHOWER_LIFE, shower_age)
	var grow := smoothstep(0.12 * life, 0.4 * life, age)
	var decay := 1.0 - smoothstep(life, life + cloud_extra, age)
	return grow * decay


func alive() -> bool:
	if shower_age >= 0.0:
		return shower_age < SHOWER_LIFE
	return age < life + (cloud_extra if has_cloud else 0.0)


func top(weather: Weather) -> float:
	return weather.cloud_base - top_offset


## Säulenmitte in Höhe y (berücksichtigt die Neigung durch den Wind)
func center_at(y: float, weather: Weather) -> Vector2:
	var rise := maxf(strength * 0.8, 1.0)
	var lean := weather.wind_2d(y) * (maxf(y - ground_h, 0.0) / rise) * 0.35
	return source + lean.limit_length(1500.0)


## Vertikalgeschwindigkeit der Luft durch diese Thermik an pos
func lift_at(pos: Vector3, local_ground: float, weather: Weather) -> float:
	var env := envelope() * (1.0 - 0.6 * shade)
	if shower_age >= 0.0:
		env *= 1.0 - smoothstep(0.0, 300.0, shower_age)   # der Regen erstickt den Aufwind
	if env <= 0.0:
		return 0.0
	var t := top(weather)
	var depth := maxf(t - ground_h, 200.0)
	var z := (pos.y - ground_h) / depth
	var over := 80.0 / depth
	if z > 1.0 + over or z > cap_z + 0.05:
		return 0.0
	var agl := pos.y - local_ground
	var vf := smoothstep(0.0, 120.0, agl) * (1.0 - smoothstep(0.92, 1.0 + over, z))
	if cap_z < 1.0:
		vf *= 1.0 - smoothstep(cap_z - 0.12, cap_z + 0.05, z)
	if vf <= 0.0:
		return 0.0
	var rr := radius_at(z) * (1.0 + 0.35 * weather.evening)
	var c := center_at(pos.y, weather)
	var dx := pos.x - c.x
	var dz := pos.z - c.y
	var r2 := (dx * dx + dz * dz) / (rr * rr)
	if r2 > 14.0:
		return 0.0
	var r := sqrt(r2)
	# senkrecht: unten schwächer, obere Hälfte je nach Bart stärker oder schwächer
	var g := smoothstep(-0.05, 0.2, z) * lerpf(1.0, top_gain, smoothstep(0.35, 0.9, z))
	var w := strength * env * weather.day_factor() * vf * g * profile(r)
	# Wolkensog: kurz unter einer großen Wolke zieht es im Kern stärker
	if has_cloud and z > 0.8:
		w += 0.8 * cloud_envelope() * cloud_size * weather.day_factor() * smoothstep(0.8, 0.98, z) * vf * exp(-r2)
	return w


## Ungefähre "Güte" so, wie ein Pilot sie von außen einschätzen kann (Wolkenbild)
func visual_quality() -> float:
	if makes_cloud():
		return cloud_envelope() * cloud_size
	return 0.0
