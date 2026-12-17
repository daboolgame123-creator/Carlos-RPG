extends "res://verify_p8c_slice.gd"
## The normal profile and input paths, on the real P8C surfaces and cave.
## Decisions are driven by a deterministic bot, not presented as human play.
const Slots = preload("res://character_slots.gd")
const Journey = preload("res://journey_state.gd")
const Spells = preload("res://spell_cast.gd")
const RETURN_FROM_OAK := [
	Vector2(495,306),Vector2(715,302),Vector2(994,312),Vector2(1216,302),Vector2(1472,306),Vector2(1536,306),
	Vector2(1600,306),Vector2(1732,300),Vector2(1876,305),Vector2(2036,306), Vector2(2036,430),
	Vector2(2036,576),Vector2(2036,684),Vector2(1990,740),Vector2(2074,808),Vector2(2150,876),
	Vector2(2312,908),Vector2(2466,882),Vector2(2660,886),Vector2(2734,937),Vector2(2818,969)
]

func frame(n: Node, desired := Vector2.ZERO, sprint := false, aim := Vector2.ZERO, interact := false) -> void:
	await super.frame(n, desired, sprint, aim, interact)
	if not metrics.has("first_affordable") and n.journey.state.essence >= n.journey.level_cost():
		metrics.first_affordable = {"seconds": float(metrics.frames) / 60.0, "souls": n.journey.state.essence}

func _souls_before_death(n: Node) -> Dictionary:
	var encounters := {}
	var ordinary := 0
	var boss := 0
	for id in n.journey.state.kills:
		var amount: int = maxi(0, n.journey.state.kills[id].amount)
		if amount == 0: continue
		encounters[id] = amount
		if id == Cave.GUARDIAN_ID: boss += amount
		else: ordinary += amount
	return {"encounters": encounters, "ordinary": ordinary, "boss": boss}

func pause_driver(n: Node) -> void:
	n.set_process(false)
	n.set_physics_process(false)
	n.clock.set_process(false)
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken += amount)
	n.combat.player_attacked.connect(func() -> void: metrics.attacks += 1)

func rest(n: Node) -> bool:
	await key_press(n,KEY_E)
	if not expect(n.rest_panel.is_open() and not n.rest_panel._ready_buttons[0].disabled,"E opened the normal Arabic campfire panel"): return false
	n.rest_panel._ready_buttons[0].pressed.emit()
	n.rest_panel.close()
	return expect(n.journey.state.visited.has(&"oak") and n.player.hp==n.player.max_hp and n.combat.resources.full(),"campfire restored resources and recorded the last rest")

func route(n: Node, points: Array) -> bool:
	# The first main-hall approach is wide and within spell range, with
	# time to finish a cast before the goblin can interrupt at close range.
	if points==[Vector2(480,400),Vector2(480,366)]:
		if not await walk(n,Vector2(480,443)): return false
		if not await try_spark(n): return false
	return await super.route(n,points)

