@tool
extends Node2D
## Only authored placements enter the game. Randomness belongs to the editor action.

const Plan = preload("res://world_blockout/surface_plan.gd")
const MANIFEST := "res://assets/p9_nature/index.json"
const LABELS := {
	"oak_mature": "سنديانة ناضجة", "oak_sapling": "سنديانة فتية",
	"oak_spreading": "سنديانة عريضة", "birch": "بتولا", "willow": "صفصاف",
	"wild_pear": "كمثرى برية", "juniper": "عرعر", "dog_rose": "ورد بري",
	"blackthorn": "شجيرة شوك", "moss_boulder": "صخرة طحلبية",
	"split_boulder": "صخرة مشقوقة", "river_stones": "حصى نهري",
	"flat_slate": "حجر مسطّح", "meadow_fescue": "عشب مرج",
	"young_sedge": "سعد صغير", "creeping_bent": "عشب زاحف",
	"foxtail": "ذيل الثعلب", "red_clover": "نفل أحمر",
	"wild_daisy": "أقحوان", "field_poppy": "شقائق", "blue_chicory": "هندباء زرقاء",
	"reed": "قصب", "water_iris": "سوسن الماء", "bank_sedge": "سعد الضفاف"
}
const MEADOW_TREES := ["oak_mature", "oak_sapling", "oak_spreading", "wild_pear", "birch"]
const SHORE_TREES := ["willow", "birch", "oak_sapling", "wild_pear"]
const SHRUBS := ["juniper", "dog_rose", "blackthorn"]
const ROCKS := ["moss_boulder", "river_stones", "split_boulder", "flat_slate"]
const FLOWERS := ["wild_daisy", "red_clover", "blue_chicory", "field_poppy"]
const GRASS := ["meadow_fescue", "young_sedge", "creeping_bent", "foxtail"]
const REEDS := ["bank_sedge", "reed", "water_iris"]
const MAX_ITEMS := 4096
const MAX_TRIALS := 50000
const SHADOW := Color(0.065, 0.115, 0.13, 0.29)
const CONTACT := Color(0.06, 0.09, 0.06, 0.32)

static var _records: Dictionary = {}
static var _textures: Dictionary = {}
static var _atlas: ImageTexture
static var _atlas_regions := {}
static var _atlas_textures := {}
static var _clearance := {}

static func library() -> Dictionary:
	return LABELS.duplicate()

static func _record(id: String) -> Dictionary:
	if _records.is_empty():
		var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		for row: Dictionary in entries:
			if LABELS.has(row.name):
				_records[row.name] = row
	return _records[id]

static func _pixel_step(id: String) -> int:
	# Sample tall decorative plants on the game pixel grid. Their source
	# canvases are twice the height of Carlos and have no collision geometry.
	return 2 if id in REEDS or id in FLOWERS or id == "foxtail" else 1

static func warm_up(items: Array) -> void:
	for item in items:
		if not _textures.has(item.id):
			texture(item.id)

static func texture(id: String) -> Texture2D:
	if not LABELS.has(id):
		return null
	if not _textures.has(id):
		var source: Texture2D = load("res://" + str(_record(id).png))
		if _pixel_step(id) == 2:
			var image := source.get_image()
			image.resize(image.get_width()/2, image.get_height()/2, Image.INTERPOLATE_NEAREST)
			_textures[id] = ImageTexture.create_from_image(image)
		else:
			_textures[id] = source
	return _textures[id]

static func visual_rect(id: String) -> Rect2:
	if not LABELS.has(id):
		return Rect2()
	var record := _record(id)
	var step := float(_pixel_step(id))
	return Rect2((-Plan.point(record.pivot)/step).round(), Plan.point(record.size)/step)

static func footprint(id: String) -> Vector2:
	if not LABELS.has(id):
		return Vector2.ZERO
	var dims = _record(id).get("footprint")
	return Plan.point(dims) if dims is Array and dims.size() == 2 else Vector2.ZERO

const PATH_GAP := 8.0

