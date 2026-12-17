extends Node2D
## A detached interior scene. The surface simulation and its actors retain
## their canonical coordinates and ownership; no copy of the world is made.
const REGION_ID := &"rock_cave"
const GOBLIN_ID := &"goblin_cave"
const LEGACY_GOBLIN_HOME := Vector2(2656,845)
const ORIGIN := Vector2(8192, 4096)
# Keep ORIGIN as the immutable coordinate anchor used by existing saves.
const BOUNDS := Rect2(7936, 3712, 1536, 1152)
const TILE := 32
const GRID := Vector2i(48, 36)
const CELL_MIN := Vector2i(-8, -12)
const CELL_END := CELL_MIN + GRID
const OUTSIDE_PORTAL := Vector2(2656, 882)
const RETURN_POINT := Vector2(2656, 910)
const ARRIVAL := ORIGIN + Vector2(480, 644)
const EXIT_POINT := ORIGIN + Vector2(480, 688)
const GOBLIN_HOME := ORIGIN + Vector2(480,300)
const ARCHER_ID := &"cave_archer"
const ARCHER_HOME := ORIGIN + Vector2(848,380)
const GUARDIAN_ID := &"cave_guardian"
const GUARDIAN_HOME := ORIGIN + Vector2(128,128)
# New optional encounters in the 07D1 wings; original homes are immutable.
const MINE_GOBLIN_ID := &"cave_mine_goblin"
const MINE_GOBLIN_HOME := ORIGIN + Vector2(-176,272)
const MINE_CACHE_POINT := ORIGIN + Vector2(-192,224)
const DEEP_ARCHER_ID := &"cave_deep_archer"
const DEEP_ARCHER_HOME := ORIGIN + Vector2(1200,368)
# A single optional landmark in the existing west alcove, not new terrain.
const CHEST_POINT := ORIGIN + Vector2(880,224)
const BLADE_POINT := CHEST_POINT + Vector2(0, 11)
const GroundLootView = preload("res://ground_loot_view.gd")
const INSCRIPTION_ID := &"rock_cave_wayfarer"
const INSCRIPTION_POINT := ORIGIN + Vector2(160,350)
const INSCRIPTION_TITLE := "نقش الرحّال"
const INSCRIPTION_TEXT := "من ضل الطريق فليتبع المصابيح جنوبًا؛ عندها بوابة العودة."
const SECRET_ID := &"rock_cave_hidden_vault"
const SECRET_SWITCH := ORIGIN + Vector2(-128,-80)
const SECRET_CHEST := ORIGIN + Vector2(-144,-272)
# The bottom edge matches the old wall boundary, so a blocked player
# cannot enter even the first hidden tile or save an undiscovered position.
const SECRET_GATE := Rect2(-160,-112,64,16)
# Entirely new tiles; never close a previously walkable position.
const SECRET_FLOORS := [Rect2i(-7,-10,6,6),Rect2i(-5,-4,2,1)]
const GATE := Rect2(384, 682, 192, 12)
const AMBIENT := Color(0.54, 0.58, 0.69)
const FLOORS := [
	Rect2i(12, 18, 6, 4), Rect2i(14, 12, 2, 7), Rect2i(7, 5, 16, 8),
	Rect2i(22, 8, 4, 3), Rect2i(25, 6, 3, 7), Rect2i(4, 8, 4, 4),
	# Northwest chamber and two-tile approach; old floors/rocks stay intact.
	Rect2i(1, 1, 6, 6), Rect2i(6, 5, 2, 2),
	# West: mine, connecting tunnel and reserved exploration alcove.
	Rect2i(-7, 6, 9, 6), Rect2i(1, 9, 4, 2),
	Rect2i(-7, -3, 6, 6), Rect2i(-5, 3, 2, 4), Rect2i(-2, -2, 4, 2),
	# North: extend guardian chamber; quiet antechamber.
	Rect2i(1, -9, 10, 11), Rect2i(14, -3, 8, 6),
	Rect2i(17, 2, 2, 4), Rect2i(10, -2, 5, 2),
	# East: preserve the original archer retreat wall by connecting above it.
	Rect2i(27, 6, 5, 2), Rect2i(31, 3, 8, 10),
	Rect2i(30, -2, 3, 6), Rect2i(21, -2, 10, 2),
]
const ROCKS := [Vector2i(9, 6), Vector2i(20, 11), Vector2i(13, 8), Vector2i(26, 7)]
const TORCHES := [
	Vector2(410, 625), Vector2(550, 625), Vector2(454, 544),
	Vector2(276, 210), Vector2(680, 210), Vector2(372, 370), Vector2(162, 310),
	Vector2(64, 76), Vector2(192, 76),
	Vector2(-198, 280), Vector2(24, 318), Vector2(-182, -72),
	Vector2(78, -248), Vector2(280, -248), Vector2(514, -80),
	Vector2(752, -48), Vector2(1008, 118), Vector2(1200, 368),
]
const CRYSTALS := [Vector2(850, 270), Vector2(837, 375), Vector2(608, 198)]
# Reuse a solid rock for the prominent landmark; no saved-position change.
const CENTRAL_CRYSTAL := Vector2(432, 278)
const TerrainBatch = preload("res://cave_terrain_batch.gd")
static var _glow_texture: GradientTexture2D
var _terrain_batch: RefCounted
var _terrain_batched := true
var _unshaded_backing: CanvasItemMaterial

