extends "res://verify_integrated_spacing.gd"
## WORLD-02C2B2: native independent species and exact save contracts.
## Each process uses one exact disposable source variant. Never exports.
const Tactics=preload("res://goblin_tactics.gd")
var variant_id:=""
var output_dir:=""
var expected_hp:=0
var mode:=""
const VETERAN_ID:=&"lab_veteran_goblin"
const VETERAN_KIND:=&"goblin_veteran"
const Growth=preload("res://progression.gd")
var results: Array[Dictionary]=[]
var save_results: Array[Dictionary]=[]

func sample(family: StringName,policy: StringName,long_range: bool) -> Dictionary:
	var base: Dictionary=Weapons.DATA[family]
	if family==&"dagger": base=Combat.Dagger.normal_profile(base)
	var gap_start:=240.0 if long_range else minf(float(base.range)*0.8,75.0)
	var kind: StringName=VETERAN_KIND if variant_id=="veteran" else &"goblin"
	var x:=fixture(family,kind,gap_start)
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
		n.player.position=t.home+Vector2(20,0)
		n._update_context()
		await physics_frame; await physics_frame
		expect(n.combat.collect_loot() and not n.combat.collect_loot(),"old paid corpse once")
		save_fixture(n,"dead_paid",rows)
	n.free(); await process_frame
	expect(rows.size()==5,"five verified old fixtures")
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
	if not raw is Array or raw.size()!=5:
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
		expect(read.ok and read.get("state",{})==before,"exact old file read "+str(entry.id))
		if read.ok:
			var restored:=disk_game(read.state)
			var expected: Dictionary=before.duplicate(true)
			if mode=="roster":
				var new_record: Dictionary=restored._snapshot.capture(restored).extensions.lifecycle.extra.back()
				expect(new_record.id==VETERAN_ID and new_record.kind==VETERAN_KIND and new_record.hp==0 and not new_record.loot and new_record.pose.is_empty(),"append only dormant veteran")
				expected.extensions.lifecycle.extra.append(new_record)
				expected.extensions.lifecycle.lives[VETERAN_ID]={"generation":-1,"died_at":-1.0,"due":before.clock.hours}
				expected.extensions.progression.encounters[VETERAN_ID]=Growth._encounter(0,-1)
			expect(restored.load_result.ok and restored._snapshot.capture(restored)==expected and restored.world_audit().valid,"actual scene restore and exact old fields "+str(entry.id))
			restored.free(); await process_frame
		# A rejection in the counterfactual is evidence of incompatibility,
		# NOT permission to loosen the save validator or ship this variant.
		var record: Dictionary={"variant":variant_id,"id":entry.id,"accepted":read.ok,"error":direct.get("error",""),"unchanged":hash_matches}
		save_results.append(record)
		print("CARLOS_GOBLIN_SAVE ",JSON.stringify(record))
	n.free(); await process_frame

func find_veteran(n: Node) -> Dictionary:
	for t in n.combat.all_threats():
		if t.id==VETERAN_ID: return t
	return {}

func checkpoint(n: Node,tag: String) -> Dictionary:
	var state: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(state).ok and n.world_audit().valid,tag+" valid audit")
	var store=Store.new(n._snapshot.validate,"user://saves/tests/veteran-"+tag)
	var written: Dictionary=store.write(state)
	var read: Dictionary=store.read()
	expect(written.ok and read.ok and read.get("state",{})==state,tag+" exact disk")
	return state if written.ok and read.ok else {}

