extends SceneTree

const Water = preload("res://presentation/art01_water.gd")
const Audio = preload("res://presentation/p8d_slice_audio.gd")
var errors: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok: errors.append(label)

func _run() -> void:
	var project_namespace := str(ProjectSettings.get_setting("application/config/custom_user_dir_name"))
	expect(project_namespace in ["CarlosRPG-ART01-Water-Review", "CarlosRPG-ART02-Nature-Review",
		"CarlosRPG-ART03-Terrain-Review", "CarlosRPG-P8-World-Authoring"],
		"review has its own project namespace")
	var river := Water.new()
	root.add_child(river)
	river.configure(&"river")
	var pool := Water.new()
	root.add_child(pool)
	pool.configure(&"spring")
	var river_flow: Texture2D = Water.SITES[&"river"][2]
	var pool_flow: Texture2D = Water.SITES[&"spring"][2]
	var flow := river_flow.get_image()
	var bed: Texture2D = Water.SITES[&"river"][1]
	var foreground: Texture2D = Water.RIVER_REFLECTIONS
	expect(flow.get_size() == Vector2i(bed.get_size()) and flow.get_size() == Vector2i(foreground.get_size()), "river channels share one pixel grid")
	expect(flow.get_pixel(106, 70).r > 0.58 and flow.get_pixel(143, 164).r < 0.43, "flow vector reverses horizontal direction at the bend")
	expect(flow.get_pixel(106, 70).g > 0.72 and flow.get_pixel(143, 164).g > 0.72, "both turns continue downstream")
	expect(flow.get_pixel(106, 70).b > flow.get_pixel(66, 70).b, "deep channel and shore have different depths")
	expect(flow.get_pixel(150, 306).a == 0.0, "deck excluded from surface")
	expect(flow.get_pixel(75, 0).a == 0.0 and flow.get_pixel(173, 575).a == 0.0, "water overlay feathers at both map edges")
	var still := pool_flow.get_image().get_pixel(70, 47)
	expect(still.a > 0.0 and absf(still.r - 128.0/255.0) < 0.004 and absf(still.g - 128.0/255.0) < 0.004, "spring contains no directional flow")
	expect(not pool.material_water.get_shader_parameter("river"), "pool uses expanding ripples")
	for quality in range(3):
		river.set_quality(quality)
		pool.set_quality(quality)
		var before: float = river.material_water.get_shader_parameter("flow_time")
		var pool_before: float = pool.material_water.get_shader_parameter("flow_time")
		river.advance(Vector2(2300, 360) - Vector2(1536, 0), Color.WHITE, 0.11)
		pool.advance(Vector2(1160, 170), Color.WHITE, 0.11)
		expect(river.surface.visible and river.material_water.get_shader_parameter("flow_time") > before, "river moves at quality %d" % quality)
		expect(pool.surface.visible and pool.material_water.get_shader_parameter("flow_time") > pool_before, "pool moves at quality %d" % quality)
		expect(river.material_water.get_shader_parameter("quality") == quality
			and pool.material_water.get_shader_parameter("quality") == quality, "shader receives quality %d" % quality)
	expect(river.material_water.get_shader_parameter("lantern") == 0.0, "day lamp reflection suppressed")
	river.advance(Vector2(770, 306), Color(0.49, 0.56, 0.78), 0.1)
	expect(river.material_water.get_shader_parameter("lantern") > 0.5, "night lamp reflection enabled")
	var bridge := Audio.river_gain(&"forest", Vector2(2311, 306))
	var bank := Audio.river_gain(&"forest", Vector2(2225, 306))
	expect(bridge > bank and bank > Audio.river_gain(&"forest", Vector2(2070, 306)), "near, bank and far audio gains decrease")
	expect(is_zero_approx(Audio.river_gain(&"hollow", Vector2(2378, 1005))), "still pool receives no river loop")
	expect(river.find_children("*", "CollisionObject2D", true, false).is_empty()
		and pool.find_children("*", "CollisionObject2D", true, false).is_empty(), "art creates no collision objects")
	river.free()
	pool.free()
	print("CARLOS_ART01_WATER ", JSON.stringify({"checks": checks, "errors": errors}))
	quit(1 if not errors.is_empty() else 0)
