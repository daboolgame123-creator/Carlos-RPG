extends Node2D
## Oak Spring only. The controller owns the clock, the collision and the hit.
const PixelActor = preload("res://presentation/p8b2_actor_art.gd")
const PixelPalette = preload("res://world/oak_spring/pixel_environment.gd")

var terrain: RefCounted
var actor: CharacterBody2D
var wolf_index := -1
var light_profile := 0
var porch_fill := 0.0
var character_scale := 1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if wolf_index < 0:
		actor.authored_figure = false
		actor.use_bridge_figure(true)
		actor.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func update_pose() -> void:
	if not is_instance_valid(actor):
		return
	position = terrain.project(actor.global_position) - actor.global_position
	actor.set_projected_feedback(position)
	var tint: Color = PixelPalette.LIGHT[light_profile].lerp(Color("#f9d9ab"), porch_fill)
	if wolf_index < 0:
		actor.set_projected_pixel_view(position, character_scale, tint)
	else:
		modulate = tint
		queue_redraw()


func _draw() -> void:
	if wolf_index < 0 or not is_instance_valid(actor):
		return
	draw_rect(Rect2(-12, -2, 24, 4), Color("#18241f66"))
	var direction: Vector2 = actor.facing
	var row: int = PixelActor.row_for_stride(actor.moving, actor.velocity.length() >= 124.0, actor.stride)
	if actor.hp <= 0:
		row = 19
	elif actor._warn_time > 0.0:
		direction = actor._warn_aim
		row = PixelActor.wolf_row({"phase": &"prepare",
			"amount": 1.0 - 0.5 * actor._warn_time / maxf(actor._warn_duration, 0.001)}, false, 0.0, 0.0)
	elif actor.swing > 0.0:
		row = PixelActor.wolf_row({"phase": &"strike", "amount": clampf(actor.swing / 0.24, 0.0, 1.0)}, false, 0.0, 0.0)
	var tint := Color("#fbc998") if actor._warn_time > 0.0 else Color.WHITE
	if actor.hp <= 0:
		tint.a = 0.65
	elif actor.flash > 0.0:
		tint = Color("#ffd0b4")
	PixelActor.frame(self, PixelActor.WOLF, PixelActor.bearing(direction), row, tint)
	if actor.hp > 0 and actor.hp < actor.max_hp:
		draw_rect(Rect2(-8, -30, 16, 2), Color("#352620"))
		draw_rect(Rect2(-8, -30, 16.0 * actor.hp / actor.max_hp, 2), Color("#db834e"))
