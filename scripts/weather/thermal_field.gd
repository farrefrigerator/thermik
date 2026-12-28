class_name ThermalField
extends RefCounted
## Verwaltet alle Thermiksäulen und liefert die Luftbewegung an jedem Punkt:
## Wind + Thermik + Hangaufwind + leichte Turbulenz - großräumiges Sinken.
## Spieler und KI fragen dieselbe Funktion ab (air_velocity).

const BUCKET := 3000.0

var terrain: Terrain
var weather: Weather
var thermals: Array[Thermal] = []
var target_count := 170
## Die Karte ist 65.000 km² groß. Bärte gibt es nur in Rasterfeldern (AREA) im Umkreis von
## ACTIVE_R um die Flugzeuge; neue Felder werden gleich mit Bärten jeden Alters gefüllt.
const AREA := 10000.0
const ACTIVE_R := 48000.0
const WIDTH := 1.5                          ## Breite aller Bärte (1,0 = Stand bis 28.12.2026)
const DENSITY := 250.0 / (48.0 * 48.0)      ## Bärte je km² an einem normalen Tag
var _flights: Array[WeakRef] = []
var _areas := {}                            ## aktive Rasterfelder (Vector2i -> true)
var _area_list: Array[Vector2i] = []
var hold := false                           ## Laden eines Spielstands: Gebiete ruhen, bis alle Flugzeuge stehen
var _frozen := false                        ## nach clear(): keine automatischen Bärte (Tests)
var ridge_enabled := true
var general_sink := 0.12          ## großräumiges Sinken zwischen den Bärten (m/s)
var turbulence_amp := 0.25

var shadows: Array[Vector4] = []      ## Wolkenschatten am Boden (x, z, Radius, Dichte)
var shadow_ids := PackedInt32Array()  ## zugehörige Thermik-ID (eigene Wolke zählt nicht)
var showers: Array[Thermal] = []      ## aktive Schauer
var wave: WaveField = null            ## Leewellen (nur bei passender Lage)

## Mehrspieler: Auf den Clients würfelt das Feld keine neuen Bärte selbst, der Host
## schickt regelmäßig den vollständigen Bestand (snapshot / apply_snapshot).
var net_client := false
## nur für Vergleichstests: alte Turbulenz (Umgebungsvariable THERMIK_OLD_TURB)
static var OLD_TURB := OS.get_environment("THERMIK_OLD_TURB") != ""

var _rng := RandomNumberGenerator.new()
var _shadow_grid := {}                ## Raster (SHADOW_CELL) -> Indizes der Schattenscheiben
const SHADOW_CELL := 4000.0
var _buckets := {}
var _bucket_timer := 0.0
var _turb := FastNoiseLite.new()
var _time := 0.0
var _next_id := 1


func _init(t: Terrain, w: Weather, seed_val: int = 1) -> void:
	terrain = t
	weather = w
	_rng.seed = seed_val * 7919 + 13
	_turb.seed = seed_val
	_turb.frequency = 1.0 / 90.0
	_turb.fractal_octaves = 2
	populate()


func populate() -> void:
	thermals.clear()
	wave = WaveField.new(terrain, weather) if weather.wave_amp > 0.0 else null
	_frozen = false
	_areas.clear()
	_update_areas()
	_rebuild_buckets()


func clear() -> void:
	thermals.clear()
	_buckets.clear()
	target_count = 0
	_frozen = true


## Flugzeug anmelden: In seinem Umkreis hält das Feld die Thermik in Gang
func track(f: FlightModel) -> void:
	_flights.append(weakref(f))


func _focus() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in range(_flights.size() - 1, -1, -1):
		var f: FlightModel = _flights[i].get_ref()
		if f == null:
			_flights.remove_at(i)
		elif f.position != Vector3.ZERO:
			out.append(Vector2(f.position.x, f.position.z))
	if out.is_empty() and not terrain.airfields.is_empty():
		var h: Vector3 = terrain.home_field().pos
		out.append(Vector2(h.x, h.z))
	return out


