extends "res://verify_cave_playthrough.gd"
## Generate real disk saves on each exact historical checkout; compare all
## fields against a trusted fresh canonical template on the current build.
const Growth=preload("res://progression.gd")
var output_dir:=""
var mode:=""
var source_tag:=""
var fixtures: Array[Dictionary]=[]

func fixture_save(n: Node,id: String) -> void:
	var state: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(state).ok and n.world_audit().valid,"valid old "+id)
	var dir: String="user://saves/tests/group-"+source_tag+"-"+id
	var store=Store.new(n._snapshot.validate,dir)
	var written: Dictionary=store.write(state)
	var read: Dictionary=store.read()
	expect(written.ok and read.ok and read.get("state",{})==state,"old disk "+id)
	if written.ok and read.ok:
		fixtures.append({"id":id,"directory":dir,"path":written.path,"hash":FileAccess.get_sha256(written.path),"state":state})

func generate() -> void:
	var n=game()
	var size_expected:=9 if source_tag=="released" else (10 if source_tag=="b4" else 12)
	expect(n.combat.extra_threats.size()==size_expected,"exact historical roster")
	fixture_save(n,"fresh")
	n.lifecycle.advance(n.clock.hours,n.player.position)
	n.stream.ensure_region(&"wind")
	var id: StringName=&"wind_tower_goblin" if source_tag=="released" else &"wind_north_veteran"
	var t:=get_threat(n,id)
	expect(not t.is_empty(),"historical target")
	if not t.is_empty():
		n.player.position=t.home+Vector2(20,0)
		n._update_context()
		await physics_frame; await physics_frame
		expect(is_instance_valid(t.actor) and t.hp==Combat.SPECIES[t.kind].hp,"loaded full")
		if is_instance_valid(t.actor):
			fixture_save(n,"full")
			expect(n.combat.damage_threat(t,t.actor,2,&"sword"),"old wounded accounting")
			fixture_save(n,"wounded")
			expect(n.combat.damage_threat(t,t.actor,t.hp,&"sword"),"old settled accounting")
			fixture_save(n,"unpaid")
			expect(n.combat.collect_loot() and not n.combat.collect_loot(),"old paid once")
			fixture_save(n,"paid")
	n.free(); await process_frame
	expect(fixtures.size()==5,"five historical fixtures")
	var file:=FileAccess.open(output_dir.path_join(source_tag+".bin"),FileAccess.WRITE)
	if file==null: expect(false,"fixture index write")
	else:
		file.store_var(fixtures)
		file.close()

func remove_last(state: Dictionary) -> void:
	var id: StringName=state.extensions.lifecycle.extra.back().id
	state.extensions.lifecycle.extra.pop_back()
	state.extensions.lifecycle.lives.erase(id)
	state.extensions.progression.encounters.erase(id)

func migrate() -> void:
	var n=game()
	var canonical: Dictionary=n._snapshot.capture(n)
	var extras: Array=canonical.extensions.lifecycle.extra
	expect(extras.size()==12 and extras[10].id==&"forest_south_wolf" and extras[11].id==&"forest_south_goblin","canonical append-only identity")
	var partial: Dictionary=canonical.duplicate(true)
	remove_last(partial)
	expect(partial.extensions.lifecycle.extra.size()==11 and not n._snapshot.validate(partial).ok,"reject never released partial roster")
	var tamper: Dictionary=canonical.duplicate(true)
	tamper.extensions.lifecycle.extra[10].home+=Vector2(1,0)
	expect(not n._snapshot.validate(tamper).ok,"reject home substitution")
	for tag in ["released","b4","installed"]:
		var file:=FileAccess.open(output_dir.path_join(tag+".bin"),FileAccess.READ)
		if file==null:
			expect(false,"missing original disk index "+tag)
			continue
		var raw: Variant=file.get_var(false)
		file.close()
		if not raw is Array or raw.size()!=5:
			expect(false,"historical index count "+tag)
			continue
		for entry in raw:
			var old: Dictionary=entry.state
			var expected: Dictionary=old.duplicate(true)
			var old_size: int=old.extensions.lifecycle.extra.size()
			expect(old_size==(9 if tag=="released" else (10 if tag=="b4" else 12)),"correct old size")
			var store=Store.new(n._snapshot.validate,entry.directory)
			var read: Dictionary=store.read()
			expect(read.ok and read.get("state",{})==old and FileAccess.get_sha256(entry.path)==entry.hash,"old disk unchanged "+tag+":"+entry.id)
			if not read.ok: continue
			for i in range(old_size,extras.size()):
				var record: Dictionary=extras[i].duplicate(true)
				var id: StringName=record.id
				expect(record.hp==0 and not record.loot and record.pose.is_empty(),"trusted new dormant record")
				expected.extensions.lifecycle.extra.append(record)
				expected.extensions.lifecycle.lives[id]={"generation":-1,"died_at":-1.0,"due":old.clock.hours}
				expected.extensions.progression.encounters[id]=Growth._encounter(0,-1)
			var restored=game(read.state)
			await physics_frame; await physics_frame
			var actual: Dictionary=restored._snapshot.capture(restored)
			expect(restored.load_result.ok and actual==expected and restored.world_audit().valid,"exact migrated world "+tag+":"+entry.id)
			expect(FileAccess.get_sha256(entry.path)==entry.hash and entry.state==old,"source unchanged after restore")
			fixtures.append({"source":tag,"id":entry.id,"old_size":old_size,"new_size":actual.extensions.lifecycle.extra.size(),"parity":actual==expected})
			restored.free(); await process_frame
	n.free(); await process_frame
	expect(fixtures.size()==15,"all fifteen historical restores")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		elif arg.begins_with("--mode="): mode=arg.trim_prefix("--mode=")
		elif arg.begins_with("--source="): source_tag=arg.trim_prefix("--source=")
	if output_dir.is_empty() or mode not in ["generate","migrate"] or mode=="generate" and source_tag not in ["released","b4","installed"]:
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	if mode=="generate": await generate()
	else: await migrate()
	print("CARLOS_PURSUIT_MIGRATION ",JSON.stringify({"mode":mode,"source":source_tag,"checks":checks,"errors":errors,"fixtures":fixtures.size(),"restores":fixtures if mode=="migrate" else []}))
	quit(0 if errors.is_empty() else 1)