# Low only: remove per-light work on the continuous dark field behind all
# opaque detailed terrain. Preserve the ambient tint, every world light,
# actor, lit tile, crystal, prop, collider and the player/secret light.
func set_cave_quality(value: int) -> void:
	if _terrain_batch==null or not _terrain_batch.valid: return
	var backing: Node2D=_terrain_batch.backing
	if not is_instance_valid(backing): return
	if value==0:
		if _unshaded_backing==null:
			_unshaded_backing=CanvasItemMaterial.new()
			_unshaded_backing.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
		backing.material=_unshaded_backing
		backing.self_modulate=AMBIENT
	else:
		backing.material=null
		backing.self_modulate=Color.WHITE

# Diagnostic A/B switch only; production always starts with batching.
# This does not change terrain, collision, light objects or save state.
func set_terrain_batched(value: bool) -> void:
	if _terrain_batched==value: return
	_terrain_batched=value
	if _terrain_batch:
		for layer in _terrain_batch.layers: layer.visible=value
	queue_redraw()
var chest_opened := false
var _blade_on_ground: GroundLootView
var mine_cache_opened := false
var secret_revealed := false
var secret_chest_opened := false
var _secret_gate: CollisionShape2D
var _secret_light: PointLight2D

func set_blade_on_ground(value: bool) -> void:
	if value and not is_instance_valid(_blade_on_ground):
		_blade_on_ground = GroundLootView.new()
		add_child(_blade_on_ground)
		_blade_on_ground.global_position = BLADE_POINT
		_blade_on_ground.configure([&"wayfarer_blade"])
	if is_instance_valid(_blade_on_ground): _blade_on_ground.visible = value

func set_chest_opened(value: bool) -> void:
	if chest_opened == value: return
	chest_opened = value
	queue_redraw()

func set_mine_cache_opened(value: bool) -> void:
	if mine_cache_opened == value: return
	mine_cache_opened = value
	queue_redraw()

func set_secret_state(revealed: bool, opened: bool) -> void:
	if secret_revealed == revealed and secret_chest_opened == opened: return
	secret_revealed = revealed
	secret_chest_opened = opened
	if is_instance_valid(_secret_gate): _secret_gate.set_deferred("disabled",revealed)
	if is_instance_valid(_secret_light): _secret_light.visible = revealed
	queue_redraw()

static func secret_cell(cell: Vector2i) -> bool:
	for rect in SECRET_FLOORS:
		if rect.has_point(cell): return true
	return false

static func secret_position(point: Vector2) -> bool:
	var local := (point-ORIGIN)/float(TILE)
	return secret_cell(Vector2i(floori(local.x),floori(local.y)))