## Aktive Rasterfelder nachführen; neue Felder füllen, verlassene räumen
func _update_areas() -> void:
	if _frozen or net_client or hold:
		return
	var now := {}
	var r := ceili(ACTIVE_R / AREA)
	for p in _focus():
		var c := Vector2i((p / AREA).floor())
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var k := c + Vector2i(dx, dz)
				var mid := (Vector2(k) + Vector2.ONE * 0.5) * AREA
				# einmal aktiv, bleibt ein Feld etwas länger aktiv (kein Flackern am Rand)
				if mid.distance_to(p) < ACTIVE_R + (AREA if _areas.has(k) else 0.0) and absf(mid.x) < Terrain.HALF and absf(mid.y) < Terrain.HALF:
					now[k] = true
	var fresh: Array[Vector2i] = []
	for k in now.keys():
		if not _areas.has(k):
			fresh.append(k)
	_areas = now
	_area_list.assign(now.keys())
	var per := DENSITY * AREA * AREA / 1.0e6 * weather.thermal_density
	target_count = int(per * _area_list.size())
	for k in fresh:
		var n := int(per) + (1 if _rng.randf() < fmod(per, 1.0) else 0)
		for i in n:
			spawn(true, Vector2.INF, 0.0, k)
	for i in range(thermals.size() - 1, -1, -1):
		var a := Vector2i((thermals[i].source / AREA).floor())
		if not now.has(a) and not (now.has(a + Vector2i(1, 0)) or now.has(a - Vector2i(1, 0)) or now.has(a + Vector2i(0, 1)) or now.has(a - Vector2i(0, 1))):
			thermals.remove_at(i)


## Fläche, auf der gerade Thermik gerechnet wird (m²)
func active_area() -> float:
	return maxf(_area_list.size(), 1.0) * AREA * AREA


func add_thermal(pos: Vector2, strength: float, radius: float) -> Thermal:
	var th := Thermal.new()
	th.id = _next_id
	_next_id += 1
	th.source = pos
	th.ground_h = terrain.height_at(pos.x, pos.y)
	th.strength = strength
	th.radius = radius
	th.life = 1200.0
	th.age = 300.0
	th.has_cloud = true
	th.cloud_size = clampf(strength / 3.0, 0.4, 1.5)
	th.visual_seed = _rng.randi()
	thermals.append(th)
	_rebuild_buckets()
	return th