static func path_clearance(id: String) -> float:
	if id.is_empty():
		return PATH_GAP
	if not _clearance.has(id):
		# A circle enclosing the collision rectangle remains safe after rotation.
		_clearance[id] = PATH_GAP + maxf(footprint(id).length(), visual_rect(id).size.x) * 0.5
	return _clearance[id]

static func prepare_paths(strokes: Array) -> Array:
	var paths := []
	for stroke in strokes:
		if not stroke.get("path", false) or stroke.kind == "erase" or stroke.points.is_empty():
			continue
		var points := Plan.points(stroke.points)
		var bounds := Rect2(points[0], Vector2.ZERO)
		for point in points:
			bounds = bounds.expand(point)
		paths.append({"line":points, "radius":stroke.radius, "bounds":bounds.grow(stroke.radius)})
	return paths

static func on_path(at: Vector2, paths: Array, id := "") -> bool:
	var gap := path_clearance(id)
	for path in paths:
		if not path.bounds.grow(gap + 1.0).has_point(at):
			continue
		if brush_hits(at, path.line, path.radius + gap):
			return true
	return false

# Only the changed corridor can displace existing placements. Candidate
# positions must also clear every other path, obstacle and terrain exclusion.
static func clear_paths(plan: RefCounted, items: Array, changed: Array, paths: Array) -> Dictionary:
	var result := {"moved":0, "pinned":0, "blocked":0, "first_pin":Vector2.ZERO}
	var occupied := {}
	var conflicts := []
	for index in items.size():
		var item: Dictionary = items[index]
		var at := Vector2(item.x, item.y)
		if on_path(at, changed, item.id):
			if item.pinned:
				if result.pinned == 0:
					result.first_pin = at
				result.pinned += 1
			else:
				conflicts.append(index)
				continue
		_remember(occupied, 128.0, item.id, at)
	# Give the largest footprints first choice of the limited clear ground.
	conflicts.sort_custom(func(a,b):
		var left := _extent(items[a].id)
		var right := _extent(items[b].id)
		return a < b if left == right else left > right)
	for index in conflicts:
		var item: Dictionary = items[index]
		var at := Vector2(item.x, item.y)
		var target := _find_shoulder(plan, item.id, at, changed, paths, occupied)
		if not target.is_finite():
			result.blocked += 1
			target = at
		else:
			var moved := item.duplicate()
			moved.x = target.x
			moved.y = target.y
			items[index] = moved
			result.moved += 1
		_remember(occupied, 128.0, item.id, target)
	return result

static func _find_shoulder(plan: RefCounted, id: String, at: Vector2,
		changed: Array, paths: Array, occupied: Dictionary) -> Vector2:
	var gap := path_clearance(id)
	var nearest := INF
	var anchor := at
	var normal := Vector2.UP
	var reach := 0.0
	for path in changed:
		if not path.bounds.grow(gap + 1.0).has_point(at):
			continue
		var points: PackedVector2Array = path.line
		for i in range(1, points.size()):
			var a := points[i - 1]
			var b := points[i]
			if a == b:
				continue
			var point := Geometry2D.get_closest_point_to_segment(at, a, b)
			var distance := at.distance_to(point)
			if distance < nearest and distance <= path.radius + gap:
				nearest = distance
				anchor = point
				normal = a.direction_to(b).orthogonal()
				reach = path.radius + gap + 2.0
	if normal.dot(at - anchor) < 0:
		normal = -normal
	# Alternate banks before expanding the local search along the tangent.
	# Search up to about a quarter tile for large trees in dense groves.
	for ring in range(34):
		for offset in range(-ring, ring + 1):
			for side in [1.0, -1.0]:
				var across: float = (reach + (ring - absi(offset)) * 14.0) * side
				var candidate := (anchor + normal * across + normal.orthogonal() * (offset * 16.0)).round()
				if not _separated(occupied, 128.0, 12.0, id, candidate):
					continue
				if not on_path(candidate, paths, id) and allowed(plan, id, candidate):
					return candidate
	return Vector2.INF

