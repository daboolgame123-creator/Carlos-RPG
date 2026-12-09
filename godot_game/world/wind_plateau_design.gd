extends "res://world/pixel_painter.gd"
## WORLD-02A1: original, deterministic art/geometry prototype. Not loaded
## by the live world. All coordinates local; no terrain elevation mechanic.
const SOUTH := Vector2i(700,546)
const EAST := Vector2i(1506,306)
const TOWER_VIEW := Vector2i(415,270)
const LOOKOUT := Vector2i(640,165)

static func main_route() -> PackedVector2Array:
	return PackedVector2Array([SOUTH,Vector2i(700,482),Vector2i(805,400),Vector2i(955,366),Vector2i(1105,306),EAST])

static func side_route() -> PackedVector2Array:
	return PackedVector2Array([Vector2i(805,400),Vector2i(665,393),Vector2i(510,330),TOWER_VIEW,Vector2i(485,286),Vector2i(510,210),LOOKOUT,Vector2i(860,182),Vector2i(985,235),Vector2i(1105,306)])

# Independent seeded fields: broad grass tones, tight mineral/leaf detail.
var _broad:=FastNoiseLite.new()
var _grain:=FastNoiseLite.new()

func paint() -> void:
	begin(771029,Color("#637f59"))
	_broad.seed=771029
	_broad.frequency=0.012
	_broad.fractal_octaves=3
	_grain.seed=91273
	_grain.frequency=0.093
	_grain.fractal_octaves=2
	_ground()
	_paths()
	# Rock silhouettes and their solid outlines share one source.
	_cliff([Vector2i(65,85),Vector2i(205,36),Vector2i(420,55),Vector2i(560,24),Vector2i(720,65),Vector2i(700,104),Vector2i(530,122),Vector2i(355,109),Vector2i(230,146),Vector2i(105,138)])
	_cliff([Vector2i(770,30),Vector2i(1055,30),Vector2i(1190,73),Vector2i(1220,126),Vector2i(1090,140),Vector2i(975,113),Vector2i(830,122),Vector2i(760,90)])
	_cliff([Vector2i(680,253),Vector2i(750,223),Vector2i(868,235),Vector2i(920,274),Vector2i(893,323),Vector2i(820,348),Vector2i(730,332),Vector2i(684,292)])
	_cliff([Vector2i(100,375),Vector2i(217,346),Vector2i(369,365),Vector2i(493,418),Vector2i(535,478),Vector2i(450,514),Vector2i(315,495),Vector2i(178,508),Vector2i(70,456)])
	_cliff([Vector2i(1150,414),Vector2i(1295,381),Vector2i(1410,409),Vector2i(1475,487),Vector2i(1440,544),Vector2i(1260,535),Vector2i(1160,495)])
	_tower(Vector2i(410,225))
	# Groups at the margins leave the path and landmark approaches clear.
	for pos: Vector2i in [Vector2i(82,230),Vector2i(145,252),Vector2i(220,215),Vector2i(260,300),Vector2i(92,318),Vector2i(558,245),Vector2i(583,287),Vector2i(960,158),Vector2i(1050,196),Vector2i(1240,205),Vector2i(1340,198),Vector2i(1435,246),Vector2i(590,510),Vector2i(812,526),Vector2i(992,478),Vector2i(1075,520),Vector2i(1090,425),Vector2i(125,550),Vector2i(350,549)]:
		_wind_tree(pos)
	for pos: Vector2i in [Vector2i(310,249),Vector2i(355,280),Vector2i(530,290),Vector2i(600,325),Vector2i(955,298),Vector2i(1180,255),Vector2i(1375,355),Vector2i(755,518),Vector2i(900,462),Vector2i(562,430),Vector2i(140,177)]:
		_boulder(pos,24)
	# Preview is deliberately sealed. The two road approaches are only
	# candidates; the adjacent old maps still have their original walls.
	_solid(Rect2i(0,0,SIZE.x,8))
	_solid(Rect2i(0,SIZE.y-8,SIZE.x,8))
	_solid(Rect2i(0,8,8,SIZE.y-16))
	_solid(Rect2i(SIZE.x-8,8,8,SIZE.y-16))
	_rect(0,0,SIZE.x,8,Color("#374a3d"))
	_rect(0,SIZE.y-8,SIZE.x,8,Color("#374a3d"))
	_rect(0,8,8,SIZE.y-16,Color("#374a3d"))
	_rect(SIZE.x-8,8,8,SIZE.y-16,Color("#374a3d"))