func spawn(initial: bool, near: Vector2 = Vector2.INF, spread: float = 0.0, area: Vector2i = Vector2i.MAX) -> Thermal:
	var pos := Vector2.ZERO
	var best_score := -1.0
	if near == Vector2.INF:
		# Zufälliger Ort im aktiven Gebiet; schlecht auslösende Gegenden (Wasser, Wald)
		# werden seltener angenommen. Danach sucht der Bart den besten Auslöser in der
		# Umgebung. So folgt die Dichte dem Gelände, ohne dass alles ins Gebirge wandert.
		if area == Vector2i.MAX:
			area = _area_list[_rng.randi() % _area_list.size()] if not _area_list.is_empty() else Vector2i((_focus()[0] / AREA).floor())
		for tries in 6:
			near = (Vector2(area) + Vector2(_rng.randf(), _rng.randf())) * AREA
			if _rng.randf() < terrain.thermal_trigger(near.x, near.y, weather.sun_direction()) * 1.4:
				break
		spread = 2000.0
	for k in 12:
		var cand := near + Vector2(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread))
		var s := terrain.thermal_trigger(cand.x, cand.y, weather.sun_direction()) * _rng.randf_range(0.6, 1.0)
		s *= 1.0 - 0.7 * shade_at(cand)
		if weather.evening > 0.0:
			# abends lösen Wald und Wasser aus, die tagsüber kühl geblieben sind
			s = lerpf(s, 0.35 + 0.45 * terrain.forest_amount(cand.x, cand.y) + 0.35 * terrain.cover_at(cand.x, cand.y, 2) + _rng.randf() * 0.1, weather.evening * 0.8)
		if s > best_score:
			best_score = s
			pos = cand
		if k >= 3 and best_score > 0.75:
			break
	# Wolkenstraßen: Bärte reihen sich auf den Straßenachsen
	if weather.streets > 0.0 and _rng.randf() < weather.streets * 0.8:
		var n := Vector2(-weather.street_dir.y, weather.street_dir.x)
		pos -= n * weather.street_offset_at(pos)
		pos += n * _rng.randfn(0.0, 220.0)
		best_score = maxf(best_score, 0.6)
	var th := Thermal.new()
	th.id = _next_id
	_next_id += 1
	th.source = pos
	th.ground_h = terrain.height_at(pos.x, pos.y)
	var q := clampf(best_score, 0.2, 1.0)
	th.strength = weather.thermal_strength * clampf(exp(_rng.randfn(0.0, 0.32)), 0.45, 1.6) * lerpf(0.7, 1.1, q)
	# Kernradius 210 bis 390 m, mit der Schichthöhe wachsend (hohe Basis = große Bärte)
	var depth := maxf(weather.cloud_base - th.ground_h, 400.0)
	th.radius = WIDTH * _rng.randf_range(140.0, 260.0) * clampf(sqrt(th.strength / 3.0), 0.8, 1.25) * clampf(pow(depth / 1500.0, 0.35), 0.75, 1.3)
	th.life = _rng.randf_range(700.0, 1600.0)
	th.has_cloud = _rng.randf() > weather.blue_fraction and weather.cloud_cover > 0.0
	th.cloud_extra = _rng.randf_range(150.0, 420.0)
	th.cloud_size = clampf(th.strength / weather.thermal_strength * _rng.randf_range(0.75, 1.25), 0.35, 1.6)
	th.top_offset = 0.0 if th.has_cloud else _rng.randf_range(120.0, 350.0)
	# manche Bärte werden nach oben stärker, Blauthermik flaut zur Inversion hin ab
	th.top_gain = _rng.randf_range(0.85, 1.3) if th.has_cloud else _rng.randf_range(0.6, 1.0)
	th.visual_seed = _rng.randi()
	th.tower_frac = _rng.randf_range(0.25, 1.0)
	# Schauerkandidaten: kräftige Wolken mit hohem Turm an labilen Tagen
	th.will_shower = th.has_cloud and _rng.randf() < weather.shower_potential * 0.08 * th.tower_frac
	th.age = _rng.randf_range(0.0, th.life + th.cloud_extra * 0.8) if initial else 0.0
	# Spielstart mitten am labilen Nachmittag: Schauer laufen schon, in allen Stadien
	if initial and th.will_shower and weather.shower_time >= 0.0 and weather.time_of_day >= weather.shower_time and th.age > th.life * 0.5:
		th.shower_age = _rng.randf_range(0.0, Thermal.SHOWER_LIFE * 0.8)
	thermals.append(th)
	return th


## Zusätzliche Thermiken an einem Ort (z. B. vor der Startlinie)
func seed_area(center: Vector2, count: int, spread: float) -> void:
	for i in count:
		var th := spawn(false, center, spread)
		th.age = th.life * _rng.randf_range(0.25, 0.45)
		th.strength = maxf(th.strength, weather.thermal_strength * 0.9)
	_rebuild_buckets()


func update(dt: float) -> void:
	_time += dt
	var wind := drift_velocity()
	var front := weather.front_t >= 0.0
	if front:
		_front_showers(dt)
	var i := thermals.size() - 1
	var removed := false
	var showers_on := weather.shower_time >= 0.0 and weather.time_of_day >= weather.shower_time
	while i >= 0:
		var th := thermals[i]
		th.age += dt
		if front:
			var fd := weather.front_offset(th.source)
			if th.shower_age >= 0.0 and absf(fd) < 5000.0:
				# Schauer der Front ziehen mit ihr (die Uhr läuft schneller als die Physik)
				th.source += weather.front_dir * Weather.FRONT_SPEED * weather.time_scale * dt
			else:
				th.source += drift_velocity(th.source) * dt
				if fd < 0.0 and fd > -20000.0:
					th.age += dt * 3.0       # die Kaltluft räumt die alten Bärte ab
		else:
			th.source += wind * dt
		if th.shower_age >= 0.0:
			th.shower_age += dt
		elif th.will_shower and showers_on and th.age > th.life * 0.5:
			th.shower_age = 0.0
		if not th.alive():
			thermals.remove_at(i)
			removed = true
		i -= 1
	while not net_client and thermals.size() < target_count:
		spawn(false)
		removed = true
	_bucket_timer += dt
	if removed or _bucket_timer > 2.0:
		_rebuild_buckets()


