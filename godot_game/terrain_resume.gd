extends RefCounted
## Resume-only relocation for tagged water and authored footprints.
## Input has already passed Snapshot.validate. Never mutate caller data,
## never advance the simulation, never change ownership or reward ledgers.
const Routes=preload("res://horse_routes.gd")
const Combat=preload("res://combat.gd")

static func recover(source: Dictionary,regions: Array, art_terrain: Combat.ArtTerrain = null) -> Dictionary:
	if art_terrain == null and Routes._recovery_water.is_empty() and Routes._authored_obstacles.is_empty():
		return {"ok":true,"state":source,"moves":0}
	var state:=source.duplicate(true)
	var blocked := Callable() if art_terrain == null else art_terrain.placement_blocked
	var entries:Array[Dictionary]=[]
	var mount:Dictionary=state.extensions.get(&"mount",{})
	var mounted:bool=mount.get("mounted",false)
	entries.append({"id":"player","record":state.player,"radius":10.0 if mounted else 7.0,"blocks":true,"threat":false})
	if not mounted and mount.get("owner",&"oak")==&"player":
		entries.append({"id":"horse","record":mount,"radius":Routes.RADIUS,"blocks":true,"threat":false})
	var threats:Array=state.combat.threats.duplicate()
	if state.extensions.has(&"lifecycle"):
		threats.append_array(state.extensions[&"lifecycle"].extra)
	for record:Dictionary in threats:
		entries.append({"id":str(record.id),"record":record,"radius":float(Combat.SPECIES[record.kind].radius),"blocks":record.hp>0 or record.loot,"threat":true})
	var moves:=0
	for entry:Dictionary in entries:
		var record:Dictionary=entry.record
		var start:Vector2=record.position
		var radius:float=entry.radius
		var needs_recovery: bool = blocked.call(start, radius) if blocked.is_valid() else Routes.recovery_required(start, radius)
		if not needs_recovery: continue
		var bounds:=Rect2()
		for region in regions:
			if region.bounds.has_point(start):
				bounds=region.bounds
				break
		if not bounds.has_area(): return {"ok":false,"error":"SNAPSHOT_TERRAIN_RECOVERY_REGION_INVALID"}
		var permitted:=func(point: Vector2) -> bool:
			if blocked.is_valid() and art_terrain.contains(start) and not art_terrain.clear_walk(start, point):
				return false
			if entry.threat:
				var probe:=record.duplicate(false)
				probe.position=point
				var projected := art_terrain.bounds if art_terrain != null and probe.region == art_terrain.region_id else Rect2()
				if not Combat.valid_threat_position(probe, projected): return false
			# Existing overlaps in an unaffected save are left untouched.
			# A relocated body must not create a new overlap.
			for other:Dictionary in entries:
				if other.id==entry.id or not other.blocks: continue
				var gap:float=radius+float(other.radius)+0.15
				if point.distance_squared_to(other.record.position)<gap*gap: return false
			return true
		var region_blocked := blocked if blocked.is_valid() and art_terrain.contains(start) else Callable()
		var safe:=Routes.recovery_position(start,radius,bounds,permitted,region_blocked)
		if not safe.is_finite(): return {"ok":false,"error":"SNAPSHOT_TERRAIN_RECOVERY_NO_SAFE_POINT"}
		record.position=safe
		if entry.threat:
			if not record.pose.is_empty(): record.pose.position=safe
		elif entry.id=="player" and mounted:
			mount.position=safe
		moves+=1
	var drop: Dictionary = state.extensions.get(&"journey", {}).get("drop", {})
	if not drop.is_empty() and (blocked.call(drop.point, 7.0) if blocked.is_valid() else Routes.authored_recovery_required(drop.point, 7.0)):
		for region in regions:
			if not region.bounds.has_point(drop.point):
				continue
			var region_blocked := blocked if blocked.is_valid() and art_terrain.contains(drop.point) else Callable()
			var safe := Routes.recovery_position(drop.point, 7.0, region.bounds, func(_point: Vector2) -> bool: return true, region_blocked)
			if not safe.is_finite():
				return {"ok":false,"error":"SNAPSHOT_TERRAIN_RECOVERY_NO_SAFE_POINT"}
			drop.point = safe
			moves += 1
			break
	# Leave all other fields exactly as recorded; even the existing motion
	# and combat clocks survive the relocation. The next normal physics
	# step obeys the same collision geometry as any ordinary movement.
	return {"ok":true,"state":state if moves>0 else source,"moves":moves}
