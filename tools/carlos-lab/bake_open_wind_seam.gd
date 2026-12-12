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
	var omit_trees := false
	var tree_ink: Image
	var tree_ground: Image
	var tree_atlas: Image
	var tree_feet: Array[Vector2i] = []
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
	func _wind_tree(base: Vector2i) -> void:
		if not omit_trees:
			super._wind_tree(base)
			return
		var foot := base + Vector2i(0, -4)
		if tree_ink == null:
			tree_ink = Image.create_empty(1536, 576, false, Image.FORMAT_RGBA8)
			tree_atlas = Image.create_empty(768, 300, false, Image.FORMAT_RGBA8)
		tree_ink.fill(Color.TRANSPARENT)
		tree_ground = _paint
		_paint = tree_ink
		super._wind_tree(base)
		_paint = tree_ground
		tree_ground = null
		var cell := Vector2i(tree_feet.size() % 8, tree_feet.size() / 8) * Vector2i(96, 100)
		tree_atlas.blit_rect(tree_ink, Rect2i(foot - Vector2i(48, 93), Vector2i(96, 100)), cell)
		tree_feet.append(foot)
	func _ellipse(center: Vector2i, radius: Vector2i, color: Color) -> void:
		if tree_ground == null:
			super._ellipse(center, radius, color)
			return
		_paint = tree_ground
		super._ellipse(center, radius, color)
		_paint = tree_ink

class WillowLayers:
	extends "res://world/region_design.gd"
	var substrate: Image
	var terrain: Image
	var prewall: Image
	var capture_north_canopies:=false
	var north_canopy: Image
	var omit_trees := false
	var tree_ink: Image
	var tree_feet: Array[Vector2i] = []
	var willow_feet: Array[Vector2i] = []
	func _tree(base: Vector2i,pine: bool) -> void:
		if omit_trees:
			tree_feet.append(base + Vector2i(0, -3))
			var terrain_ink := _paint
			_paint = _tree_canvas()
			super._tree(base,pine)
			_paint = terrain_ink
			return
		# Forest pines can be 56px tall and their northernmost pixels
		# were previously clipped at y=0. Replay the identical tree
		# on a transparent translated canvas to recover those pixels.
		# Restore the random state and remove the temporary collider:
		# the original painter still produces the exact canonical tree.
		if capture_north_canopies and pine and base.y<=56:
			if north_canopy==null:
				north_canopy=Image.create_empty(1536,65,false,Image.FORMAT_RGBA8)
				north_canopy.fill(Color.TRANSPARENT)
			var original: Image=_paint
			var state: int=_rng.state
			var count: int=solids.size()
			_paint=Image.create_empty(1536,576,false,Image.FORMAT_RGBA8)
			_paint.fill(Color.TRANSPARENT)
			super._tree(base+Vector2i(0,64),pine)
			north_canopy.blend_rect(_paint,Rect2i(0,0,1536,65),Vector2i.ZERO)
			solids.resize(count)
			_paint=original
			_rng.state=state
		super._tree(base,pine)
	func _willow(base: Vector2i) -> void:
		if not omit_trees:
			super._willow(base)
			return
		willow_feet.append(base + Vector2i(0, -3))
		var terrain_ink := _paint
		_paint = _tree_canvas()
		super._willow(base)
		_paint = terrain_ink
	func _tree_canvas() -> Image:
		if tree_ink == null:
			tree_ink = Image.create_empty(1536, 576, false, Image.FORMAT_RGBA8)
		return tree_ink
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
var nature_output := ""