static func contains(point: Vector2) -> bool:
	return BOUNDS.has_point(point)

static func legacy_goblin(data: Dictionary) -> bool:
	return data.get("id") == GOBLIN_ID and data.get("region") == &"hollow" and data.get("home") == LEGACY_GOBLIN_HOME

static func walkable_cell(cell: Vector2i) -> bool:
	if cell in ROCKS: return false
	for rect in FLOORS:
		if rect.has_point(cell): return true
	return secret_cell(cell)

static func contains_floor(point: Vector2) -> bool:
	if not contains(point): return false
	var local := (point - ORIGIN) / float(TILE)
	return walkable_cell(Vector2i(floori(local.x), floori(local.y)))

static func make_light(point: Vector2, tint: Color, energy: float, size: float) -> PointLight2D:
	if _glow_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.38, 0.74, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.65), Color(1,1,1,0.15), Color(1,1,1,0)])
		_glow_texture = GradientTexture2D.new()
		_glow_texture.gradient = gradient
		_glow_texture.width = 128
		_glow_texture.height = 128
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5)
		_glow_texture.fill_to = Vector2(1.0, 0.5)
	var lamp := PointLight2D.new()
	lamp.texture = _glow_texture
	lamp.position = point
	lamp.color = tint
	lamp.energy = energy
	lamp.texture_scale = size
	lamp.shadow_enabled = false
	return lamp

# Separate CanvasItems let the renderer reject distant geometry and lights.
# Keep flecks above all tiles, including strokes crossing a chunk boundary.
class GroundChunks:
	extends RefCounted
	var tiles: Dictionary={}
	var flecks: Dictionary={}
	var building_flecks:=false
	var valid:=true
	var primitive_count:=0
	var layers: Array[Node2D]=[]
	var backing: Node2D

	func batch(point: Vector2) -> RefCounted:
		var groups: Dictionary=flecks if building_flecks else tiles
		var key:=(point/128.0).floor()
		if not groups.has(key):
			groups[key]=TerrainBatch.new()
		primitive_count+=1
		return groups[key]

	func draw_rect(rect: Rect2, color: Color) -> void:
		batch(rect.position).draw_rect(rect,color)

	func draw_colored_polygon(points: PackedVector2Array, color: Color) -> void:
		batch(points[0]).draw_colored_polygon(points,color)

	func draw_line(a: Vector2,b: Vector2,color: Color,width: float) -> void:
		batch(a).draw_line(a,b,color,width)

	func mount(parent: Node2D) -> void:
		for group in [tiles,flecks]:
			for part in group.values():
				if not part.valid:
					valid=false
					return
		# Retain the original continuous dark field. Separate dark tile
		# rectangles introduced one-LSB raster differences at some scroll
		# offsets. Only the detailed geometry needs spatial batching.
		backing=Node2D.new()
		backing.show_behind_parent=true
		backing.draw.connect(func(): backing.draw_rect(Rect2(BOUNDS.position-ORIGIN,BOUNDS.size),Color("#151d1d")))
		parent.add_child(backing)
		layers.append(backing)
		for group in [tiles,flecks]:
			for part in group.values():
				var layer:=Node2D.new()
				layer.show_behind_parent=true
				layer.draw.connect(part.paint.bind(layer))
				parent.add_child(layer)
				layers.append(layer)