# Quantized clusters at native pixels, not blurred texture or white noise.
# Small adjacent patches share color, with quiet traversable ground and
# deliberate warmer highlights from the upper-left light direction.
func _tone(p: Vector2,scale:=1.0) -> float:
	return clampf(0.53+0.68*_broad.get_noise_2dv(p*scale)+0.28*_grain.get_noise_2dv(p*scale),0.0,0.999)

func _pick(colors: Array[Color],t: float) -> Color:
	return colors[clampi(int(t*float(colors.size())),0,colors.size()-1)]

func _ground() -> void:
	var palette: Array[Color]=[Color("#41634b"),Color("#4d7052"),Color("#587c56"),Color("#62855b"),Color("#6c8e5e"),Color("#789565"),Color("#879f6a"),Color("#98aa74")]
	for y in range(0,SIZE.y,2):
		for x in range(0,SIZE.x,2):
			var p:=Vector2(x,y)
			_rect(x,y,2,2,_pick(palette,_tone(p)))
	# Localized tiny grass tufts and flowers. No extra solids, uniform
	# scatter or tall foreground objects that obscure movement.
	for i in range(2700):
		var p:=Vector2i(_rng.randi_range(12,1522),_rng.randi_range(12,562))
		var t:=_tone(Vector2(p))
		if t<0.24 or (t<0.57 and i%3!=0): continue
		_tuft(p,i,t)

func _tuft(p: Vector2i,variant: int,t: float) -> void:
	var dark:=Color("#456b4e")
	var light:=Color("#96aa6e") if t>0.54 else Color("#75975f")
	var x:=p.x
	var y:=p.y
	_rect(x-2,y,5,1,dark)
	_rect(x-1,y-2,1,3,light)
	_rect(x+1,y-4,1,5,light)
	_rect(x+2,y-2,2,1,light)
	if variant%11==0:
		_rect(x,y-5,2,2,Color("#c5c9a0"))
	elif variant%17==0:
		_rect(x,y-4,2,2,Color("#d2b36f"))

func _paths() -> void:
	# Draw BOTH routes into one coverage mask before coloring. This avoids
	# dark tube-like outlines where the optional path meets the main road.
	var ground:=_paint
	_paint=Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
	_paint.fill(Color.BLACK)
	var main:=main_route()
	var side:=side_route()
	for stage in [0,1,2]:
		var trim:=float(stage)*4.0
		var marker:=Color(float(stage+1)/4.0,0,0,1)
		_path_band(main,22.0-trim,marker)
		_path_band(side,15.0-trim,marker)
	var mask:=_paint
	_paint=ground
	var soil: Array[Color]=[Color("#827955"),Color("#948762"),Color("#a69770"),Color("#b4a47b"),Color("#c3b48a"),Color("#cdbd94")]
	for y in range(10,SIZE.y-10):
		for x in range(10,SIZE.x-10):
			var band:=int(roundf(mask.get_pixel(x,y).r*4.0))
			if band==0: continue
			var p:=Vector2(x,y)
			var n:=_grain.get_noise_2dv(p)
			# Irregular vegetated edges, sparse gravel and shallow ruts.
			if band==1 and n<0.06: continue
			if band==2 and n< -0.34: continue
			var t:=clampf(_tone(p,1.45)-0.10+0.12*float(band),0.0,0.999)
			_paint.set_pixel(x,y,_pick(soil,t))
	# A few stone chips in the paths rather than a drawn center line.
	for route: PackedVector2Array in [main,side]:
		for i in range(route.size()-1):
			var a:=route[i]
			var b:=route[i+1]
			var normal:=(b-a).normalized().orthogonal()
			for j in range(maxi(1,int(a.distance_to(b)/9.0))):
				var p:=Vector2i(a.lerp(b,float(j)/maxf(1.0,a.distance_to(b)/9.0))+normal*_rng.randf_range(-5.0,5.0))
				_rect(p.x,p.y,_rng.randi_range(2,5),1,Color("#9e926d"))
				if j%5==0: _rect(p.x,p.y-1,2,1,Color("#d3c59d"))

func _path_band(route: PackedVector2Array,width: float,color: Color) -> void:
	for polygon in Geometry2D.offset_polyline(route,width,Geometry2D.JOIN_ROUND,Geometry2D.END_ROUND):
		var pixels: Array[Vector2i]=[]
		for p in polygon: pixels.append(Vector2i(p.round()))
		_poly(pixels,color)

