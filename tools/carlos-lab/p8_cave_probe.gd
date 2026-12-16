extends Node
# Loaded only by the lab runner or the isolated Windows staging step.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
var world: Node
var folder: String
var samples: Array[Dictionary]=[]
var failures: Array[String]=[]
var comparisons: Array[Dictionary]=[]
var capture: Image
@onready var root:=get_tree().root

func _ready() -> void:
	if "--measure-cave" not in OS.get_cmdline_user_args():
		queue_free()
		return
	call_deferred("run")

# Recreate the product's one-batch ground and full-screen veil in the lab.
# Keep the same active cave, actor state, lights, props and colliders.
class ReferenceGround:
	extends Node2D
	var batch:=Cave.TerrainBatch.new()
	func _draw() -> void:
		draw_rect(Rect2(Cave.BOUNDS.position-Cave.ORIGIN,Cave.BOUNDS.size),Color("#151d1d"))
		batch.paint(self)

# Former veil, reproduced only in the lab. The production TextureRect remains
# the owner of the full gradient and the existing alpha/light contract.
class LegacyVeilPart:
	extends Control
	var gradient: Texture2D
	var region: Rect2
	func _draw() -> void:
		draw_texture_rect_region(gradient,Rect2(Vector2.ZERO,size),region,Color.WHITE,false,false)

var reference_ground: ReferenceGround
var legacy_parts: Array[Control]=[]
var original_texture: Texture2D
var matrix_rows: Array[Dictionary]=[]
var expected_regressions:=0
var candidate_failures:=0

func prepare_variants(cave: Node) -> void:
	if is_instance_valid(reference_ground): return
	reference_ground=ReferenceGround.new()
	var random:=RandomNumberGenerator.new()
	random.seed=71303
	cave._paint_tiles(reference_ground.batch,random)
	reference_ground.batch.finish_tiles()
	cave._paint_flecks(reference_ground.batch,random)
	reference_ground.show_behind_parent=true
	cave.add_child(reference_ground)
	reference_ground.hide()
	var veil: TextureRect=world._cave_veil
	original_texture=veil.texture
	for y in 4:
		for x in 8:
			var part:=LegacyVeilPart.new()
			part.gradient=original_texture
			part.region=Rect2(x*16,y*32,16,32)
			part.mouse_filter=Control.MOUSE_FILTER_IGNORE
			veil.add_child(part)
			part.anchor_left=x/8.0
			part.anchor_right=(x+1)/8.0
			part.anchor_top=y/4.0
			part.anchor_bottom=(y+1)/4.0
			part.hide()
			legacy_parts.append(part)

func variant(cave: Node, split_ground: bool, split_veil: bool) -> void:
	reference_ground.visible=not split_ground
	for layer in cave._terrain_batch.layers: layer.visible=split_ground
	world._cave_veil.texture=null if split_veil else original_texture
	for part in legacy_parts: part.visible=split_veil

func exact_compare(label: String, original: Image, candidate: Image, required: bool) -> Dictionary:
	var identical:=original.get_size()==candidate.get_size() and original.get_data()==candidate.get_data()
	var row: Dictionary={"view":label,"identical":identical,"required":required,
		"status":"PASS" if identical else ("FAIL" if required else "DIAGNOSTIC_DIFFERENCE"),
		"window":str(root.size),"size":str(candidate.get_size()),"camera":str(world._camera.get_screen_center_position())}
	if not identical:
		if required:
			candidate_failures+=1
			failures.append("visual mismatch: "+label)
			push_error("P8_VISUAL_FAIL "+label)
		else:
			expected_regressions+=1
		var a:=original.get_data()
		var b:=candidate.get_data()
		# Keep the difference image lossless for boundary analysis; amplify
		# small differences. Exact byte comparison above decides acceptance.
		if original.get_size()==candidate.get_size() and a.size()==b.size():
			var diff:=PackedByteArray()
			diff.resize(a.size())
			var stride:=4 if original.get_format()==Image.FORMAT_RGBA8 else 3
			var count:=0
			var max_delta:=0
			var edge_pixels:=0
			var width:=original.get_width()
			var height:=original.get_height()
			var edge_scores: Dictionary={}
			for column in range(1,8): edge_scores[column]=0
			for i in range(0,a.size(),stride):
				var d:=0
				for ch in 3: d=maxi(d,absi(int(a[i+ch])-int(b[i+ch])))
				count+=int(d>0)
				if d>0:
					var x:=int(i/stride)%width
					var column:=roundi(float(x)*8.0/width)
					if column>0 and column<8 and absf(x-column*width/8.0)<=2.0:
						edge_pixels+=1
						edge_scores[column]+=1
				max_delta=maxi(max_delta,d)
				diff[i]=mini(d*12,255)
				diff[i+1]=diff[i]
				diff[i+2]=diff[i]
				if stride==4: diff[i+3]=255
			row["pixels_changed"]=count
			row["max_rgb_delta"]=max_delta
			row["vertical_boundary_changed_pixels"]=edge_pixels
			row["vertical_boundary_counts"]=edge_scores
			row["total_pixels"]=width*height
			var img:=Image.create_from_data(original.get_width(),original.get_height(),false,original.get_format(),diff)
			if img.save_png(folder.path_join(label+"-diff.png"))!=OK: failures.append("difference image "+label)
	print("P8_VISUAL ",JSON.stringify(row))
	return row

