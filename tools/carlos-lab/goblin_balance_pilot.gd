extends "res://verify_integrated_spacing.gd"
## WORLD-02C2B1: isolated counterfactual, not a production monster or save.
## Each process uses one exact disposable source variant. Never exports.
const Tactics=preload("res://goblin_tactics.gd")
var variant_id:=""
var output_dir:=""
var expected_hp:=0
var results: Array[Dictionary]=[]
var save_results: Array[Dictionary]=[]

func sample(family: StringName,policy: StringName,long_range: bool) -> Dictionary:
	var base: Dictionary=Weapons.DATA[family]
	if family==&"dagger": base=Combat.Dagger.normal_profile(base)
	var gap_start:=240.0 if long_range else minf(float(base.range)*0.8,75.0)
	var x:=fixture(family,&"goblin",gap_start)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	var tag:=variant_id+":"+str(family)+":"+str(policy)+":"+str(long_range)
	var tally: Dictionary={"actions":0,"hits":0,"damage":0,"received":0}
	c.player_attacked.connect(func() -> void: tally.actions+=1)
	enemy.damaged.connect(func(amount: int) -> void:
		if amount>0:
			tally.hits+=1
			tally.damage+=amount)
	p.damaged.connect(func(amount: int) -> void: tally.received+=amount)
	expect(enemy.hp==expected_hp and enemy.max_hp==expected_hp and t.hp==expected_hp,tag+" exact spawn")
	await physics_frame; await physics_frame
	var min_gap:=gap_start
	var min_stamina:=100.0
	var tells:=0
	var completed_tells:=0
	var interrupted_tells:=0
	var rushes:=0
	var guard_ticks:=0
	var previous_tell:=false
	var previous_rush:=false
	var focus_started:=false
	var guard_starts:=0
	var ticks:=0
	var modes: Dictionary={}
	var bounded:=true
	for i in range(720):
		if p.hp<=0 or enemy.hp<=0: break
		var offset: Vector2=enemy.position-p.position
		var aim:=offset.normalized()
		var gap:=offset.length()
		var profile: Dictionary=c.weapon_profile(family)
		# The actual ordinary dagger stroke extends the catalog reach by
		# NORMAL_REACH_BONUS. Keep the same reach used for the start gap.
		if family==&"dagger": profile=Combat.Dagger.normal_profile(profile)
		var reach: float=profile.range
		var direction:=Vector2.ZERO
		var warning: bool=t.windup>0.0
		var reacting:=policy==&"reactive" and warning
		if family==&"sword" and c.guard.active() and not warning:
			c.guard.cancel()
			c.sync_guard_view()
		if reacting:
			# Same visible native preparation clock for both variants. No
			# future impact knowledge, no immunity, no direct HP writes.
			if family in [&"sword",&"axe"] and t.windup<=0.15 and not c.guard.active():
				if c.begin_guard(aim):
					guard_starts+=1
					c.sync_guard_view()
			if not c.guard.active():
				direction=-aim if gap<float(enemy.warning_range)+13.0 else Vector2.ZERO
		else:
			if policy==&"retreat":
				var desired:=230.0 if long_range else minf(float(base.range)*0.88,100.0)
				if gap<desired and p.position.distance_to(HOME)<c.movement_leash(t)-16.0:
					direction=-aim
			elif policy==&"reactive" and gap>reach-3.0:
				direction=aim
			if i%6==0 and not c.guard.active() and gap<=reach:
				if policy==&"focus_first" and not focus_started:
					focus_started=c.begin_special(aim)
				else:
					c.attack(aim)
		# The active stance and committed aim remain authoritative.
		var factor:=movement_factor(c)
		if c.guard.active(): factor*=c.guard.movement_factor()
		p.drive(direction,WALK*factor,DT)
		var locked: Vector2=c.committed_heading()
		p.face_aim(locked if not locked.is_zero_approx() else aim)
		var before_hp: int=enemy.hp
		var before_poise: StringName=c.goblin_poise.phase(t.id)
		c.tick(DT)
		ticks+=1
		var now_tell: bool=t.windup>0.0
		if now_tell and not previous_tell: tells+=1
		if previous_tell and not now_tell:
			# Only count a completed preparation when the ordinary recovery
			# exists. A death or real stagger is an interruption instead.
			if enemy.hp==0 or c.goblin_poise.phase(t.id)==&"stagger" and before_poise!=&"stagger" or float(t.cooldown)<=0.0:
				interrupted_tells+=1
			else:
				completed_tells+=1
		previous_tell=now_tell
		var rushing: bool=t.step_clock==Tactics.RUSH and t.cooldown>0.0
		if rushing and not previous_rush: rushes+=1
		previous_rush=rushing
		if enemy.guarding: guard_ticks+=1
		if enemy.hp>0 and t.engaged:
			var mode:=str(int(t.step_clock))
			modes[mode]=int(modes.get(mode,0))+1
		min_gap=minf(min_gap,p.position.distance_to(enemy.position))
		min_stamina=minf(min_stamina,c.resources.state.stamina)
		bounded=bounded and enemy.hp<=before_hp and t.hp==enemy.hp and Combat.TERRITORIES[&"forest"].has_point(enemy.position) and enemy.position.distance_to(HOME)<=Combat.RANGED_RESPONSE_RADIUS+0.25
		await physics_frame
	expect(bounded,tag+" actual bounded physical encounter")
	expect(expected_hp-enemy.hp==tally.damage and 8-p.hp==tally.received,tag+" authoritative damage parity")
	expect(min_stamina>=0.0 and min_stamina<=100.0 and p.hp>=0 and enemy.hp>=0,tag+" finite pools")
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.test_enemy_survive and not c.resources.test_stamina and not p.test_no_death and not c.momentum.enabled,tag+" no cheats")
	if policy==&"focus_first": expect(focus_started,tag+" native focused action started")
	if family==&"dagger" and policy in [&"stationary",&"retreat"]:
		expect(tally.actions>0 and tally.hits>0,tag+" actual ordinary dagger contacts")
	var row: Dictionary={"variant":variant_id,"weapon":family,"policy":policy,"long_range":long_range,"seconds":ticks*DT,"enemy_start_hp":expected_hp,"enemy_hp":enemy.hp,"player_hp":p.hp,"actions":tally.actions,"hits":tally.hits,"damage_received":tally.received,"damage_dealt":tally.damage,"tells":tells,"completed_tells":completed_tells,"interrupted_tells":interrupted_tells,"rushes":rushes,"guard_ticks":guard_ticks,"player_guard_starts":guard_starts,"focus_started":focus_started,"min_gap":min_gap,"min_stamina":min_stamina,"engaged_mode_ticks":modes,"outcome":"win" if enemy.hp==0 and p.hp>0 else ("defeat" if p.hp<=0 else "timeout")}
	x.scene.free(); await process_frame
	return row

