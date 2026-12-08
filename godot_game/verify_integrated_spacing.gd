extends SceneTree
## Isolated physical combat probes, not production AI or a playable save.
## Equal starting positions for paired policies; actual movement, hits,
## stamina and enemy pursuit. A counterfactual gauge is measured only.
const Actor=preload("res://actor.gd")
const Combat=preload("res://combat.gd")
const Weapons=preload("res://weapons.gd")
const Special=preload("res://player_special.gd")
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

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func fixture(family: StringName,kind: StringName,distance: float) -> Dictionary:
	var scene:=Node2D.new()
	root.add_child(scene)
	var actors:=Node2D.new()
	scene.add_child(actors)
	var p:=Actor.new()
	p.role=Actor.ROLE_PLAYER
	p.position=HOME+Vector2(distance,0)
	p.hp=8; p.max_hp=8
	actors.add_child(p)
	var c:=Combat.new()
	c.player=p
	c.actors=actors
	c.inventory={&"gel":0,&"hide":0,&"iron_ore":0}
	c.threats.clear()
	var t:=c._threat(&"spacing_probe",&"forest",kind,HOME)
	c.threats.append(t)
	c.armory.grant_test_weapons()
	scene.add_child(c)
	expect(c.equip(family),"fixture owned weapon "+str(family))
	c.set_region_active(&"forest",true)
	return {"scene":scene,"combat":c,"player":p,"enemy":t}

func movement_factor(c: Node) -> float:
	var factor:=1.0
	if c.sword_combo.active(): factor*=c.sword_movement_factor()
	if c._pending_weapon==&"bow": factor*=0.65
	factor*=c.axe_movement_factor()
	factor*=c.spear_movement_factor()
	return factor

# Same inputs every six ticks; actual engine decides which attacks commit.
# Retreat maintains spacing rather than mindlessly walking outside reach.
# Restrict it to the original territory so this tests combat, not escape.
func encounter(family: StringName,kind: StringName,kite: bool) -> Dictionary:
	var base: Dictionary=Weapons.DATA[family]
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

# Directly expose the present gap between detection and leash, including
# a shot from beyond leash. Do not change awareness or force engagement.
func ranged_probe(kind: StringName,within_leash: bool) -> Dictionary:
	var profile: Dictionary=Combat.SPECIES[kind]
	var distance: float=(float(profile.detect)+float(profile.leash))*0.5 if within_leash else float(profile.leash)+16.0
	var x:=fixture(&"bow",kind,distance)
	var c: Node=x.combat
	var p: Actor=x.player
	var t: Dictionary=x.enemy
	var enemy: Node=t.actor
	await physics_frame; await physics_frame
	c.attack(Vector2.LEFT)
	var engaged:=false
	for i in range(90):
		p.drive(Vector2.ZERO,0.0,DT)
		c.tick(DT)
		engaged=engaged or t.engaged
		await physics_frame
	var result: Dictionary={"enemy":kind,"distance":distance,"inside_leash":within_leash,"damage":int(profile.hp)-enemy.hp,"ever_engaged":engaged,"enemy_travel":enemy.position.distance_to(HOME),"player_damage":8-p.hp}
	expect(result.damage>0 and result.damage<=2,"real ordinary ranged contact outside detect "+str(kind))
	expect(p.hp>=0,"ranged probe bounded")
	x.scene.free(); await process_frame
	return result

func run() -> void:
	for family in FAMILIES:
		for kind in ENEMIES:
			for kite in [false,true]:
				var row: Dictionary=await encounter(family,kind,kite)
				samples.append(row)
				print("CARLOS_SPACING_SAMPLE ",JSON.stringify(row))
		var row: Dictionary=await cadence_probe(family)
		cadence.append(row)
		print("CARLOS_MOMENTUM_CADENCE ",JSON.stringify(row))
	for kind in [&"bear",&"slime",&"armored"]:
		for inside in [true,false]:
			var row: Dictionary=await ranged_probe(kind,inside)
			ranged.append(row)
			print("CARLOS_RANGED_AWARENESS ",JSON.stringify(row))
	expect(samples.size()==50 and cadence.size()==5 and ranged.size()==6,"complete matrix")
	var proof: Dictionary={"checks":checks,"errors":errors,"samples":samples,"cadence":cadence,"ranged_awareness":ranged,"method":"isolated real Godot combat with base weapons, 8 HP, finite stamina, paired stationary/retreat policies, fixed 60Hz; separate passive dummy traces compare theoretical confirmed-hit readiness only; not human balance or live Q replacement"}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("spacing.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_INTEGRATED_SPACING ",JSON.stringify({"checks":checks,"errors":errors,"encounters":samples.size(),"cadence":cadence.size(),"ranged":ranged.size()}))
	quit(0 if errors.is_empty() else 1)
