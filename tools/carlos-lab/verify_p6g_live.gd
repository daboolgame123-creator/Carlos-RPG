extends "res://verify_cave_guardian.gd"
const Momentum=preload("res://combat_momentum.gd")
const Pool=preload("res://combat_resources.gd")
const Audio=preload("res://combat_audio.gd")
const DT:=1.0/60.0
const FAMILIES: Array[StringName]=[&"sword",&"axe",&"spear",&"bow",&"dagger"]
var metrics:Array[Dictionary]=[]

func find(n: Node,id: StringName) -> Dictionary:
	for t in n.combat.all_threats():
		if t.id==id: return t
	return {}

func f8(n: Node) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_F8
	event.pressed=true
	n._input(event)

func charge_case(family: StringName) -> void:
	var n:=game()
	expect(n.momentum_default and n.combat.momentum.enabled and n.combat.momentum.points==0,"real default "+str(family))
	f8(n)
	n._developer_action(&"grant_weapons")
	n._developer_action(&"grant_horse")
	n._developer_action(&"arcana_kit")
	f8(n)
	expect(n.combat.momentum.enabled and not n.combat.momentum_training() and n.mount.state.owner==&"player","equipment and horse grants don't alter default "+str(family))
	expect(n.combat.equip(family),"finite equipped "+str(family))
	expect(n.stream.ensure_region(&"forest"),"authored forest loaded")
	await physics_frame
	var t:=find(n,&"bear_ruins")
	if t.is_empty() or not is_instance_valid(t.actor):
		expect(false,"authored target missing")
		n.free()
		await process_frame
		return
	var actor: Node=t.actor
	# Measure repeated natural contacts without a corpse ending the sample.
	# Only the target's durability and wait are synthetic; no player cheat,
	# guaranteed contact, added momentum or manual resource/motion changes.
	t.hp=512
	actor.max_hp=512
	actor.hp=512
	t.cooldown=30.0
	var heading:=Vector2.ZERO
	for offset in [Vector2(-24,0),Vector2(24,0),Vector2(0,-24),Vector2(0,24)]:
		var point: Vector2=actor.position+offset
		if n.mount.clear_at(point,7.0) and not n.combat._blocked(point,actor.position):
			n.player.position=point
			heading=-offset.normalized()
			break
	expect(not heading.is_zero_approx(),"valid approach")
	await physics_frame
	var count: Array[int]=[0]
	actor.damaged.connect(func(amount: int) -> void:
		if amount>0: count[0]+=1)
	var ready_at:=-1
	var min_energy:=100.0
	for i in range(720):
		if i%6==0 and not n.combat.momentum.ready(): n.combat.attack(heading)
		await step(n,1)
		min_energy=minf(min_energy,n.combat.resources.state.stamina)
		expect(n.combat.momentum.points==mini(100,count[0]*int(Momentum.WEIGHTS[family])),"actual contact ledger "+str(family))
		if n.combat.momentum.ready() and ready_at<0: ready_at=i+1
		if ready_at>=0 and n.combat.can_switch_weapon() and n.combat._attack_cooldown<=0.0 and n.combat._shots.is_empty(): break
	expect(ready_at>0,"natural full charge "+str(family))
	if ready_at<0:
		n.free()
		await process_frame
		return
	var ordinary_contacts: int=count[0]
	var ordinary_damage: int=512-actor.hp
	var before: int=actor.hp
	expect(n.combat.begin_special(heading) and n.combat.momentum.points==100,"earned Q reserve "+str(family))
	await step(n,90)
	expect(n.combat.momentum.points==0 and actor.hp<before,"live Q hit consumes and never self-charges "+str(family))
	var profile: Dictionary=n.combat.weapon_profile(family)
	metrics.append({"case":"charge","family":str(family),"normal_contacts":ordinary_contacts,"seconds":ready_at*DT,"ordinary_damage":ordinary_damage,"focused_damage":before-actor.hp,"min_stamina":min_energy,"normal_reach":profile.range})
	n.free()
	await process_frame

