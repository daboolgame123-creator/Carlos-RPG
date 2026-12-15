extends Node2D
## Art proof only. Origin is the mounted forest's existing map origin.
## No colliders, game coordinates, clocks, AI, or save fields are authored here.
const Monster = preload("res://monster_actor.gd")
const DepthCover = preload("res://presentation/depth_cover.gd")
const FOLIAGE = preload("res://presentation/p8_bridge_foliage.gdshader")
const Water = preload("res://presentation/art01_water.gd")
const FLOOR = preload("res://assets/p8r_landscape/forest.png")
const OAK = preload("res://assets/p8_bridge/oak.png")
const ALDER = preload("res://assets/p8_bridge/alder.png")
const STONE = preload("res://assets/p8_bridge/stone.png")
const ARCH = preload("res://assets/p8_bridge/ruins_arch.png")
const LIGHT = preload("res://cave_interior.gd")
const START := Vector2(316,0)
const PATCH := Rect2(316,0,1092,576)
const ARCH_FOOT := Vector2(500,417)
const TREES := [
	Vector2(496,115),Vector2(536,223),Vector2(568,170),Vector2(625,247),Vector2(647,125),Vector2(877,179),
	Vector2(920,228),Vector2(949,139),Vector2(987,201),Vector2(1025,164),Vector2(1046,122),
	Vector2(554,504),Vector2(610,451),Vector2(655,365),Vector2(675,505),Vector2(891,425),Vector2(896,369),
	Vector2(930,465),Vector2(956,394),Vector2(999,422),Vector2(1036,371),Vector2(1092,439),
	Vector2(401,232),Vector2(424,161),Vector2(463,195),Vector2(379,391),Vector2(414,462),
	Vector2(1242,102),Vector2(1277,169),Vector2(1329,230),Vector2(1169,403),Vector2(1217,466),Vector2(1246,389),Vector2(1368,389),
	Vector2(449,82),Vector2(491,74),Vector2(533,79),Vector2(995,65),Vector2(1037,79),Vector2(1121,75),Vector2(1205,71),Vector2(1289,66),
	Vector2(414,515),Vector2(456,547),Vector2(540,544),Vector2(582,544),Vector2(960,509),Vector2(1002,530),Vector2(1044,518),
	Vector2(1086,509),Vector2(1128,509),Vector2(1170,527),Vector2(1212,538),Vector2(1254,526),Vector2(1296,536),Vector2(1338,508)]
const ROCKS := [Vector2(358,266),Vector2(419,355),Vector2(551,259),Vector2(953,344),Vector2(998,268),Vector2(1168,351),Vector2(1371,261)]
var ground: Node2D
var covers: Array[Node2D] = []
var lights: Array[PointLight2D] = []
var river: Node2D
var spring: Node2D
var decorative_motion := true
var decorative_profile := 2
var arch_cover: Node2D
var accumulating := false

func configure(terrain: Node2D, sorted_actors: Node2D, baked_floor := false, authored_bounds := Rect2()) -> void:
	assert(terrain != null and sorted_actors.y_sort_enabled)
	ground = Node2D.new()
	ground.name = "P8BridgeFloor"
	terrain.add_child(ground)
	sorted_actors.add_child(self)
	name = "P8BridgeArt"
	position = sorted_actors.to_local(terrain.global_position)
	y_sort_enabled = true
	if not baked_floor:
		_add_floor(FLOOR, null)
	river = Water.new()
	ground.add_child(river)
	river.configure(&"river")
	spring = Water.new()
	ground.add_child(spring)
	spring.configure(&"spring")
	var idle_materials: Array[ShaderMaterial] = []
	for shape in [Vector3(28, 59, 1.45), Vector3(28, 70, 1.7)]:
		var idle := ShaderMaterial.new()
		idle.shader = FOLIAGE
		idle.set_shader_parameter("wind_shape", shape)
		idle_materials.append(idle)
	for index in range(TREES.size()):
		var foot: Vector2 = TREES[index]
		if authored_bounds.has_point(foot):
			continue
		var alder := (index % 3 != 1)
		var texture: Texture2D = ALDER if alder else OAK
		var pivot := Vector2(30,66) if alder else Vector2(45,77)
		var cover := DepthCover.new()
		cover.position = foot
		add_child(cover)
		var area := Rect2(-pivot.x,-pivot.y,pivot.x*2,pivot.y-24)
		cover.configure(texture,pivot,area,true)
		# Retain the original feet and colliders. Nearby groves alternate
		# younger, cooler saplings and broader sunlit crowns.
		var age := 0.91+0.16*absf(sin(coord_seed(foot)*2.6))
		cover.scale = Vector2(age,age)
		cover.sprite.self_modulate = Color("#c1c5aa").lerp(Color("#fff3d9"),absf(cos(coord_seed(foot))))
		cover.ink.shader = FOLIAGE
		cover.ink.set_shader_parameter("fade_area",Vector4(area.position.x,area.position.y,area.end.x,area.end.y))
		cover.ink.set_shader_parameter("wind_shape",Vector3(28, pivot.y - 7, 1.45 if alder else 1.7))
		cover.idle_ink = idle_materials[0 if alder else 1]
		cover.sprite.material = cover.idle_ink
		cover.advance_subjects([],0.0)
		covers.append(cover)
	for foot in ROCKS:
		if authored_bounds.has_point(foot):
			continue
		var stone := Sprite2D.new()
		stone.texture = STONE
		stone.centered = false
		stone.offset = Vector2(-18,-16)
		stone.scale = Vector2.ONE*(0.92+0.17*absf(sin(coord_seed(foot))))
		stone.self_modulate = Color("#c9cfbc").lerp(Color.WHITE,absf(cos(coord_seed(foot))))
		stone.position = foot
		stone.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(stone)
	arch_cover = DepthCover.new()
	arch_cover.name = "ExistingRuinsArch"
	arch_cover.position = ARCH_FOOT
	add_child(arch_cover)
	# Y-sort remains on the original ground footprint. The masonry above
	# the two existing solid pillars does not add any collision itself.
	arch_cover.configure(ARCH,Vector2(70,104),Rect2(-65,-104,132,80))
	for point in [Vector2(672,252),Vector2(876,314)]:
		var light: PointLight2D = LIGHT.make_light(point, Color("#ffd092"),0.0,1.25)
		light.shadow_enabled = false
		add_child(light)
		lights.append(light)
	_apply_decorative_profile()

