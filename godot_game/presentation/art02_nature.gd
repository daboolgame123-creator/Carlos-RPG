extends Node2D
## Grass and painted litter stay below the actors. Tree crowns share the
## existing foot sort and per-subject cover. Region terrain owns ground art.
const Layout = preload("res://presentation/art02_plant_layout.gd")
const Cover = preload("res://presentation/depth_cover.gd")
const FOLIAGE = preload("res://presentation/p8_bridge_foliage.gdshader")
const GRASS_SHADER = preload("res://presentation/art02_grass.gdshader")
const GRASS = preload("res://assets/art02_nature/grass.png")
const WIND_CROWNS = preload("res://assets/art03_terrain/wind_crowns.png")
const TREES := [
	preload("res://assets/art03_terrain/pine.png"),
	preload("res://assets/art02_nature/birch.png"),
	preload("res://assets/art02_nature/willow.png"),
	preload("res://assets/art03_terrain/scree_pine.png"),
]
const GROUND := {
	&"forest": preload("res://assets/art03_terrain/forest.png"),
	&"oak": preload("res://assets/art03_terrain/oak.png"),
	&"wind": preload("res://assets/art03_terrain/wind.png"),
	&"willow": preload("res://assets/art03_terrain/willow.png"),
	&"hollow": preload("res://assets/art03_terrain/hollow.png"),
}
const OAK_PERIMETER := [
	[preload("res://assets/art03_terrain/oak_south.png"), Vector2(-48, 576)],
]
const OAK_WEST_JOIN := preload("res://assets/regions/oak_west_join.png")

var covers: Array[Node2D] = []
var grass: MultiMeshInstance2D

func configure(id: StringName, terrain: Node2D, actors: Node2D, authored_bounds := Rect2()) -> void:
	name = "Nature" + str(id).capitalize()
	y_sort_enabled = true
	actors.add_child(self)
	position = actors.to_local(terrain.global_position)
	var map := terrain.get_node("Map") as Sprite2D
	map.texture = GROUND[id]
	if id == &"oak":
		for strip in OAK_PERIMETER:
			var margin := Sprite2D.new()
			margin.texture = strip[0]
			margin.position = strip[1]
			margin.centered = false
			margin.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			terrain.add_child(margin)
			terrain.move_child(margin, 0)
		var west_join := Sprite2D.new()
		west_join.name = "WestJoin"
		west_join.texture = OAK_WEST_JOIN
		west_join.centered = false
		west_join.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		terrain.add_child(west_join)
	_make_grass(Layout.GRASS[id], terrain)
	var idle_materials := {}
	for entry: Vector3i in Layout.TREES[id]:
		var foot := Vector2(entry.x, entry.y)
		if authored_bounds.has_point(foot):
			continue
		var seed := posmod(entry.x * 31 + entry.y * 17, 103)
		var species := 3 if entry.z == 0 and seed % 4 == 0 else entry.z
		var age := 0.76 + float(seed) * 0.0023
		if id == &"oak" or id == &"willow":
			age *= 0.88
		var texture: Texture2D
		var springiness := 1.45
		if id == &"wind":
			var crown := AtlasTexture.new()
			crown.atlas = WIND_CROWNS
			var cell := Vector2(entry.z % 8, floorf(float(entry.z) / 8.0))
			crown.region = Rect2(cell * Vector2(96,100), Vector2(96,100))
			crown.filter_clip = true
			texture = crown
			age = 1.0
		else:
			texture = TREES[species]
			springiness = [1.45, 1.8, 2.25, 1.6][species]
		var cover := Cover.new()
		cover.position = foot
		cover.scale = Vector2.ONE * age
		add_child(cover)
		cover.configure(texture, Vector2(48, 93), Rect2(-42,-90,84,70), true)
		cover.ink.shader = FOLIAGE
		cover.ink.set_shader_parameter("fade_area", Vector4(-42,-90,42,-20))
		cover.ink.set_shader_parameter("wind_shape", Vector3(27, 70, springiness))
		if not idle_materials.has(springiness):
			var idle := ShaderMaterial.new()
			idle.shader = FOLIAGE
			idle.set_shader_parameter("wind_shape", Vector3(27, 70, springiness))
			idle_materials[springiness] = idle
		cover.idle_ink = idle_materials[springiness]
		cover.sprite.material = cover.idle_ink
		if id != &"wind":
			cover.sprite.self_modulate = Color("#cdd5c2").lerp(Color("#fff1de"), float(seed) / 102.0)
		covers.append(cover)

func set_quality(tier: int) -> void:
	for cover in covers:
		cover.set_idle_static(tier == 0)

func _make_grass(entries: Array, parent: Node2D) -> void:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	# Three bands concentrate bending at the tips while leaving the base fixed.
	for row in [0.0, 0.38, 17.0 / 22.0, 1.0]:
		vertices.append(Vector2(-16.0, row * 22.0 - 17.0))
		vertices.append(Vector2(16.0, row * 22.0 - 17.0))
		uv.append(Vector2(0, row))
		uv.append(Vector2(1, row))
	for start in [0, 2, 4]:
		indices.append_array(PackedInt32Array([start,start+2,start+1,start+1,start+2,start+3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = entries.size()
	for index in entries.size():
		var point: Vector3i = entries[index]
		var size := float(point.z) * 0.01
		batch.set_instance_transform_2d(index, Transform2D(0.0, Vector2.ONE * size, 0.0, Vector2(point.x, point.y)))
		batch.set_instance_color(index, Color("#a4b49b").lerp(Color("#e6d8a8"), float(point.z % 23) / 22.0))
	grass = MultiMeshInstance2D.new()
	grass.multimesh = batch
	grass.texture = GRASS
	grass.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var material := ShaderMaterial.new()
	material.shader = GRASS_SHADER
	grass.material = material
	parent.add_child(grass)

func update_cover(observer: Node2D, subjects: Array[Dictionary], delta: float) -> float:
	var local := to_local(observer.global_position)
	var player_key := str(observer.get_instance_id())
	var head := observer.global_position - Vector2(0,19)
	var amount := 0.0
	for cover in covers:
		var offset: Vector2 = cover.position - local
		if absf(offset.x) > 390 or absf(offset.y) > 248:
			if not cover.slots.is_empty():
				cover.advance_subjects([], delta)
			continue
		cover.advance_subjects(subjects, delta)
		if cover.slots.has(player_key):
			amount = maxf(amount, 1.0 - cover.alpha_at(cover.to_local(head)))
	return clampf(amount / 0.7, 0.0, 1.0)
