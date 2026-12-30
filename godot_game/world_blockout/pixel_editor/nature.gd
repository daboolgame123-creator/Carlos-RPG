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

static func on_path(at: Vector2, paths: Array) -> bool:
	for path: Dictionary in paths:
		if not path.get("path", false) or path.kind == "erase":
			continue
		var points: Array = path.points
		var margin := float(path.radius) + 8.0
		for i in points.size():
			var first := Plan.point(points[i])
			var second := Plan.point(points[mini(i + 1, points.size() - 1)])
			var nearest := first if first == second else Geometry2D.get_closest_point_to_segment(at, first, second)
			if at.distance_squared_to(nearest) <= margin * margin:
				return true
	return false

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
		if not Geometry2D.is_point_in_polygon(at, polygon) or on_path(at, paths):
			continue
		var shore := river and _near_water(plan, at)
		var coverage := 0.38 + 0.85 * field.get_noise_2dv(at)
		if river:
			coverage *= 1.9 if shore else 0.65
		if rng.randf() > clampf(coverage, 0.05, 0.96):
			continue
		var id := _choose(rng, shore, river, diversity)
		if not _separated(grid, cell_size, spacing, id, at) or not allowed(plan, id, at):
			continue
		result.append({"id": id, "x": at.x, "y": at.y, "angle": 0.0, "pinned": false, "zone": int(zone.uid)})
		_remember(grid, cell_size, id, at)
		if result.size() >= MAX_ITEMS:
			break
	return result

func configure(items: Array, collision: bool) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	y_sort_enabled = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shadows := Node2D.new()
	shadows.z_index = -1
	shadows.draw.connect(_draw_shadows.bind(shadows, items))
	add_child(shadows)
	var body := StaticBody2D.new() if collision else null
	if body:
		body.collision_mask = 0
		add_child(body)
	for item: Dictionary in items:
		if not LABELS.has(item.id):
			continue
		var sprite := Sprite2D.new()
		sprite.texture = texture(item.id)
		sprite.centered = false
		sprite.offset = visual_rect(item.id).position
		sprite.rotation = float(item.angle)
		sprite.position = Vector2(item.x, item.y)
		add_child(sprite)
		var size := footprint(item.id)
		if body and size != Vector2.ZERO:
			var shape := RectangleShape2D.new()
			shape.size = size
			var collider := CollisionShape2D.new()
			collider.shape = shape
			collider.transform = sprite.transform
			body.add_child(collider)

func _draw_shadows(layer: Node2D, items: Array) -> void:
	for item: Dictionary in items:
		if not LABELS.has(item.id):
			continue
		var id: String = item.id
		var at := Vector2(item.x, item.y)
		var category: String = _record(id).category
		var is_small := category in ["grassland", "riparian"]
		var tint := SHADOW
		if is_small:
			tint.a = 0.17
		# Project the sprite silhouette from its original pixel anchor, in one light direction.
		var light := Transform2D(Vector2(0.87, -0.05), Vector2(-0.46, -0.29), at)
		layer.draw_set_transform_matrix(light * Transform2D(float(item.angle), Vector2.ZERO))
		layer.draw_texture(texture(id), visual_rect(id).position, tint)
		if not is_small:
			var contact := clampf(visual_rect(id).size.x * 0.23, 7.0, 21.0)
			layer.draw_set_transform(at, 0.0, Vector2(1.0, 0.28))
			layer.draw_circle(Vector2.ZERO, contact, CONTACT)
	layer.draw_set_transform(Vector2.ZERO)
