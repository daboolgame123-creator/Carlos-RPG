extends Node2D

@onready var stage := $Stage
@onready var camera: Camera2D = stage.camera
@onready var player: Node2D = stage.player
## F6 only. Reuse the house set, its real player, clock, camera and light.
const Ink = preload("res://presentation/p8b2_actor_art.gd")
const ART = [preload("a.png"), preload("b.png"), preload("c.png")]
const HOMES = ["Slate", "Gallery", "Reed"]
const HANDS = [
	[Vector2(-6, -17), Vector2(5, -17)],
	[Vector2(-6, -16), Vector2(5.5, -16)],
	[Vector2(-6, -16), Vector2(5, -16)]
]

var lineup: Array[Node2D] = []
var place := 0
var rotation_index := 0
var detail := false
var silhouette := false

func _ready() -> void:
	stage.set_physics_process(false)
	stage.set_process_unhandled_key_input(false)
	camera.reparent(self)
	lineup.append(player)
	for i in ART.size():
		var figure := Node2D.new()
		figure.name = "ABC"[i]
		$Stage/Props.add_child(figure)
		lineup.append(figure)
		shadow(figure, "Cast", [Vector2(-5,0), Vector2(4,-1), Vector2(10,2),
			Vector2(9,4), Vector2(3,4)], 0.24)
		shadow(figure, "Contact", [Vector2(-6,-1), Vector2(5,-1), Vector2(6,1),
			Vector2(4,2), Vector2(-5,2), Vector2(-7,1)], 0.38)
		var body := Sprite2D.new()
		body.name = "Body"
		body.texture = ART[i]
		body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		body.centered = false
		body.offset = Vector2(-body.texture.get_width() / 2.0, -body.texture.get_height())
		body.scale = Vector2.ONE * (32.0 / body.texture.get_height())
		figure.add_child(body)
		var sockets := {"Head":Vector2(0,-29), "Chest":Vector2(0,-22), "Belt":Vector2(0,-19),
				"NearHand":HANDS[i][0], "FarHand":HANDS[i][1]}
		for slot in sockets:
			var marker := Marker2D.new()
			marker.name = slot
			marker.position = sockets[slot]
			figure.add_child(marker)
	arrange()

func shadow(figure: Node2D, id: String, points: PackedVector2Array, opacity: float) -> void:
	var patch := Polygon2D.new()
	patch.name = id
	patch.polygon = points
	patch.color = Color(0.09, 0.12, 0.09, opacity)
	patch.z_index = -1
	figure.add_child(patch)

func arrange() -> void:
	var center := Vector2($Stage/Start.position.x, 304)
	var spacing := 36 if detail or place else 90
	if place:
		var door: Marker2D = get_node("Stage/Props/" + HOMES[place - 1] + "/Door")
		center = door.global_position - Vector2(spacing * 0.5, 0)
	for i in lineup.size():
		var slot := (i + rotation_index) % 4
		lineup[i].position = center + Vector2((slot - 1.5) * spacing, 0)
		lineup[i].reset_physics_interpolation()
	camera.zoom = Vector2.ONE * (4 if detail else 1)
	camera.position = center - Vector2(0, 13 if detail else 29) if place or detail else $Stage/Start.position
	camera.reset_physics_interpolation()
	camera.force_update_scroll()
	player.self_modulate = Color.BLACK if silhouette else Color.WHITE
	for figure in lineup.slice(1):
		figure.get_node("Body").self_modulate = Color.BLACK if silhouette else Ink.visibility_tint(float(stage.night), 0.0)
		figure.get_node("Cast").modulate.a = 0.45 if stage.night else 1.0
	stage.present(0.0)
	$Overlay/Guide.queue_redraw()
	DisplayServer.window_set_title("Carlos RPG   ·   P9   /   Character study")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_N: stage.set_night(not stage.night)
		KEY_Z: detail = not detail
		KEY_S: silhouette = not silhouette
		KEY_H: $Overlay.visible = not $Overlay.visible
		KEY_0, KEY_1, KEY_2, KEY_3: place = event.physical_keycode - KEY_0
		KEY_SPACE: rotation_index = (rotation_index + 1) % 4
		KEY_R:
			detail = false
			silhouette = false
			rotation_index = 0
			place = 0
			$Overlay.visible = true
			stage.set_night(false)
		KEY_ESCAPE: get_tree().quit()
		_: return
	arrange()

func _physics_process(delta: float) -> void:
	# The actor is a stationary size reference. No movement or attack input.
	stage.present(delta)
