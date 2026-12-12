extends Node2D
## Art proof only. Origin is the mounted forest's existing map origin.
## No colliders, game coordinates, clocks, AI, or save fields are authored here.
const DepthCover = preload("res://presentation/depth_cover.gd")
const FOLIAGE = preload("res://presentation/p8_bridge_foliage.gdshader")
const FLOW = preload("res://presentation/p8_bridge_flow.gdshader")
const FLOOR = preload("res://assets/p8_bridge/bridge_floor.png")
const FLOW_MASK = preload("res://assets/p8_bridge/flow_mask.png")
const OAK = preload("res://assets/p8_bridge/oak.png")
const ALDER = preload("res://assets/p8_bridge/alder.png")
const STONE = preload("res://assets/p8_bridge/stone.png")
const LIGHT = preload("res://cave_interior.gd")
const START := Vector2(470,68)
const PATCH := Rect2(470,68,620,465)
const TREES := [
	Vector2(496,115),Vector2(536,223),Vector2(568,170),Vector2(625,247),Vector2(647,125),Vector2(877,179),
	Vector2(920,228),Vector2(949,139),Vector2(987,201),Vector2(1025,164),Vector2(1046,122),
	Vector2(554,504),Vector2(610,451),Vector2(655,365),Vector2(675,505),Vector2(891,425),Vector2(896,369),
	Vector2(930,465),Vector2(956,394),Vector2(999,422),Vector2(1036,371),Vector2(1092,439)]
const ROCKS := [Vector2(551,259),Vector2(953,344),Vector2(998,268)]
var ground: Node2D
var covers: Array[Node2D] = []
var lights: Array[PointLight2D] = []
var flow: ShaderMaterial
var art_time := 0.0
var accumulating := false

func configure(terrain: Node2D, sorted_actors: Node2D) -> void:
	assert(terrain != null and sorted_actors.y_sort_enabled)
	ground = Node2D.new()
	ground.name = "P8BridgeFloor"
	terrain.add_child(ground)
	sorted_actors.add_child(self)
	name = "P8BridgeArt"
	position = sorted_actors.to_local(terrain.global_position)
	y_sort_enabled = true
	_add_floor(FLOOR, null)
	flow = ShaderMaterial.new()
	flow.shader = FLOW
	_add_floor(FLOW_MASK, flow)
	for index in range(TREES.size()):
		var foot: Vector2 = TREES[index]
		var alder := (index % 3 != 1)
		var texture: Texture2D = ALDER if alder else OAK
		var pivot := Vector2(30,66) if alder else Vector2(45,77)
		var cover := DepthCover.new()
		cover.position = foot
		add_child(cover)
		var area := Rect2(-pivot.x,-pivot.y,pivot.x*2,pivot.y-24)
		cover.configure(texture,pivot,area)
		cover.ink.shader = FOLIAGE
		cover.ink.set_shader_parameter("fade_area",Vector4(area.position.x,area.position.y,area.end.x,area.end.y))
		cover.ink.set_shader_parameter("breeze_seed",coord_seed(foot))
		cover.advance_subjects([],0.0)
		_add_shadow(foot, 0.76 if alder else 1.0)
		covers.append(cover)
	for foot in ROCKS:
		var stone := Sprite2D.new()
		stone.texture = STONE
		stone.centered = false
		stone.offset = Vector2(-18,-16)
		stone.position = foot
		stone.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(stone)
	for point in [Vector2(672,252),Vector2(876,314)]:
		var light: PointLight2D = LIGHT.make_light(point, Color("#ffd092"),0.0,1.25)
		light.shadow_enabled = false
		add_child(light)
		lights.append(light)

func _add_floor(tex: Texture2D, mat: ShaderMaterial) -> void:
	var layer := Sprite2D.new()
	layer.texture = tex
	layer.position = START
	layer.centered = false
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.material = mat
	ground.add_child(layer)

func _add_shadow(foot: Vector2, size_factor: float) -> void:
	var shadow := Polygon2D.new()
	shadow.position = foot
	var shape := PackedVector2Array([Vector2(-14,0),Vector2(-11,-7),Vector2(2,-9),Vector2(18,-3),Vector2(41,5),Vector2(52,12),Vector2(44,19),Vector2(19,16),Vector2(-6,7)])
	for index in range(shape.size()):
		shape[index] = (shape[index] * size_factor).round()
	shadow.polygon = shape
	shadow.color = Color(0.055,0.08,0.059,0.26)
	ground.add_child(shadow)

func coord_seed(foot: Vector2) -> float:
	return fposmod(foot.x*0.17+foot.y*0.11,TAU)

func sample_subjects(actors: Node2D, observer: Node2D) -> Array[Dictionary]:
	var subjects: Array[Dictionary] = []
	for actor in actors.get_children():
		if not (actor is CharacterBody2D) or not actor.visible: continue
		var foot: Vector2 = actor.global_position
		if absf(foot.x-observer.global_position.x)>345 or absf(foot.y-observer.global_position.y)>213: continue
		subjects.append({"id":str(actor.get_instance_id()),"foot":foot,
			"center":foot-Vector2(0,16),"radius":20.0})
	return subjects

func update_art(observer: Node2D, light_phase: Color, delta: float) -> void:
	# Limit processing to the local camera band; the exact test art remains
	# on its existing streaming-region lifetime and is cleaned with the region.
	var local := to_local(observer.global_position)
	observer.use_bridge_figure(PATCH.has_point(local))
	if not PATCH.grow(350.0).has_point(local): return
	var approach := PATCH.grow(60.0).has_point(local)
	if approach:
		art_time += delta
		flow.set_shader_parameter("flow_time",art_time)
	for lamp in lights:
		lamp.energy = (1.0-light_phase.r)*0.88
	if not approach and not accumulating: return
	accumulating = approach
	var subjects := sample_subjects(get_parent(), observer) if approach else []
	for cover in covers:
		cover.ink.set_shader_parameter("breeze_time",art_time)
		cover.advance_subjects(subjects,delta)

func clear_art() -> void:
	if is_instance_valid(ground) and ground.get_parent()!=null:
		ground.get_parent().remove_child(ground)
		ground.queue_free()
	var parent := get_parent()
	if parent!=null: parent.remove_child(self)
	queue_free()
