extends RefCounted
## Bounded local return detour. No global nav graph, cached steering, new
## save state or awareness of the player. The first real blocking shape
## supplies four conservative world-space corners. Use actual body sweeps
## for at most one/two corners, and choose shortest legal continuation.
## The same shape/goal/position yields the same next waypoint after load.
const CORNER_CLEARANCE := 1.0
const TERRAIN_SAMPLE := 12.0
const TIE_EPS := 0.01

static func _world_bounds(node: CollisionShape2D) -> Rect2:
	var local: Rect2=node.shape.get_rect()
	var corners: Array[Vector2]=[local.position,Vector2(local.end.x,local.position.y),local.end,Vector2(local.position.x,local.end.y)]
	var bounds:=Rect2(node.global_transform*corners[0],Vector2.ZERO)
	for point in corners: bounds=bounds.expand(node.global_transform*point)
	return bounds

static func _leg_clear(actor: CharacterBody2D,from: Vector2,to: Vector2,allowed: Callable) -> bool:
	# Bounds/loaded terrain checked along the entire hypothetical leg;
	# the actual body sweep prevents contact tunneling at any point.
	var motion:=to-from
	if not bool(allowed.call(to)): return false
	if motion.length_squared()<0.000001: return true
	var steps:=maxi(1,ceili(motion.length()/TERRAIN_SAMPLE))
	for i in range(1,steps):
		if not bool(allowed.call(from.lerp(to,float(i)/float(steps)))): return false
	var transform:=actor.global_transform
	transform.origin=from
	return not actor.test_move(transform,motion,null,actor.safe_margin,true)

static func waypoint(actor: CharacterBody2D,home: Vector2,radius: float,allowed: Callable) -> Vector2:
	var origin:=actor.global_position
	var hit:=KinematicCollision2D.new()
	if not actor.test_move(actor.global_transform,home-origin,hit,actor.safe_margin):
		return home
	var collider:=hit.get_collider() as CollisionObject2D
	if collider==null: return Vector2.INF
	var node:=collider.shape_owner_get_owner(collider.shape_find_owner(hit.get_collider_shape_index())) as CollisionShape2D
	if node==null or node.shape==null or node.shape is WorldBoundaryShape2D or node.shape is SeparationRayShape2D:
		return Vector2.INF
	var bounds:=_world_bounds(node).grow(radius+actor.safe_margin+CORNER_CLEARANCE)
	if not bounds.position.is_finite() or not bounds.end.is_finite(): return Vector2.INF
	var corners: Array[Vector2]=[bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)]
	var start_clear: Array[bool]=[false,false,false,false]
	var end_clear: Array[bool]=[false,false,false,false]
	for i in range(4):
		if not bool(allowed.call(corners[i])): continue
		start_clear[i]=_leg_clear(actor,origin,corners[i],allowed)
		end_clear[i]=_leg_clear(actor,corners[i],home,allowed)
	var best:=Vector2.INF
	var cost:=INF
	# Stable corner enumeration breaks symmetric ties. Re-evaluation only
	# chooses a shorter complete swept route, not an arbitrary side step.
	for i in range(4):
		if not start_clear[i] or origin.distance_to(corners[i])<=0.05: continue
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
	# No legal complete local route: caller can use a clear direct step,
	# otherwise rest. Do not alternate unproductive tangent directions.
	return best