func _write_region(region: String, design, recovery_polygon_index: int = -1) -> bool:
	if nature_output.is_empty():
		return super._write_region(region, design, recovery_polygon_index)
	var id := region.to_lower()
	var original := Image.load_from_file(ProjectSettings.globalize_path("res://assets/regions/%s.png" % id))
	var stripped: Image = design.image()
	var patch := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		for x in W:
			var pixel := stripped.get_pixel(x, y)
			if pixel != original.get_pixel(x, y):
				patch.set_pixel(x, y, pixel)
	if patch.save_png(nature_output.path_join(id + "_ground.png")) != OK:
		return false
	if design is WindLayers and design.tree_atlas.save_png(nature_output.path_join("wind_crowns.png")) != OK:
		return false
	var file := FileAccess.open(nature_output.path_join(id + "_feet.txt"), FileAccess.WRITE)
	if file == null:
		return false
	for foot: Vector2i in design.tree_feet:
		file.store_line("%d,%d" % [foot.x, foot.y])
	if design is WillowLayers:
		for foot: Vector2i in design.willow_feet:
			file.store_line("%d,%d,willow" % [foot.x, foot.y])
	return true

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

# Last two shared edges contain an actual waterway. Open the dry land,
# while extending the exact existing river banks into bounded water
# basins in the adjacent regions. This is new terrain, not an invisible
# obstruction or a change to the original river's collision polygons.
func river_water(c: Color) -> bool:
	return c.is_equal_approx(Color("#4b8183")) or c.is_equal_approx(Color("#407478"))

func river_material(x: int,signed_depth: int,portal: int,north: bool) -> Color:
	var p:=Vector2(floorf(float(x)/2.0)*2.0,floorf(float(signed_depth)/2.0)*2.0)+Vector2(1800,2300 if north else 3100)
	var t:=smoothstep(-52.0,52.0,float(signed_depth))
	var a:=Color("#65774f") if north else Color("#405740")
	var z:=Color("#485d43") if north else Color("#596451")
	var grass:=a.lerp(z,t)
	var n:=broad.get_noise_2dv(p)
	var g:=grain.get_noise_2dv(p)
	var detail:=floorf(clampf(0.5+0.55*n+0.35*g,0.0,0.999)*6.0)/5.0-0.5
	grass=grass.lightened(detail*0.15) if detail>=0.0 else grass.darkened(-detail*0.15)
	var dist:=absf(float(x-portal))
	var verge:=1.0-smoothstep(15.0,18.0,dist+g*1.4)
	var dirt:=Color("#a58a62").lerp(Color("#b99b70"),1.0-smoothstep(8.0,15.0,dist))
	return grass.lerp(dirt,verge)

func river_land_art(first,second,forest,north: bool,portal: int,label: String) -> bool:
	var layers:Array=[first,second]
	var width:=52
	var kept:=0
	var changed:=0
	var water_edge:=0
	var canopy_pixels:=0
	for x in range(10,W-10):
		var river_y:int=0 if north else H-1
		var wet:Color=forest.prewall.get_pixel(x,river_y)
		if river_water(wet): water_edge+=1
		for side in range(2):
			var design=layers[side]
			var out:Image=design.image()
			for d in range(width+1):
				var p:=join_pixel(true,side==1,x,d)
				var original:=out.get_pixelv(p)
				var source:Color=design.prewall.get_pixelv(p)
				var road:=absi(x-portal)<=19
				var protected:bool=source!=design.terrain.get_pixelv(p) and not road
				var canopy:=Color.TRANSPARENT
				if north and forest.north_canopy!=null and d<=64 and (side==0 or d==0):
					canopy=forest.north_canopy.get_pixel(x,64-d)
				if canopy.a>0.0:
					if side==0 and protected:
						push_error("Pine canopy overlaps existing willow overlay "+str(p))
						return false
					if d==0 and canopy!=forest.prewall.get_pixel(x,0):
						push_error("Recovered pine edge differs from original tree "+str(p))
						return false
					out.set_pixelv(p,canopy)
					canopy_pixels+=1
				elif d==0 and river_water(wet):
					if design!=forest and protected:
						push_error("River extension meets existing edge object")
						return false
					out.set_pixelv(p,wet)
				elif protected:
					if d==0:
						push_error("Unexpected protected object at river land seam "+label+" "+str(p))
						return false
					out.set_pixelv(p,source)
					kept+=1
				else:
					var signed_depth:int=d if side==1 else -d
					var blend:=1.0-smoothstep(8.0,float(width),float(d))
					out.set_pixelv(p,source.lerp(river_material(x,signed_depth,portal,north),blend))
				if out.get_pixelv(p)!=original: changed+=1
	if north and canopy_pixels==0 and nature_output.is_empty():
		push_error("Expected original clipped pine canopy was not recovered")
		return false
	if water_edge<90:
		push_error("Expected original water edge missing "+label)
		return false
	stats[label]={"changed_pixels":changed,"preserved_overlay_pixels":kept,"water_edge_pixels":water_edge,"width_each_side":width,"continued_canopy_pixels":canopy_pixels}
	return true

