@tool
extends "res://world_authoring/authored_patch.gd"

@export var world_origin := Vector2.ZERO
@export var preview_at := Vector2.ZERO

func _ready() -> void:
	super()
	if not Engine.is_editor_hint():
		_launch_preview.call_deferred()

func _launch_preview() -> void:
	var tree := get_tree()
	if tree.current_scene != self:
		return
	var surface: Node2D = load("res://world_blockout/surface.tscn").instantiate()
	surface.preview_spawn = world_origin + preview_at
	tree.root.remove_child(self)
	tree.root.add_child(surface)
	tree.current_scene = surface
	queue_free()
