@tool
extends RefCounted
## Heights in projected world units. A vertex has one owner even on a tile edge.
const Plan = preload("../surface_plan.gd")
const STEP := 16
const SIDE := 32
const BLOCK := STEP * SIDE
const LIMIT := 120
const MAX_GRADE := 0.72
const TRIAL := "res://world_blockout/pixel_editor/terrain_trial.json"
const CENTER := Vector2(34816,37888)
const SPAWN := CENTER + Vector2(0, 304)
const BRUSH := 0
const BOX := 1
const POLYGON := 2
const RAMP := 3
const RAISE := 0
const LOWER := 1
const LEVEL := 2
const SMOOTH := 3
const EDGE := 4

var blocks := {}
var walls := {}
var source: Dictionary
var error := ""

static func key(block: Vector2i) -> String:
	return "%d,%d" % [block.x,block.y]

static func valid(records: Variant) -> bool:
	if not records is Dictionary:
		return false
	for id in records:
		var pair: PackedStringArray = str(id).split(",")
		if pair.size() != 2 or not pair[0].is_valid_int() or not pair[1].is_valid_int():
			return false
		var block := Vector2i(int(pair[0]),int(pair[1]))
		if key(block) != id or block.x < 0 or block.y < 0 or block.x > 146 or block.y > 146:
			return false
		var values = records[id]
		if not values is Array or values.size() != SIDE * SIDE:
			return false
		for h in values:
			if typeof(h) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(h) or absf(h) > LIMIT or h != roundf(h):
				return false
	return true

func load_state(records: Dictionary, previous: RefCounted = null) -> void:
	if is_same(records,source):
		return
	source = records
	blocks.clear()
	walls.clear()
	for id in records:
		var pair: PackedStringArray = id.split(",")
		blocks[Vector2i(int(pair[0]),int(pair[1]))] = records[id]
	# Every changed vertex affects the four cells meeting there, even when
	# removing the last nonzero sample of a block. Reuse the other walls.
	var dirty := blocks.keys()
	if previous != null:
		walls = previous.walls.duplicate()
		for block in previous.blocks:
			if not blocks.has(block):
				dirty.append(block)
	for block in dirty:
		if previous != null and is_same(blocks.get(block),previous.blocks.get(block)):
			continue
		var origin: Vector2i = block * SIDE
		for y in range(-1,SIDE):
			var cell := origin + Vector2i(-1,y)
			var a := vertex(cell)
			var c := vertex(cell+Vector2i.DOWN)
			for x in range(-1,SIDE):
				var b := vertex(cell+Vector2i.RIGHT)
				var d := vertex(cell+Vector2i.ONE)
				var slope := Vector2(maxf(absf(a-b),absf(c-d)),maxf(absf(a-c),absf(b-d)))
				if slope.length_squared() > STEP * STEP * MAX_GRADE * MAX_GRADE:
					walls[cell] = true
				elif previous != null:
					walls.erase(cell)
				a = b
				c = d
				cell.x += 1

func vertex(cell: Vector2i) -> float:
	var block := Vector2i(cell.x >> 5, cell.y >> 5)
	if not blocks.has(block):
		return 0.0
	return float(blocks[block][(cell.y & 31) * SIDE + (cell.x & 31)])

func height_at(at: Vector2) -> float:
	var grid := at / STEP
	var cell := Vector2i(grid.floor())
	var f := grid - Vector2(cell)
	return lerpf(lerpf(vertex(cell),vertex(cell+Vector2i.RIGHT),f.x),
		lerpf(vertex(cell+Vector2i.DOWN),vertex(cell+Vector2i.ONE),f.x),f.y)

func clear_placement(at: Vector2, radius: float) -> bool:
	var first := Vector2i(((at-Vector2.ONE*radius)/STEP).floor())
	var last := Vector2i(((at+Vector2.ONE*radius)/STEP).floor())
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var cell := Vector2i(x,y)
			if walls.has(cell):
				var corner := Vector2(cell * STEP)
				if at.distance_squared_to(at.clamp(corner,corner+Vector2.ONE*STEP)) <= radius*radius:
					return false
	return true

func clear_walk(from: Vector2, to: Vector2, radius := 7.0) -> bool:
	var steps := maxi(1,ceili(from.distance_to(to)/4.0))
	for i in range(steps+1):
		if not clear_placement(from.lerp(to,float(i)/steps),radius):
			return false
	return true

