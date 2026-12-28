class_name Terrain
extends RefCounted
## Nordrhein-Westfalen samt Teutoburger Wald (mit niedersächsischem Teil), 256 × 256 km im
## Maßstab 1:1. Höhen, Bodenbedeckung, Straßen, Orte und Flugplätze stammen aus
## data/nrw und werden mit tools/map/ aus freien Daten gebaut (Copernicus DEM,
## OpenStreetMap). Der Kamm des Teutoburger Waldes ist auf über 1000 m angehoben.
## Reine Daten: das Mesh zeichnet der Gelände-Shader aus denselben Höhen, und height_at()
## interpoliert exakt auf den Mesh-Dreiecken. So stimmen Bodenkontakt und Bild überein.
## x = Osten, z = Süden (m), Mitte 51,43° N 7,665° O.

const SIZE := 256000.0
const HALF := 128000.0
const DEFAULT_RES := 2048         ## Gitterfelder je Seite (125 m Abstand)
const COVER := 4096               ## Bodenbedeckung: Bildpunkte je Seite (62,5 m)
const COVER_CELL := SIZE / COVER
const TILE := 8000.0              ## Kachel für Straßen, Bahnen, Flüsse
const DIR := "res://data/nrw/"

## Klassen der Linien (tools/map/2_build.py: CLS)
enum Line { MOTORWAY, TRUNK, PRIMARY, RAIL, RIVER, CANAL }

var res := DEFAULT_RES
var cell := 125.0
var heights := PackedFloat32Array()
var cover := PackedByteArray()             ## je Bildpunkt: Wald, Siedlung, Wasser, Industrie/Tagebau
var airfields: Array[Dictionary] = []      ## {name, icao, pos, heading (Grad), length, runway, big}
var landmarks: Array[Dictionary] = []      ## {name, pos: Vector3, kind: town/peak/lake/mark}
var places: Places                         ## Wegpunkte und einzelne Bauwerke
var airspace: Airspace                     ## Lufträume (DFS)
var power: PowerLines                      ## Freileitungen
var ridge_line := PackedVector2Array()     ## Kamm des Teutoburger Waldes, von Bevergern nach Horn
var wind_turbines := PackedFloat32Array()  ## x, z, Nabenhöhe
var cooling_towers: Array = []             ## [x, z, Höhe, Durchmesser]
var chimneys: Array = []                   ## [x, z, Höhe]
var seed_value := 1
var home := 0                              ## Startplatz: Index in airfields (0 = Borken-Hoxfeld, EDLY)

var _tile_off := PackedInt32Array()
var _line_start := PackedInt32Array()
var _line_cls := PackedInt32Array()
var _line_pts := PackedFloat32Array()
var track_start := PackedInt32Array()      ## Bahnen für den Verkehr: Punktbereiche
var track_kind := PackedInt32Array()       ## 0 Autobahn, 1 Bahn, 2 Schiff
var track_pts := PackedFloat32Array()

static var _data := {}                     ## einmal geladen, für alle Terrain-Objekte (Tests)


## seed_val steuert nur noch Zufälliges (Häuser, Bäume), die Landschaft liegt fest.
func generate(seed_val: int, _resolution: int = DEFAULT_RES) -> void:
	seed_value = seed_val
	if _data.is_empty():
		_data = _load()
	heights = _data.heights
	cover = _data.cover
	airfields = _data.airfields
	landmarks = _data.landmarks
	ridge_line = _data.ridge
	places = _data.places
	power = _data.power
	power.terrain = self
	airspace = Airspace.new()
	airspace.setup(self)
	wind_turbines = _data.wind
	cooling_towers = _data.cooling
	chimneys = _data.chimneys
	_tile_off = _data.lines[0]
	_line_start = _data.lines[1]
	_line_cls = _data.lines[2]
	_line_pts = _data.lines[3]
	track_start = _data.tracks[0]
	track_kind = _data.tracks[1]
	track_pts = _data.tracks[2]
	_af_mask = _data.mask


