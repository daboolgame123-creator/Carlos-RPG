extends Control

signal place_chosen(id: StringName)
const Exploration = preload("res://exploration_ledger.gd")
const Cave = preload("res://cave_interior.gd")
const Appearance = preload("res://interface_appearance.gd")
var appearance := Appearance.new()

const PAD := Vector2(12, 23)
const LAND_COLORS: Array[Color] = [Color("#49634b"), Color("#365848"), Color("#606647")]
const FRAME := Color("#9c9362")
const GOLD := Color("#ebd292")
const INK := Color("#10271f")
const GRASS_INK := Color("#193d30")
const PALE := Color("#dce1c6")
const PLAYER := Color("#b8ed85")
const FOG := Color("#273c36")

var _regions: Array = []
var _places: Array = []
var _known: Dictionary[StringName, bool] = {}
var _label_lines: Array[TextLine] = []
var _compact_label_lines: Array[TextLine] = []
var _unknown_line := TextLine.new()
var _compact_unknown_line := TextLine.new()
var _narrow_unknown_line := TextLine.new()
var _grass: Array[PackedVector2Array] = []
var _cells: Dictionary = {}
var _progressive:=false
var _player := Vector2.ZERO
var _selected: StringName = &""
var _world := Rect2(0, 0, 1, 1)
var _surface_world := Rect2(0, 0, 1, 1)
var _interior := false
var _origin := PAD
var _zoom := 1.0
var _dragging := false
var _dragged := false
var _press_position := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	clip_contents = true


func configure(regions: Array, places: Array, font: Font) -> void:
	_regions = regions
	_places = places
	_label_lines.clear()
	_compact_label_lines.clear()
	_grass.clear()
	_unknown_line = _line("غير مستكشف", font)
	_compact_unknown_line = _line("غير مستكشف", font, 10)
	_narrow_unknown_line = _line("مجهول", font, 10)
	for region: Dictionary in _regions:
		var bounds: Rect2 = region["bounds"]
		_world = bounds if _label_lines.is_empty() else _world.merge(bounds)
		_label_lines.append(_line(region["name"], font))
		_compact_label_lines.append(_line(region.get("short_name", region["name"]), font, 10))
		var random := RandomNumberGenerator.new()
		random.seed = 917 + _label_lines.size()
		var dots := PackedVector2Array()
		for dot in (52 if legacy_cave_enabled else 0):
			dots.append(Vector2(random.randf_range(bounds.position.x + 25, bounds.end.x - 25),
				random.randf_range(bounds.position.y + 15, bounds.end.y - 15)))
		_grass.append(dots)
	_surface_world = _world
	fit_world()


func show_cells(cells: Dictionary) -> void:
	_cells=cells
	_progressive=true
	if is_visible_in_tree(): queue_redraw()

func _cover_unknown_area(bounds: Rect2) -> void:
	if not _progressive: return
	var cell:=Exploration.CELL
	for y in range(floori(bounds.position.y/cell),ceili(bounds.end.y/cell)):
		for x in range(floori(bounds.position.x/cell),ceili(bounds.end.x/cell)):
			if _cells.has("%d:%d" % [x,y]): continue
			var clipped:=Rect2(Vector2(x,y)*cell,Vector2.ONE*cell).intersection(bounds)
			var origin:=_from_world(clipped.position)
			draw_rect(Rect2(origin,_from_world(clipped.end)-origin),appearance.color(FOG))

func show_known(discovered: Dictionary[StringName, bool]) -> void:
	_known = discovered
	queue_redraw()


var legacy_cave_enabled := true

func show_player(position_in_world: Vector2) -> void:
	var inside := legacy_cave_enabled and Cave.contains(position_in_world)
	if _interior != inside:
		_interior = inside
		_world = Cave.BOUNDS if inside else _surface_world
		fit_world()
	if not _player.is_equal_approx(position_in_world):
		_player = position_in_world
		if is_visible_in_tree():
			queue_redraw()


func highlight(id: StringName) -> void:
	_selected = id
	queue_redraw()


func stop_drag() -> void:
	_dragging = false
	_dragged = false
	mouse_default_cursor_shape = Control.CURSOR_DRAG


func fit_world() -> void:
	_zoom = 1.0
	_origin = (size - _world.size * _scale()) * 0.5
	queue_redraw()