func rect_polygon(rect: Rect2i) -> PackedVector2Array:
	return PackedVector2Array([Vector2(rect.position),Vector2(rect.end.x,rect.position.y),Vector2(rect.end),Vector2(rect.position.x,rect.end.y)])

func add_basin(design,outer: Array[Vector2i],inner: Array[Vector2i],label: String) -> bool:
	var poly:=PackedVector2Array(outer)
	# Do not erase any pre-existing collision, road or prop to fit water.
	for rect: Rect2i in design.solids:
		if not Geometry2D.intersect_polygons(poly,rect_polygon(rect)).is_empty():
			push_error("Basin overlaps an authored rectangle "+label+" "+str(rect))
			return false
	for previous: PackedVector2Array in design.polygon_solids:
		if not Geometry2D.intersect_polygons(poly,previous).is_empty():
			push_error("Basin overlaps an authored polygon "+label)
			return false
	var out:Image=design.image()
	var before:Image=out.duplicate()
	design._poly(outer,Color("#4b8183"))
	design._poly(inner,Color("#407478"))
	var random:=RandomNumberGenerator.new()
	random.seed=41023 if label=="willow_basin" else 41024
	# Short restrained ripples, only on water. An independent seed means
	# the original object painters and geometry are untouched.
	var painted:=0
	for y in range(H):
		for x in range(W):
			if out.get_pixel(x,y)==before.get_pixel(x,y): continue
			if design.prewall.get_pixel(x,y)!=design.terrain.get_pixel(x,y):
				push_error("Basin would repaint an original overlay "+label+" "+str(Vector2i(x,y)))
				return false
			painted+=1
	for i in range(400):
		var x:=random.randi_range(630,875)
		var y:=random.randi_range(10,H-11)
		if not Geometry2D.is_point_in_polygon(Vector2(x,y),poly) or not out.get_pixel(x,y).is_equal_approx(Color("#407478")): continue
		var span:=random.randi_range(2,6)
		var clear:=true
		for d in range(span):
			if not Geometry2D.is_point_in_polygon(Vector2(x+d,y),poly) or not out.get_pixel(x+d,y).is_equal_approx(Color("#407478")): clear=false
		if clear: design._rect(x,y,span,1,Color("#56898a"))
	design.polygon_solids.append(poly)
	stats[label]={"painted_water_pixels":painted,"added_collision_polygons":1}
	return painted>2000

func restore_river_edge(first,second,forest,north: bool) -> bool:
	var water_pixels:=0
	for x in range(W):
		var a:=join_pixel(true,false,x,0)
		var z:=join_pixel(true,true,x,0)
		var wet:Color=forest.prewall.get_pixel(x,0 if north else H-1)
		if river_water(wet):
			first.image().set_pixelv(a,wet)
			second.image().set_pixelv(z,wet)
			water_pixels+=1
		elif first.image().get_pixelv(a)!=second.image().get_pixelv(z):
			# At the exact raster edge, authoritative river bank wins
			# over a possible one-pixel rounding difference in the basin.
			var land:Color=forest.image().get_pixel(x,0 if north else H-1)
			if river_water(first.image().get_pixelv(a)) or river_water(second.image().get_pixelv(z)):
				first.image().set_pixelv(a,land)
				second.image().set_pixelv(z,land)
			else:
				push_error("Non-water river seam mismatch "+str(x))
				return false
	return water_pixels>=90

