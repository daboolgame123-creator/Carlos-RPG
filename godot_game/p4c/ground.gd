extends Node2D
## Authored day/night terrain is baked offline. Only water crests redraw.
const POND:=Rect2(461,182,133,84)
const RIPPLES: Array[Vector3]=[
	Vector3(-32,-17,13),Vector3(12,-23,11),Vector3(27,-10,18),
	Vector3(-21,3,22),Vector3(6,14,16),Vector3(-39,19,10),Vector3(25,27,13),
]
var floor_art:=Sprite2D.new()
var water:=Node2D.new()
var day_texture: Texture2D
var night_texture: Texture2D
var age:=0.0
var night:=false

func _ready() -> void:
	day_texture=load("res://p4c/assets/ground-day.png")
	night_texture=load("res://p4c/assets/ground-night.png")
	floor_art.texture=day_texture
	floor_art.centered=false
	add_child(floor_art)
	add_child(water)
	water.draw.connect(paint_water)

static func path_center(y: float) -> float:
	return 319.0 + 21.0*sin((y-184.0)*0.014)

static func is_stone(p: Vector2) -> bool:
	return absf(p.x-path_center(p.y))<39.0 and absf(p.y-191.0)<27.0

static func shore_distance(p: Vector2) -> float:
	var offset:=p-POND.get_center()
	var angle:=offset.angle()
	return (offset/(POND.size/2)).length()/(1.0+0.032*sin(angle*5.0)+0.022*sin(angle*9.0))

func set_night(value: bool) -> void:
	night=value
	floor_art.texture=night_texture if night else day_texture
	# The night palette already includes its own ambient values.
	floor_art.modulate=Color(1.24,1.11,0.98) if night else Color.WHITE

func _process(delta: float) -> void:
	age+=delta
	water.queue_redraw()

func paint_water() -> void:
	var hue:=Color("#88a5b5") if night else Color("#95b7a8")
	for i in RIPPLES.size():
		var ribbon:=RIPPLES[i]
		var phase:=age*0.83+float(i)*1.83
		var local:=Vector2(ribbon.x+roundf(sin(phase)*5.0),ribbon.y+roundf(cos(phase*0.61)*2.0))
		var p:=POND.get_center()+local
		var width:=roundf(ribbon.z*(0.84+0.16*sin(phase)))
		hue.a=0.22+0.20*(0.5+0.5*cos(phase))
		water.draw_line(p,p+Vector2(width-1,0),hue,1.0)
		if i%3==0:
			water.draw_line(p+Vector2(3,1),p+Vector2(width-4,1),Color(hue,0.16),1.0)
