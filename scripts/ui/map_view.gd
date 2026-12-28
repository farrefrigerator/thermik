class_name MapView
extends Control
## Minimalistische Navigationskarte (klein: mitlaufend, groß: ganze Welt).

var terrain: Terrain
var task: Task
var race: RaceManager
var player: Glider
var gliders: Array[Glider] = []
var weather: Weather
var big := false
var show_thermals := false
var wind_exact := true          ## sonst nur der geschätzte Wind (wind_est, INF = noch keiner)
var wind_est := Vector2.INF     ## Thermikanzeige (nur freier Streckenflug)
var field: ThermalField
var meters_per_px := 45.0
var zoom := 1.0                ## große Karte: 1 = ganze Welt, größer = um das eigene Flugzeug
var gates: Array = []             ## Tore einer Tiefflugstrecke (GateRun.gates)
var nav: Navigator             ## Ziel, Strecke, Plätze im Gleitbereich, Gleitweite
var pan := Vector2.ZERO        ## große Karte: verschobene Mitte (m), bei Zoom 1 ohne Wirkung
var _center := Vector2.ZERO    ## Weltpunkt in der Kartenmitte (zuletzt gezeichnet)
var _rot := 0.0                ## Kartendrehung (rad): kleine Karte zeigt Flugrichtung oben
var _tex: ImageTexture
var comp: SoaringComputer      ## Streckenflugrechner: Karte in seinem Bildschirm (bare), Zusatzebenen
var bare := false              ## ohne eigenen Windpfeil, Nordpfeil, Maßstab und Rahmen
var circling := false
## Ebenen der Gerätekarte. trail: 0 aus, 1 einfarbig, 2 nach Steigen, 3 nach Netto (Luft), 4 nach Höhe
var opts := {"north": false, "circ_north": true, "autozoom": false, "terrain": true, "places": true, "trail": 2, "range": true, "fai": false, "opt": false, "rings": false, "traffic": true, "air": 1}
const TRACK_ZOOMS := [1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0]
var _font: Font


func setup(t: Terrain) -> void:
	terrain = t
	_tex = ImageTexture.create_from_image(t.make_map_image(512))
	_font = ThemeDB.fallback_font
	clip_contents = true


func _process(_dt: float) -> void:
	if visible:
		queue_redraw()


## Eigene Position im Bild: bei Kurs oben im unteren Drittel, voraus ist mehr zu sehen
func _org() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.68) if bare and _rot_on else size * 0.5


var _rot_on := false


func _opt(k: String) -> bool:
	return not bare or bool(opts[k])


func _w2m(p: Vector2, center: Vector2) -> Vector2:
	return _org() + ((p - center) / meters_per_px).rotated(-_rot)


## Kartenpunkt (lokale Koordinaten) als Ort in der Welt
func to_world(p: Vector2) -> Vector2:
	return _center + (p - _org()).rotated(_rot) * meters_per_px


## Große Karte: Zoom um den Mauszeiger herum
func zoom_at(p: Vector2, factor: float) -> void:
	var before := to_world(p)
	zoom = clampf(zoom * factor, 1.0, 64.0)
	meters_per_px = Terrain.SIZE / minf(size.x, size.y) / zoom
	_center = _big_center()
	pan += before - to_world(p)
	_clamp_pan()


func pan_by(px: Vector2) -> void:
	pan -= px * meters_per_px
	_clamp_pan()


func _big_center() -> Vector2:
	if zoom <= 1.01 or player == null:
		return Vector2.ZERO
	return Vector2(player.flight.position.x, player.flight.position.z) + pan


func _clamp_pan() -> void:
	if zoom <= 1.01 or player == null:
		pan = Vector2.ZERO
		return
	var o := Vector2(player.flight.position.x, player.flight.position.z)
	var lim := Terrain.HALF - minf(size.x, size.y) * 0.5 * meters_per_px
	pan = (o + pan).clamp(Vector2.ONE * -lim, Vector2.ONE * lim) - o


## Richtung in der Welt (x, z) als Richtung auf der Karte
func _dir2m(d: Vector2) -> Vector2:
	return d.rotated(-_rot)


