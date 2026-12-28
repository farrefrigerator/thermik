class_name Weather
extends RefCounted
## Wetter eines Flugtags, berechnet aus einem vereinfachten Morgen-Temp:
##   Umgebungstemperatur über der Höhe (Gradient bis zur Inversion, Sprung, darüber stabiler),
##   Tiefst- und Höchsttemperatur am Boden, Taupunkt, Wind.
## Daraus folgen zu jeder Uhrzeit:
##   Thermikobergrenze  = Höhe, in der die trockenadiabatisch aufsteigende Luft (9,8 K/km)
##                        so kalt ist wie die Umgebung (Inversion bremst, starke Thermik dringt ein)
##   Kondensationsniveau = 125 m je Kelvin Spreizung (Temperatur minus Taupunkt) über Grund
##   Basis              = Kondensationsniveau, wenn es unter der Obergrenze liegt, sonst Blauthermik
##   Aktivität          = Mächtigkeit der Konvektionsschicht und Sonnenstand
## Werte in m über Meer, °C, m/s.

const Z_REF := 80.0           ## Bezugshöhe für Bodentemperatur und Temp (Münsterland, Rheinland)
const DRY := 9.8              ## trockenadiabatischer Gradient K/km
const MOIST := 6.0            ## feuchtadiabatisch (grob) K/km, für Wolkenhöhe
const LCL_PER_K := 125.0      ## Basis-Faustformel m je K Spreizung

## Lagen: tmax/tmin Bodentemperatur (°C), td Taupunkt, lapse Gradient bis zur Inversion (K/km),
## inv Inversionshöhe, inv_dt Temperatursprung (K), above Gradient darüber, strength typisches
## Kernsteigen (m/s), cover Quellwolkenanteil, blue Anteil Bärte ohne Wolke, cirrus Schirmbewölkung.
const PRESETS := {
	"schwach": {"label": "Schwache Thermik", "tmax": 21.0, "tmin": 10.0, "td": 10.0, "lapse": 6.6, "inv": 1750.0, "inv_dt": 3.0, "above": 4.5,
		"strength": 2.1, "wind": 3.0, "from": 230.0, "cover": 0.45, "blue": 0.25, "density": 0.9, "veer": 10.0, "cirrus": 0.15},
	"normal": {"label": "Guter Thermiktag", "tmax": 25.0, "tmin": 12.0, "td": 10.4, "lapse": 7.0, "inv": 2250.0, "inv_dt": 3.0, "above": 5.0,
		"strength": 3.2, "wind": 4.5, "from": 250.0, "cover": 0.55, "blue": 0.15, "density": 1.0, "veer": 15.0, "cirrus": 0.0, "streets": 0.0},
	"stark": {"label": "Rekordtag", "tmax": 28.0, "tmin": 13.0, "td": 9.4, "lapse": 7.2, "inv": 2850.0, "inv_dt": 6.0, "above": 5.5,
		"strength": 4.5, "wind": 5.5, "from": 270.0, "cover": 0.6, "blue": 0.08, "density": 1.15, "veer": 10.0, "cirrus": 0.0, "streets": 0.3},
	"blau": {"label": "Blauthermik (keine Wolken)", "tmax": 26.0, "tmin": 12.0, "td": 3.0, "lapse": 7.2, "inv": 1700.0, "inv_dt": 4.0, "above": 4.0,
		"strength": 3.0, "wind": 4.0, "from": 60.0, "cover": 0.0, "blue": 1.0, "density": 1.0, "veer": 10.0, "cirrus": 0.0},
	"wind": {"label": "Windig, Hangaufwind", "tmax": 20.0, "tmin": 9.0, "td": 6.4, "lapse": 7.3, "inv": 2250.0, "inv_dt": 2.0, "above": 5.0,
		"strength": 2.4, "wind": 11.0, "from": 280.0, "cover": 0.5, "blue": 0.2, "density": 0.8, "veer": 25.0, "cirrus": 0.1, "streets": 0.35},
	"strassen": {"label": "Wolkenstraßen", "tmax": 23.0, "tmin": 11.0, "td": 10.0, "lapse": 7.0, "inv": 1950.0, "inv_dt": 4.0, "above": 5.0,
		"strength": 3.0, "wind": 7.5, "from": 290.0, "cover": 0.6, "blue": 0.1, "density": 1.0, "veer": 5.0, "cirrus": 0.0, "streets": 1.0},
	"labil": {"label": "Labil, Schauer und Gewitter", "tmax": 26.0, "tmin": 14.0, "td": 15.0, "lapse": 7.8, "inv": 6000.0, "inv_dt": 0.5, "above": 6.5,
		"strength": 3.4, "wind": 5.0, "from": 240.0, "cover": 0.65, "blue": 0.05, "density": 1.0, "veer": 20.0, "cirrus": 0.05, "streets": 0.0},
	"konvergenz": {"label": "Konvergenzlinie", "tmax": 24.0, "tmin": 12.0, "td": 8.5, "lapse": 6.9, "inv": 2300.0, "inv_dt": 3.0, "above": 5.0,
		"strength": 2.6, "wind": 3.0, "from": 200.0, "cover": 0.35, "blue": 0.35, "density": 0.85, "veer": 10.0, "cirrus": 0.0, "streets": 0.0,
		"conv": 2.2, "conv_dir": 20.0, "conv_speed": 1.2},
	"welle": {"label": "Föhn und Leewellen", "tmax": 17.0, "tmin": 8.0, "td": 2.0, "lapse": 5.5, "inv": 1500.0, "inv_dt": 4.0, "above": 4.5,
		"strength": 1.8, "wind": 14.0, "from": 225.0, "cover": 0.15, "blue": 0.7, "density": 0.7, "veer": 5.0, "cirrus": 0.0, "streets": 0.0,
		"wave": 3.5},
	"front": {"label": "Kaltfront zieht durch", "tmax": 24.0, "tmin": 13.0, "td": 11.5, "lapse": 7.2, "inv": 2500.0, "inv_dt": 2.0, "above": 6.0,
		"strength": 3.0, "wind": 7.0, "from": 235.0, "cover": 0.55, "blue": 0.15, "density": 1.0, "veer": 15.0, "cirrus": 0.05, "streets": 0.2,
		"front": 15.5},
}