# ------------------------------------------------------------------
# Mehrspieler: Bestand übertragen
# ------------------------------------------------------------------

const SNAP_FIELDS := 17

## Alle Bärte als Zahlenfeld (Double, damit IDs und visual_seed exakt bleiben)
func snapshot(of := thermals) -> PackedFloat64Array:
	var a := PackedFloat64Array()
	a.resize(of.size() * SNAP_FIELDS)
	var k := 0
	for th in of:
		for v in [th.id, th.source.x, th.source.y, th.ground_h, th.strength, th.radius, th.life, th.age,
				1.0 if th.has_cloud else 0.0, th.cloud_extra, th.cloud_size, th.top_offset, th.visual_seed,
				th.top_gain, th.tower_frac, 1.0 if th.will_shower else 0.0, th.shower_age]:
			a[k] = float(v)
			k += 1
	return a


## Bestand vom Host übernehmen: vorhandene Bärte (gleiche ID) werden nachgeführt,
## neue angelegt, fehlende entfernt. So bleiben die Wolkenbilder stabil.
func apply_snapshot(a: PackedFloat64Array) -> void:
	thermals = from_snapshot(a, thermals)
	target_count = thermals.size()
	_rebuild_buckets()


func from_snapshot(a: PackedFloat64Array, known: Array[Thermal]) -> Array[Thermal]:
	var by_id := {}
	for th in known:
		by_id[th.id] = th
	var out: Array[Thermal] = []
	var n := a.size() / SNAP_FIELDS
	for i in n:
		var o := i * SNAP_FIELDS
		var id := int(a[o])
		var th: Thermal = by_id.get(id, null)
		if th == null:
			th = Thermal.new()
			th.id = id
			th.ground_h = a[o + 3]
		th.source = Vector2(a[o + 1], a[o + 2])
		th.strength = a[o + 4]
		th.radius = a[o + 5]
		th.life = a[o + 6]
		th.age = a[o + 7]
		th.has_cloud = a[o + 8] > 0.5
		th.cloud_extra = a[o + 9]
		th.cloud_size = a[o + 10]
		th.top_offset = a[o + 11]
		th.visual_seed = int(a[o + 12])
		th.top_gain = a[o + 13]
		th.tower_frac = a[o + 14]
		th.will_shower = a[o + 15] > 0.5
		th.shower_age = a[o + 16]
		out.append(th)
	return out


func _rebuild_buckets() -> void:
	_bucket_timer = 0.0
	_update_areas()
	_buckets.clear()
	var flux := 0.0
	for th in thermals:
		# Die Säule wandert mit dem Wind übers Gelände: Fuß weich nachführen
		var gh := terrain.height_at(th.source.x, th.source.y)
		th.ground_h = lerpf(th.ground_h, gh, 0.5)
		# Windscherung: schwache Bärte reißen ab (Anteil der Schichthöhe, bis zu dem sie reichen)
		var excess := weather.shear_per_km(th.ground_h) - 1.5 * th.strength
		th.cap_z = clampf(1.0 - excess / (2.0 * th.strength), 0.45, 1.0) if excess > 0.0 else 1.0
		# Massenstrom in halber Höhe (Integral des Profils = 2,48 R²)
		var rr := th.radius_at(0.5)
		flux += th.strength * th.envelope() * 2.48 * rr * rr
		var c := th.center_at(weather.cloud_base * 0.6, weather)
		var key := Vector2i(floori(c.x / BUCKET), floori(c.y / BUCKET))
		if not _buckets.has(key):
			_buckets[key] = []
		(_buckets[key] as Array).append(th)
	_rebuild_shadows()
	# Was in den Bärten steigt, sinkt dazwischen wieder ab. Faktor 3: die vielen kleinen,
	# nicht einzeln gerechneten Blasen zwischen den großen Bärten.
	general_sink = clampf(0.08 + 3.0 * flux / active_area(), 0.08, 0.45)


