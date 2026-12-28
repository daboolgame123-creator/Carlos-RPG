extends Node2D
## A foot-anchored visual, not a physics object. Mount this as a sibling
## of actors under one Y-sorted parent; keep solid collision elsewhere.
## The connected sprite stays behind/in front by foot order at all times.
## Caller supplies visible live subjects as {id, foot, center, radius}
## in world coordinates. Up to four local fade slots, deterministic order.
const COVER_SHADER=preload("res://presentation/depth_cover.gdshader")
const MAX_SUBJECTS:=4
const FADE_IN:=0.18
const FADE_OUT:=0.24
const MAX_REDUCTION:=0.70
var fade_region:=Rect2()
var _tree_canopy := false
var _projected_sprite := false
var sprite: Sprite2D
var ink: ShaderMaterial
var idle_ink: ShaderMaterial
var _idle_static := false
var slots: Dictionary={}

func configure(texture: Texture2D,foot_in_texture: Vector2,upper_cover: Rect2, tree_canopy := false) -> void:
	assert(sprite==null and texture!=null and upper_cover.has_area())
	var art := Sprite2D.new()
	art.texture=texture
	art.centered=false
	art.offset=-foot_in_texture
	art.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(art)
	configure_sprite(art, upper_cover, tree_canopy)

func configure_sprite(art: Sprite2D, upper_cover: Rect2, tree_canopy := false, projected_sprite := false) -> void:
	assert(sprite == null and upper_cover.has_area())
	sprite = art
	_tree_canopy = tree_canopy
	_projected_sprite = projected_sprite
	fade_region = upper_cover
	ink=ShaderMaterial.new()
	ink.shader=COVER_SHADER
	ink.set_shader_parameter("fade_area",Vector4(fade_region.position.x,fade_region.position.y,fade_region.end.x,fade_region.end.y))
	sprite.material=ink
	_publish()

func _publish() -> void:
	if _projected_sprite and slots.is_empty():
		sprite.material = null
		return
	if _projected_sprite:
		sprite.material = ink
	if idle_ink != null:
		if slots.is_empty():
			sprite.material = null if _idle_static else idle_ink
			return
		sprite.material = ink
	var keys:=slots.keys()
	keys.sort()
	for i in range(MAX_SUBJECTS):
		var value:=Vector4.ZERO
		if i<keys.size():
			var slot: Dictionary=slots[keys[i]]
			value=Vector4(slot.center.x,slot.center.y,slot.weight,slot.radius)
		ink.set_shader_parameter("subject"+str(i),value)

func set_idle_static(value: bool) -> void:
	_idle_static = value
	if idle_ink != null and slots.is_empty():
		sprite.material = null if value else idle_ink

func advance_subjects(subjects: Array,delta: float) -> void:
	if ink==null: return
	var candidates: Array[Dictionary]=[]
	var inverse := global_transform.affine_inverse()
	var visual_inverse := sprite.global_transform.affine_inverse() if _projected_sprite else inverse
	var radius_scale := sprite.global_transform.x.length() if _projected_sprite else 1.0
	for subject: Dictionary in subjects:
		var foot: Vector2=inverse * Vector2(subject.foot)
		var center: Vector2 = visual_inverse * Vector2(subject.center)
		var radius := float(subject.radius)
		# The wolf's long, low body needs more room in the existing foliage mask.
		if _tree_canopy and subject.has("wolf"):
			var visual_foot: Vector2 = subject.get("visual_foot", subject.foot)
			center = visual_inverse * (visual_foot - Vector2(0, 11))
			radius = 29.0
		if not foot.is_finite() or not center.is_finite() or not is_finite(radius) or radius<=0.0: continue
		# Same foot-space ordering as the shared Y-sort root. Equal/forward
		# feet never request a fade. Authoring uses unrotated unit-scale roots.
		if foot.y>=0.0: continue
		radius /= radius_scale
		var extent:=Vector2(radius,radius*1.35)
		if not fade_region.intersects(Rect2(center-extent,extent*2.0)): continue
		candidates.append({"id":str(subject.id),"center":center,"radius":radius,"distance":center.distance_squared_to(fade_region.get_center())})
	# A settled uncovered sprite already has zero-valued slots. No shader
	# updates are needed until a subject comes into (or leaves) the canopy.
	if candidates.is_empty() and slots.is_empty(): return
	candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		return a.id<b.id if is_equal_approx(a.distance,b.distance) else a.distance<b.distance)
	var wanted: Dictionary={}
	for candidate in candidates:
		if wanted.size()>=MAX_SUBJECTS: break
		wanted[candidate.id]=candidate
	var dt:=maxf(0.0,delta)
	for id in slots.keys():
		var slot: Dictionary=slots[id]
		if wanted.has(id):
			slot.center=wanted[id].center
			slot.radius=wanted[id].radius
			slot.weight=move_toward(float(slot.weight),1.0,dt/FADE_IN)
		else:
			slot.weight=move_toward(float(slot.weight),0.0,dt/FADE_OUT)
			if slot.weight<=0.0: slots.erase(id)
	for candidate in candidates:
		if slots.size()>=MAX_SUBJECTS: break
		if not wanted.has(candidate.id) or slots.has(candidate.id): continue
		slots[candidate.id]={"center":candidate.center,"radius":candidate.radius,"weight":minf(1.0,dt/FADE_IN)}
	_publish()

# CPU reference for assertions and authoring tools, not a second renderer.
func alpha_at(local_point: Vector2) -> float:
	if not fade_region.has_point(local_point): return 1.0
	var strength:=0.0
	for slot: Dictionary in slots.values():
		var radii:=Vector2(slot.radius,slot.radius*1.35)
		var d:=((local_point-Vector2(slot.center))/radii).length()
		strength=maxf(strength,float(slot.weight)*(1.0-smoothstep(0.45,1.0,d)))
	return 1.0-MAX_REDUCTION*strength