func get_goblin(n: Node) -> Dictionary:
	for t in n.combat.all_threats():
		if t.id==&"wind_tower_goblin": return t
	return {}

func save_fixture(n: Node,id: String,rows: Array[Dictionary]) -> void:
	var state: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(state).ok,id+" old state valid")
	expect(n.world_audit().valid,id+" world audit")
	var store=Store.new(n._snapshot.validate,"user://saves/tests/02c2b1-"+id)
	var written: Dictionary=store.write(state)
	var restored: Dictionary=store.read()
	expect(written.ok and restored.ok and restored.get("state",{})==state,id+" old actual disk roundtrip")
	if written.ok and restored.ok:
		rows.append({"id":id,"path":written.path,"sha256":FileAccess.get_sha256(written.path),"state":state})

func prepare_old_saves() -> void:
	var rows: Array[Dictionary]=[]
	var n= disk_game()
	save_fixture(n,"fresh",rows)
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"wind")
	n.player.position=Vector2(510,-246)
	n._update_context()
	await physics_frame; await physics_frame
	var t:=get_goblin(n)
	expect(not t.is_empty() and t.hp==7 and is_instance_valid(t.actor),"old goblin loaded at native spawn")
	if not t.is_empty() and is_instance_valid(t.actor):
		save_fixture(n,"loaded_full",rows)
		# Synthetic accounting fixture only, not a combat difficulty trial.
		expect(n.combat.damage_threat(t,t.actor,2,&"sword"),"old wounded damage")
		save_fixture(n,"wounded",rows)
		expect(n.combat.damage_threat(t,t.actor,5,&"sword"),"old actual death")
		expect(t.hp==0 and n.progression.state.total_xp==70 and t.loot,"old unpaid corpse XP")
		save_fixture(n,"dead_unpaid",rows)
		expect(n.progression.state.total_xp==70,"old character XP retained")
	n.free(); await process_frame
	expect(rows.size()==4,"four verified old fixtures")
	var file:=FileAccess.open(output_dir.path_join("old-fixtures.bin"),FileAccess.WRITE)
	if file==null: expect(false,"old fixture index write")
	else:
		file.store_var(rows)
		file.close()

