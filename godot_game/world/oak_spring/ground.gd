@tool
extends Node2D

const Terrain = preload("res://world/oak_spring/terrain.gd")
const SURFACE = preload("res://world/oak_spring/surface.gdshader")
const LIGHT := [Color.WHITE, Color("#d7b59a"), Color("#899dbd")]
const MEADOW = preload("res://assets/p9_nature/terrain/natural_meadow.png")
const ROAD = preload("res://assets/p9_nature/terrain/used_dirt_road.png")
const WATER = preload("res://assets/p9_nature/terrain/deep_water.png")

var _terrain: Terrain
var _profile := 0
var _materials: Array[ShaderMaterial] = []
var _batches: Array[Dictionary] = []


func _ready() -> void:
	_terrain = Terrain.new()
	# The placements scene includes this mesh as an editor reference.
	if Engine.is_editor_hint() or get_parent().name != &"EditorReference":
		_build()


func configure_profiles(_directory: String) -> void:
	set_profile(0)


func reproject(pitch: int) -> void:
	if not _terrain.set_view_pitch(pitch):
		return
	for layer in get_children():
		remove_child(layer)
		layer.queue_free()
	_materials.clear()
	_build()
	set_profile(_profile)


func set_profile(index: int) -> void:
	_profile = index
	for ink in _materials:
		ink.set_shader_parameter("ambient", LIGHT[index])


func _build() -> void:
	var lawn := _batch(0)
	var step := 48
	var rim := 480
	var outside := _terrain.layout_size + Vector2(rim, rim)
	var grid_width := ceili((outside.x + rim) / step)
	var grid_height := ceili((outside.y + rim) / step)
	var previous := _lawn_row(-rim, outside.x, rim, step, grid_width)
	for row in range(1, grid_height + 1):
		var y := minf(row * step - rim, outside.y)
		var next := _lawn_row(y, outside.x, rim, step, grid_width)
		for column in grid_width:
			var right := column + 1
			lawn.vertices.append_array(PackedVector2Array([previous.vertices[column], previous.vertices[right],
				next.vertices[right], previous.vertices[column], next.vertices[right], next.vertices[column]]))
			lawn.coords.append_array(PackedVector2Array([previous.coords[column], previous.coords[right],
				next.coords[right], previous.coords[column], next.coords[right], next.coords[column]]))
			lawn.colors.append_array(PackedColorArray([previous.colors[column], previous.colors[right],
				next.colors[right], previous.colors[column], next.colors[right], next.colors[column]]))
		previous = next
	var tilled := _batch(1)
	for field in _terrain.layout.fields:
		var center := Vector2(field[0], field[1])
		var size := Vector2(field[2], field[3])
		var angle := float(field[4])
		for row in range(ceili(size.y / 12.0)):
			var y := -size.y * 0.5 + row * 12.0
			var half := size.x * 0.5 - absf(y) * 0.10
			var soil := Color("#776247")
			var ears := Color("#a19954").lerp(Color("#7e8446"), 0.5 + 0.5 * sin(float(row) * 2.1))
			_field_row(tilled, center, angle, y, half, 12.0, soil)
			_field_row(tilled, center, angle, y + 2.0, half - 4.0, 6.0, ears)
	var lanes := _batch(1)
	var tracks: Array[PackedVector2Array] = []
	for road in _terrain.layout.roads:
		var points := Terrain.smooth_line(road.points)
		tracks.append(points)
		_strip(lanes, points, float(road.width) * 0.5 + 10.0, Color("#858056"))
	for i in tracks.size():
		_strip(lanes, tracks[i], float(_terrain.layout.roads[i].width) * 0.5, Color("#ad9568"))
	var river := _terrain.river.duplicate()
	river.insert(0, Vector2(river[0].x, -rim))
	river.append(Vector2(river[-1].x, outside.y))
	var banks := _batch(1)
	_strip(banks, river, _terrain.river_half_width + 15.0, Color("#818568"), true)
	_strip(banks, Terrain.smooth_line(_terrain.layout.canal), 15, Color("#8a8863"))
	var channel := _batch(2)
	_strip(channel, river, _terrain.river_half_width, Color("#426b67"), true)
	_strip(channel, Terrain.smooth_line(_terrain.layout.canal), 8, Color("#4f7871"))
	var spans := _batch(1)
	for crossing in _terrain.layout.bridges:
		var y := float(crossing[0])
		var width := float(crossing[1])
		var x := _terrain.river_x(y)
		var length := _terrain.river_half_width + 24.0
		_rect(spans, Rect2(x - length - 3, y - width * 0.5 - 4, length * 2 + 6, width + 8), Color("#514737"))
		for board in range(ceili(length * 2 / 7.5)):
			var tone := Color("#b19870").lerp(Color("#886c4e"), 0.5 + 0.5 * sin(board * 2.3))
			_rect(spans, Rect2(x - length + board * 7.5, y - width * 0.5, 7, width), tone)
		_rect(spans, Rect2(x - length, y - width * 0.5 - 4, length * 2, 5), Color("#6c563b"))
		_rect(spans, Rect2(x - length, y + width * 0.5 - 1, length * 2, 5), Color("#6c563b"))
	for batch in _batches:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = batch.vertices
		arrays[Mesh.ARRAY_COLOR] = batch.colors
		arrays[Mesh.ARRAY_TEX_UV] = batch.coords
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var view := MeshInstance2D.new()
		view.mesh = mesh
		view.material = batch.ink
		add_child(view)
	_batches.clear()


