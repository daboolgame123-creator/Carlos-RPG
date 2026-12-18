extends Node2D
const Combo = preload("res://sword_combo.gd")
const IMPACT := Color("#fcd280")
const TEAL := Color("#91dfca")
var lab

func arc_points(origin: Vector2, aim: Vector2, reach: float, cone: float) -> PackedVector2Array:
	var half := acos(clampf(cone,-1.0,1.0))
	var points := PackedVector2Array()
	for i in range(33):
		points.append(origin + aim.rotated(lerpf(-half,half,i/32.0))*reach)
	return points

func _draw() -> void:
	if not is_instance_valid(lab.world):
		return
	var world = lab.world
	var actor = world.player
	var combat = world.combat
	var contact: Dictionary = lab.visual_contact()
	if lab.show_geometry and lab.show_hud:
		for target in [world.player,lab.dummy.actor,lab.wolf.actor]:
			if is_instance_valid(target) and target.hp > 0:
				var feet: CollisionShape2D = target.get_child(0)
				var radius: float = feet.shape.radius
				draw_arc(feet.global_position,radius,0,TAU,24,TEAL,1.0)
		# This is the mathematical candidate sector. Occlusion is still resolved
		# by the production environment ray, not by this drawn polygon.
		if contact.is_empty() and combat.sword_combo.active():
			var action: Dictionary = combat.sword_combo.state
			var profile: Dictionary = combat.weapon_profile(&"sword")
			var cone: float = 0.0 if action.move == Combo.FOCUS and action.version == 2 else profile.cone
			var center: Vector2 = actor.global_position
			var arc := arc_points(center,action.aim,profile.range,cone)
			var ink := Color("#f5ad52b3") if combat.sword_combo.phase() == &"windup" else Color("#d0d6d186")
			draw_polyline(arc,ink,1.0)
			draw_line(center,arc[0],ink)
			draw_line(center,arc[-1],ink)
	if contact.is_empty() or (not lab.use_c and not (lab.show_geometry and lab.show_hud)):
		return
	# Bright release, once. The same sector can hit several valid centres.
	var arc := arc_points(contact.origin,contact.aim,contact.reach,contact.cone)
	draw_polyline(arc,IMPACT,2.0)
	if lab.show_geometry and lab.show_hud:
		var fill := PackedVector2Array([contact.origin])
		fill.append_array(arc)
		draw_colored_polygon(fill,Color(0.97,0.59,0.22,0.19))
		for point in contact.points:
			draw_arc(point,5.0,0,TAU,16,IMPACT,1.0)