var preset := "normal"
var wind_from_deg := 250.0          ## Richtung, aus der der Wind kommt
var wind_speed := 4.5               ## m/s in etwa 1500 m
var wind_veer := 15.0               ## Winddrehung vom Boden bis 2000 m (Grad, + = rechtsdrehend)
var strength_ref := 3.2             ## typisches Kernsteigen der Lage
var thermal_strength := 3.2         ## typisches Kernsteigen dieses Tages (Nachmittag)
var cloud_cover := 0.55             ## Quellwolkenanteil der Lage
var cover_ref := 0.55
var blue_ref := 0.15
var blue_fraction := 0.15           ## Anteil Thermiken ohne Wolke (aktuell)
var thermal_density := 1.0
var cirrus := 0.0                   ## hohe Schirmbewölkung 0..1 jetzt (dämpft die Einstrahlung)
var cirrus_ref := 0.0               ## Grundwert der Lage
# Tagesverlauf (vary würfelt ihn aus). Alles reine Funktionen der Uhrzeit: Spielstand und
# Mehrspieler müssen nur die Uhrzeit übertragen.
var course := false                 ## Schirmbewölkung und Front dürfen vorkommen (Einstellung)
var shield_t := -1.0                ## Uhrzeit, ab der hohe Bewölkung aufzieht (< 0: keine)
var shield_len := 2.0               ## Stunden bis zur vollen Dichte
var shield_max := 0.0
var front_t := -1.0                 ## Uhrzeit, zu der die Kaltfront Borken überquert (< 0: keine)
var front_dir := Vector2(0.80, 0.60) ## Zugrichtung (nach Südosten)
var evening := 0.0                  ## Abendthermik 0..1: ruhig, breit, schwach, auch über Wald und Wasser
const FRONT_SPEED := 8.0            ## m/s
const FRONT_REF := Vector2(-58564.0, -47400.0)   ## Borken-Hoxfeld
const FRONT_TURN := 55.0            ## Grad Winddrehung hinter der Front (rechts herum)
var streets_ref := 0.0              ## Neigung der Lage zu Wolkenstraßen 0..1
var streets := 0.0                  ## Ausprägung heute (aus Lage, Wind und Drehung)
var street_dir := Vector2.UP        ## Richtung der Straßen (mit dem Wind, Einheitsvektor)
var street_spacing := 4500.0        ## Abstand der Straßen (m), etwa 3 x Schichthöhe
var street_offset := 0.0
var wave_amp := 0.0                 ## Leewellen: größtes Wellensteigen (m/s), 0 = keine
var conv_strength := 0.0            ## Konvergenzlinie: Aufwind auf der Linie (m/s), 0 = keine
var conv_dir := Vector2.UP          ## Richtung der Linie (Einheitsvektor)
var conv_speed := 1.2               ## Wanderung quer zur Linie (m/s)
const CONV_T0 := 11.0               ## um diese Uhrzeit liegt die Linie 12 km westlich der Mitte
var time_scale := 2.0               ## Spielzeit läuft so viel schneller als die Echtzeit
var day_cycle := true