func clean_central_junction(wind,willow,oak,forest) -> bool:
	# Four-way seam patch on known empty ground. The previous 10px
	# margins retained old wall art at this junction. Remove it using
	# shared 2D world samples, with equal values on touching edges.
	var layers:Array=[wind,willow,oak,forest]
	var changed:=0
	for i in range(4):
		var left:bool=i==0 or i==2
		var top:bool=i<2
		var design=layers[i]
		var out:Image=design.image()
		for dy in range(35):
			for dx in range(35):
				var p:=Vector2i(W-1-dx if left else dx,H-1-dy if top else dy)
				if design.prewall.get_pixelv(p)!=design.terrain.get_pixelv(p):
					push_error("Central junction intersects authored overlay "+str(p))
					return false
				var sx:int=-dx if left else dx
				var sy:int=-dy if top else dy
				var q:=Vector2(float(sx),float(sy))+Vector2(1536,2160)
				var v:=clampf(0.5+0.65*broad.get_noise_2dv(q)+0.30*grain.get_noise_2dv(q),0.0,1.0)
				var common:=Color("#4b6950").lerp(Color("#78895e"),v)
				var weight:=1.0-smoothstep(12.0,34.0,float(maxi(dx,dy)))
				var base:=out.get_pixelv(p)
				var c:=base.lerp(common,weight)
				out.set_pixelv(p,c)
				if out.get_pixelv(p)!=base: changed+=1
	stats["central_junction"]={"changed_pixels":changed,"radius":34}
	return changed>0

func finish_river_joins(wind,willow,oak,forest) -> bool:
	var hollow:=WillowLayers.new()
	hollow.omit_trees = not nature_output.is_empty()
	hollow.paint_hollow()
	# Each pair is the original two split wall rectangles at a known road.
	if not remove_horizontal(willow,H-8,900) or not remove_horizontal(forest,0,900):
		return false
	if not remove_horizontal(forest,H-8,500) or not remove_horizontal(hollow,0,500):
		return false
	# Only these five corner caps touch the outside of the authored world.
	willow.solids.append(Rect2i(W-8,H-8,8,8))
	forest.solids.append(Rect2i(W-8,0,8,8))
	forest.solids.append(Rect2i(W-8,H-8,8,8))
	hollow.solids.append(Rect2i(W-8,0,8,8))
	hollow.solids.append(Rect2i(0,0,8,8))
	var old_forest_water: Array[PackedVector2Array]=forest.polygon_solids.duplicate(true)
	var old_willow_polys: Array[PackedVector2Array]=willow.polygon_solids.duplicate(true)
	var old_hollow_polys: Array[PackedVector2Array]=hollow.polygon_solids.duplicate(true)
	if not river_land_art(willow,forest,forest,true,900,"willow_forest"): return false
	if not river_land_art(forest,hollow,forest,false,500,"forest_hollow"): return false
	var north_outer: Array[Vector2i]=[Vector2i(657,576),Vector2i(648,553),Vector2i(640,530),Vector2i(648,511),Vector2i(675,498),Vector2i(708,500),Vector2i(738,515),Vector2i(761,543),Vector2i(755,576)]
	var north_inner: Array[Vector2i]=[Vector2i(669,576),Vector2i(660,550),Vector2i(653,531),Vector2i(659,519),Vector2i(677,509),Vector2i(706,511),Vector2i(729,524),Vector2i(748,544),Vector2i(745,576)]
	var south_outer: Array[Vector2i]=[Vector2i(753,0),Vector2i(854,0),Vector2i(869,26),Vector2i(860,64),Vector2i(832,90),Vector2i(802,100),Vector2i(773,83),Vector2i(748,52),Vector2i(738,25)]
	var south_inner: Array[Vector2i]=[Vector2i(765,0),Vector2i(844,0),Vector2i(856,28),Vector2i(849,59),Vector2i(826,78),Vector2i(804,87),Vector2i(782,75),Vector2i(760,50),Vector2i(751,26)]
	if not add_basin(willow,north_outer,north_inner,"willow_basin"): return false
	if not add_basin(hollow,south_outer,south_inner,"hollow_basin"): return false
	if not restore_river_edge(willow,forest,forest,true) or not restore_river_edge(forest,hollow,forest,false): return false
	if not clean_central_junction(wind,willow,oak,forest): return false
	if forest.polygon_solids!=old_forest_water or willow.polygon_solids.slice(0,old_willow_polys.size())!=old_willow_polys or hollow.polygon_solids.slice(0,old_hollow_polys.size())!=old_hollow_polys:
		push_error("Original water or natural obstacle geometry changed")
		return false
	if not _write_region("Hollow",hollow,hollow.polygon_solids.size()-1): return false
	print("CARLOS_FIVE_SEAMS_BAKE ",JSON.stringify({"open_joins":["wind-willow","wind-oak","oak-forest","willow-forest","forest-hollow"],"extra_removed_wall_rectangles":8,"extra_exterior_caps":5,"new_water_polygons":2,"original_water_geometry_preserved":true,"art":stats,"candidate_only":true}))
	return true

