extends "../surface.gd"

const Design = preload("design.gd")
const Ground = preload("ground.gd")
const Nature = preload("nature.gd")

var design := Design.new()
var tiles := {}
var mounted := {}

func _ready() -> void:
	var source := Design.FILE
	if "--river-sample" in OS.get_cmdline_user_args():
		preview_spawn = Vector2(28260,37285)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview="):
			var values := arg.trim_prefix("--preview=").split(",")
			if values.size() == 3 and values[2].is_valid_int():
				preview_spawn = Vector2(values[0].to_float(), values[1].to_float())
				source = "user://pixel-preview-%s.json" % values[2]
	if design.read(source):
		Nature.warm_up(design.data.items)
		if source != Design.FILE:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(source))
		tiles = Design.tile_index(design.data)
		stream.activated.connect(_mount_environment)
		stream.deactivated.connect(_unmount_environment)
	else:
		push_error(design.error)
	super()

func _mount_environment(key: StringName) -> void:
	var coord := String(key).split(":")
	var tile := Vector2i(int(coord[0]), int(coord[1]))
	if not tiles.has(tile):
		return
	var layer := Node2D.new()
	layer.y_sort_enabled = true
	stream.add_child(layer)
	mounted[key] = layer
	var ground := Ground.new()
	layer.add_child(ground)
	ground.configure(stream.plan, stream.plan.tile_bounds(tile), tiles[tile].strokes, Ground.neighbors(tiles,tile))
	var nature := Nature.new()
	nature.y_sort_enabled = true
	layer.add_child(nature)
	nature.configure(tiles[tile].items, true)

func _unmount_environment(key: StringName) -> void:
	if mounted.has(key):
		var layer: Node2D = mounted[key]
		stream.remove_child(layer)
		layer.queue_free()
		mounted.erase(key)
