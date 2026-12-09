extends SceneTree
## Isolated physical combat probes, not production AI or a playable save.
## Equal starting positions for paired policies; actual movement, hits,
## stamina and enemy pursuit. A counterfactual gauge is measured only.
const Actor=preload("res://actor.gd")
const Combat=preload("res://combat.gd")
const Weapons=preload("res://weapons.gd")
const Special=preload("res://player_special.gd")
const Pursuit=preload("res://heavy_pursuit.gd")
const Scene=preload("res://game.tscn")
const Store=preload("res://save_store.gd")
const Adapter=preload("res://guild_combat_adapter.gd")
const Cave=preload("res://cave_interior.gd")
const DT:=1.0/60.0
const WALK:=108.0
const HOME:=Vector2(2400,300)
const LIMIT:=360
const FAMILIES: Array[StringName]=[&"sword",&"axe",&"spear",&"bow",&"dagger"]
const ENEMIES: Array[StringName]=[&"wolf",&"slime",&"bear",&"armored",&"goblin"]
# Candidate only. Balance by normal-action cadence, NOT raw damage or
# number of enemies hit. Faster weapon gets fewer points per contact.
const WEIGHTS: Dictionary={&"sword":15,&"axe":28,&"spear":20,&"bow":18,&"dagger":8}
var checks:=0
var errors: Array[String]=[]
var samples: Array[Dictionary]=[]
var cadence: Array[Dictionary]=[]
var ranged: Array[Dictionary]=[]
var full_range_encounters: Array[Dictionary]=[]
var mixed_bow_encounters: Array[Dictionary]=[]

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func fixture(family: StringName,kind: StringName,distance: float,home:=HOME,region: StringName=&"forest") -> Dictionary:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER
	p.position=home+Vector2(distance,0)
	p.hp=8; p.max_hp=8
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p
	c.actors=actors
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	c.threats.clear()
	var t:=c._threat(&"spacing_probe",region,kind,home)
	c.threats.append(t)
	c.armory.grant_test_weapons()
	scene.add_child(c)
	expect(c.equip(family),"fixture owned weapon "+str(family))
	c.set_region_active(region,true)
	return {"scene":scene,"combat":c,"player":p,"enemy":t}

func movement_factor(c: Node) -> float:
	var factor:=1.0
	if c.sword_combo.active(): factor*=c.sword_movement_factor()
	if c._pending_weapon==&"bow": factor*=0.65
	factor*=c.axe_movement_factor()
	factor*=c.spear_movement_factor()
	factor*=c.dagger_movement_factor()
	return factor

# Same inputs every six ticks; actual engine decides which attacks commit.
# Retreat maintains spacing rather than mindlessly walking outside reach.
# Restrict it to the original territory so this tests combat, not escape.
func encounter(family: StringName,kind: StringName,kite: bool) -> Dictionary:
	var base: Dictionary=Weapons.DATA[family]
	if family==&"dagger": base=Combat.Dagger.normal_profile(base)
	var profile: Dictionary=Combat.SPECIES[kind]
	var initial:=minf(float(base.range)*0.80,75.0)
	var desired:=minf(float(base.range)*0.88,100.0)
	var x:=fixture(family,kind,initial)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	var tally: Dictionary={"actions":0,"contacts":0,"damage":0,"gauge":0,"first_ready_tick":-1}
	var frame_ref: Array[int]=[0]
	c.player_attacked.connect(func() -> void: tally.actions+=1)
	enemy.damaged.connect(func(amount: int) -> void:
		if amount<=0: return
		tally.contacts+=1
		tally.damage+=amount
		tally.gauge=mini(100,int(tally.gauge)+int(WEIGHTS[family]))
		if tally.gauge==100 and tally.first_ready_tick<0: tally.first_ready_tick=frame_ref[0])
	await physics_frame; await physics_frame
	var min_gap:=p.position.distance_to(enemy.position)
	var max_gap:=min_gap
	var min_stamina:=100.0
	var warning_starts:=0
	var moving_ticks:=0
	var was_warning:=false
	var disengaged_ticks:=0
	var frames:=0
	for i in LIMIT:
		frame_ref[0]=i
		if p.hp<=0 or enemy.hp<=0: break
		var offset: Vector2=enemy.position-p.position
		var aim:=offset.normalized()
		var distance:=offset.length()
		# Both policies use current observed position, never future AI.
		if i%6==0 and distance<=float(base.range):
			c.attack(aim)
		var direction:=Vector2.ZERO
		if kite and distance<desired and p.position.distance_to(HOME)<float(profile.leash)-16.0:
			direction=-aim
			moving_ticks+=1
		p.drive(direction,WALK*movement_factor(c),DT)
		var locked: Vector2=c.committed_heading()
		p.face_aim(locked if not locked.is_zero_approx() else aim)
		c.tick(DT)
		frames+=1
		var warning: bool=t.windup>0.0
		if warning and not was_warning: warning_starts+=1
		was_warning=warning
		if not t.engaged: disengaged_ticks+=1
		min_gap=minf(min_gap,p.position.distance_to(enemy.position))
		max_gap=maxf(max_gap,p.position.distance_to(enemy.position))
		min_stamina=minf(min_stamina,c.resources.state.stamina)
		await physics_frame
	var result: Dictionary={"weapon":family,"enemy":kind,"policy":"retreat" if kite else "stationary","start_distance":initial,"seconds":frames*DT,"player_hp":p.hp,"enemy_hp":enemy.hp,"damage_received":8-p.hp,"damage_dealt":int(profile.hp)-enemy.hp,"actions":tally.actions,"contacts":tally.contacts,"min_gap":min_gap,"max_gap":max_gap,"moving_ticks":moving_ticks,"warning_starts":warning_starts,"disengaged_ticks":disengaged_ticks,"min_stamina":min_stamina,"candidate_gauge":tally.gauge,"candidate_ready_tick":tally.first_ready_tick}
	expect(result.damage_dealt==tally.damage and tally.contacts<=tally.actions,"actual confirmed damage/actions "+str(family)+":"+str(kind))
	expect(p.hp>=0 and enemy.hp>=0 and min_stamina>=0.0 and min_stamina<=100.0,"bounded actual encounter")
	expect(p.position.distance_to(HOME)<=float(profile.leash)+0.1,"retreat remained within encounter territory")
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.resources.test_stamina,"no combat or stamina cheats")
	x.scene.free(); await process_frame
	return result

