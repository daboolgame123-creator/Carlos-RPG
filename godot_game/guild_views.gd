extends Node2D

const Actor = preload("res://actor.gd")
const WeaponEffect = preload("res://weapon_effect.gd")
const Weapons = preload("res://weapons.gd")
const HALL := Vector2(800, 254)
var _game: Node
var _actors: Node2D
var _hall: Node2D
var _views: Dictionary = {}
var _effects: Dictionary = {}
var _serials: Dictionary = {}

func configure(game: Node) -> void:
	_game = game
	_actors = Node2D.new()
	_actors.y_sort_enabled = true
	game._actors.add_child(_actors)
	_hall = Node2D.new()
	_hall.position = HALL
	_hall.draw.connect(_draw_hall)
	game._actors.add_child(_hall)
	var title := Label.new()
	title.text = "نقابة درب القريتين"
	title.position = Vector2(-56, -29)
	title.size = Vector2(150, 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", game.hud._font)
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color("#f0d998"))
	_hall.add_child(title)

func sync(delta: float) -> void:
	_hall.visible = _game.stream.loaded.has(&"oak")
	var all: Dictionary = _game.guild.members.duplicate()
	all[&"clerk"] = _game.guild.clerk
	for id in all:
		var model: Dictionary = all[id]
		var position: Vector2 = model.get("position", HALL + Vector2(22, 8))
		var region: Resource = _game.stream.region_at(position)
		if not _game.stream.loaded.has(region.id):
			_remove(id)
			continue
		if not _views.has(id):
			var view: Actor = preload("res://actor.tscn").instantiate()
			view.role = StringName("guild_" + str(id))
			view.position = position
			view.tint = {&"mazen": Color("#738967"), &"rima": Color("#657f99"), &"tarek": Color("#a47356")}.get(id, Color("#8e718e"))
			view.light = Color("#dbc28a")
			_actors.add_child(view)
			view.collision_layer = 0
			view.collision_mask = 0
			view.reset_physics_interpolation()
			var title := Label.new()
			title.text = model.get("title", "جابر · المسؤول")
			title.position = Vector2(-28, -47)
			title.size = Vector2(72, 15)
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			title.add_theme_font_override("font", _game.hud._font)
			title.add_theme_font_size_override("font_size", 9)
			view.add_child(title)
			_views[id] = view
			if id != &"clerk":
				var effect := WeaponEffect.new()
				view.add_child(effect)
				_effects[id] = effect
			_serials[id] = model.get("attack_serial", 0)
		var actor: Actor = _views[id]
		var movement := position - actor.position
		var was_moving := actor.moving
		actor.moving = movement.length_squared() > 0.001
		actor.position = position
		actor.hp = model.get("hp", 8)
		actor.max_hp = model.get("max_hp", 8)
		actor.modulate = Color("#867b77") if actor.hp <= 0 else Color.WHITE
		actor.facing = model.get("facing", Vector2.DOWN)
		if actor.moving:
			actor.stride = fposmod(actor.stride + movement.length(), 24.0)
		elif was_moving:
			actor.stride = 0.0
		actor.swing = maxf(0, actor.swing - delta)
		if _effects.has(id):
			var weapon: StringName = model.get("weapon", &"sword")
			var serial: int = model.get("attack_serial", 0)
			if serial != _serials[id]:
				_serials[id] = serial
				actor.strike()
				var profile: Dictionary = Weapons.DATA[weapon]
				_effects[id].begin(weapon, actor.facing, profile.animation, profile.windup, profile.range)
			_effects[id].advance(delta, weapon, actor.facing)
		if actor.moving or was_moving or actor.swing > 0:
			actor.queue_redraw()
	queue_redraw()

func _remove(id: StringName) -> void:
	if _views.has(id):
		var view: Node = _views[id]
		_actors.remove_child(view)
		view.queue_free()
		_views.erase(id)
		_effects.erase(id)
		_serials.erase(id)

func _draw_hall() -> void:
	_hall.draw_rect(Rect2(-7, -2, 14, 56), Color("#75654b"))
	_hall.draw_rect(Rect2(-5, -2, 10, 56), Color("#aa9067"))
	for step in range(4, 50, 9):
		_hall.draw_line(Vector2(-3, step), Vector2(3, step + 1), Color("#8e7858"), 1)
	_hall.draw_rect(Rect2(27, -20, 3, 42), Color("#493e31"))
	_hall.draw_rect(Rect2(30, -18, 22, 30), Color("#303b39"))
	_hall.draw_rect(Rect2(31, -17, 20, 27), Color("#a38a50"), false, 1)
	_hall.draw_colored_polygon(PackedVector2Array([Vector2(35, -13), Vector2(47, -13), Vector2(46, 1), Vector2(41, 6), Vector2(36, 1)]), Color("#738168"))
	_hall.draw_line(Vector2(38, -10), Vector2(44, 1), Color("#ead8a2"), 2)
	_hall.draw_line(Vector2(45, -10), Vector2(38, 1), Color("#ead8a2"), 2)

func _draw() -> void:
	if not is_instance_valid(_game) or _game.get("guild") == null:
		return
	for missile in _game.guild.missiles:
		var point: Vector2 = missile.position
		if _game.stream.loaded.has(_game.stream.region_at(point).id):
			var direction: Vector2 = missile.direction
			draw_line(point - direction * 11, point, Color("#dec389"), 2)
			draw_line(point - direction * 4, point, Color("#f4eed0"), 2)
