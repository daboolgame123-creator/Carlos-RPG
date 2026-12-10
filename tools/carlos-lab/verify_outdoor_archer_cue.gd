extends "res://verify_cave_playthrough.gd"
## Same real archer, same input frames and same save across old and new
## presentation. The diagnostic never edits combat or warning clocks.
const ARCHER:=&"archer_ridge"
const Pose=preload("res://combat_pose.gd")
var early_pull:=-1.0
var late_pull:=-1.0
var shots_seen:=0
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
	var t:=get_threat(n,ARCHER)
	expect(not t.is_empty() and t.hp==6 and is_instance_valid(t.actor),"canonical archer available")
	n.player.position=t.home+Vector2(110,0)
	n._update_context()
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	await physics_frame; await physics_frame
	expect(not n.combat._blocked(t.actor.global_position,n.player.global_position),"clear native shot corridor")
	return n

func check_cue(t: Dictionary) -> void:
	var a: Node=t.actor
	expect(not a.physical_archer and t.step_clock==0.0,"exterior legacy AI retained")
	if variant!="candidate": return
	var cue: Dictionary=a.archer_pose()
	expect(not a.uses_ground_warning() and not cue.red and not cue.kick,"no exterior ground warning or cave-only action")
	var expected: StringName=Pose.ARCHER_DRAW if a._warn_time>0.0 else (Pose.ARCHER_RELEASE if a.swing>0.0 else Pose.ARCHER_IDLE)
	expect(cue.action==expected and cue.nocked==(expected==Pose.ARCHER_DRAW),"body/arrow state derives from native clocks")
	expect(cue.bow.is_finite() and cue.string.is_finite() and cue.arrow_tip.is_finite(),"finite bow geometry")
	if expected==Pose.ARCHER_DRAW:
		expect(cue.aim.is_equal_approx(a._warn_aim) and (cue.arrow_tip-cue.string).normalized().is_equal_approx(a._warn_aim),"nocked arrow follows committed direction")
	elif expected==Pose.ARCHER_RELEASE:
		expect(cue.aim.is_equal_approx(a.attack_facing),"release follows committed strike")

func trace(n: Node) -> Dictionary:
	var t:=get_threat(n,ARCHER)
	return {"player_hp":n.player.hp,"player_position":n.player.position,"enemy_hp":t.hp,"enemy_position":t.position,"engaged":t.engaged,"windup":t.windup,"lunge":t.lunge,"cooldown":t.cooldown,"aim":t.aim,"swing":t.actor.swing,"warn_time":t.actor._warn_time,"warn_duration":t.actor._warn_duration,"warn_aim":t.actor._warn_aim,"xp":n.progression.state.total_xp,"stamina":n.combat.resources.state.stamina,"world_hour":n.clock.hours,"enemy_shots":n.combat.enemy_shots.duplicate(true),"mode":t.step_clock}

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
	print("CARLOS_OUTDOOR_ARCHER_THUMB ",variant,"-",tag," ",Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.78)))

func exercise() -> void:
	var n:=await setup()
	var t:=get_threat(n,ARCHER)
	check_cue(t)
	if visual: await capture(n,"idle")
	var prepare_ticks:=0
	var saved_once:=false
	var captured_prepare:=false
	var captured_late:=false
	var previous_shots:=0
	var captured_strike:=false
	for i in range(96):
		await frame(n)
		t=get_threat(n,ARCHER)
		if not expect(is_instance_valid(t.actor),"same native archer"): break
		check_cue(t)
		traces.append(trace(n))
		if t.windup>0.0:
			saw_prepare=true
			prepare_ticks+=1
			if prepare_ticks==9:
				var p: Dictionary=t.actor.archer_pose()
				early_pull=p.string.distance_to(p.bow)
				if visual:
					await capture(n,"prepare")
					captured_prepare=true
				else:
					var state: Dictionary=n._snapshot.capture(n)
					expect(n._snapshot.validate(state).ok and n.world_audit().valid,"native windup valid")
					mid_save=state.duplicate(true)
					var store=Store.new(n._snapshot.validate,"user://saves/tests/outdoor-archer-"+variant)
					var wrote: Dictionary=store.write(state)
					var read: Dictionary=store.read()
					expect(wrote.ok and read.ok and read.get("state",{})==state,"native windup disk parity")
					if read.ok:
						var pose_before: Dictionary=t.actor.archer_pose() if variant=="candidate" else {}
						n.free(); await process_frame
						n=game(read.state)
						await physics_frame; await physics_frame
						t=get_threat(n,ARCHER)
						expect(n.load_result.ok and n._snapshot.capture(n)==state and n.world_audit().valid,"exact windup scene restore")
						if variant=="candidate": expect(t.actor.archer_pose()==pose_before,"derived pose restored without new fields")
						saved_once=true
			if prepare_ticks==29:
				var p: Dictionary=t.actor.archer_pose()
				late_pull=p.string.distance_to(p.bow)
				if visual:
					await capture(n,"late-draw")
					captured_late=true
		var shot_count: int=n.combat.enemy_shots.size()
		if shot_count>previous_shots:
			for shot in n.combat.enemy_shots:
				expect(shot.owner==ARCHER and shot.damage==1 and shot.direction.is_equal_approx(t.aim),"native normal projectile and locked direction")
			shots_seen+=shot_count-previous_shots
		previous_shots=shot_count
		if t.actor.swing>0.0:
			saw_strike=true
			if visual and not captured_strike:
				await capture(n,"strike")
				captured_strike=true
		if n.player.hp<8: saw_damage=true
		if n.player.hp<=0: break
	expect(saw_prepare and saw_strike and saw_damage and shots_seen==1,"actual native draw, release, one damaging projectile")
	expect(early_pull>0.0 and late_pull>early_pull+6.0,"bowstring pull progresses before release")
	expect(n.world_audit().valid,"world conserved")
	if visual: expect(captured_prepare and captured_late and captured_strike and stills.size()==4,"four native frames")
	else:
		expect(saved_once and traces.size()==96,"complete comparison trace and actual save")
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
	var proof: Dictionary={"variant":variant,"visual":visual,"checks":checks,"errors":errors,"frames":traces.size(),"saw_prepare":saw_prepare,"saw_strike":saw_strike,"saw_damage":saw_damage,"stills":stills,"shots_seen":shots_seen,"early_pull":early_pull,"late_pull":late_pull}
	var file:=FileAccess.open(output_dir.path_join(variant+("-visual.json" if visual else "-trace.json")),FileAccess.WRITE)
	if file==null: expect(false,"manifest write")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_OUTDOOR_ARCHER_CUE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
