extends SceneTree
## Real portal crossings with fixed fixture positions. Explicit CLI
## invocation tests the exact owner mode; ordinary mode is the control.
const Scene=preload("res://game.tscn")
const Cave=preload("res://cave_interior.gd")
const Combat=preload("res://combat.gd")
const Store=preload("res://save_store.gd")
var checks:=0
var errors:Array[String]=[]
var cycles:Array[Dictionary]=[]

func _initialize() -> void: call_deferred("run")
func expect(ok: bool,label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func enter(n: Node) -> bool:
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	return n._cross_cave(true)

func leave(n: Node) -> bool:
	n.player.position=Cave.EXIT_POINT
	return n._cross_cave(false)

func cave_enemies(n: Node) -> Array:
	return n.combat.all_threats().filter(func(t: Dictionary) -> bool: return t.region==Cave.REGION_ID)

func run() -> void:
	var enabled:= "--cave-test-respawn" in OS.get_cmdline_user_args()
	var directory:="user://saves/tests/cave-respawn-"+str(Time.get_ticks_usec())
	var n: Node=Scene.instantiate()
	n.boot_mode=&"fresh"
	n.persistence_enabled=true
	n.test_persistence_override=true
	n.save_directory=directory
	root.add_child(n)
	n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	expect(n.cave_playtest==enabled and n.lifecycle.cave_playtest==enabled and n._snapshot.cave_playtest==enabled,"explicit launch flag was not isolated")
	# Seed a valid canonical save in this test fixture, never the owner's
	# real directory. Test mode must read it but not replace its bytes.
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var initial: Dictionary=n._snapshot.capture(n)
	var store=Store.new(n._snapshot.validate,directory)
	expect(store.write(initial).ok and store.read().ok,"canonical fixture save")
	var path:=ProjectSettings.globalize_path(directory.path_join(Store.PRIMARY))
	var original:=FileAccess.get_file_as_bytes(path)
	expect(not original.is_empty(),"fixture bytes missing")
	expect(enter(n),"first cave crossing")
	await physics_frame; await physics_frame
	var enemies:=cave_enemies(n)
	expect(enemies.size()==5,"unexpected cave roster")
	var totals: Dictionary=n._world_explained()
	var hour: float=n.clock.hours
	var life_before: Dictionary=n.lifecycle.state.lives.duplicate(true)
	var outside: Dictionary=n.combat.threats[0].duplicate()
	var captured: Dictionary=n._snapshot.capture(n)
	for threat in enemies:
		expect(threat.hp==Combat.SPECIES[threat.kind].hp and is_instance_valid(threat.actor),"enemy did not mount "+str(threat.id))
		n.combat.damage_threat(threat,threat.actor,Combat.SPECIES[threat.kind].hp,&"sword")
		expect(threat.hp==0,"kill fixture "+str(threat.id))
	var xp: int=n.progression.state.total_xp
	var loot_count: int=n.trade.player[&"iron_ore"]
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"dead-state ledger")
	# Region mounting alone, and failed portal attempts, must not revive.
	expect(n.lifecycle.respawn_cave_playtest(n.player.position+Vector2.RIGHT)==0,"non-arrival renewal")
	expect(not n._cross_cave(true),"already-inside entrance accepted")
	expect(leave(n),"exit crossing")
	for threat in enemies: expect(threat.hp==0,"respawn on exit "+str(threat.id))
	expect(enter(n),"re-entry crossing")
	await physics_frame; await physics_frame
	for threat in enemies:
		var expected_hp: int=Combat.SPECIES[threat.kind].hp if enabled else 0
		var generation: int=life_before[threat.id].generation+(1 if enabled else 0)
		expect(threat.hp==expected_hp and n.lifecycle.state.lives[threat.id].generation==generation and n.progression.state.encounters[threat.id].cycle==generation,"re-entry state "+str(threat.id))
		expect(is_instance_valid(threat.actor) and threat.actor.hp==expected_hp,"mounted actor mismatch "+str(threat.id))
	expect(n.clock.hours==hour and n.progression.state.total_xp==xp and n.trade.player[&"iron_ore"]==loot_count and n._world_explained()==totals and n.world_audit().valid,"re-entry minted reward, advanced time or violated custody")
	expect(n.combat.threats[0].hp==outside.hp and n.lifecycle.state.lives[outside.id]==life_before[outside.id],"outside monster changed")
	var reentered: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(reentered).ok,"re-entry snapshot invalid")
	var strict=preload("res://snapshot.gd").new()
	strict.configure_modules(n.persistence_modules)
	expect(strict.validate(reentered).ok!=enabled,"normal validator accepted repeated guardian or rejected normal state")
	if enabled:
		var a: Dictionary=enemies[0]
		n.combat.damage_threat(a,a.actor,1,&"sword")
		var hp: int=a.hp
		var generation: int=n.lifecycle.state.lives[a.id].generation
		expect(leave(n) and enter(n),"second re-entry")
		expect(a.hp==hp and n.lifecycle.state.lives[a.id].generation==generation,"living monster was duplicated/healed")
		for threat in enemies:
			n.combat.damage_threat(threat,threat.actor,Combat.SPECIES[threat.kind].hp,&"sword")
		expect(leave(n) and enter(n),"third re-entry")
		for threat in enemies:
			expect(threat.hp==Combat.SPECIES[threat.kind].hp and n.lifecycle.state.lives[threat.id].generation==life_before[threat.id].generation+2,"repeat renewal "+str(threat.id))
		expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"repeat renewal invalid")
		expect(not n.persistence_enabled and not n.save_now().ok,"test session wrote via manual save")
		n._save_async()
		expect(n._save_thread==null and FileAccess.get_file_as_bytes(path)==original and store.read().state==initial,"test save changed original bytes")
		n._open_session_menu()
		expect(n.session_menu._save.disabled and n.session_menu._cave_playtest,"test save button enabled or mode not labeled")
	else:
		expect(n.persistence_enabled and n.save_now().ok,"normal saving disabled")
	for threat in enemies:
		cycles.append({"id":str(threat.id),"hp":threat.hp,"generation":n.lifecycle.state.lives[threat.id].generation})
	n.free()
	await process_frame
	print("CARLOS_CAVE_TEST_RESPAWN ",JSON.stringify({"enabled":enabled,"checks":checks,"errors":errors,"cycles":cycles,"method":"actual successful portal entry, dead-only renewal, accounted generation/loot/XP, no writes in test, canonical control"}))
	quit(0 if errors.is_empty() else 1)
