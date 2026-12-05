extends Node2D
## Presentation only. The footprint is the existing walk-in cave floor in
## hollow's local coordinates; neither collision nor saved world state changes.
const ORIGIN := Vector2(1536, 576)
static var _floor := PackedVector2Array([
	Vector2(1005,184), Vector2(1024,155), Vector2(1062,120), Vector2(1201,106),
	Vector2(1284,128), Vector2(1385,128), Vector2(1405,150), Vector2(1398,201),
	Vector2(1370,225), Vector2(1293,231), Vector2(1220,225), Vector2(1184,242),
	Vector2(1142,258), Vector2(1142,289), Vector2(1098,289), Vector2(1098,257),
	Vector2(1050,242), Vector2(1012,223),
])
const INTERIOR_LIGHT := Color(0.62, 0.73, 0.88)
const MOUTH_Y := 289.0
const FADE_DISTANCE := 48.0

static func interior_weight(world_position: Vector2) -> float:
	var local := world_position - ORIGIN
	if not Geometry2D.is_point_in_polygon(local,_floor): return 0.0
	return smoothstep(0.0,FADE_DISTANCE,MOUTH_Y-local.y)

static func lighting(world_position: Vector2, daylight: Color) -> Color:
	return daylight.lerp(INTERIOR_LIGHT,interior_weight(world_position))

static func create_veil() -> TextureRect:
	# A small cached radial gradient shades the view edges below the HUD. It
	# suggests enclosure without obscuring the player, exit or nearby combat.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0,0.42,1.0])
	gradient.colors = PackedColorArray([Color("#0b151e00"),Color("#0b151e08"),Color("#0b151eaa")])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128; texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5,0.5); texture.fill_to = Vector2(1.0,0.5)
	var veil := TextureRect.new()
	veil.texture = texture
	veil.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.visible = false
	return veil

func _draw() -> void:
	# Static geometry is cached by CanvasItem; no per-frame redraws, particles,
	# or dynamic lights. Keep all marks below actors.
	draw_colored_polygon(_floor,Color("#17324755"))
	var rim := _floor.duplicate()
	rim.append(_floor[0])
	draw_polyline(rim,Color("#182630"),3.0)
	# Damp slate seams and a readable worn path lead back to the mouth.
	for seam in [PackedVector2Array([Vector2(1037,198),Vector2(1065,211),Vector2(1094,209)]),
		PackedVector2Array([Vector2(1194,142),Vector2(1234,153),Vector2(1264,150)]),
		PackedVector2Array([Vector2(1284,200),Vector2(1320,206),Vector2(1346,198)])]:
		draw_polyline(seam,Color("#7696a040"),1.0)
	for y in [279,267,255,243,231]:
		draw_rect(Rect2(1114,y,12,2),Color("#87919a70"))
	for point in [Vector2(1061,176),Vector2(1212,175),Vector2(1304,154),Vector2(1352,199)]:
		draw_circle(point+Vector2(4,-3),16,Color("#61baad0b"))
		draw_circle(point+Vector2(4,-3),9,Color("#61baad15"))
		draw_line(point+Vector2(3,-8),point+Vector2(3,-3),Color("#b2e5d2"),2)
	# Recessed, stepped stone portal with warm existing lamps on either side.
	draw_colored_polygon(PackedVector2Array([Vector2(1090,289),Vector2(1090,255),
		Vector2(1099,244),Vector2(1141,244),Vector2(1150,255),Vector2(1150,289),
		Vector2(1142,289),Vector2(1142,260),Vector2(1135,253),Vector2(1105,253),
		Vector2(1098,260),Vector2(1098,289)]),Color("#252b30"))
	for x in [1090,1143]:
		draw_rect(Rect2(x,260,7,28),Color("#656f70"))
		for y in [265,275,284]: draw_line(Vector2(x,y),Vector2(x+7,y),Color("#3b474e"))
	draw_polyline(PackedVector2Array([Vector2(1093,259),Vector2(1102,248),
		Vector2(1138,248),Vector2(1147,259)]),Color("#87918a"),3)
	draw_rect(Rect2(1117,245,6,10),Color("#a2a38f"))
	for x in [1090,1150]:
		draw_circle(Vector2(x,287),18,Color("#e8aa5010"))
		draw_circle(Vector2(x,287),9,Color("#e8aa5020"))
	draw_rect(Rect2(1098,276,44,17),Color("#3e3430"))
	for x in range(1100,1142,7): draw_rect(Rect2(x,277,5,15),Color("#795840"))
	draw_rect(Rect2(1098,282,44,3),Color("#a57b53"))
