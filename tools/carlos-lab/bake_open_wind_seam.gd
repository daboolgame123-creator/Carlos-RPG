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
	var prewall: Image
	func _solid(bounds: Rect2i) -> void:
		if prewall==null and bounds==Rect2i(0,0,1536,8):
			prewall=image().duplicate()
		super._solid(bounds)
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

# New openings are intentionally limited to land-to-land joins.
# The forest river reaches both of its other interior edges; those
# remain unchanged until the river continuation is authored.
func remove_horizontal(design,y: int,portal: int) -> bool:
	var pair: Array[Rect2i]=[Rect2i(0,y,portal-18,8),Rect2i(portal+18,y,W-portal-18,8)]
	for rect in pair:
		if design.solids.count(rect)!=1:
			push_error("Unexpected horizontal wall "+str(rect))
			return false
		design.solids.erase(rect)
	return true

func join_pixel(horizontal: bool,second: bool,along: int,depth: int) -> Vector2i:
	if horizontal: return Vector2i(along,depth if second else H-1-depth)
	return Vector2i(depth if second else W-1-depth,along)

func extra_land_art(first,second,horizontal: bool,portal: int,width: int,label: String) -> bool:
	# Retain the exact end caps at junctions with still-closed neighbors.
	# This is a bounded first art pass, not a final junction treatment.
	var count:int=W if horizontal else H
	var keep:=0
	var changed:=0
	var old_a: Image=first.image().duplicate()
	var old_b: Image=second.image().duplicate()
	var layers: Array=[first,second]
	var originals: Array[Image]=[old_a,old_b]
	for along in range(10,count-10):
		var p0:=join_pixel(horizontal,false,along,0)
		var p1:=join_pixel(horizontal,true,along,0)
		var sample_a: Color=first.prewall.get_pixelv(p0)
		var sample_b: Color=second.prewall.get_pixelv(p1)
		# The wind preview path ends slightly before the south edge.
		# Sample both real approach roads inside their painter layers
		# so the shared road stays continuous instead of becoming grass.
		if horizontal and absi(along-portal)<=22:
			var road_weight:=1.0-smoothstep(13.0,22.0,float(absi(along-portal)))
			sample_a=sample_a.lerp(first.prewall.get_pixelv(join_pixel(true,false,along,20)),road_weight)
			sample_b=sample_b.lerp(second.prewall.get_pixelv(join_pixel(true,true,along,20)),road_weight)
		var joint:=sample_a.lerp(sample_b,0.5)
		# Continuous small-scale tonal texture, preserving the original
		# road's signed distance and all authored overlays away from it.
		var noise:=grain.get_noise_2dv(Vector2(float(along)*0.75,0))
		joint=joint.lightened(noise*0.035) if noise>0.0 else joint.darkened(-noise*0.035)
		for side in range(2):
			var design=layers[side]
			var out: Image=design.image()
			var original: Image=originals[side]
			for d in range(width+1):
				var p:=join_pixel(horizontal,side==1,along,d)
				var base: Color=design.prewall.get_pixelv(p)
				# The oak north approach is an overlay road drawn after
				# groundwork; its first 48px are clear of authored props.
				var road_only: bool=horizontal and absi(along-portal)<=25 and d<=48
				var protected: bool=base!=design.terrain.get_pixelv(p) and not road_only
				if protected:
					if d==0 and base!=joint:
						push_error("Authored overlay touches candidate edge "+label+" "+str(p))
						return false
					out.set_pixelv(p,base)
					keep+=1
					continue
				var weight:=1.0-smoothstep(8.0,float(width),float(d))
				var endpoint_weight:=smoothstep(10.0,30.0,float(mini(along,count-1-along)))
				# Always erase the old wall strip, even where the
				# transition fades next to an unchanged corner.
				if d>=10: weight*=endpoint_weight
				var color:=base.lerp(joint,weight)
				if d>=10: color=original.get_pixelv(p).lerp(color,weight)
				out.set_pixelv(p,color)
				if out.get_pixelv(p)!=original.get_pixelv(p): changed+=1
	for along in range(count):
		if first.image().get_pixelv(join_pixel(horizontal,false,along,0))!=second.image().get_pixelv(join_pixel(horizontal,true,along,0)):
			push_error("New seam mismatch "+label+" "+str(along))
			return false
	stats[label]={"changed_pixels":changed,"preserved_overlay_pixels":keep,"width_each_side":width,"retained_junction_margin":10}
	return changed>0