# Temp
var t_max := 25.0
var t_min := 12.0
var dewpoint := 11.8
var lapse := 7.0
var inversion := 2250.0
var inv_dt := 3.0
var lapse_above := 5.0

# Abgeleitet (aktueller Zeitpunkt)
var cloud_base := 1950.0            ## Basis bzw. bei Blauthermik Obergrenze der Thermik (m)
var thermal_top := 1950.0           ## Obergrenze der Konvektion (m)
var lcl := 1950.0                   ## Kondensationsniveau (m)
var blue_day := false               ## Kondensationsniveau über der Obergrenze: keine Quellwolken
var ground_temp := 25.0
var cloud_top := 2000.0             ## Oberkante der Quellwolken (feuchtadiabatisch, m)
var spread := 0.0                   ## Ausbreitung der Quellwolken 0..1 (Überentwicklung)
var overdev_time := -1.0            ## Uhrzeit der Überentwicklung (< 0: keine)
var shower_time := -1.0             ## erste Schauer (< 0: keine)
var shower_potential := 0.0         ## 0..1, wie viele Wolken zu Schauern werden
var _deep_start := -1.0             ## ab wann Quellwolken hochreichen könnten
var tower := 0.0                    ## aktuelle Turmhöhe der Quellwolken über der Basis (m)
var _activity := 1.0

var time_of_day := 12.0:            ## Stunden
	set(v):
		time_of_day = v
		_refresh()


func apply_preset(name: String) -> void:
	if not PRESETS.has(name):
		name = "normal"
	preset = name
	var d: Dictionary = PRESETS[name]
	strength_ref = d.strength
	wind_speed = d.wind
	wind_from_deg = d.from
	cover_ref = d.cover
	blue_ref = d.blue
	thermal_density = d.density
	wind_veer = d.get("veer", 15.0)
	cirrus_ref = d.get("cirrus", 0.0)
	shield_t = -1.0
	shield_max = 0.0
	front_t = d.get("front", -1.0)
	streets_ref = d.get("streets", 0.0)
	conv_strength = d.get("conv", 0.0)
	wave_amp = d.get("wave", 0.0)
	var cd := deg_to_rad(float(d.get("conv_dir", 20.0)))
	conv_dir = Vector2(sin(cd), -cos(cd))
	conv_speed = d.get("conv_speed", 1.2)
	t_max = d.tmax
	t_min = d.tmin
	dewpoint = d.td
	lapse = d.lapse
	inversion = d.inv
	inv_dt = d.inv_dt
	lapse_above = d.above
	_day_constants()
	_refresh()


