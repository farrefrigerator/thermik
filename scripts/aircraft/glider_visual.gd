class_name GliderVisual
extends Node3D
## Minimalistisches 3D-Modell eines Segelflugzeugs mit beweglichen Rudern,
## Wölbklappen und Bremsklappen. Rein darstellend: liest nur das Flugmodell.

const AILERON_MAX := 20.0
const ELEVATOR_MAX := 18.0
const RUDDER_MAX := 26.0

var span := 15.0
var _root_c := 0.95
var _tip_c := 0.42
var _taper0 := 0.0                   ## bis zu diesem Anteil der Halbspannweite bleibt die Tiefe gleich
var _dihedral := 0.0437
var _sweep := 0.0
var _wing_y := 0.08
var _wing_z := -0.21                 ## Viertellinie an der Wurzel
var _wheel_y := -0.36
var _ail := {1.0: [], -1.0: []}      ## Seite -> Querruderstücke
var _flap := {1.0: [], -1.0: []}     ## Seite -> Wölbklappenstücke
var _joints := {1.0: [], -1.0: []}   ## Seite -> Flügelstücke von innen nach außen, zum Biegen
var _flex := 0.045
var _bend := 1.0                     ## Durchbiegung in g (schwingt nach)
var _bend_v := 0.0
var _mast: Node3D                    ## Eigenstarter: Motormast
var _prop: Node3D
var _disc: MeshInstance3D
var _elevator: Node3D
var _rudder: Node3D
var _brake_r: Node3D
var _brake_l: Node3D
var _has_flaps := true
var _flap_deflection := PackedFloat32Array()
var _cockpit_parts: Array[Node3D] = []
var _wheel: MeshInstance3D
var _cockpit_only: Node3D        ## nur in der Cockpitsicht: Haubenrahmen, Instrumentenbrett


func build(params: GliderParams, accent: Color, body := Color(0.96, 0.96, 0.95)) -> void:
	span = params.span
	_has_flaps = params.has_flaps
	_flex = params.flex
	_flap_deflection = params.flap_deflection_deg
	_root_c = params.root_chord
	_tip_c = params.tip_chord
	_dihedral = tan(deg_to_rad(params.dihedral))
	_sweep = tan(deg_to_rad(params.sweep))
	match params.look:
		"ka8":                         # Schulterdecker, innen rechteckiger Flügel
			_wing_y = 0.40
			_taper0 = 0.45
			_wing_z = -0.05
			body = Color(0.95, 0.91, 0.80)
		"ask13":                       # Mitteldecker, nach vorn gepfeilt: Wurzel hinter dem hinteren Sitz
			_wing_y = 0.10
			_taper0 = 0.30
			_wing_z = 0.32
			body = Color(0.95, 0.92, 0.84)
	var white := MeshKit.material(body, 0.35)
	var acc := MeshKit.material(accent, 0.4)
	var dark := MeshKit.material(Color(0.12, 0.12, 0.13), 0.6)

	match params.look:
		"ka8", "ask13":
			_build_wood_fuselage(params, white, acc)
		_:
			_build_gfk_fuselage(params, white, acc)

	# Rad
	var wheel := MeshInstance3D.new()
	_wheel = wheel
	var cm := CylinderMesh.new()
	cm.top_radius = 0.17
	cm.bottom_radius = 0.17
	cm.height = 0.1
	wheel.mesh = cm
	wheel.rotation = Vector3(0, 0, PI / 2)
	wheel.position = Vector3(0, -0.36, 0.05)
	wheel.material_override = dark
	add_child(wheel)

	_build_cockpit(params)

	# Tragflächen
	for side in [1.0, -1.0]:
		_build_wing(side, white, acc)
	if params.motor:
		_build_motor(dark, acc)

	if params.look != "gfk":
		_build_wood_tail(params, white, acc)
		return
	# Seitenleitwerk (vorderer Teil fest, hinterer Teil = Seitenruder)
	var fin_root := Vector3(0, 0.12, 3.85)
	var fin_tip := Vector3(0, 1.22, 4.12)
	_mesh(MeshKit.tapered_box(fin_root + Vector3(0, 0, -0.12), fin_tip + Vector3(0, 0, -0.06), Vector2(0.62, 0.09), Vector2(0.42, 0.06), true), acc)
	_rudder = Node3D.new()
	_rudder.position = Vector3(0, 0.12, 4.17)
	add_child(_rudder)
	var rud := MeshInstance3D.new()
	rud.mesh = MeshKit.tapered_box(Vector3(0, 0, 0.17), Vector3(0, 1.1, 0.27), Vector2(0.34, 0.06), Vector2(0.26, 0.04), true)
	rud.material_override = white
	_rudder.add_child(rud)

	# Höhenleitwerk (T-Leitwerk)
	var hs_y := 1.24
	for side in [1.0, -1.0]:
		_mesh(MeshKit.tapered_box(Vector3(0, hs_y, 4.02), Vector3(1.35 * side, hs_y, 4.08), Vector2(0.38, 0.05), Vector2(0.26, 0.035)), white)
	_elevator = Node3D.new()
	_elevator.position = Vector3(0, hs_y, 4.22)
	add_child(_elevator)
	for side in [1.0, -1.0]:
		var el := MeshInstance3D.new()
		el.mesh = MeshKit.tapered_box(Vector3(0, 0, 0.11), Vector3(1.32 * side, 0, 0.09), Vector2(0.22, 0.035), Vector2(0.16, 0.025))
		el.material_override = white
		_elevator.add_child(el)