static func _near_feature(at: Vector2, feature: Dictionary, margin: float) -> bool:
	if not feature.bounds.grow(margin).has_point(at):
		return false
	var polygon: PackedVector2Array = feature.poly
	if Geometry2D.is_point_in_polygon(at, polygon):
		return true
	for i in polygon.size():
		var nearest := Geometry2D.get_closest_point_to_segment(at, polygon[i - 1], polygon[i])
		if at.distance_squared_to(nearest) <= margin * margin:
			return true
	return false

static func _protected(feature: Dictionary) -> bool:
	return feature.solid or feature.color in [Plan.ROAD, Plan.DECK, Color("#9d987d"), Color("#a3967d")]

static func allowed(plan: RefCounted, id: String, at: Vector2) -> bool:
	if not LABELS.has(id) or not at.is_finite() or not plan.bounds.has_point(at):
		return false
	# The circumradius protects the same footprint at any user-defined angle.
	var radius := footprint(id).length() * 0.5
	if plan.water != null and plan.water.hit(at,maxf(4.,radius))>=0:
		return false
	if plan.relief != null and not plan.relief.clear_placement(at,maxf(4.0,radius)):
		return false
	var tile := Plan.tile_at(at)
	if radius > 0.0 and not plan.tile_bounds(tile).grow(-radius).has_point(at):
		return false
	var margin := maxf(3.0, radius + 2.0)
	var first := Plan.tile_at(at - Vector2.ONE * margin)
	var last := Plan.tile_at(at + Vector2.ONE * margin)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for index in plan.indices(Vector2i(x, y)):
				var feature: Dictionary = plan.features[index]
				if _protected(feature) and _near_feature(at, feature, margin):
					return false
	return true

static func _near_water(plan: RefCounted, at: Vector2) -> bool:
	const BANK_WIDTH := 135.0
	if plan.water != null and plan.water.hit(at,BANK_WIDTH)>=0:
		return true
	var first := Plan.tile_at(at - Vector2.ONE * BANK_WIDTH)
	var last := Plan.tile_at(at + Vector2.ONE * BANK_WIDTH)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for index in plan.indices(Vector2i(x, y)):
				var feature: Dictionary = plan.features[index]
				if feature.color == Plan.WATER and _near_feature(at, feature, BANK_WIDTH):
					return true
	return false

static func _choose(rng: RandomNumberGenerator, shore: bool, river: bool, diversity: float) -> String:
	var roll := rng.randf()
	var variants: Array
	if roll < 0.16:
		variants = SHORE_TREES if shore else MEADOW_TREES
	elif roll < 0.26:
		variants = SHRUBS
	elif roll < (0.42 if river else 0.32):
		variants = ROCKS
	elif shore and roll < 0.68:
		variants = REEDS
	elif roll > 0.84:
		variants = FLOWERS
	else:
		variants = GRASS
	var last := roundi((variants.size() - 1) * diversity)
	return variants[rng.randi_range(0, last)]

static func _extent(id: String) -> float:
	var record := _record(id)
	# Reserve some crown space for trees without banning undergrowth around them.
	if record.category == "trees":
		return float(record.size[0]) * 0.40
	if record.category in ["shrubs", "rocks"]:
		return float(record.size[0]) * 0.33
	return 5.0

static func _remember(grid: Dictionary, cell_size: float, id: String, pos: Vector2) -> void:
	var key := Vector2i((pos / cell_size).floor())
	if not grid.has(key):
		grid[key] = []
	grid[key].append(Vector3(pos.x, pos.y, _extent(id)))

static func _separated(grid: Dictionary, cell_size: float, spacing: float, id: String, pos: Vector2) -> bool:
	var cell := Vector2i((pos / cell_size).floor())
	var radius := _extent(id)
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var nearby: Array = grid.get(Vector2i(x, y), [])
			for other: Vector3 in nearby:
				var gap := maxf(spacing, other.z + radius)
				if pos.distance_squared_to(Vector2(other.x, other.y)) < gap * gap:
					return false
	return true

