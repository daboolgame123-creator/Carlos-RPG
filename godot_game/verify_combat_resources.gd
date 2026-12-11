extends "res://verify_cave_guardian.gd"
const ResourceModel=preload("res://combat_resources.gd")
var weapon_cost_evidence: Array[Dictionary]=[]

func release_controls() -> void:
	for action in [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]:
		Input.action_release(action)

func press(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	n._unhandled_input(key)

func equal(value: float,expected: float) -> bool:
	return absf(value-expected)<0.0001

func model() -> void:
	var r:=ResourceModel.new()
	expect(r.full() and r.state==ResourceModel.initial(),"fresh pools")
	expect(not r.spend_stamina(-1.0) and not r.spend_mana(NAN) and r.full(),"invalid cost changed state")
	expect(not r.spend_stamina(101.0) and not r.spend_mana(101.0),"overspend accepted")
	expect(r.spend_stamina(18.0) and r.spend_mana(25.0),"independent pool spending")
	expect(r.state.stamina==82.0 and r.state.mana==75.0 and ResourceModel.validate(r.state),"pool isolation")
	r.advance(0.60)
	expect(equal(r.state.stamina,82.0) and equal(r.state.mana,75.0),"early regeneration")
	r.advance(0.5)
	expect(equal(r.state.stamina,92.0) and equal(r.state.mana,75.0),"stamina rate or mana delay")
	r.advance(0.5)
	expect(equal(r.state.stamina,100.0) and equal(r.state.mana,75.6),"independent mana rate")
	r.advance(10.0)
	expect(r.full() and not ResourceModel.validate(r.state),"fully recovered canonical omission")
	expect(r.spend_stamina(100.0) and not r.spend_stamina(0.01) and r.state.stamina==0.0,"exhaustion or negative energy")
	r.advance(0.9)
	expect(equal(r.state.stamina,6.0),"recovery after zero")
	r.reset()
	expect(r.full(),"reset")

func actions() -> void:
	var n=game()
	# InputMap is populated by the real game, not the test process startup.
	release_controls()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	var r=n.combat.resources
	expect(r.full() and not n._snapshot.capture(n).extensions.has(&"combat_resources"),"new idle save changed")
	expect(n.hud._stamina_bar.value==100.0 and n.hud._mana_bar.value==100.0,"HUD full bars")
	press(n,KEY_SPACE)
	await step(n,1)
	expect(equal(r.state.stamina,92.0) and n.combat._attack_cooldown>0.0,"actual normal attack cost")
	press(n,KEY_SPACE); press(n,KEY_Q)
	await step(n,1)
	expect(equal(r.state.stamina,92.0) and not n.combat.special.active(),"denied attack/focus charged energy")
	await step(n,19)
	press(n,KEY_Q)
	await step(n,1)
	expect(equal(r.state.stamina,70.0) and n.combat.sword_focus_active(),"committed Q cost")
	press(n,KEY_Q); press(n,KEY_F); press(n,KEY_V)
	await step(n,1)
	expect(equal(r.state.stamina,70.0) and not n.combat.guard.active() and not n.dodge.active(),"simultaneous denial charged cost")
	await step(n,180)
	expect(r.full(),"focus cost did not naturally recover")
	press(n,KEY_V)
	await step(n,1)
	expect(equal(r.state.stamina,82.0) and n.dodge.active(),"roll cost")
	press(n,KEY_F); press(n,KEY_V)
	await step(n,1)
	expect(equal(r.state.stamina,82.0) and not n.combat.guard.active(),"repeat roll or guard charged cost")
	await step(n,100)
	expect(r.full(),"roll recovery did not refill")
	Input.action_press(&"guard")
	press(n,KEY_F)
	await step(n,1)
	expect(equal(r.state.stamina,100.0) and n.combat.guard.active(),"holding guard cost stamina")
	var heading: Vector2=n.combat.guard.state.direction
	var hp: int=n.player.hp
	expect(n.combat.receive_player_hit(2,heading)==1 and n.player.hp==hp-1,"guard mitigation changed")
	expect(equal(r.state.stamina,80.0) and n.combat.guard.active(),"heavy impact did not spend 20 stamina or cancelled held guard")
	n._update_context()
	expect(r.state.mana==100.0 and equal(n.hud._stamina_bar.value,80.0),"physical actions consumed mana or HUD mismatch")
	await step(n,36)
	expect(equal(r.state.stamina,80.0),"guard recharge started before delay")
	await step(n,60)
	expect(equal(r.state.stamina,88.0),"post-block slow recharge")
	await step(n,36)
	expect(r.full() and n.combat.guard.active(),"held guard prevented ordinary recovery after impact")
	Input.action_release(&"guard")
	await step(n,1)
	# The actual input route rejects insufficient energy before any new action.
	expect(r.spend_stamina(95.0),"low-energy fixture")
	for key in [KEY_SPACE,KEY_Q,KEY_F,KEY_V]:
		press(n,key)
		await step(n,1)
		expect(not n.combat.special.active() and not n.combat.guard.active() and not n.dodge.active() and n.combat._attack_cooldown==0.0 and equal(r.state.stamina,5.0),"unfunded action "+str(key))
	expect(n.hud._guard_label.text.contains("قليل") and n.hud._dodge_label.text.contains("قليل") and n.hud._special_label.text.contains("قليل"),"low-energy indicators falsely ready")
	expect(n.world_audit().valid,"combat resources changed inventory conservation")
	n.free(); await process_frame

# Real queued input and exact cost at commitment. Test worlds are isolated.
# Legacy ownership is a fixture for axe/bow; spear/dagger use the real shop.
func weapon_costs() -> void:
	var expected: Dictionary={&"sword":8.0,&"axe":12.0,&"bow":8.0,&"spear":9.0,&"dagger":4.0}
	expect(ResourceModel.normal_attack_cost(&"unknown")==0.0 and ResourceModel.focused_attack_cost(&"bow")==20.0 and ResourceModel.focused_attack_cost(&"spear")==18.0 and ResourceModel.focused_attack_cost(&"dagger")==12.0,"unknown or future action received a cost")
	for family in expected:
		var n=game()
		if family in [&"axe",&"bow"]:
			n.armory.attach_legacy(&"sword")
		elif family in [&"spear",&"dagger"]:
			n.clock.hours=7.7
			n.player.position=Vector2(354,274)
			n.residents[&"salma"].unbind()
			n.residents[&"salma"].position=n.residents[&"salma"].definition.route[-1]
			n.residents[&"salma"]._waypoint=n.residents[&"salma"].definition.route.size()-1
			expect(n.armory.buy(StringName("oak_"+str(family)),&"oak"),"legal shop ownership "+str(family))
		n.player.position=Vector2(1000,306)
		expect(n.combat.equip(family),"equip cost fixture "+str(family))
		await physics_frame; await physics_frame
		var r=n.combat.resources
		var cost: float=expected[family]
		expect(ResourceModel.normal_attack_cost(family)==cost,"wrong cost definition "+str(family))
		var starts: Array[int]=[0]
		n.combat.player_attacked.connect(func() -> void: starts[0]+=1)
		expect(r.spend_stamina(100.0-cost+0.25),"unfunded fixture "+str(family))
		press(n,KEY_SPACE)
		await step(n,1)
		expect(starts[0]==0 and equal(r.state.stamina,cost-0.25) and n.combat._attack_cooldown==0.0,"unfunded attack committed or charged "+str(family))
		await step(n,370)
		expect(r.full(),"natural recovery "+str(family))
		press(n,KEY_SPACE)
		await step(n,1)
		var charged: float=100.0-r.state.stamina
		expect(starts[0]==1 and equal(charged,cost) and r.state.mana==100.0,"actual attack charge "+str(family))
		press(n,KEY_SPACE)
		await step(n,1)
		expect(starts[0]==1 and equal(r.state.stamina,100.0-cost),"repeat input charged "+str(family))
		var saved: Dictionary=n._snapshot.capture(n)
		n=await roundtrip(n,"08e1c-normal-"+str(family))
		r=n.combat.resources
		expect(n._snapshot.capture(n)==saved,"cost save changed "+str(family))
		await step(n,5)
		expect(equal(r.state.stamina,100.0-cost) and r.state.mana==100.0,"resumed normal charged twice "+str(family))
		await step(n,180)
		expect(r.full() and n.world_audit().valid,"weapon recovery/accounting "+str(family))
		var entry: Dictionary={"family":str(family),"normal_charged":charged,"unfunded_rejected":true,"resume_single_charge":true}
		if family==&"axe":
			# 25 stamina was enough under the old 22-point rule; not now.
			expect(r.spend_stamina(75.0),"axe focus affordability fixture")
			n._update_context()
			expect(n.hud._special_label.text.contains("قليل"),"axe focus HUD falsely ready")
			press(n,KEY_Q)
			await step(n,1)
			expect(not n.combat.special.active() and equal(r.state.stamina,25.0),"unfunded axe Q committed")
			await step(n,370)
			expect(r.full(),"axe focus recovery")
			press(n,KEY_Q)
			await step(n,1)
			var focus_paid: float=100.0-r.state.stamina
			expect(n.combat.special.active() and equal(focus_paid,28.0),"actual axe Q cost")
			var focused: Dictionary=n._snapshot.capture(n)
			n=await roundtrip(n,"08e1c-axe-focus")
			r=n.combat.resources
			expect(n._snapshot.capture(n)==focused and n.combat.special.active(),"axe Q save lost commitment")
			await step(n,10)
			expect(equal(r.state.stamina,72.0) and r.state.mana==100.0,"resumed axe Q charged twice")
			entry["focus_charged"]=focus_paid
		weapon_cost_evidence.append(entry)
		n.free(); await process_frame

func sprint(rate: int) -> void:
	var n=game()
	n.clock.rate=rate
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	var r=n.combat.resources
	var origin: Vector2=n.player.position
	var run_speed: float=n.progression.run_speed()
	var walk_speed: float=n.progression.walk_speed()
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	await step(n,60)
	release_controls()
	var distance: float=n.player.position.x-origin.x
	expect(absf(distance-run_speed)<0.6 and equal(r.state.stamina,92.0),"sprint cost or speed x"+str(rate))
	expect(n.player.running and r.state.mana==100.0,"running presentation/pool x"+str(rate))
	var saved: Dictionary=n._snapshot.capture(n)
	n._open_session_menu()
	await step(n,60)
	expect(n._snapshot.capture(n)==saved,"pause advanced resources x"+str(rate))
	n._resume_session()
	# Holding Shift without movement must not consume more energy.
	Input.action_press(&"run")
	await step(n,6)
	Input.action_release(&"run")
	expect(equal(r.state.stamina,92.0),"stationary Shift cost")
	await step(n,100)
	expect(r.full(),"ordinary regeneration x"+str(rate))
	# Below the cost of one run tick, movement falls back to walking;
	# holding Shift does not cause a per-frame sprint/recovery oscillation.
	expect(r.spend_stamina(99.95),"exhausted sprint fixture")
	origin=n.player.position
	Input.action_press(&"move_left"); Input.action_press(&"run")
	await step(n,60)
	expect(absf(origin.x-n.player.position.x-walk_speed)<0.6 and n._sprint_exhausted and not n.player.running,"exhausted player cannot walk or keeps sprinting x"+str(rate))
	expect(r.state.stamina>7.9 and r.state.stamina<8.2,"walking did not recover while Shift held")
	Input.action_release(&"run")
	await step(n,1)
	var before: float=r.state.stamina
	origin=n.player.position
	Input.action_press(&"run")
	await step(n,6)
	release_controls()
	expect(absf(origin.x-n.player.position.x-run_speed*0.1)<0.6 and equal(r.state.stamina,before-0.8) and not n._sprint_exhausted,"new Shift press did not resume funded sprint")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"sprint invalid snapshot")
	print("CARLOS_RESOURCES_RATE ",JSON.stringify({"rate":rate,"one_second_sprint_distance":distance,"one_second_sprint_cost":8.0,"exhaustion_walk_distance":walk_speed}))
	n.free(); await process_frame