func _ready() -> void:
	# One static body, with maximal horizontal runs of solid tiles. Geometry
	# and drawing share walkable_cell rather than maintaining two maps.
	var walls := StaticBody2D.new()
	walls.name = "CaveWalls"
	walls.collision_layer = 1
	walls.collision_mask = 0
	add_child(walls)
	for y in range(CELL_MIN.y, CELL_END.y):
		var x := CELL_MIN.x
		while x < CELL_END.x:
			if walkable_cell(Vector2i(x, y)):
				x += 1
				continue
			var start := x
			while x < CELL_END.x and not walkable_cell(Vector2i(x, y)):
				x += 1
			var shape := RectangleShape2D.new()
			shape.size = Vector2((x-start)*TILE, TILE)
			var collider := CollisionShape2D.new()
			collider.shape = shape
			collider.position = Vector2((start+x)*TILE*0.5, (y+0.5)*TILE)
			walls.add_child(collider)
	var gate_shape := RectangleShape2D.new()
	gate_shape.size = GATE.size
	var gate_collider := CollisionShape2D.new()
	gate_collider.name = "ExitGate"
	gate_collider.shape = gate_shape
	gate_collider.position = GATE.get_center()
	walls.add_child(gate_collider)
	var secret_shape := RectangleShape2D.new()
	secret_shape.size = SECRET_GATE.size
	_secret_gate = CollisionShape2D.new()
	_secret_gate.name = "SecretGate"
	_secret_gate.shape = secret_shape
	_secret_gate.position = SECRET_GATE.get_center()
	_secret_gate.disabled = secret_revealed
	walls.add_child(_secret_gate)
	_secret_light = make_light(SECRET_CHEST-ORIGIN,Color("#ffc27a"),0.85,1.8)
	_secret_light.visible = secret_revealed
	add_child(_secret_light)
	for point in TORCHES:
		add_child(make_light(point, Color("#ffc27a"), 0.95, 2.2))
	for point in CRYSTALS:
		add_child(make_light(point, Color("#67d7d5"), 0.8, 1.7))
	add_child(make_light(CENTRAL_CRYSTAL, Color("#67d7d5"), 0.95, 2.5))
	var random:=RandomNumberGenerator.new()
	random.seed=71303
	_terrain_batch=GroundChunks.new()
	_paint_tiles(_terrain_batch,random)
	_terrain_batch.building_flecks=true
	_paint_flecks(_terrain_batch,random)
	_terrain_batch.mount(self)

