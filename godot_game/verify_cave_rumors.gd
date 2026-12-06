extends "res://verify_cave_playthrough.gd"

func press_t(n: Node) -> void:
	var key := InputEventKey.new()
	key.physical_keycode=KEY_T
	key.pressed=true
	n._unhandled_input(key)

func visit_contact(n: Node, id: StringName, region: StringName) -> void:
	# Position only the player; residents use actual loaded positions.
	n.stream.ensure_region(region)
	var resident: Node = n.residents[id]
	expect(is_instance_valid(resident.actor),"resident not streamed "+str(id))
	if not is_instance_valid(resident.actor): return
	await physics_frame
	for offset in [Vector2(-2,0),Vector2(2,0),Vector2(0,2),Vector2(0,-2),Vector2.ZERO]:
		n.player.position=resident.actor.position+offset
		if n._near_cave_contact()==id: break
	n._update_context(false)
	await physics_frame
	expect(n._near_cave_contact()==id,"nearest actual speaker mismatch "+str(id))
	var previous: Dictionary = n._snapshot.capture(n)
	n.hud.notify("fixture")
	press_t(n)
	var expected: String = "%s: %s" % [resident.definition.title,n.CAVE_RUMORS[id]]
	expect(n.hud._toast.text==expected,"T failed to display local lore "+str(id))
	expect(n._snapshot.capture(n)==previous and n.world_audit().valid,"talk changed persistent state "+str(id))
	press_t(n)
	expect(n.hud._toast.text==expected and n._snapshot.capture(n)==previous,"repeated talk changed state")
	expect(&"cave" not in n.discovered and Cave.SECRET_ID not in n.discovered and Cave.REGION_ID not in n.discovered,"talk auto-revealed cave or secret")
	n._toggle_atlas()
	n.hud.notify("modal")
	press_t(n)
	expect(n.hud._toast.text=="modal" and n._snapshot.capture(n)==previous,"talk bypassed modal")
	n.atlas.close()

func run() -> void:
	label="cave rumors"
	var n = game()
	expect(InputMap.has_action(&"talk"),"missing T action")
	expect(n.CAVE_RUMORS.size()==3,"unexpected speakers")
	n.hud.notify("remote")
	var before: Dictionary = n._snapshot.capture(n)
	press_t(n)
	expect(n.hud._toast.text=="remote" and n._snapshot.capture(n)==before,"remote rumor")
	await visit_contact(n,&"hazem",&"oak")
	await visit_contact(n,&"rashid",&"oak")
	await visit_contact(n,&"faris",&"willow")
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._update_context(false)
	n._interact()
	await physics_frame; await physics_frame
	expect(n.player.position==Cave.ARRIVAL and n.current_region==Cave.REGION_ID,"ordinary cave entry changed")
	n.hud.notify("inside")
	var inside: Dictionary = n._snapshot.capture(n)
	press_t(n)
	expect(n.hud._toast.text=="inside" and n._snapshot.capture(n)==inside,"rumor from unloaded surface resident")
	expect(n._snapshot.validate(inside).ok and n.world_audit().valid,"conversation invalidated save")
	n.free()
	var proof := {"checks":checks,"errors":errors,"godot":Engine.get_version_info().string,"method":"T input event on nearby real streamed residents; no save, schedule, economy or discovery mutation"}
	print("CARLOS_CAVE_RUMORS ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder := arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file := FileAccess.open(folder.path_join("rumors.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
