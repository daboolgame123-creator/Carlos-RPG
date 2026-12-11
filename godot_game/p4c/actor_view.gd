extends Node2D
## Reads the native actor clocks and grounded movement. Only presentation changes.
const KEY_POSES=preload("res://p4c/assets/key-poses.png")
const HERO_FEET: Array[Vector2]=[
	Vector2(34,53),Vector2(33,53),Vector2(35,53),Vector2(33,52),
	Vector2(29,54),Vector2(29,54),Vector2(30,53),Vector2(29,54),
]
const RAIDER_FEET: Array[Vector2]=[
	Vector2(27,53),Vector2(29,52),Vector2(25,52),Vector2(28,50),
	Vector2(30,53),Vector2(29,54),Vector2(28,54),Vector2(30,54),
]
const WALK: Array[int]=[0,1,2,3]
var actor: CharacterBody2D
var sprite:=Sprite2D.new()
var enemy:=false
var facing_left:=false
var warning:=false
var night:=false
var light_at:=Vector2.ZERO
var last_position:=Vector2.ZERO
var gait_distance:=0.0
var falling_time:=0.0
var pose_index:=4
var key_pose:=-1
var frame_textures: Array[Texture2D]=[]
var pose_textures: Array[Texture2D]=[]

func configure(subject: CharacterBody2D,hostile: bool) -> void:
	actor=subject
	enemy=hostile
	facing_left=hostile
	actor.add_child(self)
	# self_modulate hides native debug ink on the parent. Child sprites and
	# damage numbers remain fully opaque where their art is opaque.
	actor.self_modulate=Color(1,1,1,0)
	var material_override:=CanvasItemMaterial.new()
	material_override.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material=material_override
	sprite.use_parent_material=true
	for row in range(2 if enemy else 0,4 if enemy else 2):
		for column in 4:
			frame_textures.append(load("res://p4c/assets/frame-%d-%d.png" % [row,column]))
	for column in 7:
		var frame:=AtlasTexture.new()
		frame.atlas=KEY_POSES
		frame.region=Rect2(column*64,64 if enemy else 0,64,64)
		frame.filter_clip=true
		pose_textures.append(frame)
	add_child(sprite)
	reset_motion()
	sync()

func reset_motion() -> void:
	last_position=actor.global_position
	gait_distance=0.0
	falling_time=0.0

func set_light(dark: bool,point: Vector2) -> void:
	night=dark
	light_at=point
	grade()

func sync(delta: float=0.0,traveled: float=-1.0,running: bool=false,roll_direction: Vector2=Vector2.ZERO,roll_phase: float=0.0) -> void:
	var actual:=last_position.distance_to(actor.global_position) if traveled<0.0 else traveled
	last_position=actor.global_position
	warning=enemy and actor._warn_time>0.0 and actor.hp>0
	var heading: Vector2=actor.facing if roll_direction.is_zero_approx() else roll_direction
	# Left/right three-quarter views share their authored foot and hand positions.
	# Retain side on a purely vertical heading rather than flicker around x=0.
	if absf(heading.x)>0.02: facing_left=heading.x<0.0
	pose_index=4
	key_pose=-1
	if actor.hp<=0:
		falling_time+=delta
		key_pose=5 if falling_time<0.12 else 6
	elif not roll_direction.is_zero_approx():
		key_pose=mini(int(roll_phase*5.0),4)
		gait_distance=0.0
	elif warning:
		pose_index=5
	elif enemy and actor.swing>0:
		pose_index=6 if actor.swing>0.12 else 7
	elif not enemy and actor._combo_move>0:
		pose_index=5 if actor._combo_progress<0.40 else (6 if actor._combo_progress<0.68 else 7)
	elif actor.moving and actual>0.01:
		var cycle:=37.0 if running else 26.0
		gait_distance=fposmod(gait_distance+actual,cycle)
		pose_index=WALK[mini(int(gait_distance/cycle*4.0),3)]
	else:
		gait_distance=0.0
	if actor.hp>0: falling_time=0.0
	if key_pose<0:
		sprite.texture=frame_textures[pose_index]
		sprite.flip_h=facing_left!=enemy
		var foot:=RAIDER_FEET[pose_index] if enemy else HERO_FEET[pose_index]
		sprite.offset=Vector2((28.0-foot.x)*(-1.0 if sprite.flip_h else 1.0),28.0-foot.y)
	else:
		sprite.texture=pose_textures[key_pose]
		sprite.flip_h=facing_left
		sprite.offset=Vector2(0,-21)
	sprite.rotation=0.0
	grade()
	queue_redraw()

func grade() -> void:
	var palette:=Color(1.08,1.11,1.12)
	if night:
		var warmth:=0.60*(1.0-smoothstep(0.0,84.0,actor.global_position.distance_to(light_at)))
		palette=Color(0.78,0.91,1.09).lerp(Color(1.29,1.05,0.81),warmth)
	if warning: palette*=Color(1.22,1.09,0.84)
	elif actor.flash>0: palette*=Color(1.15,0.88,0.82)
	sprite.modulate=palette

func _draw() -> void:
	# Ground contact remains at the physical origin during every body pose.
	var extent:=Vector2(15,5) if key_pose==6 else Vector2(12,4)
	for i in 2:
		var points:=PackedVector2Array()
		for step in 16:
			var angle:=TAU*step/16.0
			points.append(Vector2(cos(angle),sin(angle))*(extent-Vector2(i*3,i)))
		draw_colored_polygon(points,Color(0.035,0.048,0.067,0.26))
