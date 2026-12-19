extends "res://world_blockout/surface_stream.gd"

const WEST := Vector2i(13, 18)
const EAST := Vector2i(14, 18)
const SAMPLE_PATCHES := "res://world_blockout/nature_review/"

func _ready() -> void:
	super()
	_authored_paths[WEST] = SAMPLE_PATCHES + "chunk_13_18.tscn"
	_authored_paths[EAST] = SAMPLE_PATCHES + "chunk_14_18.tscn"