## Jeder Flugtag ist etwas anders: Werte um die Lage herum würfeln (seed > 0).
func vary(seed_val: int) -> void:
	if seed_val <= 0:
		return
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	t_max += r.randf_range(-1.5, 1.5)
	dewpoint += r.randf_range(-1.2, 1.2)
	inversion += r.randf_range(-150.0, 150.0)
	wind_speed *= r.randf_range(0.8, 1.2)
	wind_from_deg = fposmod(wind_from_deg + r.randf_range(-15.0, 15.0), 360.0)
	strength_ref *= r.randf_range(0.9, 1.1)
	thermal_density *= r.randf_range(0.9, 1.1)
	if course:
		_vary_course(r)
	_day_constants()
	_refresh()


## Tagesverlauf würfeln: Auf jeden dritten bis vierten ruhigen Tag zieht nachmittags hohe
## Bewölkung auf, labile Tage beendet manchmal eine Kaltfront.
func _vary_course(r: RandomNumberGenerator) -> void:
	var a := r.randf()
	var t := r.randf_range(13.0, 16.5)
	var dense := r.randf_range(0.45, 0.9)
	var b := r.randf()
	if front_t >= 0.0:
		front_t += r.randf_range(-1.0, 1.0)
	elif preset == "labil" and b < 0.3:
		front_t = r.randf_range(15.5, 17.5)
	elif preset in ["schwach", "normal", "stark", "blau", "strassen"] and a < 0.3:
		shield_t = t
		shield_len = r.randf_range(1.5, 3.0)
		shield_max = dense


## Hohe Bewölkung zur Uhrzeit t
func cirrus_at(t: float) -> float:
	var c := cirrus_ref
	if shield_t >= 0.0:
		c = maxf(c, shield_max * smoothstep(shield_t, shield_t + shield_len, t))
	if front_t >= 0.0:
		# der Schirm der Front zieht Stunden vorher auf und verschwindet mit ihr
		c = maxf(c, 0.55 * smoothstep(front_t - 3.0, front_t - 0.5, t) * (1.0 - smoothstep(front_t + 1.0, front_t + 2.5, t)))
	return c


## Abstand eines Orts zur Front (m): + = sie kommt noch, - = sie ist durch
func front_offset(p: Vector2) -> float:
	if front_t < 0.0:
		return INF
	return (p - FRONT_REF).dot(front_dir) - FRONT_SPEED * (time_of_day - front_t) * 3600.0


## Wie viel Thermik lässt die Front an diesem Ort übrig? Davor stört der Schirm, direkt
## dahinter ist Ruhe, weit dahinter setzt in der frischen Kaltluft wieder gute Thermik ein.
func front_factor(p: Vector2) -> float:
	if front_t < 0.0:
		return 1.0
	var d := front_offset(p)
	if d > 0.0:
		return lerpf(0.55, 1.0, smoothstep(3000.0, 15000.0, d))
	return lerpf(0.55, 0.08, smoothstep(0.0, -1500.0, d)) if d > -1500.0 else lerpf(0.08, 0.9, smoothstep(-18000.0, -50000.0, d))


## Finsternis unter der Frontbewölkung 0..1 (Himmel, Licht)
func front_gloom(p: Vector2) -> float:
	if front_t < 0.0:
		return 0.0
	var d := front_offset(p)
	return smoothstep(22000.0, 4000.0, d) * smoothstep(-16000.0, -5000.0, d)