func _draw() -> void:
	# Match the exterior's muted earth/stone palette and small pixel clusters.
	# The same canonical tile coordinates serve rendering and collision.
	if not _terrain_batched or not _terrain_batch.valid:
		_draw_terrain()
	for cell in ROCKS: _stone(Vector2(cell*TILE)+Vector2(16,23))
	_draw_wing_details()
	# Same wood post and compact gold lamp used along the exterior roads.
	for point in TORCHES:
		draw_rect(Rect2(point+Vector2(-1,-24),Vector2(3,28)),Color("#3e3430"))
		draw_rect(Rect2(point+Vector2(0,-23),Vector2(1,23)),Color("#a57b53"))
		draw_rect(Rect2(point+Vector2(-5,-29),Vector2(9,11)),Color("#3e3430"))
		draw_rect(Rect2(point+Vector2(-3,-27),Vector2(5,7)),Color("#edbd6e"))
		draw_rect(Rect2(point+Vector2(-3,-27),Vector2(2,3)),Color("#fae2a3"))
	for point in CRYSTALS:
		draw_rect(Rect2(point+Vector2(-5,0),Vector2(18,3)),Color("#273839"))
		draw_colored_polygon(PackedVector2Array([point+Vector2(0,1),point+Vector2(-1,-7),
			point+Vector2(3,-12),point+Vector2(6,-6),point+Vector2(7,1)]),Color("#678a86"))
		draw_colored_polygon(PackedVector2Array([point+Vector2(5,0),point+Vector2(7,-8),
			point+Vector2(11,-10),point+Vector2(12,-5),point+Vector2(10,1)]),Color("#a9beb0"))
		draw_rect(Rect2(point+Vector2(3,-8),Vector2(2,5)),Color("#a3c3ac"))
	# Larger crystal silhouette on the old solid central rock.
	var c := CENTRAL_CRYSTAL
	draw_colored_polygon(PackedVector2Array([c+Vector2(-12,6),c+Vector2(-10,-16),c+Vector2(-3,-27),c+Vector2(5,-17),c+Vector2(7,7)]),Color("#547d79"))
	draw_colored_polygon(PackedVector2Array([c+Vector2(-3,-27),c+Vector2(5,-17),c+Vector2(1,4),c+Vector2(-4,-10)]),Color("#a9d0bc"))
	draw_colored_polygon(PackedVector2Array([c+Vector2(2,7),c+Vector2(6,-10),c+Vector2(11,-15),c+Vector2(15,-5),c+Vector2(12,7)]),Color("#7caaa1"))
	draw_rect(Rect2(c+Vector2(-4,-20),Vector2(2,10)),Color("#c3e4ca"))
	# Flat weathered stone and a few faded marks draw attention to the west
	# alcove. This is a floor decoration, not a new blocking object.
	var inscription := INSCRIPTION_POINT-ORIGIN
	var rim := PackedVector2Array([inscription+Vector2(-17,-8),inscription+Vector2(-12,-14),inscription+Vector2(12,-14),inscription+Vector2(17,-8),inscription+Vector2(13,6),inscription+Vector2(-15,6)])
	draw_colored_polygon(rim,Color("#4e5250"))
	draw_rect(Rect2(inscription+Vector2(-12,-10),Vector2(24,12)),Color("#797b69"))
	draw_line(inscription+Vector2(-9,-8),inscription+Vector2(9,-8),Color("#b6b397"),1)
	for i in range(3):
		draw_line(inscription+Vector2(-8,-5+i*3),inscription+Vector2(6-i*2,-5+i*3),Color("#414b43"),1)
	for p in [Vector2(236,340),Vector2(231,344),Vector2(226,339)]:
		draw_rect(Rect2(p,Vector2(2,3)),Color("#a09d80"))
	# Broken ceremonial stonework hints at the guardian without blocking dodges.
	var altar := GUARDIAN_HOME-ORIGIN
	draw_rect(Rect2(altar+Vector2(-38,-38),Vector2(76,76)),Color("#484e45"))
	draw_rect(Rect2(altar+Vector2(-34,-34),Vector2(68,68)),Color("#6d6d5b"),false,2)
	for offset in [Vector2(-32,-32),Vector2(32,-32),Vector2(-32,32),Vector2(32,32)]:
		draw_rect(Rect2(altar+offset-Vector2(3,3),Vector2(6,6)),Color("#a29a7a"))
	# The chest is low foreground decoration on the existing floor, not a collider.
	# Open/closed art derives from the unique weapon's actual custody.
	var chest := CHEST_POINT-ORIGIN
	draw_rect(Rect2(chest+Vector2(-15,1),Vector2(30,4)),Color("#303832"))
	draw_rect(Rect2(chest+Vector2(-14,-9),Vector2(28,13)),Color("#46372d"))
	draw_rect(Rect2(chest+Vector2(-12,-7),Vector2(24,9)),Color("#916b47"))
	for x in [-10,8]:
		draw_rect(Rect2(chest+Vector2(x,-8),Vector2(3,11)),Color("#b6a376"))
	if chest_opened:
		draw_rect(Rect2(chest+Vector2(-14,-17),Vector2(28,8)),Color("#62513e"))
		draw_rect(Rect2(chest+Vector2(-10,-14),Vector2(20,5)),Color("#292e29"))
		draw_rect(Rect2(chest+Vector2(-10,-6),Vector2(20,5)),Color("#302c27"))
	else:
		draw_rect(Rect2(chest+Vector2(-14,-13),Vector2(28,5)),Color("#bc9b66"))
		draw_rect(Rect2(chest+Vector2(-2,-9),Vector2(4,5)),Color("#f0d998"))
	# The gate and stone shoulders span the whole passage: no walking around it.
	var door := EXIT_POINT-ORIGIN
	draw_rect(GATE,Color("#4e5250"))
	draw_rect(Rect2(GATE.position,GATE.size*Vector2(1,0.35)),Color("#797b69"))
	draw_rect(Rect2(door-Vector2(23,14),Vector2(46,27)),Color("#3e3430"))
	for x in range(-20,22,7): draw_rect(Rect2(door+Vector2(x,-12),Vector2(5,23)),Color("#795840"))
	draw_rect(Rect2(door+Vector2(-23,-5),Vector2(46,3)),Color("#a57b53"))
	draw_rect(Rect2(door-Vector2(29,15),Vector2(6,26)),Color("#8d7862"))
	draw_rect(Rect2(door+Vector2(23,-15),Vector2(6,26)),Color("#8d7862"))
	draw_rect(Rect2(door-Vector2(25,15),Vector2(50,5)),Color("#a18b70"))
	draw_rect(Rect2(door-Vector2(20,-10),Vector2(40,3)),Color("#c3a875"))
	_draw_secret()

