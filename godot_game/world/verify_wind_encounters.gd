extends "res://verify_cave_playthrough.gd"
## New region coverage: actual gameplay frames on the main route and in
## an optional goblin encounter; separate exact lifecycle/restore fixtures.
const WindIds: Array[StringName]=[&"wind_tower_goblin",&"wind_pass_wolf",&"wind_ridge_bear"]
const Life=preload("res://monster_lifecycle.gd")

func live(n: Node) -> bool:
	return n.player.hp>0 and Combat.TERRITORIES[&"wind"].has_point(n.player.position)

func init_metrics() -> void:
	metrics={"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}

func at_wind(n: Node,point: Vector2) -> void:
	# Initial spawn occurs on ordinary lifecycle clock, with the player
	# still in the village. No new XP, no early appearance near player.
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"wind")
	n.player.position=point
	n._update_context()
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken+=amount)
	await physics_frame
	await physics_frame

func walk_world(n: Node,target: Vector2) -> bool:
	for i in range(1800):
		if not live(n): return expect(false,"left region or defeated")
		var offset: Vector2=target-n.player.position
		if offset.length()<4.0: return true
		await frame(n,offset,false)
	return expect(false,"route stalled at "+str(n.player.position)+" toward "+str(target))

func migration() -> void:
	label="pre-WORLD-02B1 six-extra save"
	init_metrics()
	var n=game()
	var canonical: Dictionary=n._snapshot.capture(n)
	var old: Dictionary=canonical.duplicate(true)
	for entry in old.extensions.lifecycle.extra.slice(6):
		old.extensions.lifecycle.lives.erase(entry.id)
		old.extensions.progression.encounters.erase(entry.id)
	old.extensions.lifecycle.extra.resize(6)
	expect(n._snapshot.validate(old).ok,"previous canonical roster accepted")
	var before:=old.duplicate(true)
	var restored=game(old)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==canonical,"append-only migration exact parity")
	expect(old==before,"caller save untouched")
	expect(restored.world_audit().valid and restored.progression.state.total_xp==0,"no retroactive XP or loot")
	for id in WindIds:
		var t:=get_threat(restored,id)
		expect(t.hp==0 and not t.loot and restored.lifecycle.state.lives[id].generation==-1,"new dormant life "+str(id))
	for size in [7,8]:
		var partial:=canonical.duplicate(true)
		for entry in partial.extensions.lifecycle.extra.slice(size):
			partial.extensions.lifecycle.lives.erase(entry.id)
			partial.extensions.progression.encounters.erase(entry.id)
		partial.extensions.lifecycle.extra.resize(size)
		expect(not n._snapshot.validate(partial).ok,"unreleased partial roster refused "+str(size))
	n.free()
	restored.free()
	await process_frame

func check_spawn(n: Node) -> void:
	var shape:=CircleShape2D.new()
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=shape
	query.collision_mask=1
	for id in WindIds:
		var t:=get_threat(n,id)
		expect(not t.is_empty() and t.region==&"wind","known regional enemy "+str(id))
		if t.is_empty(): continue
		expect(t.hp==Combat.SPECIES[t.kind].hp and is_instance_valid(t.actor) and t.loot,"native spawn "+str(id))
		expect(n.lifecycle.state.lives[id].generation==0,"first generation "+str(id))
		shape.radius=Combat.SPECIES[t.kind].radius+1.0
		query.transform=Transform2D(0.0,t.home)
		expect(n.player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty(),"home terrain clearance "+str(id))

func main_road() -> void:
	label="safe main road"
	init_metrics()
	var n=game()
	await at_wind(n,Vector2(700,-30))
	check_spawn(n)
	var ok:=true
	for target: Vector2 in [Vector2(700,-94),Vector2(805,-176),Vector2(955,-210),Vector2(1105,-270),Vector2(1475,-270)]:
		if not await walk_world(n,target):
			ok=false
			break
		for id in WindIds:
			var t:=get_threat(n,id)
			expect(not t.engaged and t.hp==Combat.SPECIES[t.kind].hp,"undisturbed optional encounter "+str(id))
	expect(ok and n.player.hp==8 and metrics.damage_taken==0 and metrics.attacks==0,"ordinary walking needs no fight")
	expect(n.world_audit().valid,"main road conservation")
	reports.append({"route":label,"completed":ok,"frames":metrics.frames,"damage":metrics.damage_taken})
	release_controls()
	n.free()
	await process_frame

