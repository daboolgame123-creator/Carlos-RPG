extends SceneTree
const Scene = preload("res://game.tscn")
const Cave = preload("res://cave_interior.gd")
const Armory = preload("res://armory.gd")
const Store = preload("res://save_store.gd")
const Codec = preload("res://save_codec.gd")
var checks := 0
var errors: Array[String] = []

func _initialize() -> void: call_deferred("run")
func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)
func game(state := {}) -> Node:
	var n = Scene.instantiate()
	n.boot_mode = &"fresh" if state.is_empty() else &"resume"
	n.incoming_snapshot = state; n.persistence_enabled = false
	root.add_child(n); n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	return n
func archer(n: Node) -> Dictionary:
	for t in n.combat.extra_threats:
		if t.id == Cave.ARCHER_ID: return t
	return {}
func market(n: Node) -> void:
	n.clock.hours = 7.7
	n.player.position = Vector2(354,274)
	n.stream.ensure_region(&"oak")
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position = n.residents[&"salma"].definition.route[-1]
	n.residents[&"salma"]._waypoint = n.residents[&"salma"].definition.route.size()-1
	n._update_context()
func run() -> void:
	var n = game()
	var original: Dictionary = n._snapshot.capture(n)
	expect(Cave.contains_floor(Cave.CHEST_POINT),"chest is outside floor")
	expect(n.armory.state.version == 5 and n.armory.state.owners[Armory.CAVE_BLADE] == Armory.CAVE_OWNER,"missing finite chest")
	expect(n.armory.owned_items() == [&"starter_sword"] and not n.combat.equip(Armory.CAVE_BLADE),"free equipment at birth")
	expect(not n._open_cave_chest() and n._snapshot.capture(n)==original,"remote open mutated world")
	# Exact v1 contract, with every other field unchanged.
	var prior: Dictionary = original.duplicate(true)
	prior.extensions.armory.version = 1
	prior.extensions.armory.owners.erase(Armory.CAVE_BLADE)
	prior.extensions.armory.owners.erase(Armory.MINE_AXE)
	prior.extensions.armory.owners.erase(Armory.SECRET_DAGGER)
	prior.extensions.armory.owners.erase(Armory.WIND_SPEAR)
	expect(n._snapshot.validate(prior).ok,"old armory format rejected")
	var migrated = game(prior)
	expect(migrated.load_result.ok and migrated._snapshot.capture(migrated)==original,"old armory migration changed prior progress or granted loot")
	expect(prior.extensions.armory.version == 1 and not prior.extensions.armory.owners.has(Armory.CAVE_BLADE),"migration wrote source")
	migrated.free(); await process_frame
	var malformed: Dictionary = original.duplicate(true)
	malformed.extensions.armory.owners.erase(Armory.CAVE_BLADE)
	expect(not n._snapshot.validate(malformed).ok,"missing v3 item accepted")
	malformed = original.duplicate(true)
	malformed.extensions.armory.owners[&"oak_sword"] = Armory.CAVE_OWNER
	expect(not n._snapshot.validate(malformed).ok,"unrelated item assigned to chest")
	malformed = original.duplicate(true)
	malformed.extensions.armory.equipped = Armory.CAVE_BLADE
	expect(not n._snapshot.validate(malformed).ok,"sealed blade equipped")
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"hollow"); n.player.position = Cave.OUTSIDE_PORTAL
	n._interact(); await physics_frame; await physics_frame
	var t := archer(n)
	n.player.position = Cave.CHEST_POINT+Vector2(0,24)
	n._update_context()
	expect(not n.stream.loaded[Cave.REGION_ID].chest_opened and n._hint.contains("صندوق"),"closed chest or prompt missing")
	var locked: Dictionary = n._snapshot.capture(n)
	expect(not n._open_cave_chest() and n._snapshot.capture(n)==locked,"living archer allowed claim")
	n.player.position = t.position+Vector2(0,-24)
	expect(n.combat.damage_threat(t,t.actor,6,&"sword") and t.hp == 0,"native archer defeat")
	n.player.position = Cave.CHEST_POINT+Vector2(0,24)
	n._update_context()
	var before: Dictionary = n._snapshot.capture(n)
	n._interact()
	expect(n.armory.state.owners[Armory.CAVE_BLADE] == &"player","E did not claim blade")
	expect(n.stream.loaded[Cave.REGION_ID].chest_opened,"art did not reflect opened chest")
	expect(n.armory.state.equipped == before.extensions.armory.equipped,"claim auto-equipped blade")
	var expected: Dictionary = before.duplicate(true)
	expected.extensions.armory.owners[Armory.CAVE_BLADE] = &"player"
	var after: Dictionary = n._snapshot.capture(n)
	expect(after == expected,"chest changed state other than item custody")
	expect(not n._open_cave_chest() and n._snapshot.capture(n)==after,"repeat claim changed state")
	expect(n.world_audit().valid and n._snapshot.validate(after).ok,"claim audit/validation")
	var store = Store.new(n._snapshot.validate,"user://saves/tests/07b4")
	var written: Dictionary = store.write(after)
	var readback: Dictionary = store.read()
	expect(written.ok and readback.ok and readback.state==after,"claimed chest disk parity")
	if readback.ok:
		n.free(); await process_frame
		n = game(readback.state)
		expect(n.load_result.ok and n._snapshot.capture(n)==after,"claimed chest resume parity")
		expect(n.stream.loaded[Cave.REGION_ID].chest_opened and not n._open_cave_chest(),"chest reclosed after reload")
	expect(n.combat.equip(Armory.CAVE_BLADE),"owned blade failed equip")
	var blade: Dictionary = n.combat.weapon_profile(&"sword")
	expect(blade.damage == 3 and blade.range == 42.0 and is_equal_approx(blade.cooldown,0.40),"reward profile incorrect")
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	expect(not Cave.contains(n.player.position),"exit failed")
	n._interact()
	expect(n.stream.loaded[Cave.REGION_ID].chest_opened,"region reload reclosed chest")
	n.player.position = Cave.ORIGIN+Vector2(480,668); n._interact()
	market(n)
	var cash: int = n.trade.player[&"copper"]
	var merchant: int = n.trade.villages[&"oak"].merchant_copper
	expect(n.armory.sell(Armory.CAVE_BLADE,&"oak"),"finite blade sale failed")
	expect(n.trade.player[&"copper"]==cash+7 and n.trade.villages[&"oak"].merchant_copper==merchant-7 and n.armory.state.owners[Armory.CAVE_BLADE]==&"oak","sale did not conserve copper/custody")
	expect(not n.armory.sell(Armory.CAVE_BLADE,&"oak") and n.world_audit().valid,"sale duplicated payment")
	var sold: Dictionary = n._snapshot.capture(n)
	expect(n._snapshot.validate(sold).ok,"sold blade save refused")
	n.free(); await process_frame
	var returned = game(sold)
	expect(returned.load_result.ok and returned._snapshot.capture(returned)==sold,"sold blade resume parity")
	returned.stream.ensure_region(&"hollow"); returned.player.position = Cave.OUTSIDE_PORTAL
	returned._interact(); await physics_frame; await physics_frame
	returned.player.position = Cave.CHEST_POINT+Vector2(0,24)
	returned._update_context()
	expect(returned.stream.loaded[Cave.REGION_ID].chest_opened and not returned._open_cave_chest(),"sold item regenerated at chest")
	expect(returned.armory.state.owners[Armory.CAVE_BLADE]==&"oak" and returned.world_audit().valid,"sold custody lost")
	returned.free()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("treasure.json"),FileAccess.WRITE)
			if file != null: file.store_string(JSON.stringify(proof,"\t"))
	print("CARLOS_CAVE_TREASURE ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