func shot(label: String) -> Image:
	for i in 4: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	if img.save_png(folder.path_join(label+".png"))!=OK: failures.append("image "+label)
	return img

func reference(cave: Node, view: String, measure:=true, factorial:=false) -> void:
	prepare_variants(cave)
	variant(cave,false,false)
	var original: Image
	if measure:
		await sample(view+"-reference",60,true)
		original=capture
		original.convert(Image.FORMAT_RGBA8)
	else:
		original=await shot(view+"-reference")
	if factorial:
		# 2x2 matrix. Compare each independent factor with the reference.
		variant(cave,false,true)
		if measure: await sample(view+"-veil-only",60)
		var veil_only:=await shot(view+"-veil-only")
		matrix_rows.append(exact_compare(view+"-veil-only",original,veil_only,false))
		variant(cave,true,true)
		if measure: await sample(view+"-split-both",60)
		var old_pair:=await shot(view+"-split-both")
		matrix_rows.append(exact_compare(view+"-split-both",original,old_pair,false))
	variant(cave,true,false)
	var candidate: Image
	if measure:
		await sample(view+"-paired",60,true)
		candidate=capture
		candidate.convert(Image.FORMAT_RGBA8)
	else:
		candidate=await shot(view+"-paired")
	comparisons.append(exact_compare(view,original,candidate,true))
	# Remove the old ground and old veil from the render tree, including
	# their hidden items, before taking normal performance samples.
	reference_ground.free()
	for part in legacy_parts: part.free()
	legacy_parts.clear()

