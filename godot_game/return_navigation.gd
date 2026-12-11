extends RefCounted
## Deterministic local swept return routing, no global graph or save state.
## One obstacle first (P5B). Only on failure inspect one additional actual
## static blocker; four corners of their combined conservative bounds.
## Moving bodies are never treated as permanent terrain.
const CORNER_CLEARANCE := 1.0
const TERRAIN_SAMPLE := 12.0
const TIE_EPS := 0.01

static func _world_bounds(node: CollisionShape2D) -> Rect2:
	var local: Rect2=node.shape.get_rect()
	var corners: Array[Vector2]=[local.position,Vector2(local.end.x,local.position.y),local.end,Vector2(local.position.x,local.end.y)]
	var bounds:=Rect2(node.global_transform*corners[0],Vector2.ZERO)
	for point in corners: bounds=bounds.expand(node.global_transform*point)
	return bounds

static func segment_allowed(from: Vector2,to: Vector2,allowed: Callable) -> bool:
	if not bool(allowed.call(from)) or not bool(allowed.call(to)): return false
	var steps:=maxi(1,ceili(from.distance_to(to)/TERRAIN_SAMPLE))
	for i in range(1,steps):
		if not bool(allowed.call(from.lerp(to,float(i)/float(steps)))): return false
	return true

static func _leg_clear(actor: CharacterBody2D,from: Vector2,to: Vector2,allowed: Callable) -> bool:
	var motion:=to-from
	if not segment_allowed(from,to,allowed): return false
	if motion.length_squared()<0.000001: return true
	var transform:=actor.global_transform
	transform.origin=from
	return not actor.test_move(transform,motion,null,actor.safe_margin,true)

static func _hit_shape(hit: KinematicCollision2D) -> CollisionShape2D:
	var collider:=hit.get_collider() as CollisionObject2D
	if collider==null: return null
	var node:=collider.shape_owner_get_owner(collider.shape_find_owner(hit.get_collider_shape_index())) as CollisionShape2D
	if node==null or node.shape==null or node.shape is WorldBoundaryShape2D or node.shape is SeparationRayShape2D: return null
	return node

static func _first_shape(actor: CharacterBody2D,from: Vector2,to: Vector2) -> CollisionShape2D:
	var tr:=actor.global_transform
	tr.origin=from
	var hit:=KinematicCollision2D.new()
	if not actor.test_move(tr,to-from,hit,actor.safe_margin,true): return null
	return _hit_shape(hit)

static func _corners(bounds: Rect2) -> Array[Vector2]:
	return [bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)]

static func _around(actor: CharacterBody2D,home: Vector2,bounds: Rect2,allowed: Callable,prefer_side: bool) -> Vector2:
	var origin:=actor.global_position
	var corners:=_corners(bounds)
	var start_clear: Array[bool]=[false,false,false,false]
	var end_clear: Array[bool]=[false,false,false,false]
	for i in range(4):
		if not bool(allowed.call(corners[i])): continue
		start_clear[i]=_leg_clear(actor,origin,corners[i],allowed)
		end_clear[i]=_leg_clear(actor,corners[i],home,allowed)
	var best:=Vector2.INF
	var cost:=INF
	var heading:=origin.direction_to(home)
	# Opposing movers prefer their respective right side; terrain retains
	# the old shortest-path tie order. If preferred side is not legal,
	# the other side remains available. No change to committed attacks.
	for pass_index in range(2 if prefer_side else 1):
		for i in range(4):
			if not start_clear[i] or origin.distance_to(corners[i])<=0.05: continue
			if prefer_side and pass_index==0 and heading.cross(corners[i]-origin)<-TIE_EPS: continue
			var prefix:=origin.distance_to(corners[i])
			if end_clear[i]:
				var total:=prefix+corners[i].distance_to(home)
				if total<cost-TIE_EPS:
					cost=total
					best=corners[i]
			for j in range(4):
				if i==j or not end_clear[j]: continue
				var total:=prefix+corners[i].distance_to(corners[j])+corners[j].distance_to(home)
				if total>=cost-TIE_EPS: continue
				if not _leg_clear(actor,corners[i],corners[j],allowed): continue
				cost=total
				best=corners[i]
		if best.is_finite(): return best
	return best

static func waypoint(actor: CharacterBody2D,home: Vector2,radius: float,allowed: Callable) -> Vector2:
	var origin:=actor.global_position
	var hit:=KinematicCollision2D.new()
	if not actor.test_move(actor.global_transform,home-origin,hit,actor.safe_margin):
		# Direct path must obey the same allowed contract as detours.
		return home if segment_allowed(origin,home,allowed) else Vector2.INF
	var node:=_hit_shape(hit)
	if node==null: return Vector2.INF
	var clearance:=radius+actor.safe_margin+CORNER_CLEARANCE
	var bounds:=_world_bounds(node).grow(clearance)
	if not bounds.position.is_finite() or not bounds.end.is_finite(): return Vector2.INF
	var collider:=hit.get_collider() as CollisionObject2D
	var moving: bool=(collider.collision_layer&4)!=0
	var best:=_around(actor,home,bounds,allowed,moving)
	if best.is_finite() or moving or (collider.collision_layer&1)==0: return best
	# A proven single-obstacle failure can hide a second solid shape.
	# Inspect only the four candidate legs to home/start, select the first
	# distinct static blocker, and try one conservative combined detour.
	# This bounds work and avoids constructing an entire world graph.
	for corner in _corners(bounds):
		if not bool(allowed.call(corner)): continue
		for leg in [[corner,home],[origin,corner]]:
			var other:=_first_shape(actor,leg[0],leg[1])
			if other==null or other==node: continue
			var body:=other.get_parent() as CollisionObject2D
			if body==null or (body.collision_layer&1)==0 or (body.collision_layer&4)!=0: continue
			var merged:=bounds.merge(_world_bounds(other).grow(clearance))
			if not merged.position.is_finite() or not merged.end.is_finite(): return Vector2.INF
			return _around(actor,home,merged,allowed,false)
	# No complete legal local route; caller can wait or take a legal short
	# direct step. No arbitrary lateral oscillation or body teleport.
	return Vector2.INF
