extends "res://world_blockout/nature_review/review.gd"

const VillageGround = preload("ground.gd")
const LocalGlow = preload("local_glow.gd")
const SAVE_PATH := "user://saves/tests/p9-village-review"
var village_shown := true
var _glow_patch_id := 0
var _local_glows: Array[LocalGlow] = []

func _review_save_path() -> String:
	return SAVE_PATH

func _review_spawn() -> Vector2:
	return stream.plan.site_position("oak")+Vector2(0,40)

func _ready() -> void:
	super()
	var terrain := VillageGround.new()
	add_child(terrain)
	terrain.configure(stream.plan)

func _process(delta: float) -> void:
	super(delta)
	for element in get_tree().get_nodes_in_group("p9_village_drive"):
		element.present(player.global_position,light.color,delta)
	for element in get_tree().get_nodes_in_group("lab04c_lamp"):
		element.set_daylight(light.color)
	_update_fixture_glows()


func _update_fixture_glows() -> void:
	var patch: Node2D = stream._oak_patch
	var patch_id := patch.get_instance_id() if is_instance_valid(patch) else 0
	if patch_id != _glow_patch_id:
		_glow_patch_id = patch_id
		_local_glows.clear()
		if patch_id != 0:
			for candidate in patch.find_children("*", "PointLight2D", true, false):
				var source := candidate as PointLight2D
				var fixture := source.get_parent()
				if not (fixture.is_in_group("lab04c_lamp") or fixture.get_script() == preload("res://rest_campfire.gd")):
					continue
				if not source.visible or source.texture == null or source.shadow_enabled or source.blend_mode != Light2D.BLEND_MODE_ADD:
					continue
				var glow := LocalGlow.new()
				glow.name = "LocalGlow"
				glow.configure(source)
				fixture.add_child(glow)
				_local_glows.append(glow)
	var use_sprite := quality != Quality.FULL
	for glow in _local_glows:
		if is_instance_valid(glow):
			glow.present(use_sprite)

func interact() -> bool:
	if developer_mode or _map.visible:
		return false
	var nearest: Node2D
	var distance := 52.0
	for candidate in get_tree().get_nodes_in_group("lab04c_gate"):
		var gap: float = candidate.global_position.distance_to(player.global_position)
		if gap < distance:
			distance = gap
			nearest = candidate
	if nearest:
		nearest.toggle(player.global_position)
		return true
	return super()