func try_spark(n: Node) -> bool:
	var t := get_threat(n,Cave.GOBLIN_ID)
	if not expect(not t.is_empty() and t.hp>0 and is_instance_valid(t.actor), "native goblin exists at the spell site"): return false
	await key_press(n,KEY_7)
	expect(n.combat.enhancements.active(&"ember"),"earned Ember used through 7")
	# Feed the production cursor; confirm the ray by native damage and
	# surviving burn effect on the approached target, not by a stub.
	var event := InputEventMouseMotion.new()
	event.position=n.get_canvas_transform()*(t.actor.global_position+Combat.AIM_OFFSET)
	n._unhandled_input(event)
	var mana: float=n.combat.resources.state.mana
	var hp: int=t.hp
	var momentum: int=n.combat.momentum.points
	var visible: bool=not n.combat._blocked(n.player.position,t.actor.position)
	var gap: float=n.player.position.distance_to(t.actor.position)
	await key_press(n,KEY_Z)
	var paid: float=mana-n.combat.resources.state.mana
	expect(is_equal_approx(paid,float(Spells.DATA[&"spark"].mana)) and n.combat.casting.busy(),"Z started a live cast and charged exact mana")
	for i in 31: await frame(n)
	metrics.spark={"mana_charged":paid,"direct_damage":hp-t.hp,"burn":n.combat.burning.has(t.id),"target_gap":gap,"clear_at_input":visible}
	var landed := expect(hp>t.hp and t.hp>0 and n.combat.burning.has(t.id) and n.combat.momentum.points==momentum,"Spark hit a real foe and applied burn without momentum")
	if not landed: return false
	# Back up physically while burn finishes. Damage-over-time is not a
	# weapon hit; do not otherwise invalidate the retained melee ledger.
	var after_ray: int=t.hp
	if not await walk(n,Vector2(480,550)): return false
	for i in 180:
		if not n.combat.burning.has(t.id): break
		await frame(n)
	var ticks: int=after_ray-t.hp
	metrics.spark.burn_damage=ticks
	return expect(t.hp>0 and ticks==2 and not n.combat.burning.has(t.id) and n.combat.momentum.points==momentum,
		"burn dealt two separate damage ticks, then expired without charging momentum") \
		and expect(n.journey.state.kills[t.id].damage == hp - t.hp, "both the live cast and its burn count toward the soul share")

func fight(n: Node, id: StringName, focus_first:=false, require_victory:=true) -> bool:
	if id==Cave.GUARDIAN_ID:
		var earned: int=n.combat.momentum.points
		expect(n.combat.momentum.enabled and n.combat.momentum.ready(),"ordinary contact filled default momentum before the Guardian")
		if n.combat.momentum.ready():
			# Execute in the open before advancing; spend after commit even
			# without contact. The boss itself remains the original fight.
			await key_press(n,KEY_Q)
			for i in 128: await frame(n)
			metrics.special={"earned":earned,"remaining":n.combat.momentum.points}
			expect(n.combat.momentum.points==0,"Q committed and consumed naturally earned momentum")
	return await super.fight(n,id,focus_first,require_victory)

func reclaim(n: Node) -> bool:
	var pocket: int=n.journey.state.essence
	expect(pocket >= Journey.SOULS.guardian and n.journey.state.kills[Cave.GUARDIAN_ID].amount == Journey.SOULS.guardian
		and n.journey.state.sources.is_empty(), "boss award came from the encounter, not corpse loot")
	if not await walk_surface(n,[Vector2(2660,886),Vector2(2734,937),Vector2(2818,969)]): return false
	var slime := get_threat(n,&"slime_glade")
	if not expect(is_instance_valid(slime.actor) and slime.hp>0,"native glade slime is the defeat fixture"): return false
	var hp_min: int=n.player.hp
	for i in 2100:
		if not n.journey.state.drop.is_empty(): break
		await frame(n)
		hp_min=mini(hp_min,n.player.hp)
	if not expect(n.player.position==Journey.POINTS[&"oak"].position and n.player.hp==n.player.max_hp and n.journey.state.essence==0 and n.journey.state.drop.get("amount",0)==pocket,"ordinary enemy damage caused death, respawn and exactly one loss"): return false
	var origin: Vector2=n.journey.state.drop.point
	expect(origin.distance_to(Vector2(2818,969))<40.0 and hp_min<n.player.max_hp and n.combat.momentum.points==0,"drop stayed at the actual reachable loss area and lost momentum")
	if not await rest(n): return false
	if not await walk_surface(n,RETURN_FROM_OAK.slice(0,-1)+[origin]): return false
	await key_press(n,KEY_E)
	expect(n.journey.state.essence==pocket and n.journey.state.drop.is_empty(),"ordinary E recovered all earned essence")
	await key_press(n,KEY_E)
	expect(n.journey.state.essence==pocket and n.journey.state.drop.is_empty(),"second E cannot duplicate the drop")
	metrics.essence={"earned_and_recovered":pocket,"minimum_health_before_defeat":hp_min}
	return true