# Long-duration single-target cadence. The dummy is deliberately stationary,
# durable and passive ONLY in this non-persisted fixture. No Q is executed:
# compare normal-hit readiness with an elapsed-time availability proxy,
# not number of specials actually usable. Full stamina constraints retained.
func cadence_probe(family: StringName) -> Dictionary:
	var x:=fixture(family,&"bear",22.0)
	var c: Node=x.combat
	var p: Actor=x.player
	var enemy: Node=x.enemy.actor
	enemy.max_hp=1000; enemy.hp=1000; x.enemy.hp=1000
	c.test_enemy_motion=true
	c.test_enemy_attacks=true
	var stats: Dictionary={"starts":0,"contacts":0,"damage":0,"raw_points":0,"weighted_points":0,"first_raw":-1,"first_weighted":-1,"weighted_windows":0,"meter":0,"last_action":0}
	var frame_ref: Array[int]=[0]
	c.player_attacked.connect(func() -> void: stats.starts+=1)
	enemy.damaged.connect(func(amount: int) -> void:
		if amount<=0: return
		stats.contacts+=1
		stats.damage+=amount
		# Close single-target fixture: each committed normal can hit once.
		# A miss has no callback, Q and bleed are never requested.
		if stats.starts<=stats.last_action: return
		stats.last_action=stats.starts
		stats.raw_points+=15
		stats.weighted_points+=int(WEIGHTS[family])
		if stats.raw_points>=100 and stats.first_raw<0: stats.first_raw=frame_ref[0]
		if stats.weighted_points>=100 and stats.first_weighted<0: stats.first_weighted=frame_ref[0]
		stats.meter=mini(100,int(stats.meter)+int(WEIGHTS[family]))
		if stats.meter>=100:
			stats.weighted_windows+=1
			stats.meter=0)
	await physics_frame; await physics_frame
	var min_stamina:=100.0
	for i in range(720):
		frame_ref[0]=i
		if i%6==0: c.attack((enemy.position-p.position).normalized())
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		min_stamina=minf(min_stamina,c.resources.state.stamina)
		await physics_frame
	expect(stats.damage==1000-enemy.hp and stats.contacts<=stats.starts,"cadence measures confirmed ordinary contacts")
	expect(stats.weighted_points==stats.contacts*int(WEIGHTS[family]),"one weighted award per real action")
	expect(not c.resources.test_stamina and c.resources.state.stamina>=0.0,"natural stamina cadence")
	var result: Dictionary={"weapon":family,"seconds":12.0,"starts":stats.starts,"contacts":stats.contacts,"damage":stats.damage,"min_stamina":min_stamina,"first_equal_hit_ready_seconds":stats.first_raw*DT if stats.first_raw>=0 else -1.0,"first_weighted_ready_seconds":stats.first_weighted*DT if stats.first_weighted>=0 else -1.0,"weighted_readiness_upper_bound":stats.weighted_windows,"timer_first_available_seconds":0.0,"timer_repeat_period_seconds":Special.COOLDOWN,"candidate_points_per_action":WEIGHTS[family]}
	x.scene.free(); await process_frame
	return result

# Repeat the exact six baseline probes, plus a deliberate far escape
# beyond the bounded response band. No teleporting the enemy.
func ranged_probe(kind: StringName,band: String) -> Dictionary:
	var profile: Dictionary=Combat.SPECIES[kind]
	var distance:=240.0
	var region: StringName=&"forest"
	var home:=HOME
	if band=="inside": distance=(float(profile.detect)+float(profile.leash))*0.5
	elif band=="edge": distance=minf(240.0,float(profile.leash)+16.0)
	elif band=="cave":
		region=Cave.REGION_ID
		home=Cave.ORIGIN+Vector2(300,240)
	elif band=="focused": distance=270.0
	elif band=="neighbor":
		# The shooter is outside the monster's original region. Awareness
		# may cross a surface region boundary, but its feet cannot.
		home=Vector2(1580,300)
		distance=-160.0
	var x:=fixture(&"bow",kind,distance,home,region)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	await physics_frame; await physics_frame
	var aim: Vector2=(home-p.position).normalized()
	if band=="focused": expect(c.begin_special(aim),"long focused arrow commits")
	else: c.attack(aim)
	var engaged:=false
	var alerted:=false
	var max_travel:=0.0
	var peak_approach:=0.0
	var bounded:=true
	for tick in range(155):
		var before: Vector2=enemy.position
		var gap: float=before.distance_to(p.position)
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		if c.ranged_alerts.has(t.id) and gap>(Combat.ArcherTactics.ARROW_RANGE if kind==&"archer" else 100.0) and not Pursuit.active(t):
			peak_approach=maxf(peak_approach,before.distance_to(enemy.position)/DT)
		engaged=engaged or t.engaged
		alerted=alerted or c.ranged_alerts.has(t.id)
		max_travel=maxf(max_travel,enemy.position.distance_to(home))
		bounded=bounded and Combat.TERRITORIES[region].has_point(enemy.position) and (region!=Cave.REGION_ID or Cave.contains_floor(enemy.position))
		await physics_frame
	var result: Dictionary={"enemy":kind,"distance":absf(distance),"band":band,"damage":int(profile.hp)-enemy.hp,"ever_engaged":engaged,"arrow_alerted":alerted,"enemy_travel":enemy.position.distance_to(home),"max_travel":max_travel,"player_damage":8-p.hp,"peak_approach_speed":peak_approach}
	expect(result.damage>0 and result.damage<profile.hp,"surviving actual ranged contact "+str(kind)+":"+band)
	expect(bounded and max_travel<=Combat.RANGED_RESPONSE_RADIUS+0.25 and t.home==home,"response keeps physical territory and home "+str(kind)+":"+band)
	expect(engaged and alerted and max_travel>5.0,"real contact prompts movement across bow range "+str(kind)+":"+band)
	if band=="far" and Combat.RANGED_APPROACH_SPEEDS.has(kind):
		var intended: float=Combat.RANGED_APPROACH_SPEEDS[kind]
		expect(peak_approach>=intended-2.0 and peak_approach<=intended+2.0,"confirmed distant contact enables bounded approach gait "+str(kind))
	if band=="neighbor": expect(enemy.position.x>=1536.0,"no cross-region teleport")
	x.scene.free(); await process_frame
	return result


