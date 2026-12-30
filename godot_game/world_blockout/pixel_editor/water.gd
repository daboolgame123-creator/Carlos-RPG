extends RefCounted
## World-space hydrology. Only the author's control points and settings are saved.
const Plan = preload("../surface_plan.gd")
const Terrain = preload("terrain.gd")
const TRIAL := "res://world_blockout/pixel_editor/water_trial.json"
const CENTER := Terrain.CENTER
const SPAWN := CENTER + Vector2(-86,326)
const LIMITS := {"width":[12,240],"depth":[0,100],"opacity":[15,100],"speed":[0,200],
	"curve":[0,100],"bank":[0,72],"fall_width":[30,100],"foam":[0,100],"spray":[0,100]}
const BANKS := ["bank","soil","grass"]
const DEFAULTS := {"width":86,"depth":66,"opacity":91,"speed":88,"curve":80,
	"bank":19,"fall_width":92,"foam":78,"spray":65,"tint":"308e98","material":"bank"}

var bodies := []
var error := ""
var source: Array
var terrain: Dictionary

static func valid(records: Variant) -> bool:
	if not records is Array:
		return false
	for rec in records:
		if not rec is Dictionary or not rec.get("lake") is bool or not rec.get("points") is Array:
			return false
		if rec.get("material") not in BANKS or not rec.get("tint") is String or not rec.tint.is_valid_html_color():
			return false
		for key in LIMITS:
			var v = rec.get(key)
			if typeof(v) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(v) or v < LIMITS[key][0] or v > LIMITS[key][1]:
				return false
		if rec.points.size() < (3 if rec.lake else 2):
			return false
		for pair in rec.points:
			if not pair is Array or pair.size()!=2:
				return false
			for v in pair:
				if typeof(v) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(v) or v<0 or v>=75000:
					return false
	return true

static func shape(rec: Dictionary) -> PackedVector2Array:
	var points := Plan.points(rec.points)
	return Terrain.rounded_trace(points,rec.lake,rec.curve*1.35)

static func distance(at: Vector2, body: Dictionary) -> float:
	var path: PackedVector2Array = body.path
	if body.rec.lake and Geometry2D.is_point_in_polygon(at,path):
		return -Terrain._distance(at,path,true)
	return Terrain._distance(at,path,body.rec.lake)-body.radius

# Skip search rings wholly underwater. Distances are signed relative to the
# same shoreline used for landing checks and collision.
func first_shore_ring(at: Vector2) -> int:
	var reach := 0.
	for body in bodies:
		if body.bounds.has_point(at):
			reach = maxf(reach,-distance(at,body))
	return maxi(12,floori(reach/12.)*12)

func hit(at: Vector2, margin: float) -> int:
	for i in range(bodies.size()-1,-1,-1):
		var body: Dictionary = bodies[i]
		if not body.bounds.grow(margin).has_point(at):
			continue
		var path: PackedVector2Array = body.path
		if body.rec.lake and Geometry2D.is_point_in_polygon(at,path):
			return i
		var radius: float = margin+body.radius
		for j in range(0 if body.rec.lake else 1,path.size()):
			if not body.segments[j].grow(radius).has_point(at):
				continue
			if at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at,path[j-1],path[j]))<=radius*radius:
				return i
	return -1

func build(records: Array, relief: RefCounted, plan: RefCounted) -> void:
	if is_same(records,source) and is_same(relief.source,terrain):
		return
	source = records
	terrain = relief.source
	bodies = []
	error = ""
	for rec in records:
		var line := shape(rec)
		var radius := 0. if rec.lake else float(rec.width)*.5
		var bounds := Rect2(line[0],Vector2.ZERO)
		for point in line:
			bounds = bounds.expand(point)
		var body := {"rec":rec,"path":line,"radius":radius,"falls":[],
			"bounds":bounds.grow(radius+rec.bank+48.)}
		if rec.lake:
			if Geometry2D.triangulate_polygon(line).is_empty():
				error = "حدود البحيرة متقاطعة أو مساحتها صغيرة"
				return
		else:
			if line[0].distance_to(line[-1]) < 4.:
				error = "مدّ المجرى بين نقطتين مختلفتين"
				return
			if relief.height_at(line[0]) < relief.height_at(line[-1]):
				line.reverse()
				body.path = line
			if not relief.blocks.is_empty():
				_find_drops(body,relief)
		var segments: Array[Rect2] = []
		for i in line.size():
			segments.append(Rect2(line[i-1],line[i]-line[i-1]).abs().grow(.01))
		body.segments = segments
		for feature in plan.features:
			if feature.color != Plan.DECK or not feature.bounds.intersects(body.bounds):
				continue
			var safe := float(rec.bank)+radius+6.
			var zones := Geometry2D.offset_polygon(line,safe) if rec.lake else Geometry2D.offset_polyline(line,safe,Geometry2D.JOIN_ROUND,Geometry2D.END_ROUND)
			for zone in zones:
				if not Geometry2D.intersect_polygons(zone,feature.poly).is_empty():
					error = "يتداخل الماء مع جسر قائم. أبعد المجرى أو قلّل العرض"
					return
		bodies.append(body)

func _find_drops(body: Dictionary, relief: RefCounted) -> void:
	var line: PackedVector2Array = body.path
	var prev := line[0]
	var h: float = relief.height_at(prev)
	var low := h
	var lip := prev
	var top := h
	var falling := false
	for i in range(1,line.size()):
		var steps := maxi(1,ceili(line[i-1].distance_to(line[i])/6.))
		for j in range(1,steps+1):
			var at := line[i-1].lerp(line[i],float(j)/steps)
			var level: float = relief.height_at(at)
			low = minf(low,level)
			if level-low > 6.:
				error = "المسار يصعد بعد الانخفاض. عدّل المجرى أو سوِّ الأرض أولًا"
				return
			var steep := h-level > prev.distance_to(at)*.48
			if steep and not falling:
				lip = prev
				top = h
			if falling and not steep:
				_add_drop(body,lip,prev,top-h)
			falling = steep
			prev = at
			h = level
	if falling:
		_add_drop(body,lip,prev,top-h)

static func _add_drop(body: Dictionary, lip: Vector2, foot: Vector2, drop: float) -> void:
	if drop >= 14. and lip.distance_to(foot)>3.:
		body.falls.append({"lip":lip,"foot":foot,"height":drop})

func mount_colliders(parent: Node2D) -> void:
	for body in bodies:
		var solid := StaticBody2D.new()
		solid.collision_mask = 0
		parent.add_child(solid)
		var path: PackedVector2Array = body.path
		if body.rec.lake:
			var polygon := CollisionPolygon2D.new()
			polygon.polygon = path
			solid.add_child(polygon)
			continue
		for i in range(1,path.size()):
			var segment := path[i]-path[i-1]
			var capsule := CapsuleShape2D.new()
			capsule.radius = body.radius
			capsule.height = body.rec.width+segment.length()
			var collider := CollisionShape2D.new()
			collider.position = path[i-1]+segment*.5
			collider.rotation = segment.angle()-PI*.5
			collider.shape = capsule
			solid.add_child(collider)
