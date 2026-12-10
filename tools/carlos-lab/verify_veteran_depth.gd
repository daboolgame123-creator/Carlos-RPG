extends "res://lab_veteran_temporary.gd"
## WORLD-02C2B3: earned profiles in paired physical arena; separate actual
## world clock, renewal, disk restoration and native-render stills.
var build_id:=""
var build_state: Dictionary={}
var generation_records: Array[Dictionary]=[]
var stills: Array[Dictionary]=[]
var matrix_rows: Array[Dictionary]=[]

func fixture(family: StringName,kind: StringName,distance: float,home:=HOME,region: StringName=&"forest") -> Dictionary:
	var x:=super.fixture(family,kind,distance,home,region)
	if build_state.is_empty(): return x
	var c: Node=x.combat
	var p: Actor=x.player
	# Copy earned, validated state into an unsaved arena. Its test target
	# intentionally has no encounter ledger in that character. No XP grants.
	c.armory.state=build_state.extensions[&"armory"].duplicate(true)
	c.progression=Growth.new()
	c.progression.armory=c.armory
	c.progression.state=build_state.extensions[&"progression"].duplicate(true)
	p.max_hp=c.progression.max_health()
	p.hp=p.max_hp
	expect(c.armory.equipped_family()==family and c.armory.state.equipped==&"wayfarer_blade",build_id+" earned item")
	expect(c.progression.state.total_xp==260 and c.progression.state.masteries[&"sword"].xp==260,build_id+" unchanged earned profile")
	c.sync_weapon_view()
	return x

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
	var start_hp: int=p.hp
	var native_profile: Dictionary=c.weapon_profile(family)
	var movement_speed: float=c.progression.walk_speed()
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
		p.drive(direction,movement_speed*factor,DT)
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
	expect(expected_hp-enemy.hp==tally.damage and start_hp-p.hp==tally.received,tag+" authoritative damage parity")
	expect(min_stamina>=0.0 and min_stamina<=100.0 and p.hp>=0 and enemy.hp>=0,tag+" finite pools")
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.test_enemy_survive and not c.resources.test_stamina and not p.test_no_death and not c.momentum.enabled,tag+" no cheats")
	if policy==&"focus_first": expect(focus_started,tag+" native focused action started")
	if family==&"dagger" and policy in [&"stationary",&"retreat"]:
		expect(tally.actions>0 and tally.hits>0,tag+" actual ordinary dagger contacts")
	var row: Dictionary={"variant":variant_id,"weapon":family,"policy":policy,"long_range":long_range,"seconds":ticks*DT,"enemy_start_hp":expected_hp,"enemy_hp":enemy.hp,"player_hp":p.hp,"actions":tally.actions,"hits":tally.hits,"damage_received":tally.received,"damage_dealt":tally.damage,"tells":tells,"completed_tells":completed_tells,"interrupted_tells":interrupted_tells,"rushes":rushes,"guard_ticks":guard_ticks,"player_guard_starts":guard_starts,"focus_started":focus_started,"min_gap":min_gap,"min_stamina":min_stamina,"engaged_mode_ticks":modes,"outcome":"win" if enemy.hp==0 and p.hp>0 else ("defeat" if p.hp<=0 else "timeout")}
	row["build"]=build_id
	row["start_hp"]=start_hp
	row["normal_damage"]=native_profile.damage
	row["damage_rating"]=native_profile.damage_rating
	row["physical_weapon"]=c.armory.state.equipped
	row["focus_damage"]=Weapons.hit_damage(native_profile,Combat.SwordCombo.damage_factor(Combat.SwordCombo.FOCUS))
	x.scene.free(); await process_frame
	return row