func tile_blocks() -> Dictionary:
	var result := {}
	# Include a halo for normals, edge shadows and collision across seams.
	for block in blocks:
		var rect := Rect2(Vector2(block * BLOCK),Vector2.ONE*BLOCK).grow(64)
		var first := Plan.tile_at(rect.position)
		var last := Plan.tile_at(rect.end)
		for y in range(first.y,last.y+1):
			for x in range(first.x,last.x+1):
				var tile := Vector2i(x,y)
				if not result.has(tile):
					result[tile] = []
				result[tile].append(block)
	return result

func mount_walls(parent: Node2D, bounds: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_mask = 0
	parent.add_child(body)
	var runs := {}
	for cell in walls:
		if bounds.has_point(Vector2(cell*STEP)):
			if not runs.has(cell.y):
				runs[cell.y] = []
			runs[cell.y].append(cell.x)
	for y in runs:
		var row: Array = runs[y]
		row.sort()
		var first: int = row[0]
		for i in row.size():
			if i+1 < row.size() and row[i+1] == row[i]+1:
				continue
			var end: int = row[i]+1
			var shape := RectangleShape2D.new()
			shape.size = Vector2((end-first)*STEP,STEP)
			var collider := CollisionShape2D.new()
			collider.position = Vector2(first,y)*STEP + shape.size*0.5
			collider.shape = shape
			body.add_child(collider)
			if i+1 < row.size():
				first = row[i+1]

static func _distance(at: Vector2, trace: PackedVector2Array, closed: bool) -> float:
	var nearest := at.distance_squared_to(trace[0])
	for i in range(0 if closed else 1,trace.size()):
		var point := Geometry2D.get_closest_point_to_segment(at,trace[i-1],trace[i])
		nearest = minf(nearest,at.distance_squared_to(point))
	return sqrt(nearest)

func _smooth(cell: Vector2i) -> float:
	var total := 0.0
	for y in range(-2,3):
		for x in range(-2,3):
			total += vertex(cell+Vector2i(x,y)) * (3-absi(x)) * (3-absi(y))
	return total/81.0

# Smooth along the contour, not across the entire height difference. A
# straight cliff keeps its grade, while outlying ledges move toward neighbours.
func _smooth_edge(cell: Vector2i) -> float:
	var at := Vector2(cell*STEP)
	var normal := Vector2(vertex(cell+Vector2i.RIGHT)-vertex(cell+Vector2i.LEFT),
		vertex(cell+Vector2i.DOWN)-vertex(cell+Vector2i.UP))
	if normal.is_zero_approx():
		# Limit isolated peaks or pits to their immediate neighbourhood.
		return (vertex(cell)*2.+vertex(cell+Vector2i.RIGHT)+vertex(cell+Vector2i.DOWN))*.25
	var along := normal.normalized().orthogonal()*STEP
	var value := vertex(cell)*2.
	for side in [-1.,1.]:
		var delta: Vector2 = along*side
		value += 2.*height_at(at+delta)+height_at(at+delta*2.)
	return value/8.

# Round each join locally. Keep the exact outline at zero and preserve the
# endpoints of a freehand stroke. Clip the cut to half of adjacent segments.
static func rounded_trace(points: PackedVector2Array, closed: bool, distance: float) -> PackedVector2Array:
	if distance <= 0. or points.size() < 3:
		return points
	var result := PackedVector2Array()
	for i in points.size():
		var corner := points[i]
		if not closed and (i == 0 or i == points.size()-1):
			result.append(corner)
			continue
		var prev := points[i-1]
		var after := points[(i+1)%points.size()]
		var cut := minf(distance,.5*minf(corner.distance_to(prev),corner.distance_to(after)))
		if cut < 2. or corner.direction_to(prev).dot(corner.direction_to(after)) < -.997:
			result.append(corner)
			continue
		var a := corner.move_toward(prev,cut)
		var b := corner.move_toward(after,cut)
		var steps := clampi(ceili(cut/12.),2,8)
		for j in steps+1:
			var t := float(j)/steps
			var point := a.lerp(corner,t).lerp(corner.lerp(b,t),t)
			if result.is_empty() or not result[-1].is_equal_approx(point):
				result.append(point)
	return result

# Integrate a trapezoidal grade profile. Flat ends approach the existing
# surfaces tangentially; limit the peak grade on short, steep climbs.
static func _ramp_progress(t: float, ease: float) -> float:
	if ease <= 0.:
		return t
	if t < ease:
		return t*t/(2.*ease*(1.-ease))
	if t > 1.-ease:
		return 1.-(1.-t)*(1.-t)/(2.*ease*(1.-ease))
	return (t-.5*ease)/(1.-ease)

# Each stroke reads one immutable field and copies only modified blocks.
func sculpt(trace: PackedVector2Array, shape: int, operation: int, radius: float,
		amount: float, strength: float, soft: float, width: float, rounding := 0.0) -> Dictionary:
	error = ""
	if trace.is_empty():
		return source
	var ramp := shape == RAMP
	var closed := shape == BOX or shape == POLYGON
	if not ramp:
		trace = rounded_trace(trace,closed,radius*rounding)
	var start := trace[0]
	var finish := trace[-1]
	var run := start.distance_to(finish)
	var h0 := height_at(start)
	var h1 := height_at(finish)
	if ramp:
		if run < 48 or absf(h1-h0) < 2:
			error = "اسحب من سطح مستوٍ إلى سطح بارتفاع مختلف"
			return source
		if absf(h1-h0)/run > 0.55:
			error = "أطل المنحدر ليصبح صالحًا للعبور"
			return source
	var shoulder := minf(width*.55,80.)*rounding if ramp else 0.
	var ease := minf(.28*rounding,1.-absf(h1-h0)/(run*.60)) if ramp else 0.
	var bounds := Rect2(start,Vector2.ZERO)
	for point in trace:
		bounds = bounds.expand(point)
	var feather := maxf(STEP,soft*radius)
	bounds = bounds.grow(width*0.5+shoulder+STEP if ramp else radius+STEP)
	if bounds.get_area() > 12000000:
		error = "قسّم هذه المساحة إلى ضربات أصغر"
		return source
	var first := Vector2i((bounds.position/STEP).floor()).max(Vector2i.ZERO)
	var last := Vector2i((bounds.end/STEP).ceil()).min(Vector2i(4687,4687))
	var changes := {}
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var cell := Vector2i(x,y)
			var at := Vector2(cell*STEP)
			var old := vertex(cell)
			var target := old
			if ramp:
				var closest := Geometry2D.get_closest_point_to_segment(at,start,finish)
				var dist := at.distance_to(closest)
				var beyond := dist-width*.5
				if beyond > shoulder:
					continue
				var t := _ramp_progress(start.distance_to(closest)/run,ease)
				var blend := 1.-smoothstep(0.,shoulder,beyond) if beyond > 0. else 1.
				target = lerpf(old,lerpf(h0,h1,t),blend)
			else:
				var distance := _distance(at,trace,closed)
				var weight: float
				if closed:
					var signed_edge := -distance if Geometry2D.is_point_in_polygon(at,trace) else distance
					weight = 1.0-smoothstep(-feather*0.5,feather*0.5,signed_edge)
				else:
					weight = 1.0-smoothstep(maxf(0.0,radius-feather),radius,distance)
				if weight <= 0.0:
					continue
				match operation:
					RAISE: target = old+amount
					LOWER: target = old-amount
					LEVEL: target = amount
					SMOOTH: target = _smooth(cell)
					EDGE: target = _smooth_edge(cell)
				target = lerpf(old,target,weight*strength)
			target = roundf(clampf(target,-LIMIT,LIMIT))
			if target == old:
				continue
			var block := Vector2i(x >> 5,y >> 5)
			if not changes.has(block):
				var values: Array = blocks.get(block,[]).duplicate()
				if values.is_empty():
					values.resize(SIDE*SIDE)
					values.fill(0.0)
				changes[block] = values
			changes[block][(y & 31)*SIDE+(x & 31)] = target
	var next := source.duplicate()
	for block in changes:
		var values: Array = changes[block]
		if values.all(func(h): return h == 0):
			next.erase(key(block))
		else:
			next[key(block)] = values
	if ramp:
		var check = get_script().new()
		check.load_state(next,self)
		if not check.clear_walk(start,finish):
			error = "المنحدر مغلق. مدّ الطرفين إلى أرض مستوية أو زد العرض"
			return source
	return next

func depth(at: Vector2) -> int:
	# Leave the negative ground and shadow passes below all walkable levels.
	return clampi(floori((height_at(at)+130.0)/20.0),0,12)