# One canonical geometry generator for both the original and batched render.
# Preserve seeded random order, colors, coordinates and primitive dimensions.
func _draw_terrain() -> void:
	draw_rect(Rect2(BOUNDS.position-ORIGIN, BOUNDS.size), Color("#151d1d"))
	var random:=RandomNumberGenerator.new()
	random.seed=71303
	_paint_tiles(self,random)
	_paint_flecks(self,random)

func _paint_tiles(painter,random: RandomNumberGenerator) -> void:
	for y in range(CELL_MIN.y, CELL_END.y):
		for x in range(CELL_MIN.x, CELL_END.x):
			var cell := Vector2i(x,y)
			var p := Vector2(cell*TILE)
			if walkable_cell(cell):
				var floor_color := Color("#56594e")
				if x < 2 and y >= 6 and y < 12: floor_color = Color("#645c4b")
				elif x >= 31 and y >= 3 and y < 13: floor_color = Color("#535c54")
				painter.draw_rect(Rect2(p,Vector2(TILE,TILE)),floor_color)
				if not walkable_cell(cell+Vector2i(0,-1)):
					painter.draw_rect(Rect2(p,Vector2(TILE,3)),Color("#303d37"))
				continue
			var edge := false
			for offset in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				if walkable_cell(cell+offset): edge = true
			if edge:
				painter.draw_rect(Rect2(p,Vector2(TILE,TILE)),Color("#343f3b"))
				var cut := random.randi_range(3,8)
				painter.draw_colored_polygon(PackedVector2Array([p+Vector2(0,8),p+Vector2(cut,2),
					p+Vector2(27,4),p+Vector2(32,11),p+Vector2(28,28),p+Vector2(6,30),p+Vector2(0,23)]),Color("#696b5d"))
				painter.draw_colored_polygon(PackedVector2Array([p+Vector2(1,9),p+Vector2(cut+1,4),
					p+Vector2(25,6),p+Vector2(28,11),p+Vector2(19,14),p+Vector2(5,16)]),Color("#81816b"))
				painter.draw_line(p+Vector2(4,23),p+Vector2(22,20),Color("#4e5850"),2)

func _paint_flecks(painter,random: RandomNumberGenerator) -> void:
	# Fixed texture density per map area.
	for i in 6480:
		var p := Vector2(random.randi_range(CELL_MIN.x*TILE,CELL_END.x*TILE-7),random.randi_range(CELL_MIN.y*TILE,CELL_END.y*TILE-3))
		if contains_floor(ORIGIN+p) and contains_floor(ORIGIN+p+Vector2(6,2)):
			painter.draw_rect(Rect2(p,Vector2(random.randi_range(2,6),1)),Color("#686b59") if i%3 == 0 else Color("#4c5349"))

