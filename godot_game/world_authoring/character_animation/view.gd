extends Node2D
## Visual-only view of the existing actor. Each cell is a complete drawing.
const WALK = preload("walk.png")
const IDLE = preload("idle.png")
const CELL := Vector2i(64, 96)
const ORIGIN := Vector2(32, 72)
const TRAVEL := [32.0, 38.4, 38.4, 32.0]
const FRAMES := 8
const SOURCE_SCALE := 0.5
const Ink = preload("res://presentation/p8b2_actor_art.gd")

var phase := 0.0
var row := 0
var frame_index := 0
var walking := false
var breath := 0.0
var sprite := Sprite2D.new()

func _ready() -> void:
	sprite.centered = false
	sprite.offset = -ORIGIN
	sprite.scale = Vector2.ONE * SOURCE_SCALE
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	show_frame(false, 0)

static func direction_row(direction: Vector2, previous: int) -> int:
	if direction.is_zero_approx():
		return previous
	var horizontal := absf(direction.x)
	var vertical := absf(direction.y)
	# Keep the current axis inside the diagonal band to avoid visual flipping.
	if horizontal > vertical * 1.15 or (horizontal >= vertical / 1.15 and previous in [1, 2]):
		return 2 if direction.x > 0 else 1
	return 0 if direction.y > 0 else 3

func animate(travel: Vector2, facing: Vector2, delta: float, mode: int, speed: float) -> void:
	row = direction_row(facing, row)
	if mode == 2:
		travel = facing * speed * delta
	if mode == 1:
		travel = Vector2.ZERO
	if travel.length() > 0.04:
		# Travel after move_and_slide, including blocked axes and wall glancing.
		phase = fposmod(phase + travel.length() / TRAVEL[row], 1.0)
		breath = 0.0
		show_frame(true, floori(phase * FRAMES))
		return
	if walking:
		phase = 0.0
	breath = fposmod(breath + delta, 2.8)
	var idle_order := [0, 1, 2, 1]
	show_frame(false, idle_order[mini(3, floori(breath / 0.7))])

func show_frame(is_walking: bool, index: int) -> void:
	walking = is_walking
	frame_index = index
	var sheet := WALK if walking else IDLE
	if sprite.texture != sheet:
		sprite.texture = sheet
	sprite.region_rect = Rect2(Vector2(index * CELL.x, row * CELL.y), Vector2(CELL))

func light(night: bool) -> void:
	sprite.self_modulate = Ink.visibility_tint(float(night), 0.0)