# A two-dimensional material field for the north approach. Do not stretch
# the pixels of the shared edge into a band. Vary the noise along BOTH axes.
func north_material(along: int,signed_depth: int) -> Color:
	var p:=Vector2(floorf(float(along)/2.0)*2.0,floorf(float(signed_depth)/2.0)*2.0)
	var t:=smoothstep(-80.0,80.0,float(signed_depth))
	var n:=broad.get_noise_2dv(p+Vector2(731,1189))
	var g:=grain.get_noise_2dv(p+Vector2(213,459))
	var level:=floorf(clampf(0.53+0.68*n+0.28*g,0.0,0.999)*7.0)/6.0
	var dark:=Color("#41634b").lerp(Color("#61714c"),t)
	var light:=Color("#98aa74").lerp(Color("#78855b"),t)
	var grass:=dark.lerp(light,level)
	# The northern village lane bends at depth 55. Only reconstruct the
	# straight approach before that bend, using a taper from the plateau.
	var half_width:=lerpf(20.0,11.0,smoothstep(-46.0,46.0,float(signed_depth)))
	var dist:=absf(float(along-700))
	var verge:=1.0-smoothstep(half_width-2.5,half_width+2.0,dist+g*2.8)
	var dirt_level:=floorf(clampf(0.57+0.58*n+0.47*g,0.0,0.999)*6.0)/5.0
	var dirt:=Color("#948762").lerp(Color("#a58a62"),t).lerp(Color("#cdbd94").lerp(Color("#b99b70"),t),dirt_level)
	return grass.lerp(dirt,verge)

func north_land_art(wind,oak) -> bool:
	var width:=88
	var layers:Array=[wind,oak]
	var originals:Array[Image]=[wind.image().duplicate(),oak.image().duplicate()]
	var kept:=0
	var changed:=0
	var depth_changes:=0
	for side in range(2):
		var design=layers[side]
		var out:Image=design.image()
		var original:Image=originals[side]
		for x in range(10,W-10):
			for d in range(width+1):
				var p:=join_pixel(true,side==1,x,d)
				var source:Color=design.prewall.get_pixelv(p)
				var road:bool=side==1 and absi(x-700)<=24 and d<=48
				var protected:bool=source!=design.terrain.get_pixelv(p) and not road
				if protected:
					if d==0:
						push_error("Protected object intersects new north seam")
						return false
					out.set_pixelv(p,source)
					kept+=1
					continue
				var s:=d if side==1 else -d
				var weight:=1.0-smoothstep(8.0,float(width),float(d))
				# The existing road becomes authoritative before the bend.
				# Outside the lane, keep the broad two-dimensional grass blend.
				if absi(x-700)<=26:
					weight=1.0-smoothstep(16.0,48.0,float(d))
				if d>=10: weight*=smoothstep(10.0,30.0,float(mini(x,W-1-x)))
				var c:=source.lerp(north_material(x,s),weight)
				out.set_pixelv(p,c)
				if out.get_pixelv(p)!=original.get_pixelv(p): changed+=1
		# Verify the exact preservation of overlays and all pixels outside
		# this pass. Later independent east-join art is tested separately.
		for y in range(H):
			for x in range(W):
				var d:int=y if side==1 else H-1-y
				var p:=Vector2i(x,y)
				if x<10 or x>=W-10 or d>width:
					if out.get_pixelv(p)!=original.get_pixelv(p):
						push_error("North art outside its assigned strip")
						return false
				else:
					var road:bool=side==1 and absi(x-700)<=24 and d<=48
					var protected:bool=design.prewall.get_pixelv(p)!=design.terrain.get_pixelv(p) and not road
					if protected and out.get_pixelv(p)!=design.prewall.get_pixelv(p):
						push_error("North art altered a protected overlay")
						return false
	for x in range(W):
		if wind.image().get_pixel(x,H-1)!=oak.image().get_pixel(x,0):
			push_error("North seam mismatch "+str(x))
			return false
	# Detect the exact former failure mode in the generated field:
	# each ground column used to be the same seam sample at every depth.
	# Sample the field away from the lane and compare distinct depth values.
	for x in range(40,W-40,16):
		if absi(x-700)<=40: continue
		if north_material(x,4)!=north_material(x,28): depth_changes+=1
	if depth_changes<50:
		push_error("North material lacks variation across depth")
		return false
	stats["wind_oak"]={"changed_pixels":changed,"preserved_overlay_pixels":kept,"width_each_side":width,"depth_varying_columns":depth_changes,"method":"two dimensional world-space noise; no extruded edge sample","retained_junction_margin":10}
	return changed>0 and kept>0

