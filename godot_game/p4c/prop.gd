extends Node2D
## Foot anchor sorts with actors; front artwork is independent of physics.
var front: Sprite2D
var back: Sprite2D
var shadow: Node2D
var occluders: Array[LightOccluder2D]=[]
var kind: String
var faded:=false

func configure(id: String,point: Vector2,parent: Node,phase:=0.0) -> void:
	kind=id
	position=point
	parent.add_child(self)
	var tex: Texture2D=load("res://p4c/assets/%s.png" % id)
	var size:=tex.get_size()
	var split:=int(size.y*0.70) if id=="oak" else (int(size.y*0.50) if id=="arch" else 0)
	front=Sprite2D.new()
	front.texture=tex
	front.centered=false
	front.position=Vector2(-size.x/2,-size.y)
	add_child(front)
	if split>0:
		front.region_enabled=true
		front.region_rect=Rect2(0,0,size.x,split)
		back=Sprite2D.new()
		back.texture=tex
		back.centered=false
		back.region_enabled=true
		back.region_rect=Rect2(0,split,size.x,size.y-split)
		back.position=Vector2(-size.x/2,-size.y+split)
		add_child(back)
	if id=="oak" or id=="ferns":
		var shader:=ShaderMaterial.new()
		shader.shader=load("res://p4c/foliage.gdshader")
		shader.set_shader_parameter("phase",phase)
		front.material=shader
	shadow=Node2D.new()
	shadow.z_index=-1
	add_child(shadow)
	# Fixed alpha silhouette projected onto the ground, shared sun direction.
	shadow.transform=Transform2D(Vector2(0.76,0.08),Vector2(-0.35,-0.21),Vector2(0,2))
	var silhouette:=Sprite2D.new()
	silhouette.texture=tex
	silhouette.centered=false
	silhouette.position=Vector2(-size.x/2,-size.y)
	silhouette.modulate=Color(0.035,0.055,0.07,0.32)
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

func update_cover(point: Vector2,delta: float) -> void:
	var tex_size:=front.texture.get_size()
	var relative:=point-global_position
	faded=kind in ["oak","arch"] and relative.y < -10 and relative.y > -tex_size.y+18 and absf(relative.x)<tex_size.x*0.42
	front.modulate.a=move_toward(front.modulate.a,0.30 if faded else 1.0,delta*5.0)

func set_mode(dynamic: bool) -> void:
	shadow.visible=not dynamic
	for c in occluders: c.visible=dynamic