## Wind an einem Ort: hinter der Front dreht er nach rechts und frischt auf
func wind_at(p: Vector2, alt: float) -> Vector2:
	var w := wind_2d(alt)
	if front_t < 0.0:
		return w
	var k := smoothstep(1500.0, -1500.0, front_offset(p))
	return w if k <= 0.0 else w.lerp(w.rotated(deg_to_rad(FRONT_TURN)) * 1.3, k)


func update(dt: float) -> void:
	if day_cycle:
		time_of_day += dt * time_scale / 3600.0
	else:
		_refresh()


# ------------------------------------------------------------------
# Temp und Konvektion
# ------------------------------------------------------------------

## Umgebungstemperatur (Morgen-Temp, über den Tag fest) in Höhe z
func env_temp(z: float) -> float:
	var t0 := t_min + 6.0       # über der nächtlichen Bodeninversion
	if z <= inversion:
		return t0 - lapse * (z - Z_REF) / 1000.0
	var t_inv := t0 - lapse * (inversion - Z_REF) / 1000.0 + inv_dt
	var top_inv := inversion + 150.0
	if z <= top_inv:
		return lerpf(t_inv - inv_dt, t_inv, (z - inversion) / 150.0)
	return t_inv - lapse_above * (z - top_inv) / 1000.0


## Bodentemperatur im Tagesgang (Minimum bei Sonnenaufgang 6 Uhr, Maximum 15 Uhr)
func ground_temp_at(t: float) -> float:
	var x := clampf((t - 6.0) / 18.0, 0.0, 1.0)
	var heat := sin(PI * x)
	return t_min + (t_max - t_min) * heat


## Obergrenze der trockenen Konvektion bei Bodentemperatur tg (1 K Überhitzung der Blasen)
func convective_top(tg: float) -> float:
	var tp := tg + 1.0
	var t0 := t_min + 6.0
	var dz := (tp - t0) / ((DRY - lapse) / 1000.0)
	if dz <= 0.0:
		return Z_REF
	var z := Z_REF + dz
	if z <= inversion:
		return z
	# an der Inversion: Blase dringt nur ein, wenn sie wärmer ist als die Luft darüber
	var parcel_inv := tp - DRY * (inversion - Z_REF) / 1000.0
	var excess := parcel_inv - env_temp(inversion + 150.0)
	if excess <= 0.0:
		# etwas Überschießen (Impuls), höchstens 80 m
		return inversion + clampf((parcel_inv - env_temp(inversion)) * 40.0, 0.0, 80.0)
	return inversion + 150.0 + excess / ((DRY - lapse_above) / 1000.0)


## Kondensationsniveau (m über Meer) bei Bodentemperatur tg
func lcl_at(tg: float) -> float:
	return Z_REF + LCL_PER_K * maxf(tg - dewpoint, 0.0)


## Zustand zu einer Uhrzeit (für Briefing und Vorhersage)
func state_at(t: float) -> Dictionary:
	var tg := ground_temp_at(t)
	var top := convective_top(tg)
	var l := lcl_at(tg)
	var blue := l >= top - 50.0 or cover_ref <= 0.0
	var base := top if blue else l
	var depth := base - Z_REF
	var heat := _insolation(t)
	var act := smoothstep(400.0, 1300.0, depth) * heat
	# Abendthermik: Wald, Orte und Seen geben die Wärme des Tages ab, ruhig und breit
	act = maxf(act, 0.40 * evening_at(t) * smoothstep(600.0, 1400.0, depth) * (1.0 - 0.5 * cirrus_at(t)))
	# Überentwicklung: ausgebreitete Quellwolken beschatten das Land
	var sp := spread_at(t)
	act *= 1.0 - 0.3 * sp
	# Wolkenhöhe: von der Basis feuchtadiabatisch bis die Umgebung wärmer ist (Inversion deckelt)
	var ctop := base
	if not blue:
		var tb := tg + 1.0 - DRY * (base - Z_REF) / 1000.0
		var z := base
		while z < 9000.0:
			z += 100.0
			var tp := tb - MOIST * (z - base) / 1000.0
			if tp < env_temp(z):
				break
		ctop = z
	return {"t": t, "ground_temp": tg, "top": top, "lcl": l, "base": base, "blue": blue,
		"depth": depth, "activity": act, "cloud_top": ctop, "spread": sp}