static func generate(plan: RefCounted, zone: Dictionary, obstacles: Array) -> Array:
	var polygon := Plan.points(zone.points)
	var density := clampf(float(zone.density), 0.0, 1.0)
	if polygon.size() < 3 or density == 0.0:
		return []
	var spacing := maxf(8.0, float(zone.spacing))
	var diversity := clampf(float(zone.diversity), 0.0, 1.0)
	var river: bool = zone.preset == "river"
	var paths: Array = zone.get("paths", [])
	var rect := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		rect = rect.expand(point)
	rect = rect.intersection(plan.bounds)
	if not rect.has_area():
		return []
	# One seed across the entire selection. Partition only after acceptance.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(zone.seed)
	var field := FastNoiseLite.new()
	field.seed = int(zone.seed)
	field.frequency = 0.0045
	field.fractal_octaves = 2
	var grid := {}
	var cell_size := maxf(128.0, spacing)
	for existing: Dictionary in obstacles:
		if LABELS.has(existing.id):
			_remember(grid, cell_size, existing.id, Vector2(existing.x, existing.y))
	var result := []
	var trials := mini(MAX_TRIALS, ceili(2.6 * density * rect.get_area() / (spacing * spacing)))
	for trial in trials:
		var at := (rect.position + rect.size * Vector2(rng.randf(), rng.randf())).round()
		if not Geometry2D.is_point_in_polygon(at, polygon):
			continue
		var shore := river and _near_water(plan, at)
		var coverage := 0.38 + 0.85 * field.get_noise_2dv(at)
		if river:
			coverage *= 1.9 if shore else 0.65
		if rng.randf() > clampf(coverage, 0.05, 0.96):
			continue
		var id := _choose(rng, shore, river, diversity)
		if on_path(at, paths, id) or not _separated(grid, cell_size, spacing, id, at) or not allowed(plan, id, at):
			continue
		result.append({"id": id, "x": at.x, "y": at.y, "angle": 0.0, "pinned": false, "zone": int(zone.uid)})
		_remember(grid, cell_size, id, at)
		if result.size() >= MAX_ITEMS:
			break
	return result


static func brush_hits(at: Vector2, points: PackedVector2Array, radius: float) -> bool:
	var radius_squared := radius * radius
	if at.distance_squared_to(points[0]) <= radius_squared:
		return true
	for index in range(1, points.size()):
		var closest := Geometry2D.get_closest_point_to_segment(at, points[index - 1], points[index])
		if at.distance_squared_to(closest) <= radius_squared:
			return true
	return false

