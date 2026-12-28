extends "res://verify_hammer_combo.gd"
## Regression for the player poses used directly by both preview and weapon draw.
const Combo := preload("res://sword_combo.gd")
const Figure := preload("res://world/art_identity/figure.gd")
const Ranger := preload("res://presentation/p8b2_actor_art.gd")
const DT := 1.0 / 60.0
var completed_strokes := 0
var completed_interruption := false

func stroke(family: StringName, connects: bool) -> void:
	var sample := fixture()
	var combat: Combat = sample.combat
	var hero: Actor = sample.player
	combat.armory.grant_test_weapons()
	expect(combat.equip(family), "%s is available" % family)
	var enemy := target(combat, &"pose_target", hero.position + Vector2(32 if connects else -32, 0))
	var initial_hp: int = enemy.hp
	combat.attack(Vector2.RIGHT)
	var first := hero.render_combat_pose()
	expect(Figure.hero_frame(hero, first, 0) == 5, "%s starts preparation in the authored atlas" % family)
	var contact := float(combat.weapon_profile(family).windup)
	if family == &"sword":
		contact = Combo.contact_time(1, combat.sword_combo.state.period)
		expect(first.action == &"sword_combo_1", "sword starts painting without damage")
	else:
		contact = combat._pending_time
		expect(first.preparing and is_zero_approx(first.progress), "%s first pose is the start of preparation" % family)
		expect(Ranger.ranger_row(hero, first) == 13, "preparation begins in the first sprite row")
	var load_time := 0.55 * contact
	combat.tick(load_time)
	var load := hero.render_combat_pose()
	expect(enemy.hp == initial_hp and load.hand.distance_to(first.hand) > 1.0, "%s visibly loads before contact" % family)
	if family != &"sword":
		expect(Ranger.ranger_row(hero, load) == 14, "%s advances its preparation sprite" % family)
	combat.tick(contact - load_time + 0.00001)
	var strike := hero.render_combat_pose()
	expect(Figure.hero_frame(hero, strike, 0) == 6, "%s shows contact in the authored atlas for hit and miss" % family)
	expect((enemy.hp < initial_hp) == connects, "%s resolves contact exactly once" % family)
	expect(strike.hand.distance_to(load.hand) > 1.0, "%s follows its attack clock on hit or miss" % family)
	var grip: Transform2D = hero.held_weapon_view.held_transform(strike)
	expect(grip.origin == Vector2(strike.hand).round() and is_equal_approx(grip.get_rotation(), wrapf(float(strike.weapon_angle), -PI, PI)), "%s blade shares the sampled gripping hand" % family)
	if family == &"sword":
		expect(strike.blade_trail.y > 0.0 and hero.sword_contact_visible() == connects, "sword swing always renders, hit reaction requires contact")
	else:
		expect(not strike.preparing and Ranger.ranger_row(hero, strike) == 15, "%s executes before settling" % family)
	var after_hit: int = enemy.hp
	for _frame in 5:
		combat.tick(DT)
	var settle := hero.render_combat_pose()
	expect(Figure.hero_frame(hero, settle, 0) >= 7, "%s advances authored recovery" % family)
	expect(settle.hand.distance_to(strike.hand) > 0.5 and enemy.hp == after_hit, "%s recovery animates without another strike" % family)
	combat.tick(1.0)
	expect(hero.render_combat_pose().action == &"idle" and enemy.hp == after_hit, "%s returns to idle" % family)
	completed_strokes += 1
	sample.scene.free()
	await process_frame

func interrupt_windup() -> void:
	var sample := fixture()
	var combat: Combat = sample.combat
	var hero: Actor = sample.player
	var enemy := target(combat, &"interrupt_target", hero.position + Vector2(32, 0))
	var initial_hp: int = enemy.hp
	combat.attack(Vector2.RIGHT)
	combat.tick(DT)
	combat._interrupt_player()
	expect(hero.render_combat_pose().action == &"idle", "interruption clears the pending attack pose")
	combat.tick(1.0)
	expect(enemy.hp == initial_hp, "interrupted attack cannot hit late")
	completed_interruption = true
	sample.scene.free()
	await process_frame

func run() -> void:
	for family: StringName in [&"sword", &"spear", &"axe"]:
		await stroke(family, true)
		await stroke(family, false)
	await interrupt_windup()
	expect(completed_strokes == 6 and completed_interruption, "all hit, miss, and interruption cases reached the end")
	print("P9_PLAYER_ATTACK_PRESENTATION ", JSON.stringify({"checks": checks, "errors": errors}))
	quit(0 if errors.is_empty() else 1)
