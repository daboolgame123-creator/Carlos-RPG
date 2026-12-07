extends "res://verify_cave_complete.gd"
## 08E1A diagnostic: earn the actual pre-boss state once, then replay it
## with legal allocations. No changed tuning, artificial XP, health resets
## or injected weapons. A lost fight is a measurement, not a test failure.
const Growth=preload("res://progression.gd")
const WeaponCatalog=preload("res://weapons.gd")
const Combo=preload("res://sword_combo.gd")
const Specials=preload("res://player_special.gd")
var samples: Array[Dictionary]=[]
var definitions: Array[Dictionary]=[]

func reset_metrics(route_label: String) -> void:
	label=route_label
	metrics={"route":label,"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"landed_hits":0,"damage_dealt":0,"fights":[]}

func spend_build(n: Node,build: String) -> void:
	if build=="balanced":
		for attribute in Growth.ATTRIBUTES: expect(n.progression.spend_attribute(attribute),"balanced attribute "+str(attribute))
		for upgrade in [&"damage",&"damage",&"handling",&"handling"]:
			expect(n.progression.spend_mastery(&"sword",upgrade),"balanced mastery "+str(upgrade))
	elif build=="damage":
		for i in range(4): expect(n.progression.spend_attribute(&"strength"),"damage strength")
		for i in range(3): expect(n.progression.spend_mastery(&"sword",&"damage"),"damage mastery")
		expect(n.progression.spend_mastery(&"sword",&"handling"),"damage handling")
	if build!="base":
		expect(n.progression.attribute_points()==0 and n.progression.mastery_points(&"sword")==0,"build did not spend its legal budget")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok,"allocated build is not save-valid")

func weapon_definitions(data: Dictionary) -> void:
	# A theoretical no-miss, no-recovery-gap upper bound. Distinct from
	# measured live fights; no ownership is granted to compare definitions.
	for id in WeaponCatalog.CATALOG:
		var base:=WeaponCatalog.definition_profile(id)
		var family: StringName=base.family
		var profile:=Growth.profile_for(data,family,base)
		var cycle: float=profile.cooldown
		var damage: int=profile.damage
		var total_damage:=float(damage)
		var stamina:=ResourceModel.ATTACK_COST
		var focus_damage:=0
		if family==&"sword":
			cycle=0.0
			total_damage=0.0
			stamina=0.0
			for move in [1,2,3]:
				cycle+=Combo.duration(move,profile.cooldown)
				total_damage+=roundi(damage*Combo.damage_factor(move))
				stamina+=Combo.cost(move)
			focus_damage=roundi(damage*Combo.damage_factor(Combo.FOCUS))
		elif Specials.DATA.has(family):
			focus_damage=damage+int(Specials.DATA[family].bonus)
		definitions.append({"id":str(id),"family":str(family),"normal_damage":damage,"focus_damage":focus_damage,"cycle_seconds":cycle,"ideal_damage_per_second":total_damage/cycle,"ideal_stamina_per_second":stamina/cycle,"stamina_per_normal":ResourceModel.ATTACK_COST,"range":profile.range})

func replay(preboss: Dictionary,build: String,focus: bool) -> void:
	reset_metrics(build+("-focus" if focus else "-normal"))
	var n=game(preboss)
	connect_damage(n)
	await physics_frame; await physics_frame
	expect(n.load_result.ok and n._snapshot.capture(n)==preboss,"preboss replay changed state")
	spend_build(n,build)
	var profile: Dictionary=n.combat.weapon_profile(&"sword")
	var growth: Dictionary=n.progression.state
	var focus_damage:=roundi(float(profile.damage)*Combo.damage_factor(Combo.FOCUS))
	var expected: Dictionary={"base":[3,5],"balanced":[6,11],"damage":[10,18]}
	# Record the current values without requiring them to remain frozen in
	# later balance revisions. Exact contract here is the legal allocation.
	var record: Dictionary={"build":build,"policy":"focus-first" if focus else "normal-only","xp":growth.total_xp,"mastery_xp":growth.masteries[&"sword"].xp,"level":n.progression.character_track().level,"attributes":growth.attributes.duplicate(true),"mastery":growth.masteries[&"sword"].upgrades.duplicate(true),"normal_damage":profile.damage,"focused_damage":focus_damage,"08E1A_reference_damage":expected[build],"period":profile.cooldown,"max_health":n.player.max_hp}
	var ready: bool=await wait_safe(n)
	if ready: ready=await route(n,[Vector2(128,-48),Vector2(128,0)])
	var won:=false
	if ready: won=await fight(n,Cave.GUARDIAN_ID,focus,false)
	expect(ready,"preboss recovery or path failed")
	expect(metrics.fights.size()==1,"missing measured encounter")
	record["won"]=won
	record["fight"]=metrics.fights[0] if not metrics.fights.is_empty() else {}
	record["world_audit"]=n.world_audit().valid
	expect(record.world_audit,"balance replay broke world accounting")
	if won:
		expect(get_threat(n,Cave.GUARDIAN_ID).hp==0 and n.progression.state.total_xp==440,"boss reward or victory mismatch")
	if focus and not metrics.fights.is_empty():
		expect(metrics.fights[0].focus_started,"focused action was not exercised")
	samples.append(record)
	print("CARLOS_BALANCE_SAMPLE ",JSON.stringify(record))
	release_controls()
	n.free(); await process_frame

func run() -> void:
	reset_metrics("earn-preboss")
	var n=game()
	connect_damage(n)
	weapon_definitions(n.progression.state)
	var ready: bool=await west(n)
	if ready: ready=await east_until_guardian(n)
	var preboss: Dictionary={}
	if ready:
		expect(n.progression.state.total_xp==260 and n.progression.state.masteries[&"sword"].xp==260,"unexpected earned preboss XP")
		expect(n.progression.attribute_points()==4 and n.progression.mastery_points(&"sword")==4,"unexpected available preboss upgrade budget")
		expect(n.armory.state.equipped==Armory.CAVE_BLADE and get_threat(n,Cave.GUARDIAN_ID).hp==18,"preboss weapon/health")
		expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"preboss state invalid")
		preboss=n._snapshot.capture(n)
	var earned:=metrics.duplicate(true)
	n.free(); await process_frame
	expect(ready,"could not earn preboss state")
	if ready and errors.is_empty():
		for build in ["base","balanced","damage"]:
			for focus in [false,true]:
				await replay(preboss,build,focus)
	expect(samples.size()==6,"missing build/policy combinations")
	var proof: Dictionary={"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"earned":earned,"weapon_definitions":definitions,"samples":samples,"method":"real earned state; replay legal upgrades; count actual attack starts and target damage events; fixed 60Hz; normal or focus-first public combat action; not human balance"}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("balance.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_COMBAT_BALANCE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
