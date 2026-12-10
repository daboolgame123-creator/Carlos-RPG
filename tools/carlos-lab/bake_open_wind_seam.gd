extends "res://world/bake_regions.gd"
## WORLD-02C1 ART candidate; disposable checkout only.
## Capture the painters' original substrate BEFORE objects and boundaries.
## Repaint one continuous world-space transition, not a row of smeared edge pixels.
const W := 1536
const H := 576
const OPEN_TOP := 10
const OPEN_BOTTOM := 566
const WEST_WIDTH := 116
const EAST_WIDTH := 144

class WindLayers:
	extends "res://world/wind_plateau_design.gd"
	var substrate: Image
	var terrain: Image
	var sealed: Image
	func _ground() -> void:
		super._ground()
		substrate=image().duplicate()
	func _paths() -> void:
		super._paths()
		terrain=image().duplicate()
	func paint() -> void:
		super.paint()
		sealed=image().duplicate()

class WillowLayers:
	extends "res://world/region_design.gd"
	var substrate: Image
	var terrain: Image
	var prewall: Image
	func _road_strip(points: Array[Vector2i],half_width: int) -> void:
		if substrate==null: substrate=image().duplicate()
		super._road_strip(points,half_width)
	func _groundwork(seed_value: int,surface: Color,high: Color,low: Color,trunk_road:=true) -> void:
		super._groundwork(seed_value,surface,high,low,trunk_road)
		terrain=image().duplicate()
	func _edges(vertical_ports: Vector2i,horizontal_ports: Vector2i) -> void:
		prewall=image().duplicate()
		super._edges(vertical_ports,horizontal_ports)

var broad:=FastNoiseLite.new()
var grain:=FastNoiseLite.new()
var stats: Dictionary={}

func open_side(design, x: int) -> bool:
	var expected: Array[Rect2i]=[Rect2i(x,8,8,264),Rect2i(x,340,8,228)]
	var original_count: int=design.solids.size()
	for rect in expected:
		if design.solids.count(rect)!=1:
			push_error("Unexpected seam collider: "+str(rect))
			return false
		design.solids.erase(rect)
	return design.solids.size()==original_count-2

# Signed world-space x has a shared sample at the touching pixel pair.
# Keep crisp 2px clusters. The material and road width change smoothly
# across the neighborhood rather than discontinuously at x=1536.
func material(sx: int,y: int) -> Color:
	var p:=Vector2(floorf(float(sx)/2.0)*2.0,floorf(float(y)/2.0)*2.0)
	var t:=smoothstep(-float(WEST_WIDTH),float(EAST_WIDTH),float(sx))
	var n:=broad.get_noise_2dv(p)
	var detail:=grain.get_noise_2dv(p)
	var level:=floorf(clampf(0.52+0.70*n+0.31*detail,0.0,0.999)*7.0)/6.0
	var dark:=Color("#41634b").lerp(Color("#5d704e"),t)
	var light:=Color("#98aa74").lerp(Color("#83915e"),t)
	var grass:=dark.lerp(light,level)
	# Irregular narrow verge, coherent ground and gravel on BOTH sides.
	var half_width:=lerpf(20.0,34.0,t)
	var edge_noise:=grain.get_noise_2dv(p*0.8)*3.4
	var dist:=absf(float(y)-306.0+1.2*broad.get_noise_2dv(Vector2(float(sx),0.0)))
	var coverage:=1.0-smoothstep(half_width-3.0,half_width+2.0,dist+edge_noise)
	var soil_level:=floorf(clampf(0.56+0.55*n+0.5*detail,0.0,0.999)*6.0)/5.0
	var dirt:=Color("#948762").lerp(Color("#a58a62"),t).lerp(Color("#cdbd94").lerp(Color("#b99b70"),t),soil_level)
	if dist>half_width-4.0: dirt=dirt.darkened(0.08)
	return grass.lerp(dirt,coverage)

func protected_pixel(layer: Image,base: Image,x: int,y: int,west: bool) -> bool:
	# The sealed wind painter overwrites its last eight columns with its
	# old wall. There are no authored objects there. Willow prewall is
	# captured before any walls, so all of its overlays are recoverable.
	if west and x>=W-8: return false
	return layer.get_pixel(x,y)!=base.get_pixel(x,y)