func veteran_lifecycle() -> void:
	var n:=disk_game()
	var t:=find_veteran(n)
	expect(not t.is_empty() and t.hp==0 and not t.loot,"new roster dormant")
	if t.is_empty():
		n.free(); await process_frame
		return
	var fresh: Dictionary=n._snapshot.capture(n)
	var invalid: Dictionary=fresh.duplicate(true)
	invalid.extensions.lifecycle.extra.back().kind=&"goblin"
	expect(not n._snapshot.validate(invalid).ok,"reject species identity substitution")
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"wind")
	n.player.position=t.home+Vector2(0,25)
	n._update_context()
	await physics_frame; await physics_frame
	expect(t.hp==12 and is_instance_valid(t.actor) and n.lifecycle.state.lives[VETERAN_ID].generation==0,"native veteran spawn")
	if not is_instance_valid(t.actor):
		n.free(); await process_frame
		return
	var circle:=CircleShape2D.new()
	circle.radius=9.0
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=circle
	query.collision_mask=1
	query.transform=Transform2D(0.0,t.home)
	expect(n.player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty(),"disposable test home terrain clear")
	expect(t.actor.kind==VETERAN_KIND and t.actor.max_hp==12 and not t.actor.uses_ground_warning(),"native veteran pose and HP")
	n.combat._tick_threat(t,t.actor,DT)
	expect(t.windup>0.0 and t.engaged,"native full tell begins")
	var saved:=checkpoint(n,"tell")
	if saved.is_empty():
		n.free(); await process_frame
		return
	n.free(); await process_frame
	n=disk_game(saved)
	t=find_veteran(n)
	expect(n.load_result.ok and n._snapshot.capture(n)==saved and t.windup>0.0 and is_instance_valid(t.actor),"veteran tell exact restore")
	if not is_instance_valid(t.actor):
		n.free(); await process_frame
		return
	for i in range(60):
		if t.windup<=0.0: break
		n.combat._tick_threat(t,t.actor,DT)
		await physics_frame
	expect(t.windup<=0.0,"restored native attack resolves")
	# Accounting fixture separate from the real five-weapon battle matrix.
	var xp: int=n.progression.state.total_xp
	var mastery: int=n.progression.state.masteries[&"sword"].xp
	var iron: int=n.trade.player[&"iron_ore"]
	expect(n.combat.damage_threat(t,t.actor,2,&"sword"),"authoritative partial veteran damage")
	expect(n.progression.state.total_xp==xp and n.progression.state.masteries[&"sword"].xp==mastery+20,"partial mastery only")
	checkpoint(n,"wounded")
	expect(n.combat.damage_threat(t,t.actor,10,&"sword"),"authoritative veteran death")
	expect(t.hp==0 and n.progression.state.total_xp==xp+120 and n.progression.state.masteries[&"sword"].xp==mastery+120,"one veteran reward and mastery")
	checkpoint(n,"dead_unpaid")
	expect(not n.combat.damage_threat(t,t.actor,10,&"sword"),"corpse cannot award again")
	n.player.position=t.home+Vector2(0,20)
	n._update_context()
	expect(n.combat.collect_loot() and not n.combat.collect_loot() and n.trade.player[&"iron_ore"]==iron+1,"one actual loot")
	var paid:=checkpoint(n,"dead_paid")
	if not paid.is_empty():
		n.free(); await process_frame
		n=disk_game(paid)
		t=find_veteran(n)
		expect(n.load_result.ok and n._snapshot.capture(n)==paid and t.hp==0 and not t.loot and n.world_audit().valid,"paid corpse exact restore")
		var due: float=n.lifecycle.state.lives[VETERAN_ID].due
		n.lifecycle.advance(due,n.player.position)
		expect(t.hp==0,"no renewal near player")
		n.stream.ensure_region(&"oak")
		n.player.position=n.SPAWN
		n._update_context()
		n.lifecycle.advance(due-0.01,n.player.position)
		expect(t.hp==0,"no early renewal")
		n.lifecycle.advance(due,n.player.position)
		expect(t.hp==12 and n.lifecycle.state.lives[VETERAN_ID].generation==1,"renewal restores only veteran")
		expect(n.progression.state.total_xp==xp+120 and n.progression.state.archived_xp==120 and n.progression.state.archived_damage[&"sword"]==12 and n.world_audit().valid,"archive and world conservation")
		# The explicit future lifecycle hour is a contract fixture, not a
		# save with the world clock advanced. Full renewal disk replay later.
	n.free(); await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): mode=arg.trim_prefix("--mode=")
		elif arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if mode not in ["legacy","candidate","roster"] or output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	if mode=="legacy":
		await prepare_old_saves()
	elif mode=="candidate":
		expect(Combat.SPECIES[&"goblin"].hp==7 and Growth.KILL_XP[&"goblin"]==70,"legacy goblin unchanged")
		expect(Combat.SPECIES.has(VETERAN_KIND) and Combat.SPECIES.get(VETERAN_KIND,{}).get("hp")==12 and Growth.KILL_XP.get(VETERAN_KIND)==120,"distinct veteran species and XP")
		await inspect_old_saves()
		for v in ["control","veteran"]:
			variant_id=v
			expected_hp=7 if v=="control" else 12
			for family in FAMILIES:
				for policy: StringName in [&"stationary",&"retreat",&"reactive",&"focus_first"]:
					var row: Dictionary=await sample(family,policy,false)
					results.append(row)
					print("CARLOS_VETERAN_FIGHT ",JSON.stringify(row))
			for policy: StringName in [&"stationary",&"retreat"]:
				var row: Dictionary=await sample(&"bow",policy,true)
				results.append(row)
				print("CARLOS_VETERAN_FIGHT ",JSON.stringify(row))
		expect(results.size()==44 and save_results.size()==5,"complete matrix and old saves")
	else:
		await inspect_old_saves()
		await veteran_lifecycle()
		expect(save_results.size()==5,"five migrated old saves")
	var proof: Dictionary={"mode":mode,"checks":checks,"errors":errors,"rows":results,"old_saves":save_results}
	var out:=FileAccess.open(output_dir.path_join(mode+".json"),FileAccess.WRITE)
	if out==null: expect(false,"proof write")
	else:
		out.store_string(JSON.stringify(proof,"\t"))
		out.close()
	print("CARLOS_VETERAN_CONTRACT ",JSON.stringify({"mode":mode,"checks":checks,"errors":errors,"rows":results.size(),"old_saves":save_results.size()}))
	quit(0 if errors.is_empty() else 1)