## Datei aus tools/map/2_build.py: Länge, dann gzip(Anzahl, Längen, Felder)
static func _blob(name: String) -> Array[PackedByteArray]:
	var raw := FileAccess.get_file_as_bytes(DIR + name)
	assert(raw.size() > 8, "Kartendaten fehlen: " + DIR + name)
	var b := raw.slice(4).decompress(raw.decode_s32(0), FileAccess.COMPRESSION_GZIP)
	var n := b.decode_s32(0)
	var out: Array[PackedByteArray] = []
	var at := 4 + 4 * n
	for i in n:
		var len := b.decode_s32(4 + 4 * i)
		out.append(b.slice(at, at + len))
		at += len
	return out


func _load() -> Dictionary:
	var d := {}
	d.heights = _blob("height.bin")[0].to_float32_array()
	d.cover = _blob("cover.bin")[0]
	d.wind = _blob("wind.bin")[0].to_float32_array()
	var ln := _blob("lines.bin")
	d.lines = [ln[0].to_int32_array(), ln[1].to_int32_array(), ln[2].to_int32_array(), ln[3].to_float32_array()]
	var tr := _blob("tracks.bin")
	d.tracks = [tr[0].to_int32_array(), tr[1].to_int32_array(), tr[2].to_float32_array()]
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "meta.json"))
	heights = d.heights
	var afs: Array[Dictionary] = []
	for a in meta.airfields:
		afs.append({"name": str(a.name), "icao": str(a.icao), "pos": Vector3(a.x, height_at(a.x, a.z), a.z),
			"heading": float(a.heading), "length": float(a.length), "runway": float(a.runway), "big": bool(a.big)})
	d.airfields = afs
	var lms: Array[Dictionary] = []
	for t in meta.towns:
		lms.append({"name": str(t.name), "pos": Vector3(t.x, height_at(t.x, t.z), t.z), "kind": "town", "pop": int(t.pop)})
	for k in [["peaks", "peak"], ["lakes", "lake"], ["marks", "mark"]]:
		for t in meta[k[0]]:
			lms.append({"name": str(t.name), "pos": Vector3(t.x, height_at(t.x, t.z), t.z), "kind": k[1], "model": str(t.get("model", ""))})
	d.landmarks = lms
	var raw := FileAccess.get_file_as_bytes(DIR + "places.bin")
	var ob := _blob("objects.bin")
	var pl := Places.new()
	pl.setup(JSON.parse_string(raw.slice(4).decompress(raw.decode_s32(0), FileAccess.COMPRESSION_GZIP).get_string_from_utf8()), lms, afs, ob[0].to_int32_array(), ob[1].to_float32_array())
	d.places = pl
	var pw := PowerLines.new()
	pw.setup(self)
	d.power = pw
	var rl := PackedVector2Array()
	for p in meta.ridge:
		rl.append(Vector2(p[0], p[1]))
	d.ridge = rl
	d.cooling = meta.cooling
	d.chimneys = meta.chimneys
	airfields = afs
	_build_airfield_mask()
	d.mask = _af_mask
	return d


## Höhen als Textur für den Gelände-Shader
func height_texture() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(res + 1, res + 1, false, Image.FORMAT_RF, heights.to_byte_array()))


func cover_texture() -> ImageTexture:
	var img := Image.create_from_data(COVER, COVER, false, Image.FORMAT_RGBA8, cover)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Linien einer Kachel: Liste von [Klasse, Punkte]
func tile_lines(tx: int, tz: int) -> Array:
	var n := int(SIZE / TILE)
	var out: Array = []
	if tx < 0 or tz < 0 or tx >= n or tz >= n:
		return out
	var t := tz * n + tx
	for k in range(_tile_off[t], _tile_off[t + 1]):
		var pts := PackedVector2Array()
		for i in range(_line_start[k], _line_start[k + 1]):
			pts.append(Vector2(_line_pts[2 * i], _line_pts[2 * i + 1]))
		out.append([_line_cls[k], pts])
	return out


## Anteil Bergland 0..1: Mittelgebirge und die angehobene Teuto-Kante, Ebene = 0
func mountain_mask(x: float, z: float) -> float:
	var h := height_at(x, z)
	for d in [Vector2(1500, 0), Vector2(-1500, 0), Vector2(0, 1500), Vector2(0, -1500)]:
		h += height_at(x + d.x, z + d.y)
	return smoothstep(230.0, 600.0, h / 5.0)