func _lawn_row(y: float, right: float, rim: int, step: int, width: int) -> Dictionary:
	var row := {"vertices": PackedVector2Array(), "coords": PackedVector2Array(), "colors": PackedColorArray()}
	for column in range(width + 1):
		var point := Vector2(minf(column * step - rim, right), y)
		var projected := _terrain.project(point)
		row.vertices.append(projected)
		row.coords.append(point)
		row.colors.append(_grass(point))
	return row


func _grass(point: Vector2) -> Color:
	var shade := 0.48 + sin(point.x / 164.0) * 0.19 + sin((point.x + point.y) / 201.0) * 0.19 + cos(point.y / 117.0) * 0.13
	var rise := _terrain.height_at(point)
	var grass := Color("#666f43").lerp(Color("#9c9a59"), shade)
	var outside := point.distance_to(point.clamp(Vector2.ZERO, _terrain.layout_size))
	return grass.lerp(Color("#85836c"), smoothstep(1.2, 4.1, rise) * 0.73).darkened(smoothstep(0.0, 400.0, outside) * 0.22)


func _batch(kind: int) -> Dictionary:
	var ink := ShaderMaterial.new()
	ink.shader = SURFACE
	ink.set_shader_parameter("surface_kind", kind)
	ink.set_shader_parameter("meadow", MEADOW)
	ink.set_shader_parameter("road", ROAD)
	ink.set_shader_parameter("water", WATER)
	_materials.append(ink)
	var batch := {"vertices": PackedVector2Array(), "coords": PackedVector2Array(), "colors": PackedColorArray(), "ink": ink}
	_batches.append(batch)
	return batch


func _quad(batch: Dictionary, a: Vector2, b: Vector2, c: Vector2, d: Vector2, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var pa := _terrain.project(a)
	var pb := _terrain.project(b)
	var pc := _terrain.project(c)
	var pd := _terrain.project(d)
	batch.vertices.append_array(PackedVector2Array([pa, pb, pc, pa, pc, pd]))
	batch.coords.append_array(PackedVector2Array([a, b, c, a, c, d]))
	batch.colors.append_array(PackedColorArray([ca, cb, cc, ca, cc, cd]))


func _rect(batch: Dictionary, box: Rect2, ink: Color) -> void:
	_quad(batch, box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), ink, ink, ink, ink)


func _field_row(batch: Dictionary, center: Vector2, angle: float, y: float, half: float, width: float, tint: Color) -> void:
	for x in range(-roundi(half), roundi(half), 28):
		var right := minf(x + 28, half)
		_quad(batch, center + Vector2(x, y).rotated(angle), center + Vector2(right, y).rotated(angle),
			center + Vector2(right, y + width).rotated(angle), center + Vector2(x, y + width).rotated(angle),
			tint, tint, tint, tint)


func _strip(batch: Dictionary, points: PackedVector2Array, width: float, ink: Color, horizontal := false) -> void:
	var previous := Vector2.ZERO
	for i in points.size():
		var normal := Vector2.RIGHT if horizontal else points[maxi(0, i - 1)].direction_to(points[mini(i + 1, points.size() - 1)]).orthogonal()
		var offset := normal * width
		if i > 0:
			_quad(batch, points[i - 1] - previous, points[i - 1] + previous, points[i] + offset, points[i] - offset, ink, ink, ink, ink)
		previous = offset