func advanced_matrix() -> void:
	var file:=FileAccess.open(output_dir.path_join("earned-builds.bin"),FileAccess.READ)
	if file==null:
		expect(false,"earned builds absent")
		return
	var raw: Variant=file.get_var(false)
	file.close()
	if not raw is Array or raw.size()!=3:
		expect(false,"earned build count")
		return
	var n:=disk_game()
	for entry in raw:
		build_id=entry.build
		build_state=entry.state
		expect(n._snapshot.validate(build_state).ok,"earned profile save-valid "+build_id)
		expected_hp=12
		variant_id="veteran"
		for policy: StringName in [&"stationary",&"retreat",&"reactive",&"focus_first"]:
			var row: Dictionary=await sample(&"sword",policy,false)
			expect(row.normal_damage==entry.profile.damage and is_equal_approx(float(row.damage_rating),float(entry.profile.damage_rating)),"actual derived damage "+build_id)
			matrix_rows.append(row)
			print("CARLOS_VETERAN_ADVANCED ",JSON.stringify(row))
	build_state={}
	n.free(); await process_frame
	expect(matrix_rows.size()==12,"all three earned builds/four policies")

func reopen(n: Node,tag: String) -> Node:
	var saved:=checkpoint(n,tag)
	if saved.is_empty(): return n
	n.free(); await process_frame
	var restored:=disk_game(saved)
	await physics_frame; await physics_frame
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==saved and restored.world_audit().valid,tag+" exact loaded scene")
	return restored

func approach(n: Node,t: Dictionary) -> void:
	n.stream.ensure_region(&"wind")
	n.player.position=t.home+Vector2(0,25)
	n._update_context()
	n._activate_player_camera()
	await physics_frame; await physics_frame

func cycle_world() -> void:
	var n:=disk_game()
	var t:=find_veteran(n)
	expect(not t.is_empty(),"disposable extra exists")
	if t.is_empty():
		n.free(); await process_frame
		return
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var initial_xp: int=n.progression.state.total_xp
	var initial_mastery: int=n.progression.state.masteries[&"sword"].xp
	var initial_iron: int=n.trade.player[&"iron_ore"]
	var initial_discarded: int=n.lifecycle.state.discarded[&"iron_ore"]
	for generation in range(3):
		t=find_veteran(n)
		await approach(n,t)
		expect(t.hp==12 and is_instance_valid(t.actor) and n.lifecycle.state.lives[VETERAN_ID].generation==generation,"native life "+str(generation))
		if not is_instance_valid(t.actor): break
		var share:=4 if generation==1 else 12
		expect(n.combat.damage_threat(t,t.actor,share,&"sword"),"credited real ledger damage")
		if share<12: expect(n.combat.damage_threat(t,t.actor,12-share,&""),"uncredited final damage")
		expect(t.hp==0 and not n.combat.damage_threat(t,t.actor,1,&"sword"),"settled once")
		if generation!=1:
			expect(n.combat.collect_loot() and not n.combat.collect_loot(),"single paid loot")
		else: expect(t.loot,"leave second corpse unpaid")
		var earned_xp: int=[120,160,280][generation]
		expect(n.progression.state.total_xp==initial_xp+earned_xp and n.progression.state.masteries[&"sword"].xp==initial_mastery+earned_xp,"exact partial/full XP after life")
		n=await reopen(n,"life-"+str(generation)+"-dead")
		t=find_veteran(n)
		var due: float=n.lifecycle.state.lives[VETERAN_ID].due
		if generation==2:
			expect(n.trade.player[&"iron_ore"]==initial_iron+2,"two collected drops only")
			expect(n.lifecycle.state.discarded[&"iron_ore"]>=initial_discarded+1,"unpaid old drop retired")
			expect(n.progression.state.archived_xp==160 and n.progression.state.archived_damage[&"sword"]==16,"two archived lives, partial share")
			generation_records.append({"generation":generation,"xp":n.progression.state.total_xp,"archived_xp":n.progression.state.archived_xp,"iron":n.trade.player[&"iron_ore"],"dead":true,"audit":n.world_audit().valid})
			break
		n.stream.ensure_region(&"oak")
		n.player.position=n.SPAWN
		n._update_context()
		n.clock.rate=4
		var start: float=n.clock.hours
		var ticks:=0
		# Ordinary world and combat steps, never set the hour or respawn
		# directly. No user save, no accelerated combat clock.
		for i in range(4000):
			if n.lifecycle.state.lives[VETERAN_ID].generation>generation: break
			n._physics_process(DT)
			ticks+=1
			await physics_frame
		expect(n.clock.hours>=due and t.hp==12 and n.lifecycle.state.lives[VETERAN_ID].generation==generation+1,"renewed at normal world deadline")
		expect(n.progression.state.total_xp==initial_xp+earned_xp and n.progression.state.archived_xp==earned_xp,"renewal did not re-award")
		expect(n.world_audit().valid,"renewed world conservation")
		generation_records.append({"generation":generation,"wait_world_hours":n.clock.hours-start,"ticks":ticks,"due":due,"hour":n.clock.hours,"archived_xp":n.progression.state.archived_xp,"audit":n.world_audit().valid})
		n=await reopen(n,"life-"+str(generation+1)+"-renewed")
	n.free(); await process_frame
	expect(generation_records.size()==3,"three generations and two renewals")

