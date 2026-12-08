extends "res://verify_integrated_spacing.gd"
const Momentum=preload("res://combat_momentum.gd")
const Resources=preload("res://combat_resources.gd")
const Projectile=preload("res://projectile.gd")
const Meter=preload("res://momentum_meter.gd")
const MeterPose=preload("res://combat_pose.gd")
var charge_results: Array[Dictionary]=[]

func model_check() -> void:
	var m:=Momentum.new()
	expect(not m.enabled and not m.ready() and m.capture().is_empty(),"legacy defaults to timer")
	m.award(&"sword")
	expect(m.points==0,"disabled meter cannot charge")
	m.set_enabled(true)
	for family in FAMILIES:
		var old:=m.points
		m.award(family)
		expect(m.points==mini(100,old+int(Momentum.WEIGHTS[family])),"weighted model "+str(family))
	m.award(&"axe")
	expect(m.ready() and m.points==100 and m.capture()=={"version":1,"points":100},"meter bounded")
	expect(m.consume() and m.points==0 and not m.consume(),"spend once")
	for invalid in [{"version":1,"points":-1},{"version":1,"points":101},{"version":1,"points":15.5},{"version":2,"points":15},{"version":1,"points":0,"extra":true},{}]:
		expect(not Momentum.valid(invalid),"strict save model")
	m.restore({"version":1,"points":36})
	expect(m.enabled and m.points==36,"restore exact charge")
	m.set_enabled(false)
	expect(m.points==0 and m.capture().is_empty(),"switch clears charge and legacy shape")

func idle_tick(c: Node,p: Actor,frames: int) -> void:
	for i in frames:
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		await physics_frame

func family_probe(family: StringName) -> void:
	var x:=fixture(family,&"bear",22.0)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	# Durable target and long ordinary recovery are fixture-only. No
	# resource, no-death, disabled-AI or attack-cooldown cheats.
	t.hp=1000; enemy.max_hp=1000; enemy.hp=1000; t.cooldown=1000.0
	await physics_frame; await physics_frame
	expect(c.set_momentum_mode(true) and c.momentum.points==0,"opt in at rest "+str(family))
	var pool: float=c.resources.state.stamina
	expect(not c.begin_special(Vector2.LEFT) and c.last_error==&"momentum_low" and c.resources.state.stamina==pool,"empty gauge rejects without cost "+str(family))
	await idle_tick(c,p,185)
	expect(c.momentum.points==0 and not c.begin_special(Vector2.LEFT),"time alone never charges "+str(family))
	# A genuine ordinary miss; no gauge award from clicking or windup.
	c.attack(Vector2.RIGHT)
	await idle_tick(c,p,75)
	expect(c.momentum.points==0 and enemy.hp==1000,"ordinary miss no charge "+str(family))
	var observed: Array[int]=[0]
	enemy.damaged.connect(func(amount: int) -> void:
		if amount>0: observed[0]+=1)
	var first_ready:=-1
	for i in range(720):
		if i%6==0 and not c.momentum.ready(): c.attack(Vector2.LEFT)
		await idle_tick(c,p,1)
		expect(c.momentum.points==mini(100,observed[0]*int(Momentum.WEIGHTS[family])),"confirmed hit accounting "+str(family)+":"+str(i))
		if c.momentum.ready() and first_ready<0: first_ready=i
		if c.momentum.ready() and c.can_switch_weapon() and c._attack_cooldown<=0.0 and c._shots.is_empty(): break
	expect(first_ready>=0 and c.momentum.ready() and observed[0]>=ceili(100.0/float(Momentum.WEIGHTS[family])),"natural full charge "+str(family))
	if not c.momentum.ready():
		x.scene.free(); await process_frame; return
	# Inject only the old residual timer and resource levels to prove the
	# real Q gate; all attack contacts and meter spending remain native.
	c.special.state.cooldown=1.25
	c.resources.state.stamina=0.0
	expect(not c.begin_special(Vector2.LEFT) and c.momentum.points==100 and c.special.state.cooldown==1.25,"unaffordable Q preserves charge and timer "+str(family))
	c.resources.state.stamina=100.0
	expect(not c.begin_special(Vector2.ZERO) and c.momentum.points==100 and c.special.state.cooldown==1.25,"invalid aim preserves charge "+str(family))
	var hp: int=enemy.hp
	var ordinary_contacts: int=observed[0]
	expect(c.begin_special(Vector2.LEFT) and c.momentum.points==0 and c.special.state.cooldown==3.0,"Q replaces residual timer, spends charge once "+str(family))
	expect(is_equal_approx(float(c.resources.state.stamina),100.0-Resources.focused_attack_cost(family)),"existing Q stamina cost "+str(family))
	expect(not c.begin_special(Vector2.LEFT) and not c.set_momentum_mode(false),"no second Q or switching mode during commitment "+str(family))
	await idle_tick(c,p,185)
	expect(enemy.hp<hp and c.momentum.points==0,"real special contacts and periodic damage cannot self-charge "+str(family))
	expect(c.special.state.cooldown==0.0 and not c.begin_special(Vector2.LEFT),"timer expiration cannot unlock empty meter "+str(family))
	charge_results.append({"weapon":family,"normal_contacts":ordinary_contacts,"first_ready_seconds":first_ready*DT,"focused_damage":hp-enemy.hp})
	x.scene.free(); await process_frame

