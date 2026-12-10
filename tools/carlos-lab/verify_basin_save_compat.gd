extends "res://world/verify_wind_connections.gd"
## Cross-geometry compatibility proof. Generate legal, synthetic saves
## with the old baked terrain, then read those SAME disk bytes after baking.
## Diagnostic mode deliberately reports unsafe cases rather than silently
## treating a valid save as a safe resume. The release gate must use
## --require-safe after a targeted relocation policy is implemented.
const NORTH=Vector2(2236,-40)
const SOUTH=Vector2(2336,640)
const SAFE=Vector2(850,307)
const WOLF_ID=&"wolf_hollow"
const FIXTURE_DIR="user://saves/tests/basin-compat"
var results:Array[Dictionary]=[]
var blocked:Array[String]=[]

func fixtures() -> Array[Dictionary]:
	return [
		{"name":"foot_north","kind":"foot","point":NORTH},
		{"name":"foot_south","kind":"foot","point":SOUTH},
		{"name":"mounted_north","kind":"mounted","point":NORTH},
		{"name":"mounted_south","kind":"mounted","point":SOUTH},
		{"name":"horse_wait_north","kind":"horse_wait","point":NORTH},
		{"name":"horse_follow_south","kind":"horse_follow","point":SOUTH},
		{"name":"wolf_live_south","kind":"wolf_live","point":SOUTH},
		{"name":"wolf_unloaded_south","kind":"wolf_unloaded","point":SOUTH},
		{"name":"safe_foot_control","kind":"foot","point":SAFE},
		{"name":"safe_mounted_control","kind":"mounted","point":SAFE},
	]

func wolf(n: Node) -> Dictionary:
	for t in n.combat.all_threats():
		if t.id==WOLF_ID: return t
	return {}

func saved_wolf(state: Dictionary) -> Dictionary:
	for t in state.combat.threats:
		if t.id==WOLF_ID: return t
	return {}

func buy_horse(n: Node) -> bool:
	# Established conserved purchase fixture, not a free test horse.
	n.player.position=Vector2(354,274)
	n.residents[&"salma"].unbind()
	n.residents[&"salma"].position=Vector2(354,274)
	n.trade.villages[&"oak"].merchant_copper-=4
	n.trade.player[&"copper"]+=4
	if not n.mount.buy(): return false
	n.player.position=Mount.HOME+Vector2(-28,0)
	return true

func terrain_clear(n: Node,point: Vector2,radius: float) -> bool:
	var region:Resource=n.stream.region_at(point)
	if not n.stream.loaded.has(region.id): return Routes.segment_clear(point,point,radius)
	var shape:=CircleShape2D.new()
	shape.radius=radius
	var query:=PhysicsShapeQueryParameters2D.new()
	query.shape=shape
	query.transform=Transform2D(0.0,point)
	query.collision_mask=1
	return n.player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty()

func observed(n: Node,fixture: Dictionary) -> Dictionary:
	var kind:String=fixture.kind
	var point:Vector2=n.player.position
	var radius:=10.0 if n.player.mounted else 7.0
	var model_actor:=false
	if kind.begins_with("horse_"):
		point=n.mount.state.position
		radius=Routes.RADIUS
	elif kind.begins_with("wolf_"):
		var t:=wolf(n)
		point=t.position
		model_actor=is_instance_valid(t.actor)
		if model_actor: point=t.actor.position
		radius=8.0
	return {"point":point,"clear":terrain_clear(n,point,radius),"route_clear":Routes.segment_clear(point,point,radius),"actor_loaded":model_actor}

func prepare(n: Node,f: Dictionary) -> bool:
	var kind:String=f.kind
	var point:Vector2=f.point
	if kind=="mounted" or kind.begins_with("horse_"):
		if not buy_horse(n): return false
		if kind=="mounted":
			if not n.mount.toggle(): return false
		else:
			n.mount.state.position=point
			if kind=="horse_follow" and not n.mount.set_following(true): return false
	if kind.begins_with("wolf_"):
		n.player.position=Vector2(2226,602)
		if not await settle(n): return false
		var t:=wolf(n)
		if t.is_empty() or not is_instance_valid(t.actor): return false
		t.actor.position=point
		t.actor.velocity=Vector2.ZERO
		t.actor.reset_physics_interpolation()
		t.position=point
		if kind=="wolf_unloaded": n.player.position=SAFE
	elif kind.begins_with("horse_"):
		n.player.position=SAFE
	else:
		n.player.position=point
	if not await settle(n): return false
	sync_context(n)
	await physics_frame
	await physics_frame
	return n.world_audit().valid

func create_fixture(f: Dictionary) -> void:
	var n:=game()
	var label:String=f.name
	if not await prepare(n,f):
		expect(false,label+" old-world preparation")
		n.free()
		await process_frame
		return
	var live:=observed(n,f)
	expect(live.point==f.point and live.clear and live.route_clear,label+" genuinely clear on old geometry")
	if f.kind=="wolf_live": expect(live.actor_loaded,label+" live actor")
	if f.kind=="wolf_unloaded": expect(not live.actor_loaded,label+" dormant scene but live model")
	var saved:Dictionary=n._snapshot.capture(n)
	var store=Store.new(n._snapshot.validate,FIXTURE_DIR+"/"+label)
	var written:Dictionary=store.write(saved)
	var readback:Dictionary=store.read()
	expect(written.ok and readback.ok and readback.get("state",{})==saved,label+" old file exact disk parity")
	if written.ok and readback.ok:
		var hash:=FileAccess.get_sha256(written.path)
		var proof:=FileAccess.open(FIXTURE_DIR+"/"+label+"/legacy.sha256",FileAccess.WRITE)
		if proof==null: expect(false,label+" write fixture hash")
		else:
			proof.store_string(hash)
			proof.close()
		results.append({"case":label,"position":[f.point.x,f.point.y],"clear":live.clear,"hash":hash})
	n.free()
	await process_frame