func _draw() -> void:
	if terrain == null:
		return
	var center := Vector2.ZERO
	_rot = 0.0
	if big:
		meters_per_px = Terrain.SIZE / minf(size.x, size.y) / zoom
		center = _big_center()
	elif player:
		center = Vector2(player.flight.position.x, player.flight.position.z)
		# Kurs oben: Flugrichtung (sin h, -cos h) = "oben" um h gedreht
		_rot_on = not bare or not (opts.north or (opts.circ_north and circling))
		if _rot_on:
			_rot = deg_to_rad(player.flight.track_deg() if bare and player.flight.tas > 10.0 else player.flight.heading_deg())
		if bare and opts.autozoom and nav and not nav.result.is_empty() and not circling:
			meters_per_px = clampf(float(nav.result.next_dist) * 1.15 / maxf(_org().y, 60.0), 12.0, 900.0)
	_center = center
	# Hintergrund-Karte
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.12, 0.14, 0.9))
	var tl := (Vector2(-Terrain.HALF, -Terrain.HALF) - center) / meters_per_px
	var br := (Vector2(Terrain.HALF, Terrain.HALF) - center) / meters_per_px
	draw_set_transform(_org(), -_rot)
	if _opt("terrain"):
		draw_texture_rect(_tex, Rect2(tl, br - tl), false, Color(1, 1, 1, 0.95))
	else:
		draw_rect(Rect2(tl, br - tl), Color(0.87, 0.89, 0.86))
	draw_set_transform_matrix(Transform2D.IDENTITY)

	# Wegpunkte: Orte, Burgen, Kirchen, Seen, Wälder ... je nach Maßstab
	var half := size.length() * (0.7 if bare else 0.5) * meters_per_px
	var blocked: Array[Rect2] = []
	for af in terrain.airfields:
		var ap := _w2m(Vector2(af.pos.x, af.pos.z), center)
		if Rect2(Vector2.ZERO, size).grow(20.0).has_point(ap):
			blocked.append(Rect2(ap + Vector2(-8, -17), Vector2(17.0 + _font.get_string_size(str(af.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 29)))
	if _opt("places"):
		terrain.places.draw_map(self, _font, Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0), Rect2(Vector2.ZERO, size), meters_per_px * (1.0 if big else 1.6),
		func(w: Vector2) -> Vector2: return _w2m(w, center), 12 if big else 10, blocked)
	_draw_airspace(center, half)
	if comp and bare:
		_draw_soaring(center)
	if _opt("range"):
		_draw_range(center)
	var arrive := {}               # Platz -> Ankunftshöhe aus dem Rechner
	if nav:
		for q in nav.fields:
			arrive[q.name] = q.arrive
	var named: Array[Rect2] = []   # schon beschriftete Plätze, damit Namen nicht übereinander liegen
	for af in terrain.airfields:
		var p := _w2m(Vector2(af.pos.x, af.pos.z), center)
		if p.x < -60 or p.y < -20 or p.x > size.x + 20 or p.y > size.y + 20:
			continue
		var home := af == terrain.home_field()
		var reach: bool = float(arrive.get(str(af.name), -1.0)) > 0.0
		if reach:
			draw_circle(p, 8.0, Color(0.1, 0.75, 0.25, 0.9))
		if big and meters_per_px > 150.0 and not home and not reach:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(0.15, 0.35, 0.85))
			continue
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color(0.85, 0.2, 0.15) if home else Color(0.15, 0.35, 0.85))
		var hd := deg_to_rad(float(af.heading))
		var d := _dir2m(Vector2(sin(hd), -cos(hd))) * maxf(500.0 / meters_per_px, 4.0)
		draw_line(p - d, p + d, Color(0.15, 0.35, 0.85), 2.0)
		var nb := Rect2(p + Vector2(8, -16), Vector2(_font.get_string_size(str(af.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 26))
		if (big or meters_per_px < 60.0) and not named.any(func(o: Rect2) -> bool: return o.intersects(nb)):
			named.append(nb)
			draw_string_outline(_font, p + Vector2(9, -5), str(af.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0.93, 0.95, 0.88, 0.8))
			draw_string(_font, p + Vector2(9, -5), str(af.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.1, 0.2, 0.6))
			if arrive.has(str(af.name)) and (reach or meters_per_px < 60.0):
				draw_string_outline(_font, p + Vector2(9, 9), "%+d m" % roundi(arrive[str(af.name)]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0.93, 0.95, 0.88, 0.8))
				draw_string(_font, p + Vector2(9, 9), "%+d m" % roundi(arrive[str(af.name)]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.0, 0.42, 0.12) if reach else Color(0.65, 0.15, 0.05))

	# frei gewähltes Ziel bzw. Strecke
	if nav and (task == null or nav.mode != "tsk") and not nav.route.is_empty() and player:
		var a := _w2m(Vector2(player.flight.position.x, player.flight.position.z), center)
		for i in nav.route.size():
			var b := _w2m(nav.route[i].pos, center)
			draw_line(a, b, Color(0.0, 0.0, 0.0, 0.45), 4.5)
			draw_line(a, b, Color(0.1, 0.95, 0.45) if i == 0 else Color(0.85, 0.15, 0.6), 2.5)
			draw_arc(b, 9.0, 0, TAU, 20, Color(0.1, 0.95, 0.45) if i == 0 else Color(0.85, 0.15, 0.6), 2.5)
			a = b

	# Tore der Tiefflugstrecke
	for i in gates.size():
		var gp: Vector3 = gates[i].pos
		var q := _w2m(Vector2(gp.x, gp.z), center)
		if i > 0:
			var gq: Vector3 = gates[i - 1].pos
			draw_line(_w2m(Vector2(gq.x, gq.z), center), q, Color(0.95, 0.45, 0.05), 2.0)
		draw_circle(q, 4.0, Color(0.95, 0.45, 0.05))

	# Aufgabe
	if task:
		var col := Color(0.85, 0.15, 0.6)
		for i in task.leg_count():
			draw_line(_w2m(task.points[i].pos, center), _w2m(task.points[i + 1].pos, center), col, 2.0)
		for i in range(1, task.points.size() - 1):
			var p := _w2m(task.points[i].pos, center)
			if task.is_aat():
				var rr := task.radii[i] / meters_per_px
				draw_circle(p, rr, Color(col.r, col.g, col.b, 0.12))
				draw_arc(p, rr, 0, TAU, 48, col, 2.0)
			else:
				draw_arc(p, Task.TP_RADIUS / meters_per_px, 0, TAU, 24, col, 2.0)
			draw_string(_font, p + Vector2(8, -8), "%d %s" % [i, task.points[i].name], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col.darkened(0.3))
		# Hangkante der Hangflugstrecke: dort trägt der Hang
		if task.ridge_line.size() > 1:
			var rl := PackedVector2Array()
			for q in task.ridge_line:
				rl.append(_w2m(q, center))
			draw_polyline(rl, Color(0.15, 0.75, 0.95, 0.85), 4.0)
		for fin in [false, true]:
			var lp := task.line_points(fin)
			draw_line(_w2m(lp[0], center), _w2m(lp[1], center), Color(0.1, 0.1, 0.1) if fin else Color(0.1, 0.6, 0.1), 3.0)
		if comp and task.is_aat():
			for i in range(1, task.points.size() - 1):
				var q := _w2m(comp.aat_point(i), center)
				draw_circle(q, 4.0, Color(1, 1, 1))
				draw_arc(q, 6.0, 0, TAU, 16, col, 2.5)
		if player and race and player.progress.has("next") and not bare:
			var nx: int = player.progress.next
			if nx < task.points.size():
				draw_line(_w2m(Vector2(player.flight.position.x, player.flight.position.z), center), _w2m(task.points[nx].pos, center), Color(1, 1, 1, 0.5), 1.0)

	# Thermikanzeige: Bärte als Kreise in Kernsteigen-Farbe
	if show_thermals and field and weather:
		var day := weather.day_factor()
		var ref_h := player.flight.position.y if player else weather.cloud_base * 0.6
		for th in field.thermals:
			var env := th.envelope()
			if env * day < 0.05:
				continue
			var p := _w2m(th.center_at(ref_h, weather), center)
			if p.x < -20 or p.y < -20 or p.x > size.x + 20 or p.y > size.y + 20:
				continue
			var col := CloudLayer.lift_color(th.strength * env * day)
			var rad := maxf(th.radius_at(0.5) * 1.6 / meters_per_px, 2.5)
			draw_circle(p, rad, Color(col.r, col.g, col.b, 0.35 + 0.4 * env))
			draw_arc(p, rad, 0, TAU, 16, Color(0, 0, 0, 0.5), 1.0)

	# Flugspur und gefundene Bärte
	if player and bare and int(opts.trail) > 1:
		_draw_trail(center)
	if player and (not bare or int(opts.trail) == 1):
		var pts := player.recorder.points
		if pts.size() > 1:
			var line := PackedVector2Array()
			var step := maxi(1, pts.size() / 600)
			for i in range(0, pts.size(), step):
				line.append(_w2m(Vector2(pts[i].x, pts[i].z), center))
			line.append(_w2m(Vector2(player.flight.position.x, player.flight.position.z), center))
			draw_polyline(line, Color(0.9, 0.2, 0.1, 0.8), 1.5)
		for c in player.recorder.climbs:
			var p := _w2m(Vector2(c.x, c.y), center)
			draw_circle(p, 4.0, Color(1.0, 0.6, 0.0))
			draw_string(_font, p + Vector2(5, -3), "%.1f" % c.z, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.3, 0.0))

	# Flugzeuge
	for g in gliders:
		if g == player or not _opt("traffic"):
			continue
		_draw_plane(g, center, 5.0)
		if big:
			draw_string(_font, _w2m(Vector2(g.flight.position.x, g.flight.position.z), center) + Vector2(7, 4), g.pilot_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, g.accent.darkened(0.3))
	if player:
		if bare and nav:
			_draw_goal(center)
		_draw_plane(player, center, 8.0)
	if bare:
		return

	# Wind
	if weather and (wind_exact or wind_est != Vector2.INF):
		var w := weather.wind_2d(1000.0) if wind_exact else wind_est
		var o := Vector2(size.x - 28, 28)
		draw_circle(o, 18, Color(1, 1, 1, 0.6))
		if w.length() > 0.3:
			var d := _dir2m(w.normalized()) * 14.0
			draw_line(o - d, o + d, Color(0.1, 0.1, 0.4), 2.0)
			draw_colored_polygon(PackedVector2Array([o + d, o + d - d.rotated(0.5) * 0.45, o + d - d.rotated(-0.5) * 0.45]), Color(0.1, 0.1, 0.4))
		draw_string(_font, o + Vector2(-16, 32), "%d km/h" % roundi(w.length() * 3.6), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.1, 0.1, 0.2))
	# Nordpfeil + Maßstab
	if _rot == 0.0:
		draw_string(_font, Vector2(8, 18), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.1, 0.1, 0.1))
	else:
		# Kompass: Nordpfeil dreht mit, oben steht der eigene Kurs
		var o := Vector2(24, 26)
		var n := _dir2m(Vector2(0, -1))
		draw_circle(o, 17, Color(1, 1, 1, 0.6))
		draw_colored_polygon(PackedVector2Array([o + n * 14.0, o + n.rotated(2.6) * 7.0, o + n.rotated(-2.6) * 7.0]), Color(0.8, 0.1, 0.1))
		draw_line(o, o - n * 12.0, Color(0.2, 0.2, 0.2), 2.0)
		draw_string(_font, o + n * 22.0 + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.1, 0.1, 0.1))
		draw_string(_font, Vector2(size.x * 0.5 - 16, 16), "%03d°" % roundi(rad_to_deg(_rot)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.1, 0.1, 0.1))
	var km := 2.0
	for k in [1.0, 2.0, 5.0, 10.0, 20.0, 50.0]:
		km = k
		if k * 1000.0 / meters_per_px > 50.0:
			break
	if big:
		_draw_air_info()
		var tip := "Klick: Ziel wählen   ·   Rechtsklick: an die Strecke anhängen   ·   Ziehen: verschieben   ·   Mausrad: Zoom" if task == null else "Ziehen: verschieben   ·   Mausrad: Zoom"
		draw_rect(Rect2(0, size.y - 24, size.x, 24), Color(1, 1, 1, 0.72))
		draw_string(_font, Vector2(0, size.y - 8), tip, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 10.0, 13, Color(0.1, 0.1, 0.15))
	var lpx := km * 1000.0 / meters_per_px
	draw_line(Vector2(10, size.y - 12), Vector2(10 + lpx, size.y - 12), Color(0.1, 0.1, 0.1), 2.0)
	draw_string(_font, Vector2(12, size.y - 16), "%d km" % roundi(km), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.1, 0.1, 0.1))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6), false, 2.0)


