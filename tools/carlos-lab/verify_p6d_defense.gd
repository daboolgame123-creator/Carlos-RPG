extends "res://verify_cave_guardian.gd"
const Defense=preload("res://defense_contract.gd")
const Dodge=preload("res://player_dodge.gd")
const Pool=preload("res://combat_resources.gd")
const Armory=preload("res://armory.gd")

func run() -> void:
	for mode in [Defense.SWORD,Defense.BRACE,Defense.SHIELD]:
		expect(Defense.contact(mode,Vector2.RIGHT,Vector2.RIGHT,true,true,true)==Defense.NONE,"unblockable stays unblockable")
		expect(Defense.contact(mode,Vector2.RIGHT,Vector2.LEFT,false,true,true)==Defense.NONE,"rear cannot block")
		expect(Defense.contact(mode,Vector2.RIGHT,Vector2.ZERO,false,true,true)==Defense.NONE,"no source")
	expect(Defense.contact(Defense.BRACE,Vector2.RIGHT,Vector2.RIGHT,false,false,true)==Defense.NONE,"hammer not projectile guard")
	expect(Defense.contact(Defense.SHIELD,Vector2.RIGHT,Vector2.RIGHT,false,false,true)==Defense.SHIELD,"projectile has no perfect melee window")
	var n:=game()
	var resources: Pool=n.combat.resources
	var hp: int=n.player.hp
	expect(n.combat.begin_guard(Vector2.RIGHT),"existing sword defense")
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT,false,true)==1 and n.player.hp==hp-1 and resources.state.stamina==80.0,"sword chip and contact cost")
	resources.state.stamina=5.0
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT,false,true)==2 and n.combat.guard.broken and resources.state.stamina==0.0,"unfunded contact drains and breaks")
	n.combat.guard.reset()
	n.player.hp=n.player.max_hp
	resources.reset()
	expect(n.combat.guard.begin_shield(Vector2.RIGHT),"limited shield uses live combat receiver")
	expect(n.combat.receive_player_hit({&"crush":2,&"magic":1},Vector2.RIGHT,false,true,5)==0 and resources.state.stamina==94.0 and not n.combat.player_staggered(),"perfect absorbs a compound hit, no poise and paid")
	expect(n.combat.receive_player_hit(3,Vector2.RIGHT,false,true)==1 and resources.state.stamina==70.0,"group contact cannot repeat perfect")
	n.combat.guard.reset()
	n.combat.guard.begin_shield(Vector2.RIGHT)
	n.combat.guard.advance(Defense.SHIELD_PERFECT_TIME+0.001)
	expect(n.combat.receive_player_hit(3,Vector2.RIGHT,false,true)==1,"late block not perfect")
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT,true,true)==2,"radial/unblockable bypass unchanged")
	var saved: Dictionary=n._snapshot.capture(n)
	expect(not saved.extensions.has(&"guard"),"held shield not serialized")
	n.combat.guard.reset()
	n.player.hp=n.player.max_hp
	resources.reset()
	expect(n.armory.claim_mine_axe() and n.combat.equip(Armory.MINE_AXE),"equip weighted hammer")
	expect(n.combat.begin_guard(Vector2.RIGHT) and resources.state.stamina==80.0,"weighted brace costs 20 on commitment")
	expect(n.combat.receive_player_hit(2,Vector2.RIGHT,false,true)==0 and not n.combat.guard.active(),"one-shot brace identity")
	n.combat._attack_cooldown=0.0
	resources.reset()
	n.player.position=Vector2(510,270)
	n.player.facing=Vector2.RIGHT
	n._dodge_pending=true
	await step(n,1)
	expect(n.dodge.active() and n.dodge.state.version==Dodge.WEIGHT_VERSION and n.dodge.state.load==2 and resources.state.stamina==77.0,"weighted roll accepts same tick and pays 23")
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT,true,true)==1,"roll grants no immunity")
	n=await roundtrip(n,"p6d-weighted-dodge")
	expect(n.dodge.state.load==2 and n.dodge.active(),"weighted roll restored")
	var corrupt: Dictionary=n.dodge.state.duplicate()
	corrupt.load=3
	expect(not Dodge.validate(corrupt),"bad roll load fails closed")
	await step(n,11)
	expect(not n.dodge.active() and absf(float(n.dodge.state.cooldown)-0.13)<0.000001,"weighted recovery 0.13 after physical roll")
	n._dodge_pending=true
	await step(n,1)
	expect(not n.dodge.active(),"cannot reroll before recovery")
	await step(n,8)
	n.combat.resources.state.stamina=0.0
	var point: Vector2=n.player.position
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	await step(n,5)
	Input.action_release(&"run")
	Input.action_release(&"move_right")
	expect(n.player.position.x>point.x and not n.player.running,"no stamina still walks")
	var p:=Pool.new()
	expect(p.spend_mana(20.0) and p.state.mana==80.0,"mana pool preserved")
	p.advance(Pool.MANA_DELAY)
	expect(p.state.mana==80.0,"mana delay unchanged")
	p.advance(1.0)
	expect(p.state.mana==86.0,"mana recovery unchanged")
	p.advance(100.0)
	expect(p.state.mana==100.0 and p.state.mana_delay==0.0,"mana cap")
	n.free()
	await process_frame
	print("CARLOS_P6D_DEFENSE "+JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
