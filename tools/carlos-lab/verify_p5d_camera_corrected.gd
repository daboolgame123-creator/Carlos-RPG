extends "res://verify_cave_guardian.gd"
## P5D1 corrected-product gate; real game camera and input, including Window
## resizes in rendered mode. No synthetic screenshot is accepted.
const DT:=1.0/60.0
var output: String=""
var visual:=false
var rows: Array[Dictionary]=[]
var stills: Array[Dictionary]=[]

func write_json(tag: String,data: Dictionary) -> void:
	var f:=FileAccess.open(output.path_join(tag+".json"),FileAccess.WRITE)
	expect(f!=null,"evidence "+tag)
	if f!=null:
		f.store_string(JSON.stringify(data,"\t"))
		f.close()

func body_clear(n: Node,point: Vector2,radius: float) -> bool:
	var circle:=CircleShape2D.new()
	circle.radius=radius
	var q:=PhysicsShapeQueryParameters2D.new()
	q.shape=circle
	q.transform=Transform2D(0.0,point)
	q.collision_mask=5
	var excluded: Array[RID]=[n.player.get_rid()]
	q.exclude=excluded
	return n.player.get_world_2d().direct_space_state.intersect_shape(q,1).is_empty()

func visible_world(n: Node) -> Rect2:
	var inverse: Transform2D=n.get_canvas_transform().affine_inverse()
	var view: Rect2=n.get_viewport_rect()
	var top:=inverse*view.position
	var bottom:=inverse*view.end
	return Rect2(top,bottom-top)

func axis(n: Node,id: int,value: float) -> void:
	var event:=InputEventJoypadMotion.new()
	event.axis=id
	event.axis_value=value
	event.device=0
	n._input(event)

func pointer(n: Node,heading: Vector2) -> float:
	var origin: Vector2=n.player.global_position+Combat.AIM_OFFSET
	var event:=InputEventMouseMotion.new()
	event.relative=Vector2(8,0)
	event.position=n.get_canvas_transform()*(origin+heading*75.0)
	n._input(event)
	n._unhandled_input(event)
	return n._aim_heading(Vector2.DOWN).dot(heading)

func still(n: Node,tag: String) -> void:
	if not visual: return
	n._process(DT)
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	expect(not img.is_empty(),"actual viewport pixels "+tag)
	if img.is_empty(): return
	var path:=output.path_join(tag+".png")
	expect(img.save_png(path)==OK,"native PNG "+tag)
	expect(absf(float(img.get_width())/float(img.get_height())-640.0/360.0)<0.01,"render preserves 16:9 aspect "+tag)
	stills.append({"tag":tag,"width":img.get_width(),"height":img.get_height(),"sha256":FileAccess.get_sha256(path)})
	# Small native thumbnail for direct visual inspection from CI logs.
	var thumb:=img.duplicate()
	thumb.resize(480,maxi(1,roundi(480.0*img.get_height()/img.get_width())),Image.INTERPOLATE_NEAREST)
	print("CARLOS_P5D_THUMB ",tag," ",Marshalls.raw_to_base64(thumb.save_jpg_to_buffer(0.62)))

func resize_view(size: Vector2i) -> void:
	if visual:
		root.mode=Window.MODE_WINDOWED
		root.size=size
	for i in range(3):
		await process_frame