## Lufträume: Rand in der Farbe der Klasse, Sperrendes leicht gefüllt, Freigegebenes und
## Ruhendes nur dünn. Gezeichnet wird in Weltkoordinaten, das spart das Umrechnen der Punkte.
func _draw_airspace(center: Vector2, half: float) -> void:
	var air := terrain.airspace
	if air == null or not air.on or (bare and int(opts.air) == 0):
		return
	var top := 2000.0 if (bare and int(opts.air) == 1) else 3000.0
	var view := Rect2(center - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	var h := player.flight.position.y if player else 0.0
	draw_set_transform(_org() - (center / meters_per_px).rotated(-_rot), -_rot, Vector2.ONE / meters_per_px)
	var shown: Array = []
	for a in air.list:
		if float(a.lo) > top or not view.intersects(a.box):
			continue
		var kind: Array = Airspace.KINDS[a.cls]
		var act := air.active(a)
		var col: Color = kind[1]
		var hot: bool = not air.alarm.is_empty() and air.alarm.a.id == a.id
		var warn := air.warns(a)
		if warn or hot:
			# in der eigenen Höhe kräftiger als weit darüber
			var same := h > float(a.lo) - 150.0 and h < float(a.hi) + 150.0
			var fill := Color(1.0, 0.1, 0.05, 0.2) if hot else Color(col.r, col.g, col.b, 0.13 if same or a.cls in ["CTR", "R"] else 0.03)
			if not (a.tris as PackedInt32Array).is_empty():
				RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), a.tris, a.poly, PackedColorArray([fill]))
		var w := 2.2 if warn else (1.5 if act and a.cls == "W" else 1.0)
		var line: PackedVector2Array = a.poly.duplicate()
		line.append(line[0])
		draw_polyline(line, Color(col.r, col.g, col.b, 0.9 if warn else (0.6 if act else 0.25)), w * meters_per_px)
		if act and float((a.box as Rect2).size.x) / meters_per_px > 70.0:
			shown.append(a)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# Beschriftung: Klasse und Untergrenze in m, wo Platz ist
	var used: Array[Rect2] = []
	for a in shown:
		if a.cls == "Q" or (a.cls in ["TMZ", "W"] and meters_per_px > 110.0):
			continue
		var p := _w2m((a.box as Rect2).get_center(), center)
		if not Airspace.covers(a, (a.box as Rect2).get_center()):
			p = _w2m((a.poly[0] + a.poly[a.poly.size() / 2]) * 0.5, center)
		var s := "%s %s" % [("ED-R" if a.cls == "R" else ("SEG" if a.cls == "W" else a.cls)), "Grund" if float(a.lo) <= 0.0 else str(roundi(a.lo))]
		if air.released.has(a.id):
			s += " frei"
		var r := Rect2(p - Vector2(30, 9), Vector2(60, 14))
		if not Rect2(Vector2.ZERO, size).encloses(r) or used.any(func(o: Rect2) -> bool: return o.intersects(r)):
			continue
		used.append(r)
		var col: Color = Airspace.KINDS[a.cls][1]
		draw_string_outline(_font, p + Vector2(-40, 3), s, HORIZONTAL_ALIGNMENT_CENTER, 80, 11, 3, Color(1, 1, 1, 0.75))
		draw_string(_font, p + Vector2(-40, 3), s, HORIZONTAL_ALIGNMENT_CENTER, 80, 11, col.darkened(0.15))


