extends Control
## Presentation only. The little chase is not a real player, threat or timer.
var _elapsed:=0.0
var _animation_frame:=0
var _last_step_usec:=0
var _started_usec:=0
var drawn_pose:=-1
var _title: Label

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_STOP
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	_title=Label.new()
	add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_title.offset_left=-240
	_title.offset_right=240
	_title.offset_top=66
	_title.offset_bottom=98
	_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_title.text_direction=Control.TEXT_DIRECTION_RTL
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(["Tahoma","Noto Sans Arabic","Segoe UI","DejaVu Sans"])
	_title.add_theme_font_override("font",font)
	_title.add_theme_font_size_override("font_size",14)
	_title.add_theme_color_override("font_color",Color("#f0d998"))
	_title.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hide()
	set_process(true)

func begin(enter: bool) -> void:
	_elapsed=0.0
	_animation_frame=0
	drawn_pose=-1
	_started_usec=Time.get_ticks_usec()
	_last_step_usec=_started_usec
	_title.text="جاري دخول كهف الصخر…" if enter else "جاري العودة إلى الطريق…"
	show()
	queue_redraw()

# Real presented work boundaries also advance the pose. Even a cached
# resource crosses multiple distinct frames. The game owns the one-second
# visible minimum without blocking this animation.
func next_stage() -> void:
	_animation_frame=(_animation_frame+1)%4
	_last_step_usec=Time.get_ticks_usec()
	queue_redraw()

func _process(_delta: float) -> void:
	if not visible: return
	var now:=Time.get_ticks_usec()
	_elapsed=float(now-_started_usec)/1000000.0
	if now-_last_step_usec>=111111:
		_animation_frame=(_animation_frame+1)%4
		_last_step_usec=now
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#172522"))
	var center:=size*0.5
	var band:=Rect2(center+Vector2(-190,-61),Vector2(380,114))
	draw_rect(band,Color("#24362f"))
	draw_rect(band,Color("#6b7058"),false,1)
	var scroll:=int(fmod(_elapsed*96.0,32.0))
	for i in range(11):
		var x:=band.position.x+12.0+i*32.0-scroll
		if x>band.position.x+6 and x<band.end.x-8:
			draw_rect(Rect2(Vector2(x,center.y+31.0),Vector2(8,3)),Color("#62705b"))
	var phase:=_animation_frame
	drawn_pose=phase
	var bounce:=float(phase%2)*2.0
	# Two pixel silhouettes in the existing muted palette. Running limbs
	# and weapon distinguish Carlos from the fleeing green goblin.
	_runner(center+Vector2(-72,27-bounce),phase,false)
	_runner(center+Vector2(76+sin(_elapsed*3.0)*8.0,27-bounce),(phase+2)%4,true)
	for i in 3:
		var color:=Color("#c2ad73") if i==int(floor(_elapsed*4.0))%3 else Color("#4e604d")
		draw_rect(Rect2(center+Vector2(-15+12*i,106),Vector2(6,3)),color)

func _runner(point: Vector2, phase: int, goblin: bool) -> void:
	var cloth:=Color("#71896a") if goblin else Color("#516d8b")
	var skin:=Color("#8ca66c") if goblin else Color("#efbc89")
	var dark:=Color("#222933")
	var stride: int=[-4,0,4,0][phase]
	draw_set_transform(point.round(),0.0,Vector2(2,2))
	draw_rect(Rect2(-9,-2,20,3),Color("#13192389"))
	draw_rect(Rect2(-6,-21,13,14),dark)
	draw_rect(Rect2(-5,-20,10,11),cloth)
	draw_rect(Rect2(-5,-29,12,10),dark)
	draw_rect(Rect2(-4,-28,10,8),skin)
	draw_rect(Rect2(4,-25,2,2),dark)
	if goblin:
		draw_rect(Rect2(-8,-26,4,4),skin)
		draw_rect(Rect2(7,-26,3,3),skin)
	else:
		draw_rect(Rect2(-6,-30,13,3),Color("#5c3042"))
		draw_rect(Rect2(-4,-18,9,2),Color("#9fc0c1"))
	draw_rect(Rect2(-4+stride,-8,4,7),dark)
	draw_rect(Rect2(1-stride,-8,4,6),Color("#3c474f"))
	draw_rect(Rect2(-4+stride,-2,6,2),dark)
	draw_rect(Rect2(1-stride,-3,6,2),dark)
	draw_rect(Rect2(-7,-17+stride/2.0,4,8),cloth.darkened(0.2))
	draw_rect(Rect2(4,-16-stride/2.0,7,4),skin)
	if not goblin:
		# A clear carried blade, not a hit or damage animation.
		draw_line(Vector2(10,-15-stride/2.0),Vector2(22,-23-stride/2.0),Color("#e3e6da"),3)
		draw_line(Vector2(9,-18-stride/2.0),Vector2(13,-12-stride/2.0),Color("#ba9764"),2)
	else:
		draw_rect(Rect2(-10,-17,5,8),Color("#795840"))
	draw_set_transform(Vector2.ZERO)