func cleave_and_switch() -> void:
	for family in [&"sword",&"axe"]:
		var x:=fixture(family,&"bear",25.0)
		var c: Node=x.combat
		var p: Actor=x.player
		var a: Dictionary=x.enemy
		var b: Dictionary=c._threat(&"second_probe",&"forest",&"bear",HOME+Vector2(0,12))
		c.threats.append(b)
		c.set_region_active(&"forest",true)
		a.cooldown=10.0; b.cooldown=10.0
		await physics_frame; await physics_frame
		expect(c.set_momentum_mode(true),"cleave opt in")
		c.attack(Vector2.LEFT)
		await idle_tick(c,p,60)
		expect(a.hp<10 and b.hp<10 and c.momentum.points==int(Momentum.WEIGHTS[family]),"cleave awards once across two targets "+str(family))
		var before: int=c.momentum.points
		expect(c.equip(&"dagger") and c.momentum.points==before and c.equip(family) and c.momentum.points==before,"shared meter not refilled by equipment")
		c.clear_boundary_attacks()
		await idle_tick(c,p,120)
		expect(c.momentum.points==before,"boundary and waiting retain earned charge")
		expect(c.set_momentum_mode(false) and c.momentum.points==0 and c.begin_special(Vector2.LEFT),"return to original timer mode")
		x.scene.free(); await process_frame

func exclusion_probe(mode: String) -> void:
	var x:=fixture(&"bow",&"bear",125.0)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	t.cooldown=10.0
	expect(c.set_momentum_mode(true),"exclusion fixture "+mode)
	if mode=="claimed": c.road_claims[t.id]=1
	if mode=="training": c.test_enemy_survive=true
	if mode=="wall":
		var wall:=StaticBody2D.new()
		wall.collision_layer=1; wall.collision_mask=0
		wall.position=HOME+Vector2(60,-6)
		var collision:=CollisionShape2D.new()
		var shape:=RectangleShape2D.new()
		shape.size=Vector2(6,64)
		collision.shape=shape; wall.add_child(collision); x.scene.add_child(wall)
	await physics_frame; await physics_frame
	c.attack(Vector2.LEFT)
	await idle_tick(c,p,90)
	expect(c.momentum.points==0,"no charge for "+mode)
	expect(t.hp==8 if mode in ["claimed","training"] else t.hp==10,"actual contact distinguished from obstruction "+mode)
	x.scene.free(); await process_frame

func full_step(n: Node,frames: int) -> void:
	for i in frames:
		n._physics_process(DT)
		await physics_frame

func restore_disk(n: Node,label: String) -> Node:
	var saved: Dictionary=n._snapshot.capture(n)
	var valid: Dictionary=n._snapshot.validate(saved)
	expect(valid.ok,label+" snapshot validation "+str(valid.get("error","")))
	if not valid.ok: return n
	var store=Store.new(n._snapshot.validate,"user://saves/tests/momentum-"+label)
	var written: Dictionary=store.write(saved)
	var readback: Dictionary=store.read()
	expect(written.ok and readback.ok and readback.state==saved,label+" disk parity")
	if not readback.ok: return n
	n.free(); await process_frame
	var restored:=disk_game(readback.state)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==saved,label+" exact resumed state")
	return restored