func awareness_boundaries() -> void:
	for mode in ["miss","wall","claimed","focused","unhit"]:
		var x:=fixture(&"bow",&"bear",125.0)
		var c: Node=x.combat
		var p: Actor=x.player
		var t: Dictionary=x.enemy
		var enemy: Node=t.actor
		if mode=="claimed": c.road_claims[t.id]=1
		if mode=="wall":
			var wall:=StaticBody2D.new()
			wall.collision_layer=1; wall.collision_mask=0
			wall.position=HOME+Vector2(60,-6)
			var collision:=CollisionShape2D.new()
			var shape:=RectangleShape2D.new()
			shape.size=Vector2(6,64)
			collision.shape=shape; wall.add_child(collision); x.scene.add_child(wall)
		await physics_frame; await physics_frame
		if mode=="focused":
			expect(c.begin_special(Vector2.LEFT),"focused alert fixture")
		elif mode!="unhit":
			c.attack(Vector2.RIGHT if mode=="miss" else Vector2.LEFT)
		var engaged:=false
		for i in range(100):
			p.drive(Vector2.ZERO,0.0,DT)
			c.tick(DT)
			engaged=engaged or t.engaged
			await physics_frame
		if mode=="focused":
			expect(enemy.hp==6 and engaged and enemy.position.distance_to(HOME)>5.0,"focused projectile alerts on real contact")
		elif mode=="claimed":
			expect(enemy.hp==8 and not engaged and not c.ranged_alerts.has(t.id) and enemy.position.distance_to(HOME)<0.2,"road-owned threat not locally alerted")
		else:
			expect(enemy.hp==10 and not engaged and not c.ranged_alerts.has(t.id) and enemy.position.distance_to(HOME)<0.2,"no awareness without hit: "+mode)
		x.scene.free(); await process_frame
	# Give an alerted defender time to reach the actual edge, then
	# withdraw beyond its response band. Never change its home.
	for kind in [&"bear",&"slime",&"armored"]:
		var profile: Dictionary=Combat.SPECIES[kind]
		var x:=fixture(&"bow",kind,240.0)
		var c: Node=x.combat
		var p: Actor=x.player
		var t: Dictionary=x.enemy
		var enemy: Node=t.actor
		await physics_frame; await physics_frame
		c.attack(Vector2.LEFT)
		var maximum:=0.0
		var warned:=false
		for i in range(1000):
			if p.hp<=0: break
			p.drive(Vector2.ZERO,0.0,DT)
			c.tick(DT)
			maximum=maxf(maximum,enemy.position.distance_to(HOME))
			warned=warned or t.windup>0.0
			await physics_frame
			# Earlier gap-closing tells are legitimate. Still prove physical
			# travel beyond the old leash, not merely an earlier warning.
			if warned and maximum>float(profile.leash): break
		expect(maximum<=Combat.RANGED_RESPONSE_RADIUS+0.25 and maximum>float(profile.leash) and t.home==HOME,"long pursuit crosses old leash but stays bounded "+str(kind))
		expect(warned,"defender can threaten player at edge "+str(kind))
		p.position=HOME+Vector2(Combat.RANGED_RESPONSE_RADIUS+48.0,0)
		await physics_frame
		for i in range(720):
			p.drive(Vector2.ZERO,0.0,DT)
			c.tick(DT)
			await physics_frame
		expect(not t.engaged and not c.ranged_alerts.has(t.id) and enemy.position.distance_to(HOME)<3.0,"withdrawal returns to original home "+str(kind))
		x.scene.free(); await process_frame

func pursuit_case(kind: StringName,policy: String) -> void:
	var base: Dictionary=Combat.SPECIES[kind]
	var spec: Dictionary=Pursuit.DATA[kind]
	var gap:=45.0 if kind==&"bear" else 40.0
	var x:=fixture(&"sword",kind,gap)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	await physics_frame; await physics_frame
	p.drive(Vector2.RIGHT,WALK,DT)
	c.tick(DT)
	expect(Pursuit.active(t) and t.windup==spec.tell and t.lunge==0.0 and t.aim==Vector2.RIGHT,"retreat triggers full locked tell "+str(kind)+":"+policy)
	expect(enemy.pursuit_phase==&"load" and not enemy.uses_ground_warning() and not enemy.guarding,"physical tell not floor arc")
	expect(p.hp==8 and enemy.position==HOME,"no damage or travel at start")
	if policy=="wall":
		var wall:=StaticBody2D.new()
		wall.collision_layer=1; wall.collision_mask=0
		wall.position=HOME+Vector2(24,-6)
		var collision:=CollisionShape2D.new()
		var shape:=RectangleShape2D.new()
		shape.size=Vector2(4,80)
		collision.shape=shape; wall.add_child(collision); x.scene.add_child(wall)
		await physics_frame; await physics_frame
	if policy=="stun":
		c._apply_hammer_stun(t,enemy)
		expect(not Pursuit.active(t) and enemy.pursuit_phase==&"" and t.windup==0.0 and t.lunge==0.0 and c.hammer_stuns.has(t.id),"hammer interruption clears commitment")
		x.scene.free(); await process_frame
		return
	if policy=="claim":
		var adapter:=Adapter.new()
		adapter.configure(c)
		expect(adapter.claim_threat(t.id,77) and not Pursuit.active(t) and enemy.pursuit_phase==&"" and t.windup==0.0 and t.lunge==0.0,"ownership handoff clears local attack")
		adapter.release_threat(t.id)
		expect(not c.road_claims.has(t.id) and not t.engaged,"road release clean")
		x.scene.free(); await process_frame
		return
	var saw_rush:=false
	var bounded:=true
	var no_early_hit:=true
	var frames:=0
	var locked:=true
	for i in range(90):
		var previous: Vector2=enemy.position
		var direction:=Vector2.DOWN if policy=="side" else Vector2.RIGHT
		p.drive(direction,WALK if policy!="wall" else 0.0,DT)
		c.tick(DT)
		frames+=1
		bounded=bounded and enemy.position.distance_to(HOME)<=float(base.leash)+0.25 and previous.distance_to(enemy.position)<=float(spec.speed)*DT+0.25
		locked=locked and t.aim==Vector2.RIGHT and absf(enemy.position.y-HOME.y)<0.2
		if t.windup>0.0 or t.lunge>0.0: no_early_hit=no_early_hit and p.hp==8
		if t.lunge>0.0: saw_rush=true
		await physics_frame
		if Pursuit.active(t) and t.cooldown>0.0: break
	expect(saw_rush and bounded and locked and no_early_hit,"real movement and no tracking or early contact "+str(kind)+":"+policy)
	expect(Pursuit.active(t) and t.cooldown>0.0 and enemy.pursuit_phase==&"recover","full recovery after hit or miss "+str(kind)+":"+policy)
	if policy=="back":
		expect(p.hp==8-int(base.damage),"straight walk backward no longer always safe "+str(kind))
	else:
		expect(p.hp==8,"side dodge or wall prevents damage "+str(kind)+":"+policy)
	if policy=="wall": expect(enemy.position.x<HOME.x+24.0,"wall stops charge")
	var end: Vector2=enemy.position
	var health:=p.hp
	# Remain at a legal distance; direct fixture positioning isolates recovery.
	p.position=end+Vector2(20,0)
	for i in range(24):
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		await physics_frame
	expect(enemy.position.distance_to(end)<0.2 and p.hp==health and t.cooldown>0.0,"recovery provides guaranteed opening "+str(kind)+":"+policy)
	if kind==&"armored":
		expect(c.damage_threat(t,enemy,2,&"sword",p.position) and enemy.hp==int(base.hp)-2,"armored shield lowered throughout recovery")
	var record: Dictionary={"enemy":kind,"policy":policy,"damage_received":8-p.hp,"travel":end.distance_to(HOME),"frames":frames,"recovery_left":t.cooldown}
	print("CARLOS_HEAVY_PURSUIT ",JSON.stringify(record))
	x.scene.free(); await process_frame

