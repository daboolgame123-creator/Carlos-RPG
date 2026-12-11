extends "res://verify_cave_guardian.gd"
const Weapons=preload("res://weapons.gd")
const Armory=preload("res://armory.gd")
const Contract=preload("res://attack_contract.gd")
const Combo=preload("res://sword_combo.gd")
const Pool=preload("res://combat_resources.gd")
const Actor=preload("res://actor.gd")
const Hammer=preload("res://hammer_action.gd")
const DT:=1.0/60.0
var rows: Array[Dictionary]=[]

func press(n: Node, action: StringName) -> void:
	var event:=InputEventAction.new()
	event.action=action
	event.pressed=true
	n._unhandled_input(event)

func numbers() -> void:
	for id in Weapons.CATALOG:
		var profile:=Weapons.definition_profile(id)
		expect(profile.family in Weapons.IDS and int(profile.load) in [0,1,2],"bounded individual load "+str(id))
	expect(Armory.family_of(&"oak_axe")==&"axe" and Armory.family_of(&"miner_axe")==&"axe","historic hammer family stays axe")
	expect(not Weapons.CATALOG.has(&"axe") and Weapons.DATA[&"axe"].title=="مطرقة","historical name still means hammer")
	expect(Weapons.definition_load(&"missing")==0 and not Weapons.IDS.has(&"axe_new"),"neutral fallback; no new family")
	expect(Pool.normal_attack_cost(&"sword",1)==8.0 and Pool.focused_attack_cost(&"sword",1)==25.0 and Pool.normal_attack_cost(&"axe",2)==15.0,"candidate costs")
	var combo:=Combo.new()
	var pool:=Pool.new()
	expect(combo.request_normal(Vector2.RIGHT,0.44,pool,1)==&"started" and combo.phase()==Contract.WINDUP,"heavy sword accepts first press")
	var hit:=combo.advance(0.39,pool,1)
	expect(hit.size()==1 and hit[0].type==Contract.IMPACT and pool.state.stamina==92.0,"medium sword normal spends base cost once")
	expect(combo.request_normal(Vector2.UP,0.44,pool,1)==&"buffered" and pool.state.stamina==92.0,"buffer does not collect up front")
	var follow:=combo.advance(0.06,pool,1)
	expect(follow.size()==1 and follow[0].type==&"started" and pool.state.stamina==84.0 and combo.state.aim==Vector2.UP,"medium sword follow-up pays exact base cost")
	var focus:=Combo.new()
	var focus_pool:=Pool.new()
	focus_pool.state.stamina=24.0
	expect(focus.request_focus(Vector2.RIGHT,0.44,focus_pool,1)==&"stamina_low" and not focus.active() and focus_pool.state.stamina==24.0,"medium focus rejects before commitment")
	focus_pool.state.stamina=25.0
	expect(focus.request_focus(Vector2.RIGHT,0.44,focus_pool,1)==&"started" and focus_pool.state.stamina==0.0,"medium focus paid at first commitment")
	var snapshot:=combo.capture()
	var restored:=Combo.new()
	expect(restored.restore(snapshot) and restored.capture()==snapshot,"same combo format")
	expect(restored.advance(0.01,pool,1).is_empty() and pool.state.stamina==84.0,"restore does not charge again")

func obtain(n: Node, item: StringName) -> void:
	if item==&"starter_sword": return
	if item==&"miner_axe":
		expect(n.armory.claim_mine_axe(),"finite existing cache")
		expect(not n.armory.claim_mine_axe(),"existing cache cannot duplicate")
		return
	n.player.position=n.MARKET_SPOTS[&"oak"]
	n.clock.hours=12.0
	var merchant: Node=n.residents[n.MERCHANTS[&"oak"]]
	merchant.position=merchant.definition.route[-1]
	var sum_before: int=n.trade.player.copper+n.trade.villages[&"oak"].merchant_copper
	var money_before: int=n.trade.player.copper
	expect(n.armory.buy(item,&"oak"),"authorized real purchase "+str(item))
	expect(n.trade.player.copper==money_before-Weapons.CATALOG[Armory.GENESIS[item].definition].buy,"exact fixed purchase price "+str(item))
	expect(n.trade.player.copper+n.trade.villages[&"oak"].merchant_copper==sum_before,"purchase conserves copper")
	expect(not n.armory.buy(item,&"oak"),"no duplicate purchase")