func persistence() -> void:
	var n=game()
	n.player.position=Vector2(1000,306)
	await physics_frame; await physics_frame
	# Mana API only: no spell action is implied by this test fixture.
	expect(n.combat.resources.spend_mana(25.0),"mana reserve fixture")
	press(n,KEY_Q)
	await step(n,1)
	var saved: Dictionary=n._snapshot.capture(n)
	expect(saved.extensions.has(&"combat_resources") and n._snapshot.validate(saved).ok,"active non-full resources save")
	expect(equal(saved.extensions.combat_resources.stamina,78.0) and equal(saved.extensions.combat_resources.mana,75.0),"saved commitment values")
	for mode in range(9):
		var bad: Dictionary=saved.duplicate(true)
		match mode:
			0: bad.extensions.combat_resources.stamina=-1.0
			1: bad.extensions.combat_resources.mana=101.0
			2: bad.extensions.combat_resources.stamina_delay=0.61
			3: bad.extensions.combat_resources.mana_delay=1.51
			4: bad.extensions.combat_resources.mana=NAN
			5: bad.extensions.combat_resources.version=99
			6: bad.extensions.combat_resources.erase("stamina_delay")
			7: bad.extensions.combat_resources.stamina=100.0
			8: bad.extensions.combat_resources=ResourceModel.initial()
		expect(not n._snapshot.validate(bad).ok,"invalid resource snapshot accepted "+str(mode))
	# Legacy committed sword Q shape from before resources and the combo.
	var prior: Dictionary=saved.duplicate(true)
	prior.extensions.erase(&"combat_resources")
	prior.extensions.erase(&"sword_combo")
	prior.combat.attack_cooldown=0.0
	prior.extensions.special={"version":1,"family":&"sword","remaining":0.35-1.0/60.0,"cooldown":3.0-1.0/60.0,"direction":prior.player.facing}
	var old=game(prior)
	expect(old.load_result.ok and old.combat.resources.full() and old.combat.special.active() and old._snapshot.capture(old)==prior,"legacy snapshot migration")
	old.free(); await process_frame
	n=await roundtrip(n,"combat-resources-active")
	expect(n._snapshot.capture(n)==saved and n.combat.sword_focus_active(),"disk lost active resource timing")
	await step(n,20)
	expect(n.combat.sword_focus_active() and n.combat.focus_preparing() and equal(n.combat.resources.state.stamina,78.0) and equal(n.combat.resources.state.mana,75.0),"resume charged twice or regenerated early")
	expect(equal(n.hud._stamina_bar.value,78.0) and equal(n.hud._mana_bar.value,75.0),"restored HUD values")
	var pool: Dictionary=n.combat.resources.state.duplicate()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	expect(Cave.contains(n.player.position) and n.combat.resources.state==pool,"enter cave reset resources")
	n.player.position=Cave.ORIGIN+Vector2(480,668)
	n._interact()
	expect(not Cave.contains(n.player.position) and n.combat.resources.state==pool,"leave cave reset resources")
	expect(n.world_audit().valid,"resources affected world ledger")
	n.player.hurt(n.player.hp)
	await step(n,1)
	expect(n.player.hp==n.player.max_hp and n.combat.resources.full(),"defeat recovery did not restore both pools")
	n.free(); await process_frame

func run() -> void:
	model()
	await actions()
	await weapon_costs()
	for rate in [1,2,4]: await sprint(rate)
	await persistence()
	release_controls()
	var proof:={"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"weapon_costs":weapon_cost_evidence,"method":"actual input and movement, per-family physical action costs, independent mana API, real-time recovery, disk parity and legacy saves"}
	print("CARLOS_COMBAT_RESOURCES ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("resources.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
