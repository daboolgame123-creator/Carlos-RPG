extends "res://verify_cave_guardian.gd"
const Momentum=preload("res://combat_momentum.gd")
const Combo=preload("res://sword_combo.gd")
const Resources=preload("res://combat_resources.gd")

func execution_case(family: StringName) -> void:
	var n:=game()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(family),"equip "+str(family))
	n.player.position=Vector2(510,270)
	n.combat.momentum.points=100
	n.combat.special.state.cooldown=1.25
	expect(n.combat.begin_special(Vector2.RIGHT) and n.combat.momentum.points==100,"reserve, bypass legacy timer "+str(family))
	expect(n.combat.ability.family==family and not n.combat.begin_special(Vector2.RIGHT),"one committed action")
	var paid: float=100.0-n.combat.resources.state.stamina
	expect(paid==Resources.focused_attack_cost(family),"actual resources paid once")
	n=await roundtrip(n,"p6e-pending-"+str(family))
	expect(n.combat.ability.family==family and n.combat.momentum.points==100,"uncrossed execution survives reload")
	expect(n.combat.resources.state.stamina==100.0-paid,"no double cost on restore")
	var used:=false
	for i in range(80):
		await step(n,1)
		if n.combat.momentum.points==0:
			used=true
			break
	expect(used and n.combat.ability.family==&"","actual execution (including a miss) consumes exactly once "+str(family))
	n=await roundtrip(n,"p6e-executed-"+str(family))
	await step(n,90)
	expect(n.combat.momentum.points==0 and not n.combat.begin_special(Vector2.RIGHT),"execution/multi-hit/wait cannot refill "+str(family))
	n.free()
	await process_frame

func run() -> void:
	var n:=game()
	expect(n.combat.momentum.enabled and not n.combat.legacy_momentum_contract and n.combat.momentum.points==0,"fresh starts in approved mode")
	var baseline: Dictionary=n._snapshot.capture(n)
	baseline.extensions.erase(&"momentum")
	n.free()
	await process_frame
	n=game(baseline)
	expect(n.load_result.ok and n.combat.momentum.enabled and n.combat.momentum.points==0,"old save migrates to zero and default enabled")
	n.combat.momentum.points=47
	n=await roundtrip(n,"p6e-partial")
	expect(n.combat.momentum.enabled and n.combat.momentum.points==47,"explicit old extension retains charge")
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"axe") and n.combat.momentum.points==47 and n.combat.equip(&"sword"),"meter shared across physical items")
	n.combat.clear_boundary_attacks()
	expect(n.combat.momentum.points==47,"transition retains charge")
	n.combat.momentum.points=100
	n.combat.resources.state.stamina=0.0
	expect(not n.combat.begin_special(Vector2.RIGHT) and n.combat.momentum.points==100 and not n.combat.sword_combo.active(),"unfunded action rejected")
	n.combat.resources.reset()
	expect(n.combat.begin_special(Vector2.RIGHT),"funded preparation")
	var bad: Dictionary=n._snapshot.capture(n)
	bad.extensions.ability_commitment.family=&"bow"
	expect(not n._snapshot.validate(bad).ok,"invalid reserved family rejected")
	n.combat.cancel_sword_focus()
	expect(n.combat.momentum.points==100 and n.combat.ability.family==&"" and n.combat.resources.state.stamina==78.0,"early cancel retains charge, no stamina refund")
	n.combat.resources.reset()
	expect(n.combat.equip(&"axe") and n.combat.begin_special(Vector2.RIGHT),"hammer before leap")
	n.combat.cancel_special_preparation()
	expect(n.combat.ability.family==&"" and n.combat.momentum.points==100,"cancel before actual displacement")
	n.player.hp=0
	n._return_to_village()
	expect(n.combat.momentum.enabled and n.combat.momentum.points==0 and n.combat.ability.family==&"","defeat loses charge but not mode")
	n.free()
	await process_frame
	for family in [&"sword",&"axe",&"spear",&"dagger",&"bow"]:
		await execution_case(family)
	# A real normal contact changes HP and grants the family award, not an
	# artificial timer. The durable bear fixture is confined to this process.
	n=game()
	expect(n.stream.ensure_region(&"forest"),"native forest target")
	await physics_frame
	var target: Dictionary={}
	for t in n.combat.all_threats():
		if t.id==&"bear_ruins": target=t
	expect(not target.is_empty() and is_instance_valid(target.actor),"native contact fixture")
	n.player.position=target.actor.position-Vector2(26,0)
	target.cooldown=5.0
	var hp: int=target.hp
	n.combat.attack(Vector2.LEFT)
	await step(n,30)
	expect(target.hp==hp and n.combat.momentum.points==0,"ordinary miss never charges")
	n.combat.attack(Vector2.RIGHT)
	await step(n,10)
	expect(target.hp<hp and n.combat.momentum.points==int(Momentum.WEIGHTS[&"sword"]),"confirmed normal contact charges once")
	var charge: int=n.combat.momentum.points
	n.combat.damage_threat(target,target.actor,1,&"spear",Vector2.INF,false,false,0,false,true)
	expect(n.combat.momentum.points==charge,"periodic damage never charges")
	n.free()
	await process_frame
	print("CARLOS_P6E_ABILITY "+JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