## Schattenscheiben aller Wolken am Boden (mit Sonnenstand versetzt) und Abschattung der Bärte
func _rebuild_shadows() -> void:
	shadows.clear()
	shadow_ids.clear()
	showers.clear()
	var sun := weather.sun_direction()
	if sun.y > 0.05:
		var shift := Vector2(-sun.x, -sun.z) / maxf(sun.y, 0.15)
		for th in thermals:
			if th.shower_age >= 0.0 and th.shower_intensity() > 0.01:
				showers.append(th)
			var ce := th.cloud_envelope()
			if ce < 0.05:
				continue
			var c := th.center_at(weather.cloud_base, weather) + shift * (weather.cloud_base - th.ground_h)
			var dens := clampf(0.3 + 0.45 * ce * th.cloud_size + weather.spread * 0.3, 0.0, 0.9)
			if th.shower_age >= 0.0:
				dens = 0.95
			shadows.append(Vector4(c.x, c.y, th.cloud_radius(weather.spread), dens))
			shadow_ids.append(th.id)
	_shadow_grid.clear()
	for k in shadows.size():
		var s := shadows[k]
		var i0 := floori((s.x - s.z) / SHADOW_CELL)
		var i1 := floori((s.x + s.z) / SHADOW_CELL)
		var j0 := floori((s.y - s.z) / SHADOW_CELL)
		var j1 := floori((s.y + s.z) / SHADOW_CELL)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var key := Vector2i(i, j)
				if not _shadow_grid.has(key):
					_shadow_grid[key] = []
				(_shadow_grid[key] as Array).append(k)
	for th in thermals:
		th.shade = lerpf(th.shade, shade_at(th.source, th.id), 0.25)


## Abschattung eines Bodenpunkts 0..1 (exclude_id: die eigene Wolke zählt nicht)
func shade_at(p: Vector2, exclude_id: int = -1) -> float:
	var sh := 0.0
	var cellk := Vector2i(floori(p.x / SHADOW_CELL), floori(p.y / SHADOW_CELL))
	if not _shadow_grid.has(cellk):
		return 0.0
	for k in (_shadow_grid[cellk] as Array):
		var s := shadows[k]
		var dx := p.x - s.x
		var dz := p.y - s.y
		var r := s.z
		if dx * dx + dz * dz > r * r or shadow_ids[k] == exclude_id:
			continue
		sh = maxf(sh, s.w * (1.0 - smoothstep(r * 0.6, r, sqrt(dx * dx + dz * dz))))
	return sh


## Schauer: Abwind unter dem Regen, Böenfront mit Aufwind und Ausfluss am Boden.
## Liefert (Wind x, Wind z, Vertikal).
func shower_flow(pos: Vector3, local_ground: float) -> Vector3:
	var out := Vector3.ZERO
	for th in showers:
		var I := th.shower_intensity()
		var c := th.center_at(weather.cloud_base, weather)
		var d2 := Vector2(pos.x - c.x, pos.z - c.y)
		var d := d2.length()
		var rg := th.gust_radius()
		if d > rg + 1500.0:
			continue
		var agl := pos.y - local_ground
		# Regenabwind unter der Wolke, bis zum Boden
		if pos.y < weather.cloud_base + 300.0:
			out.z -= 3.5 * I * exp(-(d * d) / (1300.0 * 1300.0)) * smoothstep(0.0, 150.0, agl + 100.0)
		# Böenfront: die Kaltluft schiebt sich unter die warme und hebt sie an
		var front := (1.0 - clampf(rg / 11000.0, 0.0, 1.0))
		var low := smoothstep(30.0, 250.0, agl) * (1.0 - smoothstep(1200.0, 1900.0, agl))
		var ring := exp(-((d - rg) * (d - rg)) / (380.0 * 380.0))
		out.z += 1.8 * front * ring * low * smoothstep(0.0, 300.0, th.shower_age)
		# Ausfluss am Boden: radial nach außen, bis zur Front
		if d > 1.0 and agl < 900.0:
			var radial := d2 / d
			var sp := 7.0 * front * (clampf(d / rg, 0.0, 1.0) if d < rg else ring)
			sp *= 1.0 - smoothstep(400.0, 900.0, agl)
			out.x += radial.x * sp
			out.y += radial.y * sp
	return out


