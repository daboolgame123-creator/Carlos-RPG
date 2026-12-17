extends Node2D
## All coordinates and masks are surface presentation in region-local space.
const SURFACE = preload("res://presentation/art01_water_surface.gdshader")
const RIPPLES = preload("res://assets/art01_water/ripples.png")
const SITES := {
	&"river": [Vector2(631, 0), preload("res://assets/art01_water/river_bed.png"),
		preload("res://assets/art01_water/river_flow.png"), Vector2.ZERO],
	&"spring": [Vector2(1098, 101), preload("res://assets/art01_water/spring_bed.png"),
		preload("res://assets/art01_water/spring_flow.png"), Vector2(51, 41)],
	&"hollow": [Vector2(737, 369), preload("res://assets/art01_water/hollow_bed.png"),
		preload("res://assets/art01_water/hollow_flow.png"), Vector2(72, 57)],
}
const RIVER_REFLECTIONS = preload("res://assets/art01_water/river_effects.png")
const RIVER_ENDS = preload("res://assets/art03_terrain/forest.png")
const POOL_STONES = preload("res://assets/art03_terrain/pool_stones.png")

var surface: Sprite2D
var material_water: ShaderMaterial
var profile := 2
var _phase := 0.0
var _published := 0.0
var _water_rect: Rect2

func configure(site: StringName) -> void:
	var data: Array = SITES[site]
	var is_river := site == &"river"
	configure_surface(data[0], data[1], data[2], data[3], is_river, is_river)
	surface.name = "WaterSurface" + str(site)
	if site == &"hollow":
		var stones := Sprite2D.new()
		stones.texture = POOL_STONES
		stones.centered = false
		stones.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(stones)

func configure_surface(origin: Vector2, bed: Texture2D, flow: Texture2D, ripple: Vector2,
		is_river: bool, legacy: bool = false) -> void:
	position = origin
	material_water = ShaderMaterial.new()
	material_water.shader = SURFACE
	material_water.set_shader_parameter("ripples", RIPPLES)
	material_water.set_shader_parameter("flow_map", flow)
	material_water.set_shader_parameter("river", is_river)
	material_water.set_shader_parameter("legacy_edges", legacy)
	material_water.set_shader_parameter("overlay_only", bed == null)
	material_water.set_shader_parameter("flow_time", 0.0)
	material_water.set_shader_parameter("ripple_origin", ripple)
	material_water.set_shader_parameter("quality", profile)
	if legacy:
		material_water.set_shader_parameter("reflections", RIVER_REFLECTIONS)
		material_water.set_shader_parameter("legacy_river", RIVER_ENDS)
	surface = Sprite2D.new()
	surface.texture = flow if bed == null else bed
	surface.centered = false
	surface.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	surface.material = material_water
	add_child(surface)
	_water_rect = Rect2(Vector2.ZERO, surface.texture.get_size()).grow(365)

func set_quality(value: int) -> void:
	profile = value
	material_water.set_shader_parameter("quality", profile)

func advance(observer: Vector2, daylight: Color, delta: float) -> void:
	if not _water_rect.has_point(to_local(observer)):
		return
	_phase += clampf(delta, 0.0, 0.25)
	var interval: float = [0.083, 0.050, 0.0][profile]
	if _phase - _published < interval:
		return
	_published = _phase
	material_water.set_shader_parameter("flow_time", _phase)
	material_water.set_shader_parameter("lantern", smoothstep(0.06, 0.43, 1.0 - daylight.r))
	material_water.set_shader_parameter("dusk", smoothstep(0.03, 0.25, daylight.r - daylight.b))