func visual_matrix(cave: Node) -> void:
	world._set_slice_quality(1)
	var views:=[["entry",Cave.ARRIVAL],["crystals",Cave.ORIGIN+Vector2(480,366)],
		["guardian",Cave.GUARDIAN_HOME+Vector2(36,0)],["secret",Cave.SECRET_CHEST]]
	for dims in [Vector2i(1366,768),Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=dims
		for i in 4: await RenderingServer.frame_post_draw
		for view in views:
			if view[0]=="secret": cave.set_secret_state(true,true)
			else: cave.set_secret_state(false,false)
			place(view[1])
			if view[0]=="guardian" and dims==Vector2i(1366,768):
				world._physics_process(1.0/60.0)
				await get_tree().physics_frame
				var cue:=false
				for enemy in world.combat.extra_threats:
					if enemy.id==Cave.GUARDIAN_ID: cue=is_instance_valid(enemy.actor) and enemy.actor.is_visible_in_tree() and enemy.actor.guardian_cue_active()
				if not cue: failures.append("guardian tell")
			var label:="%dx%d-%s"%[dims.x,dims.y,view[0]]
			await reference(cave,label,dims==Vector2i(1366,768) and view[0]!="secret",true)
		cave.set_secret_state(false,false)
		# Consecutive positions along the central hall move the actual player
		# camera and its light. Pause each pose only for the paired readback.
		var centers: Dictionary={}
		for step in 5:
			place(Cave.ORIGIN+Vector2(480,620-step*42))
			await reference(cave,"%dx%d-pan-%d"%[dims.x,dims.y,step],false,false)
			centers[str(world._camera.get_screen_center_position())]=true
		if centers.size()<4: failures.append("camera did not move "+str(dims))
	write_result()
	print("P8_MATRIX ",JSON.stringify({"checks":comparisons.size(),"failures":candidate_failures,
		"diagnostic_differences":expected_regressions,"errors":failures,"adapter":RenderingServer.get_video_adapter_name()}))

# Q: compare real profile changes on the same frozen scene. The full-grade
# R reference stays a hard byte-exact gate; lower grades may only alter
# the decorative surfaces. No resizing of HUD or world is performed.
var quality_rows: Array[Dictionary]=[]

func lighting_contract(cave: Node) -> Array:
	var data: Array=[]
	for lamp in cave.get_children():
		if lamp is PointLight2D:
			data.append([lamp.position,lamp.color,lamp.energy,lamp.texture_scale,lamp.enabled,lamp.visible,lamp.range_item_cull_mask])
	var player_lamp: PointLight2D=world._cave_player_light
	data.append([player_lamp.position,player_lamp.color,player_lamp.energy,player_lamp.texture_scale,player_lamp.enabled])
	data.append([world._light.color,world._camera.zoom,root.content_scale_mode,root.content_scale_size,
		world._cave_veil.texture,world._cave_veil.modulate,world._cave_veil.get_child_count()])
	return data

func grade_contract(cave: Node, grade: int) -> bool:
	var veil: TextureRect=world._cave_veil
	var backing: Node2D=cave._terrain_batch.backing
	var veil_ok: bool=veil.material==null if grade==2 else veil.material is CanvasItemMaterial and veil.material.light_mode==CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var backing_ok: bool=backing.material==null and backing.self_modulate==Color.WHITE if grade!=0 else backing.material is CanvasItemMaterial and backing.material.light_mode==CanvasItemMaterial.LIGHT_MODE_UNSHADED and backing.self_modulate==Cave.AMBIENT
	return veil_ok and backing_ok and veil.visible and veil.get_child_count()==0 and world._cave_player_light.enabled and world._slice_quality==grade

# Detect a broad NEW vertical step at the old seven veil boundaries,
# excluding both HUD bands and high-contrast geometry already in full.
# Check +/- 2 pixels because the real 1366 window renders 1365 pixels.
func seam_score(original: Image, candidate: Image) -> Dictionary:
	var width:=original.get_width()
	var height:=original.get_height()
	var a:=original.get_data()
	var b:=candidate.get_data()
	var highest:=0.0
	var worst:=0
	for column in range(1,8):
		for offset in range(-2,3):
			var x:=roundi(width*column/8.0)+offset
			var eligible:=0
			var jumps:=0
			for y in range(roundi(height*0.28),roundi(height*0.86)):
				var i:=(y*width+x)*4
				var before:=0
				var after:=0
				for c in 3:
					before=maxi(before,absi(int(a[i+c])-int(a[i+c-4])))
					after=maxi(after,absi(int(b[i+c])-int(b[i+c-4])))
				if before<=3:
					eligible+=1
					if after>=before+7: jumps+=1
			var coverage:=float(jumps)/maxi(1,roundi(height*0.58))
			if eligible>=height*0.25 and coverage>highest:
				highest=coverage
				worst=x
	return {"seam_coverage":highest,"boundary_x":worst,"seam_pass":highest<0.35}

func compare_grade(label: String, full: Image, actual: Image, cave: Node, grade: int, lights: Array) -> void:
	var same_size:=full.get_size()==actual.get_size()
	var row: Dictionary={"view":label,"quality":grade,"size":str(actual.get_size()),"window":str(root.size),
		"same_size":same_size,"lights_and_view_preserved":lights==lighting_contract(cave),
		"profile_correct":grade_contract(cave,grade)}
	if same_size:
		row.merge(seam_score(full,actual))
	else:
		row["seam_pass"]=false
	row["status"]="PASS" if same_size and row.lights_and_view_preserved and row.profile_correct and row.seam_pass else "FAIL"
	if row.status!="PASS":
		failures.append("quality visual/profile "+label)
		push_error("P8_QUALITY_FAIL "+label)
	quality_rows.append(row)
	print("P8_QUALITY ",JSON.stringify(row))

func guardian_cue() -> bool:
	for enemy in world.combat.extra_threats:
		if enemy.id==Cave.GUARDIAN_ID:
			return is_instance_valid(enemy.actor) and enemy.actor.is_visible_in_tree() and enemy.actor.guardian_cue_active()
	return false

func prepare_guardian() -> void:
	world._physics_process(1.0/60.0)
	await get_tree().physics_frame
	if not guardian_cue(): failures.append("guardian tell")
	# The transient tutorial toast is not the attack cue; keep camera captures deterministic.
	world.hud._toast_card.hide()

func capture_grade(label: String, measure: bool) -> Image:
	if measure:
		await sample(label,60,true)
		var img:=capture
		img.convert(Image.FORMAT_RGBA8)
		return img
	return await shot(label)

func quality_view(cave: Node,label: String,measure: bool, guardian: bool) -> void:
	world._set_slice_quality(2)
	prepare_variants(cave)
	variant(cave,false,false)
	var r:=await capture_grade(label+"-R-reference",measure)
	variant(cave,true,false)
	reference_ground.free()
	for part in legacy_parts: part.free()
	legacy_parts.clear()
	var full:=await capture_grade(label+"-full",measure)
	comparisons.append(exact_compare(label+"-full-R",r,full,true))
	var lights:=lighting_contract(cave)
	if not grade_contract(cave,2): failures.append("full profile "+label)
	for grade in [1,0]:
		world._set_slice_quality(grade)
		var image:=await capture_grade(label+("-balanced" if grade==1 else "-low"),measure)
		compare_grade(label,full,image,cave,grade,lights)
		if guardian and not guardian_cue(): failures.append("guardian cue "+label)
	world._set_slice_quality(2)
	var restored:=await shot(label+"-full-restored")
	comparisons.append(exact_compare(label+"-restored",full,restored,true))
	if not grade_contract(cave,2): failures.append("full restore profile "+label)

func quality_baseline() -> void:
	for quality in [0,1,2]:
		world._set_slice_quality(quality)
		await sample("outside-"+str(quality),60,quality==2)
	if not world._cross_cave(true): failures.append("entry"); return
	for view in ["entry","crystals","guardian"]:
		place({"entry":Cave.ARRIVAL,"crystals":Cave.ORIGIN+Vector2(480,366),"guardian":Cave.GUARDIAN_HOME+Vector2(36,0)}[view])
		if view=="guardian": await prepare_guardian()
		world._set_slice_quality(2)
		await sample("1366x768-"+view+"-full",60,true)
	place(Cave.EXIT_POINT)
	if not world._cross_cave(false): failures.append("exit")
	place(Cave.RETURN_POINT)
	await sample("return",60,true)

func quality_matrix() -> void:
	for quality in [0,1,2]:
		world._set_slice_quality(quality)
		await sample("outside-"+str(quality),60,quality==2)
	world._set_slice_quality(0)
	if not world._cross_cave(true): failures.append("low entry"); return
	place(Cave.ARRIVAL)
	var cave: Node=world.stream.loaded[Cave.REGION_ID]
	if not grade_contract(cave,0): failures.append("low entry profile")
	var views:=[["entry",Cave.ARRIVAL],["crystals",Cave.ORIGIN+Vector2(480,366)],
		["guardian",Cave.GUARDIAN_HOME+Vector2(36,0)],["secret",Cave.SECRET_CHEST]]
	for dims in [Vector2i(1366,768),Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=dims
		for i in 4: await RenderingServer.frame_post_draw
		for view in views:
			cave.set_secret_state(view[0]=="secret",view[0]=="secret")
			place(view[1])
			if view[0]=="guardian" and dims==Vector2i(1366,768): await prepare_guardian()
			await quality_view(cave,"%dx%d-%s"%[dims.x,dims.y,view[0]],dims==Vector2i(1366,768) and view[0]!="secret",view[0]=="guardian")
		cave.set_secret_state(false,false)
		var centers: Dictionary={}
		for step in 5:
			place(Cave.ORIGIN+Vector2(480,620-step*42))
			await quality_view(cave,"%dx%d-pan-%d"%[dims.x,dims.y,step],false,false)
			centers[str(world._camera.get_screen_center_position())]=true
		if centers.size()<4: failures.append("camera did not move "+str(dims))
	root.size=Vector2i(1366,768)
	world._set_slice_quality(0)
	place(Cave.EXIT_POINT)
	if not world._cross_cave(false): failures.append("low exit")
	place(Cave.RETURN_POINT)
	if world._cave_veil.visible or world._cave_player_light.enabled or world.stream.loaded.has(Cave.REGION_ID): failures.append("outside cave surfaces active")
	world._set_slice_quality(2)
	await sample("return",60,true)
	# Positive control for the actual seam detector (not a product image).
	var plain:=Image.create_empty(640,360,false,Image.FORMAT_RGBA8)
	plain.fill(Color(0.2,0.2,0.2))
	var striped:=plain.duplicate() as Image
	striped.fill_rect(Rect2i(80,0,80,360),Color(0.3,0.3,0.3))
	var negative:=seam_score(plain,striped)
	if negative.seam_pass: failures.append("seam negative not detected")
	print("P8_SEAM_NEGATIVE ",JSON.stringify(negative))


func write_result() -> void:
	var file:=FileAccess.open(folder.path_join("cave.json"),FileAccess.WRITE)
	if not file: failures.append("result file"); return
	file.store_string(JSON.stringify({"adapter":RenderingServer.get_video_adapter_name(),"rows":samples,
		"errors":failures,"comparisons":comparisons,"diagnostic_comparisons":matrix_rows,"quality_comparisons":quality_rows,
		"visual_status":"PASS" if comparisons.size()>0 and candidate_failures==0 else ("NOT_TESTED" if comparisons.is_empty() else "FAIL")},"\t"))
	file.close()

func sample(label: String, n: int, screenshot:=false) -> void:
	for i in 12: await RenderingServer.frame_post_draw
	var times:=PackedFloat64Array()
	var draws:=0.0
	var objects:=0.0
	var primitives:=0.0
	var previous:=Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		times.append((now-previous)/1000.0)
		previous=now
		draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objects+=Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		primitives+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	times.sort()
	var row: Dictionary=world.probe._summary(times)
	row.merge({"label":label,"p50_ms":snappedf(world.probe._percentile(times,0.5),0.01),
		"draws":draws/n,"objects":objects/n,"primitives":primitives/n,
		"position":str(world.player.position),"window":str(root.size),"quality":world._slice_quality,
		"regions":str(world.stream.loaded.keys()),"vsync":DisplayServer.window_get_vsync_mode()})
	print("P8_CAVE ",JSON.stringify(row))
	samples.append(row)
	if screenshot:
		capture=root.get_texture().get_image()
		if capture.save_png(folder.path_join(label+".png"))!=OK: failures.append(label)

func place(point: Vector2) -> void:
	world.player.position=point
	world.player.reset_physics_interpolation()
	world._update_environment()
	world._update_context()
	world._activate_player_camera()
	world._camera.reset_smoothing()
	world._camera.force_update_scroll()
	world.hud._toast_card.hide()
	if world._cave_fade_tween and world._cave_fade_tween.is_valid(): world._cave_fade_tween.kill()
	world._cave_fade.modulate.a=0.0

func run() -> void:
	if get_tree().current_scene:
		get_tree().unload_current_scene()
		await get_tree().process_frame
	folder=OS.get_environment("P8_OUTPUT")
	if folder.is_empty() or DisplayServer.get_name()=="headless": get_tree().quit(2); return
	DirAccess.make_dir_recursive_absolute(folder)
	Engine.max_fps=0
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(1366,768)
	world=Scene.instantiate()
	world.boot_mode=&"fresh"
	world.persistence_enabled=false
	root.add_child(world)
	world.stream.ensure_region(&"hollow")
	world.stream.update_position(Cave.OUTSIDE_PORTAL)
	world.set_process(false)
	world.set_physics_process(false)
	world.clock.set_process(false)
	place(Cave.OUTSIDE_PORTAL)
	world.lifecycle.advance(world.clock.hours,world.player.position)
	if "--quality-matrix" in OS.get_cmdline_user_args() or "--quality-baseline" in OS.get_cmdline_user_args():
		if "--quality-matrix" in OS.get_cmdline_user_args(): await quality_matrix()
		else: await quality_baseline()
		write_result()
		print("P8_QUALITY_DONE ",JSON.stringify({"errors":failures,"exact":comparisons.size(),"lower":quality_rows.size()}))
		world.free()
		get_tree().quit(0 if failures.is_empty() else 1)
		return
	if "--negative-visual-control" in OS.get_cmdline_user_args():
		if not world._cross_cave(true): get_tree().quit(3); return
		place(Cave.ARRIVAL)
		var original:=await shot("negative-reference")
		var altered:=original.duplicate() as Image
		var pixel:=altered.get_pixel(5,5)
		altered.set_pixel(5,5,Color(1.0-pixel.r,pixel.g,pixel.b,pixel.a))
		comparisons.append(exact_compare("negative-control",original,altered,true))
		write_result()
		world.free()
		get_tree().quit(0 if failures.is_empty() else 1)
		return
	if "--visual-matrix" in OS.get_cmdline_user_args():
		if not world._cross_cave(true): get_tree().quit(3); return
		await visual_matrix(world.stream.loaded[Cave.REGION_ID])
		world.free()
		get_tree().quit(0 if failures.is_empty() else 1)
		return
	if "--probe-smoke" in OS.get_cmdline_user_args():
		world._set_slice_quality(2)
		if not world._cross_cave(true): get_tree().quit(3); return
		place(Cave.ARRIVAL)
		await reference(world.stream.loaded[Cave.REGION_ID],"entry")
		write_result()
		print("P8_PROBE_SMOKE ",JSON.stringify(comparisons))
		world.free()
		get_tree().quit(0 if failures.is_empty() else 1)
		return
	for quality in 3:
		world._set_slice_quality(quality)
		await sample("outside-"+str(quality),60)
	if not world._cross_cave(true): get_tree().quit(3); return
	place(Cave.ARRIVAL)
	var cave: Node=world.stream.loaded[Cave.REGION_ID]
	var torches: Array=[]
	var crystals: Array=[]
	for child in cave.get_children():
		if child is PointLight2D and child.visible:
			if child.position in Cave.TORCHES: torches.append(child)
			else: crystals.append(child)
	if torches.size()!=18 or crystals.size()!=4: failures.append("lamp count")
	for view in ["entry","crystals","guardian"]:
		place({"entry":Cave.ARRIVAL,"crystals":Cave.ORIGIN+Vector2(480,366),"guardian":Cave.GUARDIAN_HOME+Vector2(36,0)}[view])
		if view=="guardian":
			world._physics_process(1.0/60.0)
			await get_tree().physics_frame
			var cue:=false
			for enemy in world.combat.extra_threats:
				if enemy.id==Cave.GUARDIAN_ID: cue=is_instance_valid(enemy.actor) and enemy.actor.is_visible_in_tree() and enemy.actor.guardian_cue_active()
			if not cue: failures.append("guardian tell")
		for quality in 3:
			world._set_slice_quality(quality)
			await sample(view+"-"+str(quality),60,quality==1)
		world._set_slice_quality(1)
		if "--paired" in OS.get_cmdline_user_args():
			await reference(cave,view,true,true)
		if view=="guardian" and OS.get_environment("P8_VIDEO")=="1":
			DirAccess.make_dir_recursive_absolute(folder.path_join("frames"))
			for frame in 180:
				if frame==9: Input.action_press(&"move_down")
				if frame==44: Input.action_release(&"move_down")
				if frame==66: Input.action_press(&"move_up")
				if frame==98: Input.action_release(&"move_up")
				world._physics_process(1.0/60.0)
				await get_tree().physics_frame
				if frame%3==0:
					await RenderingServer.frame_post_draw
					if root.get_texture().get_image().save_png(folder.path_join("frames/%03d.png"%int(frame/3)))!=OK: failures.append("video")
		if view!="crystals": continue
		for group in ["torches","crystals","player","all","veil","actors","geometry"]:
			for lamp in torches: lamp.enabled=group not in ["torches","all"]
			for lamp in crystals: lamp.enabled=group not in ["crystals","all"]
			world._cave_player_light.enabled=group not in ["player","all"]
			world._cave_veil.visible=group!="veil"
			world._actors.visible=group!="actors"
			if group=="geometry":
				RenderingServer.canvas_item_clear(cave.get_canvas_item())
				for child in cave.get_children():
					if child is Node2D and child.show_behind_parent: child.hide()
			await sample("without-"+group,40)
		cave.queue_redraw()
		for child in cave.get_children():
			if child is Node2D and child.show_behind_parent: child.show()
		root.size=Vector2i(960,540)
		await sample("reduced",40)
		root.size=Vector2i(1366,768)
		await sample("restored",40)
	place(Cave.EXIT_POINT)
	if not world._cross_cave(false): failures.append("exit")
	place(Cave.RETURN_POINT)
	await sample("return",60)
	if root.get_texture().get_image().get_width()<900: failures.append("render resolution")
	write_result()
	print("P8_DONE ",failures)
	world.free()
	get_tree().quit(0 if failures.is_empty() else 1)
