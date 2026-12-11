extends SceneTree
## Offline source for the painted terrain and authored key-pose atlas.
const Ground=preload("res://p4c/ground.gd")
const ASSETS:="res://p4c/assets/"
const INK:=Color("#28272b")
const STEEL:=Color("#acb7b0")
const LEATHER:=Color("#51443a")
const SKIN:=Color("#b38968")
const HAIR:=Color("#4e392e")
const POSES: Array[Array]=[
	# Hips, shoulder, head, rear knee/boot, lead knee/boot, hand, blade tip, cloak hem.
	[Vector2(27,33),Vector2(35,23),Vector2(41,20),Vector2(23,43),Vector2(17,51),Vector2(39,39),Vector2(40,51),Vector2(43,37),Vector2(24,44),Vector2(12,41)],
	[Vector2(23,28),Vector2(37,32),Vector2(43,36),Vector2(28,17),Vector2(36,25),Vector2(36,22),Vector2(42,30),Vector2(36,43),Vector2(17,37),Vector2(16,44)],
	[Vector2(34,25),Vector2(24,37),Vector2(18,43),Vector2(39,19),Vector2(46,28),Vector2(45,28),Vector2(41,40),Vector2(30,46),Vector2(48,45),Vector2(27,49)],
	[Vector2(34,35),Vector2(25,26),Vector2(23,21),Vector2(20,44),Vector2(17,51),Vector2(43,41),Vector2(41,51),Vector2(36,46),Vector2(53,44),Vector2(16,34)],
	[Vector2(31,30),Vector2(35,18),Vector2(39,13),Vector2(25,42),Vector2(21,51),Vector2(39,39),Vector2(42,51),Vector2(42,39),Vector2(52,51),Vector2(15,39)],
	[Vector2(28,35),Vector2(24,23),Vector2(21,16),Vector2(25,45),Vector2(16,51),Vector2(37,41),Vector2(40,51),Vector2(34,41),Vector2(52,49),Vector2(14,44)],
	[Vector2(29,43),Vector2(16,42),Vector2(9,42),Vector2(36,37),Vector2(47,44),Vector2(37,46),Vector2(48,50),Vector2(28,49),Vector2(49,53),Vector2(18,50)],
]

func _initialize() -> void:
	var ok:=paint_terrain()
	ok=paint_poses() and ok
	print("P4C2_BAKE ", "ground/day+night and two pose palettes" if ok else "FAILED")
	quit(0 if ok else 1)

func noise_field(frequency: float,seed_value: int) -> FastNoiseLite:
	var noise:=FastNoiseLite.new()
	noise.frequency=frequency
	noise.seed=seed_value
	noise.fractal_octaves=2
	return noise

