extends SceneTree
## Render three ways of presenting a small, equal-size pasture sample.
const TERRAIN = preload("res://assets/art03_terrain/willow.png")
const SAMPLE := Rect2i(610, 18, 192, 112)
const CELL := Vector2i(16, 16)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var image := TERRAIN.get_image().get_region(SAMPLE)
	image.convert(Image.FORMAT_RGBA8)
	root.mode = Window.MODE_WINDOWED
	root.content_scale_size = Vector2i(600, 140)
	root.size = Vector2i(1200, 280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var board := Node2D.new()
	board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(board)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#172424")
	backdrop.size = Vector2(600, 140)
	board.add_child(backdrop)
	for index in range(3):
		var title := Label.new()
		title.text = ["TileMapLayer", "CanvasItem material", "Baked terrain"][index]
		title.layout_direction = Control.LAYOUT_DIRECTION_LTR
		title.size = Vector2(192, 15)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.position = Vector2(4 + index * 200, 2)
		title.add_theme_font_size_override("font_size", 10)
		board.add_child(title)
		var position := Vector2(4 + index * 200, 20)
		if index == 0:
			board.add_child(_tile_map(image, position))
		else:
			var sprite := Sprite2D.new()
			sprite.centered = false
			sprite.position = position
			sprite.texture = ImageTexture.create_from_image(image)
			if index == 1:
				sprite.material = _material()
			board.add_child(sprite)
	await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(args[0])
	print("CARLOS_ART03_SURFACE_METHODS ", error)
	quit(error)

func _tile_map(image: Image, origin: Vector2) -> TileMapLayer:
	var strip := Image.create_empty(64, 16, false, Image.FORMAT_RGBA8)
	for index in range(4):
		strip.blit_rect(image, Rect2i(Vector2i(36 + index * 19, 33), CELL), Vector2i(index * 16, 0))
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(strip)
	source.texture_region_size = CELL
	for index in range(4):
		source.create_tile(Vector2i(index, 0))
	var tiles := TileSet.new()
	tiles.tile_size = CELL
	var atlas := tiles.add_source(source)
	var map := TileMapLayer.new()
	map.position = origin
	map.tile_set = tiles
	for y in range(7):
		for x in range(12):
			map.set_cell(Vector2i(x, y), atlas, Vector2i((x * 3 + y * 7 + (x * y) % 3) % 4, 0))
	return map

func _material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 p = floor(UV / TEXTURE_PIXEL_SIZE);
	float ground = sin(p.x * 0.051 + sin(p.y * 0.093)) * cos(p.y * 0.072 - p.x * 0.021);
	float detail = sin(p.x * 0.34) * sin(p.y * 0.48);
	float earth = smoothstep(0.14, 0.38, ground + detail * 0.15);
	vec3 grass = texture(TEXTURE, UV).rgb;
	COLOR = vec4(mix(grass, vec3(0.46, 0.40, 0.30), earth * 0.57), 1.0);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
