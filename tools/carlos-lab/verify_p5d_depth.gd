extends SceneTree
## Native-render and headless fixture for the reusable presentation module.
## Rectangular pixel swatches deliberately reveal blend/order; these are
## engineering fixtures, not production art or new world regions.
const Cover=preload("res://presentation/depth_cover.gd")
const Actor=preload("res://actor.gd")
const Monster=preload("res://monster_actor.gd")
const DT:=1.0/60.0
const PROBE:=Color(1.0,0.03,0.05,1.0)
const PROBE2:=Color(0.05,0.45,1.0,1.0)
var checks:=0
var errors: Array[String]=[]
var output: String=""
var visual:=false
var rows: Array[Dictionary]=[]
var stills: Array[Dictionary]=[]
var scene: Node2D
var sorted: Node2D

func _initialize() -> void: call_deferred("run")
func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func start_scene() -> void:
	scene=Node2D.new()
	root.add_child(scene)
	scene.draw.connect(func() -> void: scene.draw_rect(Rect2(0,0,640,360),Color("#4d5750")))
	sorted=Node2D.new()
	sorted.y_sort_enabled=true
	scene.add_child(sorted)

func make_prop(kind: String,foot: Vector2) -> Dictionary:
	var size:=Vector2i(96,104)
	var upper:=60
	var color:=Color("#275b37")
	var solid:=Color("#835638")
	if kind=="rock":
		size=Vector2i(68,68)
		upper=44
		color=Color("#687582")
		solid=Color("#475461")
	elif kind=="building":
		size=Vector2i(112,116)
		upper=58
		color=Color("#75433b")
		solid=Color("#c0a483")
	var anchor:=Vector2(size.x*0.5,size.y-4)
	var img:=Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	# One connected silhouette per prop, no split canopy or duplicate overlay.
	img.fill_rect(Rect2i(0,0,size.x,upper),color)
	var solid_width:=12 if kind=="tree" else (size.x-8)
	img.fill_rect(Rect2i((size.x-solid_width)/2,upper,solid_width,size.y-upper),solid)
	var prop:=Cover.new()
	prop.position=foot
	prop.configure(ImageTexture.create_from_image(img),anchor,Rect2(-anchor,Vector2(size.x,upper)))
	sorted.add_child(prop)
	var block:=StaticBody2D.new()
	block.position=foot
	block.collision_layer=1
	block.collision_mask=0
	var feet:=CollisionShape2D.new()
	var shape:=RectangleShape2D.new()
	shape.size=Vector2(12,12)
	feet.shape=shape
	block.add_child(feet)
	scene.add_child(block)
	return {"cover":prop,"body":block,"solid":solid,"color":color,"foot":foot}

func make_actor(monster: bool,point: Vector2) -> CharacterBody2D:
	var a: CharacterBody2D
	if monster:
		var m:=Monster.new()
		m.kind=&"goblin"
		m.body_radius=8.0
		a=m
	else:
		var p:=Actor.new()
		p.role=Actor.ROLE_PLAYER
		a=p
	a.position=point
	sorted.add_child(a)
	var marker:=Node2D.new()
	a.add_child(marker)
	marker.draw.connect(func() -> void:
		marker.draw_rect(Rect2(-4,-24,8,8),PROBE2 if monster else PROBE))
	return a

func subject(a: Node2D) -> Dictionary:
	return {"id":a.get_instance_id(),"foot":a.global_position,"center":a.global_position+Vector2(0,-20),"radius":22.0}

func relocate(a: Node2D,p: Vector2) -> void:
	a.position=p
	a.reset_physics_interpolation()
	await physics_frame
	await physics_frame

func screenshot(tag: String) -> Image:
	if not visual: return Image.new()
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	expect(not img.is_empty(),"real viewport "+tag)
	if img.is_empty(): return img
	var path:=output.path_join(tag+".png")
	expect(img.save_png(path)==OK,"native png "+tag)
	stills.append({"tag":tag,"width":img.get_width(),"height":img.get_height(),"sha256":FileAccess.get_sha256(path)})
	return img

func color_at(img: Image,point: Vector2) -> Color:
	var pixel:=Vector2i(point*Vector2(img.get_width()/640.0,img.get_height()/360.0))
	return img.get_pixel(clampi(pixel.x,0,img.get_width()-1),clampi(pixel.y,0,img.get_height()-1))

func close_color(a: Color,b: Color) -> bool:
	return absf(a.r-b.r)<0.04 and absf(a.g-b.g)<0.04 and absf(a.b-b.b)<0.04