func view_probe() -> void:
	var n:=disk_game()
	expect(not n._momentum_view.visible and n.hud._special_card.visible,"default timer HUD only")
	expect(n._momentum_view.get_parent()==n.player and n._momentum_view.material.light_mode==CanvasItemMaterial.LIGHT_MODE_UNSHADED,"meter follows actor, unshaded")
	expect(n.combat.set_momentum_mode(true),"view fixture opt in")
	n._update_context(false)
	expect(n._momentum_view.visible and not n.hud._special_card.visible and n._momentum_view.fill_width()==0,"empty overhead meter only")
	for points in [8,35,53,99,100]:
		n.combat.momentum.points=points
		var before: Dictionary=n._snapshot.capture(n)
		n._sync_momentum_meter()
		n._sync_momentum_meter()
		expect(n._momentum_view.displayed_points==points and n._momentum_view.fill_width()==floori(float(points)*18.0/100.0),"pixel fill "+str(points))
		expect(n._momentum_view.fill_color()==(Meter.READY if points==100 else Meter.CHARGE),"ready color "+str(points))
		expect(n._snapshot.capture(n)==before,"presentation leaves snapshot unchanged")
	var idle:=Meter.anchor_for(MeterPose.sample(MeterPose.IDLE,Vector2.RIGHT,0.0),false)
	var jump:=Meter.anchor_for(MeterPose.hammer(&"hammer_leap",Vector2.RIGHT,0.5),false)
	expect(idle==Vector2(0,-38) and jump.y<idle.y-8.0,"stable idle anchor and lifted hammer leap")
	for heading: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		for i in range(11):
			var pose:=MeterPose.sample(MeterPose.ROLL,heading,float(i)/10.0)
			var at:=Meter.anchor_for(pose,false)
			expect(at.is_finite() and at.x==0.0 and at.y<=-38.0,"upright roll anchor")
	n._open_session_menu()
	await full_step(n,1)
	expect(not n._momentum_view.visible and n.combat.momentum.points==100,"pause hides without losing charge")
	n._resume_session()
	await full_step(n,1)
	expect(n._momentum_view.visible and n._momentum_view.displayed_points==100,"resume restores overhead meter")
	# Presentation-only horse gate fixture; no simulation or save while
	# temporarily changing the flag.
	n.mount.state.mounted=true
	n._sync_momentum_meter()
	expect(not n._momentum_view.visible and n.combat.momentum.points==100,"mounted meter hidden")
	n.mount.state.mounted=false
	n._sync_momentum_meter()
	expect(n._momentum_view.visible,"dismounted meter visible")
	expect(n.combat.set_momentum_mode(false),"return timer from rest")
	n._update_context(false)
	expect(not n._momentum_view.visible and n.hud._special_card.visible and n.hud._special_bar.value==1.0,"original timer restored")
	n.free(); await process_frame

