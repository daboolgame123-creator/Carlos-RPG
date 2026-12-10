extends "res://verify_cave_playthrough.gd"
## Compare real ordinary attacks on canonical monsters. No synthetic
## strike clocks, direct HP edits, terrain edits or player immunity.
const CASES: Array[Dictionary]=[
	{"kind":&"slime","id":&"slime_glade","gap":24.0,"method":&"slime_cue_pose"},
	{"kind":&"bear","id":&"wind_ridge_bear","gap":30.0,"method":&"bear_cue_pose"},
	{"kind":&"armored","id":&"armored_ruin","gap":27.0,"method":&"armored_cue_pose"}
]
const FRAME_COUNT:=72
var variant:=""
var output_dir:=""
var visual:=false
var records: Array[Dictionary]=[]
var stills: Array[Dictionary]=[]
var baseline: Dictionary={}
var traces: Dictionary={}
var snapshots: Dictionary={}

func setup(spec: Dictionary) -> Node:
	metrics={"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var t:=get_threat(n,spec.id)
	expect(not t.is_empty() and t.kind==spec.kind and t.hp==Combat.SPECIES[spec.kind].hp,"native target "+str(spec.kind))
	if t.is_empty(): return n
	n.stream.ensure_region(t.region)
	await physics_frame; await physics_frame
	# Establish a legal initial side-by-side pose using the actual terrain.
	# This is fixture setup only, followed by normal input/world ticks.
	var circle:=CircleShape2D.new()
	circle.radius=7.0
	var q:=PhysicsShapeQueryParameters2D.new()
	q.shape=circle
	q.collision_mask=1
	var found:=false
	for direction in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP,Vector2(1,1).normalized(),Vector2(-1,1).normalized(),Vector2(1,-1).normalized(),Vector2(-1,-1).normalized()]:
		var point: Vector2=t.home+direction*float(spec.gap)
		q.transform=Transform2D(0.0,point)
		if not n.player.get_world_2d().direct_space_state.intersect_shape(q,1).is_empty(): continue
		if n.combat._blocked(point,t.home): continue
		n.player.position=point
		found=true
		break
	expect(found,"native legal initial position "+str(spec.kind))
	n._update_context()
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	await physics_frame; await physics_frame
	expect(is_instance_valid(t.actor),"native loaded actor "+str(spec.kind))
	return n

func cue_check(spec: Dictionary,t: Dictionary) -> void:
	if variant!="candidate": return
	var a: Node=t.actor
	expect(not a.uses_ground_warning() and a.has_method(spec.method),"body-only cue "+str(spec.kind))
	if not a.has_method(spec.method): return
	var pose: Dictionary=a.call(spec.method)
	var phase: StringName=&"idle"
	if a.pursuit_phase==&"":
		if a._warn_time>0.0: phase=&"prepare"
		elif a.swing>0.0: phase=&"strike"
	expect(pose.phase==phase and pose.aim.is_finite() and float(pose.amount)>=0.0 and float(pose.amount)<=1.0,"native cue phase")
	if phase==&"prepare":
		expect(pose.aim==a._warn_aim,"committed native aim")
		match spec.kind:
			&"slime": expect(pose.scale.x>1.0 and pose.scale.y<1.0 and pose.scale.y>=0.65,"compressed slime")
			&"bear": expect(pose.paw.y<-12.0 and pose.body.is_finite(),"raised claw")
			&"armored":
				var expected: Vector2=pose.aim*lerpf(10.0,5.0,float(pose.amount))+Vector2(0,lerpf(-8.0,-19.0,float(pose.amount)))
				expect(pose.shield.is_finite() and pose.shield.is_equal_approx(expected) and pose.body.is_finite(),"loaded shield along native aim")
	elif phase==&"strike":
		expect(pose.aim==a.attack_facing,"native impact direction")
		match spec.kind:
			&"slime": expect(pose.scale.x<1.0 and pose.scale.y>1.0,"released slime")
			&"bear": expect(pose.paw.x>15.0,"extended claw")
			&"armored": expect(pose.shield.is_finite(),"extended shield")

func tick_record(n: Node,t: Dictionary) -> Dictionary:
	var a: Node=t.actor
	return {"player_hp":n.player.hp,"player_position":n.player.position,"enemy_hp":t.hp,"enemy_position":t.position,"engaged":t.engaged,"windup":t.windup,"lunge":t.lunge,"cooldown":t.cooldown,"step_clock":t.step_clock,"aim":t.aim,"swing":a.swing,"warn_time":a._warn_time,"warn_duration":a._warn_duration,"warn_aim":a._warn_aim,"pursuit_phase":a.pursuit_phase,"guarding":a.guarding,"xp":n.progression.state.total_xp,"stamina":n.combat.resources.state.stamina,"world_hour":n.clock.hours}

