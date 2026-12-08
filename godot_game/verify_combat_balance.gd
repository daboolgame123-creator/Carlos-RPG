extends "res://verify_cave_complete.gd"
## 08E1A diagnostic: earn the actual pre-boss state once, then replay it
## with legal allocations. No artificial XP, health resets or injected
## weapons. 08E1B compares the new tuning against the archived reference.
const Growth=preload("res://progression.gd")
const WeaponCatalog=preload("res://weapons.gd")
const Combo=preload("res://sword_combo.gd")
const Specials=preload("res://player_special.gd")
const Spear=preload("res://spear_action.gd")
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
		var stamina:=ResourceModel.normal_attack_cost(family)
		var focus_damage:=0
		if family==&"sword":
			cycle=0.0
			total_damage=0.0
			stamina=0.0
			for move in [1,2,3]:
				cycle+=Combo.duration(move,profile.cooldown)
				total_damage+=WeaponCatalog.hit_damage(profile,Combo.damage_factor(move))
				stamina+=Combo.cost(move)
			focus_damage=WeaponCatalog.hit_damage(profile,Combo.damage_factor(Combo.FOCUS))
		elif family==&"spear":
			for index in [1,2,3]: focus_damage+=WeaponCatalog.hit_damage(profile,Spear.damage_factor(index))
		elif Specials.DATA.has(family):
			focus_damage=damage+int(Specials.DATA[family].bonus)
		definitions.append({"id":str(id),"family":str(family),"normal_damage":damage,"focus_damage":focus_damage,"focus_tip_damage":focus_damage+Specials.SPEAR_TIP_BONUS if family==&"spear" else focus_damage,"focus_back_damage":focus_damage+Specials.DAGGER_BACK_BONUS if family==&"dagger" else focus_damage,"cycle_seconds":cycle,"ideal_damage_per_second":total_damage/cycle,"ideal_stamina_per_second":stamina/cycle,"stamina_per_normal":ResourceModel.normal_attack_cost(family),"stamina_per_focus":ResourceModel.focused_attack_cost(family),"range":profile.range})

func verify_damage_growth(data: Dictionary) -> void:
	# Arithmetic-only matrix, never a gameplay grant or a saved character.
	# Every legal rank pair and every existing item definition.
	var trial:=data.duplicate(true)
	for id in WeaponCatalog.CATALOG:
		var base:=WeaponCatalog.definition_profile(id)
		var family: StringName=base.family
		for strength in range(Growth.ATTRIBUTE_LIMIT+1):
			for mastery in range(Growth.UPGRADE_LIMIT+1):
				trial.attributes[&"strength"]=strength
				trial.masteries[family].upgrades[&"damage"]=mastery
				var p:=Growth.profile_for(trial,family,base)
				var rating: float=float(base.damage)+float(mastery) if family==&"bow" else float(base.damage)+0.5*float(strength+mastery)
				expect(is_equal_approx(p.damage_rating,rating) and p.damage==roundi(rating),"damage growth matrix "+str(id)+":"+str(strength)+":"+str(mastery))
				if family==&"sword":
					expect(WeaponCatalog.hit_damage(p,Combo.damage_factor(Combo.FOCUS))==roundi(rating*1.75),"single rounding at sword focus contact")
	# Explicit fractional breakpoints demonstrate why a normal strike
	# sometimes stays unchanged while its charged strike improves.
	var half: Dictionary={"damage":3,"damage_rating":2.5}
	expect(WeaponCatalog.hit_damage(half)==3 and WeaponCatalog.hit_damage(half,1.75)==4,"rounded the provisional normal damage twice")
	expect(WeaponCatalog.hit_damage({"damage":2},1.75)==4,"unprogressed weapon fallback changed")

func replay(preboss: Dictionary,build: String,focus: bool) -> void:
	reset_metrics(build+("-focus" if focus else "-normal"))
	var n=game(preboss)
	connect_damage(n)
	await physics_frame; await physics_frame
	expect(n.load_result.ok and n._snapshot.capture(n)==preboss,"preboss replay changed state")
	spend_build(n,build)
	# Round-trip the actual allocated state with the existing save store.
	# No migration, rank refund, or new persisted fractional field.
	var allocated: Dictionary=n.progression.state.duplicate(true)
	n=await restore(n,"08e1b-"+label)
	expect(n.progression.state==allocated,"allocated character changed after disk restore")
	var profile: Dictionary=n.combat.weapon_profile(&"sword")
	var growth: Dictionary=n.progression.state
	var focus_damage:=WeaponCatalog.hit_damage(profile,Combo.damage_factor(Combo.FOCUS))
	var expected: Dictionary={"base":[3,5],"balanced":[6,11],"damage":[10,18]}
	var tuned: Dictionary={"base":[3,5],"balanced":[5,8],"damage":[7,11]}
	var ratings: Dictionary={"base":3.0,"balanced":4.5,"damage":6.5}
	expect(profile.damage==tuned[build][0] and focus_damage==tuned[build][1] and is_equal_approx(profile.damage_rating,ratings[build]),"08E1B build profile mismatch")
	expect(focus_damage<Combat.SPECIES[&"guardian"].hp,"first-cave focused one-shot remained")
	var record: Dictionary={"build":build,"policy":"focus-first" if focus else "normal-only","xp":growth.total_xp,"mastery_xp":growth.masteries[&"sword"].xp,"level":n.progression.character_track().level,"attributes":growth.attributes.duplicate(true),"mastery":growth.masteries[&"sword"].upgrades.duplicate(true),"damage_rating":profile.damage_rating,"normal_damage":profile.damage,"focused_damage":focus_damage,"08E1A_reference_damage":expected[build],"period":profile.cooldown,"max_health":n.player.max_hp}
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
	# Preserve baseline playability and verify the actual recorded hit
	# against the once-rounded profile, including overkill clamping.
	expect(won,"scripted build could not defeat guardian")
	if won:
		expect(get_threat(n,Cave.GUARDIAN_ID).hp==0 and n.progression.state.total_xp==440,"boss reward or victory mismatch")
	if not metrics.fights.is_empty():
		var measured: Dictionary=metrics.fights[0]
		var remaining: int=measured.start_enemy_hp
		var focus_contact:=false
		for event in measured.hit_events:
			var move: int=event.sword_move
			var damage:=mini(remaining,WeaponCatalog.hit_damage(profile,Combo.damage_factor(move)))
			expect(move in [1,2,3,4] and int(event.damage)==damage,"live guardian damage disagrees with derived rating")
			remaining-=int(event.damage)
			focus_contact=focus_contact or move==Combo.FOCUS
		expect(measured.landed_hits>=2,"single-hit guardian kill remained")
		if focus:
			expect(measured.focus_started and focus_contact,"focused action was not exercised at contact")
	samples.append(record)
	print("CARLOS_BALANCE_SAMPLE ",JSON.stringify(record))
	release_controls()
	n.free(); await process_frame

func run() -> void:
	reset_metrics("earn-preboss")
	var n=game()
	connect_damage(n)
	weapon_definitions(n.progression.state)
	verify_damage_growth(n.progression.state)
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
