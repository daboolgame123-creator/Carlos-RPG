extends Node2D
## One continuous mesh per feature. World coordinates and shader time do not
## restart at streaming boundaries. Layers put all banks below all surfaces.
const Water = preload("water.gd")
const Surface = preload("water.gdshader")
const Falls = preload("falls.gdshader")
const Ground = preload("ground.gd")
const Legacy = preload("res://presentation/art01_water.gd")
var snapshot: Array
var banks := Node2D.new()
var pools := Node2D.new()
var streams := Node2D.new()
var curtains := Node2D.new()

func _init() -> void:
	z_index = -1
	for layer in [banks,pools,streams,curtains]:
		add_child(layer)

func configure(water: RefCounted) -> void:
	if is_same(snapshot,water.bodies):
		return
	snapshot = water.bodies
	for layer in [banks,pools,streams,curtains]:
		for child in layer.get_children():
			layer.remove_child(child)
			child.queue_free()
	for body in snapshot:
		var rec: Dictionary = body.rec
		var path: PackedVector2Array = body.path
		var style := ShaderMaterial.new()
		style.shader = Surface
		style.set_shader_parameter("ripples",Legacy.RIPPLES)
		style.set_shader_parameter("bed",Ground.TEXTURES.shallows)
		style.set_shader_parameter("bank_tex",Ground.TEXTURES[rec.material])
		style.set_shader_parameter("tint",Color.from_string(rec.tint,Color.TEAL))
		style.set_shader_parameter("speed",rec.speed*.01)
		style.set_shader_parameter("opacity",rec.opacity*.01)
		style.set_shader_parameter("depth",rec.depth*.01)
		if rec.bank>0:
			_line(banks,path,body.radius*2.+rec.bank*2.,style,1,rec.lake,rec.bank)
		if rec.lake:
			var fill := Polygon2D.new()
			fill.polygon = path
			fill.material = style
			pools.add_child(fill)
			var border := path.duplicate()
			if not Geometry2D.is_polygon_clockwise(border):
				border.reverse()
			_line(pools,border,44.,style,2,true,0.)
		else:
			for pool in snapshot:
				if not pool.rec.lake:
					continue
				for end in [0,-1]:
					var at := path[end]
					if Geometry2D.is_point_in_polygon(at,pool.path):
						var reach := minf(128.,Water.Terrain._distance(at,pool.path,true))
						style.set_shader_parameter("inlet" if end==0 else "outlet",Vector3(at.x,at.y,reach))
			_line(streams,path,rec.width,style,3,false,0.)
		for drop in body.falls:
			_fall(rec,drop)

func _line(parent: Node2D, path: PackedVector2Array, width: float, style: ShaderMaterial,
		mode: int, loop: bool, bank: float) -> void:
	var line := Line2D.new()
	line.points = path
	line.closed = loop
	line.width = width
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	if not loop:
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.texture = Legacy.RIPPLES
	line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	var mat: ShaderMaterial = style.duplicate()
	mat.set_shader_parameter("mode",mode)
	mat.set_shader_parameter("half_width",width*.5)
	mat.set_shader_parameter("bank",bank)
	line.material = mat
	parent.add_child(line)

func _fall(rec: Dictionary, drop: Dictionary) -> void:
	var sheet := Polygon2D.new()
	var dir: Vector2 = drop.lip.direction_to(drop.foot)
	var side: Vector2 = dir.orthogonal()*rec.width*rec.fall_width*.005
	var start: Vector2 = drop.lip-dir*10.
	var end: Vector2 = drop.foot+dir*24.
	sheet.position = start
	sheet.polygon = PackedVector2Array([-side,side,end-start+side*1.18,end-start-side*1.18])
	var mat := ShaderMaterial.new()
	mat.shader = Falls
	mat.set_shader_parameter("dir",dir)
	mat.set_shader_parameter("ripples",Legacy.RIPPLES)
	mat.set_shader_parameter("speed",rec.speed*.01)
	mat.set_shader_parameter("spray",rec.spray*.01)
	mat.set_shader_parameter("foam",rec.foam*.01)
	mat.set_shader_parameter("size",Vector2(side.length()*2.,start.distance_to(end)))
	mat.set_shader_parameter("tint",Color.from_string(rec.tint,Color.TEAL))
	mat.set_shader_parameter("opacity",rec.opacity*.01)
	sheet.material = mat
	curtains.add_child(sheet)