## Große Karte: Lufträume unter dem Mauszeiger mit Höhen und Zeiten
func _draw_air_info() -> void:
	var air := terrain.airspace
	var m := get_local_mouse_position()
	if air == null or not air.on or not Rect2(Vector2.ZERO, size).has_point(m) or Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		return
	var l := air.column(to_world(m))
	if l.is_empty():
		return
	var h := l.size() * 17.0 + 10.0
	var o := Vector2(8, size.y - 32.0 - h)
	draw_rect(Rect2(o, Vector2(452, h)), Color(1, 1, 1, 0.86))
	for i in l.size():
		var a: Dictionary = l[i]
		var note := "frei" if air.released.has(a.id) else ("" if air.active(a) else "nicht aktiv")
		var y := o.y + 17.0 * (i + 1)
		draw_string(_font, Vector2(o.x + 8, y), Airspace.title(a), HORIZONTAL_ALIGNMENT_LEFT, 205, 13, (Airspace.KINDS[a.cls][1] as Color) if air.active(a) else Color(0.5, 0.5, 0.5))
		draw_string(_font, Vector2(o.x + 218, y), air.limits(a), HORIZONTAL_ALIGNMENT_LEFT, 160, 13, Color(0.1, 0.1, 0.15))
		draw_string(_font, Vector2(o.x + 370, y), note, HORIZONTAL_ALIGNMENT_LEFT, 76, 13, Color(0.4, 0.4, 0.45))