## Regenwolken entlang der Front: alle 5 km eine, solange die Front durchs aktive Gebiet zieht
var _front_timer := 0.0

func _front_showers(dt: float) -> void:
	_front_timer -= dt
	if _front_timer > 0.0 or net_client or _frozen or hold:
		return
	_front_timer = 10.0
	var along := Vector2(-weather.front_dir.y, weather.front_dir.x)
	var have := {}
	for th in thermals:
		if th.shower_age >= 0.0 and th.shower_age < Thermal.SHOWER_LIFE * 0.7 and absf(weather.front_offset(th.source)) < 5000.0:
			have[roundi(th.source.dot(along) / 5000.0)] = true
	for p in _focus():
		var off := weather.front_offset(p)
		if absf(off) > ACTIVE_R * 0.9:
			continue
		var foot := p - weather.front_dir * off
		var k0 := roundi(foot.dot(along) / 5000.0)
		for k in range(k0 - 7, k0 + 8):
			if have.has(k):
				continue
			have[k] = true
			var q := foot + along * (k * 5000.0 - foot.dot(along) + _rng.randf_range(-900.0, 900.0)) - weather.front_dir * _rng.randf_range(300.0, 1500.0)
			if absf(q.x) > Terrain.HALF or absf(q.y) > Terrain.HALF:
				continue
			var th := spawn(false, q, 1.0)
			th.source = q
			th.ground_h = terrain.height_at(q.x, q.y)
			th.has_cloud = true
			th.cloud_size = _rng.randf_range(1.1, 1.6)
			th.life = 1600.0
			th.age = 800.0
			th.tower_frac = 1.0
			th.shower_age = _rng.randf_range(120.0, 500.0)


## Kaltfront: schmales Aufwindband vor der Wolkenwand, dahinter Absinken; der Wind springt.
## Liefert (Windänderung x, Windänderung z, Vertikal).
func front_flow(pos: Vector3, local_ground: float) -> Vector3:
	var p := Vector2(pos.x, pos.z)
	var d := weather.front_offset(p)
	if d > 6000.0:
		return Vector3.ZERO
	var dw := weather.wind_at(p, pos.y) - weather.wind_2d(pos.y)
	var agl := pos.y - local_ground
	var depth := maxf(weather.cloud_base - local_ground, 400.0)
	var vert := smoothstep(20.0, 250.0, agl) * (1.0 - smoothstep(1.0, 1.3, agl / depth))
	var w := 3.2 * exp(-pow((d - 1200.0) / 800.0, 2.0)) * vert
	w -= 1.1 * smoothstep(0.0, -2000.0, d) * smoothstep(-15000.0, -5000.0, d) * smoothstep(0.0, 200.0, agl)
	# Böenwalze: unruhig unmittelbar an der Front
	w += turbulence(pos + Vector3(0.0, 401.0, 0.0)) * 6.0 * exp(-pow(d / 1500.0, 2.0))
	return Vector3(dw.x, dw.y, w)


## Thermiken und Wolken ziehen mit der Luftmasse (Wind in mittlerer Höhe)
func drift_velocity(at := Vector2.INF) -> Vector2:
	if at != Vector2.INF and weather.front_t >= 0.0:
		return weather.wind_at(at, weather.cloud_base * 0.5) * 0.9
	return weather.wind_2d(weather.cloud_base * 0.5) * 0.9


## Summe der Thermikwirkung an pos
func thermal_lift(pos: Vector3, local_ground: float) -> float:
	var kx := floori(pos.x / BUCKET)
	var kz := floori(pos.z / BUCKET)
	var w := 0.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := Vector2i(kx + dx, kz + dz)
			if not _buckets.has(key):
				continue
			for th in _buckets[key]:
				w += (th as Thermal).lift_at(pos, local_ground, weather)
	return w


