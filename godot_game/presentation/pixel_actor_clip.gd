extends RefCounted
## Shared 2D atlas playback. Pure selection and drawing: no timeline ownership,
## transforms/collisions, hit events, save data, AI, animation state or resources.

static func bearing(direction: Vector2) -> int:
	if not direction.is_finite() or direction.is_zero_approx(): return 0
	return posmod(roundi(atan2(direction.x,direction.y)/(PI/4.0)),8)

static func phase_index(unit_progress: float, frame_count: int) -> int:
	if frame_count<=1 or not is_finite(unit_progress): return 0
	return clampi(floori(clampf(unit_progress,0.0,1.0)*frame_count),0,frame_count-1)

static func frame(a: Node2D, atlas: Texture2D, col: int, row: int, cell: Vector2, origin: Vector2, tint := Color.WHITE) -> void:
	a.draw_texture_rect_region(atlas,Rect2(-origin,cell),Rect2(Vector2(col,row)*cell,cell),tint)
