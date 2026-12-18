extends SceneTree
const Slot = preload("res://character_slots.gd")
const Cave = preload("res://cave_interior.gd")
const Wind = preload("res://world/wind_cache.gd")
const Journey = preload("res://journey_state.gd")
var checks := 0
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok: failures.append(reason)
func run() -> void:
	var g = load("res://game.tscn").instantiate()
	g.boot_mode = &"fresh"
	g.character_id = "7".repeat(32)
	g.save_directory = Slot.path_for(g.character_id)
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	check(g.progression.attribute_ids().size()==5,"new profile has five attributes")
	check(not g.progression.spend_attribute(&"intellect"),"cannot spend absent points")
	var starting: Dictionary=g._snapshot.capture(g)
	var weapon_id: StringName=g.armory.state.equipped
	var price_start: int=g.trade.player[&"copper"]
	check(not g.buy_gear(&"iron_coat") and g.trade.player[&"copper"]==price_start, "remote/unavailable forge cannot charge")
	g.discovered.append(&"wind")
	g.discovered.append(Wind.ID)
	g.discovered.append(Cave.INSCRIPTION_ID)
	check(g.hero_kit.claim(&"inscription") and g.hero_kit.claim(&"wind_cache") and not g.hero_kit.claim(&"wind_cache"),"finite discovery and quest merit")
	check(g.progression.character_track().level == 1 and g.progression.attribute_points() == 0, "merits do not pay character XP")
	for threat in g.combat.threats:
		if g.journey.state.essence >= g.journey.level_cost(): break
		g.combat.damage_threat(threat, threat.actor, 100, &"sword")
	g.player.position = Journey.POINTS.oak.position
	g.rest_panel.open()
	check(g.buy_soul_level(1, g.journey.level_cost()) and g.progression.attribute_points() == 2, "earned souls buy two points at camp")
	g.rest_panel.close()
	check(g.progression.spend_attribute(&"intellect") and g.progression.spend_attribute(&"endurance") and g.progression.attribute_points()==0,"spend fifth attribute and endurance once each")
	check(g.combat.resources.capacity==Vector2(105,106),"resource capacity follows equipped hero")
	check(g.combat.resources.state.stamina==100.0 and g.combat.resources.state.mana==100.0, "capacity rise does not refill")
	g.combat.resources.advance(4.0)
	check(g.combat.resources.state.stamina==105.0 and g.combat.resources.state.mana==106.0,"pools use new caps")
	var smith = g.residents[&"rashid"]
	g.clock.hours=maxf(float(smith.definition.start_hour)+0.1,g.clock.hours)
	smith.position=smith.definition.route[-1]
	g.player.position=smith.position
	check(g._smith_ready(),"real forge location and time")
	var old := g.player.position as Vector2
	g.player.position += Vector2(90.0,0.0)
	check(not g.buy_gear(&"iron_coat"),"same open hours but outside reach")
	g.player.position=old
	check(g.buy_gear(&"iron_coat") and not g.buy_gear(&"iron_coat"),"finite purchase")
	check(g.armory.equipped_load()==0,"unequipped coat has no weight")
	check(g.equip_gear(&"iron_coat") and g.armory.equipped_load()==2,"equipped coat burden")
	check(g.buy_gear(&"buckler") and g.equip_gear(&"buckler") and g.combat._has_shield(),"actual shield item")
	var hp: int=g.player.hp
	check(g.combat.begin_guard(Vector2.RIGHT) and g.combat.guard.shield_active and g.combat.receive_player_hit(2,Vector2.RIGHT,false,true)==0 and g.player.hp==hp,"equipped shield uses perfect contact")
	g.combat.guard.reset()
	check(g.upgrade_gear(weapon_id) and not g.upgrade_gear(weapon_id) and g.armory.state.equipped==weapon_id,"smith upgrade stable identity once")
	check(g.combat.arcana_enabled and g.combat.enhancements.equipped.has(&"power"),"legitimate learn path works without F8")
	check(g.combat.resources.spend_mana(5),"non-full expanded resource fixture")
	var save: Dictionary=g._snapshot.capture(g)
	var v: Dictionary=g._snapshot.validate(save)
	check(v.ok,"new save valid: "+v.error)
	check(g.world_audit().valid,"smith copper remains conserved")
	if v.ok:
		var copy = load("res://game.tscn").instantiate()
		copy.boot_mode=&"resume"
		copy.incoming_snapshot=save
		root.add_child(copy)
		check(copy.load_result.ok and copy.hero_kit.state==g.hero_kit.state and copy.combat.resources.capacity==Vector2(105,106) and copy.combat.resources.state==g.combat.resources.state,"extended equipment/points/pools roundtrip")
		copy.queue_free()
	var forgery: Dictionary=save.duplicate(true)
	forgery.extensions.hero_kit.intellect=5
	check(not g._snapshot.validate(forgery).ok,"invalid expenditure rejected")
	var before_reset: int = g.trade.player[&"copper"]
	check(not g.respec_attributes() and g.trade.player[&"copper"] == before_reset
		and g.progression.attribute_points() == 0, "smith visit no longer spends money or resets ranks")
	g.player.position = Journey.POINTS.oak.position
	check(g.respec_attributes() and g.progression.attribute_points()==2 and g.combat.resources.capacity==Vector2(100,100),
		"paid respec at flame restores points and clamps capacity")
	check(g.trade.player[&"copper"]==price_start-14 and g.world_audit().valid,"upgrade and respec transfer, not mint/burn")
	check(g._snapshot.validate(starting).ok,"fresh save remains readable")
	g.queue_free()
	await process_frame
	print("CARLOS_P7C_KIT ",JSON.stringify({"checks":checks,"errors":failures}))
	quit(0 if failures.is_empty() else 1)
