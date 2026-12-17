extends "res://verify_cave_guardian.gd"
const Journey=preload("res://journey_state.gd")
const Slot=preload("res://character_slots.gd")
var proof: Dictionary={}
var rendered:=false
func pressing(n: Node, button: int) -> void:
	for press in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=button
		event.pressed=press
		n._input(event)

func frames(key: String, count: int) -> void:
	if not rendered: return
	var durations: Array[float]=[]
	var before:=Time.get_ticks_usec()
	for i in count:
		await RenderingServer.frame_post_draw
		var after:=Time.get_ticks_usec()
		durations.append((after-before)/1000.0)
		before=after
	durations.sort()
	proof[key]={"frames":count,"p95_ms":durations[ceili(count*0.95)-1],"max_ms":durations[-1],"draw_calls":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}

func finish() -> void:
	print("CARLOS_P7F_ADVENTURE ",JSON.stringify({"checks":checks,"errors":errors,"metrics":proof,"rendered":rendered}))
	quit(0 if errors.is_empty() else 1)

func run() -> void:
	if OS.get_environment("CARLOS_P7F_TEST")!="1" or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("user://saves")):
		expect(false,"fresh isolated Godot user root required")
		finish()
		return
	rendered="--render-proof" in OS.get_cmdline_user_args()
	if rendered and DisplayServer.get_name()=="headless":
		expect(false,"render proof must not be headless")
		finish()
		return
	Engine.max_fps=60
	var menu:=Scene.instantiate()
	menu.force_boot_menu=true
	menu.test_persistence_override=true
	root.add_child(menu)
	current_scene=menu
	menu.session_menu._request_new()
	menu.session_menu._name.text="رحّال الاختبار"
	menu.session_menu._shift(-1)
	menu.session_menu._request_new()
	var n: Node=current_scene
	if n==menu:
		expect(false,"production create failed: "+menu.session_menu._message.text)
		finish()
		return
	n.set_physics_process(false)
	n.set_process(false)
	var id: String=n.character_id
	expect(Slot.valid_id(id) and n.combat.momentum.enabled and n.combat.momentum.points==0 and n.combat.arcana_enabled,"production creation, momentum and initial arcana")
	var clock_base: float=n.clock.hours
	await frames("village",60)
	expect(n._rest_here(),"rest at starting marker")
	n._toggle_equipment()
	await frames("inventory",60)
	expect(n.equipment.is_open() and n.equipment._category_button.visible,"real inventory panel and category buttons")
	n.equipment.close()
	# Route to the blacksmith is staged; use the ordinary custody/payment
	# operations on the native workshop and committed weapon instance.
	var smith=n.residents[&"rashid"]
	n.clock.hours=maxf(float(smith.definition.start_hour)+0.1,n.clock.hours)
	smith.position=smith.definition.route[-1]
	n.player.position=smith.position
	var weapon: StringName=n.armory.state.equipped
	expect(n.buy_gear(&"buckler") and n.equip_gear(&"buckler") and n.upgrade_gear(weapon),"smith sold and equipped a shield, upgraded the original sword")
	expect(n.world_audit().valid,"smith transfer preserved copper")
	n._toggle_equipment()
	n.equipment._category=1
	n.equipment.refresh()
	expect(&"buckler" in n.equipment._listed and &"pendant" not in n.equipment._listed,"smith offers material gear, never essence pendant")
	n.equipment.select_item(&"buckler")
	n.equipment._mark_selected()
	expect(n.adventure_bag.protected_from_sale(&"buckler"),"new equipment can be favorited")
	n.equipment.close()
	# Mount real terrain, use actual ordinary sword contacts. Fixture keeps
	# target cooldowns generous and repositions to legal approach points;
	# no override of hp, momentum, inventory drops, stamina, or mana.
	var begin:=Time.get_ticks_usec()
	expect(n.stream.ensure_region(&"forest"),"forest mount")
	await physics_frame
	await physics_frame
	proof["forest_mount_and_two_physics_ms"]=(Time.get_ticks_usec()-begin)/1000.0
	var slain:=0
	var hp_sum:=0
	for enemy_id in [&"slime_spring",&"bear_ruins",&"goblin_pass",&"wolf_road"]:
		var threat: Dictionary={}
		for candidate in n.combat.threats:
			if candidate.id==enemy_id: threat=candidate;break
		if threat.is_empty() or not is_instance_valid(threat.actor): continue
		var actor: Node=threat.actor
		var aim:=Vector2.ZERO
		for offset in [Vector2(-23,0),Vector2(23,0),Vector2(0,-23),Vector2(0,23)]:
			var spot: Vector2=actor.position+offset
			if n.mount.clear_at(spot,7) and not n.combat._blocked(spot,actor.position):
				n.player.position=spot
				aim=-offset.normalized()
				break
		if aim.is_zero_approx(): continue
		threat.cooldown=24.0
		await physics_frame
		var before: int=actor.hp
		for i in 9:
			if actor.hp<=0: break
			n.combat.attack(aim)
			await step(n,41)
		hp_sum+=before-actor.hp
		if actor.hp==0:
			n.player.position=actor.position
			if n.combat.collect_loot(): slain+=1
		if n.combat.momentum.ready(): break
	expect(slain>=1 and n.journey.state.essence > 0 and n.journey.state.sources.is_empty(),"native corpse and once-only essence reached")
	proof["before_Q"]=n.combat.momentum.points
	expect(n.combat.momentum.ready() and hp_sum>0,"natural default-mode charge during the same adventure")
	if n.combat.momentum.ready():
		expect(n.combat.begin_special(Vector2.RIGHT),"ordinary Q enters effect from earned charge")
		await step(n,90)
		expect(n.combat.momentum.points==0,"committed special spends once even if it misses")
	proof["native_damage"]=hp_sum
	proof["loot_collected"]=slain
	n.stream.ensure_region(&"oak")
	n.player.position=Journey.POINTS[&"oak"].position
	n._update_context()
	if n.journey.state.essence >= n.journey.level_cost():
		n.rest_panel.open()
		expect(n.buy_soul_level(1, n.journey.level_cost()) and n.progression.spend_attribute(&"intellect"), "earned attribute points invested")
		n.rest_panel.close()
	var carried: int = n.journey.state.essence
	# Real B quick chooser + d-pad/A contract with the same mapping table.
	n.player.hp=mini(n.player.hp,n.player.max_hp-2)
	n._pad_focus=true
	var original: Dictionary=n._pad.bindings.duplicate()
	pressing(n,JOY_BUTTON_B)
	expect(n._pad_quick and n.hud._arcana_quick.visible,"Xbox quick menu shows native spell controls")
	pressing(n,JOY_BUTTON_DPAD_UP)
	if n._pad_menu.current==n.hud._arcana_buttons[0]: pressing(n,JOY_BUTTON_DPAD_RIGHT)
	# Confirm the visible control. A successful click is processed by the
	# normal input adapter, not a test call to begin_spell.
	expect(n._pad_menu.current==n.hud._arcana_buttons[1],"D-pad navigation selected Mend")
	var mana_before:float=n.combat.resources.state.mana
	var health_before: int=n.player.hp
	pressing(n,JOY_BUTTON_A)
	await step(n,46)
	expect(n.player.hp>health_before and n.combat.resources.state.mana<mana_before and n._pad.bindings==original,"Mend from Xbox input without remap")
	pressing(n,JOY_BUTTON_B)
	pressing(n,JOY_BUTTON_DPAD_UP)
	for i in 3:
		if n._pad_menu.current==n.hud._arcana_buttons[2]: break
		pressing(n,JOY_BUTTON_DPAD_RIGHT)
	expect(n._pad_menu.current==n.hud._arcana_buttons[2],"Xbox chooser reaches equipped enhancement")
	pressing(n,JOY_BUTTON_A)
	await step(n,1)
	expect(n.combat.enhancements.active(&"ember"),"Xbox activates enhancement along ordinary input path")
	n._leave_controller()
	expect(n._rest_here(),"rest again with gear and progression")
	n.stream.ensure_region(&"willow")
	n.player.position=Journey.POINTS[&"willow"].position
	await physics_frame
	expect(n._rest_here() and n._travel_to_rest(&"oak"),"discovered rest travel")
	n.player.hp=0
	n._return_to_village()
	proof["drop"]={"amount":n.journey.state.drop.get("amount",0),"distance":n.player.position.distance_to(n.journey.state.drop.get("point",n.player.position)),"hp":n.player.hp}
	expect(n.player.position==Journey.POINTS[&"willow"].position and not n._recover_essence(), "death returns to last used point without remote recovery")
	expect(n._travel_to_rest(&"oak"),"returned to the site of loss via discovered rest route")
	var recovered: bool=n._recover_essence()
	proof["recovered"]=recovered
	expect(proof.drop.amount==carried and recovered and not n._recover_essence(),"one death and one recovery in same adventure")
	var save_begin:=Time.get_ticks_usec()
	var saved: Dictionary=n.save_now()
	proof["foreground_save_ms"]=(Time.get_ticks_usec()-save_begin)/1000.0
	expect(saved.ok,"actual profile save: "+saved.error)
	n._open_session_menu()
	n._session_action(&"continue")
	var restored=current_scene
	expect(restored!=n and restored.character_id==id and restored.journey.state.essence==carried and restored.armory.state.equipped==weapon and restored.hero_kit.state.weapon_ranks.has(weapon) and restored.combat.momentum.enabled,"menu resumes same full adventure")
	expect(restored.clock.hours>clock_base and restored.world_audit().valid,"resumed chronology and accounting")
	restored.queue_free()
	await process_frame
	finish()