## Hangaufwind: Luft, die am Hang hinaufgeführt wird (w = u · ∇h), mit der Höhe abklingend.
func ridge_lift(pos: Vector3) -> float:
	if not ridge_enabled:
		return 0.0
	var gh := terrain.height_at(pos.x, pos.z)
	var agl := maxf(pos.y - gh, 0.0)
	var wind := weather.wind_2d(pos.y)
	var ws := wind.length()
	if ws < 0.5:
		return 0.0
	# Der Aufwind steht vor dem Hang: Gefälle etwas windabwärts abtasten
	# Wie hoch der Aufwind reicht, hängt an der Hanghöhe: brauchbar bis etwa zum Zwei- bis
	# Dreifachen (FAA Glider Flying Handbook). Ein 40-m-Hügel trägt also nur dicht darüber,
	# der hohe Kamm des Teutoburger Waldes bis weit hinauf.
	var relief := terrain.relief_at(pos.x, pos.z)
	if relief < 15.0:
		return 0.0
	var reach := clampf(relief * 0.38, 15.0, 480.0)
	if agl > reach * 6.0:
		return 0.0
	var ahead := wind / ws * minf(agl * 0.6, clampf(relief * 0.5, 30.0, 400.0))
	# Die Luft folgt nicht jeder Kante: an hohen Hängen über eine größere Strecke mitteln
	var g := terrain.gradient(pos.x + ahead.x, pos.z + ahead.y, clampf(relief * 0.18, 90.0, 200.0))
	var base := wind.dot(g)
	if base < 0.0:
		base *= 0.6
	return clampf(base * exp(-agl / reach), -4.0, 6.0)


## Wolkenstraßen: Walzen in der Grenzschicht. Über der Achse schwaches durchgehendes
## Steigen, zwischen den Straßen Sinken; längs der Straße etwas wechselhaft.
func street_lift(pos: Vector3, local_ground: float) -> float:
	if weather.streets <= 0.0:
		return 0.0
	var depth := maxf(weather.cloud_base - local_ground, 300.0)
	var z := (pos.y - local_ground) / depth
	if z < 0.05 or z > 1.05:
		return 0.0
	var vert := smoothstep(0.05, 0.35, z) * (1.0 - smoothstep(0.92, 1.05, z))
	var p2 := Vector2(pos.x, pos.z)
	var d := weather.street_offset_at(p2)
	var along := p2.dot(weather.street_dir)
	var mod := 0.75 + 0.25 * _turb.get_noise_2d(along / 25.0, d / 25.0 + 500.0)
	var a := 1.5 * weather.streets * weather.thermal_strength / 3.0 * weather.day_factor()
	return a * vert * (exp(-(d * d) / (650.0 * 650.0)) * mod - 0.18)


## Konvergenzlinie: schmales Aufwindband bis zur Basis, längs etwas wechselhaft.
## Liefert (Wind x, Wind z, Vertikal); der Wind strömt beidseits auf die Linie zu.
func convergence_flow(pos: Vector3, local_ground: float) -> Vector3:
	if weather.conv_strength <= 0.0:
		return Vector3.ZERO
	var p2 := Vector2(pos.x, pos.z)
	var d := weather.conv_offset_at(p2)
	if absf(d) > 6000.0:
		return Vector3.ZERO
	var depth := maxf(weather.cloud_base - local_ground, 300.0)
	var z := (pos.y - local_ground) / depth
	var vert := smoothstep(0.02, 0.25, z) * (1.0 - smoothstep(0.95, 1.12, z))
	var along := p2.dot(weather.conv_dir)
	var mod := 0.8 + 0.3 * _turb.get_noise_2d(along / 30.0, 900.0)
	var w := weather.conv_strength * weather.day_factor() * mod * vert * exp(-(d * d) / (420.0 * 420.0))
	var n := Vector2(-weather.conv_dir.y, weather.conv_dir.x)
	if n.x < 0.0:
		n = -n
	var inflow := -signf(d) * 2.0 * exp(-absf(d) / 2500.0) * (1.0 - smoothstep(300.0, 900.0, pos.y - local_ground))
	return Vector3(n.x * inflow, n.y * inflow, w)