func extend_safe_land_joins(wind,oak,willow) -> bool:
	var forest:=WillowLayers.new()
	forest.omit_trees = not nature_output.is_empty()
	forest.capture_north_canopies=not forest.omit_trees and "--candidate-five-seams" in OS.get_cmdline_user_args()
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
	print("CARLOS_THREE_SEAMS_BAKE ",JSON.stringify({"open_joins":["wind-willow","wind-oak","oak-forest"],"deferred_joins":["willow-forest","forest-hollow"],"extra_removed_walls":8,"exterior_corner_caps":2,"forest_water_polygons_retained":true,"art":stats,"candidate_only":true}))
	if "--candidate-five-seams" in OS.get_cmdline_user_args():
		if not finish_river_joins(wind,willow,oak,forest): return false
	if not _write_region("Oak",oak) or not _write_region("Forest",forest): return false
	return true

func _initialize() -> void:
	if not "--candidate-open-wind-seam" in OS.get_cmdline_user_args():
		push_error("Explicit disposable candidate flag required")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--art02-ground="):
			nature_output = arg.trim_prefix("--art02-ground=")
			if not nature_output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(nature_output) != OK:
				quit(2)
				return
	broad.seed=771029
	broad.frequency=0.016
	broad.fractal_octaves=3
	grain.seed=91273
	grain.frequency=0.11
	grain.fractal_octaves=2
	var oak:=WillowLayers.new()
	oak.omit_trees = not nature_output.is_empty()
	oak.paint_oak(true)
	var willow:=WillowLayers.new()
	willow.omit_trees = oak.omit_trees
	willow.paint_willow(true)
	var wind:=WindLayers.new()
	wind.omit_trees = oak.omit_trees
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
		if not extend_safe_land_joins(wind,oak,willow):
			quit(1)
			return
	var willow_recovery: int=willow.polygon_solids.size()-1 if "--candidate-five-seams" in OS.get_cmdline_user_args() and "--candidate-three-seams" in OS.get_cmdline_user_args() else -1
	if not _write_region("Wind",wind) or not _write_region("Willow",willow,willow_recovery):
		quit(1)
		return
	print("CARLOS_OPEN_SEAM_BAKE ",JSON.stringify({"wind_before":original_wind,"wind_after_east_only":east_only_wind_count,"wind_after":wind.solids.size(),"willow_before":original_willow,"willow_after":willow.solids.size(),"open_span":560,"texture_edge_matches":576,"product_commit":false,"art_method":"world-space terrain material with preserved painter overlays","art":stats,"geometry_unchanged_after_open":true}))
	quit(0)