# Art-only roughening of a silhouette. Original control vertices remain
# authoritative for the already-verified collision hull.
func _jagged(points: Array[Vector2i],step: float=13.0,amount: float=4.0) -> Array[Vector2i]:
	var center:=Vector2.ZERO
	for p in points: center+=Vector2(p)
	center/=float(points.size())
	var result: Array[Vector2i]=[]
	for i in range(points.size()):
		var a:=Vector2(points[i])
		var b:=Vector2(points[(i+1)%points.size()])
		var count:=maxi(1,ceili(a.distance_to(b)/step))
		for j in range(count):
			var p:=a.lerp(b,float(j)/count)
			if j>0: p+=(center-p).normalized()*_rng.randf_range(0.0,amount)
			result.append(Vector2i(p.round()))
	return result

# Recolor only the named polygon mask, preserving its silhouette. Uses
# short coherent strata and deliberately quantized pixel clusters.
func _stone_texture(points: Array[Vector2i],colors: Array[Color],marker: Color,vertical:=false) -> void:
	_poly(points,marker)
	var left:=SIZE.x
	var right:=0
	var top:=SIZE.y
	var bottom:=0
	for p in points:
		left=mini(left,p.x)
		right=maxi(right,p.x)
		top=mini(top,p.y)
		bottom=maxi(bottom,p.y)
	var exact:=Color8(roundi(marker.r*255),roundi(marker.g*255),roundi(marker.b*255),255)
	for y in range(maxi(0,top),mini(SIZE.y,bottom+1)):
		for x in range(maxi(0,left),mini(SIZE.x,right+1)):
			if _paint.get_pixel(x,y)!=exact: continue
			var p:=Vector2(x/2*2,y/2*2)
			var sample:=Vector2(p.x*1.7,p.y*0.40) if vertical else p
			var value:=clampf(_tone(sample,1.6)+0.13*_grain.get_noise_2dv(p*2.2),0.0,0.999)
			_paint.set_pixel(x,y,_pick(colors,value))

func _cliff(outline: Array[Vector2i]) -> void:
	var cap: Array[Vector2i]=[]
	for p in outline: cap.append(p-Vector2i(0,18))
	# Retain the previous physics hull EXACTLY.
	var hull_points:=PackedVector2Array(outline)
	hull_points.append_array(PackedVector2Array(cap))
	var hull:=Geometry2D.convex_hull(hull_points)
	if hull.size()>1 and hull[0]==hull[-1]: hull.remove_at(hull.size()-1)
	polygon_solids.append(hull)
	var rough:=_jagged(outline)
	var upper: Array[Vector2i]=[]
	for p in rough: upper.append(p-Vector2i(0,18))
	# Cast shadow in two short tonal bands, not one black polygon.
	for band in [2,1]:
		var shadow: Array[Vector2i]=[]
		for p in rough: shadow.append(p+Vector2i(3+band*3,3+band*3))
		_poly(shadow,Color("#486d53") if band==2 else Color("#3b5848"))
	_poly(rough,Color("#434d48"))
	var face_colors: Array[Color]=[Color("#384541"),Color("#49564e"),Color("#58665a"),Color("#697568"),Color("#7d8572"),Color("#929483")]
	# Exposed rock, broken planar facets, long cracks and small ledges.
	for i in range(rough.size()):
		var a:=rough[i]
		var b:=rough[(i+1)%rough.size()]
		var top_a:=upper[i]
		var top_b:=upper[(i+1)%upper.size()]
		_stone_texture([a,b,top_b,top_a],face_colors,Color("#d90195"),true)
		var middle:=Vector2i(Vector2(a).lerp(Vector2(b),0.45))
		var mid_top:=middle-Vector2i(0,18)
		var inset:=_rng.randi_range(2,6)
		_poly([top_a+Vector2i(0,1),mid_top+Vector2i(0,1),middle-Vector2i(inset,6),a-Vector2i(0,4)],Color("#69766a") if a.x>b.x else Color("#58675b"))
		# Broken, tapering crevice inside the face; no repeated fence stripes.
		if Vector2(a).distance_to(Vector2(b))>9.0 and a.x>b.x and i%3!=0:
			_line(mid_top+Vector2i(1,4),middle-Vector2i(3,2),Color("#35463f"))
			_rect(mid_top.x+2,mid_top.y+6,2,3,Color("#919a83"))
	# Green stone caps with weathering, turf and exposed patches.
	var top_colors: Array[Color]=[Color("#526a51"),Color("#607b55"),Color("#6d895e"),Color("#7d9665"),Color("#8ca16e"),Color("#a1ad7d")]
	_stone_texture(upper,top_colors,Color("#d90196"))
	var poly:=PackedVector2Array(upper)
	var bounds:=Rect2(Vector2(upper[0]),Vector2.ZERO)
	for p in upper: bounds=bounds.expand(Vector2(p))
	for i in range(int(bounds.get_area()/145.0)):
		var p:=Vector2i(_rng.randi_range(int(bounds.position.x),int(bounds.end.x)),_rng.randi_range(int(bounds.position.y),int(bounds.end.y)))
		if p.x<8 or p.y<8 or p.x>SIZE.x-8 or p.y>SIZE.y-8: continue
		if not Geometry2D.is_point_in_polygon(Vector2(p),poly): continue
		if i%7==0: _rect(p.x,p.y,_rng.randi_range(2,6),2,Color("#999d89"))
		else: _tuft(p,i,_tone(Vector2(p)))
	for i in range(upper.size()):
		var a:=upper[i]
		var b:=upper[(i+1)%upper.size()]
		if a.x<b.x: _line(a,b,Color("#a1aa84"))
		elif i%2==0: _line(a,b,Color("#84936f"))
		# Short scattered talus pieces next to visible face.
		if rough[i].x>rough[(i+1)%rough.size()].x and i%5==0:
			var p:=rough[i]+Vector2i(2,4)
			_rect(p.x,p.y,5,2,Color("#788375"))
			_rect(p.x+1,p.y,3,1,Color("#a2a48e"))