func evening_at(t: float) -> float:
	return smoothstep(16.8, 18.4, t) * (1.0 - smoothstep(19.3, 20.3, t))


## Wolkenhöhe allein (ohne Ausbreitung, für die Überentwicklungszeit)
func _cloud_depth_at(t: float) -> float:
	var tg := ground_temp_at(t)
	var top := convective_top(tg)
	var l := lcl_at(tg)
	if l >= top - 50.0 or cover_ref <= 0.0:
		return 0.0
	var tb := tg + 1.0 - DRY * (l - Z_REF) / 1000.0
	var z := l
	while z < 9000.0:
		z += 100.0
		if tb - MOIST * (z - l) / 1000.0 < env_temp(z):
			break
	return z - l


## Ausbreitung der Quellwolken (0..1) zur Uhrzeit t
func spread_at(t: float) -> float:
	if overdev_time < 0.0:
		return 0.0
	return smoothstep(overdev_time, overdev_time + 2.5, t) * (1.0 - smoothstep(19.0, 21.0, t)) * 0.65


## Sonneneinstrahlung 0..1 aus dem Sonnenstand, Schirmbewölkung dämpft
func _insolation(t: float) -> float:
	var x := (t - 6.0) / 14.0 * PI
	var elev := sin(x) * deg_to_rad(58.0)
	if elev <= 0.0:
		return 0.0
	return clampf(sin(elev) / sin(deg_to_rad(58.0)), 0.0, 1.0) * (1.0 - 0.68 * cirrus_at(t))


## Tageskennwerte am Nachmittag (15 Uhr): Stärke skaliert mit der Schichtdicke (w* ~ zi^1/3)
func _day_constants() -> void:
	var s := state_at(15.0)
	thermal_strength = strength_ref * clampf(pow(maxf(s.depth, 200.0) / 1600.0, 1.0 / 3.0), 0.6, 1.3)
	# Überentwicklung: erste Uhrzeit, zu der die Quellwolken über 2500 m mächtig werden
	overdev_time = -1.0
	shower_time = -1.0
	shower_potential = 0.0
	# Türme brauchen Stunden Heizung, bis sie hochwachsen: frühestens gut zwei Stunden
	# nach den ersten mächtigen Wolken, nicht vor Mittag.
	_deep_start = -1.0
	var tt := 9.0
	while tt <= 18.0:
		var cd := _cloud_depth_at(tt)
		if cd > 2500.0 and _deep_start < 0.0:
			_deep_start = tt
		shower_potential = maxf(shower_potential, clampf((cd - 3000.0) / 3000.0, 0.0, 1.0))
		tt += 0.25
	if _deep_start >= 0.0:
		overdev_time = maxf(_deep_start + 2.5, 12.5)
		if shower_potential > 0.2:
			shower_time = overdev_time + 1.0
	# Wolkenstraßen: Wind 5 bis 12 m/s, kaum Drehung mit der Höhe, Deckel durch Inversion.
	# Ausrichtung mit dem Wind in der Schichtmitte, Abstand etwa dreimal die Schichthöhe.
	var wind_ok := smoothstep(4.0, 6.0, wind_speed) * (1.0 - smoothstep(11.0, 15.0, wind_speed))
	var veer_ok := 1.0 - smoothstep(15.0, 35.0, absf(wind_veer))
	streets = clampf(streets_ref * wind_ok * veer_ok, 0.0, 1.0)
	var mid: float = Z_REF + float(s.depth) * 0.5
	street_dir = wind_2d(mid).normalized()
	street_spacing = clampf(3.0 * float(s.depth), 2500.0, 8000.0)
	street_offset = fposmod(float(hash(preset)) * 0.37, street_spacing)