func zoom_by(factor: float, anchor: Vector2 = Vector2.INF) -> void:
	var next := clampf(_zoom * factor, 1.0, 3.5)
	var focus := size / 2.0 if anchor == Vector2.INF else anchor
	_origin = focus - (focus - _origin) * (next / _zoom)
	_zoom = next
	_clamp_origin()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(1.25, event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(0.8, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press_position = event.position
				_dragging = true
			else:
				if _dragging and not _dragged:
					_choose_near(event.position)
				stop_drag()
		accept_event()
	elif event is InputEventMouseMotion:
		if _dragging and event.position.distance_squared_to(_press_position) > 9:
			_origin += event.relative if _dragged else event.position - _press_position
			_dragged = true
			_clamp_origin()
			queue_redraw()
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not _dragging and _near_place(event.position) != &"" else Control.CURSOR_DRAG


func _choose_near(point: Vector2) -> void:
	var place := _near_place(point)
	if place != &"":
		place_chosen.emit(place)


func _near_place(point: Vector2) -> StringName:
	if _interior:
		if _known.has(Cave.SECRET_ID) and point.distance_squared_to(_from_world(Cave.SECRET_CHEST)) < 121: return Cave.SECRET_ID
		if _known.has(Cave.INSCRIPTION_ID) and point.distance_squared_to(_from_world(Cave.INSCRIPTION_POINT)) < 121: return Cave.INSCRIPTION_ID
		return Cave.REGION_ID if point.distance_squared_to(_from_world(Cave.EXIT_POINT)) < 121 else &""
	var nearest: StringName = &""
	var best := 121.0
	for place: Dictionary in _places:
		var id: StringName = place["id"]
		if not _known.has(id):
			continue
		var marker := _from_world(place["position"])
		var distance := point.distance_squared_to(marker)
		if distance < best:
			best = distance
			nearest = id
	return nearest


func _clamp_origin() -> void:
	var drawn := _world.size * _scale()
	_origin.x = (size.x - drawn.x) * 0.5 if drawn.x <= size.x - PAD.x * 2.0 else clampf(_origin.x, size.x - PAD.x - drawn.x, PAD.x)
	_origin.y = (size.y - drawn.y) * 0.5 if drawn.y <= size.y - PAD.y * 2.0 else clampf(_origin.y, size.y - PAD.y - drawn.y, PAD.y)
	_origin = _origin.round()

func _scale() -> Vector2:
	var available := size - PAD * 2.0
	return Vector2.ONE * minf(available.x / _world.size.x, available.y / _world.size.y) * _zoom

func _from_world(point: Vector2) -> Vector2:
	return (_origin + (point - _world.position) * _scale()).round()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), appearance.color(INK))
	if _interior:
		_draw_cave()
		return
	if _regions.is_empty():
		return

	for index: int in range(_regions.size()):
		var region: Dictionary = _regions[index]
		var bounds: Rect2 = region["bounds"]
		var first := _from_world(bounds.position)
		var last := _from_world(bounds.end)
		var known := _known.has(region["id"])
		var fill := appearance.color(LAND_COLORS[index % LAND_COLORS.size()] if known else FOG)
		draw_rect(Rect2(first, last - first), fill)
		draw_rect(Rect2(first, last - first), fill.lightened(0.25), false, 1.0)
		for point: Vector2 in _grass[index]:
			var pixel := _from_world(point)
			var dash_width := 3 if known else 2
			draw_rect(Rect2(pixel, Vector2(dash_width, 2)), fill.darkened(0.18))

	for region: Dictionary in _regions:
		if not _known.has(region["id"]):
			continue
		for waterway: PackedVector2Array in region.get("waterways", []):
			var water := PackedVector2Array()
			for point in waterway:
				water.append(_from_world(point))
			if water.size() >= 2:
				draw_polyline(water, appearance.color(Color("#79a7a4")), 4.0, true)
		for route: PackedVector2Array in region.get("roads", []):
			var path := PackedVector2Array()
			for point in route:
				path.append(_from_world(point))
			if path.size() >= 2:
				draw_polyline(path, appearance.color(GRASS_INK), 7.0)
				draw_polyline(path, appearance.color(Color("#b5a37a")), 3.0)

	for region in _regions:
		_cover_unknown_area(region.bounds)
	# Draw region labels *after* fog and roads. A known region may contain
	# only one revealed cell far from its name; fog must never cover the name.
	var reserved: Array[Rect2] = []
	for place: Dictionary in _places:
		if _known.has(place["id"]):
			var mark := _from_world(place["position"])
			var radius := 12.0 if place["id"] == _selected else 9.0
			reserved.append(Rect2(mark-Vector2.ONE*radius, Vector2.ONE*radius*2))
			_draw_place(mark, place["id"] == _selected)
	if _world.has_point(_player):
		var point := _from_world(_player)
		reserved.append(Rect2(point-Vector2(8, 8), Vector2(16, 16)))
		_diamond(point, 7.0, INK)
		_diamond(point, 5.0, appearance.color(PLAYER))
	for index in _regions.size():
		var region: Dictionary = _regions[index]
		var known := _known.has(region["id"])
		var choice := _choose_region_label(index, reserved)
		var line: TextLine = choice.line
		var box: Rect2 = choice.box
		if not box.has_area(): continue
		draw_rect(box, Color("#183129") if known else Color("#20322c"))
		draw_rect(box, FRAME.darkened(0.35), false, 1.0)
		_paint_text(line, Vector2(box.get_center().x, box.position.y + 2.0), appearance.color(PALE))

	draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), appearance.color(FRAME), false, 1.0)


