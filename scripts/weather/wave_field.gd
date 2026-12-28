class_name WaveField
extends RefCounted
## Leewellen hinter Bergen bei stabiler Schichtung und kräftigem Wind quer zum Kamm.
##
## Lineare Theorie gefangener Leewellen: Jedes Geländegefälle h'(x) in Windrichtung
## lenkt die Strömung aus; stromab schwingt sie mit der Wellenlänge λ = 2π·U/N weiter
## und klingt langsam ab:
##   w(x) ∝ U·k · Σ_s h'(x − s·u) · sin(k·s) · exp(−s/L) · Δs     (s = Abstand stromauf)
## Das Ergebnis wird auf das Steigen der Lage normiert (Messwerte: einige m/s).
## Senkrecht: unter etwa Kammhöhe fast nichts (dort Rotor), darüber volle Welle bis in
## große Höhen. Einmal je Flugtag auf einem 1000-m-Gitter vorberechnet.

const CELL := 1000.0
const REACH := 24000.0           ## so weit stromauf zählt das Gelände

var amp := 3.5                   ## größtes Wellensteigen (m/s)
var wavelength := 8000.0
var u := Vector2.RIGHT           ## Windrichtung (wohin)
var rotor_top := 1900.0          ## Obergrenze der Rotorzone (m)
var wave_bottom := 1500.0        ## ab hier setzt die Welle ein (m)
var _n := 0
var _grid := PackedFloat32Array()   ## normiertes Wellensteigen −1..1
var crests: Array[Vector2] = []     ## Linsenwolken-Orte (Wellenberge mit kräftigem Steigen davor)


func _init(terrain: Terrain, weather: Weather) -> void:
	amp = weather.wave_amp
	u = weather.wind_2d(2500.0).normalized()
	var U := weather.wind_2d(2500.0).length()
	# Stabilität N ~ 0,011/s in stabiler Luft: λ = 2πU/N
	wavelength = clampf(TAU * U / 0.011, 5000.0, 14000.0)
	var k := TAU / wavelength
	var L := wavelength * 2.5
	# Kammhöhe: Der angehobene Teutoburger Wald macht die Wellen
	var crest := 0.0
	for p in terrain.ridge_line:
		crest += terrain.height_at(p.x, p.y) / terrain.ridge_line.size()
	rotor_top = crest + 300.0
	wave_bottom = crest - 200.0
	_n = int(Terrain.SIZE / CELL) + 1
	_grid.resize(_n * _n)
	var ds := CELL
	var steps := int(REACH / ds)
	# Gefälle in Windrichtung auf dem Gitter (einmal), dann stromauf aufsummieren
	var slope := PackedFloat32Array()
	slope.resize(_n * _n)
	for j in _n:
		for i in _n:
			var p := _pos(i, j)
			# Gefälle über 2 km: kurze Hügel regen kaum Wellen an (Wirkung je Wellenlänge)
			var a := terrain.height_at(p.x - u.x * 1000.0, p.y - u.y * 1000.0)
			var b := terrain.height_at(p.x + u.x * 1000.0, p.y + u.y * 1000.0)
			slope[j * _n + i] = (b - a) / 2000.0
	var kern := PackedFloat32Array()
	kern.resize(steps)
	for s in steps:
		var dist := (s + 0.5) * ds
		kern[s] = sin(k * dist) * exp(-dist / L) * ds
	for j in _n:
		for i in _n:
			var p := _pos(i, j)
			var acc := 0.0
			for s in steps:
				var q := p - u * ((s + 0.5) * ds)
				acc += _sample(slope, q) * kern[s]
			_grid[j * _n + i] = acc
	# auf das 98. Perzentil normieren (einzelne Spitzen über zerklüftetem Gelände sollen
	# nicht die ganze Welle klein rechnen), Spitzen bis 1,5-fach zulassen
	var mags: Array[float] = []
	for idx in range(0, _grid.size(), 7):
		mags.append(absf(_grid[idx]))
	mags.sort()
	var ref := maxf(mags[int(mags.size() * 0.98)], 0.0001)
	for idx in _grid.size():
		_grid[idx] = clampf(_grid[idx] / ref, -1.5, 1.5)
	_find_crests()


func _pos(i: int, j: int) -> Vector2:
	return Vector2(-Terrain.HALF + i * CELL, -Terrain.HALF + j * CELL)


func _sample(arr: PackedFloat32Array, p: Vector2) -> float:
	var gx := clampf((p.x + Terrain.HALF) / CELL, 0.0, _n - 1.001)
	var gz := clampf((p.y + Terrain.HALF) / CELL, 0.0, _n - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var a := lerpf(arr[j * _n + i], arr[j * _n + i + 1], fx)
	var b := lerpf(arr[(j + 1) * _n + i], arr[(j + 1) * _n + i + 1], fx)
	return lerpf(a, b, fz)


## Normiertes Wellensteigen am Boden-Ort (−1..1)
func norm_at(p: Vector2) -> float:
	return _sample(_grid, p)


## Senkrechter Verlauf: ab Kammhöhe einsetzend, bis in große Höhe
func vertical(y: float) -> float:
	return smoothstep(wave_bottom, wave_bottom + 1300.0, y) * (1.0 - smoothstep(8000.0, 10000.0, y))


## Wellensteigen (m/s) an pos
func w_at(pos: Vector3) -> float:
	return amp * norm_at(Vector2(pos.x, pos.z)) * vertical(pos.y)


## Rotor: unter den Wellenbergen bis knapp über Kammhöhe, stark böig (0..1)
func rotor_at(pos: Vector3, agl: float) -> float:
	if pos.y > rotor_top + 300.0:
		return 0.0
	var a := absf(norm_at(Vector2(pos.x, pos.z)))
	return a * smoothstep(40.0, 250.0, agl) * (1.0 - smoothstep(rotor_top - 300.0, rotor_top + 300.0, pos.y))


## Linsenwolken: ein Viertel Wellenlänge stromab der Steigbänder (dort liegt der Wellenberg)
func _find_crests() -> void:
	crests.clear()
	var step := 1200.0
	var x := -Terrain.HALF + 2000.0
	while x < Terrain.HALF - 2000.0:
		var z := -Terrain.HALF + 2000.0
		while z < Terrain.HALF - 2000.0:
			var p := Vector2(x, z)
			var v := norm_at(p)
			if v > 0.5 and v >= norm_at(p + u * 600.0) and v >= norm_at(p - u * 600.0):
				crests.append(p + u * wavelength * 0.25)
			z += step
		x += step