func capture(n: Node,tag: String) -> void:
	for i in range(12):
		n._process(DT)
		await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.is_empty():
		expect(false,"native viewport empty "+tag)
		return
	var path:=output_dir.path_join(variant+"-"+tag+".png")
	expect(img.save_png(path)==OK,"capture "+tag)
	stills.append({"tag":tag,"sha256":FileAccess.get_sha256(path),"width":img.get_width(),"height":img.get_height()})
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	print("CARLOS_BODY_CUE_THUMB ",variant,"-",tag," ",Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.78)))

func exercise(spec: Dictionary) -> void:
	label=str(spec.kind)
	var n:=await setup(spec)
	var t:=get_threat(n,spec.id)
	if t.is_empty() or not is_instance_valid(t.actor):
		expect(false,"missing actual actor")
		n.free(); await process_frame
		return
	cue_check(spec,t)
	if visual: await capture(n,label+"-idle")
	var trace: Array[Dictionary]=[]
	var mid: Dictionary={}
	var saw_prepare:=false
	var saw_strike:=false
	var saw_damage:=false
	var captured_prepare:=false
	var captured_strike:=false
	var restored:=false
	var initial_hp: int=n.player.hp
	var prepare_ticks:=0
	for i in range(FRAME_COUNT):
		await frame(n)
		t=get_threat(n,spec.id)
		if not expect(is_instance_valid(t.actor),"same native enemy"): break
		var a: Node=t.actor
		cue_check(spec,t)
		trace.append(tick_record(n,t))
		if a._warn_time>0.0 and a.pursuit_phase==&"":
			saw_prepare=true
			prepare_ticks+=1
			if not captured_prepare and not restored and a._warn_time<=float(a._warn_duration)*0.5:
				if visual:
					await capture(n,label+"-prepare")
					captured_prepare=true
				else:
					var state: Dictionary=n._snapshot.capture(n)
					expect(n._snapshot.validate(state).ok and n.world_audit().valid,"actual mid-preparation snapshot")
					mid=state.duplicate(true)
					var store=Store.new(n._snapshot.validate,"user://saves/tests/body-cue-"+variant+"-"+label)
					var write: Dictionary=store.write(state)
					var read: Dictionary=store.read()
					expect(write.ok and read.ok and read.get("state",{})==state,"actual disk parity")
					if read.ok:
						var pose_before: Dictionary=a.call(spec.method) if variant=="candidate" else {}
						n.free(); await process_frame
						n=game(read.state)
						await physics_frame; await physics_frame
						t=get_threat(n,spec.id)
						expect(n.load_result.ok and n._snapshot.capture(n)==state and n.world_audit().valid,"exact live restored snapshot")
						if variant=="candidate": expect(t.actor.call(spec.method)==pose_before,"derived pose restored with no new fields")
						restored=true
		if t.actor.swing>0.0 and t.actor.pursuit_phase==&"":
			saw_strike=true
			if visual and not captured_strike:
				await capture(n,label+"-strike")
				captured_strike=true
		if n.player.hp<initial_hp: saw_damage=true
		if n.player.hp<=0: break
	expect(trace.size()==FRAME_COUNT and saw_prepare and saw_strike and saw_damage,"native ordinary timeline and damage")
	expect(n.world_audit().valid,"world conserved")
	if visual:
		expect(captured_prepare and captured_strike,"real preparation and strike rendered")
	else:
		expect(restored and not mid.is_empty(),"actual save during preparation")
		traces[label]=trace
		snapshots[label]=mid
		if variant=="candidate":
			expect(baseline.get("traces",{}).get(label,[])==trace,"exact original gameplay trace")
			expect(baseline.get("snapshots",{}).get(label,{})==mid,"exact original saved fields")
	records.append({"kind":spec.kind,"frames":trace.size(),"prepare_ticks":prepare_ticks,"damage":initial_hp-n.player.hp,"restored":restored,"saw_prepare":saw_prepare,"saw_strike":saw_strike})
	release_controls()
	n.free(); await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--variant="): variant=arg.trim_prefix("--variant=")
		elif arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		elif arg=="--visual": visual=true
	if variant not in ["baseline","candidate"] or output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	if visual:
		if DisplayServer.get_name()=="headless":
			quit(2)
			return
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(960,540)
	elif variant=="candidate":
		var file:=FileAccess.open(output_dir.path_join("ordinary-baseline.bin"),FileAccess.READ)
		if file==null:
			quit(2)
			return
		baseline=file.get_var(false)
		file.close()
	for spec in CASES: await exercise(spec)
	expect(records.size()==3,"all three native monsters")
	if visual:
		expect(stills.size()==9,"nine native frames per version")
	elif variant=="baseline":
		var file:=FileAccess.open(output_dir.path_join("ordinary-baseline.bin"),FileAccess.WRITE)
		if file==null: expect(false,"baseline manifest write")
		else:
			file.store_var({"traces":traces,"snapshots":snapshots})
			file.close()
	var proof: Dictionary={"variant":variant,"visual":visual,"checks":checks,"errors":errors,"records":records,"stills":stills}
	var file:=FileAccess.open(output_dir.path_join(variant+("-visual.json" if visual else "-trace.json")),FileAccess.WRITE)
	if file==null: expect(false,"proof write")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_BODY_CUE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