func still(n: Node,tag: String) -> void:
	n._process(DT)
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.is_empty():
		expect(false,"empty viewport "+tag)
		return
	img.resize(640,360,Image.INTERPOLATE_NEAREST)
	var path:=output_dir.path_join(tag+".png")
	expect(img.save_png(path)==OK,"real still "+tag)
	var hash_value:=FileAccess.get_sha256(path)
	stills.append({"tag":tag,"sha256":hash_value,"width":img.get_width(),"height":img.get_height()})
	print("CARLOS_VETERAN_THUMB ",tag," ",Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.72)))

func visuals() -> void:
	if DisplayServer.get_name()=="headless":
		expect(false,"visual mode needs real rendering")
		return
	root.mode=Window.MODE_WINDOWED
	root.size=Vector2i(960,540)
	for id: StringName in [&"wind_tower_goblin",VETERAN_ID]:
		var n:=disk_game()
		n.lifecycle.advance(n.clock.hours,n.player.position)
		var t: Dictionary={}
		for x in n.combat.all_threats():
			if x.id==id: t=x
		expect(not t.is_empty(),"visual native identity")
		if not t.is_empty():
			await approach(n,t)
			if is_instance_valid(t.actor):
				var label_text: String="veteran" if id==VETERAN_ID else "ordinary"
				expect(t.actor.kind==t.kind and not t.actor.uses_ground_warning(),"weapon-local tell")
				n.player.reset_physics_interpolation()
				await still(n,label_text+"-idle")
				n.combat._tick_threat(t,t.actor,DT)
				for i in range(12):
					n.combat._tick_threat(t,t.actor,DT)
					await physics_frame
				expect(t.windup>0.0,"live windup sample")
				await still(n,label_text+"-tell")
				n.combat.damage_threat(t,t.actor,t.hp,&"sword")
				await still(n,label_text+"-corpse")
			else: expect(false,"visual actor missing")
		n.free(); await process_frame
	expect(stills.size()==6,"six native rendered stills")
	var unique: Dictionary={}
	for record in stills: unique[record.sha256]=true
	expect(unique.size()==6,"different pose pixels")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): mode=arg.trim_prefix("--mode=")
		elif arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if mode not in ["advanced","cycles","visual"] or output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	match mode:
		"advanced": await advanced_matrix()
		"cycles": await cycle_world()
		"visual": await visuals()
	var proof: Dictionary={"mode":mode,"checks":checks,"errors":errors,"advanced":matrix_rows,"generations":generation_records,"stills":stills}
	var out:=FileAccess.open(output_dir.path_join(mode+".json"),FileAccess.WRITE)
	if out==null: expect(false,"manifest write")
	else:
		out.store_string(JSON.stringify(proof,"\t"))
		out.close()
	print("CARLOS_VETERAN_B3 ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
