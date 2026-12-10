extends "res://world/verify_wind_connections.gd"
## Cross-geometry compatibility proof. Generate legal, synthetic saves
## with the old baked terrain, then read those SAME disk bytes after baking.
## Diagnostic mode deliberately reports unsafe cases rather than silently
## treating a valid save as a safe resume. The release gate must use
## --require-safe after a targeted relocation policy is implemented.
const TerrainResume=preload("res://terrain_resume.gd")
const NORTH=Vector2(2236,-40)
const SOUTH=Vector2(2336,640)
const SAFE=Vector2(850,307)
const WOLF_ID=&"wolf_hollow"
const CROWD_HORSE=Vector2(2320,623)
const CROWD_WOLF=Vector2(2354,622)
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
		{"name":"foot_north_rim","kind":"foot","point":Vector2(2211,-83)},
		{"name":"mounted_south_rim","kind":"mounted","point":Vector2(2338,685)},
		{"name":"safe_south_rim_control","kind":"foot","point":Vector2(2338,692)},
		{"name":"crowd_foot_horse_wolf","kind":"crowd","point":SOUTH},
		{"name":"crowd_rider_wolf","kind":"crowd_mounted","point":SOUTH},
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

func body(n: Node,id: String,point: Vector2,expected: Vector2,radius: float,loaded: bool) -> Dictionary:
	return {"id":id,"point":point,"expected":expected,"radius":radius,"clear":terrain_clear(n,point,radius),"route_clear":Routes.segment_clear(point,point,radius),"actor_loaded":loaded}

func observed(n: Node,fixture: Dictionary) -> Dictionary:
	var kind:String=fixture.kind
	var bodies:Array[Dictionary]=[]
	var crowd:bool=kind.begins_with("crowd")
	if not kind.begins_with("horse_") and not kind.begins_with("wolf_"):
		bodies.append(body(n,"player",n.player.position,fixture.point,10.0 if n.player.mounted else 7.0,false))
	if kind.begins_with("horse_") or kind=="crowd":
		bodies.append(body(n,"horse",n.mount.state.position,CROWD_HORSE if crowd else fixture.point,Routes.RADIUS,false))
	if kind.begins_with("wolf_") or crowd:
		var t:=wolf(n)
		var loaded:=is_instance_valid(t.actor)
		var point:Vector2=t.actor.position if loaded else t.position
		bodies.append(body(n,"wolf",point,CROWD_WOLF if crowd else fixture.point,8.0,loaded))
	var clear:=true
	var route_clear:=true
	var pairs_clear:=true
	var original:=true
	for i in range(bodies.size()):
		var item:=bodies[i]
		clear=clear and item.clear
		route_clear=route_clear and item.route_clear
		original=original and item.point==item.expected
		for j in range(i):
			var other:=bodies[j]
			pairs_clear=pairs_clear and item.point.distance_to(other.point)>item.radius+other.radius
	var main:=bodies[0]
	return {"point":main.point,"clear":clear,"route_clear":route_clear,"actor_loaded":main.actor_loaded,"bodies":bodies,"pairs_clear":pairs_clear,"original_positions":original}

func body_report(observation: Dictionary) -> Array[Dictionary]:
	var report:Array[Dictionary]=[]
	for item:Dictionary in observation.bodies:
		report.append({"id":item.id,"point":[item.point.x,item.point.y],"moved":item.point.distance_to(item.expected),"clear":item.clear and item.route_clear,"actor_loaded":item.actor_loaded})
	return report

func prepare(n: Node,f: Dictionary) -> bool:
	var kind:String=f.kind
	var point:Vector2=f.point
	var crowd:bool=kind.begins_with("crowd")
	if kind=="mounted" or kind.begins_with("horse_") or crowd:
		if not buy_horse(n): return false
		if kind=="mounted" or kind=="crowd_mounted":
			if not n.mount.toggle(): return false
		else:
			n.mount.state.position=CROWD_HORSE if crowd else point
			if kind=="horse_follow" and not n.mount.set_following(true): return false
	if kind.begins_with("wolf_") or crowd:
		n.player.position=point if crowd else Vector2(2226,602)
		if not await settle(n): return false
		var t:=wolf(n)
		if t.is_empty() or not is_instance_valid(t.actor): return false
		t.actor.position=CROWD_WOLF if crowd else point
		t.actor.velocity=Vector2.ZERO
		t.actor.reset_physics_interpolation()
		t.position=t.actor.position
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
	expect(live.original_positions and live.clear and live.route_clear and live.pairs_clear,label+" genuinely clear on old geometry and mutually separate")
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
		results.append({"case":label,"position":[f.point.x,f.point.y],"clear":live.clear,"bodies":body_report(live),"hash":hash})
	n.free()
	await process_frame