func disk_game(state: Dictionary={}) -> Node:
	var n=Scene.instantiate()
	n.boot_mode=&"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot=state
	n.persistence_enabled=false
	root.add_child(n)
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	return n

func pursuit_save() -> void:
	var n:=disk_game()
	n.stream.ensure_region(&"forest")
	var t: Dictionary=n.combat.threats[1]
	expect(t.kind==&"bear" and is_instance_valid(t.actor),"real bear save fixture")
	n.player.position=t.home+Vector2(45,0)
	n._update_context()
	n._activate_player_camera()
	await physics_frame; await physics_frame
	t.engaged=true
	n.combat._start_heavy_pursuit(t,t.actor,Combat.SPECIES[&"bear"],Vector2.RIGHT,DT)
	var saved: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(saved).ok,"committed real bear tell save valid")
	var invalid:=saved.duplicate(true)
	invalid.combat.threats[1].lunge=0.5
	expect(not n._snapshot.validate(invalid).ok,"reject contradictory tell plus movement")
	invalid=saved.duplicate(true)
	invalid.combat.threats[1].windup=8.0
	expect(not n._snapshot.validate(invalid).ok,"reject oversized tell")
	invalid=saved.duplicate(true)
	invalid.combat.threats[1].engaged=false
	expect(not n._snapshot.validate(invalid).ok,"reject non-engaged pursuit")
	var store=Store.new(n._snapshot.validate,"user://saves/tests/heavy-pursuit")
	var written: Dictionary=store.write(saved)
	var readback: Dictionary=store.read()
	expect(written.ok and readback.ok and readback.state==saved,"real tell disk parity")
	if not readback.ok:
		n.free(); await process_frame
		return
	n.free(); await process_frame
	n=disk_game(readback.state)
	t=n.combat.threats[1]
	expect(n.load_result.ok and n._snapshot.capture(n)==saved and t.actor.pursuit_phase==&"load" and t.aim==Vector2.RIGHT,"restored tell/pose exactly")
	# Advance the committed timeline to a moving state; no input or
	# artificial damage is needed. Geometry may end the rush on next tick.
	for i in range(60):
		n.combat._tick_threat(t,t.actor,DT)
		await physics_frame
		if t.lunge>0.0: break
	expect(t.lunge>0.0 and t.actor.pursuit_phase==&"rush","restored tell transitions into locked movement")
	saved=n._snapshot.capture(n)
	expect(n._snapshot.validate(saved).ok,"moving pursuit save valid")
	store=Store.new(n._snapshot.validate,"user://saves/tests/heavy-pursuit-moving")
	written=store.write(saved); readback=store.read()
	expect(written.ok and readback.ok and readback.state==saved,"moving pursuit disk parity")
	if readback.ok:
		n.free(); await process_frame
		n=disk_game(readback.state)
		t=n.combat.threats[1]
		expect(n.load_result.ok and n._snapshot.capture(n)==saved and t.actor.pursuit_phase==&"rush","restore moving pursuit exactly")
		n.combat.set_region_active(&"forest",false)
		expect(not Pursuit.active(t) and t.lunge==0.0 and t.windup==0.0,"unload clears pursuit")
	expect(n.world_audit().valid,"pursuit does not modify world accounting")
	n.free(); await process_frame

func ranged_save() -> void:
	var n:=disk_game()
	n.armory.grant_test_weapons()
	n.combat.equip(&"bow")
	n.stream.ensure_region(&"forest")
	var t: Dictionary=n.combat.threats[1]
	# Use the real bear and preserve the immutable home. Move the
	# shooter only; the optional alert is tied to a real HP loss.
	n.player.position=t.home+Vector2(0,-180)
	n._update_context()
	n._activate_player_camera()
	await physics_frame; await physics_frame
	# The live terrain may block the actual arrow, so this disk-only
	# fixture injects the already-validated alert after ordinary damage.
	# Physical arrow/terrain contacts are verified separately above.
	n.combat.damage_threat(t,t.actor,2,&"bow",t.home+Vector2(0,-32))
	t.engaged=true
	n.combat.ranged_alerts[t.id]=true
	var saved: Dictionary=n._snapshot.capture(n)
	var checked: Dictionary=n._snapshot.validate(saved)
	expect(checked.ok,"real game alert snapshot "+str(checked.get("error","")))
	var bad:=saved.duplicate(true)
	bad.extensions[&"ranged_alerts"][&"unknown_enemy"]=true
	expect(not n._snapshot.validate(bad).ok,"unknown alert target rejected")
	bad=saved.duplicate(true)
	bad.extensions[&"ranged_alerts"][t.id]=false
	expect(not n._snapshot.validate(bad).ok,"false alert rejected")
	bad=saved.duplicate(true)
	bad.combat.threats[1].engaged=false
	expect(not n._snapshot.validate(bad).ok,"unengaged alert rejected")
	if not checked.ok:
		n.free(); await process_frame; return
	var store=Store.new(n._snapshot.validate,"user://saves/tests/ranged-response")
	var written: Dictionary=store.write(saved)
	var readback: Dictionary=store.read()
	expect(written.ok and readback.ok and readback.state==saved,"alert disk parity")
	if not readback.ok:
		n.free(); await process_frame; return
	n.free(); await process_frame
	n=disk_game(readback.state)
	t=n.combat.threats[1]
	expect(n.load_result.ok and n._snapshot.capture(n)==saved and n.combat.ranged_alerts.has(t.id),"exact restored wounded alert")
	n.combat.set_region_active(&"forest",false)
	expect(not n.combat.ranged_alerts.has(t.id),"region unload clears alert")
	expect(n.world_audit().valid,"alert has no world accounting effect")
	n.free(); await process_frame

