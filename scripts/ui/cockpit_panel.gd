class_name CockpitPanel
extends Node3D
## Instrumentenbrett im Cockpit: Fahrtmesser, Variometer, Höhenmesser, FLARM und Kompass werden in
## ein eigenes Bild gezeichnet, das im Brett steckt; der Streckenflugrechner sitzt in der Mitte und
## bleibt mit seinen Tasten bedienbar. Dazu der Wollfaden auf der Haube.
## Eine Tafel für das Flugzeug, in dem man gerade sitzt (attach), sonst ist sie abgeschaltet.

const PX := 2000.0                    ## Bildpunkte je Meter
const TEX := Vector2i(1320, 940)      ## unten das Brett (840), oben der Kompass (100)
const BOARD := Vector2(1320, 840)
const CENTER := Vector3(0.0, 0.052, -1.765)
const TILT := -0.38

var hud: HUD
var lx: Control
var home: Node                        ## wo der Rechner sonst hängt
var glider: Glider
var _vp: SubViewport
var _face: Control
var _lxvp: SubViewport
var _board: MeshInstance3D
var _string: MeshInstance3D
var _yaw := 0.0
var _font: Font
var _vario := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = ThemeDB.fallback_font
	visible = false
	_vp = SubViewport.new()
	_vp.size = TEX
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_face = Control.new()
	_face.size = Vector2(TEX)
	_vp.add_child(_face)
	_face.draw.connect(_draw_face)
	_lxvp = SubViewport.new()
	_lxvp.transparent_bg = true
	_lxvp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_lxvp)
	# Brett mit Haube dahinter
	_board = _quad(BOARD / PX, _vp, Vector2(0.0, 100.0 / TEX.y), Vector2(1.0, BOARD.y / TEX.y))
	_board.transform = Transform3D(Basis(Vector3.RIGHT, TILT), CENTER)
	add_child(_board)
	var dark := MeshKit.material(Color(0.09, 0.09, 0.10), 0.95)
	var hood := MeshInstance3D.new()
	hood.mesh = MeshKit.tapered_box(Vector3(0, 0.212, -1.80), Vector3(0, 0.17, -2.12), Vector2(0.46, 0.05), Vector2(0.24, 0.05))
	hood.material_override = dark
	add_child(hood)
	var comp := _quad(Vector2(0.15, 0.0417), _vp, Vector2(0.386, 0.0), Vector2(0.228, 100.0 / TEX.y))
	comp.position = Vector3(0, 0.262, -1.794)
	add_child(comp)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.165, 0.054, 0.05)
	body.mesh = bm
	body.material_override = dark
	body.position = Vector3(0, 0.262, -1.828)
	add_child(body)
	# Rechner: eigene Fläche knapp vor dem Brett
	_lx_face = _quad(Vector2(0.24, 0.39), _lxvp, Vector2.ZERO, Vector2.ONE)
	_lx_face.transform = Transform3D(Basis(Vector3.RIGHT, TILT), CENTER + Basis(Vector3.RIGHT, TILT) * Vector3(0, 0, 0.012))
	add_child(_lx_face)
	_string = MeshInstance3D.new()
	_string.mesh = ImmediateMesh.new()
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.95, 0.25, 0.1)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_string.material_override = sm
	_string.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_string)


var _lx_face: MeshInstance3D