func inspect_old_saves() -> void:
	var file:=FileAccess.open(output_dir.path_join("old-fixtures.bin"),FileAccess.READ)
	if file==null:
		expect(false,"old fixtures absent")
		return
	var raw: Variant=file.get_var(false)
	file.close()
	if not raw is Array or raw.size()!=4:
		expect(false,"old fixture count")
		return
	var n=disk_game()
	for entry in raw:
		var state: Dictionary=entry.state
		var before: Dictionary=state.duplicate(true)
		var direct: Dictionary=n._snapshot.validate(state)
		var store=Store.new(n._snapshot.validate,"user://saves/tests/02c2b1-"+str(entry.id))
		var read: Dictionary=store.read()
		var hash_matches: bool=FileAccess.get_sha256(entry.path)==entry.sha256
		expect(hash_matches and before==state,"old fixture was not mutated "+str(entry.id))
		expect(bool(direct.ok)==bool(read.ok),"disk and semantic decision parity "+str(entry.id))
		if expected_hp==7: expect(read.ok and read.get("state",{})==before,"baseline exact old restore "+str(entry.id))
		# A rejection in the counterfactual is evidence of incompatibility,
		# NOT permission to loosen the save validator or ship this variant.
		var record: Dictionary={"variant":variant_id,"id":entry.id,"accepted":read.ok,"error":direct.get("error",""),"unchanged":hash_matches}
		save_results.append(record)
		print("CARLOS_GOBLIN_SAVE ",JSON.stringify(record))
	n.free(); await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--variant="): variant_id=arg.trim_prefix("--variant=")
		elif arg.begins_with("--hp="): expected_hp=int(arg.trim_prefix("--hp="))
		elif arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if variant_id not in ["control","hp_only","tactical"] or expected_hp not in [7,12] or output_dir.is_empty():
		quit(2)
		return
	expect(Combat.SPECIES[&"goblin"].hp==expected_hp,"expected source variant")
	DirAccess.make_dir_recursive_absolute(output_dir)
	if variant_id=="control": await prepare_old_saves()
	await inspect_old_saves()
	for family in FAMILIES:
		for policy: StringName in [&"stationary",&"retreat",&"reactive",&"focus_first"]:
			var row: Dictionary=await sample(family,policy,false)
			results.append(row)
			print("CARLOS_GOBLIN_PILOT ",JSON.stringify(row))
	for policy: StringName in [&"stationary",&"retreat"]:
		var row: Dictionary=await sample(&"bow",policy,true)
		results.append(row)
		print("CARLOS_GOBLIN_PILOT ",JSON.stringify(row))
	expect(results.size()==22 and save_results.size()==4,"complete bounded matrix")
	var proof: Dictionary={"variant":variant_id,"hp":expected_hp,"checks":checks,"errors":errors,"rows":results,"old_saves":save_results,"method":"isolated native Godot 60Hz combat fixture; no direct damage in fights; separate synthetic old save ledger fixtures; no human or production acceptance"}
	var out:=FileAccess.open(output_dir.path_join(variant_id+".json"),FileAccess.WRITE)
	if out==null: expect(false,"proof write")
	else:
		out.store_string(JSON.stringify(proof,"\t"))
		out.close()
	print("CARLOS_GOBLIN_PILOT_SUMMARY ",JSON.stringify({"variant":variant_id,"checks":checks,"errors":errors,"rows":results.size(),"old_saves":save_results.size()}))
	quit(0 if errors.is_empty() else 1)