func _line(a: Vector2i,b: Vector2i,color: Color,width:=1) -> void:
	var steps:=maxi(1,ceili(Vector2(a).distance_to(Vector2(b))))
	for i in range(steps+1):
		var p:=Vector2i(Vector2(a).lerp(Vector2(b),float(i)/steps).round())
		_rect(p.x,p.y,width,width,color)

func _ellipse(center: Vector2i,radius: Vector2i,color: Color) -> void:
	for dy in range(-radius.y,radius.y+1):
		var t:=float(dy)/maxf(1.0,float(radius.y))
		var half:=roundi(float(radius.x)*sqrt(maxf(0.0,1.0-t*t)))
		_rect(center.x-half,center.y+dy,half*2+1,1,color)

func _arc_point(center: Vector2i,rx: float,ry: float,angle: float) -> Vector2i:
	return center+Vector2i(Vector2(cos(angle)*rx,sin(angle)*ry).round())

func _tower(base: Vector2i) -> void:
	var x:=base.x
	var y:=base.y
	_ellipse(base+Vector2i(13,9),Vector2i(52,17),Color("#48644e"))
	_ellipse(base+Vector2i(11,7),Vector2i(46,15),Color("#3b5045"))
	_ellipse(base,Vector2i(38,15),Color("#535d56"))
	_ellipse(base-Vector2i(0,4),Vector2i(35,13),Color("#858b7b"))
	# Individual irregular masonry stones on a curved cylinder. Courses
	# bow downward at the near face; left-lit edges, dark right flank.
	_rect(x-30,y-79,60,76,Color("#4d5650"))
	for row in range(11):
		var yy:=y-79+row*7
		var cursor: int=-30
		while cursor<30:
			var w:=mini(_rng.randi_range(6,13),30-cursor)
			var curve:=roundi(4.0*sqrt(maxf(0.0,1.0-pow(float(cursor+w/2)/31.0,2.0))))
			var lum:=clampf(0.70-0.009*float(cursor)+_rng.randf_range(-0.13,0.12),0.25,0.95)
			var stone:=Color("#626c63").lerp(Color("#bbb9a2"),lum)
			_rect(x+cursor+1,yy+curve,w-1,6,stone)
			_rect(x+cursor+1,yy+curve,w-1,1,stone.lightened(0.18))
			_rect(x+cursor+w-1,yy+curve+2,1,4,stone.darkened(0.19))
			if w>8 and row%3==0: _rect(x+cursor+3,yy+curve+3,3,1,stone.darkened(0.13))
			cursor+=w
	# Elliptical hollow rim, broken crenels and shaded inner masonry.
	var rim:=Vector2i(x,y-78)
	_ellipse(rim,Vector2i(35,17),Color("#616b62"))
	_ellipse(rim-Vector2i(0,2),Vector2i(33,16),Color("#a8ac98"))
	_ellipse(rim,Vector2i(23,11),Color("#2f403c"))
	_ellipse(rim+Vector2i(0,4),Vector2i(20,6),Color("#253430"))
	for i in range(15):
		var a:=float(i)*TAU/15.0
		var b:=float(i+1)*TAU/15.0-0.045
		var stone:=Color("#999e8d").lerp(Color("#c1c2ad"),0.5+0.5*cos(a+PI*0.75))
		var p1:=_arc_point(rim,33.0,16.0,a)
		var p2:=_arc_point(rim,33.0,16.0,b)
		var p3:=_arc_point(rim,23.0,11.0,b)
		var p4:=_arc_point(rim,23.0,11.0,a)
		_poly([p1,p2,p3,p4],stone)
		if i in [0,2,5,8,10,12]:
			var height:=_rng.randi_range(4,9)
			_poly([p1,p2,p2-Vector2i(0,height),p1-Vector2i(0,height)],stone.darkened(0.19))
			_poly([p1-Vector2i(0,height),p2-Vector2i(0,height),p3-Vector2i(0,height),p4-Vector2i(0,height)],stone.lightened(0.10))
	# Narrow arrow slit and a sealed, weathered arched doorway.
	_rect(x-3,y-52,7,16,Color("#4b554e"))
	_rect(x-1,y-51,3,13,Color("#263530"))
	_rect(x-3,y-36,8,2,Color("#a5aa94"))
	_ellipse(Vector2i(x,y-23),Vector2i(10,7),Color("#626d61"))
	_ellipse(Vector2i(x,y-22),Vector2i(7,5),Color("#303d35"))
	_rect(x-7,y-23,15,22,Color("#3e4940"))
	for plank in range(-5,7,3):
		_rect(x+plank,y-22,2,20,Color("#62634f"))
	_rect(x-7,y-10,15,2,Color("#a09b79"))
	_rect(x-10,y-1,21,3,Color("#9fa58e"))
	for i in range(4):
		var w:=28+i*4
		_rect(x-w/2,y+4+i*4,w,3,Color("#989f8b"))
		_rect(x-w/2,y+7+i*4,w,1,Color("#59675b"))
		_rect(x-w/2+5,y+4+i*4,1,3,Color("#727d6e"))
	# Ivy follows the left edge and mortar, with tiny moss clusters.
	for i in range(85):
		var yy:=y-_rng.randi_range(4,68)
		var dx:=_rng.randi_range(-27,-15) if i<54 else _rng.randi_range(13,26)
		var w:=_rng.randi_range(2,5)
		_rect(x+dx,yy,w,2,Color("#587952"))
		_rect(x+dx,yy,w-1,1,Color("#91a775"))
	_solid(Rect2i(x-36,y-96,72,105))
	for dx in [-48,45]: _boulder(base+Vector2i(dx,15),15)