func finish() -> void:
	print("P8E_JOURNEY ",JSON.stringify({"checks":checks,"errors":errors,"metrics":metrics,"godot":Engine.get_version_info().string,
		"method":"fresh production menu, real fixed-step keyboard/cursor and loaded physics, no save fixture, resets, position or inventory injection"}))
	quit(0 if errors.is_empty() else 1)

func run() -> void:
	label="P8E"
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		expect(false,"fresh isolated Godot user root required")
		finish()
		return
	metrics={"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var menu:=Scene.instantiate()
	menu.force_boot_menu=true
	menu.test_persistence_override=true
	root.add_child(menu)
	current_scene=menu
	menu.session_menu._new.pressed.emit()
	menu.session_menu._name.text="رحّال الوهدة"
	menu.session_menu._new.pressed.emit()
	var n: Node=current_scene
	if not expect(n!=menu and n.session_started and Slots.valid_id(n.character_id),"created new independent profile through the real menu"):
		finish()
		return
	pause_driver(n)
	await physics_frame
	var id: String=n.character_id
	var ok := await rest(n)
	if ok: ok=await surface(n)
	if ok: ok=await cave(n)
	if ok:
		metrics.earnings = _souls_before_death(n)
		ok = await reclaim(n)
	if ok:
		var home: Array = RETURN_FROM_OAK.slice(0, -1)
		home.reverse()
		home.append(Journey.POINTS.oak.position)
		ok = await walk_surface(n, home)
	if ok:
		await key_press(n, KEY_E)
		var balance: int = n.journey.state.essence
		var cost: int = n.journey.level_cost()
		ok = expect(n.rest_panel.is_open() and not n.rest_panel._level_button.disabled, "natural adventure earned the first level price")
		if ok:
			n.rest_panel._level_button.pressed.emit()
			n.rest_panel._level_button.pressed.emit()
			n.rest_panel.close()
			expect(n.journey.level() == 2 and n.journey.state.essence == balance - cost
				and n.progression.attribute_points() == 2, "real campfire purchase debited souls and awarded two points")
			expect(n.progression.spend_attribute(&"intellect") and n.progression.attribute_points() == 1
				and n.combat.resources.capacity.y == 106.0, "one point affected the native mana cap")
			metrics.progression = {"souls_before": balance, "cost": cost, "remaining": n.journey.state.essence,
				"legacy_xp": n.progression.state.total_xp, "level": n.progression.character_track().level,
				"seconds_to_first_purchase": float(metrics.frames) / 60.0}
	if ok:
		expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"adventure chronology, loot and copper remain valid")
		var saved: Dictionary=n.save_now()
		var disk: Dictionary=n._save_store.read()
		expect(saved.ok and disk.ok and disk.get("state",{})==n._snapshot.capture(n),"physically published snapshot with exact disk parity")
		n._open_session_menu()
		n.session_menu._continue.pressed.emit()
		var restored: Node=current_scene
		if expect(restored!=n and restored.character_id==id and restored.load_result.ok,"same character resumed through the production menu"):
			n=restored
			pause_driver(n)
			expect(n._snapshot.capture(n)==disk.get("state",{}) and n.world_audit().valid,"exact resume preserves quest, money, player, world, equipment, time and spell state")
			expect(n.armory.state.equipped==Armory.CAVE_BLADE and n.adventure_bag.state.finds.get(&"river_votive",0)==1 and n.combat.arcana_enabled and n.journey.state.essence == metrics.progression.remaining and n.journey.level() == 2 and not n._recover_essence(),"restored custody, arcana and one recovered drop")
	expect(ok,"completed the full connected, same-character adventure")
	release_controls()
	n.queue_free()
	await process_frame
	finish()