func aim_assist_geometry() -> void:
	var raw:=Vector2.LEFT.rotated(deg_to_rad(6.0))
	var x:=fixture(&"bow",&"bear",125.0)
	var c: Node=x.combat
	var t: Dictionary=x.enemy
	await physics_frame; await physics_frame
	expect(c.assisted_heading(raw).dot(Vector2.LEFT)>0.9999,"bow correction within old eight-degree band")
	var wider:=Vector2.LEFT.rotated(deg_to_rad(12.0))
	var preview: Dictionary=c.assist_solution(wider)
	expect(preview.target_id==t.id and Vector2(preview.heading).dot(Vector2.LEFT)>0.9999 and c.assisted_heading(wider)==preview.heading,"wider bounded bow candidate and commit share solution")
	expect(absf(wider.angle_to(preview.heading))<=deg_to_rad(Combat.BOW_ASSIST_DEGREES),"bow correction limited")
	expect(c.assist_solution(Vector2.LEFT).target_id==t.id,"already aligned aim may show candidate without turning")
	expect(c.assisted_heading(Vector2.RIGHT)==Vector2.RIGHT and c.assist_solution(Vector2.RIGHT).target_id==&"","no target behind the player")
	var off:=Vector2.LEFT.rotated(deg_to_rad(18.0))
	expect(c.assisted_heading(off)==off and c.assist_solution(off).target_id==&"","bow ignores targets outside narrow cone")
	c.road_claims[t.id]=1
	expect(c.assisted_heading(raw)==raw and c.assist_solution(raw).target_id==&"","no assist or cue toward claimed threat")
	c.road_claims.erase(t.id)
	var wall:=StaticBody2D.new()
	wall.collision_layer=1; wall.collision_mask=0
	wall.position=HOME+Vector2(60,-6)
	var collision:=CollisionShape2D.new()
	var shape:=RectangleShape2D.new()
	shape.size=Vector2(6,64)
	collision.shape=shape; wall.add_child(collision); x.scene.add_child(wall)
	await physics_frame; await physics_frame
	expect(c.assisted_heading(raw)==raw and c.assist_solution(raw).target_id==&"","terrain blocks aim assistance and cue")
	x.scene.free(); await physics_frame
	x=fixture(&"bow",&"bear",300.0)
	await physics_frame; await physics_frame
	expect(x.combat.assisted_heading(raw)==raw,"assist does not extend bow range")
	x.scene.free(); await physics_frame
	x=fixture(&"spear",&"bear",50.0)
	await physics_frame; await physics_frame
	expect(x.combat.assisted_heading(raw)==raw,"spear retains already valid manual aim")
	var narrow:=Vector2.LEFT.rotated(deg_to_rad(24.0))
	var corrected: Vector2=x.combat.assisted_heading(narrow)
	expect(absf(narrow.angle_to(corrected))<=deg_to_rad(8.01) and corrected.dot(Vector2.LEFT)>0.94,"spear correction bounded at edge of native cone")
	x.scene.free(); await physics_frame
	x=fixture(&"sword",&"bear",30.0)
	await physics_frame; await physics_frame
	expect(x.combat.assisted_heading(raw)==raw,"broad melee never snaps to targets")
	x.scene.free(); await physics_frame

# Same real native arrow and finite stamina as the existing fixture,
# but measure complete encounters from long bow range, not just movement
# after a single hit. A weak enemy may legitimately die without contact.
func long_bow_encounter(kind: StringName,kite: bool) -> Dictionary:
	var x:=fixture(&"bow",kind,240.0)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	var profile: Dictionary=Combat.SPECIES[kind]
	var tally: Dictionary={"shots":0,"hits":0,"damage":0}
	c.player_attacked.connect(func() -> void: tally.shots+=1)
	enemy.damaged.connect(func(amount: int) -> void:
		if amount>0:
			tally.hits+=1
			tally.damage+=amount)
	await physics_frame; await physics_frame
	var min_gap:=240.0
	var first_warning:=-1
	var first_damage:=-1
	var rushes:=0
	var was_rushing:=false
	var frames:=0
	var bounded:=true
	for i in range(480):
		if p.hp<=0 or enemy.hp<=0: break
		var offset: Vector2=enemy.position-p.position
		var gap:=offset.length()
		var aim:=offset.normalized()
		if i%6==0 and gap<=float(c.weapon_profile(&"bow").range):
			c.attack(aim)
		var direction:=Vector2.ZERO
		if kite and gap<230.0 and p.position.distance_to(HOME)<Combat.RANGED_RESPONSE_RADIUS-16.0:
			direction=-aim
		p.drive(direction,WALK*movement_factor(c),DT)
		p.face_aim(aim)
		c.tick(DT)
		frames+=1
		min_gap=minf(min_gap,p.position.distance_to(enemy.position))
		var rushing: bool=Pursuit.active(t)
		if rushing and not was_rushing: rushes+=1
		was_rushing=rushing
		if first_warning<0 and t.windup>0.0: first_warning=i
		if first_damage<0 and p.hp<8: first_damage=i
		bounded=bounded and Combat.TERRITORIES[&"forest"].has_point(enemy.position) and enemy.position.distance_to(HOME)<=Combat.RANGED_RESPONSE_RADIUS+0.25
		await physics_frame
	expect(bounded and t.home==HOME,"full bow encounter stays in territory "+str(kind))
	expect(int(profile.hp)-enemy.hp==tally.damage and tally.hits<=tally.shots,"full bow encounter real contact accounting "+str(kind))
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.resources.test_stamina,"full bow encounter no cheats")
	var row: Dictionary={"enemy":kind,"policy":"retreat" if kite else "stationary","start_gap":240.0,"seconds":frames*DT,"player_hp":p.hp,"enemy_hp":enemy.hp,"shots":tally.shots,"hits":tally.hits,"damage_received":8-p.hp,"min_gap":min_gap,"first_warning_tick":first_warning,"first_damage_tick":first_damage,"heavy_rushes":rushes}
	x.scene.free(); await process_frame
	return row

