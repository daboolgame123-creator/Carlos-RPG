extends Node2D
## Drive the approved 01R atlases from the real controller and wolf clocks.
const Terrain = preload("res://world/art_identity/terrain.gd")
const Combo = preload("res://sword_combo.gd")
const HERO = preload("res://world/art_identity/C-player.png")
const WOLF = preload("res://world/art_identity/C-wolf.png")
const TINTS := [Color(0.99, 0.99, 0.97), Color(1.03, 0.90, 0.74), Color(0.78, 0.86, 1.00)]
const WOLF_TINTS := [Color(1.05, 1.02, 0.97), Color(0.87, 0.93, 1), Color(1.09, 1.04, 0.86)]
const WOLF_SIZES := [1.03, 0.91, 0.96]

static var hero_poses: Dictionary
static var wolf_poses: Dictionary
var terrain: Terrain
var actor: CharacterBody2D
var wolf_index := -1
var light_profile := 0
var porch_fill := 0.0
var _sprite := Sprite2D.new()


func _ready() -> void:
	if hero_poses.is_empty():
		hero_poses = JSON.parse_string(FileAccess.get_file_as_string(Terrain.ROOT + "player_poses.json"))
		wolf_poses = JSON.parse_string(FileAccess.get_file_as_string(Terrain.ROOT + "wolf_poses.json"))
	_sprite.texture = HERO if wolf_index < 0 else WOLF
	_sprite.region_enabled = true
	_sprite.region_filter_clip_enabled = true
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_sprite)
	update_pose()


func update_pose() -> void:
	if not is_instance_valid(actor):
		return
	var hero := wolf_index < 0
	var poses := hero_poses if hero else wolf_poses
	var size: float = 1.0 if hero else WOLF_SIZES[wolf_index]
	var frame := 0
	if actor.moving:
		frame = 1 + int(actor.stride / 6.0) % 4
	var heading: Vector2 = actor.facing
	if hero:
		var pose: Dictionary = actor.render_combat_pose()
		frame = hero_frame(actor, pose, frame)
		heading = pose.get("aim", heading)
	elif actor.hp <= 0:
		frame = 9
	elif actor._warn_time > 0.0:
		frame = clampi(5 + int((1.0 - actor._warn_time / actor._warn_duration) * 3.0), 5, 7)
	elif actor.swing > 0.0:
		frame = int(poses.hit_frame)
	var row := (1 if heading.x >= 0.0 else 3) if absf(heading.x) >= absf(heading.y) else (2 if heading.y > 0.0 else 0)
	var cell := float(poses.cell)
	position = terrain.project(actor.global_position) - actor.global_position
	_sprite.region_rect = Rect2(frame * cell, row * cell, cell, cell)
	_sprite.scale = Vector2.ONE * Terrain.UNITS * float(poses.span) * size / cell
	_sprite.position.y = -float(poses.lift) * Terrain.UNITS * size
	var tint: Color = TINTS[light_profile]
	if not hero:
		tint *= WOLF_TINTS[wolf_index]
	tint = tint.lerp(Color(1.21, 1.03, 0.78), porch_fill)
	_sprite.modulate = tint.lerp(Color(1.52, 0.89, 0.69), 0.46) if actor.flash > 0.0 else tint
	queue_redraw()


# The temporary atlas has one preparation frame and four frames from
# contact through recovery. Read the same pose as the held weapon.
static func hero_frame(hero: CharacterBody2D, pose: Dictionary, gait_frame: int) -> int:
	if hero.dodging:
		return 10 + clampi(int(hero.roll_progress * 3.0), 0, 2)
	if pose.has("preparing"):
		return 5 if pose.preparing else _recovery_frame(pose.progress)
	if str(pose.action).begins_with("sword_combo_"):
		var contact := float(Combo.MOVES[hero._combo_move - 1].contact)
		var progress := float(pose.get("sweep_phase", pose.get("progress", 0.0)))
		if progress < contact:
			return 5
		return _recovery_frame((progress - contact) / (1.0 - contact))
	if pose.action == &"sword":
		var recovery: float = 1.0 - hero.swing / 0.24
		if hero.sword_time > 0.0:
			recovery = 1.0 - hero.sword_time / maxf(0.001, hero.sword_duration)
		return _recovery_frame(recovery)
	return gait_frame


static func _recovery_frame(progress: float) -> int:
	return 6 + clampi(int(progress * 4.0), 0, 3)


func _draw() -> void:
	if not is_instance_valid(actor):
		return
	var width: float = 7.0 if wolf_index < 0 else 15.2 * WOLF_SIZES[wolf_index]
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, Terrain.SIN_PITCH * 0.64))
	for radius in [width, width * 0.8, width * 0.55]:
		draw_circle(Vector2.ZERO, radius, Color(0.07, 0.10, 0.13, 0.13), true, -1, true)
	draw_set_transform(Vector2.ZERO)
	if wolf_index < 0 or actor.hp <= 0:
		return
	if actor._warn_time > 0.0:
		var from: Vector2 = actor.global_position
		var arc := PackedVector2Array()
		var half := acos(actor.warning_cone)
		for i in range(9):
			var along: Vector2 = actor._warn_aim.rotated(lerpf(-half, half, float(i) / 8.0))
			arc.append(terrain.project(from + along * actor.warning_range) - global_position)
		draw_polyline(arc, Color(1, 0.7, 0.29, 0.73), 1.25, true)
	if actor.hp < actor.max_hp:
		draw_rect(Rect2(-8, -24, 16, 2), Color("#352620"))
		draw_rect(Rect2(-8, -24, 16.0 * actor.hp / actor.max_hp, 2), Color("#db834e"))