func live_save(rate: int) -> void:
	var n:=disk_game()
	n._pad_focus=true
	var legacy: Dictionary=n._snapshot.capture(n)
	expect(not legacy.extensions.has(&"momentum") and n._snapshot.validate(legacy).ok,"legacy snapshot remains unchanged")
	n._open_developer_panel()
	n.developer_panel._momentum_button.pressed.emit()
	expect(n.combat.momentum.enabled and n.combat.momentum.points==0 and n.developer_panel._momentum_button.text.contains("زخم"),"actual F8 panel action opt in")
	n.developer_panel.close()
	n.armory.grant_test_weapons()
	expect(n.combat.equip(&"bow"),"owned bow")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await full_step(n,2)
	n.clock.rate=rate
	var t: Dictionary=n.combat.threats[4]
	n.player.position=t.actor.position+Vector2(0,64)
	n.player.facing=Vector2.UP
	n._activate_player_camera()
	await full_step(n,2)
	expect(n._momentum_view.visible and not n.hud._special_card.visible,"cave overhead meter only x"+str(rate))
	# Known partial-meter fixture; actual arrow launches and lands once.
	n.combat.momentum.award(&"sword")
	n.combat.momentum.award(&"spear")
	var hp: int=t.hp
	n.combat.attack(Vector2.UP)
	expect(not n.combat.set_momentum_mode(false),"cannot switch while drawing")
	for i in range(24):
		await full_step(n,1)
		if not n.combat._shots.is_empty(): break
	expect(n.combat._shots.size()==1 and n.combat.momentum.points==35 and t.hp==hp,"ordinary shot earns only on impact")
	expect(not n.combat.set_momentum_mode(false),"cannot switch with arrow in flight")
	if rate==1:
		var saved: Dictionary=n._snapshot.capture(n)
		var bad: Dictionary=saved.duplicate(true)
		bad.extensions[&"momentum"].points=101
		expect(not n._snapshot.validate(bad).ok,"real validator rejects forged overfill")
		n=await restore_disk(n,"arrow-flight")
		t=n.combat.threats[4]
		expect(n.combat.momentum.enabled and n.combat.momentum.points==35,"partial meter preserved in flight")
		expect(n._momentum_view.visible and n._momentum_view.displayed_points==35 and not n.hud._special_card.visible,"overhead rebuilt from saved charge")
	for i in range(36):
		await full_step(n,1)
		if n.combat._shots.is_empty(): break
	expect(t.hp<hp and n.combat.momentum.points==53,"one ordinary arrow award across save x"+str(rate))
	expect(n._momentum_view.visible and n._momentum_view.displayed_points==53,"actual arrow contact updates overhead x"+str(rate))
	await full_step(n,35)
	expect(n.combat.momentum.points==53,"no duplicate award or passive charge x"+str(rate))
	# Compare actual RT input against Q. Gauge is set full only for this
	# UI/input test; natural charge for every family was verified above.
	n.combat.momentum.points=100
	n._pad_focus=true
	var trigger:=InputEventJoypadMotion.new()
	trigger.axis=JOY_AXIS_TRIGGER_RIGHT; trigger.axis_value=0.9; trigger.device=0
	n._input(trigger)
	await full_step(n,1)
	expect(n.combat.special.active() and n.combat.momentum.points==0 and n.hud.controller_mode and n._momentum_view.visible and n._momentum_view.fill_width()==0 and not n.hud._special_card.visible,"RT consumes overhead meter and displays zero x"+str(rate))
	if rate==1:
		n=await restore_disk(n,"active-focused-bow")
		expect(n.combat.special.active() and n.combat.momentum.enabled and n.combat.momentum.points==0,"committed Q save cannot refund charge")
	await full_step(n,70)
	expect(n.combat.momentum.points==0,"focused arrow no meter gain after restore x"+str(rate))
	n.combat.momentum.points=42
	n._return_to_village()
	expect(n.combat.momentum.enabled and n.combat.momentum.points==0,"defeat loses charge but retains mode")
	expect(n._momentum_view.visible and n._momentum_view.displayed_points==0,"defeat refreshes overhead meter")
	n._open_developer_panel()
	n._developer_option(&"stamina")
	expect(not n.combat.momentum.enabled and n.combat.momentum.points==0,"training automatically returns to timer")
	n.developer_panel._momentum_button.pressed.emit()
	expect(not n.combat.momentum.enabled,"cannot opt in with training enabled")
	n._developer_action(&"reset")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok and not n._snapshot.capture(n).extensions.has(&"momentum"),"world ledger and legacy mode restored")
	n.free(); await process_frame

func run() -> void:
	model_check()
	await view_probe()
	for family in FAMILIES: await family_probe(family)
	await cleave_and_switch()
	for mode in ["claimed","training","wall"]: await exclusion_probe(mode)
	for rate in [1,2,4]: await live_save(rate)
	var proof: Dictionary={"checks":checks,"errors":errors,"charge_results":charge_results,"method":"real ordinary hits, finite stamina, all five special abilities, capped cleaves, misses/walls/claimed/training exclusions, legacy and active saves, real F8 menu/RT event, overhead pixel fill, pose anchoring, pause/mount visibility, timer HUD parity, x1/x2/x4"}
	print("CARLOS_COMBAT_MOMENTUM ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("momentum.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