func encounter() -> void:
	var n:=game()
	var unlocked: Array[StringName]=[&"ember",&"power",&"stride"]
	expect(n.combat.setup_arcana(3,unlocked,false),"hybrid setup outside combat")
	n.lifecycle.advance(n.clock.hours,n.player.position)
	expect(n.stream.ensure_region(&"forest"),"native group region")
	await physics_frame
	var wolf:=find(n,&"forest_south_wolf")
	var goblin:=find(n,&"forest_south_goblin")
	if wolf.is_empty() or goblin.is_empty() or not is_instance_valid(wolf.actor) or not is_instance_valid(goblin.actor):
		expect(false,"native group actors loaded")
		n.free()
		await process_frame
		return
	var attack_direction:=Vector2.ZERO
	for offset in [Vector2(-30,0),Vector2(30,0),Vector2(0,-30),Vector2(0,30)]:
		var point: Vector2=wolf.actor.position+offset
		if n.mount.clear_at(point,7.0) and not n.combat._blocked(point,wolf.actor.position):
			n.player.position=point
			attack_direction=-offset.normalized()
			break
	expect(not attack_direction.is_zero_approx(),"visible group line")
	n._update_context()
	wolf.cooldown=2.0
	goblin.cooldown=2.0
	expect(n.combat.activate_enhancement(0) and n.combat.activate_enhancement(1),"two simultaneous boosts in native scene")
	expect(n.combat.begin_spell(&"spark",attack_direction),"native group cast")
	await step(n,23)
	expect(wolf.hp<6 and n.combat.burning.has(wolf.id) and n.combat.momentum.points==0,"spell hit and unaffected gauge")
	n=await roundtrip(n,"p6g-native-group")
	wolf=find(n,&"forest_south_wolf")
	await step(n,20)
	expect(n.combat.begin_guard(Vector2.RIGHT),"normal sword defense after spell recovery")
	n.combat.resources.state.stamina=0.0
	n.combat.resources.state.mana=0.0
	expect(not n.combat.begin_spell(&"spark",Vector2.RIGHT),"unfunded spell cannot commit")
	n.combat.guard.reset()
	var p: Vector2=n.player.position
	Input.action_press(&"move_left" if attack_direction.x!=0.0 else &"move_right")
	Input.action_press(&"run")
	await step(n,7)
	Input.action_release(&"run")
	Input.action_release(&"move_left" if attack_direction.x!=0.0 else &"move_right")
	expect(n.player.position.distance_to(p)>0.5 and not n.player.running,"empty pools and no forced immobility")
	var approaching: Dictionary={}
	for i in range(125):
		var next_wolf:=find(n,&"forest_south_wolf")
		var next_goblin:=find(n,&"forest_south_goblin")
		for native in [next_wolf,next_goblin]:
			if native.engaged or native.windup>0.0: approaching[native.id]=true
		if approaching.size()==2: break
		await step(n,1)
	expect(approaching.size()==2,"both native enemies participate in the encounter")
	expect(n.world_audit().valid,"native encounter preserves ledger")
	metrics.append({"case":"forest_group","enemy_ids":["forest_south_wolf","forest_south_goblin"],"after_spell_wolf_hp":wolf.hp,"walked_empty":true,"native_participants":approaching.size()})
	n.free()
	await process_frame

func boss() -> void:
	var n:=game()
	var unlocked: Array[StringName]=[&"ember"]
	expect(n.combat.setup_arcana(1,unlocked,false),"hybrid boss loadout")
	expect(n.stream.ensure_region(&"hollow"),"native exterior")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact()
	await step(n,120)
	var t:=guardian(n)
	if t.is_empty() or not is_instance_valid(t.actor):
		expect(false,"native guardian")
		n.free()
		await process_frame
		return
	n.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	n._update_context()
	await step(n,1)
	expect(t.windup>0.0 and t.actor.guardian_pose().action==&"prepare" and not t.actor.uses_ground_warning(),"native bodily warning")
	var warned: int=n.player.hp
	n.player.position=Cave.GUARDIAN_HOME+Vector2(105,0)
	await step(n,45)
	expect(n.player.hp==warned and t.cooldown>0.0,"step out of actual sweep and observe recovery")
	n.player.position=Cave.GUARDIAN_HOME+Vector2(36,0)
	var before: int=t.hp
	expect(not n.combat._blocked(n.player.position,t.actor.position),"clear ray into boss body")
	expect(n.combat.begin_spell(&"spark",Vector2.LEFT),"cast in the recovery opening")
	await step(n,24)
	expect(t.hp<before and n.combat.momentum.points==0,"typed fire spell on existing boss")
	# Reuse the authored phase-two charge cue at the threshold in a
	# separate controlled pose; no claim of a full boss playthrough.
	var after_spell: int=t.hp
	var recovery: float=t.cooldown
	t.hp=12
	t.actor.hp=12
	t.step_clock=0.0
	t.cooldown=0.0
	t.windup=0.0
	t.lunge=0.0
	await step(n,1)
	expect(t.step_clock==Guardian.CHARGE and n.combat.hit_audio.last_kind==Audio.GUARDIAN_WINDUP,"phase-two audio and body cue dispatch")
	metrics.append({"case":"guardian","hp_before":before,"hp_after":after_spell,"no_sweep_damage":n.player.hp==warned,"recovery":recovery})
	n.free()
	await process_frame

func run() -> void:
	for family in FAMILIES: await charge_case(family)
	await encounter()
	await boss()
	expect(metrics.size()==7,"five real charge samples, group, boss")
	print("CARLOS_P6G_LIVE "+JSON.stringify({"checks":checks,"errors":errors,"metrics":metrics}))
	quit(0 if errors.is_empty() else 1)
