class_name TaskEditor
extends Control
## Aufgabeneditor: Wendepunkte auf der Karte anklicken (rasten an den sichtbaren Wegpunkten
## ein) oder über das Suchfeld finden. Rechte Maustaste entfernt den nächsten Punkt, ziehen
## verschiebt ihn. Mausrad zoomt, mittlere Maustaste verschiebt die Karte.
## Start und Ziel liegen immer am Heimatflugplatz.

signal saved(def: Dictionary)
signal closed

const SNAP_PX := 16.0             ## Bildpunkte: so nah an einem Wegpunkt rastet der Punkt dort ein

var terrain: Terrain
var _tex: ImageTexture
var _tps: Array = []             ## [x, z, Name, Radius (m)]
var _sel := -1
var _drag := -1
var _map_rect := Rect2()
var _zoom := 1.0
var _center := Vector2.ZERO
var _pan := false
var _search: LineEdit
var _hits: ItemList
var _hit_ids := PackedInt32Array()
var _mark := Vector2.INF           ## gesuchter Ort, hervorgehoben
var _name: LineEdit
var _kind: OptionButton
var _min_time: SpinBox
var _radius: SpinBox
var _list: ItemList
var _info: Label
var _font: Font


func setup(t: Terrain) -> void:
	terrain = t
	_tex = ImageTexture.create_from_image(t.make_map_image())