func _wind_tree(base: Vector2i) -> void:
	var x:=base.x
	var y:=base.y
	var autumn:=_rng.randf()<0.23
	var dark:=Color("#485b3d") if autumn else Color("#304f41")
	var middle:=Color("#929654") if autumn else Color("#557a50")
	var bright:=Color("#d0bd73") if autumn else Color("#91a96a")
	_ellipse(base+Vector2i(17,3),Vector2i(27,10),Color("#4b6b50"))
	_ellipse(base+Vector2i(10,3),Vector2i(19,6),Color("#3b5948"))
	_rect(x-4,y-29,8,34,Color("#534b3d"))
	_rect(x-3,y-28,3,31,Color("#928269"))
	_line(base+Vector2i(-1,-10),base+Vector2i(-13,-35),Color("#77684e"),2)
	_line(base+Vector2i(2,-13),base+Vector2i(12,-34),Color("#635c47"),2)
	# Back-to-front irregular overlapping lobes; pixels are clustered,
	# with a single directional light instead of separate hexagons.
	var lobes: Array[Vector3i]=[]
	for i in range(8):
		lobes.append(Vector3i(x+_rng.randi_range(-20,20),y-38+_rng.randi_range(-14,9),_rng.randi_range(11,20)))
	lobes.sort_custom(func(a: Vector3i,b: Vector3i) -> bool: return a.y<b.y)
	for lobe in lobes:
		_leaf_cluster(Vector2i(lobe.x,lobe.y),lobe.z,dark,middle,bright)
	_solid(Rect2i(x-8,y-15,16,21))

