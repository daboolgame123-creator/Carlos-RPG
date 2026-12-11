extends "res://lab_p5b_e2b_parent.gd"
## Original E2B return geometry, plus all supported ordinary kinds,
## clear controls, mirrored/rotated layouts, bounded unreachable walls.
## Actual combat.tick / Actor.drive; legal initial placement only.
const ORDINARY_KINDS: Array[StringName]=[&"wolf",&"goblin",&"slime",&"bear",&"armored",&"goblin_veteran"]
var save_rows: Array[Dictionary]=[]

func corrected_return(kind: StringName,layout: String) -> void:
	label="return-"+str(kind)+"-"+layout
	var x:=fixture_probe(kind,Vector2(260,-30))
	var c: Node=x.combat
	var p: Node=x.player
	var t: Dictionary=x.enemy
	var a: Node=t.actor
	var base: Dictionary=Combat.SPECIES[kind]
	var start:=Vector2(70,0)
	var size:=Vector2(8,64)
	if layout=="short": size=Vector2(8,16)
	elif layout=="mirror": start=Vector2(-70,0)
	elif layout=="rotated":
		start=Vector2(0,70)
		size=Vector2(64,8)
	elif layout=="unreachable": size=Vector2(8,400)
	a.position=PROBE_HOME+start
	t.position=a.position
	a.reset_physics_interpolation()
	if layout!="open": wall(x.scene,start*0.5,size)
	await physics_frame; await physics_frame
	expect(c._blocked(a.position,t.home)==(layout!="open") and local_clear(a,float(base.radius)),"legal actual return fixture "+label)
	expect(p.position.distance_to(t.home)>float(base.leash),"outside response "+label)
	var trace: Array[Dictionary]=[]
	var arrived:=-1
	var still_ticks:=0
	var unsafe:=0
	var distance_travel:=0.0
	var direction_reversals:=0
	var last_side:=0.0
	var side_axis:=start.normalized().orthogonal()
	for i in range(240):
		var before: Vector2=a.position
		c.tick(DT)
		var motion: Vector2=a.position-before
		distance_travel+=motion.length()
		if motion.length()<0.04: still_ticks+=1
		var lateral:=motion.dot(side_axis)
		if absf(lateral)>0.04:
			if last_side!=0.0 and signf(lateral)!=last_side: direction_reversals+=1
			last_side=signf(lateral)
		if not local_clear(a,float(base.radius)) or a.position.distance_to(t.home)>float(base.leash)+0.1: unsafe+=1
		expect(not t.engaged and t.windup==0.0 and t.lunge==0.0 and p.hp==8 and not c.pursuit_memory.has(t.id),"return cannot reacquire hidden/outside player "+label)
		expect(motion.length()<=float(base.speed)*DT+0.05,"real bounded movement speed "+label)
		if layout=="open":
			expect(a.position.distance_to(before.move_toward(t.home,float(base.speed)*DT))<0.02,"clear direct gait unchanged "+label)
		trace.append({"tick":i,"enemy":a.position,"motion":motion,"home_gap":a.position.distance_to(t.home)})
		if a.position.distance_to(t.home)<=0.5:
			arrived=i
			break
		await physics_frame
	expect(unsafe==0 and a.hp==int(base.hp),"feet, health and home radius safe "+label)
	if layout=="unreachable":
		expect(arrived<0 and still_ticks>120 and direction_reversals==0 and distance_travel<70.0,"no legal detour: stable bounded rest, not oscillation "+label)
	else:
		expect(arrived>=0 and a.position.distance_to(t.home)<=0.5,"return actually arrives "+label)
		expect(direction_reversals<=3 and distance_travel<175.0,"bounded non-oscillating detour "+label)
		if layout=="open": expect(direction_reversals==0 and absf(distance_travel-70.0)<0.5,"straight control length "+label)
	var row: Dictionary={"kind":kind,"layout":layout,"wall":size if layout!="open" else Vector2.ZERO,"arrived_tick":arrived,"frames":trace.size(),"stalled_ticks":still_ticks,"direction_reversals":direction_reversals,"travel":distance_travel,"remaining":a.position.distance_to(t.home),"unsafe_ticks":unsafe}
	return_rows.append(row)
	write_trace(label,{"case":row,"trace":trace})
	print("CARLOS_P5B_RETURN_CASE ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func relevant(n: Node,id: StringName) -> Dictionary:
	var t: Dictionary=get_threat(n,id)
	return {"position":t.actor.position,"hp":t.hp,"player_hp":n.player.hp,"engaged":t.engaged,"cooldown":t.cooldown,"windup":t.windup,"lunge":t.lunge,"mode":t.step_clock,"aim":t.aim,"memory":n.combat.pursuit_memory.get(id,{}).duplicate(true)}

# Two synthetic walls exist only inside this isolated test. They are not
# content or snapshot data. Recreate identical physics before continuing
# from a real on-disk canonical checkpoint, and compare subsequent ticks.
func disk_replay(n: Node,id: StringName,tag: String,center: Vector2,size: Vector2,steps: int) -> void:
	var state: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(state).ok and n.world_audit().valid,"canonical checkpoint "+tag)
	var store=Store.new(n._snapshot.validate,"user://saves/tests/p5b-"+tag)
	var saved: Dictionary=store.write(state)
	var read: Dictionary=store.read()
	expect(saved.ok and read.ok and read.get("state",{})==state,"disk parity "+tag)
	if not read.ok:
		n.free()
		await process_frame
		return
	var trace: Array[Dictionary]=[]
	for i in range(steps):
		n.player.drive(Vector2.ZERO,0.0,DT)
		n.combat.tick(DT)
		trace.append(relevant(n,id))
		await physics_frame
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"uninterrupted state valid "+tag)
	n.free()
	await process_frame
	var restored:=game(read.state)
	await physics_frame; await physics_frame
	var exact: bool=restored.load_result.ok and restored._snapshot.capture(restored)==state and restored.world_audit().valid
	expect(exact,"full live checkpoint restored "+tag)
	wall(restored,center-PROBE_HOME,size)
	await physics_frame; await physics_frame
	var replay: Array[Dictionary]=[]
	var equal:=true
	for i in range(steps):
		restored.player.drive(Vector2.ZERO,0.0,DT)
		restored.combat.tick(DT)
		var sample:=relevant(restored,id)
		replay.append(sample)
		var before: Dictionary=trace[i].duplicate(true)
		var after: Dictionary=sample.duplicate(true)
		var position_equal: bool=before.position.distance_to(after.position)<0.001
		before.erase("position")
		after.erase("position")
		equal=equal and position_equal and before==after
		await physics_frame
	expect(equal and restored._snapshot.validate(restored._snapshot.capture(restored)).ok and restored.world_audit().valid,"post-restore ticks and canonical state "+tag)
	var row: Dictionary={"tag":tag,"id":id,"exact":exact,"replay_equal":equal,"ticks":steps,"start":state.player.position}
	save_rows.append(row)
	write_trace("save-"+tag,{"case":row,"uninterrupted":trace,"restored":replay})
	print("CARLOS_P5B_SAVE_CASE ",JSON.stringify(row))
	restored.free()
	await process_frame