## Zusatzebenen des Streckenflugrechners: FAI-Flächen, Optimierung, Entfernungskreise
func _draw_soaring(center: Vector2) -> void:
	if opts.fai:
		var b := comp.fai_base()
		if b.size() == 2:
			for side in ([1, -1] if comp.fai_side == 0 else [comp.fai_side]):
				var area := SoaringComputer.fai_area(b[0], b[1], side)
				var pts := PackedVector2Array()
				for q in area:
					pts.append(_w2m(q, center))
				if pts.size() > 2:
					if not Geometry2D.triangulate_polygon(pts).is_empty():
						draw_colored_polygon(pts, Color(0.95, 0.75, 0.1, 0.22))
					pts.append(pts[0])
					draw_polyline(pts, Color(0.75, 0.5, 0.0, 0.9), 1.5)
			draw_line(_w2m(b[0], center), _w2m(b[1], center), Color(0.75, 0.5, 0.0, 0.9), 1.5)
	if opts.opt:
		for spec in [["free_path", Color(0.1, 0.35, 0.95, 0.9)], ["shape_path", Color(0.55, 0.1, 0.8, 0.9)]]:
			var path: PackedVector2Array = comp.opt.get(spec[0], PackedVector2Array())
			if path.size() > 1:
				var pts := PackedVector2Array()
				for q in path:
					pts.append(_w2m(q, center))
				if spec[0] == "shape_path":
					pts.append(pts[0])
				draw_polyline(pts, spec[1], 2.0)
	if opts.rings and player:
		var o := _w2m(Vector2(player.flight.position.x, player.flight.position.z), center)
		for km in TRACK_ZOOMS:
			var r: float = km * 1000.0 / meters_per_px
			if r > 34.0 and r < size.length():
				draw_arc(o, r, 0, TAU, 64, Color(0.1, 0.1, 0.1, 0.45), 1.0)
				draw_string(_font, o + Vector2(r * 0.71 + 2.0, -r * 0.71), "%d" % int(km), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.1, 0.1, 0.1, 0.8))


