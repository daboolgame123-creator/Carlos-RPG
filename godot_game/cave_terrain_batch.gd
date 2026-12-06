extends RefCounted
## Cache the exact opaque ground/wall primitives in original painter order.
## Two triangle arrays replace thousands of separate draw instructions.
## Wall grooves lie entirely inside their own tile and never overlap another
## tile, so draw them after the tile polygons but before any texture flecks.
## Geometry is not rasterized or downscaled. All lighting remains live.
var valid:=true
var _tiles:=PackedVector2Array()
var _tile_colors:=PackedColorArray()
var _tile_indices:=PackedInt32Array()
var _flecks:=PackedVector2Array()
var _fleck_colors:=PackedColorArray()
var _fleck_indices:=PackedInt32Array()
var _lines:=PackedVector2Array()
var _building_flecks:=false
var primitive_count:=0

func draw_rect(rect: Rect2,color: Color) -> void:
	_append(PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]),PackedInt32Array([0,1,2,0,2,3]),color)

func draw_colored_polygon(points: PackedVector2Array,color: Color) -> void:
	var indices:=Geometry2D.triangulate_polygon(points)
	if indices.is_empty():
		valid=false
		return
	_append(points,indices,color)

func draw_line(from: Vector2,to: Vector2,color: Color,width: float) -> void:
	# The only batched lines are the original muted wall grooves.
	if _building_flecks or color!=Color("#4e5850") or width!=2.0:
		valid=false
		return
	_lines.append(from)
	_lines.append(to)
	primitive_count+=1

func _append(points: PackedVector2Array,indices: PackedInt32Array,color: Color) -> void:
	if _building_flecks:
		var base:=_flecks.size()
		_flecks.append_array(points)
		for point in points: _fleck_colors.append(color)
		for index in indices: _fleck_indices.append(base+index)
	else:
		var base:=_tiles.size()
		_tiles.append_array(points)
		for point in points: _tile_colors.append(color)
		for index in indices: _tile_indices.append(base+index)
	primitive_count+=1

func finish_tiles() -> void:
	_building_flecks=true

func paint(item: Node2D) -> void:
	if not valid: return
	if not _tile_indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),_tile_indices,_tiles,_tile_colors)
	if not _lines.is_empty():
		item.draw_multiline(_lines,Color("#4e5850"),2.0)
	if not _fleck_indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item.get_canvas_item(),_fleck_indices,_flecks,_fleck_colors)