func _quad(size: Vector2, vp: SubViewport, uv0: Vector2, uvs: Vector2) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = vp.get_texture()
	m.uv1_offset = Vector3(uv0.x, uv0.y, 0)
	m.uv1_scale = Vector3(uvs.x, uvs.y, 1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.disable_fog = true
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Ins Cockpit von g einbauen; null = ausbauen
func attach(g: Glider) -> void:
	if g == glider and (g == null or get_parent() == g.visual):
		return
	if glider and is_instance_valid(glider) and glider.visual:
		glider.visual.set_live_panel(false)
	glider = g
	visible = g != null
	var mode := SubViewport.UPDATE_ALWAYS if g else SubViewport.UPDATE_DISABLED
	_vp.render_target_update_mode = mode
	_lxvp.render_target_update_mode = mode
	if g:
		reparent(g.visual, false)
		# etwas kleiner, Oberkante bleibt: so passt der Rechner samt Feldern ins Bild
		transform = Transform3D(Basis().scaled(Vector3.ONE * 0.9), Vector3(0, 0.0235, -0.1765))
		g.visual.set_live_panel(true)
		if lx.get_parent() != _lxvp:
			_lx_index = lx.get_index()
			lx.reparent(_lxvp, false)
	elif lx.get_parent() == _lxvp:
		lx.reparent(home, false)
		home.move_child(lx, _lx_index)


var _lx_index := 0


## Vor dem Löschen der Flugzeuge: Brett und Rechner in Sicherheit bringen
func rescue(to: Node) -> void:
	attach(null)
	if get_parent() != to:
		reparent(to, false)


func _process(dt: float) -> void:
	if glider == null or not is_instance_valid(glider) or hud == null:
		return
	var sz: Vector2 = lx.call("area")
	_lxvp.size = Vector2i(sz + Vector2(14, 14))
	# Der Rechner legt sich unten rechts mit 14 Punkten Rand an; das Bild zeigt nur ihn
	var m: StandardMaterial3D = _lx_face.material_override
	m.uv1_scale = Vector3(sz.x / (sz.x + 14.0), sz.y / (sz.y + 14.0), 1.0)
	var h := 0.39
	var w := h * sz.x / sz.y
	if w > 0.25:
		h *= 0.25 / w
		w = 0.25
	(_lx_face.mesh as QuadMesh).size = Vector2(w, h)
	_vario = lerpf(_vario, glider.flight.te_vario, clampf(dt * 6.0, 0.0, 1.0))
	_face.queue_redraw()
	_draw_string(dt)


## Wollfaden: liegt auf der Haube, das freie Ende weht nach hinten oben und zur Seite
func _draw_string(dt: float) -> void:
	var f := glider.flight
	_yaw = lerpf(_yaw, clampf(-f.beta * 2.2, -1.1, 1.1), clampf(dt * 7.0, 0.0, 1.0))
	var flutter := sin(Time.get_ticks_msec() * 0.031) * 0.03 * clampf(f.ias / 30.0, 0.0, 1.5)
	var im: ImmediateMesh = _string.mesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in 9:
		var u := k / 8.0
		var a := _yaw + flutter * u
		var p := Vector3(sin(a) * u * 0.10, 0.455 + u * 0.075 * cos(a), -1.95 + u * 0.13)
		im.surface_add_vertex(p + Vector3(-0.0016, 0, 0))
		im.surface_add_vertex(p + Vector3(0.0016, 0, 0))
	im.surface_end()


# ------------------------------------------------------------------
# Zeichnen (Bildpunkte im Brett, Ursprung oben links unter dem Kompassstreifen)
# ------------------------------------------------------------------

func _t(p: Vector2, s: String, fs: int, col := Color(0.95, 0.95, 0.9)) -> void:
	_face.draw_string(_font, p + Vector2(-400, fs * 0.35), s, HORIZONTAL_ALIGNMENT_CENTER, 800, fs, col)


func _dial(c: Vector2, r: float) -> void:
	_face.draw_circle(c, r + 16.0, Color(0.03, 0.03, 0.035))
	_face.draw_arc(c, r + 12.0, 0, TAU, 72, Color(0.30, 0.31, 0.33), 6.0, true)
	_face.draw_circle(c, r, Color(0.015, 0.015, 0.02))
	for a in [0.785, 2.356, 3.927, 5.498]:
		var q := c + Vector2(cos(a), sin(a)) * (r + 34.0)
		_face.draw_circle(q, 7.0, Color(0.34, 0.35, 0.37))
		_face.draw_line(q + Vector2(-5, -3), q + Vector2(5, 3), Color(0.1, 0.1, 0.1), 2.0)


func _needle(c: Vector2, a: float, len: float, w: float, col := Color(1.0, 1.0, 0.94)) -> void:
	var d := Vector2(sin(a), -cos(a))
	var n := d.orthogonal() * w
	_face.draw_colored_polygon(PackedVector2Array([c - d * len * 0.2 + n, c + d * len * 0.8 + n, c + d * len, c + d * len * 0.8 - n, c - d * len * 0.2 - n]), col)
	_face.draw_circle(c, w * 2.6, Color(0.2, 0.2, 0.22))


func _draw_face() -> void:
	if glider == null or hud == null or hud.player == null:
		return
	var f := glider.flight
	_compass(f)
	_face.draw_set_transform(Vector2(0, 100))
	# Brett: Pilzform mit Rand
	var shape := PackedVector2Array()
	for k in 31:
		var a := PI * k / 30.0
		shape.append(Vector2(660.0 - cos(a) * 656.0, 120.0 - pow(sin(a), 0.45) * 116.0))
	shape.append_array([Vector2(1316, 640), Vector2(1180, 838), Vector2(140, 838), Vector2(4, 640)])
	_face.draw_colored_polygon(shape, Color(0.125, 0.13, 0.14))
	shape.append(shape[0])
	_face.draw_polyline(shape, Color(0.05, 0.05, 0.055), 10.0, true)
	_asi(Vector2(212, 226), 162.0, f)
	_vario_dial(Vector2(1108, 226), 162.0)
	_alt(Vector2(212, 610), 142.0, f)
	_flarm(Vector2(1108, 560), 92.0)
	_placards(f)
	_face.draw_rect(Rect2(660 - 256, 16, 512, 806), Color(0.03, 0.03, 0.035))
	_face.draw_set_transform(Vector2.ZERO)


## Fahrtmesser: Skala bis zur Höchstfahrt des Typs
func _asi(c: Vector2, r: float, f: FlightModel) -> void:
	_dial(c, r)
	var vne := f.params.vne * 3.6
	var top := ceilf(vne / 20.0) * 20.0 + 20.0
	var ang := func(v: float) -> float: return deg_to_rad(-150.0 + (clampf(v, 40.0, top) - 40.0) / (top - 40.0) * 300.0)
	var vs := hud.polar.stall_speed(f.params.neutral_flap) * 3.6 if hud.polar else 70.0
	for q in [[vs * 1.1, vne * 0.68, Color(0.2, 0.75, 0.3)], [vne * 0.68, vne, Color(0.95, 0.75, 0.1)]]:
		_face.draw_arc(c, r * 0.93, float(ang.call(q[0])) - PI / 2, float(ang.call(q[1])) - PI / 2, 40, q[2], 10.0, true)
	var red: float = ang.call(vne)
	var rd := Vector2(sin(red), -cos(red))
	_face.draw_line(c + rd * r * 0.80, c + rd * r, Color(1, 0.15, 0.1), 7.0)
	for v in range(40, int(top) + 1, 10):
		var a: float = ang.call(float(v))
		var d := Vector2(sin(a), -cos(a))
		_face.draw_line(c + d * r * (0.82 if v % 20 == 0 else 0.88), c + d * r * 0.98, Color.WHITE, 4.0 if v % 20 == 0 else 2.0, true)
		if v % 40 == 0:
			_t(c + d * r * 0.64, str(v), 30)
	_t(c + Vector2(0, r * 0.40), "km/h", 20, Color(0.7, 0.7, 0.7))
	if hud.player.player and hud.comp.f:
		var sa: float = ang.call(hud.comp.stf().x * 3.6)      # blaue Marke: Sollfahrt
		var sd := Vector2(sin(sa), -cos(sa))
		_face.draw_colored_polygon(PackedVector2Array([c + sd * r * 0.80, c + sd * r + sd.orthogonal() * 11.0, c + sd * r - sd.orthogonal() * 11.0]), Color(0.3, 0.65, 1.0))
	_needle(c, ang.call(f.ias * 3.6), r * 0.88, 6.0)


## Variometer: ±5 m/s, 0 links. Orange Mittelwert, blau MacCready
func _vario_dial(c: Vector2, r: float) -> void:
	_dial(c, r)
	var ang := func(v: float) -> float: return -PI / 2 + clampf(v / 5.0, -1.05, 1.05) * deg_to_rad(135.0)
	for i in range(-10, 11):
		var a: float = ang.call(i * 0.5)
		var d := Vector2(sin(a), -cos(a))
		_face.draw_line(c + d * r * (0.82 if i % 2 == 0 else 0.88), c + d * r * 0.98, Color.WHITE, 4.0 if i % 2 == 0 else 2.0, true)
		if i % 2 == 0:
			_t(c + d * r * 0.66, str(absi(i / 2)), 32)
	_t(c + Vector2(r * 0.42, 0), "m/s", 20, Color(0.7, 0.7, 0.7))
	var aa: float = ang.call(hud._vario_avg)
	_face.draw_circle(c + Vector2(sin(aa), -cos(aa)) * r * 0.93, 10.0, Color(1.0, 0.6, 0.0))
	if hud.player.player:
		var ma: float = ang.call(hud.player.player.mc)
		var md := Vector2(sin(ma), -cos(ma))
		_face.draw_colored_polygon(PackedVector2Array([c + md * r * 0.80, c + md * r + md.orthogonal() * 11.0, c + md * r - md.orthogonal() * 11.0]), Color(0.3, 0.65, 1.0))
	_needle(c, ang.call(_vario), r * 0.88, 6.0)


## Höhenmesser über Meer: langer Zeiger 100 m, kurzer 1000 m
func _alt(c: Vector2, r: float, f: FlightModel) -> void:
	_dial(c, r)
	for i in 50:
		var a := TAU * i / 50.0
		var d := Vector2(sin(a), -cos(a))
		_face.draw_line(c + d * r * (0.82 if i % 5 == 0 else 0.90), c + d * r * 0.98, Color.WHITE, 4.0 if i % 5 == 0 else 2.0, true)
		if i % 5 == 0:
			_t(c + d * r * 0.66, str(i / 5), 32)
	var h := f.position.y
	_face.draw_rect(Rect2(c + Vector2(-48, r * 0.26), Vector2(96, 32)), Color(0.12, 0.12, 0.13))
	_t(c + Vector2(0, r * 0.26 + 16), "%d" % roundi(h), 26)
	_needle(c, TAU * fmod(h, 10000.0) / 10000.0, r * 0.52, 8.0)
	_needle(c, TAU * fmod(h, 1000.0) / 1000.0, r * 0.88, 5.0)


func _flarm(c: Vector2, r: float) -> void:
	_face.draw_circle(c, r + 14.0, Color(0.03, 0.03, 0.035))
	var th: Dictionary = glider.flarm
	var tr: Dictionary = glider.traffic
	var lv := int(th.get("level", 0))
	var col := Color(0.25, 0.9, 0.35)
	var info := th if lv > 0 else tr
	if lv > 0:
		col = [Color(1.0, 0.9, 0.2), Color(1.0, 0.55, 0.1), Color(1.0, 0.2, 0.15)][lv - 1]
	var active := posmod(roundi(float(info.bearing) / 30.0), 12) if info.has("bearing") else -1
	var blink := lv < 3 or fmod(Time.get_ticks_msec() / 150.0, 2.0) < 1.0
	for k in 12:
		var a := k * TAU / 12.0
		var on := k == active and blink
		_face.draw_circle(c + Vector2(sin(a), -cos(a)) * r * 0.84, 12.0 if on else 7.0, col if on else Color(0.26, 0.26, 0.28))
	if active >= 0:
		_t(c + Vector2(0, -8), "%+d m" % (roundi(float(info.dv) / 10.0) * 10), 26, col)
		_t(c + Vector2(0, 24), "%.1f km" % (float(info.dist) / 1000.0), 22, col)
	else:
		_t(c, "FLARM", 22, Color(0.6, 0.6, 0.6))


## Hebelstellungen und Zustände unter dem FLARM
func _placards(f: FlightModel) -> void:
	var rows: Array = []
	if f.params.has_flaps:
		var cur := clampi(roundi(f.flap_pos), 0, f.params.flap_count() - 1)
		var rec := hud.polar.best_flap(f.ias) if hud.polar else cur
		rows.append(["Klappe %s%s" % [f.params.flap_names[cur], ("  → " + f.params.flap_names[rec]) if rec != cur else ""], Color(0.92, 0.92, 0.85)])
	rows.append(["Trimm %d" % roundi(f.trimmed_ias() * 3.6), Color(0.92, 0.92, 0.85)])
	for e in hud._status_items():
		rows.append([str(e[0]).get_slice(" (", 0), e[1]])
	var y := 692.0
	for q in rows.slice(0, 4):
		_t(Vector2(1070, y), q[0], 26, q[1])
		y += 34.0


func _compass(f: FlightModel) -> void:
	var c := Vector2(660, 50)
	_face.draw_rect(Rect2(c - Vector2(150, 48), Vector2(300, 96)), Color(0.02, 0.02, 0.025))
	var hdg := f.heading_deg()
	var d := floori((hdg - 40.0) / 5.0) * 5
	while d <= hdg + 40.0:
		var x := c.x + (float(d) - hdg) * 3.6
		var dd := posmod(d, 360)
		if absf(x - c.x) < 142.0:
			_face.draw_line(Vector2(x, 90), Vector2(x, 70 if dd % 10 == 0 else 78), Color.WHITE, 3.0)
			if dd % 30 == 0:
				_t(Vector2(x, 38), {0: "N", 90: "O", 180: "S", 270: "W"}.get(dd, str(dd / 10)), 38, Color(1.0, 0.92, 0.7))
		d += 5
	_face.draw_line(Vector2(c.x, 4), Vector2(c.x, 96), Color(1, 0.35, 0.2), 4.0)