func sample(n: Node,tag: String,requested: Vector2i,point: Vector2,region: StringName,zoom: float,edge: bool) -> void:
	n.stream.ensure_region(region)
	n.player.position=point
	n.player.reset_physics_interpolation()
	n._update_context()
	n._update_environment()
	n._camera.zoom=Vector2.ONE*zoom
	n._activate_player_camera()
	await physics_frame; await physics_frame
	n._camera.force_update_scroll()
	# Read after the first actually presented frame, not the physics-only
	# transform left by the prior region. Headless still measures physics.
	if visual:
		await process_frame
		await RenderingServer.frame_post_draw
	# Interpolated camera transforms can update on a later rendered frame.
	# Wait for the actual transform rather than trusting the zoom property.
	for i in range(8):
		var view: Rect2=n.get_viewport_rect()
		if absf(visible_world(n).size.x*zoom-view.size.x)<0.5: break
		await process_frame
		await physics_frame
		n._camera.force_update_scroll()
	var rect:=visible_world(n)
	if visual: expect(root.size==requested,"actual requested window size "+tag)
	expect(absf(rect.size.x*zoom-n.get_viewport_rect().size.x)<0.5 and absf(rect.size.y*zoom-n.get_viewport_rect().size.y)<0.5,"actual zoom transform "+tag)
	var camera: Camera2D=n._camera
	var feet: Vector2=n.player.global_position
	# Conservative current humanoid envelope, including head and contact
	# shadow; not a final-art bounding box or a new collision shape.
	var body:=Rect2(feet+Vector2(-24,-44),Vector2(48,50))
	var full:=rect.encloses(body)
	var clear:=body_clear(n,feet,7.0)
	expect(camera.is_current() and camera.get_parent()==n.player and rect.has_point(feet),"current camera and player feet "+tag)
	expect(clear,"legal sampled player position "+tag)
	var dot_mouse:=1.0
	# Point inward near the edge; test all cardinal directions in center.
	var headings: Array[Vector2]=[]
	headings.assign([Vector2.RIGHT,Vector2.DOWN] if edge else [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN,Vector2(3,4).normalized()])
	for heading in headings:
		dot_mouse=minf(dot_mouse,pointer(n,heading))
	expect(dot_mouse>0.9999,"live viewport mouse transform "+tag)
	n._pad_focus=true
	axis(n,JOY_AXIS_RIGHT_X,1.0)
	var dot_pad: float=n._aim_heading(Vector2.DOWN).dot(Vector2.RIGHT)
	expect(dot_pad>0.9999 and n._aim.directional,"right stick independent of camera "+tag)
	axis(n,JOY_AXIS_RIGHT_X,0.0)
	n._joy_connection_changed(0,false)
	n._aim.clear()
	expect(full,"designed body envelope fully visible "+tag)
	if edge: expect(feet.y-rect.position.y>=63.5,"minimum corrected head clearance")
	var row: Dictionary={"tag":tag,"requested":[requested.x,requested.y],"window":[root.size.x,root.size.y],"viewport":n.get_viewport_rect(),"world_view":rect,"player":feet,"zoom":zoom,"clear":clear,"body_visible":full,"top_margin":feet.y-rect.position.y,"mouse_dot":dot_mouse,"pad_dot":dot_pad,"region":region,"edge":edge}
	rows.append(row)
	print("CARLOS_P5D_CAMERA_CASE ",JSON.stringify(row))
	await still(n,tag)

func north_edge(n: Node) -> Vector2:
	n.stream.ensure_region(&"wind")
	await physics_frame; await physics_frame
	# Choose the northernmost actual clear feet in the authored region.
	# The border itself is untouched. This is a controlled legal placement.
	for y in range(-568,-515,2):
		for x in range(32,1505,24):
			if body_clear(n,Vector2(x,y),7.0): return Vector2(x,y)
	return Vector2.INF

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output=arg.trim_prefix("--output=")
		elif arg=="--visual": visual=true
	if output.is_empty() or (visual and DisplayServer.get_name()=="headless"):
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var n:=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"sword"),"owned sword")
	var resolutions: Array[Vector2i]=[]
	resolutions.assign([Vector2i(640,360),Vector2i(960,540),Vector2i(1280,720),Vector2i(1024,768),Vector2i(1600,900)] if visual else [Vector2i(640,360)])
	for size in resolutions:
		await resize_view(size)
		await sample(n,"road-%dx%d"%[size.x,size.y],size,Vector2(1000,306),&"oak",1.0,false)
	await resize_view(Vector2i(960,540))
	await sample(n,"road-zoom-in",Vector2i(960,540),Vector2(1000,306),&"oak",1.5,false)
	await sample(n,"road-zoom-out",Vector2i(960,540),Vector2(1000,306),&"oak",0.75,false)
	var north:=await north_edge(n)
	expect(north.is_finite(),"authored northern edge has legal clear feet")
	if north.is_finite():
		await sample(n,"wind-north-edge",Vector2i(960,540),north,&"wind",1.0,true)
	# Verify a normal physics-driven movement away from the edge restores
	# the authored camera limit. No artificial player speed or collider.
	if north.is_finite():
		n.player.position=north
		n._activate_player_camera()
		Input.action_press(&"move_down")
		for i in range(40): await step(n,1)
		Input.action_release(&"move_down")
		expect(n.player.position.y>=-512.0 and n._camera.limit_top==-576,"live movement restores ordinary north limit")
	await sample(n,"cave-arrival",Vector2i(960,540),Cave.ARRIVAL,Cave.REGION_ID,1.0,false)
	expect(n._camera.limit_left==int(Cave.BOUNDS.position.x) and n._camera.limit_right==int(Cave.BOUNDS.end.x),"cave camera uses its bounds")
	await sample(n,"surface-return",Vector2i(960,540),Cave.RETURN_POINT,&"hollow",1.0,false)
	expect(n._camera.limit_left==0 and n._camera.limit_right==3072,"surface camera restores world limits")
	expect(rows.size()==(10 if visual else 6),"complete camera matrix")
	expect(stills.size()==rows.size() if visual else stills.is_empty(),"render evidence only in actual display mode")
	n.free()
	await process_frame
	var proof: Dictionary={"checks":checks,"errors":errors,"visual":visual,"display":DisplayServer.get_name(),"rows":rows,"stills":stills,"stretch":ProjectSettings.get_setting("display/window/stretch/mode"),"aspect":ProjectSettings.get_setting("display/window/stretch/aspect"),"filter":ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")}
	write_json("camera",proof)
	print("CARLOS_P5D_CAMERA_CORRECTED_GATE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
