extends Node2D
## The entire illustration sorts at the foot. Colliders have their own footprint.
var art: Sprite2D
var shadow: Node2D
var occluders: Array[LightOccluder2D]=[]
var kind: String
var cover_strength:=Vector2.ZERO
var cover_centers: Array[Vector2]=[Vector2.ZERO,Vector2.ZERO]
var shader: ShaderMaterial
var span: Vector2

func configure(id: String,point: Vector2,parent: Node,phase:=0.0) -> void:
	kind=id
	position=point
	parent.add_child(self)
	var tex: Texture2D=load("res://p4c/assets/%s.png" % id)
	var size:=tex.get_size()
	art=Sprite2D.new()
	art.texture=tex
	art.centered=false
	# Keep the established pier footprints while correcting the facade proportions.
	art.scale=Vector2(1.0,0.78) if id=="arch" else Vector2.ONE
	if id in ["oak","ferns"]: art.modulate=Color("#d4dec6")
	span=size*art.scale
	art.position=Vector2(-span.x/2,-span.y)
	add_child(art)
	if id in ["oak","arch","ferns"]:
		shader=ShaderMaterial.new()
		shader.shader=preload("res://p4c/foliage.gdshader")
		shader.set_shader_parameter("phase",phase)
		shader.set_shader_parameter("sway",1.8 if id=="oak" else (0.8 if id=="ferns" else 0.0))
		shader.set_shader_parameter("span",span)
		art.material=shader
	shadow=Node2D.new()
	shadow.z_index=-1
	add_child(shadow)
	# Fixed alpha silhouette projected onto the ground, shared sun direction.
	var silhouette:=Sprite2D.new()
	silhouette.texture=tex
	silhouette.centered=false
	silhouette.scale=art.scale
	silhouette.position=art.position
	silhouette.modulate=Color(0.025,0.045,0.075,0.27)
	shadow.add_child(silhouette)
	if id=="oak":
		body(Rect2(-7,-9,14,13))
		caster(Rect2(-6,-28,12,29))
	elif id=="arch":
		body(Rect2(-size.x/2+8,-14,26,20))
		body(Rect2(size.x/2-34,-14,26,20))
		caster(Rect2(-size.x/2+8,-50,22,50))
		caster(Rect2(size.x/2-30,-50,22,50))
	elif id=="rocks":
		body(Rect2(-size.x*0.38,-18,size.x*0.76,21))
		caster(Rect2(-size.x*0.35,-22,size.x*0.7,23))

func body(rect: Rect2) -> void:
	var wall:=StaticBody2D.new()
	wall.collision_layer=1
	wall.collision_mask=0
	var shape:=CollisionShape2D.new()
	var box:=RectangleShape2D.new()
	box.size=rect.size
	shape.shape=box
	shape.position=rect.get_center()
	wall.add_child(shape)
	add_child(wall)

func caster(rect: Rect2) -> void:
	var c:=LightOccluder2D.new()
	var poly:=OccluderPolygon2D.new()
	poly.polygon=PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])
	c.occluder=poly
	add_child(c)
	occluders.append(c)

func update_cover(subjects: Array[CharacterBody2D],delta: float) -> void:
	if kind not in ["oak","arch"]: return
	var prior:=cover_strength
	for i in subjects.size():
		var subject:=subjects[i]
		var foot:=subject.global_position-global_position
		var behind: bool=subject.hp>0 and foot.y<=0.0 and foot.y>=-span.y-4.0
		var near:=absf(foot.x)<span.x*0.5+12.0
		cover_strength[i]=move_toward(cover_strength[i],1.0 if behind and near else 0.0,delta*9.0)
		if cover_strength[i]>0.0:
			cover_centers[i]=foot+Vector2(span.x*0.5,span.y-24)
	if prior==Vector2.ZERO and cover_strength==Vector2.ZERO: return
	shader.set_shader_parameter("exposure",cover_strength)
	shader.set_shader_parameter("first_actor",cover_centers[0])
	shader.set_shader_parameter("second_actor",cover_centers[1])

func set_mode(dynamic: bool,night: bool) -> void:
	shadow.transform=Transform2D(Vector2(0.82,0.025),Vector2(-0.36,-0.22) if not night else Vector2(-0.26,-0.16),Vector2(0,-2))
	shadow.modulate.a=(0.72 if dynamic else 1.0) if not night else 0.58
	for c in occluders: c.visible=dynamic