func _refresh() -> void:
	var s := state_at(time_of_day)
	ground_temp = s.ground_temp
	thermal_top = s.top
	lcl = s.lcl
	blue_day = s.blue
	cloud_base = s.base
	_activity = s.activity
	cirrus = cirrus_at(time_of_day)
	evening = evening_at(time_of_day)
	cloud_top = s.cloud_top
	spread = s.spread
	# Turmhöhe wächst bis zur Überentwicklung auf die volle Mächtigkeit, sonst flache Cumuli
	var flat := minf(cloud_top - cloud_base, 600.0)
	if overdev_time >= 0.0:
		var g := smoothstep(_deep_start, overdev_time + 1.0, time_of_day)
		tower = lerpf(flat, cloud_top - cloud_base, g)
	else:
		tower = maxf(flat, 0.0)
	# knapp unter der Obergrenze kondensiert es nur in den stärksten Blasen
	var margin := clampf((thermal_top - lcl) / 400.0, 0.0, 1.0)
	cloud_cover = 0.0 if blue_day else cover_ref * lerpf(0.4, 1.0, margin)
	blue_fraction = 1.0 if blue_day else lerpf(0.7, blue_ref, margin)


## Thermische Aktivität 0..1 (Mächtigkeit der Konvektion und Sonnenstand)
func day_factor() -> float:
	return _activity


# ------------------------------------------------------------------
# Wind
# ------------------------------------------------------------------

## Horizontaler Wind (Welt, Richtung "wohin") in der Höhe alt.
## Nimmt mit der Höhe zu und dreht (Reibung am Boden lenkt ihn ab).
func wind_vector(alt: float) -> Vector3:
	var veer := wind_veer * (clampf(alt / 2000.0, 0.0, 1.5) - 0.5)
	var to := deg_to_rad(wind_from_deg + 180.0 + veer)
	var f := 0.75 + 0.25 * clampf((alt - 300.0) / 1200.0, 0.0, 1.4)
	return Vector3(sin(to), 0.0, -cos(to)) * wind_speed * f


## Windscherung zwischen 300 m über Grund und der Basis (m/s je 1000 m)
func shear_per_km(ground: float) -> float:
	var lo := ground + 300.0
	var hi := maxf(cloud_base, lo + 300.0)
	return (wind_2d(hi) - wind_2d(lo)).length() / ((hi - lo) / 1000.0)


func wind_2d(alt: float) -> Vector2:
	var w := wind_vector(alt)
	return Vector2(w.x, w.z)


## Windrichtung (woher, Grad) in der Höhe alt
func wind_from_at(alt: float) -> float:
	return fposmod(wind_from_deg + wind_veer * (clampf(alt / 2000.0, 0.0, 1.5) - 0.5), 360.0)


## Sonnenrichtung (zeigt zur Sonne) für das Licht
func sun_direction() -> Vector3:
	var t := (time_of_day - 6.0) / 14.0 * PI   # Aufgang 6 Uhr, Untergang 20 Uhr
	var elev := sin(t) * deg_to_rad(58.0)
	var az := deg_to_rad(90.0 + (time_of_day - 6.0) / 14.0 * 180.0)  # Ost -> Süd -> West
	var horiz := Vector3(sin(az), 0.0, -cos(az))
	return (horiz * cos(elev) + Vector3.UP * sin(elev)).normalized()


func time_string() -> String:
	return clock(time_of_day)


static func clock(t: float) -> String:
	var h := int(t) % 24
	var m := int(fposmod(t, 1.0) * 60.0)
	return "%02d:%02d" % [h, m]