# Fixed multi-opponent baselines for future tuning, not an assertion
# that every encounter must damage the player. Each threat keeps its own
# actual home, HP, detection, attack clocks and collision; no forced aggro.
func mixed_bow_encounter(formation: StringName,policy: StringName) -> Dictionary:
	var heavy: StringName=&"bear" if formation==&"bear_wolf_archer" else &"armored"
	var melee: StringName=&"wolf" if heavy==&"bear" else &"goblin"
	var x:=fixture(&"bow",heavy,240.0)
	var c: Node=x.combat
	var p: Actor=x.player
	var front_home:=HOME+Vector2(150,42)
	var ranged_home:=HOME+Vector2(75,-70)
	var front: Dictionary=c._threat(&"mixed_front",&"forest",melee,front_home)
	var back: Dictionary=c._threat(&"mixed_archer",&"forest",&"archer",ranged_home)
	c.threats.append(front)
	c.threats.append(back)
	c.set_region_active(&"forest",true)
	var tally: Dictionary={"starts":0,"contacts":0,"damage":0}
	var initial_hp:=0
	var homes: Dictionary={}
	c.player_attacked.connect(func() -> void: tally.starts+=1)
	for threat: Dictionary in c.threats:
		var enemy: Actor=threat.actor
		initial_hp+=enemy.hp
		homes[threat.id]=threat.home
		enemy.damaged.connect(func(amount: int) -> void:
			if amount>0:
				tally.contacts+=1
				tally.damage+=amount)
	await physics_frame; await physics_frame
	var min_gap:=INF
	var min_stamina:=100.0
	var max_engaged:=0
	var max_windups:=0
	var first_damage:=-1
	var release_count:=0
	var third_releases:=0
	var reload_ticks:=0
	var reload_damage:=0
	var refills:=0
	var frames:=0
	var bounded:=true
	for i in range(720):
		if p.hp<=0: break
		var nearest: Actor=null
		var gap:=INF
		var windups:=0
		for threat: Dictionary in c.threats:
			var enemy: Actor=threat.actor
			if enemy.hp<=0: continue
			var distance:=p.position.distance_to(enemy.position)
			if distance<gap:
				gap=distance
				nearest=enemy
			if threat.windup>0.0: windups+=1
		if nearest==null: break
		var aim: Vector2=(nearest.position-p.position).normalized()
		if i%6==0 and gap<=float(c.weapon_profile(&"bow").range):
			c.attack(aim)
		var old_slots: int=c.bow_cycle.remaining
		var old_hp: int=p.hp
		var direction:=Vector2.ZERO
		# A retreat policy keeps spacing. The third policy additionally
		# moves laterally on visible preparations/re-ready. No knowledge
		# of the next attack or projectile's future path.
		if policy!=&"stationary" and gap<200.0: direction=-aim
		if policy==&"maneuver" and (windups>0 or old_slots==0):
			var side:=aim.orthogonal()
			if (p.position+side*WALK*DT).distance_to(HOME)>(p.position-side*WALK*DT).distance_to(HOME): side=-side
			direction=(side+direction*0.6).normalized()
		if (p.position+direction*WALK*DT).distance_to(HOME)>300.0: direction=Vector2.ZERO
		p.drive(direction,WALK*movement_factor(c),DT)
		var locked: Vector2=c.committed_heading()
		p.face_aim(locked if not locked.is_zero_approx() else aim)
		c.tick(DT)
		frames+=1
		var new_slots: int=c.bow_cycle.remaining
		if new_slots<old_slots:
			release_count+=old_slots-new_slots
			if new_slots==0: third_releases+=1
		if old_slots==0 and new_slots==3: refills+=1
		if old_slots==0:
			reload_ticks+=1
			reload_damage+=maxi(0,old_hp-p.hp)
		if first_damage<0 and p.hp<8: first_damage=i
		var engaged:=0
		var preparing:=0
		for threat: Dictionary in c.threats:
			var enemy: Actor=threat.actor
			bounded=bounded and threat.home==homes[threat.id] and Combat.TERRITORIES[&"forest"].has_point(enemy.position) and enemy.position.distance_to(threat.home)<=Combat.RANGED_RESPONSE_RADIUS+1.0
			if enemy.hp<=0: continue
			if threat.engaged: engaged+=1
			if threat.windup>0.0: preparing+=1
			min_gap=minf(min_gap,p.position.distance_to(enemy.position))
		max_engaged=maxi(max_engaged,engaged)
		max_windups=maxi(max_windups,preparing)
		min_stamina=minf(min_stamina,float(c.resources.state.stamina))
		await physics_frame
	var final_hp:=0
	var defeated:=0
	var survivors: Dictionary={}
	for threat: Dictionary in c.threats:
		var enemy: Actor=threat.actor
		final_hp+=enemy.hp
		survivors[threat.kind]=enemy.hp
		if enemy.hp==0: defeated+=1
	var label:=str(formation)+":"+str(policy)
	expect(bounded and p.position.distance_to(HOME)<=300.5,"mixed encounter bounded home and territory "+label)
	expect(initial_hp-final_hp==tally.damage and tally.contacts<=release_count and release_count<=tally.starts and tally.starts-release_count<=1,"mixed actual launch/contact accounting "+label)
	expect(third_releases==floori(float(release_count)/3.0) and refills<=third_releases and third_releases-refills<=1,"mixed real three-arrow cycle accounting "+label)
	expect(frames>0 and min_stamina>=0.0 and min_stamina<=100.0 and p.hp>=0 and p.hp<=8,"mixed finite health and stamina "+label)
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.test_enemy_survive and not c.resources.test_stamina and not p.test_no_death and not c.momentum.enabled,"mixed native combat without cheats or focus "+label)
	var result: Dictionary={"formation":formation,"policy":policy,"seconds":frames*DT,"player_hp":p.hp,"damage_received":8-p.hp,"defeated":defeated,"survivors":survivors,"starts":tally.starts,"released":release_count,"hits":tally.contacts,"damage_dealt":tally.damage,"third_releases":third_releases,"refills":refills,"reload_seconds":reload_ticks*DT,"damage_during_reload":reload_damage,"min_stamina":min_stamina,"min_gap":min_gap,"max_engaged":max_engaged,"max_windups":max_windups,"first_damage_tick":first_damage}
	x.scene.free(); await process_frame
	return result

func wounded_heavy_response(kind: StringName,side_dodge: bool) -> void:
	var profile: Dictionary=Combat.SPECIES[kind]
	var spec: Dictionary=Pursuit.DATA[kind]
	var gap:=155.0 if kind==&"bear" else 135.0
	var x:=fixture(&"bow",kind,gap)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	await physics_frame; await physics_frame
	expect(gap>float(profile.detect) and not Pursuit.can_start(kind,gap,0.0),"outside passive and old rush bands")
	for i in range(6):
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		await physics_frame
	expect(not t.engaged and enemy.position.distance_to(HOME)<0.2,"no unprovoked ranged rush")
	c.attack(Vector2.LEFT)
	var started:=false
	for i in range(100):
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		await physics_frame
		if Pursuit.active(t):
			started=true
			break
	expect(started and c.ranged_alerts.has(t.id) and enemy.hp<int(profile.hp) and enemy.hp>0,"confirmed arrow unlocks existing rush "+str(kind))
	if not started:
		x.scene.free(); await process_frame
		return
	expect(is_equal_approx(float(t.windup),float(spec.tell)) and t.aim==Vector2.RIGHT and p.hp==8 and enemy.position.distance_to(HOME)<0.2,"full tell and no early hit")
	var locked:=true
	var early_safe:=true
	var bounded:=true
	var recovered:=false
	for i in range(100):
		var before: Vector2=enemy.position
		p.drive(Vector2.DOWN if side_dodge else Vector2.ZERO,WALK if side_dodge else 0.0,DT)
		c.tick(DT)
		locked=locked and t.aim==Vector2.RIGHT and absf(enemy.position.y-HOME.y)<0.2
		bounded=bounded and before.distance_to(enemy.position)<=float(spec.speed)*DT+0.25
		if t.windup>0.0 or t.lunge>0.0: early_safe=early_safe and p.hp==8
		await physics_frame
		if Pursuit.active(t) and t.cooldown>0.0:
			recovered=true
			break
	expect(locked and early_safe and bounded and recovered,"same physical rush and exposed recovery")
	expect(p.hp==(8 if side_dodge else 8-int(profile.damage)),"side escape remains possible "+str(kind))
	x.scene.free(); await process_frame

