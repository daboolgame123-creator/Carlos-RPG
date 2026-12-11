extends Node2D
## Visual adapter only. Reads authoritative actor clocks, never writes them.
var actor: CharacterBody2D
var sprite: Sprite2D
var enemy:=false
var native_faces_right:=true
var warning:=false
var foot_phase:=0.0
var frame_textures: Array[Texture2D]=[]

func configure(subject: CharacterBody2D,hostile: bool) -> void:
	actor=subject
	enemy=hostile
	native_faces_right=not hostile
	actor.add_child(self)
	actor.self_modulate=Color(1,1,1,0)
	sprite=Sprite2D.new()
	for row in range(2 if enemy else 0,4 if enemy else 2):
		for column in 4: frame_textures.append(load("res://p4c/assets/frame-%d-%d.png" % [row,column]))
	sprite.texture=frame_textures[0]
	sprite.offset=Vector2(0,-26)
	add_child(sprite)

func sync(delta: float) -> void:
	warning=enemy and actor._warn_time>0.0 and actor.hp>0
	var heading: Vector2=actor.facing
	var dir: float= -1.0 if heading.x<0 else 1.0
	sprite.flip_h=(dir<0) if native_faces_right else (dir>0)
	var walk: float=sin(actor.stride*TAU/24.0) if actor.moving else 0.0
	var lean: float=0.0
	var frame_index:=int(actor.stride/6.0)%4 if actor.moving else 0
	if warning:
		frame_index=5
		lean=-0.04*dir
	elif enemy and actor.swing>0:
		frame_index=6 if actor.swing>0.12 else 7
	elif not enemy and actor._combo_move>0:
		frame_index=5 if actor._combo_progress<0.40 else (6 if actor._combo_progress<0.68 else 7)
	sprite.texture=frame_textures[frame_index]
	if actor.dodging:
		lean=actor.roll_progress*TAU*dir
	sprite.rotation=lean
	sprite.position=Vector2(0,-absf(walk)*1.2)
	sprite.scale=Vector2(1.0,1.0-absf(walk)*0.025)
	if actor.hp<=0:
		sprite.rotation=PI/2
		sprite.position=Vector2(0,12)
		sprite.modulate=Color("#958779")
	else:
		sprite.modulate=Color("#ffbf87") if warning else (Color("#ffc8b8") if actor.flash>0 else Color.WHITE)
	queue_redraw()

func _draw() -> void:
	# A body-local, unshaded blade signal remains readable in both modes.
	if warning:
		var d: float= -1.0 if actor.facing.x<0 else 1.0
		draw_line(Vector2(d*9,-31),Vector2(d*13,-46),Color("#301e22"),4)
		draw_line(Vector2(d*9,-31),Vector2(d*13,-46),Color("#ffb36d"),2)