## Zusätzliche Briefing-Hinweise der Lage (Wolkenstraßen, Überentwicklung, Welle, Konvergenz)
func briefing_notes() -> Array[String]:
	var out: Array[String] = []
	if front_t >= 0.0:
		out.append("Kaltfront: überquert Borken gegen %s Uhr und zieht mit rund %d km/h nach Südosten. Davor zieht hohe Bewölkung auf. An der Front eine dunkle Wolkenwand mit Regen, davor ein schmales Band mit kräftigem Steigen. Dahinter dreht der Wind um %d Grad nach rechts und frischt auf, die Thermik fällt für gut 20 km aus und kommt in der klaren Kaltluft wieder." % [clock(front_t), roundi(FRONT_SPEED * 3.6), roundi(FRONT_TURN)])
	if shield_t >= 0.0:
		out.append("Hohe Bewölkung zieht ab etwa %s Uhr auf und deckt bis %s Uhr rund %d %% des Himmels ab: Die Thermik wird deutlich schwächer. Früh starten und große Aufgaben vorher fliegen." % [clock(shield_t), clock(shield_t + shield_len), roundi(shield_max * 100.0)])
	if wave_amp > 0.0:
		out.append("Leewellen: Kräftiger Wind quer zur Bergkette in stabiler Luft. Hinter den Bergen stehen Wellen mit bis zu %.0f m/s Steigen bis weit über 5000 m, markiert von Linsenwolken (Lenticularis). Darunter, etwa bis Kammhöhe, liegt der Rotor: heftige Böen, nur mit Fahrtreserve durchfliegen. In der Welle gegen den Wind vorhalten und im Steigband bleiben; im Lee der Berge fällt die Luft stark." % wave_amp)
	if conv_strength > 0.0:
		var hd := fposmod(rad_to_deg(atan2(conv_dir.x, -conv_dir.y)), 180.0)
		out.append("Konvergenzlinie: Zwei Luftmassen strömen zusammen; entlang einer Linie (%03d°/%03d°) schmales, kräftiges Steigen mit einer Wolkenreihe in sonst wolkenarmer Luft. Sie wandert mit etwa %.0f km/h nach Osten; abseits ist die Thermik mäßig." % [roundi(hd), roundi(hd + 180.0), conv_speed * 3.6])
	if overdev_time >= 0.0:
		out.append("Überentwicklung ab etwa %s Uhr: Quellwolken wachsen in die Höhe und breiten sich aus; im Schatten stirbt die Thermik." % clock(overdev_time))
	if shower_time >= 0.0:
		out.append("Schauer und Gewitter ab etwa %s Uhr: unter dem Regen kräftiger Abwind, davor eine Böenfront mit Aufwind und drehendem Wind. Abstand halten, nicht unter Schauern landen." % clock(shower_time))
	if streets > 0.25:
		var hdg := fposmod(rad_to_deg(atan2(street_dir.x, -street_dir.y)), 180.0)
		out.append("Wolkenstraßen %s: ausgerichtet etwa %03d°/%03d° (mit dem Wind), Abstand etwa %.1f km. Unter den Straßen geradeaus im Steigen, dazwischen sinkt es." % ["sehr wahrscheinlich" if streets > 0.6 else "möglich", roundi(hdg), roundi(hdg + 180.0), street_spacing / 1000.0])
	return out


## Abstand zur Konvergenzlinie (m, + = östlich bzw. in Wanderrichtung)
func conv_offset_at(p: Vector2) -> float:
	var n := Vector2(-conv_dir.y, conv_dir.x)
	if n.x < 0.0:
		n = -n   # Wanderung nach Osten
	var moved := conv_speed * (time_of_day - CONV_T0) * 3600.0
	return p.dot(n) + 12000.0 - moved


## Abstand zur nächsten Straßenachse (m, mit Vorzeichen) und Bezugsposition darauf
func street_offset_at(p: Vector2) -> float:
	var n := Vector2(-street_dir.y, street_dir.x)
	var d := p.dot(n) - street_offset
	return d - roundf(d / street_spacing) * street_spacing


func label() -> String:
	return PRESETS[preset].label if PRESETS.has(preset) else preset