func normalized(after: Dictionary,before: Dictionary,f: Dictionary) -> Dictionary:
	# Allow only the affected body's position to differ in a future
	# relocation fix. All ownership, HP, XP, generation, time, resources,
	# other actor positions, combat state and undiscovered data must match.
	var result:=after.duplicate(true)
	var kind:String=f.kind
	var crowd:bool=kind.begins_with("crowd")
	if kind in ["foot","mounted"] or crowd:
		result.player.position=before.player.position
	if kind=="mounted" or kind.begins_with("horse_") or crowd:
		result.extensions[&"mount"].position=before.extensions[&"mount"].position
	if kind.begins_with("wolf_") or crowd:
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
	if not readback.ok:
		validator.free()
		await process_frame
		return
	var saved:Dictionary=readback.state
	var original_copy:=saved.duplicate(true)
	var control:bool=label.begins_with("safe_")
	var expected_moves:int=0 if control else (3 if f.kind=="crowd" else (2 if f.kind=="crowd_mounted" else 1))
	var measured:Array[float]=[]
	var prediction:Dictionary={}
	if require_safe:
		for i in range(3):
			var started:=Time.get_ticks_usec()
			var trial:=TerrainResume.recover(saved,validator.stream.definitions)
			measured.append((Time.get_ticks_usec()-started)/1000.0)
			expect(trial.ok and trial.get("moves",-1)==expected_moves,label+" exact affected body count")
			if i==0: prediction=trial
			else: expect(trial==prediction,label+" deterministic recovery")
		expect(saved==original_copy,label+" source dictionary untouched")
	validator.free()
	await process_frame
	var resume_start:=Time.get_ticks_usec()
	var n:=game(saved)
	var resume_ms:float=(Time.get_ticks_usec()-resume_start)/1000.0
	await physics_frame
	await physics_frame
	if not n.load_result.ok:
		expect(false,label+" candidate rejected legal legacy save "+str(n.load_result.error))
		n.free()
		await process_frame
		return
	var after:Dictionary=n._snapshot.capture(n)
	var current:=observed(n,f)
	var safe:bool=current.clear and current.route_clear and current.pairs_clear
	var idempotent:=false
	expect(normalized(after,saved,f)==saved and n.world_audit().valid,label+" all unrelated state preserved")
	if control: expect(safe and after==saved,label+" unaffected save exact")
	if not safe: blocked.append(label)
	if require_safe:
		expect(safe,label+" safe physical resume")
		expect(prediction.ok and prediction.state==after,label+" runtime matches pure recovery")
		for item:Dictionary in current.bodies:
			var travel:float=item.point.distance_to(item.expected)
			expect((travel==0.0 if control else travel>0.0 and travel<=180.0),label+" bounded local recovery "+item.id)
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
			expect(reloaded.clear and reloaded.route_clear and reloaded.pairs_clear and body_report(reloaded)==body_report(current),label+" second resume physically safe")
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
	results.append({"case":label,"safe":safe,"point":[current.point.x,current.point.y],"actor_loaded":current.actor_loaded,"exact":after==saved,"distance_moved":current.point.distance_to(f.point),"idempotent":idempotent,"bodies":body_report(current),"recovery_ms_samples":measured,"scene_resume_ms":resume_ms,"legacy_hash":original_hash})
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
	expect(results.size()==fixtures().size(),"all fixture records")
	print("CARLOS_BASIN_SAVE_COMPAT ",JSON.stringify({"phase":"legacy" if create else "candidate","checks":checks,"errors":errors,"results":results,"unsafe_cases":blocked,"release_gate_enforced":require_safe,"safe_resume_ready":inspect and blocked.is_empty() and errors.is_empty(),"method":"synthetic legal snapshots from old baked geometry, original disk bytes preserved; no personal saves"}))
	quit(0 if errors.is_empty() else 1)
