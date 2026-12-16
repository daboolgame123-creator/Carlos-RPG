extends Node2D
## Presentation only: the surface gate in front of the baked mountain face.
## The detached interior still uses its existing veil; no save state is added.

# Sample the same gradient in independent rectangles so each receives
# only nearby lights. Coordinates are proportional at every window size.
class VeilPart:
	extends Control
	var gradient: Texture2D
	var region: Rect2
	func _draw() -> void:
		draw_texture_rect_region(gradient,Rect2(Vector2.ZERO,size),region,Color.WHITE,false,false)

static func create_veil() -> Control:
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
	var veil := Control.new()
	veil.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for y in 4:
		for x in 8:
			var part:=VeilPart.new()
			part.gradient=texture
			part.region=Rect2(x*16,y*32,16,32)
			part.mouse_filter=Control.MOUSE_FILTER_IGNORE
			veil.add_child(part)
			part.anchor_left=x/8.0
			part.anchor_right=(x+1)/8.0
			part.anchor_top=y/4.0
			part.anchor_bottom=(y+1)/4.0
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.visible = false
	return veil

func _draw() -> void:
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