func _add_floor(tex: Texture2D, mat: ShaderMaterial) -> Sprite2D:
	var layer := Sprite2D.new()
	layer.texture = tex
	layer.position = START
	layer.centered = false
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.material = mat
	ground.add_child(layer)
	return layer

func coord_seed(foot: Vector2) -> float:
	return fposmod(foot.x*0.17+foot.y*0.11,TAU)

static func sample_subjects(actors: Node2D, observer: Node2D) -> Array[Dictionary]:
	var subjects: Array[Dictionary] = []
	for actor in actors.get_children():
		if not (actor is CharacterBody2D) or not actor.visible: continue
		var foot: Vector2 = actor.global_position
		if absf(foot.x-observer.global_position.x)>345 or absf(foot.y-observer.global_position.y)>213: continue
		var subject := {"id":str(actor.get_instance_id()),"foot":foot,
			"center":foot-Vector2(0,16),"radius":20.0}
		if actor is Monster and actor.kind == &"wolf" and actor.hp > 0 and actor.uses_classic_creature_art():
			subject.wolf = actor
		subjects.append(subject)
	return subjects

func update_art(observer: Node2D, light_phase: Color, delta: float, nearby_subjects = null) -> void:
	river.advance(observer.global_position, light_phase, delta)
	spring.advance(observer.global_position, light_phase, delta)
	# Limit processing to the local camera band; the exact test art remains
	# on its existing streaming-region lifetime and is cleaned with the region.
	var local := to_local(observer.global_position)
	if not PATCH.grow(350.0).has_point(local): return
	var approach := PATCH.grow(60.0).has_point(local)
	for lamp in lights:
		lamp.energy = (1.0-light_phase.r)*0.88
	if not approach and not accumulating: return
	accumulating = approach
	var subjects: Array[Dictionary] = []
	if approach:
		subjects = nearby_subjects if nearby_subjects != null else sample_subjects(get_parent(), observer)
	for cover in covers:
		# Trees outside the current view need no phase/uniform work. Never
		# skip a cover with a pending fade, so re-entry has no stale opacity.
		var offset: Vector2 = cover.position-local
		if absf(offset.x)>390 or absf(offset.y)>248:
			if not cover.slots.is_empty(): cover.advance_subjects([],delta)
			continue
		cover.advance_subjects(subjects,delta)
	if is_instance_valid(arch_cover) and (local.distance_squared_to(ARCH_FOOT)<170000.0 or not arch_cover.slots.is_empty()):
		arch_cover.advance_subjects(subjects,delta)

# These are decorative effects only. Core light, actor readability, Y-sort
# and per-subject occlusion continue identically in both benchmark profiles.
func set_decorative_motion(value: bool) -> void:
	set_decorative_profile(2 if value else 0)

func set_decorative_profile(tier: int) -> void:
	var clean := clampi(tier,0,2)
	if clean==decorative_profile: return
	decorative_profile=clean
	_apply_decorative_profile()

func _apply_decorative_profile() -> void:
	decorative_motion=decorative_profile>0
	if is_instance_valid(river):
		river.set_quality(decorative_profile)
		spring.set_quality(decorative_profile)
	for cover in covers:
		cover.set_idle_static(decorative_profile == 0)

func player_cover(observer: Node2D) -> float:
	var key := str(observer.get_instance_id())
	var cover_amount := 0.0
	var head := observer.global_position-Vector2(0,19)
	for cover in covers:
		if cover.slots.has(key):
			cover_amount=maxf(cover_amount,1.0-cover.alpha_at(cover.to_local(head)))
	return clampf(cover_amount/0.7,0.0,1.0)

func clear_art() -> void:
	if is_instance_valid(ground) and ground.get_parent()!=null:
		ground.get_parent().remove_child(ground)
		ground.queue_free()
	var parent := get_parent()
	if parent!=null: parent.remove_child(self)
	queue_free()