func repaint(target: Image,substrate: Image,base: Image,objects: Image,west: bool) -> bool:
	var before: Image=target.duplicate()
	var width:int=WEST_WIDTH if west else EAST_WIDTH
	var preserved:=0
	var changed:=0
	for y in range(OPEN_TOP,OPEN_BOTTOM):
		for d in range(width+1):
			var x:int=W-1-d if west else d
			if protected_pixel(objects,base,x,y,west):
				# Recover exact object and shadow pixels from pre-boundary
				# layers; no blur, recolor or guessed object bounding boxes.
				target.set_pixel(x,y,objects.get_pixel(x,y))
				preserved+=1
				continue
			var sx:int=-d if west else d
			var blend:=1.0-smoothstep(22.0,float(width),float(d))
			# Original base includes the authored road but not the walls.
			# At the seam only the new material remains.
			var color:=base.get_pixel(x,y).lerp(material(sx,y),blend)
			target.set_pixel(x,y,color)
			if color!=before.get_pixel(x,y): changed+=1
	# Explicit pixel checks: exact overlay preservation, and no change
	# outside the bounded transition or the four retained corner rows.
	for y in range(H):
		for x in range(W):
			var d:int=W-1-x if west else x
			if y<OPEN_TOP or y>=OPEN_BOTTOM or d>width:
				if target.get_pixel(x,y)!=before.get_pixel(x,y):
					push_error("Unexpected out-of-scope art change")
					return false
			elif protected_pixel(objects,base,x,y,west) and target.get_pixel(x,y)!=objects.get_pixel(x,y):
				push_error("Authored overlay changed")
				return false
	stats["wind" if west else "willow"]={"protected_pixels":preserved,"repainted_pixels":changed,"width":width}
	return preserved>0 and changed>0 and substrate!=null

func _initialize() -> void:
	if not "--candidate-open-wind-seam" in OS.get_cmdline_user_args():
		push_error("Explicit disposable candidate flag required")
		quit(2)
		return
	broad.seed=771029
	broad.frequency=0.016
	broad.fractal_octaves=3
	grain.seed=91273
	grain.frequency=0.11
	grain.fractal_octaves=2
	var oak:=Design.new()
	oak.paint_oak(true)
	var willow:=WillowLayers.new()
	willow.paint_willow(true)
	var wind:=WindLayers.new()
	wind.paint_connected(oak.image(),willow.image())
	var original_wind: int=wind.solids.size()
	var original_willow: int=willow.solids.size()
	if not open_side(wind,W-8) or not open_side(willow,0):
		quit(1)
		return
	var wind_solids: Array[Rect2i]=wind.solids.duplicate()
	var willow_solids: Array[Rect2i]=willow.solids.duplicate()
	var wind_polys: Array[PackedVector2Array]=wind.polygon_solids.duplicate(true)
	var willow_polys: Array[PackedVector2Array]=willow.polygon_solids.duplicate(true)
	if not repaint(wind.image(),wind.substrate,wind.terrain,wind.sealed,true) or not repaint(willow.image(),willow.substrate,willow.terrain,willow.prewall,false):
		quit(1)
		return
	# Keep the outer horizontal boundary highlight. Remove residual
	# vertical-wall pixels in the four rows at the two junctions by
	# copying the shared neighboring horizontal edge's original sample.
	for y in [8,9,566,567]:
		var c:=willow.image().get_pixel(12,y)
		for d in range(8):
			wind.image().set_pixel(W-1-d,y,c)
			willow.image().set_pixel(d,y,c)
	for y in range(H):
		if wind.image().get_pixel(W-1,y)!=willow.image().get_pixel(0,y):
			push_error("Open seam pixel mismatch y="+str(y))
			quit(1)
			return
	if wind.solids!=wind_solids or willow.solids!=willow_solids or wind.polygon_solids!=wind_polys or willow.polygon_solids!=willow_polys:
		push_error("Art pass changed collision geometry")
		quit(1)
		return
	if not _write_region("Wind",wind) or not _write_region("Willow",willow):
		quit(1)
		return
	print("CARLOS_OPEN_SEAM_BAKE ",JSON.stringify({"wind_before":original_wind,"wind_after":wind.solids.size(),"willow_before":original_willow,"willow_after":willow.solids.size(),"open_span":560,"texture_edge_matches":576,"product_commit":false,"art_method":"world-space terrain material with preserved painter overlays","art":stats,"geometry_unchanged_after_open":true}))
	quit(0)