func measure(item: StringName, family: StringName, load: int) -> void:
	var n:=game()
	obtain(n,item)
	expect(n.combat.equip(item) and n.armory.state.equipped==item and n.combat.weapon_id==family,"equip individual "+str(item))
	expect(n.armory.equipped_load()==load and not n.combat.momentum.enabled,"effective load and timer mode")
	var mastery: Dictionary=n.progression.state.masteries.duplicate(true)
	var start := Vector2(510,270)
	n.player.position=start
	n.player.reset_physics_interpolation()
	await physics_frame
	Input.action_press(&"move_right")
	await step(n,10)
	Input.action_release(&"move_right")
	var walk_distance: float=n.player.position.x-start.x
	expect(absf(walk_distance-n.progression.walk_speed()*Weapons.ground_speed_factor(load)*10*DT)<0.02,"weighted collision movement "+str(item))
	n.player.position=start
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	await step(n,10)
	expect(n.player.running,"weighted sprint retains running presentation")
	Input.action_release(&"run")
	Input.action_release(&"move_right")
	var run_distance: float=n.player.position.x-start.x
	expect(absf(run_distance-n.progression.run_speed()*Weapons.ground_speed_factor(load)*10*DT)<0.02,"weighted sprint "+str(item))
	n.player.position=start
	n.player.facing=Vector2.RIGHT
	n.combat.resources.reset()
	press(n,&"dodge")
	await step(n,1)
	expect(n.dodge.active() and n.player.position.x>start.x,"roll committed and moved on first physics tick")
	var roll_cost: float=Pool.MAX_STAMINA-n.combat.resources.state.stamina
	expect(roll_cost==Weapons.action_cost(Pool.DODGE_COST,load),"roll paid once")
	expect(not n.armory.can_switch(),"no load swap during committed roll")
	n=await roundtrip(n,str(item)+"-roll")
	expect(n.armory.equipped_load()==load and n.dodge.active(),"exact roll identity restored")
	await step(n,12)
	var roll_distance: float=n.player.position.x-start.x
	expect(absf(roll_distance-68.0*Weapons.roll_speed_factor(load))<0.04 and not n.dodge.active(),"roll retains duration and distance, resume included")
	await step(n,10)
	n.combat.resources.reset()
	n.combat.attack(Vector2.RIGHT)
	var windup: float=n.combat._pending_time if family==&"axe" else Combo.contact_time(1,n.combat.sword_combo.state.period)
	var lock: float=n.combat._attack_cooldown
	expect(windup>0.0 and lock>windup and n.combat.committed_heading()==Vector2.RIGHT,"attack starts immediately, locked aim and native movement")
	expect(Pool.MAX_STAMINA-n.combat.resources.state.stamina==Pool.normal_attack_cost(family,load),"weighted attack paid once")
	expect(n.combat._pending_weapon==family if family==&"axe" else n.combat.sword_combo.phase()==Contract.WINDUP,"family attack path preserved")
	n=await roundtrip(n,str(item)+"-windup")
	expect(n.combat._attack_cooldown==lock and n.combat.committed_heading()==Vector2.RIGHT,"original attack clock survives")
	await step(n,60)
	expect(n.combat._pending_weapon==&"" and not n.combat.sword_combo.active(),"no stuck pending attack")
	expect(n.progression.state.masteries==mastery and n.world_audit().valid,"no mastery mutation or inventory duplication from equip/empty swings")
	rows.append({"item":str(item),"family":str(family),"load":load,"walk_10_ticks":walk_distance,"run_10_ticks":run_distance,"roll":roll_distance,"roll_cost":roll_cost,"normal_cost":Pool.normal_attack_cost(family,load),"windup":windup,"lock":lock})
	n.free()
	await process_frame

func hammer_contact() -> void:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var player:=Actor.new()
	player.role=Actor.ROLE_PLAYER
	player.position=Vector2(2300,280)
	player.hp=20
	player.max_hp=20
	actors.add_child(player)
	var combat:=Combat.new()
	combat.player=player
	combat.actors=actors
	scene.add_child(combat)
	expect(combat.armory.claim_mine_axe() and combat.equip(&"miner_axe"),"isolated heavy hammer equipped")
	combat.threats.clear()
	combat.test_enemy_attacks=true
	combat.test_enemy_motion=true
	combat.test_enemy_survive=true
	var enemy: Dictionary=combat._threat(&"weight_target",&"forest",&"goblin",player.position+Vector2(30,0))
	combat.threats.append(enemy)
	combat._spawn(enemy)
	await physics_frame
	await physics_frame
	combat.attack(Vector2.RIGHT)
	combat.attack(Vector2.RIGHT)
	expect(enemy.hp==7 and combat.resources.state.stamina==85.0 and combat.hammer_buffer_aim==Vector2.RIGHT,"no early damage or buffered debit")
	combat.tick(0.19)
	expect(enemy.hp==7 and combat._pending_weapon==&"axe","hammer no early hit")
	combat.tick(0.02)
	expect(enemy.hp==4 and combat._pending_weapon==&"" and player.combat_pose().action==&"axe_recover","first contact exactly once with hammer pose")
	combat.tick(0.20)
	expect(enemy.hp==4 and not combat.hammer_finish_active(),"heavy follow-through still active at the basic hammer boundary")
	combat.tick(0.09)
	expect(enemy.hp==4 and combat.hammer_finish_active() and combat.resources.state.stamina==65.0,"distinct second stroke pays 20 only at commitment")
	combat.tick(Hammer.FINISH_TELL - 0.01)
	expect(enemy.hp==4,"second stroke respects its tell")
	combat.tick(0.02)
	expect(enemy.hp==1 and player.combat_pose().action==&"hammer_finish_recover","second contact retains distinct pose and damage")
	combat.tick(0.70)
	expect(enemy.hp==1 and combat._pending_weapon==&"" and combat.can_switch_weapon(),"two contacts only, recovery ends")
	scene.free()
	await process_frame

func run() -> void:
	numbers()
	await measure(&"starter_sword",&"sword",0)
	await measure(&"oak_sword",&"sword",1)
	await measure(&"oak_axe",&"axe",0)
	await measure(&"miner_axe",&"axe",2)
	await hammer_contact()
	expect(rows[0].roll>rows[1].roll and rows[0].windup<rows[1].windup and rows[0].lock<rows[1].lock,"sword variants differ physically on same family")
	expect(rows[2].roll>rows[3].roll and is_equal_approx(rows[2].windup,rows[3].windup) and rows[2].lock<rows[3].lock,"hammer variant extends recovery without delaying input or tell")
	print("CARLOS_P6B_WEIGHT "+JSON.stringify({"checks":checks,"errors":errors,"measurements":rows}))
	quit(0 if errors.is_empty() else 1)
