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

func paint() -> void:
	begin(771029,Color("#637f59"))
	# Coherent clusters, not a uniform random carpet. Reserve a quiet
	# lighter corridor for travel and darker vegetation near obstacles.
	for i in range(180):
		var p:=Vector2i(_rng.randi_range(18,1518),_rng.randi_range(18,558))
		var w:=_rng.randi_range(14,74)
		var h:=_rng.randi_range(6,26)
		var shade:=Color("#6c895d").lerp(Color("#526d50"),_rng.randf())
		_poly([p+Vector2i(-w,-h/2),p+Vector2i(-w/2,-h),p+Vector2i(w/2,-h),p+Vector2i(w,0),p+Vector2i(w/2,h),p+Vector2i(-w/2,h)],shade)
	for i in range(3200):
		var x:=_rng.randi_range(12,1523)
		var y:=_rng.randi_range(12,563)
		var c:=Color("#8da56d") if i%4==0 else Color("#52734e")
		_rect(x,y,_rng.randi_range(1,4),1,c)
		if i%9==0: _rect(x+1,y-2,1,3,c)
	# Paths are visually continuous, with muted granular edges.
	_paint_path(main_route(),18,Color("#b4aa7e"))
	_paint_path(side_route(),11,Color("#9b9a72"))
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

func _paint_path(route: PackedVector2Array,width: int,color: Color) -> void:
	for margin in [4,0]:
		var outlines:=Geometry2D.offset_polyline(route,float(width+int(margin)),Geometry2D.JOIN_ROUND,Geometry2D.END_ROUND)
		for outline in outlines:
			var pts: Array[Vector2i]=[]
			for p in outline: pts.append(Vector2i(p.round()))
			_poly(pts,color.darkened(0.23) if margin>0 else color)
	for i in range(route.size()-1):
		var a:=route[i]
		var b:=route[i+1]
		var side:=(b-a).normalized().orthogonal()
		for j in range(maxi(1,int(a.distance_to(b)/5.0))):
			var p:=Vector2i(a.lerp(b,float(j)/maxf(1.0,a.distance_to(b)/5.0))+side*_rng.randf_range(-width+3,width-3))
			_rect(p.x,p.y,_rng.randi_range(2,5),1,color.lightened(0.13) if j%3==0 else color.darkened(0.12))

func _cliff(outline: Array[Vector2i]) -> void:
	# An elevated silhouette with a lit mossy cap and dark exposed face.
	# The entire drawn mass is solid in this first 2D prototype.
	var shadow: Array[Vector2i]=[]
	var cap: Array[Vector2i]=[]
	for p in outline:
		shadow.append(p+Vector2i(5,7))
		cap.append(p-Vector2i(0,18))
	_poly(shadow,Color("#43594b"))
	_poly(outline,Color("#4a504b"))
	for i in range(outline.size()):
		var a:=outline[i]
		var b:=outline[(i+1)%outline.size()]
		_poly([a,b,b-Vector2i(0,18),a-Vector2i(0,18)],Color("#676b62") if i%3==0 else Color("#555e55"))
		for j in range(1,maxi(1,int(Vector2(a).distance_to(Vector2(b))/13.0))):
			var p:=Vector2i(Vector2(a).lerp(Vector2(b),float(j)/maxf(1.0,Vector2(a).distance_to(Vector2(b))/13.0)))
			_rect(p.x,p.y-12,2,11,Color("#424e48"))
			_rect(p.x+2,p.y-14,3,7,Color("#8b8e79"))
	_poly(cap,Color("#77896a"))
	var center:=Vector2.ZERO
	for p in cap: center+=Vector2(p)
	center/=float(cap.size())
	var inset: Array[Vector2i]=[]
	for p in cap: inset.append(Vector2i(Vector2(p).lerp(center,0.08)))
	_poly(inset,Color("#6d895e"))
	# Conservative solid hull includes the cap, not its soft shadow.
	var hull_points:=PackedVector2Array(outline)
	hull_points.append_array(PackedVector2Array(cap))
	var hull:=Geometry2D.convex_hull(hull_points)
	if hull.size()>1 and hull[0]==hull[-1]: hull.remove_at(hull.size()-1)
	polygon_solids.append(hull)