func paint_terrain() -> bool:
	var day:=Image.create(640,360,false,Image.FORMAT_RGB8)
	var night:=Image.create(640,360,false,Image.FORMAT_RGB8)
	var broad:=noise_field(0.018,421101)
	var grain:=noise_field(0.21,61309)
	var tiles: Array[Image]=[]
	for index in 4:
		var source: Texture2D=load(ASSETS+"tile-%d.png" % index)
		var tile:=source.get_image()
		tile.resize(32,32,Image.INTERPOLATE_LANCZOS)
		tiles.append(tile)
	var day_base: Array[Color]=[Color("#50583c"),Color("#81735c"),Color("#8b8977"),Color("#375f64"),Color("#657763")]
	var night_base: Array[Color]=[Color("#283d47"),Color("#485260"),Color("#596373"),Color("#203e55"),Color("#375765")]
	for y in day.get_height():
		for x in day.get_width():
			var p:=Vector2(x,y)
			var shape:=broad.get_noise_2d(x,y)
			var small:=grain.get_noise_2d(x,y)
			var path:=absf(x-Ground.path_center(y))-(25.0+10.0*sin(float(y)*0.009))
			var spur:=absf(y-(249.0+sin((x-330.0)*0.019)*7.0))-9.0
			if x>311 and x<480: path=minf(path,spur+(x-330.0)*0.032)
			var dirt:=1.0-smoothstep(-3.0,2.0,path+shape*9.0+small*6.0)
			var radial:=Ground.shore_distance(p)+small*0.032
			var kind:=0
			var facet:=0.0
			if Ground.is_stone(p) and dirt>0.8:
				# Staggered flagstones only across the threshold. Dark joins
				# and the upper edges define the planes on the ground.
				var row:=floori((y+5.0)/7.0)
				var block:=posmod(x+row*7+roundi(shape*3.0),17)
				if small+0.45-0.3*absf(x-Ground.path_center(y))/36.0>0.0:
					kind=2
					facet=-0.23 if block<2 or (y+5)%7==6 else (0.12 if (y+5)%7==0 else 0.0)
			if radial<1.035:
				var shallows:=0.90+0.036*sin(x*0.067)+shape*0.045
				kind=4 if radial>shallows else 3
				facet=-0.2 if radial>1.005 else (0.10 if radial>shallows+0.024 and radial<shallows+0.047 else 0.0)
			var detail:=tiles[mini(3,kind if kind!=0 else (1 if dirt>0.65 else 0))].get_pixel(x%32,y%32).get_luminance()-0.34
			if kind>=3: detail=0.0
			var shift:=shape*0.24+small*0.16+detail*0.31+facet
			if kind==3:
				shift+=0.08*sin(x*0.045+y*0.14)+0.06*sin(y*0.42+shape*3.0)
			var day_hue:=day_base[0].lerp(day_base[1],dirt) if kind==0 else day_base[kind]
			var moon_hue:=night_base[0].lerp(night_base[1],dirt) if kind==0 else night_base[kind]
			var clearing:=maxf(0.0,1.0-p.distance_to(Vector2(331,107))/323.0)
			day.set_pixel(x,y,day_hue*(1.0+shift))
			night.set_pixel(x,y,moon_hue*(0.84+clearing*0.39+shift*0.75))
	var rng:=RandomNumberGenerator.new()
	rng.seed=31091
	for i in 760:
		var x:=rng.randi_range(5,634)
		var y:=rng.randi_range(5,355)
		var p:=Vector2(x,y)
		if absf(x-Ground.path_center(y))<40 or Ground.shore_distance(p)<1.04: continue
		if x>311 and x<480 and absf(y-249)<19: continue
		if broad.get_noise_2d(x,y)<-0.08: continue
		var tuft:=PackedVector2Array([p,p+Vector2(-2,-4),p+Vector2(1,-2),p+Vector2(4,-5),p+Vector2(3,0)])
		fill(day,tuft,day.get_pixel(x,y).lightened(0.089))
		fill(night,tuft,night.get_pixel(x,y).lightened(0.044))
	return day.save_png(ASSETS+"ground-day.png")==OK and night.save_png(ASSETS+"ground-night.png")==OK

func paint_poses() -> bool:
	var atlas:=Image.create(64*POSES.size(),64*2,false,Image.FORMAT_RGBA8)
	for row in 2:
		var cloth:=Color("#3e6269") if row==0 else Color("#91513d")
		var mantle:=Color("#665448") if row==0 else Color("#765645")
		for column in POSES.size():
			var frame:=Image.create(64,64,false,Image.FORMAT_RGBA8)
			paint_pose(frame,PackedVector2Array(POSES[column]),cloth,mantle)
			atlas.blit_rect(frame,Rect2i(0,0,64,64),Vector2i(column*64,row*64))
	return atlas.save_png(ASSETS+"key-poses.png")==OK

