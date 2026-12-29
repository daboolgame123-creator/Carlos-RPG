@tool
extends "res://world/art_identity/terrain.gd"

const LAYOUT := "res://world/oak_spring/layout.json"

const VIEW_PITCHES := [40, 52]

var view_pitch := 40
var _view_depth := SIN_PITCH
var _height_scale := COS_PITCH * UNITS

var layout_size := Vector2.ZERO
var river := PackedVector2Array()
var river_half_width := 0.0


func _init(definition: Resource = null) -> void:
	super(definition)
	layout = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT))
	layout_size = Vector2(layout.size[0], layout.size[1])
	bounds = Rect2(Vector2.ZERO, layout_size) if definition == null else definition.bounds
	origin = bounds.get_center()
	river = smooth_line(layout.river)
	river_half_width = float(layout.river_width) * 0.5


func uses_pixel_art() -> bool:
	return true


func view_depth() -> float:
	return _view_depth


func set_view_pitch(pitch: int) -> bool:
	if pitch == view_pitch or pitch not in VIEW_PITCHES:
		return false
	view_pitch = pitch
	_view_depth = sin(deg_to_rad(pitch))
	_height_scale = cos(deg_to_rad(pitch)) * UNITS
	return true


func project(point: Vector2, height_offset := 0.0) -> Vector2:
	var y := origin.y + (point.y - origin.y) * _view_depth
	return Vector2(point.x, y - (height_at(point) + height_offset) * _height_scale)


func has_samples() -> bool:
	return bounds.size == layout_size and river.size() > 2


static func smooth_line(points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in range(points.size() - 1):
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		var p := Vector2(points[maxi(0, i - 1)][0], points[maxi(0, i - 1)][1])
		var q := Vector2(points[mini(i + 2, points.size() - 1)][0], points[mini(i + 2, points.size() - 1)][1])
		var slices := maxi(1, ceili(a.distance_to(b) / 24.0))
		for j in slices:
			result.append(a.cubic_interpolate(b, p, q, float(j) / slices))
	var last: Array = points.back()
	result.append(Vector2(last[0], last[1]))
	return result


func river_x(y: float) -> float:
	var lo := 0
	var hi := river.size() - 1
	while hi - lo > 1:
		var mid := (hi + lo) >> 1
		if river[mid].y < y:
			lo = mid
		else:
			hi = mid
	var a := river[lo]
	var b := river[hi]
	return lerpf(a.x, b.x, clampf(inverse_lerp(a.y, b.y, y), 0.0, 1.0))


func water_at(p: Vector2, clearance := 0.0) -> bool:
	if absf(p.x - river_x(p.y)) >= river_half_width - 7.0 + clearance:
		return false
	for bridge in layout.bridges:
		if absf(p.y - float(bridge[0])) <= float(bridge[1]) * 0.5 - clearance:
			return false
	return true


func height_at(point: Vector2) -> float:
	var p := point - bounds.position
	var height := 0.23 * sin(p.x / 160.0) * sin(p.y / 221.0)
	for hill in layout.hills:
		var delta := (p - Vector2(hill[0], hill[1])) / Vector2(hill[2], hill[3])
		height += float(hill[4]) * (1.0 - smoothstep(0.12, 1.0, delta.length()))
	var bank := absf(p.x - river_x(p.y))
	return height * smoothstep(river_half_width, river_half_width + 75.0, bank)


func unproject(visual: Vector2, height_offset := 0.0) -> Vector2:
	# This layout has continuous monotonic projection along Y. Search the
	# visible column directly so pointer aiming costs the same at either edge.
	var x := clampf(visual.x, bounds.position.x, bounds.end.x)
	var low := bounds.position.y
	var high := bounds.end.y
	for iteration in 16:
		var middle := (low + high) * 0.5
		if project(Vector2(x, middle), height_offset).y < visual.y:
			low = middle
		else:
			high = middle
	return Vector2(x, (low + high) * 0.5)


func clear_walk(from: Vector2, to: Vector2) -> bool:
	if not contains(to):
		return false
	var local := bounds.position
	var steps := maxi(1, ceili(from.distance_to(to) / PROBE_STEP))
	# A body already in water can be relocated to dry ground on resume.
	if water_at(from - local):
		return not water_at(to - local) and from.distance_to(to) <= 90.0
	for i in range(1, steps + 1):
		if water_at(from.lerp(to, float(i) / steps) - local):
			return false
	return true


func clear_placement(point: Vector2, radius: float) -> bool:
	return not water_at(point - bounds.position, radius) and super(point, radius)
