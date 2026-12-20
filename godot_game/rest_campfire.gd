extends Node2D
## Presentation only. Spawned with the two existing rest regions; no collider,
## interaction target, save fields, clock changes or resources to import.

const FRAME_LENGTH := 0.12
# Keep the flame next to the rest anchor, not on the arriving character.
const VISUAL_OFFSET := Vector2(19, 0)
const TOP: Array[Vector2] = [Vector2(-3, -14), Vector2(-1, -17), Vector2(3, -15), Vector2(1, -13)]
static var _glow: GradientTexture2D
var frame := 0
var _age := 0.0
@onready var _light := PointLight2D.new()

func _ready() -> void:
	if _glow == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color("#ffffff77"), Color("#ffffff00")])
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.width = 64
		_glow.height = 64
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	_light.texture = _glow
	_light.position = VISUAL_OFFSET+Vector2(0, -5)
	_light.color = Color("#ffac63")
	_light.energy = 0.34
	_light.shadow_enabled = false
	add_child(_light)
	var visibility := VisibleOnScreenNotifier2D.new()
	visibility.rect = Rect2(VISUAL_OFFSET+Vector2(-34, -38), Vector2(68, 64))
	visibility.screen_entered.connect(set_process.bind(true))
	visibility.screen_exited.connect(set_process.bind(false))
	add_child(visibility)
	# Keep the initial pose visible; animate only campfires in view.
	set_process(false)

func _process(delta: float) -> void:
	_age += delta
	var next := floori(_age / FRAME_LENGTH) % TOP.size()
	if next == frame: return
	frame = next
	_light.energy = [0.32,0.36,0.34,0.31][frame]
	queue_redraw()

func _draw() -> void:
	draw_set_transform(VISUAL_OFFSET)
	draw_colored_polygon(PackedVector2Array([Vector2(-11, 0), Vector2(-7, -5),
		Vector2(7, -5), Vector2(11, 0), Vector2(7, 4), Vector2(-7, 4)]), Color("#544940"))
	for x in [-9, 6]:
		draw_rect(Rect2(x, 1, 4, 2), Color("#a29881"))
	draw_line(Vector2(-6, 1), Vector2(5, -4), Color("#6c412d"), 3)
	draw_line(Vector2(-5, -4), Vector2(6, 1), Color("#8b5737"), 3)
	var tip := TOP[frame]
	draw_colored_polygon(PackedVector2Array([Vector2(-5, -2), Vector2(-6, -7),
		Vector2(-4, -10), Vector2(-2, -7), tip, Vector2(4, -9), Vector2(6, -7),
		Vector2(5, -2), Vector2(0, 0)]), Color("#ff943d"))
	draw_colored_polygon(PackedVector2Array([Vector2(-3, -1), Vector2(-2, -6),
		Vector2(-1, -4), tip.lerp(Vector2(1, -2), 0.36), Vector2(3, -4),
		Vector2(2, -1)]), Color("#ffdc82"))
	draw_rect(Rect2(tip.x + (2 if frame % 2 == 0 else -3), tip.y - 3, 1, 1), Color("#ffd48b"))
	draw_rect(Rect2(-3+frame*2,-13-frame*2,1,1), Color(1.0,0.65,0.30,0.7-frame*0.13))
	draw_rect(Rect2(4-frame*2,-16-frame,1,1), Color(1.0,0.82,0.44,0.48-frame*0.08))
