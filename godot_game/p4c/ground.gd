extends Node2D
## Baked deterministic original ground; animated water on a separate draw list.
var water:=Node2D.new()
var age:=0.0
const POND:=Rect2(461,182,133,84)

func _ready() -> void:
	var image:=Image.create(640,360,false,Image.FORMAT_RGB8)
	var rng:=RandomNumberGenerator.new()
	rng.seed=421101
	var tiles: Array[Image]=[]
	for i in 4:
		var texture: Texture2D=load("res://p4c/assets/tile-%d.png" % i)
		tiles.append(texture.get_image())
	for y in 360:
		for x in 640:
			var edge:=41.0+sin(y*0.23)*2+sin(y*0.065)*3
			var path:=absf(float(x)-305.0-sin(float(y)*0.014)*32.0)<edge or (y>234+sin(x*0.1)*3 and y<272+sin(x*0.07)*3 and x>290 and x<490)
			var cobble:=y>95 and y<223 and absf(x-322)<42+sin(y*0.2)*2
			var type:=2 if cobble else (1 if path else 0)
			var radial: float=((Vector2(x,y)-POND.get_center())/(POND.size/2)).length()
			var angle: float=(Vector2(x,y)-POND.get_center()).angle()
			radial/=1.0+0.055*sin(angle*7.0)+0.020*sin(angle*13.0)
			if radial<0.94: type=3
			elif radial<1.04: type=1
			var color:=tiles[type].get_pixel(x%96,y%96)
			# Ground contrast is quieter than the silhouettes, without changing art hue.
			if type==0: color=color.darkened(0.15)
			image.set_pixel(x,y,color)
	var ground:=Sprite2D.new()
	ground.texture=ImageTexture.create_from_image(image)
	ground.centered=false
	add_child(ground)
	# Texture clusters are baked once, without thousands of canvas primitives.
	add_child(water)
	water.draw.connect(paint_water)

func _process(delta: float) -> void:
	age+=delta
	water.queue_redraw()

func paint_water() -> void:
	var center:=POND.get_center()
	var shape:=PackedVector2Array()
	for i in 48:
		var a:=TAU*i/48.0
		shape.append(center+Vector2(cos(a)*(POND.size.x/2+sin(a*7)*3),sin(a)*POND.size.y/2))
	# The stream-bed texture was baked below; only moving crests redraw.
	for j in 20:
		var x:=center.x+sin(float(j)*9.7)*49
		var y:=center.y+sin(float(j)*4.2)*28
		var width:=4+int(sin(age*1.6+j)*3)
		water.draw_line(Vector2(x,y),Vector2(x+width,y),Color("#7dabab"),1)