func ranged_archer_counter(cave: bool,side_dodge: bool) -> void:
	var home:=Cave.ORIGIN+Vector2(300,240) if cave else HOME
	var region: StringName=Cave.REGION_ID if cave else &"forest"
	var x:=fixture(&"bow",&"archer",215.0,home,region)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	await physics_frame; await physics_frame
	for i in range(8):
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		await physics_frame
	expect(not t.engaged and t.windup==0.0 and c.enemy_shots.is_empty(),"archer keeps original passive detection")
	c.attack(Vector2.LEFT)
	var warned:=false
	for i in range(105):
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		await physics_frame
		if t.windup>0.0:
			warned=true
			break
	expect(warned and c.ranged_alerts.has(t.id) and enemy.hp<6 and enemy.hp>0 and enemy.position.distance_to(p.position)>185.0,"wounded archer uses existing arrow range")
	if not warned:
		x.scene.free(); await process_frame
		return
	var aim: Vector2=t.aim
	var released:=false
	var locked:=true
	var early_safe:=true
	for i in range(170):
		p.drive(Vector2.DOWN if side_dodge and i<32 else Vector2.ZERO,WALK if side_dodge and i<32 else 0.0,DT)
		c.tick(DT)
		if t.windup>0.0 and not released: locked=locked and t.aim==aim
		if not c.enemy_shots.is_empty():
			if not released: locked=locked and c.enemy_shots[0].direction==aim
			released=true
		if not released: early_safe=early_safe and p.hp==8
		await physics_frame
		if released and (p.hp<8 or c.enemy_shots.is_empty()): break
	expect(released and locked and early_safe,"real arrow, locked tell, no premature damage")
	expect(p.hp==(8 if side_dodge else (6 if cave else 7)),"distant archer shot can hit or be physically dodged")
	x.scene.free(); await process_frame

# Trigger actual native attack preparation and movement rather than
# injecting damage or simulating a hypothetical contact.
func spear_charge_probe(kind: StringName,policy: StringName,guarded:=true) -> Dictionary:
	var label:=str(kind)+":"+str(policy)+":"+("guarded" if guarded else "control")
	var base: Dictionary=Combat.SPECIES[kind]
	var gap:=24.0 if kind==&"wolf" else (45.0 if kind==&"bear" else 40.0)
	var x:=fixture(&"spear",kind,gap)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	var hp: int=enemy.hp
	await physics_frame; await physics_frame
	p.drive(Vector2.ZERO if kind==&"wolf" else Vector2.RIGHT,0.0 if kind==&"wolf" else WALK,DT)
	c.tick(DT)
	expect(t.windup>0.0 and t.aim==Vector2.RIGHT,"native charge tell "+label)
	for i in range(90):
		if t.lunge>0.0: break
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		await physics_frame
	expect(t.lunge>0.0 and t.windup<=0.0 and p.hp==8,"native moving attack ready "+label)
	if t.lunge<=0.0:
		x.scene.free(); await process_frame
		return {}
	var before: Vector2=enemy.position
	var player_before: Vector2=p.position
	if policy==&"wall":
		var wall:=StaticBody2D.new()
		wall.collision_layer=1; wall.collision_mask=0
		wall.position=enemy.position.lerp(p.position,0.5)+Vector2(0,-6)
		var collision:=CollisionShape2D.new()
		var shape:=RectangleShape2D.new()
		shape.size=Vector2(4,80)
		collision.shape=shape; wall.add_child(collision); x.scene.add_child(wall)
		await physics_frame; await physics_frame
	if guarded:
		expect(c.begin_guard(Vector2.RIGHT if policy==&"rear" else Vector2.LEFT),"paid directional intercept "+label)
	else:
		expect(not c.guard.active(),"native unguarded control "+label)
	var ticks:=0
	for i in range(40):
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		ticks+=1
		await physics_frame
		if t.lunge<=0.0 and t.cooldown>0.0: break
	expect(t.lunge<=0.0 and t.cooldown>0.0,"charge enters original recovery "+label)
	# All paths retain enemy health and rewards. Only a *successful*
	# intercept promises no movement: ordinary body collision may
	# separate overlapping feet even when drive has zero input.
	# Compare failed/blocked attempts with the identical native control.
	expect(enemy.hp==hp,"enemy actor HP unchanged "+label)
	expect(t.hp==hp,"enemy ledger HP unchanged "+label)
	expect(c.momentum.points==0,"no invented momentum reward "+label)
	var player_delta: Vector2=p.position-player_before
	var enemy_delta: Vector2=enemy.position-before
	if policy==&"front" and guarded:
		expect(player_delta.length()<0.2,"successful intercept no player displacement "+label)
		expect(not c.guard.active() and p.hp==8 and enemy_delta.length()<0.2,"real forward charge stopped before contact "+label)
		var recovery: float=base.cooldown if kind==&"wolf" else Pursuit.DATA[kind].cooldown
		expect(is_equal_approx(float(t.cooldown),recovery),"native full recovery preserved "+label)
		expect(p.hit_feedback.kind==&"armor","successful intercept feedback "+label)
		var pose: Dictionary=p.combat_pose()
		expect(pose.action==&"spear_intercept_contact" and p.hit_feedback.spear_intercept_aim==Vector2.LEFT and pose.has("support_hand"),"real charge contact selects shaft recoil "+label)
	elif policy==&"rear":
		expect(p.hp==8-int(base.damage) and enemy_delta.length()>0.2,"wrong direction leaves actual impact "+label)
		expect(c.guard.intercepting()==guarded,"rear never consumes an intercept "+label)
	else:
		expect(p.hp==8,"wall prevents attack contact "+label)
		expect(c.guard.intercepting()==guarded,"wall prevents phantom spear contact "+label)
	if policy!=&"front" or not guarded:
		expect(p.hit_feedback.spear_intercept_aim==Vector2.ZERO and p.combat_pose().action!=&"spear_intercept_contact","no false contact animation "+label)
	expect(not c.test_enemy_attacks and not c.test_enemy_motion and not c.resources.test_stamina,"no test cheats in spear charge probe "+label)
	var result: Dictionary={"enemy":kind,"policy":policy,"guarded":guarded,"player_hp":p.hp,"enemy_hp":enemy.hp,"ledger_hp":t.hp,"travel":enemy_delta.length(),"enemy_dx":enemy_delta.x,"enemy_dy":enemy_delta.y,"player_dx":player_delta.x,"player_dy":player_delta.y,"ticks":ticks,"recovery":t.cooldown,"remaining":c.guard.brace_left,"stamina":c.resources.state.stamina}
	print("CARLOS_SPEAR_INTERCEPT ",JSON.stringify(result))
	if policy==&"front" and guarded:
		var initial: Dictionary=p.combat_pose()
		var start_hp: int=p.hp
		for i in range(4):
			p.drive(Vector2.ZERO,0.0,DT)
			c.tick(DT)
			await physics_frame
		var rebound: Dictionary=p.combat_pose()
		expect(rebound.action==&"spear_intercept_contact" and Vector2(rebound.hand).distance_to(Vector2(initial.hand))>5.0,"actual impact clock moves shaft "+label)
		for i in range(12):
			p.drive(Vector2.ZERO,0.0,DT)
			c.tick(DT)
			await physics_frame
		expect(p.combat_pose().action==&"idle" and p.hit_feedback.spear_intercept_aim==Vector2.ZERO and p.hp==start_hp and enemy.hp==hp,"contact animation expires with no extra combat effect "+label)
	x.scene.free(); await process_frame
	return result

