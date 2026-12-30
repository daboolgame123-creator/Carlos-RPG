extends "../surface.gd"

const Design = preload("design.gd")
const Ground = preload("ground.gd")
const Nature = preload("nature.gd")

const Terrain = preload("terrain.gd")
const TerrainView = preload("terrain_view.gd")
var relief := Terrain.new()
const Water = preload("water.gd")
const WaterView = preload("water_view.gd")
var water := Water.new()
var design := Design.new()
var tiles := {}
var mounted := {}
var vegetation := {}

func _ready() -> void:
	var source := Design.FILE
	if "--river-sample" in OS.get_cmdline_user_args():
		preview_spawn = Vector2(28260,37285)
	if "--terrain-trial" in OS.get_cmdline_user_args():
		source = Terrain.TRIAL
		preview_spawn = Terrain.SPAWN
	if "--water-trial" in OS.get_cmdline_user_args():
		source = Water.TRIAL
		preview_spawn = Water.SPAWN
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview="):
			var values := arg.trim_prefix("--preview=").split(",")
			if values.size() == 3 and values[2].is_valid_int():
				preview_spawn = Vector2(values[0].to_float(), values[1].to_float())
				source = "user://pixel-preview-%s.json" % values[2]
	if design.read(source):
		Nature.warm_up(design.data.items)
		if source.begins_with("user://pixel-preview-"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(source))
		relief.load_state(design.data.get("terrain",{}))
		if not relief.blocks.is_empty():
			stream.plan.relief = relief
		if design.data.has("waters"):
			water.build(design.data.waters,relief,stream.plan)
			stream.plan.water = water
			var view := WaterView.new()
			add_child(view)
			view.configure(water)
			water.mount_colliders(self)
		tiles = Design.tile_index(design.data,relief)
		stream.activated.connect(_mount_environment)
		stream.deactivated.connect(_unmount_environment)
	else:
		push_error(design.error)
	super()
	_sync_height()

func step(direction: Vector2, sprint: bool, delta: float) -> void:
	super(direction,sprint,delta)
	_sync_height()

func _sync_height() -> void:
	if not relief.blocks.is_empty():
		player.set_meta(&"elevation",relief.height_at(player.position))
		player.z_index = relief.depth(player.position)
		for nature in vegetation.values():
			nature.reveal_player(player.position,player.z_index)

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
	if tiles[tile].has("blocks"):
		var view := TerrainView.new()
		layer.add_child(view)
		view.configure(relief,stream.plan.tile_bounds(tile),tiles[tile].blocks)
		relief.mount_walls(layer,stream.plan.tile_bounds(tile))
	var nature := Nature.new()
	nature.relief = stream.plan.relief
	vegetation[key] = nature
	nature.y_sort_enabled = true
	layer.add_child(nature)
	nature.configure(tiles[tile].items, true)

func _unmount_environment(key: StringName) -> void:
	if mounted.has(key):
		var layer: Node2D = mounted[key]
		stream.remove_child(layer)
		layer.queue_free()
		mounted.erase(key)
		vegetation.erase(key)