func prop_case(kind: String) -> void:
	start_scene()
	var x:=make_prop(kind,Vector2(320,228))
	var prop: Node=x.cover
	var behind: Vector2=prop.position+prop.fade_region.get_center()+Vector2(0,20)
	var a:=make_actor(false,behind)
	await physics_frame; await physics_frame
	var center: Vector2=a.position+Vector2(0,-20)
	var local: Vector2=prop.to_local(center)
	var original: Vector2=a.position
	var blocked: bool=a.test_move(a.global_transform,x.foot-a.position)
	expect(blocked and a.collision_mask==5 and x.body.collision_layer==1,"solid footprint remains native "+kind)
	expect(prop.position==x.foot and prop.z_index==a.z_index and sorted.y_sort_enabled,"foot sibling Y-sort "+kind)
	var img:=await screenshot(kind+"-behind-opaque")
	if visual: expect(close_color(color_at(img,center),x.color),"opaque cover above behind actor "+kind)
	prop.advance_subjects([subject(a)],DT)
	var first: float=prop.alpha_at(local)
	for i in range(15): prop.advance_subjects([subject(a)],DT)
	var faded: float=prop.alpha_at(local)
	expect(first<1.0 and first>0.30 and absf(faded-0.30)<0.0001,"smooth bounded fade "+kind)
	expect(prop.alpha_at(Vector2(0,-4))==1.0 and prop.alpha_at(Vector2(100,-60))==1.0,"solid and outside pixels unaffected "+kind)
	expect(a.position==original and a.modulate.a==1.0 and a.z_index==prop.z_index and a.test_move(a.global_transform,x.foot-a.position),"fade never changes actor or collision "+kind)
	img=await screenshot(kind+"-behind-faded")
	if visual:
		var blend:=color_at(img,center)
		expect(blend.r>0.62 and blend.r<0.96,"real partial blend retains cover in front "+kind)
		expect(close_color(color_at(img,x.foot+Vector2(0,-4)),x.solid),"real lower solid remains opaque "+kind)
	await relocate(a,x.foot+Vector2(0,20))
	prop.advance_subjects([subject(a)],DT)
	var restoring: float=prop.alpha_at(local)
	for i in range(16): prop.advance_subjects([subject(a)],DT)
	expect(restoring>faded and restoring<1.0 and prop.slots.is_empty() and prop.alpha_at(local)==1.0,"gradual restore in front "+kind)
	img=await screenshot(kind+"-front-restored")
	if visual:
		expect(close_color(color_at(img,a.position+Vector2(0,-20)),PROBE),"front actor rendered above solid prop "+kind)
		expect(close_color(color_at(img,center),x.color),"real cover restored "+kind)
	rows.append({"kind":kind,"first_alpha":first,"faded_alpha":faded,"restore_first_alpha":restoring,"restored_alpha":prop.alpha_at(local),"solid_alpha":prop.alpha_at(Vector2(0,-4)),"blocked":blocked})
	scene.free()
	await process_frame

func overlap_case() -> void:
	start_scene()
	var left:=make_prop("tree",Vector2(300,230))
	var right:=make_prop("tree",Vector2(332,236))
	var a:=make_actor(false,Vector2(296,184))
	var b:=make_actor(true,Vector2(330,190))
	await physics_frame; await physics_frame
	var subjects: Array=[subject(a),subject(b)]
	for i in range(16):
		left.cover.advance_subjects(subjects,DT)
		right.cover.advance_subjects(subjects,DT)
	var alpha_l: float=left.cover.alpha_at(left.cover.to_local(a.position+Vector2(0,-20)))
	var alpha_r: float=right.cover.alpha_at(right.cover.to_local(b.position+Vector2(0,-20)))
	expect(left.cover.slots.size()==2 and right.cover.slots.size()==2 and absf(alpha_l-0.30)<0.0001 and absf(alpha_r-0.30)<0.0001,"two actors and two covers independently fade")
	var img:=await screenshot("overlap-two-actors")
	if visual:
		var red:=color_at(img,a.position+Vector2(0,-20))
		var blue:=color_at(img,b.position+Vector2(0,-20))
		expect(red.r>0.40 and red.r<0.96 and blue.b>0.40 and blue.b<0.96,"both markers partially revealed beneath covers")
		expect(close_color(color_at(img,Vector2(300,226)),left.solid),"overlap never dissolves solid trunk")
	# Move one actor in front, remove the other from the observed list:
	# neither slot may remain active or hold a Node reference.
	await relocate(a,Vector2(280,256))
	b.free()
	for i in range(16):
		left.cover.advance_subjects([subject(a)],DT)
		right.cover.advance_subjects([subject(a)],DT)
	expect(left.cover.slots.is_empty() and right.cover.slots.is_empty(),"all covers restore after crossing/removal")
	await screenshot("overlap-restored")
	var many: Array=[]
	for i in range(8):
		many.append({"id":str(i),"foot":Vector2(300+i,180),"center":Vector2(300+i,160),"radius":20.0})
	left.cover.advance_subjects(many,DT)
	expect(left.cover.slots.size()==Cover.MAX_SUBJECTS,"bounded fade subject budget")
	for i in range(16): left.cover.advance_subjects([],DT)
	expect(left.cover.slots.is_empty(),"bounded slots retire")
	rows.append({"kind":"overlap","left_alpha":alpha_l,"right_alpha":alpha_r,"restored":left.cover.slots.is_empty() and right.cover.slots.is_empty(),"max_subjects":Cover.MAX_SUBJECTS})
	scene.free()
	await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
		elif arg=="--visual": visual=true
	if output.is_empty() or (visual and DisplayServer.get_name()=="headless"):
		quit(2)
		return
	if visual:
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(640,360)
	for i in range(3): await process_frame
	DirAccess.make_dir_recursive_absolute(output)
	for kind in ["tree","rock","building"]: await prop_case(kind)
	await overlap_case()
	expect(rows.size()==4 and stills.size()==(11 if visual else 0),"complete depth matrix")
	var proof: Dictionary={"checks":checks,"errors":errors,"visual":visual,"display":DisplayServer.get_name(),"rows":rows,"stills":stills,"method":"native actors, Y-sort siblings, real separate static feet, connected test swatches and shader alpha; no map or final art"}
	var f:=FileAccess.open(output.path_join("depth.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(proof,"\t"))
		f.close()
	else: expect(false,"depth evidence write")
	print("CARLOS_P5D_DEPTH_GATE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