func _build_gfk_fuselage(params: GliderParams, white: Material, acc: Material) -> void:
	# Rumpf
	var prof := PackedVector2Array([
		Vector2(-2.25, 0.02), Vector2(-2.12, 0.18), Vector2(-1.85, 0.30), Vector2(-1.3, 0.37),
		Vector2(-0.6, 0.36), Vector2(0.1, 0.31), Vector2(0.9, 0.20), Vector2(1.9, 0.12),
		Vector2(3.0, 0.085), Vector2(4.1, 0.065), Vector2(4.45, 0.04)])
	var yo := PackedFloat32Array([-0.06, -0.05, -0.03, 0.0, 0.0, 0.0, 0.02, 0.04, 0.06, 0.08, 0.08])
	var fus := _mesh(MeshKit.lathe(prof, 16, 1.05, yo), white)
	_cockpit_parts.append(fus)
	var nose := _mesh(MeshKit.lathe(PackedVector2Array([Vector2(-2.27, 0.0), Vector2(-2.2, 0.08), Vector2(-2.05, 0.15)]), 12, 1.0, PackedFloat32Array([-0.06, -0.06, -0.055])), acc)
	_cockpit_parts.append(nose)

	# Haube
	var canopy := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	canopy.mesh = sm
	canopy.scale = Vector3(0.29, 0.24, 0.82)
	canopy.position = Vector3(0, 0.25, -1.25)
	if params.seats > 1:
		# Doppelsitzer: lange Haube über beiden Sitzen
		canopy.scale = Vector3(0.31, 0.26, 1.45)
		canopy.position = Vector3(0, 0.27, -0.85)
	var glass := MeshKit.material(Color(0.15, 0.22, 0.3, 0.55), 0.05, 0.2)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	canopy.material_override = glass
	add_child(canopy)
	_cockpit_parts.append(canopy)