func compare_failed_intercept(attempt: Dictionary,control: Dictionary,label: String) -> void:
	expect(not attempt.is_empty() and not control.is_empty(),"paired physical control exists "+label)
	if attempt.is_empty() or control.is_empty(): return
	expect(attempt.player_hp==control.player_hp and attempt.enemy_hp==control.enemy_hp and attempt.ledger_hp==control.ledger_hp,"same actual health as unguarded control "+label)
	expect(Vector2(attempt.player_dx,attempt.player_dy).distance_to(Vector2(control.player_dx,control.player_dy))<0.05,"same physical player displacement as unguarded control "+label)
	expect(Vector2(attempt.enemy_dx,attempt.enemy_dy).distance_to(Vector2(control.enemy_dx,control.enemy_dy))<0.05,"same enemy travel as unguarded control "+label)
	expect(attempt.ticks==control.ticks and is_equal_approx(float(attempt.recovery),float(control.recovery)),"same native impact and recovery timing "+label)
	expect(is_equal_approx(float(control.stamina)-float(attempt.stamina),12.0),"failed intercept still pays exactly once "+label)

func run() -> void:
	await aim_assist_geometry()
	for kind: StringName in [&"wolf",&"bear",&"armored"]:
		await spear_charge_probe(kind,&"front")
		var attempt: Dictionary=await spear_charge_probe(kind,&"rear")
		var control: Dictionary=await spear_charge_probe(kind,&"rear",false)
		compare_failed_intercept(attempt,control,str(kind)+":rear")
	var blocked_attempt: Dictionary=await spear_charge_probe(&"bear",&"wall")
	var blocked_control: Dictionary=await spear_charge_probe(&"bear",&"wall",false)
	compare_failed_intercept(blocked_attempt,blocked_control,"bear:wall")
	await ranged_archer_counter(false,false)
	await ranged_archer_counter(false,true)
	await ranged_archer_counter(true,false)
	for kind in [&"bear",&"armored"]:
		for side_dodge in [false,true]: await wounded_heavy_response(kind,side_dodge)
	for kind in [&"wolf",&"slime",&"bear",&"armored",&"goblin",&"archer"]:
		for kite in [false,true]:
			var row: Dictionary=await long_bow_encounter(kind,kite)
			full_range_encounters.append(row)
			print("CARLOS_LONG_BOW_ENCOUNTER ",JSON.stringify(row))
	expect(full_range_encounters.size()==12,"complete long-range bow encounter matrix")
	for formation: StringName in [&"bear_wolf_archer",&"armored_goblin_archer"]:
		for policy: StringName in [&"stationary",&"retreat",&"maneuver"]:
			var mixed: Dictionary=await mixed_bow_encounter(formation,policy)
			mixed_bow_encounters.append(mixed)
			print("CARLOS_MIXED_BOW_ENCOUNTER ",JSON.stringify(mixed))
	expect(mixed_bow_encounters.size()==6,"complete mixed bow encounter matrix")
	for kind in [&"bear",&"armored"]:
		for policy in ["back","side","wall","stun","claim"]: await pursuit_case(kind,policy)
	await pursuit_save()
	for family in FAMILIES:
		for kind in ENEMIES:
			for kite in [false,true]:
				var row: Dictionary=await encounter(family,kind,kite)
				samples.append(row)
				print("CARLOS_SPACING_SAMPLE ",JSON.stringify(row))
		var row: Dictionary=await cadence_probe(family)
		cadence.append(row)
		print("CARLOS_MOMENTUM_CADENCE ",JSON.stringify(row))
	for kind in [&"bear",&"slime",&"armored",&"wolf",&"goblin",&"archer"]:
		for band in ["inside","edge","far"]:
			var row: Dictionary=await ranged_probe(kind,band)
			ranged.append(row)
			print("CARLOS_RANGED_AWARENESS ",JSON.stringify(row))
	for kind in [&"goblin",&"archer",&"guardian"]:
		var row: Dictionary=await ranged_probe(kind,"cave")
		ranged.append(row)
		print("CARLOS_RANGED_AWARENESS ",JSON.stringify(row))
	for band in ["focused","neighbor"]:
		var row: Dictionary=await ranged_probe(&"bear",band)
		ranged.append(row)
		print("CARLOS_RANGED_AWARENESS ",JSON.stringify(row))
	await awareness_boundaries()
	await ranged_save()
	expect(samples.size()==50 and cadence.size()==5 and ranged.size()==23,"complete full-range matrix")
	var proof: Dictionary={"checks":checks,"errors":errors,"samples":samples,"cadence":cadence,"ranged_awareness":ranged,"full_range_encounters":full_range_encounters,"mixed_bow_encounters":mixed_bow_encounters,"method":"isolated real Godot combat with base weapons, 8 HP, finite stamina, paired stationary/retreat policies, fixed 60Hz; separate passive dummy traces compare theoretical confirmed-hit readiness only; not human balance or live Q replacement"}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("spacing.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_INTEGRATED_SPACING ",JSON.stringify({"checks":checks,"errors":errors,"encounters":samples.size(),"cadence":cadence.size(),"ranged":ranged.size(),"full_range_encounters":full_range_encounters.size(),"mixed_bow_encounters":mixed_bow_encounters.size()}))
	quit(0 if errors.is_empty() else 1)
