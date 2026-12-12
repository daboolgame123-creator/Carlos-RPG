extends SceneTree
## Run against godot_game with --script and pass an absolute output folder.
## Pigments are sampled from the current terrain. Coordinates are local
## to each region, so overlays never bake or move an obstacle.
const CROPS := {
	"oak": Rect2i(28, 126, 632, 370),
	"forest": Rect2i(350, 65, 982, 455),
	"wind": Rect2i(188, 102, 670, 356),
}
const OAK_BEDS := [Vector2i(84, 271), Vector2i(146, 280), Vector2i(164, 354),
	Vector2i(213, 374), Vector2i(280, 353), Vector2i(329, 360), Vector2i(382, 348),
	Vector2i(469, 348), Vector2i(504, 423), Vector2i(561, 272), Vector2i(570, 358),
	Vector2i(114, 440), Vector2i(183, 455), Vector2i(279, 450), Vector2i(402, 458)]
const FOREST_BEDS := [Vector2i(458, 413), Vector2i(489, 459), Vector2i(533, 430),
	Vector2i(568, 369), Vector2i(637, 270), Vector2i(676, 211), Vector2i(715, 359),
	Vector2i(730, 417), Vector2i(780, 445), Vector2i(853, 244), Vector2i(856, 371),
	Vector2i(923, 358), Vector2i(974, 265), Vector2i(1037, 362), Vector2i(1120, 193),
	Vector2i(1201, 176), Vector2i(1180, 359), Vector2i(1260, 365)]
const WIND_BEDS := [Vector2i(270, 257), Vector2i(307, 300), Vector2i(316, 345),
	Vector2i(372, 305), Vector2i(443, 355), Vector2i(481, 336), Vector2i(553, 327),
	Vector2i(514, 219), Vector2i(620, 175), Vector2i(695, 205), Vector2i(715, 339)]
var rng := RandomNumberGenerator.new()
var rect: Rect2i
var source: Image
var image: Image
var source_offset: Vector2i

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(2)
		return
	for id in CROPS:
		rect = CROPS[id]
		rng.seed = 8614 + id.length()
		source_offset = Vector2i(316, 0) if id == "forest" else Vector2i.ZERO
		var path := "res://assets/p8_bridge/bridge_floor.png" if id == "forest" else "res://assets/regions/%s.png" % id
		source = Image.load_from_file(ProjectSettings.globalize_path(path))
		if source == null:
			quit(3)
			return
		image = Image.create_empty(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8)
		match id:
			"oak": village()
			"forest":
				forest()
				source.convert(Image.FORMAT_RGBA8)
				source.blend_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),rect.position-source_offset)
				image = source
			"wind": plateau()
		if image.save_png(args[0].path_join(id + ".png")) != OK:
			quit(4)
			return
	print("P8R landscape: three terrain overlays baked")
	quit()

func pigment(point: Vector2i) -> Color:
	return source.get_pixelv(point - source_offset)

func mark(point: Vector2i, tone: Color, width := 1) -> void:
	for x in width:
		var p := point + Vector2i(x, 0)
		if rect.has_point(p): image.set_pixelv(p - rect.position, tone)

func line(start: Vector2i, end: Vector2i, tone: Color) -> void:
	var steps := maxi(absi(start.x - end.x), absi(start.y - end.y))
	for i in steps + 1:
		mark(Vector2i(Vector2(start).lerp(Vector2(end), float(i) / maxi(1, steps)).round()), tone)

func grass(tone: Color) -> bool:
	return tone.a > 0.55 and tone.g > tone.r + 0.035 and tone.g > tone.b + 0.045

func dirt(tone: Color) -> bool:
	return tone.a > 0.55 and tone.r > 0.40 and tone.r > tone.g + 0.032 and tone.g > tone.b + 0.065

func meadow(anchors: Array, density: int, color: Color, width: int) -> void:
	for anchor: Vector2i in anchors:
		for i in density:
			var offset := Vector2i(rng.randi_range(-width,width),rng.randi_range(-15,15))
			var pos := anchor + offset
			if not rect.grow(-9).has_point(pos): continue
			var base := pigment(pos)
			if not grass(base): continue
			var spread := rng.randi_range(2,5)
			var length := rng.randi_range(2,6)
			var stem := base.darkened(rng.randf_range(0.10,0.23))
			var young := base.lerp(color,0.50)
			mark(pos + Vector2i(-spread,0), Color(stem,0.7), spread*2)
			line(pos,pos+Vector2i(-spread,-length+1),stem)
			line(pos,pos+Vector2i(-1,-length),young)
			line(pos+Vector2i(1,0),pos+Vector2i(spread,-length+2),young.darkened(0.14))
			if i % 9 == 1:
				mark(pos+Vector2i(-2,-length),Color("#c7a98b"),2)
				mark(pos+Vector2i(1,-length+2),Color("#b68f7c"))

