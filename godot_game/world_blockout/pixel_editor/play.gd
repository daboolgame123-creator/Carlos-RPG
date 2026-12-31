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
const Atmos = preload("sky.gd")
var sky: ColorRect
var sky_region := "uninitialized"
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
	if "--sky-trial" in OS.get_cmdline_user_args():
		source = Atmos.Trial
		preview_spawn = Water.SPAWN
	if "--light-trial" in OS.get_cmdline_user_args():
		source = Atmos.LIGHT_TRIAL
		preview_spawn = Terrain.CENTER+Vector2(-592,326)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview="):
			var values := arg.trim_prefix("--preview=").split(",")
			if values.size() == 3 and values[2].is_valid_int():
				preview_spawn = Vector2(values[0].to_float(), values[1].to_float())
				source = "user://pixel-preview-%s.json" % values[2]
	if design.read(source):
		if design.data.has("sky"):
			sky = Atmos.new()
			sky.playing = true
			sky.clock.hours = design.data.sky.get("start",720)/60.
			var canvas := CanvasLayer.new()
			add_child(canvas)
			canvas.add_child(sky)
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
			if sky: sky.bind_water(view)
			water.mount_colliders(self)
		tiles = Design.tile_index(design.data,relief)
		stream.activated.connect(_mount_environment)
		stream.deactivated.connect(_unmount_environment)
	else:
		push_error(design.error)
	super()
	_sync_height()

func _process(_delta: float) -> void:
	if sky==null:
		return
	var region: String = stream.plan.region_at(player.position)
	if region!=sky_region:
		sky_region = region
		if Atmos.configured(design.data.sky,region):
			sky.set_profile(Atmos.resolve(design.data.sky,region),design.data.sky.get("lamps",[]),false,true)
		else:
			sky.disable(true)
	sky.fx.set_shader_parameter("actor",player.position)
	sky.frame(camera.get_screen_center_position(),get_viewport_rect().size/camera.zoom)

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
		if sky: sky.attach(view)
		view.configure(relief,stream.plan.tile_bounds(tile),tiles[tile].blocks)
		if sky: sky.field.cliffs(view)
		relief.mount_walls(layer,stream.plan.tile_bounds(tile))
	var nature := Nature.new()
	nature.sky = sky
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
