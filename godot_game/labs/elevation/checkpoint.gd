extends RefCounted

const Store = preload("res://save_store.gd")
const KIND := "p9-elevation-01"
const DIRECTORY := "user://saves/tests/p9-elevation-01"


static func store(directory := DIRECTORY) -> RefCounted:
	return Store.new(validate, directory)


static func data(point: Vector2, floor_id: int) -> Dictionary:
	return {"kind": KIND, "player_position": point, "elevation": floor_id}


static func validate(state: Dictionary) -> Dictionary:
	var point: Variant = state.get("player_position")
	var floor_id: Variant = state.get("elevation", 0)
	var valid: bool = state.get("kind") == KIND and point is Vector2 and point.is_finite() \
		and floor_id is int and floor_id in [0, 1]
	return {"ok": valid, "error": "" if valid else "ELEVATION_CHECKPOINT_INVALID"}