func turbulence(pos: Vector3) -> float:
	return _turb.get_noise_3d(pos.x, pos.y * 2.0, pos.z + _time * 3.0) * turbulence_amp * (1.0 - 0.6 * weather.evening)


## Luftbewegung (Welt) an pos: das, was Flugmodell und Variometer "spüren".
func air_velocity(pos: Vector3) -> Vector3:
	var gh := terrain.height_at(pos.x, pos.z)
	var agl := maxf(pos.y - gh, 0.0)
	var v := weather.wind_vector(pos.y)
	# Windgradient: über Feldern (Rauigkeit 0,1 m) nimmt der Wind zum Boden hin
	# logarithmisch ab; ab 100 m über Grund voller Wind
	if agl < 100.0:
		v *= clampf(log(maxf(agl, 0.5) / 0.1) / log(1000.0), 0.3, 1.0)
	var lift := thermal_lift(pos, gh)
	if weather.front_t >= 0.0:
		var ff := front_flow(pos, gh)
		var red := clampf(agl / 100.0, 0.3, 1.0)
		v.x += ff.x * red
		v.z += ff.y * red
		lift = lift * weather.front_factor(Vector2(pos.x, pos.z)) + ff.z
	var sink := general_sink * weather.day_factor() * smoothstep(50.0, 300.0, pos.y - gh)
	var ridge := ridge_lift(pos)
	# Turbulenz: im Bart und an seinem Rand kräftiger, bodennah bei Wind mechanisch
	var ws := Vector2(v.x, v.z).length()
	var mech := ws * 0.06 * (1.0 - smoothstep(20.0, 180.0, agl))
	var turb := turbulence(pos) * ((1.0 + absf(lift) * 0.4) if OLD_TURB else (1.0 + absf(lift) * 0.6 + mech * 4.0))
	if ridge < 0.0:
		# Lee: abfallende, verwirbelte Luft, böig auch waagerecht
		var k := minf(-ridge, 3.0)
		turb += turbulence(pos + Vector3(311.0, 0.0, 0.0)) * k * 1.5
		v.x += turbulence(pos + Vector3(0.0, 57.0, 733.0)) * k * 3.0
		v.z += turbulence(pos + Vector3(977.0, 23.0, 0.0)) * k * 3.0
	v.y = lift + ridge + turb - sink + street_lift(pos, gh)
	if wave != null:
		v.y += wave.w_at(pos)
		var r := wave.rotor_at(pos, pos.y - gh)
		if r > 0.01:
			# Rotor: heftige, schnell wechselnde Böen in allen Richtungen
			v.y += turbulence(pos * 2.0 + Vector3(0.0, 0.0, 1777.0)) * r * 12.0
			v.x += turbulence(pos * 2.0 + Vector3(4111.0, 0.0, 0.0)) * r * 16.0
			v.z += turbulence(pos * 2.0 + Vector3(0.0, 313.0, 0.0)) * r * 16.0
	if weather.conv_strength > 0.0:
		var cf := convergence_flow(pos, gh)
		v.x += cf.x
		v.z += cf.y
		v.y += cf.z
	if not showers.is_empty():
		var sf := shower_flow(pos, gh)
		v.x += sf.x
		v.z += sf.y
		v.y += sf.z
	return v


## Thermiken in einem Umkreis (für KI-Wolkenwahl, Vögel, Karte)
func thermals_near(p: Vector2, radius: float) -> Array[Thermal]:
	var r: Array[Thermal] = []
	var r2 := radius * radius
	for th in thermals:
		if th.source.distance_squared_to(p) < r2:
			r.append(th)
	return r


func nearest_thermal(p: Vector3) -> Thermal:
	var best: Thermal = null
	var bd := INF
	for th in thermals:
		var c := th.center_at(p.y, weather)
		var d := c.distance_squared_to(Vector2(p.x, p.z))
		if d < bd:
			bd = d
			best = th
	return best