## Flugweg, gefärbt nach Steigen, Netto oder Höhe
func _draw_trail(center: Vector2) -> void:
	var pts := player.recorder.points
	var n := pts.size()
	if n < 3:
		return
	var from := maxi(0, n - 3600)
	var step := maxi(1, (n - from) / 500)
	var seg := PackedVector2Array()
	var cols := PackedColorArray()
	var prev := _w2m(Vector2(pts[from].x, pts[from].z), center)
	var lo := INF
	var hi := -INF
	if int(opts.trail) == 4:
		for i in range(from, n, step):
			lo = minf(lo, pts[i].y)
			hi = maxf(hi, pts[i].y)
	for i in range(from + step, n, step):
		var q := _w2m(Vector2(pts[i].x, pts[i].z), center)
		if Rect2(Vector2.ZERO, size).grow(40.0).has_point(q):
			var a := pts[i - step]
			var c: Color
			if int(opts.trail) == 4:
				c = Color.from_hsv(lerpf(0.66, 0.0, (pts[i].y - lo) / maxf(hi - lo, 1.0)), 0.9, 0.85)
			else:
				var dt := maxf(pts[i].w - a.w, 0.1)
				var v := (pts[i].y - a.y) / dt
				if int(opts.trail) == 3 and comp and comp.polar:
					var speed := Vector2(pts[i].x - a.x, pts[i].z - a.z).length() / dt
					v += minf(comp.polar.best_sink_at(maxf(speed, 24.0)), 6.0)
				c = Color(0.85, 0.1, 0.1) if v > 0.5 else (Color(0.95, 0.7, 0.1) if v > -0.5 else (Color(0.25, 0.55, 0.95) if v > -2.0 else Color(0.1, 0.15, 0.6)))
			seg.append(prev)
			seg.append(q)
			cols.append(c)
		prev = q
	if seg.size() > 1:
		draw_multiline_colors(seg, cols, 2.5)


