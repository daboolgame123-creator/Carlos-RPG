extends "res://verify_cave_guardian.gd"
## Exercise actual committed Q timelines, with ordinary physical collisions.
## Isolated test-kit equipment only. No changed reach, stamina, damage or AI.
const Hammer=preload("res://hammer_action.gd")
const Dagger=preload("res://dagger_action.gd")
const DT:=1.0/60.0
var observations: Array[Dictionary]=[]

func settle(n: Node) -> bool:
	for i in range(300):
		n.stream.update_position(n.player.position)
		var ready:=true
		for id in n.stream._wanted:
			if not n.stream.loaded.has(id): ready=false
		if ready:
			await physics_frame
			await physics_frame
			return n.stream.loaded.has(&"wind") and n.stream.loaded.has(&"willow")
		OS.delay_msec(2)
		await physics_frame
	return false

func probe(family: StringName, y: float, east: bool, loaded_neighbor: bool, should_cross: bool) -> void:
	var n:=game()
	var from_id: StringName=&"wind" if east else &"willow"
	var to_id: StringName=&"willow" if east else &"wind"
	var start:=Vector2(1518.0 if east else 1554.0,y)
	var aim:=Vector2.RIGHT if east else Vector2.LEFT
	var tag: String=str(family)+"/"+str(y)+"/"+str(east)+"/"+str(loaded_neighbor)
	expect(n.stream.ensure_region(from_id),tag+" source mounted")
	n.player.position=start
	n.player.facing=aim
	n.player.reset_physics_interpolation()
	if loaded_neighbor:
		expect(await settle(n),tag+" both mounted")
	else:
		n.stream._update_gates()
		await physics_frame
		await physics_frame
		expect(not n.stream.loaded.has(to_id),tag+" neighbor absent")
	expect(n.stream.contains_loaded_point(start),tag+" valid source")
	expect(n.stream.contains_loaded_point(Vector2(1545.0 if east else 1527.0,y))==loaded_neighbor,tag+" exact loaded destination")
	expect(not n.stream.contains_loaded_point(Vector2(-1,-330)) and not n.stream.contains_loaded_point(Vector2(100,700)),tag+" no world fallback")
	n.armory.grant_test_weapons()
	expect(n.combat.equip(family),tag+" equip")
	expect(n.combat.begin_special(aim),tag+" actual Q")
	var initial_cost:float=100.0-n.combat.resources.state.stamina
	for i in range(60):
		if not n.combat.special.active(): break
		n.combat.tick(DT)
		await physics_frame
	var travel:float=(n.player.position-start).dot(aim)
	var maximum:float=Hammer.DISTANCE if family==&"axe" else Dagger.MAX_TRAVEL
	var crossed:bool=n.player.position.x>=1536.0 if east else n.player.position.x<1536.0
	expect(not n.combat.special.active() and n.combat.special.state.cooldown>0.0,tag+" completed once with cooldown")
	expect(is_equal_approx(initial_cost,28.0 if family==&"axe" else 12.0),tag+" unchanged resource cost")
	expect(travel>=0.0 and travel<=maximum+0.25,tag+" bounded swept movement")
	if should_cross:
		expect(crossed and absf(travel-maximum)<0.25,tag+" full physical crossing")
	else:
		expect(not crossed and travel<maximum-0.5,tag+" physical barrier or unloaded neighbor stops motion")
	observations.append({"case":tag,"distance":travel,"maximum":maximum,"crossed":crossed,"expected_cross":should_cross,"initial_cost":initial_cost})
	n.free()
	await process_frame

func run() -> void:
	var opened:bool="--open-seam" in OS.get_cmdline_user_args()
	for family: StringName in [&"axe",&"dagger"]:
		await probe(family,-270.0,true,true,true)
		await probe(family,-330.0,true,true,opened)
		await probe(family,-210.0,false,true,opened)
		await probe(family,-330.0,true,false,false)
	expect(observations.size()==8,"all weapon movement cases")
	print("CARLOS_OPEN_SEAM_WEAPONS ",JSON.stringify({"checks":checks,"errors":errors,"opened":opened,"observations":observations}))
	quit(0 if errors.is_empty() else 1)