func paint_pose(img: Image,p: PackedVector2Array,cloth: Color,mantle: Color) -> void:
	var hip:=p[0]
	var shoulder:=p[1]
	var head:=p[2]
	var hand:=p[7]
	var lower:=hip-shoulder
	var width:=lower.orthogonal().normalized()
	var elbow:=shoulder.lerp(hand,0.54)-width*4.0
	fill(img,PackedVector2Array([shoulder+width*7,shoulder-width*6,p[9]+Vector2(-3,-2),p[9]+Vector2(2,3),hip+width*7]),INK)
	fill(img,PackedVector2Array([shoulder+width*5,shoulder-width*5,p[9]+Vector2(-1,0),p[9]+Vector2(2,1),hip+width*5]),mantle)
	segment(img,shoulder,p[9],1.0,0.4,mantle.lightened(0.17))
	segment(img,shoulder+width*3,p[9]+Vector2(3,-2),0.7,0.4,mantle.darkened(0.32))
	segment(img,shoulder-width*2,p[9]+Vector2(5,0),0.6,0.4,mantle.lightened(0.09))
	limb(img,hip,p[3],p[4],cloth.darkened(0.47))
	limb(img,hip+width*3.0,p[5],p[6],cloth.darkened(0.30))
	segment(img,shoulder,hip,8.0,6.0,INK)
	segment(img,shoulder,hip,6.9,5.0,cloth)
	segment(img,shoulder+width*3,hip+width*2,2.0,0.9,cloth.lightened(0.20))
	segment(img,shoulder-width*2,hip-width*3,1.0,0.4,cloth.darkened(0.25))
	segment(img,hip-width*5,hip+width*5,1.7,1.7,LEATHER.lightened(0.14))
	segment(img,shoulder,head,5.5,5.6,INK)
	segment(img,shoulder.lerp(head,0.55),head,5.0,4.8,HAIR)
	var face_axis:=(head-shoulder).normalized()
	segment(img,head+face_axis.orthogonal()*2.3,head+face_axis*2.4,2.1,2.1,SKIN)
	segment(img,head-face_axis.orthogonal()*2.8,head+face_axis*3.0,1.0,1.4,HAIR.lightened(0.24))
	segment(img,head+face_axis.orthogonal()*2.1,head+face_axis*1.4,0.5,0.55,SKIN.lightened(0.22))
	segment(img,shoulder,elbow,4.2,3.3,INK)
	segment(img,shoulder,elbow,3.2,2.4,cloth.lightened(0.17))
	segment(img,elbow,hand,3.3,2.7,INK)
	segment(img,elbow,hand,2.4,1.7,LEATHER.lightened(0.2))
	var blade_axis:=(p[8]-hand).normalized()
	var guard:=hand+blade_axis*3.2
	segment(img,guard-blade_axis*4.0,p[8],2.0,0.8,INK)
	segment(img,guard,p[8],1.3,0.25,STEEL)
	var cross:=blade_axis.orthogonal()*3
	segment(img,guard-cross,guard+cross,1.0,1.0,STEEL.darkened(0.24))
	segment(img,hand-blade_axis,hand+blade_axis,2.1,2.1,SKIN)

func limb(img: Image,hip: Vector2,knee: Vector2,boot: Vector2,tone: Color) -> void:
	segment(img,hip,knee,5.4,4.3,INK)
	segment(img,hip,knee,4.3,3.4,tone)
	segment(img,knee,boot,3.8,3.4,INK)
	segment(img,knee,boot,2.7,2.7,LEATHER)
	segment(img,knee,knee.lerp(boot,0.45),2.7,2.0,LEATHER.lightened(0.17))
	var band:=(boot-knee).normalized().orthogonal()*2.7
	var buckle:=knee.lerp(boot,0.56)
	segment(img,buckle-band,buckle+band,0.6,0.5,LEATHER.lightened(0.26))
	segment(img,boot+Vector2(-2,-2),boot+Vector2(3,0),2.2,1.8,LEATHER.lightened(0.08))

func segment(img: Image,a: Vector2,b: Vector2,wa: float,wb: float,color: Color) -> void:
	var side:=(b-a).normalized().orthogonal()
	fill(img,PackedVector2Array([a-side*wa,a+side*wa,b+side*wb,b-side*wb]),color)

func fill(img: Image,polygon: PackedVector2Array,color: Color) -> void:
	var bound:=Rect2(polygon[0],Vector2.ZERO)
	for point in polygon: bound=bound.expand(point)
	for y in range(maxi(0,floori(bound.position.y)),mini(img.get_height(),ceili(bound.end.y)+1)):
		for x in range(maxi(0,floori(bound.position.x)),mini(img.get_width(),ceili(bound.end.x)+1)):
			if Geometry2D.is_point_in_polygon(Vector2(x+0.5,y+0.5),polygon):
				img.set_pixel(x,y,color)
