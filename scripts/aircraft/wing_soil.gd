class_name WingSoil
extends RefCounted
## Mücken und Nässe auf den Flügeln. Mücken sammeln sich unten in der warmen Luft, vor allem im
## Bart, wo die Thermik sie mitnimmt; Regen macht den Flügel nass und wäscht ihn zugleich etwas
## sauber, danach trocknet er im Fahrtwind. Die Wirkung steht in FlightModel.soil().

const FULL := 2.6 * 3600.0       ## s Flug in dichter Mückenluft bis zum ganz verdreckten Flügel
const WIPE_TIME := 50.0          ## s, die der Mückenputzer bis zum Randbogen und zurück braucht


## Regen 0..1 am Flugzeug
static func rain_at(field: ThermalField, pos: Vector3) -> float:
	var w := field.weather
	if field.showers.is_empty() or pos.y > w.cloud_base + 200.0:
		return 0.0
	var r := 0.0
	for th in field.showers:
		var d := th.center_at(w.cloud_base, w).distance_to(Vector2(pos.x, pos.z))
		r = maxf(r, th.shower_intensity() * clampf(1.3 - d / 1100.0, 0.0, 1.0))
	return clampf(r, 0.0, 1.0)


## Wie viele Mücken in der Luft sind (0..1): warm, tagsüber, unten; im Steigen mehr
static func insects(w: Weather, agl: float, climb: float, season := 1) -> float:
	var warm: float = smoothstep(14.0, 24.0, w.ground_temp) * [0.7, 1.0, 0.5][clampi(season, 0, 2)]
	return warm * clampf(w.day_factor() * 1.3, 0.1, 1.0) * (1.0 - smoothstep(900.0, 1900.0, agl)) * (1.0 + 0.8 * smoothstep(0.5, 2.0, climb))


static func update(f: FlightModel, field: ThermalField, dt: float, season := 1) -> void:
	if f.on_ground or f.crashed:
		return
	var rain := rain_at(field, f.position)
	if rain > 0.02:
		f.wet = move_toward(f.wet, minf(rain * 1.4, 1.0), dt / 12.0)
		f.bugs = maxf(f.bugs - dt * rain * 0.0012, 0.0)      # eine Viertelstunde Regen wäscht sauber
	else:
		f.wet = maxf(f.wet - dt / 150.0 * clampf(f.ias / 35.0, 0.5, 2.0), 0.0)
		f.bugs = minf(f.bugs + dt / FULL * insects(field.weather, f.agl, f.te_vario, season) * clampf(f.tas / 30.0, 0.5, 2.0), 1.0)
	if f.wiping > 0.0:
		f.wiping = maxf(f.wiping - dt, 0.0)
		# ein Rest bleibt an der Wurzel und außen kleben
		f.bugs = maxf(minf(f.bugs, move_toward(f.bugs, 0.08, dt / WIPE_TIME)), 0.0)


## Mückenputzer starten; liefert die Meldung für den Piloten
static func wipe(f: FlightModel) -> String:
	if not f.params.wipers:
		return "Dieses Flugzeug hat keine Mückenputzer"
	if f.on_ground:
		return "Mückenputzer nur im Flug"
	if f.wiping > 0.0:
		return "Mückenputzer läuft noch"
	if f.ias > 42.0:
		return "Zu schnell für die Mückenputzer (höchstens 150 km/h)"
	f.wiping = WIPE_TIME
	return "Mückenputzer fahren aus (knapp eine Minute, bremst etwas)"


## Verlust an bester Gleitzahl in Prozent, für die Anzeige
static func loss(f: FlightModel, polar: Polar) -> float:
	var s := f.soil()
	if s.x <= 0.0 or polar == null:
		return 0.0
	var v := polar.best_glide().x
	var cl := f.params.weight() / (0.5 * Atmosphere.RHO0 * v * v * f.params.wing_area)
	var clean := f.params.drag_for_cl(cl, polar.best_flap(v), 0.0)
	return (1.0 - clean / (clean + f.params.flap_at(f.params.flap_cd0, polar.best_flap(v)) * s.x)) * 100.0