static func generate_mix(plan: RefCounted, settings: Dictionary, obstacles: Array,
		brush: PackedVector2Array = PackedVector2Array(), radius := 0.0) -> Array:
	var density := clampf(float(settings.density), 0.0, 1.0)
	var spacing := clampf(float(settings.spacing), 8.0, 140.0)
	var diversity := clampf(float(settings.diversity), 0.0, 1.0)
	var recipe: Dictionary = settings.mix
	var choices: Array[String] = []
	var weights: Array[float] = []
	var total := 0.0
	for id in LABELS:
		var entry: Dictionary = recipe.get(id, {})
		var weight := clampf(float(entry.get("weight", 0)), 0.0, 100.0)
		if weight > 0.0 and float(entry.get("density", 0)) > 0.0:
			total += weight
			choices.append(id)
			weights.append(total)
	if total <= 0.0 or density <= 0.0:
		return []
	var polygon := Plan.points(settings.points)
	var is_brush := not brush.is_empty()
	var outline := brush if is_brush else polygon
	if outline.is_empty():
		return []
	var rect := Rect2(outline[0], Vector2.ZERO)
	var lengths := PackedFloat32Array([0])
	for index in range(1, outline.size()):
		rect = rect.expand(outline[index])
		lengths.append(lengths[-1] + outline[index - 1].distance_to(outline[index]))
	var area := rect.get_area()
	if is_brush:
		rect = rect.grow(radius)
		area = PI * radius * radius + 2.0 * radius * lengths[-1]
	rect = rect.intersection(plan.bounds)
	if not rect.has_area():
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(settings.seed)
	var field := FastNoiseLite.new()
	field.seed = int(settings.seed)
	field.frequency = 0.0045
	field.fractal_octaves = 2
	const CELL_SIZE := 256.0
	var grid := {}
	var species := {}
	for id in choices:
		species[id] = {}
	var nearby := rect.grow(CELL_SIZE)
	for existing: Dictionary in obstacles:
		var at := Vector2(existing.x, existing.y)
		if not nearby.has_point(at) or not LABELS.has(existing.id):
			continue
		_remember(grid, CELL_SIZE, existing.id, at)
		if species.has(existing.id):
			_remember(species[existing.id], CELL_SIZE, existing.id, at)
	var result := []
	var trials := mini(int(settings.get("trial_limit", MAX_TRIALS)), ceili(2.6 * density * minf(area, rect.get_area()) / (spacing * spacing)))
	for trial in trials:
		var at: Vector2
		if is_brush:
			var along := rng.randf() * lengths[-1]
			var segment := clampi(lengths.bsearch(along), 1, maxi(1, brush.size() - 1))
			var center := brush[0]
			if brush.size() > 1 and lengths[segment] > lengths[segment - 1]:
				center = brush[segment - 1].lerp(brush[segment],
					(along - lengths[segment - 1]) / (lengths[segment] - lengths[segment - 1]))
			at = (center + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius).round()
		else:
			at = (rect.position + rect.size * Vector2(rng.randf(), rng.randf())).round()
			if not Geometry2D.is_point_in_polygon(at, polygon):
				continue
		if not plan.bounds.has_point(at):
			continue
		var id := choices[mini(weights.bsearch(rng.randf() * total), choices.size() - 1)]
		var entry: Dictionary = recipe[id]
		var clump := clampf(0.53 + 0.85 * field.get_noise_2dv(at), 0.12, 0.95)
		if rng.randf() > clampf(float(entry.density), 0.0, 1.0) * lerpf(0.82, clump, diversity):
			continue
		var gap := clampf(float(entry.spacing), 0.0, 140.0)
		if on_path(at, settings.paths, id) or not _separated(grid, CELL_SIZE, spacing, id, at):
			continue
		if gap > spacing and not _separated(species[id], CELL_SIZE, gap, id, at):
			continue
		if not allowed(plan, id, at):
			continue
		result.append({"id": id, "x": at.x, "y": at.y, "angle": 0.0, "pinned": false, "zone": int(settings.uid)})
		_remember(grid, CELL_SIZE, id, at)
		_remember(species[id], CELL_SIZE, id, at)
		if result.size() >= MAX_ITEMS:
			break
	return result

# Editor tiles use two textured meshes instead of one canvas draw per prop and
# shadow. The original texture pixels, anchors, projection and depth order remain.
static func _build_atlas() -> void:
	const WIDTH := 1024
	var images := {}
	var pen := Vector2i(2, 2)
	var row_height := 0
	for id in LABELS:
		var image := texture(id).get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		if pen.x + image.get_width() + 2 > WIDTH:
			pen = Vector2i(2, pen.y + row_height + 2)
			row_height = 0
		_atlas_regions[id] = Rect2i(pen, image.get_size())
		images[id] = image
		pen.x += image.get_width() + 2
		row_height = maxi(row_height, image.get_height())
	var atlas := Image.create_empty(WIDTH, pen.y + row_height + 2, false, Image.FORMAT_RGBA8)
	atlas.set_pixel(0, 0, Color.WHITE)
	for id in images:
		var region: Rect2i = _atlas_regions[id]
		atlas.blit_rect(images[id], Rect2i(Vector2i.ZERO, region.size), region.position)
	_atlas = ImageTexture.create_from_image(atlas)

var sky: ColorRect