func native_return_save() -> void:
	label="native-return-save"
	var n:=await setup(Vector2(2200,306))
	var id:=&"wolf_road"
	var t: Dictionary=get_threat(n,id)
	if t.is_empty() or not is_instance_valid(t.actor):
		expect(false,"canonical wolf present")
		n.free()
		await process_frame
		return
	var home: Vector2=t.home
	var center:=home+Vector2(35,0)
	var size:=Vector2(8,64)
	t.actor.position=home+Vector2(70,0)
	t.position=t.actor.position
	t.actor.reset_physics_interpolation()
	wall(n,center-PROBE_HOME,size)
	await physics_frame; await physics_frame
	expect(n.combat._blocked(t.actor.position,home) and local_clear(t.actor,8.0) and n.player.position.distance_to(home)>150.0,"actual native return starts legally")
	for i in range(30):
		n.combat.tick(DT)
		await physics_frame
	expect(not t.engaged and absf(t.actor.position.y-home.y)>10.0 and t.actor.position.distance_to(home)>10.0 and local_clear(t.actor,8.0),"checkpoint during physical detour, not arrival")
	await disk_replay(n,id,"return-detour",center,size,100)

func native_recovery_save() -> void:
	label="native-recovery-save"
	var n:=await setup(Vector2(2694,216))
	var id:=&"slime_spring"
	var t: Dictionary=get_threat(n,id)
	if t.is_empty() or not is_instance_valid(t.actor):
		expect(false,"canonical slime present")
		n.free()
		await process_frame
		return
	var center: Vector2=t.home+Vector2(14,11)
	var size:=Vector2(4,12)
	wall(n,center-PROBE_HOME,size)
	await physics_frame; await physics_frame
	expect(not n.combat._blocked(t.actor.position,n.player.position) and local_clear(t.actor,8.0) and local_clear(n.player,7.0),"native recovery fixture legal")
	var impact:=-1
	var checkpoint:=false
	for i in range(100):
		var dir:=Vector2.DOWN if impact>=0 and i<=impact+12 else Vector2.ZERO
		n.player.drive(dir,180.0 if dir!=Vector2.ZERO else 0.0,DT)
		var blocked: bool=n.combat._blocked(t.actor.position,n.player.position)
		var memory: Dictionary=n.combat.pursuit_memory.get(id,{}).duplicate(true)
		var prev_hp: int=n.player.hp
		var cd: float=t.cooldown
		var was_engaged: bool=t.engaged
		n.combat.tick(DT)
		if impact<0 and n.player.hp<prev_hp and cd<=0.0 and t.cooldown>0.0: impact=i
		if impact>=0 and blocked and was_engaged and cd>DT and not memory.is_empty() and float(memory.left)>DT+0.000001:
			checkpoint=t.engaged and n.combat.pursuit_memory.has(id) and t.cooldown>0.0 and n.player.hp==prev_hp
			break
		await physics_frame
	expect(checkpoint,"real hit then hidden native recovery with valid memory")
	if not checkpoint:
		n.free()
		await process_frame
		return
	await disk_replay(n,id,"hidden-recovery",center,size,8)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	for kind in ORDINARY_KINDS:
		await corrected_return(kind,"open")
		await corrected_return(kind,"long")
	for kind in [&"wolf",&"goblin"]:
		await corrected_return(kind,"short")
		await corrected_return(kind,"unreachable")
	await corrected_return(&"wolf","mirror")
	await corrected_return(&"goblin","rotated")
	await native_return_save()
	await native_recovery_save()
	expect(return_rows.size()==18 and save_rows.size()==2,"complete return and active checkpoint matrix")
	var proof: Dictionary={"checks":checks,"errors":errors,"cases":return_rows,"saves":save_rows,"method":"native body sweeps in original E2B and extended bounded geometry; canonical disk replay after restoring identical temporary fixture"}
	write_trace("p5b-return",proof)
	print("CARLOS_P5B_RETURN_GATE ",JSON.stringify({"checks":checks,"errors":errors,"cases":return_rows.size(),"saves":save_rows.size()}))
	quit(0 if errors.is_empty() else 1)