func _ready() -> void:
	_font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var side := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.12, 0.95)
	sb.set_content_margin_all(14)
	side.add_theme_stylebox_override("panel", sb)
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -420
	add_child(side)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	side.add_child(vb)
	var title := Label.new()
	title.text = "Aufgabeneditor"
	title.add_theme_font_size_override("font_size", 24)
	vb.add_child(title)
	var help := Label.new()
	help.text = "Linksklick: Wendepunkt anhängen (rastet am Wegpunkt ein)\nZiehen: verschieben   Rechtsklick: entfernen\nMausrad: Zoom (mehr Orte)   Mittlere Taste: Karte schieben\nStart und Ziel: Heimatflugplatz"
	help.modulate = Color(0.8, 0.85, 0.9)
	help.add_theme_font_size_override("font_size", 13)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(help)
	_name = LineEdit.new()
	_name.placeholder_text = "Name der Aufgabe"
	_name.text = "Eigene Aufgabe"
	vb.add_child(_name)
	_kind = OptionButton.new()
	_kind.add_item("Racing (Wendepunkte, 500 m Zylinder)")
	_kind.add_item("Gebietsaufgabe (AAT)")
	_kind.item_selected.connect(func(_i: int) -> void: _refresh())
	vb.add_child(_kind)
	var hb := HBoxContainer.new()
	var l1 := Label.new()
	l1.text = "Mindestzeit (min)"
	hb.add_child(l1)
	_min_time = SpinBox.new()
	_min_time.min_value = 30
	_min_time.max_value = 360
	_min_time.step = 15
	_min_time.value = 150
	_min_time.value_changed.connect(func(_v: float) -> void: _refresh())
	hb.add_child(_min_time)
	vb.add_child(hb)
	var hb2 := HBoxContainer.new()
	var l2 := Label.new()
	l2.text = "Radius gewählter Punkt (km)"
	hb2.add_child(l2)
	_radius = SpinBox.new()
	_radius.min_value = 1
	_radius.max_value = 40
	_radius.value = 15
	_radius.value_changed.connect(func(v: float) -> void:
		if _sel >= 0 and _sel < _tps.size():
			_tps[_sel][3] = v * 1000.0
			_refresh())
	hb2.add_child(_radius)
	vb.add_child(hb2)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(0, 150)
	_list.item_selected.connect(func(i: int) -> void:
		_sel = i
		_radius.set_value_no_signal(float(_tps[i][3]) / 1000.0)
		queue_redraw())
	vb.add_child(_list)
	_search = LineEdit.new()
	_search.placeholder_text = "Wegpunkt suchen: Burg, Dorf, See, Kirche ..."
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_s: String) -> void: _add_hit(0))
	vb.add_child(_search)
	_hits = ItemList.new()
	_hits.custom_minimum_size = Vector2(0, 150)
	_hits.tooltip_text = "Klick: auf der Karte zeigen, Doppelklick oder Eingabe: als Wendepunkt anhängen"
	_hits.item_selected.connect(func(i: int) -> void: _show_hit(i))
	_hits.item_activated.connect(_add_hit)
	vb.add_child(_hits)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.modulate = Color(1.0, 0.9, 0.6)
	vb.add_child(_info)
	for b in [["Gewählten Punkt löschen", _delete_sel], ["Alle Punkte löschen", func() -> void:
				_tps.clear()
				_sel = -1
				_refresh()], ["Speichern und auswählen", _save], ["Zurück ohne Speichern", func() -> void: closed.emit()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		vb.add_child(btn)


## Vorhandene eigene Aufgabe laden (oder leer beginnen)
func edit(d: Dictionary) -> void:
	_tps = (d.get("tps", []) as Array).duplicate(true)
	_name.text = str(d.get("name", "Eigene Aufgabe"))
	_kind.select(1 if str(d.get("kind", "racing")) == "aat" else 0)
	_min_time.value = float(d.get("min_time", 9000.0)) / 60.0
	_sel = -1
	_refresh()


func current_def() -> Dictionary:
	return {"name": _name.text.strip_edges() if _name.text.strip_edges() != "" else "Eigene Aufgabe",
		"kind": "aat" if _kind.selected == 1 else "racing", "tps": _tps.duplicate(true), "min_time": _min_time.value * 60.0}


func _save() -> void:
	if _tps.is_empty():
		_info.text = "Mindestens einen Wendepunkt setzen."
		return
	var d := current_def()
	CustomTasks.store(d)
	saved.emit(d)


func _delete_sel() -> void:
	if _sel >= 0 and _sel < _tps.size():
		_tps.remove_at(_sel)
		_sel = -1
		_refresh()


func _refresh() -> void:
	_list.clear()
	for i in _tps.size():
		var tp: Array = _tps[i]
		_list.add_item("%d. %s%s" % [i + 1, tp[2], ("  (r %.0f km)" % (float(tp[3]) / 1000.0)) if _kind.selected == 1 else ""])
	var task := Task.from_def(terrain, current_def()) if not _tps.is_empty() else null
	if task:
		if task.is_aat():
			var dd := task.aat_distances()
			_info.text = "Strecke %.0f bis %.0f km, Mindestzeit %s" % [dd.x / 1000.0, dd.y / 1000.0, RaceManager.fmt_time(task.min_time)]
		else:
			_info.text = "Strecke %.0f km, %d Wendepunkte" % [task.total_distance() / 1000.0, _tps.size()]
	else:
		_info.text = "Noch keine Wendepunkte."
	queue_redraw()


# ------------------------------------------------------------------
# Karte
# ------------------------------------------------------------------

func _w2m(p: Vector2) -> Vector2:
	return _map_rect.get_center() + (p - _center) / _mpp()


func _m2w(m: Vector2) -> Vector2:
	return _center + (m - _map_rect.get_center()) * _mpp()


## Meter je Bildpunkt
func _mpp() -> float:
	return Terrain.SIZE / maxf(_map_rect.size.x, 1.0) / _zoom


func _set_view(center: Vector2, zoom: float) -> void:
	_zoom = clampf(zoom, 1.0, 32.0)
	var lim := Terrain.HALF - Terrain.HALF / _zoom
	_center = Vector2(clampf(center.x, -lim, lim), clampf(center.y, -lim, lim))
	queue_redraw()


# ---------------- Suche ----------------

func _on_search(text: String) -> void:
	_hits.clear()
	var h: Vector3 = terrain.airfields[0].pos
	_hit_ids = terrain.places.search(text, Vector2(h.x, h.z), 40)
	for i in _hit_ids:
		var e: Array = terrain.places.list[i]
		_hits.add_item("%s  (%.0f km)" % [terrain.places.title(i), Vector2(h.x, h.z).distance_to(Vector2(e[2], e[3])) / 1000.0])


func _show_hit(i: int) -> void:
	if i < 0 or i >= _hit_ids.size():
		return
	var e: Array = terrain.places.list[_hit_ids[i]]
	_mark = Vector2(e[2], e[3])
	_set_view(_mark, maxf(_zoom, 8.0))


func _add_hit(i: int) -> void:
	if i < 0 or i >= _hit_ids.size():
		return
	var e: Array = terrain.places.list[_hit_ids[i]]
	_tps.append([float(e[2]), float(e[3]), str(e[1]), _radius.value * 1000.0])
	_sel = _tps.size() - 1
	_show_hit(i)
	_refresh()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.06, 1.0))
	var side := minf(size.x - 440.0, size.y) - 20.0
	_map_rect = Rect2(Vector2(10.0, (size.y - side) * 0.5), Vector2(side, side))
	if _tex:
		var tz := _tex.get_size() / Terrain.SIZE
		var view := Rect2(_m2w(_map_rect.position), Vector2.ONE * Terrain.SIZE / _zoom)
		draw_texture_rect_region(_tex, _map_rect, Rect2((view.position + Vector2.ONE * Terrain.HALF) * tz, view.size * tz))
	if terrain == null:
		return
	var span := Vector2.ONE * Terrain.SIZE / _zoom
	terrain.places.draw_map(self, _font, Rect2(_center - span * 0.5, span), _map_rect, _mpp(), _w2m, 12)
	for af in terrain.airfields:
		var p := _w2m(Vector2(af.pos.x, af.pos.z))
		if not _map_rect.has_point(p):
			continue
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(0.1, 0.3, 0.9))
		if _zoom > 2.5:
			draw_string(_font, p + Vector2(6, -5), str(af.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.05, 0.15, 0.55))
	if _mark != Vector2.INF and _map_rect.has_point(_w2m(_mark)):
		draw_arc(_w2m(_mark), 14.0, 0, TAU, 32, Color(1.0, 0.35, 0.0), 3.0)
	var task := Task.from_def(terrain, current_def()) if not _tps.is_empty() else null
	if task:
		var prev := Vector2.INF
		for i in task.points.size():
			var p := _w2m(task.points[i].pos)
			if prev != Vector2.INF:
				draw_line(prev, p, Color(0.9, 0.1, 0.6), 2.0)
			prev = p
			if task.is_aat() and task.radii[i] > 0.0:
				draw_arc(p, task.radii[i] / _mpp(), 0, TAU, 48, Color(0.9, 0.1, 0.6, 0.6), 1.5)
		for i in _tps.size():
			var p := _w2m(Vector2(float(_tps[i][0]), float(_tps[i][1])))
			draw_circle(p, 7.0 if i == _sel else 5.0, Color(1.0, 0.9, 0.2) if i == _sel else Color(0.9, 0.1, 0.6))
			draw_string(_font, p + Vector2(8, -6), "%d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.1, 0.0, 0.1))
	var home := _w2m(Vector2(terrain.airfields[0].pos.x, terrain.airfields[0].pos.z))
	draw_circle(home, 6.0, Color(0.1, 0.8, 0.2))
	# was über den Kartenrand hinausragt, abdecken
	var dark := Color(0.03, 0.04, 0.06, 1.0)
	draw_rect(Rect2(0, 0, _map_rect.position.x, size.y), dark)
	draw_rect(Rect2(_map_rect.end.x, 0, size.x - _map_rect.end.x, size.y), dark)
	draw_rect(Rect2(0, 0, size.x, _map_rect.position.y), dark)
	draw_rect(Rect2(0, _map_rect.end.y, size.x, size.y - _map_rect.end.y), dark)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and _map_rect.has_point(ev.position):
		var w := _m2w(ev.position)
		var near := _nearest_tp(ev.position)
		if ev.button_index == MOUSE_BUTTON_LEFT:
			if near >= 0:
				_sel = near
				_drag = near
				_radius.set_value_no_signal(float(_tps[near][3]) / 1000.0)
			else:
				var snap := _snap(w)
				_tps.append([snap[0].x, snap[0].y, snap[1], _radius.value * 1000.0])
				_sel = _tps.size() - 1
				_drag = _sel
			_refresh()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_UP or ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			# Punkt unter dem Mauszeiger festhalten
			var z := clampf(_zoom * (1.35 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.35), 1.0, 32.0)
			_set_view(w + (_center - w) * (_zoom / z), z)
		elif ev.button_index == MOUSE_BUTTON_MIDDLE:
			_pan = true
		elif ev.button_index == MOUSE_BUTTON_RIGHT and near >= 0:
			_tps.remove_at(near)
			_sel = -1
			_refresh()
		accept_event()
	elif ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if _drag >= 0 and _drag < _tps.size():
			var p := Vector2(float(_tps[_drag][0]), float(_tps[_drag][1]))
			var snap := _snap(p)
			_tps[_drag] = [snap[0].x, snap[0].y, snap[1], _tps[_drag][3]]
			_refresh()
		_drag = -1
	elif ev is InputEventMouseButton and not ev.pressed and ev.button_index == MOUSE_BUTTON_MIDDLE:
		_pan = false
	elif ev is InputEventMouseMotion and _pan:
		_set_view(_center - ev.relative * _mpp(), _zoom)
	elif ev is InputEventMouseMotion and _drag >= 0 and _drag < _tps.size() and _map_rect.has_point(ev.position):
		var w := _m2w(ev.position)
		_tps[_drag][0] = w.x
		_tps[_drag][1] = w.y
		queue_redraw()


func _nearest_tp(m: Vector2) -> int:
	for i in _tps.size():
		if _w2m(Vector2(float(_tps[i][0]), float(_tps[i][1]))).distance_to(m) < 10.0:
			return i
	return -1


## Einrasten am nächsten sichtbaren Wegpunkt oder Flugplatz; sonst Punkt mit Nummer
func _snap(w: Vector2) -> Array:
	var best := w
	var bname := "WP %d" % (_tps.size() + 1)
	var bd := SNAP_PX * _mpp()
	for i in terrain.places.in_rect(Rect2(w - Vector2.ONE * bd, Vector2.ONE * bd * 2.0), maxi(Places.level_for(_mpp()), 1)):
		var e: Array = terrain.places.list[i]
		var p := Vector2(e[2], e[3])
		if p.distance_to(w) < bd:
			bd = p.distance_to(w)
			best = p
			bname = str(e[1])
	var lim := Terrain.HALF - 2000.0
	return [Vector2(clampf(best.x, -lim, lim), clampf(best.y, -lim, lim)), bname]