func _configure_batches(items: Array, gameplay: bool) -> void:
	if items.is_empty():
		return
	if _atlas == null:
		_build_atlas()
	var shadows := MeshBatch.new()
	var sprites := MeshBatch.new()
	var body := StaticBody2D.new() if gameplay else null
	if body:
		y_sort_enabled = true
		body.collision_mask = 0
		add_child(body)
	var order := range(items.size())
	if not gameplay:
		order.sort_custom(func(a, b):
			return a < b if items[a].y == items[b].y else float(items[a].y) < float(items[b].y))
	var atlas_size := _atlas.get_size()
	for index in order:
		var item: Dictionary = items[index]
		var id: String = item.id
		if not _atlas_regions.has(id):
			continue
		var pos := Vector2(item.x, item.y)
		var bounds := Rect2(visual_rect(id).position, texture(id).get_size())
		var region: Rect2 = Rect2(_atlas_regions[id])
		var uv := Rect2(region.position / atlas_size, region.size / atlas_size)
		var pose := Transform2D(float(item.angle), pos)
		var plant: bool = _record(id).category != "rocks"
		if gameplay:
			_add_play_sprite(id, bounds, pose, body)
			if sky:
				sprites.quad(bounds, uv, pose, Color.WHITE)
		else:
			sprites.quad(bounds, uv, pose, Color.WHITE, 1 if sky and plant else 0, item.angle)
		var small: bool = _record(id).category in ["grassland", "riparian"]
		var shade := Color(SHADOW, 0.17) if small else SHADOW
		var projection := Transform2D(Vector2(0.87, -0.05), Vector2(-0.46, -0.29), pos)
		shadows.quad(bounds, uv, projection * Transform2D(float(item.angle), Vector2.ZERO), shade, 2 if sky else 0, item.angle)
		if not small:
			var radius := clampf(visual_rect(id).size.x * 0.23, 7.0, 21.0)
			shadows.contact(pos, Vector2(radius, radius * 0.28), Vector2(0.5, 0.5) / atlas_size)
	for batch in [shadows] if gameplay else [shadows, sprites]:
		var layer := MeshInstance2D.new()
		layer.mesh = batch.mesh()
		layer.texture = _atlas
		if sky:
			layer.material = sky.shadows if batch == shadows else sky.canopy
		if sky and batch==sprites:
			sky.field.foliage(layer,layer.mesh,_atlas)
		layer.z_index = -1 if batch == shadows else 0
		add_child(layer)
	if gameplay and sky:
		sky.field.foliage(self,sprites.mesh(),_atlas)

class MeshBatch:
	var positions := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func quad(rect: Rect2, uv: Rect2, pose: Transform2D, tint: Color, mode := 0, angle := 0.) -> void:
		var base := positions.size()
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			positions.append(pose * (rect.position + rect.size * corner))
			uvs.append(uv.position + uv.size * corner)
			var color := tint
			if mode==2:
				var local: Vector2 = (rect.position+rect.size*corner).rotated(angle)
				color = Color(.5+local.x/256.,.5+local.y/256.,1.,tint.a)
			elif mode==1:
				color.r = clampf(-(rect.position.y+rect.size.y*corner.y)*.0114,0.,.98)
			colors.append(color)
		for index in [0, 1, 2, 0, 2, 3]:
			indices.append(base + index)

	const SIDES := 64
	static var disc := PackedVector2Array()
	static var disc_colors := PackedColorArray()
	static var disc_uvs := PackedVector2Array()
	static var disc_indices := {}

	func contact(at: Vector2, radius: Vector2, texel: Vector2) -> void:
		if disc.is_empty():
			disc.append(Vector2.ZERO)
			for side in SIDES:
				disc.append(Vector2.from_angle(side * TAU / SIDES))
			disc_colors.resize(disc.size())
			disc_colors.fill(CONTACT)
			disc_uvs.resize(disc.size())
			disc_uvs.fill(texel)
		var base := positions.size()
		if not disc_indices.has(base):
			# Limit the index cache across repeated edits and tile reloads.
			if disc_indices.size() >= 4096:
				disc_indices.clear()
			var triangles := PackedInt32Array()
			for side in SIDES:
				triangles.append(base)
				triangles.append(base + side + 1)
				triangles.append(base + ((side + 1) % SIDES) + 1)
			disc_indices[base] = triangles
		positions.append_array(Transform2D(0.0, radius, 0.0, at) * disc)
		uvs.append_array(disc_uvs)
		colors.append_array(disc_colors)
		indices.append_array(disc_indices[base])

	func mesh() -> ArrayMesh:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = positions
		data[Mesh.ARRAY_TEX_UV] = uvs
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		if not indices.is_empty():
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		return result