## Linie zum Ziel mit den Marken des Endanflugs: grün ab hier reicht die Höhe mit dem
## eingestellten MC, gelb mit MC 0, rot die Stelle, an der Gelände im Weg steht
func _draw_goal(center: Vector2) -> void:
	var me := _w2m(Vector2(player.flight.position.x, player.flight.position.z), center)
	var h := deg_to_rad(player.flight.track_deg())
	draw_line(me, me + _dir2m(Vector2(sin(h), -cos(h))) * size.length(), Color(0.25, 0.25, 0.25, 0.55), 1.5)
	var pts: Array = comp.task_points() if comp and nav.mode == "tsk" else []
	if pts.is_empty():
		pts = nav.route
	if pts.is_empty() and nav.mode == "apt" and comp and not comp.home.is_empty():
		pts = [{"pos": Vector2(comp.home.pos.x, comp.home.pos.z)}]
	if not pts.is_empty():
		draw_line(me, _w2m(pts[0].pos, center), Color(0.9, 0.1, 0.75), 2.5)
	for spec in [["ok0_at", Color(0.98, 0.85, 0.1)], ["ok_at", Color(0.15, 0.85, 0.25)]]:
		var q: Vector2 = nav.result.get(spec[0], Vector2.INF)
		if q != Vector2.INF:
			_mark(_w2m(q, center), spec[1])
	if float(nav.result.get("clear", INF)) < 0.0 and nav.result.clear_at != Vector2.INF:
		_mark(_w2m(nav.result.clear_at, center), Color(0.95, 0.1, 0.1))


func _mark(p: Vector2, c: Color) -> void:
	draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), Color(0, 0, 0, 0.8))
	draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), c)


## Gleitweite: So weit reicht die Höhe ohne weiteres Steigen (mit MC und geschätztem Wind)
func _draw_range(center: Vector2) -> void:
	if nav == null or nav.range_poly.size() < 3:
		return
	var pts := PackedVector2Array()
	for q in nav.range_poly:
		pts.append(_w2m(q, center))
	pts.append(pts[0])
	if big:
		draw_colored_polygon(pts.slice(0, pts.size() - 1), Color(0.1, 0.8, 0.3, 0.13))
	draw_polyline(pts, Color(0.02, 0.45, 0.15, 0.9), 2.0)


func _draw_plane(g: Glider, center: Vector2, s: float) -> void:
	var p := _w2m(Vector2(g.flight.position.x, g.flight.position.z), center)
	var h := deg_to_rad(g.flight.heading_deg())
	var f := _dir2m(Vector2(sin(h), -cos(h)))
	var r := Vector2(-f.y, f.x)
	var poly := PackedVector2Array([p + f * s * 1.4, p - f * s * 0.8 + r * s, p - f * s * 0.4, p - f * s * 0.8 - r * s])
	draw_colored_polygon(poly, g.accent)
	draw_polyline(poly + PackedVector2Array([poly[0]]), Color(0, 0, 0, 0.8), 1.0)
