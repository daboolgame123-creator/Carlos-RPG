extends "res://verify_integrated_spacing.gd"
## C1 diagnostic: paired physical encounters, no product tuning or placement.
const WOLF_HOME:=HOME+Vector2(20,65)
const START:=HOME+Vector2(90,0)
var output_dir:=""
var rows: Array[Dictionary]=[]

func group_case(family: StringName,formation: String,policy: String) -> Dictionary:
	var wolf_only:=formation=="wolf"
	var x:=fixture(family,&"wolf" if wolf_only else &"goblin",90.0,WOLF_HOME if wolf_only else HOME)
	var c: Node=x.combat
	var p: Actor=x.player
	p.position=START
	if formation=="pair":
		c.threats.append(c._threat(&"group_wolf",&"forest",&"wolf",WOLF_HOME))
		c.set_region_active(&"forest",true)
	var tally: Dictionary={"actions":0,"contacts":0,"dealt":0,"received":0}
	var homes: Dictionary={}
	var total:=0
	var label_text:=str(family)+":"+formation+":"+policy
	c.player_attacked.connect(func() -> void: tally.actions+=1)
	p.damaged.connect(func(amount: int) -> void: tally.received+=amount)
	for t: Dictionary in c.threats:
		var a: Actor=t.actor
		total+=a.hp
		homes[t.id]=t.home
		a.damaged.connect(func(amount: int) -> void:
			if amount>0:
				tally.contacts+=1
				tally.dealt+=amount)
	await physics_frame; await physics_frame
	var max_engaged:=0
	var max_tells:=0
	var overlap_ticks:=0
	var min_stamina:=100.0
	var ticks:=0
	var bounded:=true
	var observed: Dictionary={}
	var previous: Dictionary={}
	var tells: Dictionary={}
	for i in range(900):
		if p.hp<=0: break
		var nearest: Dictionary={}
		var warning: Dictionary={}
		var gap:=INF
		var warning_gap:=INF
		for t: Dictionary in c.threats:
			if t.hp<=0: continue
			var d: float=p.position.distance_to(t.actor.position)
			if d<gap:
				gap=d
				nearest=t
			if t.windup>0.0 and d<float(t.actor.warning_range)+16.0 and d<warning_gap:
				warning_gap=d
				warning=t
		if nearest.is_empty(): break
		var aim: Vector2=(nearest.actor.position-p.position).normalized()
		var profile: Dictionary=c.weapon_profile(family)
		if family==&"dagger": profile=Combat.Dagger.normal_profile(profile)
		var reach: float=profile.range
		var direction:=Vector2.ZERO
		if policy=="reactive" and not warning.is_empty():
			# React to the active preparation only; no future impact oracle.
			direction=(p.position-warning.actor.position).normalized()
		else:
			if gap>reach-4.0: direction=aim
			if i%6==0 and gap<=reach: c.attack(aim)
		if (p.position+direction*WALK*DT).distance_to(HOME)>265.0:
			direction=Vector2.ZERO
		p.drive(direction,WALK*movement_factor(c),DT)
		var locked: Vector2=c.committed_heading()
		p.face_aim(locked if not locked.is_zero_approx() else aim)
		c.tick(DT)
		ticks+=1
		var active:=0
		var preparing:=0
		for t: Dictionary in c.threats:
			var a: Actor=t.actor
			bounded=bounded and t.home==homes[t.id] and t.hp==a.hp and Combat.TERRITORIES[&"forest"].has_point(a.position) and a.position.distance_to(t.home)<=Combat.RANGED_RESPONSE_RADIUS+1.0
			if t.hp<=0: continue
			if t.engaged:
				active+=1
				observed[t.kind]=true
			if t.windup>0.0:
				preparing+=1
				if not previous.get(t.id,false): tells[t.kind]=int(tells.get(t.kind,0))+1
			previous[t.id]=t.windup>0.0
		max_engaged=maxi(max_engaged,active)
		max_tells=maxi(max_tells,preparing)
		if preparing>1: overlap_ticks+=1
		min_stamina=minf(min_stamina,c.resources.state.stamina)
		await physics_frame
	var remaining:=0
	var survivors: Dictionary={}
	for t: Dictionary in c.threats:
		remaining+=int(t.hp)
		survivors[t.kind]=t.hp
	expect(bounded and p.position.distance_to(HOME)<=265.5,label_text+" bounded movement and native health")
	expect(total-remaining==tally.dealt and 8-p.hp==tally.received,label_text+" authoritative damage parity")
	expect(ticks>0 and min_stamina>=0.0 and min_stamina<=100.0 and p.hp>=0 and p.hp<=8,label_text+" finite pools")
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.test_enemy_survive and not c.resources.test_stamina and not p.test_no_death and not c.momentum.enabled,label_text+" no cheats")
	var row: Dictionary={"weapon":family,"formation":formation,"policy":policy,"seconds":ticks*DT,"player_hp":p.hp,"damage_received":tally.received,"actions":tally.actions,"contacts":tally.contacts,"damage_dealt":tally.dealt,"remaining":survivors,"max_engaged":max_engaged,"max_tells":max_tells,"overlap_seconds":overlap_ticks*DT,"observed":observed,"tells":tells,"min_stamina":min_stamina,"outcome":"win" if remaining==0 and p.hp>0 else ("defeat" if p.hp<=0 else "timeout")}
	x.scene.free(); await process_frame
	return row

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	for family in FAMILIES:
		for policy in ["direct","reactive"]:
			for formation in ["wolf","goblin","pair"]:
				var row: Dictionary=await group_case(family,formation,policy)
				rows.append(row)
				print("CARLOS_GROUP_SAMPLE ",JSON.stringify(row))
	expect(rows.size()==30,"complete five weapons x two policies x three formations")
	var proof: Dictionary={"checks":checks,"errors":errors,"rows":rows,"method":"native 60 Hz isolated physical arenas; finite HP/stamina; same initial positions by role; ordinary attacks and walking only; no forced aggression; win/defeat/timeout are observations"}
	var file:=FileAccess.open(output_dir.path_join("group.json"),FileAccess.WRITE)
	if file==null: expect(false,"manifest write")
	else:
		file.store_string(JSON.stringify(proof,"\t"))
		file.close()
	print("CARLOS_GROUP_MATRIX ",JSON.stringify({"checks":checks,"errors":errors,"rows":rows.size()}))
	quit(0 if errors.is_empty() else 1)