func extend_safe_land_joins(wind,oak) -> bool:
	var forest:=WillowLayers.new()
	forest.paint_forest()
	# Remove exactly the recorded two segments from each side.
	if not remove_horizontal(wind,H-8,700) or not remove_horizontal(oak,0,700):
		return false
	if not open_side(oak,W-8) or not open_side(forest,0): return false
	# The shared west exterior remains closed across the new north/south
	# join. Replacing two missing 8px corner pieces is necessary because
	# vertical edge colliders exclude the first and last eight rows.
	wind.solids.append(Rect2i(0,H-8,8,8))
	oak.solids.append(Rect2i(0,0,8,8))
	var wind_rects: Array[Rect2i]=wind.solids.duplicate()
	var oak_rects: Array[Rect2i]=oak.solids.duplicate()
	var forest_rects: Array[Rect2i]=forest.solids.duplicate()
	var wp: Array[PackedVector2Array]=wind.polygon_solids.duplicate(true)
	var op: Array[PackedVector2Array]=oak.polygon_solids.duplicate(true)
	var fp: Array[PackedVector2Array]=forest.polygon_solids.duplicate(true)
	if not north_land_art(wind,oak): return false
	if not extra_land_art(oak,forest,false,306,48,"oak_forest"): return false
	if wind.solids!=wind_rects or oak.solids!=oak_rects or forest.solids!=forest_rects or wind.polygon_solids!=wp or oak.polygon_solids!=op or forest.polygon_solids!=fp:
		push_error("New art changed geometry")
		return false
	if not _write_region("Oak",oak) or not _write_region("Forest",forest): return false
	print("CARLOS_THREE_SEAMS_BAKE ",JSON.stringify({"open_joins":["wind-willow","wind-oak","oak-forest"],"deferred_joins":["willow-forest","forest-hollow"],"extra_removed_walls":8,"exterior_corner_caps":2,"forest_water_polygons_retained":true,"art":stats,"candidate_only":true}))
	return true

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
	var oak:=WillowLayers.new()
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
	var east_only_wind_count: int=wind.solids.size()
	if "--candidate-three-seams" in OS.get_cmdline_user_args():
		if not extend_safe_land_joins(wind,oak):
			quit(1)
			return
	if not _write_region("Wind",wind) or not _write_region("Willow",willow):
		quit(1)
		return
	print("CARLOS_OPEN_SEAM_BAKE ",JSON.stringify({"wind_before":original_wind,"wind_after_east_only":east_only_wind_count,"wind_after":wind.solids.size(),"willow_before":original_willow,"willow_after":willow.solids.size(),"open_span":560,"texture_edge_matches":576,"product_commit":false,"art_method":"world-space terrain material with preserved painter overlays","art":stats,"geometry_unchanged_after_open":true}))
	quit(0)