var _bands := {}

var relief: RefCounted
var crowns: Array[Sprite2D] = []

func reveal_player(feet: Vector2, depth: int) -> void:
	# Only soften a foreground crown when it actually covers the actor.
	for tree in crowns:
		var front := tree.z_index > depth or (tree.z_index == depth and tree.position.y >= feet.y)
		var head := tree.to_local(feet-Vector2(0,13))
		tree.self_modulate.a = .42 if front and tree.get_rect().has_point(head) else 1.0

func configure(items: Array, collision: bool) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if collision:
		_configure_batches(items, true)
		return
	# Horizontal strips preserve depth order and let a local stroke reuse
	# the rest of a dense tile. Keep both passes per strip in the same order.
	var groups := {}
	for item in items:
		var row := floori(item.y / 160.0)
		if not groups.has(row):
			groups[row] = []
		groups[row].append(item)
	for row in _bands.keys():
		if not groups.has(row) or groups[row] != _bands[row].items:
			for node in _bands[row].nodes:
				remove_child(node)
				node.queue_free()
			_bands.erase(row)
	var rows := groups.keys()
	rows.sort()
	var index := 0
	for row in rows:
		if not _bands.has(row):
			var first := get_child_count()
			_configure_batches(groups[row], false)
			_bands[row] = {"items":groups[row],"nodes":get_children().slice(first)}
		for node in _bands[row].nodes:
			move_child(node, index)
			index += 1

# Share the atlas across depth-sorted sprites so the player can pass behind
# individual trees. Collision still uses the original anchor and rotation.
func _add_play_sprite(id: String, bounds: Rect2, pose: Transform2D, body: StaticBody2D) -> void:
	if not _atlas_textures.has(id):
		var region := AtlasTexture.new()
		region.atlas = _atlas
		region.region = Rect2(_atlas_regions[id])
		_atlas_textures[id] = region
	var sprite := Sprite2D.new()
	sprite.texture = _atlas_textures[id]
	sprite.centered = false
	sprite.offset = bounds.position
	sprite.transform = pose
	if sky and _record(id).category != "rocks":
		sprite.material = sky.canopy
	if relief != null:
		sprite.z_index = relief.depth(pose.origin)
		if _record(id).category == "trees":
			crowns.append(sprite)
	add_child(sprite)
	var size := footprint(id)
	if size != Vector2.ZERO:
		var shape := RectangleShape2D.new()
		shape.size = size
		var collider := CollisionShape2D.new()
		collider.shape = shape
		collider.transform = pose
		body.add_child(collider)

# Relocate free plants only within the neighbourhood. A pin or a crowded
# cliff cancels the entire edit, including any provisional relocations.
static func clear_surface(plan: RefCounted, items: Array, paths: Array, flooding := false) -> Vector2:
	var occupied := {}
	var conflicts := []
	for i in items.size():
		var item: Dictionary = items[i]
		var at := Vector2(item.x,item.y)
		var radius := maxf(4.,footprint(item.id).length()*.5)
		var clear: bool = plan.water.hit(at,radius)<0 if flooding else plan.relief.clear_placement(at,radius)
		if clear:
			_remember(occupied,128.,item.id,at)
		elif item.pinned:
			return at
		else:
			conflicts.append(i)
	for i in conflicts:
		var item: Dictionary = items[i]
		var at := Vector2(item.x,item.y)
		var found := false
		var start: int = plan.water.first_shore_ring(at) if flooding else 12
		for radius in range(start,start+157,12):
			for side in 16:
				var target := (at+Vector2.from_angle(side*TAU/16.)*radius).round()
				if not allowed(plan,item.id,target) or on_path(target,paths,item.id):
					continue
				if not _separated(occupied,128.,10.,item.id,target):
					continue
				var moved := item.duplicate()
				moved.x = target.x
				moved.y = target.y
				items[i] = moved
				_remember(occupied,128.,item.id,target)
				found = true
				break
			if found:
				break
		if not found:
			return at
	return Vector2.INF