func _leaf_cluster(center: Vector2i,radius: int,dark: Color,middle: Color,bright: Color) -> void:
	var palette: Array[Color]=[dark,dark.lerp(middle,0.50),middle,middle.lerp(bright,0.42),bright]
	for dy in range(-radius,radius+1,2):
		for dx in range(-radius,radius+1,2):
			var p:=center+Vector2i(dx,dy)
			var rel:=Vector2(float(dx)/float(radius),float(dy)/float(radius))
			var n:=_grain.get_noise_2dv(Vector2(p)*2.8)
			if rel.length_squared()>0.84+n*0.40: continue
			var lighting:=clampf(0.57-0.25*rel.x-0.29*rel.y+n*0.28,0.0,0.999)
			if rel.length_squared()>0.72: lighting*=0.55
			_rect(p.x,p.y,2,2,_pick(palette,lighting))

# Improved stone art with precisely the inherited collider rectangle.
func _boulder(base: Vector2i,width: int) -> void:
	var x:=base.x
	var y:=base.y
	var half:=width>>1
	_ellipse(base+Vector2i(3,3),Vector2i(half+2,5),Color("#4c6950"))
	var shape: Array[Vector2i]=[Vector2i(x-half,y+3),Vector2i(x-half+3,y-6),Vector2i(x-4,y-12),Vector2i(x+half-6,y-12),Vector2i(x+half,y-5),Vector2i(x+half,y+4)]
	_poly(shape,Color("#4d5c54"))
	_poly([shape[1],shape[2],shape[3],Vector2i(x+2,y-4),Vector2i(x-half+2,y)],Color("#919b88"))
	_poly([shape[3],shape[4],shape[5],Vector2i(x+2,y-4)],Color("#6b7d70"))
	_rect(x-half+4,y-6,5,1,Color("#b1b8a0"))
	_rect(x+1,y-3,3,2,Color("#617b58"))
	_solid(Rect2i(x-half+2,y-6,width-4,10))


# Baked product variant, not the sealed art preview. Neighbor images
# are the authoritative edge profiles; copy their exact boundary pixels.
# Interior obstacles are identical to the verified preview.
static func connected_main_route() -> PackedVector2Array:
	var route:=main_route()
	route.insert(0,Vector2(700,SIZE.y))
	route.append(Vector2(SIZE.x,306))
	return route

func paint_connected(oak: Image,willow: Image) -> void:
	paint()
	# Last four solids are the preview's sealed N/S/W/E border walls.
	for i in range(4): solids.pop_back()
	_solid(Rect2i(0,0,SIZE.x,8))
	_solid(Rect2i(0,SIZE.y-8,682,8))
	_solid(Rect2i(718,SIZE.y-8,SIZE.x-718,8))
	_solid(Rect2i(0,8,8,SIZE.y-16))
	_solid(Rect2i(SIZE.x-8,8,8,264))
	_solid(Rect2i(SIZE.x-8,340,8,SIZE.y-8-340))
	# Gradual approach to each edge, widening at the east road. Copy
	# the full outer seam, including closed wall and both corner pixels.
	for y in range(SIZE.y-40,SIZE.y):
		var blend:=smoothstep(float(SIZE.y-40),float(SIZE.y-1),float(y))
		for x in range(678,722):
			var edge:=oak.get_pixel(x,0)
			# Outside the opening, keep the low verge near the actual wall.
			if x<682 or x>=718:
				if y>=SIZE.y-8: _paint.set_pixel(x,y,edge)
			else:
				var current:=_paint.get_pixel(x,y)
				if y>=SIZE.y-10: current=edge
				_paint.set_pixel(x,y,current.lerp(edge,blend))
	for x in range(SIZE.x-46,SIZE.x):
		var blend:=smoothstep(float(SIZE.x-46),float(SIZE.x-1),float(x))
		for y in range(268,344):
			var edge:=willow.get_pixel(0,y)
			if y<272 or y>=340:
				if x>=SIZE.x-8: _paint.set_pixel(x,y,edge)
			else:
				var current:=_paint.get_pixel(x,y)
				if x>=SIZE.x-10: current=edge
				_paint.set_pixel(x,y,current.lerp(edge,blend))
	for x in range(SIZE.x): _paint.set_pixel(x,SIZE.y-1,oak.get_pixel(x,0))
	for y in range(SIZE.y): _paint.set_pixel(SIZE.x-1,y,willow.get_pixel(0,y))
