class_name PlaceLabels
extends Node3D
## Namensschilder in der Landschaft: ein kleiner Vorrat an Label3D wird zweimal je Sekunde
## auf die wichtigsten Orte im Blickfeld verteilt, ohne dass sich Schilder überdecken.

const POOL := 60
## Sichtweite je Stufe (m) bei Dichte 1
const REACH := [30000.0, 16000.0, 9500.0, 5500.0, 2800.0]

var terrain: Terrain
var density := 1                    ## 0 wenige, 1 normal, 2 viele Namen
var blockers: Array[Rect2] = []     ## Bildflächen der Flugzeugnamen, dort keine Orte
var _pool: Array[Label3D] = []
var _shown := {}                    ## Eintrag -> Label3D
var _t := 0.0


func build(t: Terrain) -> void:
	terrain = t
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in POOL:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.fixed_size = true
		l.pixel_size = 0.0009
		l.font_size = 28
		l.outline_size = 8
		l.visible = false
		add_child(l)
		_pool.append(l)


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or terrain == null or not visible:
		return
	_t = 0.4
	var cam := get_viewport().get_camera_3d()
	if cam:
		_assign(cam)


func _assign(cam: Camera3D) -> void:
	var c := Vector2(cam.global_position.x, cam.global_position.z)
	var k: float = [0.55, 1.0, 1.5][density]
	var limit: int = [22, 42, POOL][density]
	var view := get_viewport().get_visible_rect().size
	var cand: Array = []
	for lvl in 5:
		var r: float = REACH[lvl] * k
		for i in terrain.places.in_rect(Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0), lvl):
			var e: Array = terrain.places.list[i]
			if int(e[4]) != lvl:
				continue
			var d := c.distance_to(Vector2(e[2], e[3]))
			if d > r or (density == 0 and lvl > 2):
				continue
			# Rang: Entfernung im Verhältnis zur Sichtweite; gezeigte Schilder bleiben bevorzugt
			cand.append([d / r + lvl * 0.12 - (0.12 if _shown.has(i) else 0.0), i])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var taken: Array[Rect2] = blockers.duplicate()
	var keep := {}
	var px := view.y / 900.0
	for q in cand:
		if keep.size() >= limit:
			break
		var e: Array = terrain.places.list[q[1]]
		var pos := _pos(e)
		if cam.is_position_behind(pos):
			continue
		var s := cam.unproject_position(pos)
		if s.x < -80.0 or s.y < -20.0 or s.x > view.x + 80.0 or s.y > view.y + 20.0:
			continue
		var w := (str(e[1]).length() * 8.6 + 18.0) * px
		var box := Rect2(s - Vector2(w * 0.5, 10.0 * px), Vector2(w, 20.0 * px))
		var free := true
		for t in taken:
			if t.intersects(box):
				free = false
				break
		if free:
			taken.append(box)
			keep[q[1]] = pos
	for i in _shown.keys():
		if not keep.has(i):
			(_shown[i] as Label3D).visible = false
			_pool.append(_shown[i])
			_shown.erase(i)
	for i in keep.keys():
		if _shown.has(i) or _pool.is_empty():
			continue
		var l: Label3D = _pool.pop_back()
		var e: Array = terrain.places.list[i]
		l.text = _text(e)
		l.modulate = Places.KINDS[e[0]][1]
		l.position = keep[i]
		l.visible = true
		_shown[i] = l


func _pos(e: Array) -> Vector3:
	return Vector3(e[2], terrain.height_at(e[2], e[3]) + float(Places.KINDS[e[0]][2]), e[3])


func _text(e: Array) -> String:
	match str(e[0]):
		"platz":
			return "✈ " + str(e[1])
		"mark":
			return "★ " + str(e[1])
		"tp":
			return "◎ " + str(e[1])
		"berg":
			return "▲ %s%s" % [e[1], ("  " + str(e[5])) if str(e[5]) != "" else ""]
	return str(e[1])
