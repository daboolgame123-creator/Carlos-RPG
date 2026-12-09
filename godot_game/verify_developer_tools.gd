extends "res://verify_cave_guardian.gd"
const Resources=preload("res://combat_resources.gd")
const Poise=preload("res://goblin_poise.gd")
const Armory=preload("res://armory.gd")

func press(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	n._input(key)

func toggle(n: Node,id: StringName) -> void:
	var button: Button=n.developer_panel._buttons[id]
	button.pressed.emit()

func run() -> void:
	var n=game()
	expect(not n.developer_panel.is_open() and n.developer_options.is_empty(),"developer defaults")
	var original: Dictionary=n._snapshot.capture(n)
	press(n,KEY_F8)
	expect(n.developer_panel.is_open() and n._modal_open(),"F8 opens real modal")
	await step(n,5)
	expect(n._snapshot.capture(n)==original,"open menu advanced world")
	var cash: Dictionary=n.trade.player.duplicate(true)
	var growth: Dictionary=n.progression.state.duplicate(true)
	var prior_owners: Dictionary=n.armory.state.owners.duplicate()
	n.developer_panel._grant_button.pressed.emit()
	expect(n.armory.owned_items().size()==5,"one of each weapon in bag")
	for family in [&"sword",&"axe",&"bow",&"spear",&"dagger"]:
		expect(n.armory.preferred_item(family)!=&"","test family granted "+str(family))
	expect(n.trade.player==cash and n.progression.state==growth and n.armory.state.owners.size()==prior_owners.size(),"grant preserves money mastery and finite identities")
	for id in [Armory.CAVE_BLADE,Armory.MINE_AXE,Armory.SECRET_DAGGER,Armory.WIND_SPEAR]:
		expect(n.armory.state.owners[id]==prior_owners[id],"grant never opens rare reward")
	var granted: Dictionary=n._snapshot.capture(n)
	n.developer_panel._grant_button.pressed.emit()
	expect(n._snapshot.capture(n)==granted,"repeat grant is idempotent")
	expect(n._snapshot.validate(granted).ok and n.world_audit().valid,"granted kit is a valid normal save")
	n=await roundtrip(n,"developer-weapon-kit")
	expect(n.armory.owned_items().size()==5 and n.trade.player==cash and n.progression.state==growth,"test kit survives disk restart")
	press(n,KEY_F8)
	toggle(n,&"player_survive")
	toggle(n,&"enemy_survive")
	toggle(n,&"stamina")
	toggle(n,&"mana")
	toggle(n,&"cooldown")
	expect(n.player.test_no_death and n.combat.test_enemy_survive and n.combat.resources.test_mana and n.combat.resources.test_stamina and n.combat.test_no_cooldown,"UI flags wired")
	n.player.hurt(100)
	expect(n.player.hp==1,"player survival")
	n.player.hurt(5)
	expect(n.player.hp==1 and n.player.hit_feedback.active(),"player floor contact")
	var pool: Resources=n.combat.resources
	for i in range(20):
		expect(pool.spend_stamina(100.0) and pool.spend_mana(100.0) and pool.spend_block(20),"unlimited costs")
		expect(pool.full(),"unlimited pools stay full")
	expect(not n._snapshot.capture(n).extensions.has(&"combat_resources"),"invalid resource extension")
	await n._developer_travel(&"entrance")
	expect(n.current_region==Cave.REGION_ID and n.player.position==Cave.ARRIVAL,"direct cave")
	await n._developer_travel(&"goblin")
	var g: Dictionary=n.combat.threats[4]
	expect(g.actor.position.distance_to(n.player.position)>=20.0 and g.actor.position.distance_to(n.player.position)<=70.0 and Cave.contains_floor(n.player.position),"goblin safe landing")
	n.player.hp=n.player.max_hp
	press(n,KEY_F8)
	expect(not n.developer_panel.is_open(),"F8 closes")
	var toward: Vector2=(g.actor.position-n.player.position).normalized()
	var damage_xp: int=n.progression.state.masteries[&"sword"].xp
	n.combat.damage_threat(g,g.actor,100,&"sword",n.player.position,false,true,3)
	expect(g.hp==1 and g.actor.hp==1 and n.combat.goblin_poise.phase(g.id)==Poise.STAGGER,"enemy floor and poise")
	var earned: int=n.progression.state.masteries[&"sword"].xp
	var sounds: int=n.combat.hit_audio.events
	n.combat.hit_audio.advance(0.1)
	n.combat.damage_threat(g,g.actor,10,&"sword",n.player.position,false,false,1)
	expect(g.hp==1 and g.actor.hit_feedback.active() and n.combat.hit_audio.events>sounds and n.progression.state.masteries[&"sword"].xp==earned and earned>damage_xp,"repeat hit without fictitious loss")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"immortal enemy save")
	n.combat._clear_attacks()
	expect(n.combat.begin_special(toward),"first special")
	for i in range(60): n.combat.tick(1.0/60.0)
	expect(n.combat.special.state.cooldown==0.0 and n.combat.begin_special(toward),"cooldown skips only after committed attack")
	n.combat._clear_attacks()
	press(n,KEY_F8)
	toggle(n,&"enemy_motion")
	toggle(n,&"enemy_attacks")
	var old: Vector2=g.actor.position
	press(n,KEY_ESCAPE)
	expect(not n.developer_panel.is_open(),"escape closes")
	for i in range(60): n.combat.tick(1.0/60.0)
	expect(g.actor.position==old and g.windup==0.0 and n.combat.enemy_shots.is_empty(),"freeze and attack suppression")
	press(n,KEY_F8)
	toggle(n,&"enemy_motion")
	expect(not n.combat.test_enemy_motion and n.combat.test_enemy_attacks,"independent switches")
	n._developer_action(&"reset")
	expect(n.developer_options.is_empty() and not n.player.test_no_death and not n.combat.test_enemy_survive and not pool.test_stamina and not pool.test_mana and not n.combat.test_enemy_attacks and not n.combat.test_enemy_motion and not n.combat.test_no_cooldown,"reset all")
	# Kill through ordinary damage; the explicit revive action uses real
	# lifecycle accounting and must not duplicate a living enemy.
	n.combat.damage_threat(g,g.actor,100,&"sword",n.player.position)
	expect(g.hp==0,"normal death restored")
	await n._developer_travel(&"entrance")
	n._developer_action(&"revive")
	expect(g.hp==7 and n.lifecycle.state.lives[g.id].generation==1,"ordinary explicit respawn")
	n._developer_action(&"revive")
	expect(n.lifecycle.state.lives[g.id].generation==1,"no duplicate live enemy")
	await n._developer_travel(&"archer")
	var archer: Dictionary=n.combat.extra_threats[2]
	expect(n.player.position.distance_to(archer.actor.position)<=70.0 and Cave.contains_floor(n.player.position),"archer safe landing")
	await n._developer_travel(&"guardian")
	var boss: Dictionary=guardian(n)
	expect(n.player.position.distance_to(boss.actor.position)<=70.0 and Cave.contains_floor(n.player.position),"guardian safe landing")
	n.combat.damage_threat(boss,boss.actor,100,&"sword",n.player.position)
	expect(boss.hp==0 and not n.cave_playtest,"guardian first death ordinary")
	await n._developer_travel(&"entrance")
	n._developer_action(&"revive")
	expect(boss.hp==18 and n.lifecycle.state.lives[boss.id].generation==1 and n.cave_playtest and not n.persistence_enabled and n._snapshot.cave_playtest,"guardian test-only revival")
	expect(not n.save_now().ok and n._snapshot.validate(n._snapshot.capture(n)).ok,"guardian test save isolation")
	await n._developer_travel(&"village")
	expect(n.current_region==&"oak" and n.player.position==n.SPAWN and n.world_audit().valid,"village return and conserved world")
	var state: Dictionary=n._snapshot.capture(n)
	expect(not state.extensions.has(&"developer_tools"),"developer flags not saved")
	n.free(); await process_frame
	print("CARLOS_DEVELOPER_TOOLS ",JSON.stringify({"checks":checks,"errors":errors,"scope":"actual F8 modal, buttons, health floors, resources, cooldown, attack/movement controls, all travel destinations, ledger respawn and boss save isolation"}))
	quit(0 if errors.is_empty() else 1)