## Höhe exakt auf den Mesh-Dreiecken (Diagonale von (i,j) nach (i+1,j+1))
func height_at(x: float, z: float) -> float:
	var gx := clampf((x + HALF) / cell, 0.0, float(res) - 0.0001)
	var gz := clampf((z + HALF) / cell, 0.0, float(res) - 0.0001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var n := res + 1
	var h00 := heights[j * n + i]
	var h10 := heights[j * n + i + 1]
	var h01 := heights[(j + 1) * n + i]
	var h11 := heights[(j + 1) * n + i + 1]
	if fx >= fz:
		return h00 + fx * (h10 - h00) + fz * (h11 - h10)
	return h00 + fz * (h01 - h00) + fx * (h11 - h01)


## Gefälle (dh/dx, dh/dz)
func gradient(x: float, z: float, d: float = 60.0) -> Vector2:
	return Vector2(
		(height_at(x + d, z) - height_at(x - d, z)) / (2.0 * d),
		(height_at(x, z + d) - height_at(x, z - d)) / (2.0 * d))


const RELIEF_CELL := 1000.0
const RELIEF_R := 1500.0
static var _relief := PackedFloat32Array()    ## Höhenunterschied im Umkreis, wird nach Bedarf gefüllt (-1 = noch nicht)


## Höhe der Hänge in der Umgebung (m): größter minus kleinster Wert im Umkreis von 1,5 km
func relief_at(x: float, z: float) -> float:
	var n := int(SIZE / RELIEF_CELL)
	if _relief.size() != n * n:
		_relief.resize(n * n)
		_relief.fill(-1.0)
	var gx := clampf((x + HALF) / RELIEF_CELL - 0.5, 0.0, n - 1.001)
	var gz := clampf((z + HALF) / RELIEF_CELL - 0.5, 0.0, n - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var a := lerpf(_relief_cell(ix, iz, n), _relief_cell(ix + 1, iz, n), gx - ix)
	var b := lerpf(_relief_cell(ix, iz + 1, n), _relief_cell(ix + 1, iz + 1, n), gx - ix)
	return lerpf(a, b, gz - iz)


func _relief_cell(ix: int, iz: int, n: int) -> float:
	var i := iz * n + ix
	if _relief[i] >= 0.0:
		return _relief[i]
	var cx := (ix + 0.5) * RELIEF_CELL - HALF
	var cz := (iz + 0.5) * RELIEF_CELL - HALF
	var lo := INF
	var hi := -INF
	for a in range(-6, 7):
		for b in range(-6, 7):
			var o := Vector2(a, b) * (RELIEF_R / 6.0)
			if o.length() > RELIEF_R:
				continue
			var h := height_at(cx + o.x, cz + o.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	_relief[i] = maxf(hi - lo, 0.0)
	return _relief[i]


func normal_at(x: float, z: float) -> Vector3:
	var g := gradient(x, z, cell * 0.5)
	return Vector3(-g.x, 1.0, -g.y).normalized()


## Bodenbedeckung (Kanal 0 Wald, 1 Siedlung, 2 Wasser, 3 Industrie) als Anteil 0..1
func cover_at(x: float, z: float, ch: int) -> float:
	var gx := clampf((x + HALF) / COVER_CELL - 0.5, 0.0, COVER - 1.001)
	var gz := clampf((z + HALF) / COVER_CELL - 0.5, 0.0, COVER - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var o := 4 * (j * COVER + i) + ch
	var a := cover[o] + fx * (cover[o + 4] - cover[o])
	o += 4 * COVER
	var b := cover[o] + fx * (cover[o + 4] - cover[o])
	return (a + fz * (b - a)) / 255.0


func is_water(x: float, z: float) -> bool:
	return cover_at(x, z, 2) > 0.5


func forest_amount(x: float, z: float) -> float:
	if _on_airfield(x, z):
		return 0.0
	return smoothstep(0.25, 0.75, cover_at(x, z, 0))


func urban_amount(x: float, z: float) -> float:
	return cover_at(x, z, 1)


## Raster (Gitterzellen): 1 = Flugplatzgelände, kein Wald, keine Häuser
var _af_mask := PackedByteArray()

func _build_airfield_mask() -> void:
	var n := res + 1
	_af_mask.resize(n * n)
	_af_mask.fill(0)
	for af in airfields:
		var r := 500.0 + 0.3 * maxf(float(af.length) - 1000.0, 0.0)
		var i0 := clampi(int((af.pos.x - r + HALF) / cell), 0, res)
		var i1 := clampi(int((af.pos.x + r + HALF) / cell) + 1, 0, res)
		var j0 := clampi(int((af.pos.z - r + HALF) / cell), 0, res)
		var j1 := clampi(int((af.pos.z + r + HALF) / cell) + 1, 0, res)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				if Vector2(-HALF + i * cell - af.pos.x, -HALF + j * cell - af.pos.z).length() < r:
					_af_mask[j * n + i] = 1


func _on_airfield(x: float, z: float) -> bool:
	if _af_mask.is_empty():
		return false
	var i := clampi(roundi((x + HALF) / cell), 0, res)
	var j := clampi(roundi((z + HALF) / cell), 0, res)
	return _af_mask[j * (res + 1) + i] == 1


## Wie gut ein Ort Thermik auslöst (0..1): trockene Felder, Orte, sonnige Hänge, Kuppen.
## Wasser und dichter Wald lösen kaum aus.
## sun = Richtung zur Sonne; ohne Angabe Mittagssonne im Süden.
## Ein Hang, den die Sonne steiler trifft, heizt stärker: morgens Ost-, mittags Süd-, abends Westhänge.
func thermal_trigger(x: float, z: float, sun: Vector3 = Vector3(0.0, 0.8, 0.6)) -> float:
	if is_water(x, z):
		return 0.02
	var g := gradient(x, z, 150.0)
	var n := Vector3(-g.x, 1.0, -g.y).normalized()
	var sd := sun.normalized()
	var flat := maxf(sd.y, 0.15)
	var insol := maxf(n.dot(sd), 0.0) / flat          # 1 = wie flaches Land
	var sun_slope := clampf((insol - 1.0) * 0.9, -0.35, 0.6)
	var h := height_at(x, z)
	var s := 0.55 + sun_slope * 0.4 + clampf((h - 80.0) / 2000.0, 0.0, 0.3)
	s -= forest_amount(x, z) * 0.35
	# Städte und Industrie heizen sich auf
	s += 0.10 * urban_amount(x, z) + 0.15 * minf(cover_at(x, z, 3) * 2.0, 1.0)
	if _on_airfield(x, z):
		s += 0.15
	return clampf(s, 0.0, 1.0)


# ------------------------------------------------------------------
# Felder: Bewuchs (wie im Gelände-Shader) und Eignung zum Außenlanden
# ------------------------------------------------------------------

const FIELD_ROW := 143.0          ## Breite einer Feldreihe (wie im Shader)
const CROPS := [
	{"name": "Stoppelfeld", "suit": 0.95},
	{"name": "Wiese", "suit": 0.85},
	{"name": "frisch gepflügter Acker", "suit": 0.55},
	{"name": "hoher Mais", "suit": 0.1},
]


static func field_hash(cx: int, cz: int) -> float:
	var h := ((cx & 0xFFFFFFFF) * 0x8da6b343) & 0xFFFFFFFF
	h ^= ((cz & 0xFFFFFFFF) * 0xd8163841) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0x2c1b3c6d) & 0xFFFFFFFF
	h ^= h >> 12
	return float(h & 0xFFFFFF) / 16777216.0


## Gekrümmtes Feldkoordinatensystem, gleiche Rechnung wie field_uv() im Gelände-Shader
static func field_uv(x: float, z: float) -> Vector2:
	var wx := x + 260.0 * sin(z / 1900.0 + 1.3) + 90.0 * sin(z / 610.0)
	var wz := z + 240.0 * sin(x / 2300.0 + 0.4) + 80.0 * sin(x / 700.0 + 2.0)
	return Vector2(0.825336 * wx - 0.564642 * wz, 0.564642 * wx + 0.825336 * wz)


## Feld an (x, z): Spalte, Reihe und Abstand zum Feldrand in Metern
static func field_cell(x: float, z: float) -> Vector3:
	var q := field_uv(x, z)
	var row := floori(q.y / FIELD_ROW)
	var length := 170.0 + 230.0 * field_hash(row, 7919)
	var qx := q.x + 400.0 * field_hash(row, 104729)
	var col := floori(qx / length)
	var fx := qx - col * length
	var fy := q.y - row * FIELD_ROW
	return Vector3(col, row, minf(minf(fx, length - fx), minf(fy, FIELD_ROW - fy)))


## Ackeranteil wie in der Geländefärbung (0 = Wald, Ort, Wasser, Industrie, steil, Hochlage)
func farm_amount(x: float, z: float) -> float:
	var free := 1.0 - forest_amount(x, z)
	free *= 1.0 - smoothstep(0.2, 0.6, urban_amount(x, z))
	free *= 1.0 - smoothstep(0.2, 0.5, cover_at(x, z, 2))
	free *= 1.0 - smoothstep(0.1, 0.35, cover_at(x, z, 3))
	free *= 1.0 - smoothstep(650.0, 900.0, height_at(x, z))
	return clampf(free * smoothstep(0.80, 0.92, normal_at(x, z).y), 0.0, 1.0)


## Bewuchs des Feldes an (x, z): Index in CROPS (gleiche Rechnung wie der Shader)
func crop_at(x: float, z: float) -> int:
	var c := field_cell(x, z)
	var h := field_hash(int(c.x), int(c.y))
	return 0 if h < 0.3 else (1 if h < 0.62 else (2 if h < 0.8 else 3))


## Eignung zum Außenlanden 0..1 und Beschreibung (Bewuchs, Neigung in Landerichtung)
func field_rating(x: float, z: float, dir: Vector2 = Vector2.ZERO) -> Dictionary:
	if is_water(x, z):
		return {"suit": 0.0, "name": "Wasser", "slope": 0.0}
	if _on_airfield(x, z):
		var ga := gradient(x, z, 60.0)
		return {"suit": 1.0, "name": "Flugplatz", "slope": ga.dot(dir) if dir != Vector2.ZERO else ga.length()}
	var farm := farm_amount(x, z)
	var g := gradient(x, z, 60.0)
	var slope := g.dot(dir) if dir != Vector2.ZERO else g.length()
	var name := "Wald" if forest_amount(x, z) > 0.5 else "Gelände"
	var suit := 0.15 * (1.0 - forest_amount(x, z))
	if urban_amount(x, z) > 0.35:
		name = "Ortschaft"
		suit = 0.0
	elif cover_at(x, z, 3) > 0.2:
		name = "Industrie"
		suit = 0.0
	if farm > 0.5:
		var c: Dictionary = CROPS[crop_at(x, z)]
		name = c.name
		suit = c.suit
	# Gefälle: bergab (negativ in Landerichtung) ist schlimm, leicht bergauf geht
	suit -= clampf(-slope * 12.0, 0.0, 0.8) + clampf(absf(slope) - 0.06, 0.0, 1.0) * 5.0
	if suit > 0.0 and power and (power.crosses(Vector2(x, z), dir) if dir != Vector2.ZERO else not power.spans_near(Vector2(x, z), 150.0).is_empty()):
		suit *= 0.3
		name += ", Stromleitung im Anflug"
	return {"suit": clampf(suit, 0.0, 1.0), "name": name, "slope": slope}


# ------------------------------------------------------------------
# Flugplätze und Landmarken
# ------------------------------------------------------------------

## Platz, an dem gestartet und (bei Aufgaben um den Platz) gelandet wird
func home_field() -> Dictionary:
	return airfields[clampi(home, 0, airfields.size() - 1)]


func find_landmark(name: String) -> Dictionary:
	for lm in landmarks:
		if lm.name == name:
			return lm
	for af in airfields:
		if af.name == name:
			return af
	for e in places.list:
		if e[1] == name:
			return {"name": name, "pos": Vector3(e[2], height_at(e[2], e[3]), e[3]), "kind": e[0]}
	return {}


## Nächster Flugplatz zu einer Position
func nearest_airfield(p: Vector2) -> Dictionary:
	var best := {}
	var bd := INF
	for af in airfields:
		var d := p.distance_to(Vector2(af.pos.x, af.pos.z))
		if d < bd:
			bd = d
			best = af
	return best


# ------------------------------------------------------------------
# Karte
# ------------------------------------------------------------------

## Übersichtskarte (fertig gezeichnet in tools/map)
func make_map_image(_size: int = 0) -> Image:
	if _map_img == null:
		_map_img = Image.new()
		_map_img.load_webp_from_buffer(FileAccess.get_file_as_bytes(DIR + "map.bin"))
	return _map_img


static var _map_img: Image = null
