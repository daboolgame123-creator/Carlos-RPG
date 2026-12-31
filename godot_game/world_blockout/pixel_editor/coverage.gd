extends SubViewport
## Cached world-space coverage. Red = canopy / rock, green = water, blue = relief.
## Repaint on geometry changes or leaving the padded extent, never per ray.
var floor_layer := Node2D.new()
var pool_layer := Node2D.new()
var crowns := Node2D.new()
var water := []
var bounds := Rect2()
var dirty := true
var mask_material := ShaderMaterial.new()

func _init() -> void:
	transparent_bg = true
	disable_3d = true
	render_target_update_mode = UPDATE_DISABLED
	canvas_item_default_texture_filter = DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(floor_layer)
	add_child(pool_layer)
	add_child(crowns)
	mask_material.shader = preload("silhouette.gdshader")
	pool_layer.draw.connect(_draw_pools)

func _remove(copy: Node) -> void:
	copy.hide()
	copy.queue_free()
	dirty = true

func foliage(source: Node2D, mesh: Mesh, texture: Texture2D) -> void:
	var copy := MeshInstance2D.new()
	copy.mesh = mesh
	copy.texture = texture
	copy.material = mask_material
	crowns.add_child(copy)
	source.tree_exiting.connect(_remove.bind(copy),CONNECT_ONE_SHOT)
	dirty = true

func cliffs(view: Polygon2D) -> void:
	var proxy: Polygon2D
	if view.has_meta(&"sky_proxy"):
		proxy = view.get_meta(&"sky_proxy")
		if is_same(proxy.get_meta(&"source"),view.snapshot): return
	else:
		proxy = Polygon2D.new()
		proxy.material = ShaderMaterial.new()
		proxy.material.shader = preload("relief_mask.gdshader")
		floor_layer.add_child(proxy)
		view.set_meta(&"sky_proxy",proxy)
		view.tree_exiting.connect(_remove.bind(proxy),CONNECT_ONE_SHOT)
	proxy.set_meta(&"source",view.snapshot)
	proxy.polygon = view.polygon
	for key in ["origin","span","step_size","heights"]:
		proxy.material.set_shader_parameter(key,view.material.get_shader_parameter(key))
	dirty = true

func pools(bodies: Array) -> void:
	if is_same(water,bodies): return
	water = bodies
	pool_layer.queue_redraw()
	dirty = true

func _draw_pools() -> void:
	for body in water:
		if body.rec.lake:
			pool_layer.draw_colored_polygon(body.path,Color.GREEN)
		else:
			pool_layer.draw_polyline(body.path,Color.GREEN,body.rec.width)
			for end in [0,-1]:
				pool_layer.draw_circle(body.path[end],body.radius,Color.GREEN)

func refresh(at: Vector2, span: Vector2, quality: int, fx: ShaderMaterial) -> void:
	if quality==0 or span.x<2. or span.y<2.: return
	var pixels := Vector2i(1088,736) if quality==2 else Vector2i(672,448)
	var view := Rect2(at-span*.5,span)
	if size!=pixels or not bounds.encloses(view.grow(80.)) or bounds.size.x>span.x*2.+480.:
		size = pixels
		bounds = view.grow(224.)
		var scale := Vector2(size)/bounds.size
		canvas_transform = Transform2D(0.,scale,0.,-bounds.position*scale)
		fx.set_shader_parameter("coverage_rect",Vector4(bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y))
		dirty = true
	if dirty:
		render_target_update_mode = UPDATE_ONCE
		dirty = false

func show_layers(land: bool, plants: bool) -> void:
	if floor_layer.visible!=land or crowns.visible!=plants:
		floor_layer.visible = land
		pool_layer.visible = land
		crowns.visible = plants
		dirty = true
