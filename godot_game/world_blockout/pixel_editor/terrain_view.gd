extends Polygon2D
## Each tile samples its neighbours, in world coordinates, including the shadow penumbra.
const Terrain = preload("terrain.gd")
const Plan = preload("../surface_plan.gd")
const STYLE = preload("terrain_style.tres")
const PAD := 4
const SIZE := Plan.CHUNK / Terrain.STEP + 1 + PAD*2
var snapshot: Dictionary
static var _detail: Texture2D
var rock: ShaderMaterial = STYLE.duplicate()

# A style may supply its own tiling detail map. Share the fallback across
# all streamed tiles and never consume the world's random sequence.
static func _detail_map() -> Texture2D:
	if _detail == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 42019
		var bytes := PackedByteArray()
		bytes.resize(256*256*4)
		for i in 256*256:
			bytes.encode_u32(i*4,rng.randi())
		_detail = ImageTexture.create_from_image(Image.create_from_data(256,256,false,Image.FORMAT_RGBA8,bytes))
	return _detail

func _init() -> void:
	z_index = -2
	rock.set_shader_parameter("step_size",float(Terrain.STEP))
	material = rock

func configure(field: RefCounted, bounds: Rect2, blocks: Array, contours := false) -> void:
	if rock.get_shader_parameter("contours") != contours:
		rock.set_shader_parameter("contours", contours)
	if is_same(snapshot,field.source):
		return
	snapshot = field.source
	polygon = PackedVector2Array()
	if blocks.is_empty():
		rock.set_shader_parameter("heights",null)
		return
	if rock.get_shader_parameter("detail") == null:
		rock.set_shader_parameter("detail",_detail_map())
	var origin := Vector2i(bounds.position / Terrain.STEP) - Vector2i.ONE*PAD
	var bytes := PackedByteArray()
	bytes.resize(SIZE*SIZE*2)
	for i in SIZE*SIZE:
		bytes[2*i] = 128
	for wall in field.walls:
		var cell: Vector2i = wall-origin
		if cell.x >= 0 and cell.x < SIZE and cell.y >= 0 and cell.y < SIZE:
			bytes[2*(cell.y*SIZE+cell.x)+1] = 255
	var area := Rect2()
	var empty := true
	for block in blocks:
		var offset: Vector2i = block*Terrain.SIDE-origin
		var values: Array = field.blocks[block]
		for i in values.size():
			var h := int(values[i])
			if h == 0:
				continue
			var local := offset+Vector2i(i%Terrain.SIDE,i >> 5)
			if local.x < 0 or local.y < 0 or local.x >= SIZE or local.y >= SIZE:
				continue
			bytes[2*(local.y*SIZE+local.x)] = h+128
			var at := Vector2((origin+local)*Terrain.STEP)
			area = Rect2(at,Vector2.ZERO) if empty else area.expand(at)
			empty = false
	area = area.grow(PAD*Terrain.STEP).intersection(bounds)
	if empty or not area.has_area():
		return
	var image := Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_RG8,bytes)
	rock.set_shader_parameter("heights",ImageTexture.create_from_image(image))
	rock.set_shader_parameter("origin",Vector2(origin*Terrain.STEP))
	rock.set_shader_parameter("span",float(Terrain.STEP*SIZE))
	polygon = Plan.rect_poly(area)