## Rumpf der Holz-und-Stoff-Flugzeuge: kantig, bespannt, mit Kufe unter dem Bug
func _build_wood_fuselage(params: GliderParams, body: Material, acc: Material) -> void:
	var secs: Array
	var hood: Array
	if params.look == "ka8":
		secs = [Vector4(-2.12, 0.05, -0.16, 0.02), Vector4(-1.98, 0.17, -0.28, 0.12), Vector4(-1.6, 0.26, -0.36, 0.18),
			Vector4(-1.0, 0.29, -0.40, 0.20), Vector4(-0.52, 0.29, -0.40, 0.24), Vector4(-0.40, 0.29, -0.40, 0.46), Vector4(0.6, 0.26, -0.36, 0.44),
			Vector4(1.8, 0.18, -0.22, 0.34), Vector4(3.4, 0.10, -0.08, 0.25), Vector4(4.75, 0.04, 0.02, 0.18)]
		hood = [Vector4(-1.86, 0.10, 0.05, 0.20), Vector4(-1.6, 0.22, 0.05, 0.42), Vector4(-1.2, 0.27, 0.05, 0.60), Vector4(-0.8, 0.28, 0.05, 0.62), Vector4(-0.42, 0.26, 0.05, 0.50)]
	else:
		secs = [Vector4(-2.38, 0.05, -0.16, 0.0), Vector4(-2.2, 0.18, -0.30, 0.10), Vector4(-1.7, 0.29, -0.40, 0.17),
			Vector4(-0.9, 0.32, -0.42, 0.20), Vector4(0.25, 0.31, -0.40, 0.24), Vector4(0.42, 0.30, -0.38, 0.44), Vector4(1.2, 0.25, -0.30, 0.38),
			Vector4(2.6, 0.16, -0.14, 0.30), Vector4(4.2, 0.09, -0.02, 0.24), Vector4(5.3, 0.04, 0.04, 0.18)]
		hood = [Vector4(-2.05, 0.12, 0.04, 0.18), Vector4(-1.75, 0.24, 0.04, 0.44), Vector4(-1.3, 0.30, 0.04, 0.62), Vector4(-0.5, 0.31, 0.04, 0.66), Vector4(0.1, 0.29, 0.04, 0.60), Vector4(0.42, 0.24, 0.04, 0.48)]
	_cockpit_parts.append(_mesh(MeshKit.loft(secs, 3.2, 12), body))
	# Bugkappe und Streifen in der Kennfarbe
	var tip: Array = []
	for k in 3:
		var q: Vector4 = secs[k]
		tip.append(Vector4(q.x - 0.012, q.y + 0.008, q.z - 0.008, q.w + 0.008))
	_cockpit_parts.append(_mesh(MeshKit.loft(tip, 3.2, 12), acc))
	var glass := MeshKit.material(Color(0.45, 0.6, 0.68, 0.38), 0.05, 0.2)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cockpit_parts.append(_mesh(MeshKit.loft(hood, 2.3, 16), glass))
	# Kufe
	var skid := MeshKit.material(Color(0.42, 0.30, 0.18), 0.8)
	_cockpit_parts.append(_mesh(MeshKit.tapered_box(Vector3(0, -0.42, -1.95), Vector3(0, -0.55, -1.5), Vector2(0.10, 0.06), Vector2(0.10, 0.05), true), skid))
	var bar := BoxMesh.new()
	bar.size = Vector3(0.09, 0.05, 1.15)
	var bm := _mesh(bar, skid)
	bm.position = Vector3(0, -0.55, -0.95)
	_cockpit_parts.append(bm)