func edges(area: Rect2i, count: int) -> void:
	for i in count:
		var pos := area.position + Vector2i(rng.randi_range(0,area.size.x-1),rng.randi_range(0,area.size.y-1))
		var base := pigment(pos)
		if dirt(base):
			var near := pigment(pos + Vector2i(0, -7 if i % 2 == 0 else 7))
			if grass(near):
				var length := rng.randi_range(2,6)
				mark(pos, base.lerp(near,0.34), length)
				mark(pos + Vector2i(0, 1), base.lerp(near,0.22), maxi(length-2,1))
			elif i % 7 == 0:
				mark(pos,base.darkened(0.14),rng.randi_range(1,4))
				mark(pos + Vector2i(0, -1),base.lightened(0.13))

func shale(center: Vector2i, extent: int, rock: Color) -> void:
	for j in 4:
		var p := center + Vector2i(rng.randi_range(-extent,extent),rng.randi_range(-5,5))
		var w := rng.randi_range(3,7)
		mark(p+Vector2i(-1,1),Color("#303b36a3"),w+2)
		mark(p, rock.darkened(0.17),w)
		mark(p+Vector2i(1,-1),rock,rng.randi_range(2,w-1))

func village() -> void:
	meadow(OAK_BEDS, 23, Color("#a1a575"), 32)
	edges(Rect2i(47,265,590,91),2400)
	for house in [Rect2i(103,171,62,36), Rect2i(129,362,61,37), Rect2i(229,368,65,33),
		Rect2i(421,158,56,29), Rect2i(423,365,67,35)]:
		for i in 100:
			var p: Vector2i = house.position + Vector2i(rng.randi_range(0, house.size.x-1),rng.randi_range(0, house.size.y-1))
			var base := pigment(p)
			# Select worn shingle rows, avoiding unpainted roof margins.
			if base.g > 0.19 and base.g < 0.53 and (base.r > base.g + 0.12 or base.b > base.r + 0.06):
				mark(p,base.lightened(0.09),rng.randi_range(1,3))
	for pos in [Vector2i(160,430),Vector2i(266,438),Vector2i(464,438),Vector2i(347,370),
		Vector2i(258,231),Vector2i(385,266),Vector2i(552,349)]:
		shale(pos,12,Color("#85816b"))

func forest() -> void:
	meadow(FOREST_BEDS, 23, Color("#7d8a52"), 33)
	edges(Rect2i(370,258,942,103),4300)
	for y in range(74,510,3):
		if y in range(270,346): continue
		for x in range(630,875,3):
			var p := Vector2i(x+rng.randi_range(-1,1),y)
			var wet := pigment(p)
			if wet.b <= wet.r + 0.06 or wet.g <= wet.r + 0.045: continue
			var bank := pigment(p + Vector2i(4 if (x - y) % 2 == 0 else -4,0))
			if not grass(bank): continue
			if rng.randf() < 0.56:
				mark(p,wet.lerp(Color("#a3b09a"),0.44),rng.randi_range(1,3))
			else:
				line(p + Vector2i(1,1),p + Vector2i(-2,-4),Color("#727c4b"))
	for i in 285:
		var p := Vector2i(rng.randi_range(670,880),rng.randi_range(284,325))
		var board := pigment(p)
		if not dirt(board) or board.r > 0.58: continue
		line(p,p+Vector2i(0,rng.randi_range(2,7)),board.darkened(rng.randf_range(0.06,0.14)))
		mark(p+Vector2i(1,0),board.lightened(0.08))
	for pos in [Vector2i(452,437),Vector2i(545,434),Vector2i(471,437),Vector2i(526,441),
		Vector2i(1126,173),Vector2i(1207,174),Vector2i(646,321),Vector2i(887,336)]:
		shale(pos,10,Color("#8a8d70"))

func plateau() -> void:
	meadow(WIND_BEDS, 28, Color("#bbac73"), 35)
	edges(Rect2i(344,231,490,148),1550)
	for pos in [Vector2i(361,302),Vector2i(330,312),Vector2i(426,342),Vector2i(525,379),
		Vector2i(605,396),Vector2i(675,279),Vector2i(651,241),Vector2i(432,242)]:
		shale(pos,15,Color("#909483"))
	# Mineral seams and scattered lichen follow the existing stone facade.
	for i in 135:
		var p := Vector2i(rng.randi_range(380,440),rng.randi_range(150,234))
		var base := pigment(p)
		if absf(base.r-base.g) < 0.074 and absf(base.g-base.b) < 0.11 and base.g > 0.34 and not grass(base):
			mark(p,base.lerp(Color("#98a164"),0.48),rng.randi_range(1,3))
