extends "res://verify_cave_playthrough.gd"
## Same real wolf, same input frames and same save across old and new
## presentation. The diagnostic never edits combat or warning clocks.
const WOLF:=&"forest_south_wolf"
var output_dir:=""
var variant:=""
var visual:=false
var traces: Array[Dictionary]=[]
var stills: Array[Dictionary]=[]
var mid_save: Dictionary={}
var saw_prepare:=false
var saw_strike:=false
var saw_damage:=false

func setup() -> Node:
	metrics={"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"forest")
	var t:=get_threat(n,WOLF)
	expect(not t.is_empty() and t.hp==6 and is_instance_valid(t.actor),"canonical wolf available")
	n.player.position=t.home+Vector2(-25,0)
	n._update_context()
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	await physics_frame; await physics_frame
	return n

func check_cue(t: Dictionary) -> void:
	if variant!="candidate": return
	var a: Node=t.actor
	expect(a.has_method("wolf_cue_pose") and not a.uses_ground_warning(),"wolf body-only presentation")
	if not a.has_method("wolf_cue_pose"): return
	var cue: Dictionary=a.call("wolf_cue_pose")
	var expected: StringName=&"prepare" if a._warn_time>0.0 else (&"strike" if a.swing>0.0 else &"idle")
	expect(cue.phase==expected and cue.origin.is_finite() and cue.scale.is_finite() and absf(cue.scale.x)>0.8 and cue.scale.y>=0.79 and cue.origin.length()<=5.0,"finite pose on native clock")
	if expected==&"prepare":
		expect(cue.aim==a._warn_aim and cue.head_drop>=1.5 and cue.scale.y<0.91,"body crouches in committed direction")
	elif expected==&"strike":
		expect(cue.aim==a.attack_facing and cue.head_drop<0.0,"body releases using committed strike")

func trace(n: Node) -> Dictionary:
	var t:=get_threat(n,WOLF)
	return {"player_hp":n.player.hp,"player_position":n.player.position,"enemy_hp":t.hp,"enemy_position":t.position,"engaged":t.engaged,"windup":t.windup,"lunge":t.lunge,"cooldown":t.cooldown,"aim":t.aim,"swing":t.actor.swing,"warn_time":t.actor._warn_time,"warn_duration":t.actor._warn_duration,"warn_aim":t.actor._warn_aim,"xp":n.progression.state.total_xp,"stamina":n.combat.resources.state.stamina,"world_hour":n.clock.hours}

func capture(n: Node,tag: String) -> void:
	# Render the current physics state; settle camera without new inputs.
	for i in range(12):
		n._process(DT)
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.is_empty():
		expect(false,"empty native viewport")
		return
	var path:=output_dir.path_join(variant+"-"+tag+".png")
	expect(img.save_png(path)==OK,"capture "+tag)
	stills.append({"tag":tag,"sha256":FileAccess.get_sha256(path),"width":img.get_width(),"height":img.get_height()})
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	print("CARLOS_WOLF_THUMB ",variant,"-",tag," ",Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.78)))

func exercise() -> void:
	var n:=await setup()
	var t:=get_threat(n,WOLF)
	check_cue(t)
	if visual: await capture(n,"idle")
	var prepare_ticks:=0
	var saved_once:=false
	var captured_prepare:=false
	var captured_strike:=false
	for i in range(55):
		await frame(n)
		t=get_threat(n,WOLF)
		if not expect(is_instance_valid(t.actor),"same native wolf"): break
		check_cue(t)
		traces.append(trace(n))
		if t.windup>0.0:
			saw_prepare=true
			prepare_ticks+=1
			if prepare_ticks==9:
				if visual:
					await capture(n,"prepare")
					captured_prepare=true
				else:
					var state: Dictionary=n._snapshot.capture(n)
					expect(n._snapshot.validate(state).ok and n.world_audit().valid,"native windup valid")
					mid_save=state.duplicate(true)
					var store=Store.new(n._snapshot.validate,"user://saves/tests/wolf-cue-"+variant)
					var wrote: Dictionary=store.write(state)
					var read: Dictionary=store.read()
					expect(wrote.ok and read.ok and read.get("state",{})==state,"native windup disk parity")
					if read.ok:
						var pose_before: Dictionary=t.actor.call("wolf_cue_pose") if variant=="candidate" else {}
						n.free(); await process_frame
						n=game(read.state)
						await physics_frame; await physics_frame
						t=get_threat(n,WOLF)
						expect(n.load_result.ok and n._snapshot.capture(n)==state and n.world_audit().valid,"exact windup scene restore")
						if variant=="candidate": expect(t.actor.call("wolf_cue_pose")==pose_before,"derived pose restored without new fields")
						saved_once=true
		if t.lunge>0.0 or t.actor.swing>0.0:
			saw_strike=true
			if visual and not captured_strike:
				await capture(n,"strike")
				captured_strike=true
		if n.player.hp<8: saw_damage=true
		if n.player.hp<=0: break
	expect(saw_prepare and saw_strike and saw_damage,"actual native preparation, strike, damage")
	expect(n.world_audit().valid,"world conserved")
	if visual: expect(captured_prepare and captured_strike and stills.size()==3,"three native frames")
	else:
		expect(saved_once and traces.size()==55,"complete comparison trace and actual save")
		var path:=output_dir.path_join("baseline-trace.bin")
		if variant=="baseline":
			var file:=FileAccess.open(path,FileAccess.WRITE)
			if file==null: expect(false,"baseline trace write")
			else:
				file.store_var({"trace":traces,"mid_save":mid_save})
				file.close()
		else:
			var file:=FileAccess.open(path,FileAccess.READ)
			if file==null: expect(false,"baseline trace absent")
			else:
				var old: Variant=file.get_var(false)
				file.close()
				expect(old is Dictionary and old.get("trace",[])==traces,"exact gameplay trace parity")
				expect(old is Dictionary and old.get("mid_save",{})==mid_save,"exact baseline mid-windup snapshot parity")
	release_controls()
	n.free(); await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		elif arg.begins_with("--variant="): variant=arg.trim_prefix("--variant=")
		elif arg=="--visual": visual=true
	if output_dir.is_empty() or variant not in ["baseline","candidate"]:
		quit(2)
		return
	if visual:
		if DisplayServer.get_name()=="headless":
			quit(2)
			return
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(960,540)
	DirAccess.make_dir_recursive_absolute(output_dir)
	await exercise()
	var proof: Dictionary={"variant":variant,"visual":visual,"checks":checks,"errors":errors,"frames":traces.size(),"saw_prepare":saw_prepare,"saw_strike":saw_strike,"saw_damage":saw_damage,"stills":stills}
	var file:=FileAccess.open(output_dir.path_join(variant+("-visual.json" if visual else "-trace.json")),FileAccess.WRITE)
	if file==null: expect(false,"manifest write")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_WOLF_CUE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