## Kreuzleitwerk der alten Flugzeuge: Höhenleitwerk unten auf dem Rumpf, davor beginnt die Flosse
func _build_wood_tail(params: GliderParams, body: Material, acc: Material) -> void:
	var z := 4.30 if params.look == "ka8" else 4.85
	_mesh(MeshKit.tapered_box(Vector3(0, 0.16, z - 0.12), Vector3(0, 1.18, z + 0.10), Vector2(0.62, 0.07), Vector2(0.30, 0.05), true), acc)
	_rudder = Node3D.new()
	_rudder.position = Vector3(0, 0.05, z + 0.22)
	add_child(_rudder)
	_wing_mesh(_rudder, MeshKit.tapered_box(Vector3(0, 0, 0.24), Vector3(0, 1.13, 0.17), Vector2(0.50, 0.05), Vector2(0.34, 0.035), true), body)
	var y := 0.27
	var half := 1.35 if params.look == "ka8" else 1.55
	for side in [1.0, -1.0]:
		_mesh(MeshKit.tapered_box(Vector3(0, y, z - 0.55), Vector3(half * side, y, z - 0.48), Vector2(0.52, 0.05), Vector2(0.34, 0.035)), body)
	_elevator = Node3D.new()
	_elevator.position = Vector3(0, y, z - 0.29)
	add_child(_elevator)
	for side in [1.0, -1.0]:
		_wing_mesh(_elevator, MeshKit.tapered_box(Vector3(0.10 * side, 0, 0.17), Vector3((half - 0.03) * side, 0, 0.12), Vector2(0.32, 0.035), Vector2(0.20, 0.025)), body)


func _mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	add_child(mi)
	return mi


func _chord(s: float) -> float:
	return lerpf(_root_c, _tip_c, maxf(s / (span * 0.5) - _taper0, 0.0) / (1.0 - _taper0))


func _le(s: float) -> float:
	return _wing_z - 0.25 * _chord(s) - s * _sweep


func _wy(s: float) -> float:
	return _wing_y + s * _dihedral


const JOINTS := [0.0, 0.28, 0.56, 0.80]        ## Knickstellen des Flügels (Anteil der Halbspannweite)
const JOINT_SHARE := [0.10, 0.24, 0.33, 0.33]  ## Anteil an der Gesamtbiegung je Knickstelle

## Der Flügel besteht aus vier Stücken, die sich an den Knickstellen gegeneinander drehen:
## So biegt er sich unter Last nach oben durch (innen steif, außen weich).
func _build_wing(side: float, white: Material, acc: Material) -> void:
	var half := span * 0.5
	var hinge_frac := 0.78
	var s_tip := half - 0.55
	var split := half * JOINTS[2]
	var parent: Node3D = self
	var at := Vector3.ZERO
	for k in JOINTS.size():
		var s0: float = half * JOINTS[k]
		var s1: float = half * JOINTS[k + 1] if k + 1 < JOINTS.size() else s_tip
		var j := Vector3(s0 * side, _wy(s0), _le(s0) + _chord(s0) * 0.35)
		var seg := Node3D.new()
		seg.position = j - at
		parent.add_child(seg)
		(_joints[side] as Array).append(seg)
		parent = seg
		at = j
		# Hauptholm-Teil (vordere 78 % der Profiltiefe)
		var a := Vector3(s0 * side, _wy(s0), _le(s0) + _chord(s0) * hinge_frac * 0.5)
		var b := Vector3(s1 * side, _wy(s1), _le(s1) + _chord(s1) * hinge_frac * 0.5)
		_wing_mesh(seg, MeshKit.tapered_box(a - j, b - j, Vector2(_chord(s0) * hinge_frac, lerpf(0.13, 0.07, s0 / s_tip)), Vector2(_chord(s1) * hinge_frac, lerpf(0.13, 0.07, s1 / s_tip))), white)
		if k < 2:
			(_flap[side] as Array).append(_hinged_surface(seg, j, side, maxf(s0, 0.38), s1, hinge_frac, white))
		else:
			(_ail[side] as Array).append(_hinged_surface(seg, j, side, maxf(s0, split), s1, hinge_frac, white))
	# Flügelspitze (farbig, volle Tiefe)
	var c := Vector3(half * side, _wy(half), _le(half) + _chord(half) * 0.5)
	var b2 := Vector3(s_tip * side, _wy(s_tip), _le(s_tip) + _chord(s_tip) * 0.5)
	_wing_mesh(parent, MeshKit.tapered_box(b2 - at, c - at, Vector2(_chord(s_tip), 0.07), Vector2(_chord(half) * 0.8, 0.04)), acc)
	if span > 15.5 and _has_flaps:
		# Winglet
		_wing_mesh(parent, MeshKit.tapered_box(c - at, c - at + Vector3(0.10 * side, 0.42, 0.16), Vector2(_chord(half) * 0.75, 0.04), Vector2(0.14, 0.025), true), white)
	# Wurzelstück hinter dem Holm (zwischen Rumpf und Klappe)
	var r0 := Vector3(0.0, _wy(0.0), _le(0.0) + _chord(0.0) * (hinge_frac + 0.11))
	var r1 := Vector3(0.38 * side, _wy(0.38), _le(0.38) + _chord(0.38) * (hinge_frac + 0.11))
	_mesh(MeshKit.tapered_box(r0, r1, Vector2(_chord(0.0) * 0.22, 0.06), Vector2(_chord(0.38) * 0.22, 0.06)), white)

	# Bremsklappe (Schempp-Hirth, fährt nach oben aus)
	var bk := Node3D.new()
	var s0 := half * 0.29
	var s1 := half * 0.50
	var inner: Node3D = (_joints[side] as Array)[1]
	var ij := half * JOINTS[1]
	bk.position = Vector3(((s0 + s1) * 0.5) * side, _wy((s0 + s1) * 0.5) + 0.04, _le(s0) + _chord(s0) * 0.5) - Vector3(ij * side, _wy(ij), _le(ij) + _chord(ij) * 0.35)
	inner.add_child(bk)
	var plate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(s1 - s0, 1.0, 0.03)
	plate.mesh = bm
	plate.position = Vector3(0, 0.5, 0)
	plate.material_override = MeshKit.material(Color(0.85, 0.85, 0.86), 0.5)
	bk.add_child(plate)
	bk.scale = Vector3(1, 0.001, 1)
	bk.visible = false
	if side > 0.0:
		_brake_r = bk
	else:
		_brake_l = bk


