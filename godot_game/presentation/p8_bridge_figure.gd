extends RefCounted
## Native-pixel body underlay for the P8B sample. Collision, feet, drawn
## weapon/hand origins and all attack/roll timing stay in Actor/CombatPose.
static func paint(a: Node2D, phase: int, lift: int, cloth: Color, face: Color, ink: Color, light: Color, support_hand: bool) -> void:
	var leather := Color("#554438")
	var wool := Color("#343c46")
	var boot := Color("#292925")
	# The far leg is cooler and lower contrast; the contact pixel is not
	# moved with upper-body sway. Each boot is tied to the old stride phase.
	a.draw_rect(Rect2(-4,-9,3,7+phase),wool.darkened(0.19))
	a.draw_rect(Rect2(1,-9,4,7-phase),wool)
	a.draw_rect(Rect2(2,-8,1,5-phase),wool.lightened(0.19))
	a.draw_rect(Rect2(-5,-3+phase,4,3),boot)
	a.draw_rect(Rect2(1,-3-phase,5,3),boot)
	a.draw_rect(Rect2(2,-3-phase,3,1),leather)
	var shape := PackedVector2Array([Vector2(-7,-22),Vector2(-2,-24),Vector2(4,-23),Vector2(7,-19),
		Vector2(5,-13),Vector2(4,-8),Vector2(-5,-8),Vector2(-7,-15)])
	for i in range(shape.size()): shape[i].y -= lift
	a.draw_colored_polygon(shape,ink)
	a.draw_rect(Rect2(-4,-21-lift,8,12),cloth)
	a.draw_rect(Rect2(2,-20-lift,3,10),cloth.darkened(0.18))
	a.draw_rect(Rect2(-3,-20-lift,1,8),light.darkened(0.19))
	a.draw_rect(Rect2(-6,-20-lift,3,7),cloth.darkened(0.16))
	a.draw_rect(Rect2(-7,-15-lift,2,5),cloth.darkened(0.22))
	a.draw_rect(Rect2(-6,-11-lift,2,2),face.darkened(0.18))
	if support_hand: a.draw_rect(Rect2(5,-17-lift,2,8),cloth.darkened(0.17))
	a.draw_rect(Rect2(-5,-11-lift,10,2),leather)
	a.draw_rect(Rect2(-1,-11-lift,2,1),Color("#b49b6e"))
	var px := 1 if a.facing.x>0.4 else -1 if a.facing.x< -0.4 else 0
	a.draw_rect(Rect2(-4+px,-30-lift,8,7),ink)
	a.draw_rect(Rect2(-3+px,-30-lift,6,5),face.darkened(0.20) if a.facing.y< -0.55 else face)
	a.draw_rect(Rect2(-3+px,-30-lift,6,2),Color("#573f36"))
	a.draw_rect(Rect2(-2+px,-31-lift,4,1),Color("#705447"))
	if a.facing.y< -0.55: a.draw_rect(Rect2(-3+px,-27-lift,6,3),Color("#543d38"))
	else:
		a.draw_rect(Rect2(-2+px,-27-lift,1,1),leather)
		a.draw_rect(Rect2(1+px,-27-lift,1,1),leather)
		a.draw_rect(Rect2(px,-26-lift,1,1),face.lightened(0.20))
	a.draw_rect(Rect2(-4,-23-lift,8,1),Color("#864849"))
	a.draw_rect(Rect2(2,-23-lift,2,3),Color("#704047"))