func optional_fight() -> void:
	label="native optional tower combat"
	init_metrics()
	var n=game()
	await at_wind(n,Vector2(510,-246))
	# Same normal input-driven fight/collect driver as the cave. No direct
	# damage, loadout changes, invulnerability or paused enemies here.
	var won: bool=await fight(n,WindIds[0],false,false)
	expect(won,"normal input combat and loot completed")
	if won:
		expect(n.progression.state.total_xp==70 and n.trade.player[&"iron_ore"]==1,"exact goblin XP and one loot")
		var t:=get_threat(n,WindIds[0])
		expect(not t.loot and not n.combat.collect_loot(),"corpse cannot pay twice")
		expect(n.lifecycle.state.lives[t.id].generation==0,"same life after kill")
		var saved: Dictionary=n._snapshot.capture(n)
		var store=Store.new(n._snapshot.validate,"user://saves/tests/wind-02b1-"+str(Time.get_ticks_usec()))
		var written: Dictionary=store.write(saved)
		var read: Dictionary=store.read()
		expect(written.ok and read.ok and read.get("state",{})==saved,"disk combat/loot parity")
		if read.ok:
			n.free()
			await process_frame
			n=game(read.state)
			t=get_threat(n,WindIds[0])
			expect(n.load_result.ok and n._snapshot.capture(n)==saved,"native restore")
			expect(t.hp==0 and not t.loot and n.progression.state.total_xp==70,"dead/paid life restored once")
			expect(n.world_audit().valid,"restored accounting")
	reports.append({"route":label,"won":won,"frames":metrics.frames,"min_hp":metrics.min_hp,"damage":metrics.damage_taken,"fights":metrics.fights})
	release_controls()
	n.free()
	await process_frame

func lifecycle_contract() -> void:
	label="accounted renewal and distance guard"
	init_metrics()
	var n=game()
	await at_wind(n,Vector2(600,-435))
	var wolf:=get_threat(n,WindIds[1])
	if not expect(is_instance_valid(wolf.get("actor")),"wolf fixture"):
		n.free()
		return
	var created: int=n.lifecycle.state.created[&"hide"]
	# Exact accounting fixture ONLY; the native fight above tests gameplay.
	expect(n.combat.damage_threat(wolf,wolf.actor,6,&"sword"),"one authoritative death")
	var due: float=n.lifecycle.state.lives[wolf.id].due
	expect(n.progression.state.total_xp==60,"wolf reward")
	expect(n.combat.collect_loot() and not n.combat.collect_loot(),"loot paid once")
	n.lifecycle.advance(due,n.player.position)
	expect(wolf.hp==0,"no respawn near player")
	n.stream.ensure_region(&"oak")
	n.player.position=n.SPAWN
	n.lifecycle.advance(due-0.01,n.player.position)
	expect(wolf.hp==0,"no early renewal")
	n.lifecycle.advance(due,n.player.position)
	expect(wolf.hp==6 and n.lifecycle.state.lives[wolf.id].generation==1,"ordinary renewable life")
	expect(n.progression.state.total_xp==60 and n.lifecycle.state.created[&"hide"]==created+1 and n.world_audit().valid,"renewal not a retroactive reward")
	n.free()
	await process_frame

func run() -> void:
	await migration()
	await main_road()
	await optional_fight()
	await lifecycle_contract()
	print("CARLOS_WIND_ENCOUNTERS ",JSON.stringify({"checks":checks,"errors":errors,"reports":reports,"method":"ordinary input main road and goblin combat; exact isolated lifecycle/migration fixtures"}))
	quit(0 if errors.is_empty() else 1)
