extends Node2D
## Isolated movement/art preview. It never loads or writes player saves.
const Design=preload("res://world/wind_plateau_design.gd")
const Actor=preload("res://actor.gd")
var design:=Design.new()
var player: Actor
var automated:=false

func _ready() -> void:
	design.paint()
	var map:=Sprite2D.new()
	map.name="Map"
	map.texture=ImageTexture.create_from_image(design.image())
	map.centered=false
	map.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	map.z_index=-1
	add_child(map)
	var body:=StaticBody2D.new()
	body.name="TerrainColliders"
	body.collision_layer=1
	body.collision_mask=0
	add_child(body)
	for rect in design.solids:
		var collider:=CollisionShape2D.new()
		var shape:=RectangleShape2D.new()
		shape.size=Vector2(rect.size)
		collider.shape=shape
		collider.position=Vector2(rect.position)+Vector2(rect.size)*0.5
		body.add_child(collider)
	for outline in design.polygon_solids:
		var collider:=CollisionPolygon2D.new()
		collider.polygon=outline
		body.add_child(collider)
	player=Actor.new()
	player.role=Actor.ROLE_PLAYER
	player.position=Vector2(Design.SOUTH)
	add_child(player)
	if not automated:
		var camera:=Camera2D.new()
		camera.limit_left=0
		camera.limit_top=0
		camera.limit_right=Design.SIZE.x
		camera.limit_bottom=Design.SIZE.y
		player.add_child(camera)
		camera.make_current()

func _physics_process(delta: float) -> void:
	if automated or not is_instance_valid(player): return
	var x:=float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var y:=float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
	var speed:=Actor.RUN if Input.is_physical_key_pressed(KEY_SHIFT) else Actor.WALK
	player.drive(Vector2(x,y).normalized(),speed,delta)