func _tower(base: Vector2i) -> void:
	var x:=base.x
	var y:=base.y
	_poly([Vector2i(x-51,y+2),Vector2i(x-32,y-15),Vector2i(x+43,y-15),Vector2i(x+63,y+12),Vector2i(x+41,y+23),Vector2i(x-30,y+18)],Color("#46584c"))
	# Broad stone plinth, cylindrical wall in three tones, broken rim.
	_poly([Vector2i(x-37,y-7),Vector2i(x-27,y-18),Vector2i(x+27,y-18),Vector2i(x+37,y-7),Vector2i(x+29,y+8),Vector2i(x-28,y+8)],Color("#555b54"))
	_rect(x-30,y-78,60,73,Color("#4b514c"))
	_rect(x-27,y-78,21,70,Color("#9d9d88"))
	_rect(x-6,y-78,17,70,Color("#838777"))
	_rect(x+11,y-78,16,70,Color("#666e64"))
	for row in range(0,68,7):
		var yy:=y-75+row
		_rect(x-27,yy,54,1,Color("#535951"))
		for col in range(-25+(row/7%2)*5,27,11):
			_rect(x+col,yy,1,6,Color("#5f655a"))
			_rect(x+col+1,yy+1,5,1,Color("#b0af95"))
	_poly([Vector2i(x-35,y-77),Vector2i(x-26,y-91),Vector2i(x-10,y-96),Vector2i(x+16,y-94),Vector2i(x+33,y-82),Vector2i(x+36,y-71),Vector2i(x+18,y-60),Vector2i(x-16,y-60)],Color("#a4a18b"))
	_poly([Vector2i(x-23,y-78),Vector2i(x-13,y-86),Vector2i(x+12,y-86),Vector2i(x+23,y-77),Vector2i(x+18,y-69),Vector2i(x-17,y-69)],Color("#343e3b"))
	for dx in [-29,-16,10,23]:
		_rect(x+dx,y-91+(2 if dx<0 else 5),9,10,Color("#b1af98"))
	_rect(x-8,y-43,16,22,Color("#414843"))
	_rect(x-5,y-40,10,19,Color("#252e2d"))
	_rect(x-9,y-9,18,5,Color("#9a9b87"))
	for i in range(4):
		_rect(x-14-i*2,y+4+i*4,28+i*4,3,Color("#909481"))
		_rect(x-14-i*2,y+7+i*4,28+i*4,1,Color("#5d6559"))
	for i in range(22):
		var dx:=_rng.randi_range(-28,25)
		var yy:=y-_rng.randi_range(7,67)
		if absi(dx)>10: _rect(x+dx,yy,_rng.randi_range(2,5),2,Color("#7b9569"))
	# Collision includes the whole tall silhouette in the current flat
	# raster model. Do not pretend this landmark has an enterable interior.
	_solid(Rect2i(x-36,y-96,72,105))
	for dx in [-48,45]:
		_boulder(base+Vector2i(dx,15),15)

func _wind_tree(base: Vector2i) -> void:
	var x:=base.x
	var y:=base.y
	_poly([Vector2i(x-12,y-3),Vector2i(x+20,y-6),Vector2i(x+34,y+7),Vector2i(x-2,y+10)],Color("#465f46"))
	_rect(x-4,y-27,8,32,Color("#635742"))
	# Irregular canopy clusters, each with a local dark edge and lit side.
	for i in range(8):
		var p:=Vector2i(x+_rng.randi_range(-19,19),y-32+_rng.randi_range(-20,8))
		var w:=_rng.randi_range(9,18)
		_poly([p+Vector2i(-w,0),p+Vector2i(-w/2,-w),p+Vector2i(w/2,-w),p+Vector2i(w,0),p+Vector2i(w/2,w/2),p+Vector2i(-w/2,w/2)],Color("#3e6047"))
		_poly([p+Vector2i(-w+3,-2),p+Vector2i(-w/2,-w+2),p+Vector2i(w/2,-w+2),p+Vector2i(w-3,-2),p+Vector2i(0,w/3)],Color("#73945b").lerp(Color("#98a86e"),_rng.randf()*0.6))
	# The first preview uses conservative solid foliage near the trunk.
	_solid(Rect2i(x-8,y-15,16,21))