func _choose_region_label(index: int, reserved: Array[Rect2]) -> Dictionary:
	var region: Dictionary = _regions[index]
	var known := _known.has(region.id)
	var line := _label_lines[index] if known else _unknown_line
	var box := _region_label_rect(region.bounds, line.get_size(), reserved)
	if not box.has_area():
		# Compact fallback keeps a complete name next to map/player markers.
		line = _compact_label_lines[index] if known else _compact_unknown_line
		box = _region_label_rect(region.bounds, line.get_size(), reserved, 6)
	if not known and not box.has_area():
		line = _narrow_unknown_line
		box = _region_label_rect(region.bounds, line.get_size(), reserved, 6)
	return {"line": line, "box": box}


func _region_label_rect(bounds: Rect2, text_size: Vector2, reserved: Array[Rect2], padding := 10) -> Rect2:
	var first := _from_world(bounds.position)
	var last := _from_world(bounds.end)
	var visible_bounds := Rect2(first, last-first).intersection(Rect2(Vector2.ONE, size-Vector2(2, 2)))
	var padded := text_size.ceil()+Vector2(padding, 4)
	if visible_bounds.size.x < padded.x+4 or visible_bounds.size.y < padded.y+4: return Rect2()
	var x_min := visible_bounds.position.x+2.0
	var x_max := visible_bounds.end.x-padded.x-2.0
	var y_min := visible_bounds.position.y+2.0
	var y_max := visible_bounds.end.y-padded.y-2.0
	for y in [y_min, y_max, (y_min+y_max)*0.5]:
		for x in [(x_min+x_max)*0.5, x_min, x_max]:
			var candidate := Rect2(Vector2(x,y).round(),padded)
			if not reserved.any(func(mark: Rect2) -> bool: return candidate.intersects(mark)):
				return candidate
	# If a zoomed edge is too crowded, keep its visible map markers usable.
	return Rect2()


func _draw_place(point: Vector2, selected: bool) -> void:
	if selected:
		_diamond(point, 11.0, appearance.color(GOLD))
	_diamond(point, 8.0, INK)
	_diamond(point, 6.0, appearance.color(GOLD))
	draw_rect(Rect2(point - Vector2(1.5, 1.5), Vector2(3, 3)), INK)

func _draw_cave() -> void:
	# Same canonical cells as the expanded terrain.
	var rooms: Array = Cave.FLOORS.duplicate()
	if _known.has(Cave.SECRET_ID): rooms.append_array(Cave.SECRET_FLOORS)
	for room in rooms:
		var start := _from_world(Cave.ORIGIN+Vector2(room.position*Cave.TILE))
		var end := _from_world(Cave.ORIGIN+Vector2(room.end*Cave.TILE))
		draw_rect(Rect2(start,end-start),Color("#85856c"))
	for rock in Cave.ROCKS:
		var start := _from_world(Cave.ORIGIN+Vector2(rock*Cave.TILE))
		draw_rect(Rect2(start,Vector2.ONE*Cave.TILE*_scale()),Color("#3b4b42"))
	_diamond(_from_world(Cave.ORIGIN+Cave.CENTRAL_CRYSTAL),3.0,Color("#82b8a5"))
	_cover_unknown_area(Cave.BOUNDS)
	_draw_place(_from_world(Cave.EXIT_POINT),_selected == Cave.REGION_ID)
	if _known.has(Cave.INSCRIPTION_ID):
		_draw_place(_from_world(Cave.INSCRIPTION_POINT),_selected == Cave.INSCRIPTION_ID)
	if _known.has(Cave.SECRET_ID):
		_draw_place(_from_world(Cave.SECRET_CHEST),_selected == Cave.SECRET_ID)
	_diamond(_from_world(_player),5.0,INK)
	_diamond(_from_world(_player),3.0,PLAYER)
	draw_rect(Rect2(Vector2(0.5,0.5),size-Vector2.ONE),FRAME,false,1)


func _diamond(point: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		point + Vector2(0, -radius), point + Vector2(radius, 0),
		point + Vector2(0, radius), point + Vector2(-radius, 0),
	]), color)


func _paint_text(line: TextLine, origin: Vector2, color: Color) -> void:
	line.draw(get_canvas_item(), (origin - Vector2(line.get_size().x * 0.5, 0)).round(), color)


func _line(value: String, font: Font, pixels := 12) -> TextLine:
	var line := TextLine.new()
	line.direction = TextServer.DIRECTION_RTL
	line.add_string(value, font, pixels)
	return line
