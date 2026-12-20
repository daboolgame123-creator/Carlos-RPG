extends "res://world_blockout/nature_review/review.gd"

const VillageGround = preload("ground.gd")
const SAVE_PATH := "user://saves/tests/p9-village-review"
var village_shown := true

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
