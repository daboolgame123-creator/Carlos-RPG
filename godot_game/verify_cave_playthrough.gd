extends SceneTree
## Deterministic input-driven playthrough, not a human difficulty rating.
## Only initial surface arrival is positioned by the fixture; no teleports,
## health resets, direct damage calls, paused enemies or inventory grants
## during either adventure. Combat uses the normal queued attack path.
const ResourceModel = preload("res://combat_resources.gd")
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Armory = preload("res://armory.gd")
const Combat = preload("res://combat.gd")
const Store = preload("res://save_store.gd")
const DT := 1.0/60.0
const MOVE := [&"move_left",&"move_right",&"move_up",&"move_down",&"run"]
var checks := 0
var errors: Array[String] = []
var reports: Array[Dictionary] = []
var metrics: Dictionary = {}
var label := ""

func _initialize() -> void: call_deferred("run")
func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok: errors.append(label+": "+message)
	return ok

func release_controls() -> void:
	for action in MOVE: Input.action_release(action)

func game(state := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state
	n.persistence_enabled = false
	root.add_child(n)
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	# Count every actual committed stroke, including buffered combo follow-ups.
	n.combat.player_attacked.connect(func() -> void: metrics.attacks=int(metrics.get("attacks",0))+1)
	return n

func get_threat(n: Node, id: StringName) -> Dictionary:
	for t in n.combat.all_threats():
		if t.id == id: return t
	return {}

func clear_direction(n: Node, desired: Vector2, sprint: bool) -> Vector2:
	if desired.length_squared() < 0.01: return Vector2.ZERO
	var wanted := desired.normalized()
	var best := Vector2.ZERO
	var score := -1.1
	var speed: float = n.progression.run_speed() if sprint else n.progression.walk_speed()
	for i in range(8):
		var direction := Vector2.from_angle(i*TAU/8.0)
		var dot := wanted.dot(direction)
		if dot <= score or dot < -0.01: continue
		if n.player.test_move(n.player.global_transform,direction*speed*DT): continue
		best = direction
		score = dot
	return best

func frame(n: Node, desired := Vector2.ZERO, sprint := false, aim := Vector2.ZERO, interact := false) -> void:
	release_controls()
	var direction := clear_direction(n,desired,sprint)
	if direction.x < -0.1: Input.action_press(&"move_left")
	if direction.x > 0.1: Input.action_press(&"move_right")
	if direction.y < -0.1: Input.action_press(&"move_up")
	if direction.y > 0.1: Input.action_press(&"move_down")
	if sprint: Input.action_press(&"run")
	if not aim.is_zero_approx():
		n._attack_pending = true
		n._attack_direction = aim.normalized()
	if interact: n._interact_pending = true
	n._physics_process(DT)
	metrics.frames += 1
	metrics.min_hp = mini(metrics.min_hp,n.player.hp)
	await physics_frame

func live(n: Node) -> bool:
	return Cave.contains(n.player.position) and n.player.hp > 0

func walk(n: Node, local: Vector2, tolerance := 5.0) -> bool:
	var target := Cave.ORIGIN+local
	for i in range(720):
		if not live(n): break
		var offset: Vector2 = target-n.player.position
		if offset.length() <= tolerance: return true
		await frame(n,offset,false)
	return expect(false,"walk stalled at "+str(n.player.position-Cave.ORIGIN)+" toward "+str(local))

func route(n: Node, points: Array) -> bool:
	for point in points:
		if not await walk(n,point): return false
	return true

func wait_safe(n: Node) -> bool:
	# Normal out-of-combat regeneration, with the world still ticking.
	# No direct writes to health, time or cooldowns.
	for i in range(1800):
		if not live(n): return false
		if n.player.hp == n.player.max_hp and n.combat.resources.full(): return true
		await frame(n)
	return expect(false,"ordinary recovery did not finish at safe waypoint")

func fight(n: Node, id: StringName, focus_first:=false, require_victory:=true) -> bool:
	var t := get_threat(n,id)
	if not expect(not t.is_empty() and t.hp > 0 and is_instance_valid(t.actor),"enemy not ready "+str(id)): return false
	var started: int = metrics.frames
	var damage_at_start: int = metrics.damage_taken
	var attacks_at_start: int = metrics.attacks
	var start_hp: int = n.player.hp
	var start_enemy_hp: int=t.hp
	var credited_start: int=n.progression.state.encounters[id].player_damage
	var profile_at_start: Dictionary=n.combat.weapon_profile(n.combat.weapon_id)
	var start_stamina: float=n.combat.resources.state.stamina
	var min_stamina:=start_stamina
	var focus_started:=false
	var hit_events: Array[Dictionary]=[]
	var target_actor=t.actor
	var damage_listener:=func(amount: int) -> void:
		hit_events.append({"damage":amount,"sword_move":int(n.combat.sword_combo.state.move),"hp_after":target_actor.hp})
	target_actor.damaged.connect(damage_listener)
	var warnings := 0
	var warning_modes: Array = []
	var was_warning := false
	var min_hp := start_hp
	var dodging := id == Cave.GUARDIAN_ID
	for i in range(3600):
		if t.hp == 0 or not live(n): break
		var offset: Vector2 = t.actor.position-n.player.position
		var distance := offset.length()
		var profile: Dictionary = n.combat.weapon_profile(n.combat.weapon_id)
		var direction := Vector2.ZERO
		var aim := Vector2.ZERO
		var warning: bool = t.windup > 0.0 or (id==Cave.GUARDIAN_ID and t.lunge>0.0)
		if warning and not was_warning:
			warnings += 1
			if dodging: warning_modes.append(t.step_clock)
		was_warning = warning
		# React to the displayed warning's reach, not a damage override.
		# Sprint away until outside the indicated shape, then close during
		# recovery. Ordinary enemies use simple close-range pressure.
		if dodging and warning:
			if distance < t.actor.warning_range+9.0:
				if t.actor.warning_cone >= 0.94:
					# Narrow forward tell: dodge across its axis, not just away.
					var radial := -offset
					var side: Vector2 = t.aim.orthogonal()
					if radial.dot(side)<0.0: side=-side
					if radial.normalized().dot(t.aim) >= 0.90:
						if clear_direction(n,side,true).dot(side)<0.5: side=-side
						direction=side
				else:
					direction = -offset
		else:
			if distance > profile.range-4.0: direction = offset
			if distance <= profile.range-1.0 and not n.combat._blocked(n.player.position,t.actor.position):
				aim = offset
				# Exercise the same public focus action as Q, with a committed
				# explicit aim; only the diagnostic opts into this policy.
				if focus_first and not focus_started and n.combat.begin_special(aim.normalized()):
					focus_started=true
					aim=Vector2.ZERO
		# Reserve stamina for the actual attacks; sprint for urgent boss tells
		# and ranged pursuit, never simply hold sprint for the whole expedition.
		var sprint: bool=not direction.is_zero_approx() and (dodging and warning or t.kind==&"archer") and n.combat.resources.state.stamina>=26.0
		await frame(n,direction,sprint,aim)
		min_hp = mini(min_hp,n.player.hp)
		min_stamina=minf(min_stamina,n.combat.resources.state.stamina)
	if is_instance_valid(target_actor): target_actor.damaged.disconnect(damage_listener)
	var dealt:=0
	for hit in hit_events: dealt+=int(hit.damage)
	var credited: int=n.progression.state.encounters[id].player_damage-credited_start
	expect(dealt==credited,"hit event/XP ledger mismatch "+str(id))
	metrics.landed_hits=int(metrics.get("landed_hits",0))+hit_events.size()
	metrics.damage_dealt=int(metrics.get("damage_dealt",0))+dealt
	var result := {"enemy":str(id),"weapon":str(n.armory.state.equipped),"seconds":float(metrics.frames-started)/60.0,
		"attacks":metrics.attacks-attacks_at_start,"landed_hits":hit_events.size(),"hit_events":hit_events,"damage_dealt":dealt,
		"start_enemy_hp":start_enemy_hp,"normal_profile_damage":profile_at_start.damage,"normal_profile_period":profile_at_start.cooldown,
		"focus_started":focus_started,"start_stamina":start_stamina,"min_stamina":min_stamina,"end_stamina":n.combat.resources.state.stamina,
		"damage_taken":metrics.damage_taken-damage_at_start,"start_hp":start_hp,"end_hp":n.player.hp,"min_hp":min_hp,"warnings":warnings,"warning_modes":warning_modes,"remaining_enemy_hp":t.hp,
		"player_local":[n.player.position.x-Cave.ORIGIN.x,n.player.position.y-Cave.ORIGIN.y]}
	metrics.fights.append(result)
	print("CARLOS_CAVE_ENCOUNTER ",JSON.stringify(result))
	# Balance experiments can record a defeat/timeout without weakening the
	# ordinary playthrough's existing mandatory victory and warning checks.
	var won: bool=t.hp==0 and live(n)
	if require_victory:
		if not expect(won,"input combat failed "+str(id)+": "+str(result)): return false
		if id == Cave.GUARDIAN_ID: expect(warnings >= 1,"guardian defeated without a visible tell")
	elif not won: return false
	# Move naturally within pickup reach, then queue the existing E action.
	for i in range(180):
		var nearby: bool=n.combat.has_loot_nearby()
		# E is intentionally disabled during focused recovery. Let the
		# committed action finish naturally, not a forced cooldown reset.
		if nearby and not n.combat.sword_focus_active() and not n.combat.special.active(): break
		await frame(n,Vector2.ZERO if nearby else t.position-n.player.position)
	var iron: int = n.trade.player[&"iron_ore"]
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(not t.loot and n.trade.player[&"iron_ore"]==iron+1,"normal E did not collect "+str(id)): return false
	return true

func adventure(n: Node, take_treasure: bool) -> bool:
	# Fixture starts at the real surface gate, with the untouched fresh
	# character. No privileged positioning beyond this point.
	n.stream.ensure_region(&"hollow")
	n.player.position = Cave.OUTSIDE_PORTAL
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(live(n),"gate entry failed"): return false
	await frame(n)
	if not await route(n,[Vector2(480,400),Vector2(480,366)]): return false
	if not await fight(n,Cave.GOBLIN_ID): return false
	if not await route(n,[Vector2(480,400)]): return false
	if take_treasure:
		if not await route(n,[Vector2(608,400),Vector2(608,304),Vector2(784,304),Vector2(816,336)]): return false
		if not await fight(n,Cave.ARCHER_ID): return false
		# Go below the existing east rock, then up its right side.
		if not await route(n,[Vector2(880,304),Vector2(880,248)]): return false
		await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
		if not expect(n.armory.state.owners[Armory.CAVE_BLADE]==&"player","actual chest interaction failed"): return false
		for i in range(32): await frame(n)
		# Exact same public equip action as the equipment panel.
		if not expect(n.combat.equip(Armory.CAVE_BLADE),"earned sword equip failed"): return false
		if not await route(n,[Vector2(880,304),Vector2(808,304),Vector2(608,304),Vector2(480,400)]): return false
	# Both paths read the optional inscription and recover before the boss.
	if not await route(n,[Vector2(352,400),Vector2(352,350),Vector2(184,350)]): return false
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(Cave.INSCRIPTION_ID in n.discovered,"normal E missed inscription"): return false
	if not await wait_safe(n): return false
	if not await route(n,[Vector2(352,350),Vector2(352,176),Vector2(248,176)]): return false
	if not await fight(n,Cave.GUARDIAN_ID): return false
	if not await route(n,[Vector2(208,184),Vector2(352,176),Vector2(352,400),Vector2(480,400),Vector2(480,644),Vector2(480,668)]): return false
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	if not expect(not Cave.contains(n.player.position) and n.current_region==&"hollow","normal exit failed"): return false
	return true

func scenario(take_treasure: bool) -> void:
	label = "earned_blade" if take_treasure else "starter_sword"
	metrics = {"route":label,"frames":0,"damage_taken":0,"min_hp":8,"attacks":0,"fights":[]}
	var n = game()
	n.player.damaged.connect(func(amount: int) -> void: metrics.damage_taken += amount)
	# Both runs keep their original base attributes and spend no mastery
	# points; no health potions, no item injection, no enemy damage helper.
	expect(n.armory.state.equipped==&"starter_sword" and n.player.hp==8,"unexpected fresh loadout")
	var completed: bool = await adventure(n,take_treasure)
	release_controls()
	metrics.completed = completed
	metrics.xp = n.progression.state.total_xp
	metrics.iron = n.trade.player[&"iron_ore"]
	metrics.seconds = float(metrics.frames)/60.0
	metrics.weapon = str(n.armory.state.equipped)
	metrics.audit = n.world_audit().valid
	if completed:
		expect(metrics.xp==(310 if take_treasure else 250),"wrong final XP")
		expect(metrics.iron==(3 if take_treasure else 2),"wrong final iron")
		expect(metrics.audit,"economic audit failed")
		expect(get_threat(n,Cave.GUARDIAN_ID).hp==0,"final guardian alive")
		expect(n.armory.cave_chest_opened()==take_treasure,"wrong final chest custody")
		var state: Dictionary = n._snapshot.capture(n)
		var store = Store.new(n._snapshot.validate,"user://saves/tests/07b6-"+label)
		expect(store.write(state).ok,"end-of-adventure save refused")
		var readback: Dictionary = store.read()
		expect(readback.ok and readback.state==state,"disk roundtrip mismatch")
		if readback.ok:
			n.free(); await process_frame
			n = game(readback.state)
			expect(n.load_result.ok and n._snapshot.capture(n)==state,"exit save resume mismatch")
			expect(get_threat(n,Cave.GUARDIAN_ID).hp==0 and n.world_audit().valid,"resume lost completion")
	reports.append(metrics.duplicate(true))
	n.free(); await process_frame

func run() -> void:
	await scenario(false)
	await scenario(true)
	var proof := {"checks":checks,"errors":errors,"routes":reports,"godot":Engine.get_version_info().string,
		"method":"scripted 60Hz normal movement, queued attacks and E; initial gate positioning only; not human balance"}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("playthrough.json"),FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_CAVE_PLAYTHROUGH ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