func _wing_mesh(to: Node3D, m: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	to.add_child(mi)


## Motormast mit Propeller hinter dem Cockpit, klappt nach hinten in den Rumpf
func _build_motor(dark: Material, acc: Material) -> void:
	_mast = Node3D.new()
	_mast.position = Vector3(0.0, 0.16, 0.95)
	add_child(_mast)
	_wing_mesh(_mast, MeshKit.tapered_box(Vector3.ZERO, Vector3(0, 1.12, 0), Vector2(0.17, 0.07), Vector2(0.10, 0.06), true), dark)
	_prop = Node3D.new()
	_prop.position = Vector3(0.0, 1.10, -0.10)
	_mast.add_child(_prop)
	for d in [1.0, -1.0]:
		_wing_mesh(_prop, MeshKit.tapered_box(Vector3.ZERO, Vector3(0, 0.74 * d, 0), Vector2(0.05, 0.12), Vector2(0.03, 0.07), true), acc if d > 0.0 else dark)
	_disc = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 0.75
	cm.height = 0.01
	cm.radial_segments = 24
	_disc.mesh = cm
	_disc.rotation.x = PI * 0.5
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.25, 0.25, 0.28, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc.material_override = glass
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc.visible = false
	_prop.add_child(_disc)
	_mast.visible = false


## Ruderfläche zwischen den Spannweitenstellen s0 und s1, drehbar um die Scharnierlinie.
func _hinged_surface(to: Node3D, origin: Vector3, side: float, s0: float, s1: float, hinge_frac: float, mat: Material) -> Node3D:
	var h0 := Vector3(s0 * side, _wy(s0), _le(s0) + _chord(s0) * hinge_frac)
	var h1 := Vector3(s1 * side, _wy(s1), _le(s1) + _chord(s1) * hinge_frac)
	var axis := (h1 - h0).normalized()
	if axis.x < 0.0:
		axis = -axis
	var pivot := Node3D.new()
	pivot.position = h0 - origin
	# lokale X-Achse = Scharnier, Z = nach hinten
	var z := Vector3(0, 0, 1)
	z = (z - axis * z.dot(axis)).normalized()
	var y := z.cross(axis)
	pivot.basis = Basis(axis, y, z)
	to.add_child(pivot)
	var local_end := pivot.basis.inverse() * (h1 - h0)
	var mi := MeshInstance3D.new()
	var c0 := _chord(s0) * (1.0 - hinge_frac)
	var c1 := _chord(s1) * (1.0 - hinge_frac)
	mi.mesh = MeshKit.tapered_box(Vector3(0, 0, c0 * 0.5), local_end + Vector3(0, 0, c1 * 0.5), Vector2(c0, 0.045), Vector2(c1, 0.03))
	mi.material_override = mat
	pivot.add_child(mi)
	pivot.set_meta("base", pivot.basis)
	return pivot


func _deflect(pivot: Node3D, deg: float) -> void:
	if pivot == null:
		return
	var base: Basis = pivot.get_meta("base")
	pivot.basis = base * Basis(Vector3.RIGHT, deg_to_rad(deg))


func animate(m: FlightModel) -> void:
	var flap_deg := 0.0
	if _has_flaps:
		var n := _flap_deflection.size()
		var p := clampf(m.flap_pos, 0.0, float(n - 1))
		var i := mini(int(p), n - 2) if n > 1 else 0
		flap_deg = lerpf(_flap_deflection[i], _flap_deflection[mini(i + 1, n - 1)], p - i) if n > 1 else _flap_deflection[0]
	# Querruder laufen als Wölbklappen mit (Flaperons), in Landestellung nur teilweise
	var ail_flap := clampf(flap_deg, -8.0, 10.0) * 0.8
	for side in [1.0, -1.0]:
		for x in _flap[side]:
			_deflect(x, flap_deg)
		for x in _ail[side]:
			_deflect(x, ail_flap - side * m.aileron * AILERON_MAX)
	_animate_bend(m)
	if _mast:
		_animate_motor(m)
	if _elevator:
		_elevator.basis = Basis(Vector3.RIGHT, deg_to_rad(-(m.elevator + m.elevator_trim) * ELEVATOR_MAX))
	if _rudder:
		_rudder.basis = Basis(Vector3.UP, deg_to_rad(m.rudder * RUDDER_MAX))
	if _wheel:
		# Einziehfahrwerk: Rad fährt in den Rumpf
		_wheel.position.y = lerpf(-0.12, _wheel_y, m.gear_pos)
		_wheel.visible = m.gear_pos > 0.05
	var bs := maxf(m.airbrake, 0.001) * 0.18
	for bk in [_brake_r, _brake_l]:
		if bk:
			bk.visible = m.airbrake > 0.01
			bk.scale = Vector3(1, bs, 1)


## Flügelbiegung: folgt dem Lastvielfachen mit etwas Nachschwingen (etwa 1,5 Hz)
func _animate_bend(m: FlightModel) -> void:
	var dt := minf(get_process_delta_time(), 0.05)
	var g := clampf(m.load_factor, -2.0, 6.0)
	if m.on_ground:
		g = clampf(m.ias / 25.0, 0.0, 1.0) * clampf(m.load_factor, 0.0, 1.2)
	const W := 9.5
	# zwei Teilschritte: bleibt auch bei 20 Bildern/s stabil
	for k in 2:
		_bend_v += (W * W * (g - _bend) - 2.0 * 0.35 * W * _bend_v) * dt * 0.5
		_bend += _bend_v * dt * 0.5
	var shake := m.flutter * 0.8 * sin(Time.get_ticks_msec() * 0.055)
	var total := atan(_flex * (_bend + shake)) * 1.9
	for side in [1.0, -1.0]:
		var js: Array = _joints[side]
		for k in js.size():
			(js[k] as Node3D).rotation.z = side * total * JOINT_SHARE[k]


var _prop_a := 0.0


func _animate_motor(m: FlightModel) -> void:
	_mast.visible = m.motor_pos > 0.02
	if not _mast.visible:
		return
	_mast.rotation.x = (1.0 - m.motor_pos) * deg_to_rad(88.0)
	var fast := m.motor_rpm > 0.3
	if m.motor_rpm > 0.01:
		_prop_a = fmod(_prop_a + get_process_delta_time() * lerpf(4.0, 55.0, m.motor_rpm), TAU)
	else:
		_prop_a = lerp_angle(_prop_a, 0.0 if cos(_prop_a) > 0.0 else PI, clampf(get_process_delta_time() * 4.0, 0.0, 1.0))
	_prop.rotation.z = _prop_a
	_disc.visible = fast


## Im Cockpit: Rumpf und Haube ausblenden (Kamera sitzt darin), Tragflächen bleiben sichtbar
var _plain_panel: MeshInstance3D       ## schlichter Klotz, solange kein Brett mit Instrumenten eingebaut ist

func set_live_panel(on: bool) -> void:
	if _plain_panel:
		_plain_panel.visible = not on


func set_cockpit_view(on: bool) -> void:
	for p in _cockpit_parts:
		p.visible = not on
	if _cockpit_only:
		_cockpit_only.visible = on


## Innenansicht: Haubenrahmen (vorn und hinten), Haubenkanten seitlich, Instrumentenbrett.
## Der Rahmen ist der Lagebezug, an dem Segelflieger die Längsneigung am Horizont ablesen.
func _build_cockpit(params: GliderParams) -> void:
	_cockpit_only = Node3D.new()
	_cockpit_only.visible = false
	add_child(_cockpit_only)
	var frame := MeshKit.material(Color(0.16, 0.17, 0.18), 0.8)
	var panel := MeshKit.material(Color(0.1, 0.1, 0.11), 0.9)
	var rear := params.seats > 1
	var z_front := -2.05
	var z_back := 0.15 if rear else -0.45
	# Haubenbogen nur hinter dem Kopf (moderne Hauben sind vorn rahmenlos)
	for z in [z_back]:
		var r := 0.33
		var prev := Vector3(-r, 0.16, z)
		for k in range(1, 9):
			var a := PI * float(k) / 8.0
			var pt := Vector3(-cos(a) * r, 0.16 + sin(a) * 0.36, z)
			var seg := MeshInstance3D.new()
			seg.mesh = MeshKit.tapered_box(prev, pt, Vector2(0.035, 0.035), Vector2(0.035, 0.035))
			seg.material_override = frame
			_cockpit_only.add_child(seg)
			prev = pt
	# Haubenkanten seitlich
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		rail.mesh = MeshKit.tapered_box(Vector3(side * 0.345, 0.03, z_front + 0.2), Vector3(side * 0.345, 0.13, z_back), Vector2(0.05, 0.04), Vector2(0.05, 0.04))
		rail.material_override = frame
		_cockpit_only.add_child(rail)
	# Instrumentenbrett mit Abdeckung (Oberkante etwas unter Augenhöhe)
	var pb := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.30, 0.10, 0.26)
	pb.mesh = bm
	pb.material_override = panel
	pb.position = Vector3(0, 0.08, -1.74)
	_plain_panel = pb
	_cockpit_only.add_child(pb)
	if rear:
		# hinten sitzend: Kopfstütze und Brett des vorderen Sitzes vor einem
		var hr := MeshInstance3D.new()
		var hb := BoxMesh.new()
		hb.size = Vector3(0.36, 0.5, 0.12)
		hr.mesh = hb
		hr.material_override = panel
		hr.position = Vector3(0, 0.2, -0.55)
		_cockpit_only.add_child(hr)