func normalized(after: Dictionary,before: Dictionary,f: Dictionary) -> Dictionary:
	# Allow only the affected body's position to differ in a future
	# relocation fix. All ownership, HP, XP, generation, time, resources,
	# other actor positions, combat state and undiscovered data must match.
	var result:=after.duplicate(true)
	var kind:String=f.kind
	if kind=="foot" or kind=="mounted":
		result.player.position=before.player.position
		if kind=="mounted": result.extensions[&"mount"].position=before.extensions[&"mount"].position
	elif kind.begins_with("horse_"):
		result.extensions[&"mount"].position=before.extensions[&"mount"].position
	elif kind.begins_with("wolf_"):
		var t:=saved_wolf(result)
		var old:=saved_wolf(before)
		t.position=old.position
		if not t.pose.is_empty() and not old.pose.is_empty(): t.pose.position=old.pose.position
	return result

func inspect_fixture(f: Dictionary,require_safe: bool) -> void:
	var validator:=game()
	var label:String=f.name
	var dir:String=FIXTURE_DIR+"/"+label
	var path:String=dir+"/"+Store.PRIMARY
	var original_hash:=FileAccess.get_file_as_string(dir+"/legacy.sha256").strip_edges()
	var store=Store.new(validator._snapshot.validate,dir)
	var readback:Dictionary=store.read()
	expect(readback.ok and not original_hash.is_empty() and FileAccess.get_sha256(path)==original_hash,label+" original bytes unchanged")
	validator.free()
	await process_frame
	if not readback.ok: return
	var saved:Dictionary=readback.state
	var n:=game(saved)
	await physics_frame
	await physics_frame
	if not n.load_result.ok:
		expect(false,label+" candidate rejected legal legacy save "+str(n.load_result.error))
		n.free()
		await process_frame
		return
	var after:Dictionary=n._snapshot.capture(n)
	var current:=observed(n,f)
	var safe:bool=current.clear and current.route_clear
	var idempotent:=false
	var control:bool=label.begins_with("safe_")
	expect(normalized(after,saved,f)==saved and n.world_audit().valid,label+" all unrelated state preserved")
	if control: expect(safe and after==saved,label+" unaffected save exact")
	if not safe: blocked.append(label)
	if require_safe:
		expect(safe,label+" safe physical resume")
		var travel:float=current.point.distance_to(f.point)
		expect(control or (travel>0.0 and travel<=180.0),label+" bounded local recovery")
		expect(n._snapshot.validate(after).ok,label+" recovered snapshot remains semantically valid")
		# Publish only to a NEW synthetic directory. Never overwrite the
		# original old file. A second resume must not relocate again.
		var updated_store=Store.new(n._snapshot.validate,dir+"-recovered")
		var written:Dictionary=updated_store.write(after)
		var updated:Dictionary=updated_store.read()
		expect(written.ok and updated.ok and updated.get("state",{})==after,label+" corrected disk parity")
		if updated.ok:
			n.free()
			await process_frame
			n=game(updated.state)
			await physics_frame
			await physics_frame
			idempotent=n.load_result.ok and n._snapshot.capture(n)==after
			expect(idempotent,label+" second resume exact and stationary")
			var reloaded:=observed(n,f)
			expect(reloaded.clear and reloaded.route_clear and reloaded.point==current.point,label+" second resume physically safe")
			if f.kind=="wolf_unloaded":
				n.player.position=current.point+Vector2(110,0)
				if await settle(n):
					var live:=observed(n,f)
					expect(live.actor_loaded and live.point==current.point and live.clear,label+" later native activation at recovered position")
	elif not control:
		# This phase is a reproducer, not a release acceptance gate.
		# Record the blocked body explicitly; no success claim for migration.
		expect(after==saved,label+" diagnostic records current unmodified resume")
	expect(FileAccess.get_sha256(path)==original_hash,label+" read-only original disk file")
	results.append({"case":label,"safe":safe,"point":[current.point.x,current.point.y],"actor_loaded":current.actor_loaded,"exact":after==saved,"distance_moved":current.point.distance_to(f.point),"idempotent":idempotent,"legacy_hash":original_hash})
	n.free()
	await process_frame

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var create:bool="--create-legacy-fixtures" in args
	var inspect:bool="--inspect-candidate-fixtures" in args
	var require_safe:bool="--require-safe" in args
	if create==inspect:
		quit(2)
		return
	# Packed scene names identify only the newly authored water. Old
	# terrain must not trigger a migration; the candidate has two tags.
	var geometry_probe:=game()
	expect(Routes._recovery_water.size()==(0 if create else 2),"exact recovery polygon tags")
	geometry_probe.free()
	await process_frame
	for f:Dictionary in fixtures():
		if create: await create_fixture(f)
		else: await inspect_fixture(f,require_safe)
	expect(results.size()==fixtures().size(),"all ten fixture records")
	print("CARLOS_BASIN_SAVE_COMPAT ",JSON.stringify({"phase":"legacy" if create else "candidate","checks":checks,"errors":errors,"results":results,"unsafe_cases":blocked,"release_gate_enforced":require_safe,"safe_resume_ready":inspect and blocked.is_empty() and errors.is_empty(),"method":"synthetic legal snapshots from old baked geometry, original disk bytes preserved; no personal saves"}))
	quit(0 if errors.is_empty() else 1)
