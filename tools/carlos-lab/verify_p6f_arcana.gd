extends "res://verify_cave_guardian.gd"
const Enh=preload("res://weapon_enhancements.gd")
const Spells=preload("res://spell_cast.gd")
const Resources=preload("res://combat_resources.gd")
const DT:=1.0/60.0

func hotkey(n: Node,code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	n._unhandled_input(key)

func model() -> void:
	var f:=Enh.new()
	expect(f.slots==1 and not f.configure(1,[&"ember",&"stride"],false),"one default slot")
	expect(not f.configure(2,[&"ember",&"ember"],false),"duplicates rejected")
	expect(not f.configure(3,[&"ember",&"stride",&"power"],true),"configuration locked during combat")
	expect(f.configure(3,[&"ember",&"stride",&"power"],false),"test slot grant")
	expect(f.activate(0)==&"ember" and f.activate(1)==&"stride" and f.activate(2)==&"power","three concurrent definitions")
	expect(not f.configure(3,[&"stride",&"power"],false),"can't sidestep slots by unequipping a live effect")
	expect(f.activate(0)==&"" and f.timers[&"ember"].recovery==0.0,"no stacking; cooldown waits")
	f.advance(6.0)
	expect(f.active(&"ember") and f.active(&"stride") and not f.active(&"power") and f.timers[&"power"].recovery==12.0,"independent expiry")
	f.advance(1.0)
	expect(not f.active(&"ember") and f.active(&"stride") and f.timers[&"ember"].recovery==10.0,"cooldown begins after expiry")
	var state:=f.capture()
	var g:=Enh.new()
	expect(Enh.valid(state),"validate active and recovery clocks")
	g.restore(state)
	expect(g.capture()==state and g.activate(0)==&"","restore preserves eligibility")
	g.advance(11.0)
	expect(g.activate(0)==&"ember" and g.activate(2)==&"power","reusable, not consumable")
	var pool:=Resources.new()
	var c:=Spells.new()
	expect(c.start(&"spark",Vector2.RIGHT,pool) and pool.state.mana==76.0,"prepared cast funds once")
	expect(c.advance(0.18).is_empty() and c.interrupt(),"interrupt before execution")
	expect(c.advance(1.0).is_empty() and pool.state.mana==76.0,"no later effect/refund")
	expect(c.start(&"mend",Vector2.RIGHT,pool) and c.advance(0.45).id==&"mend" and c.advance(0.11).is_empty(),"same phase contract once")

func run() -> void:
	model()
	var n:=game()
	expect(not n.combat.arcana_enabled and not n.combat.begin_spell(&"spark",Vector2.RIGHT),"opt-in lab only")
	var f8:=InputEventKey.new()
	f8.physical_keycode=KEY_F8
	f8.pressed=true
	n._input(f8)
	expect(n.developer_panel.is_open(),"actual F8 opens")
	n._developer_action(&"arcana_kit")
	expect(n.combat.arcana_enabled and n.combat.enhancements.slots==1 and n.combat.momentum.enabled,"F8 grants one slot without stopping momentum")
	n._developer_action(&"arcana_slots")
	expect(n.combat.enhancements.slots==3,"additional lab slots")
	n._input(f8)
	hotkey(n,KEY_7)
	hotkey(n,KEY_8)
	await step(n,1)
	hotkey(n,KEY_8)
	hotkey(n,KEY_9)
	await step(n,1)
	expect(n.combat.enhancements.active(&"ember") and n.combat.enhancements.active(&"power") and n.combat.enhancements.active(&"stride"),"actual shortcut activation")
	n.player.hp=n.player.max_hp-3
	hotkey(n,KEY_X)
	await step(n,1)
	expect(n.combat.casting.preparing() and n.combat.resources.state.mana==72.0 and n.combat.momentum.points==0,"input immediately prepares with mana only")
	expect(not n.combat.begin_special(Vector2.RIGHT) and not n.combat.equip(&"bow"),"cast excludes concurrent actions")
	n=await roundtrip(n,"p6f-active")
	expect(n.combat.casting.preparing() and n.combat.enhancements.active(&"ember"),"cast and all enhancement clocks preserved")
	await step(n,30)
	expect(n.player.hp==n.player.max_hp-1,"heal at contact exactly once")
	await step(n,40)
	n.combat.resources.reset()
	expect(n.combat.begin_spell(&"spark",Vector2.RIGHT),"start offensive spell")
	var hp0: int=n.player.hp
	n.combat.receive_player_hit(1,Vector2.LEFT,true,true)
	expect(n.player.hp==hp0-1 and not n.combat.casting.busy() and n.combat.resources.state.mana==76.0,"received hit cancels live windup without refund")
	expect(n.stream.ensure_region(&"forest"),"native forest")
	await physics_frame
	var enemy: Dictionary={}
	for t in n.combat.all_threats():
		if t.id==&"bear_ruins": enemy=t
	expect(not enemy.is_empty() and is_instance_valid(enemy.actor),"authored target")
	n.player.position=enemy.actor.position-Vector2(90,0)
	n._update_context()
	enemy.cooldown=4.0
	var hp: int=enemy.hp
	var wall:=StaticBody2D.new()
	wall.collision_layer=1
	wall.position=n.player.position+Vector2(42,0)
	var shape:=RectangleShape2D.new()
	shape.size=Vector2(5,80)
	var collider:=CollisionShape2D.new()
	collider.shape=shape
	wall.add_child(collider)
	n.add_child(wall)
	await physics_frame
	expect(n.combat.begin_spell(&"spark",Vector2.RIGHT),"cast toward barrier")
	await step(n,40)
	expect(enemy.hp==hp and n.combat.burning.is_empty(),"terrain blocks spell and status")
	wall.free()
	await physics_frame
	n.player.position=enemy.actor.position-Vector2(175,0)
	expect(n.combat.begin_spell(&"spark",Vector2.RIGHT),"cast outside range")
	await step(n,40)
	expect(enemy.hp==hp,"range bounded")
	n.player.position=enemy.actor.position-Vector2(90,0)
	n.combat.resources.reset()
	expect(n.combat.begin_spell(&"spark",Vector2.RIGHT),"clear spell")
	await step(n,24)
	expect(enemy.hp==hp-3 and n.combat.burning.has(enemy.id) and n.combat.momentum.points==0,"compound fire hit and independent burn, zero momentum")
	n=await roundtrip(n,"p6f-burning")
	var restored: Dictionary={}
	for t in n.combat.all_threats():
		if t.id==&"bear_ruins": restored=t
	await step(n,120)
	expect(restored.hp==hp-5 and not n.combat.burning.has(restored.id) and n.combat.momentum.points==0,"two periodic ticks survive save and never charge")
	expect(Combat.Damage.total({&"cut":2,&"fire":2},&"neutral",Combat.Damage.RESISTANCE[&"guardian"])==4,"base mixed packet rounds once under resistance")
	expect(Combat.Damage.total({&"cut":2,&"fire":4},&"neutral",Combat.Damage.RESISTANCE[&"guardian"])==5,"resistance affects fire component only")
	restored.cooldown=4.0
	n.player.position=restored.actor.position-Vector2(27,0)
	var hp_before: int=restored.hp
	n.combat.attack(Vector2.RIGHT)
	await step(n,22)
	expect(restored.hp==hp_before-4 and n.combat.burning.has(restored.id),"enhanced actual sword contact adds physical and fire components")
	expect(n.combat.momentum.points==15,"direct normal contact charges once, despite two components")
	var stamina: float=n.combat.resources.state.stamina
	n.player.position=Vector2(540,270)
	Input.action_press(&"move_right")
	Input.action_press(&"run")
	await step(n,10)
	Input.action_release(&"run")
	Input.action_release(&"move_right")
	expect(absf(stamina-n.combat.resources.state.stamina-8.0*0.65*10.0*DT)<0.01,"stride enhancement lowers actual sprint cost")
	n.free()
	await process_frame
	print("CARLOS_P6F_ARCANA "+JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