# Floor-level props retain the muted pixel palette and do not block combat.
# Ore chips are visual traces, not renewable sources.
func _draw_wing_details() -> void:
	for x in range(-204, 33, 16):
		draw_rect(Rect2(Vector2(x,310),Vector2(5,25)),Color("#483d34"))
		draw_rect(Rect2(Vector2(x,311),Vector2(3,20)),Color("#83684d"))
	for y in [316,329]:
		draw_line(Vector2(-205,y),Vector2(-62,y),Color("#929080"),3)
		draw_line(Vector2(-44,y),Vector2(38,y+2),Color("#777a70"),3)
	for p in [Vector2(-202,365),Vector2(-122,212),Vector2(32,365)]:
		for offset in [Vector2(-6,2),Vector2(0,-3),Vector2(5,3)]:
			draw_rect(Rect2(p+offset,Vector2(5,4)),Color("#888477"))
			draw_rect(Rect2(p+offset,Vector2(2,1)),Color("#b6af97"))
	var cache := MINE_CACHE_POINT-ORIGIN
	draw_rect(Rect2(cache+Vector2(-14,-9),Vector2(28,14)),Color("#3f352b"))
	draw_rect(Rect2(cache+Vector2(-12,-7),Vector2(24,10)),Color("#8e6d4e"))
	for x in [-9,6]:
		draw_rect(Rect2(cache+Vector2(x,-8),Vector2(3,12)),Color("#b2a17e"))
	if mine_cache_opened:
		draw_rect(Rect2(cache+Vector2(-11,-6),Vector2(22,6)),Color("#302c27"))
		draw_rect(Rect2(cache+Vector2(-14,-15),Vector2(28,7)),Color("#62513e"))
	else:
		draw_rect(Rect2(cache+Vector2(-14,-12),Vector2(28,5)),Color("#aa926e"))
		draw_rect(Rect2(cache+Vector2(-2,-8),Vector2(4,4)),Color("#c1b28a"))
	# Low, flat target boards suggest an old shooting practice area.
	for p in [Vector2(1208,152),Vector2(1208,248)]:
		draw_rect(Rect2(p+Vector2(-15,-12),Vector2(30,24)),Color("#3f3b31"))
		draw_rect(Rect2(p+Vector2(-12,-9),Vector2(24,18)),Color("#8c7958"))
		draw_circle(p,7,Color("#a16c50"))
		draw_circle(p,3,Color("#e0c491"))
		draw_line(p+Vector2(-20,8),p+Vector2(-9,1),Color("#a39170"),2)
	for y in [176,272,304]:
		draw_line(Vector2(1184,y),Vector2(1194,y-4),Color("#8e8872"),2)

func _draw_secret() -> void:
	if not secret_revealed:
		for rect in SECRET_FLOORS:
			draw_rect(Rect2(Vector2(rect.position*TILE),Vector2(rect.size*TILE)),Color("#151d1d"))
		draw_rect(Rect2(Vector2(-160,-128),Vector2(64,32)),Color("#696b5d"))
		draw_line(Vector2(-145,-126),Vector2(-139,-116),Color("#414b43"),2)
		draw_line(Vector2(-139,-116),Vector2(-132,-112),Color("#414b43"),2)
		draw_line(Vector2(-132,-112),Vector2(-135,-99),Color("#414b43"),2)
		draw_rect(Rect2(Vector2(-156,-99),Vector2(56,3)),Color("#81816b"))
		return
	var p := SECRET_CHEST-ORIGIN
	draw_rect(Rect2(p+Vector2(-18,-10),Vector2(36,17)),Color("#433b32"))
	draw_rect(Rect2(p+Vector2(-15,-8),Vector2(30,12)),Color("#786b57"))
	for x in [-12,9]:
		draw_rect(Rect2(p+Vector2(x,-9),Vector2(4,14)),Color("#9eac9a"))
	if secret_chest_opened:
		draw_rect(Rect2(p+Vector2(-14,-7),Vector2(28,7)),Color("#292e29"))
		draw_rect(Rect2(p+Vector2(-18,-17),Vector2(36,7)),Color("#61574a"))
	else:
		draw_rect(Rect2(p+Vector2(-18,-14),Vector2(36,6)),Color("#aaa287"))
		draw_rect(Rect2(p+Vector2(-2,-9),Vector2(4,6)),Color("#82d0ba"))

func _stone(p: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([p+Vector2(-15,3),p+Vector2(-12,-6),p+Vector2(-4,-12),
		p+Vector2(9,-12),p+Vector2(15,-5),p+Vector2(15,4)]),Color("#4e5250"))
	draw_colored_polygon(PackedVector2Array([p+Vector2(-12,0),p+Vector2(-10,-6),p+Vector2(-3,-10),
		p+Vector2(8,-10),p+Vector2(12,-4),p+Vector2(4,0)]),Color("#797b69"))
	draw_rect(Rect2(p+Vector2(-6,-8),Vector2(10,2)),Color("#9c9a7e"))
