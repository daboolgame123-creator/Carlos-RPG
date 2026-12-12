extends SceneTree

const NATURE = preload("res://presentation/art02_nature.gd")
const LAYOUT = preload("res://presentation/art02_plant_layout.gd")
const BRIDGE = preload("res://presentation/p8_bridge_art.gd")
var checks := 0
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actors := Node2D.new()
	actors.y_sort_enabled = true
	root.add_child(actors)
	var player := CharacterBody2D.new()
	actors.add_child(player)
	var animal := CharacterBody2D.new()
	actors.add_child(animal)
	var species := {}
	for id in LAYOUT.TREES:
		var terrain: Node2D = load("res://world/regions/%s.tscn" % id).instantiate()
		root.add_child(terrain)
		var plants := NATURE.new()
		plants.configure(id, terrain, actors)
		_check(plants.y_sort_enabled and plants.get_parent() == actors, "%s joins the actor depth order" % id)
		_check(plants.find_children("*", "CollisionObject2D", true, false).is_empty()
			and plants.grass.get_parent() == terrain, "%s foliage only mounts visual nodes" % id)
		_check(plants.grass.multimesh.instance_count == LAYOUT.GRASS[id].size()
			and LAYOUT.GRASS[id].size() > 25, "%s batches its grass tufts" % id)
		_check(plants.covers.size() == LAYOUT.TREES[id].size(), "%s renders every authored replacement" % id)
		for cover in plants.covers:
			var foot: Vector2 = cover.position
			var end := "%s %s" % [id, foot]
			var matched := false
			for collider in terrain.get_node("TerrainColliders").get_children():
				if collider is CollisionShape2D and collider.shape is RectangleShape2D:
					var size: Vector2 = collider.shape.size
					if size in [Vector2(8,16), Vector2(16,21)] and collider.position.distance_squared_to(foot) <= 0.25:
						matched = true
						break
			_check(matched, "existing trunk at " + end)
			if id == &"forest":
				_check(not BRIDGE.TREES.has(foot), "preserve the detailed forest tree at " + end)
			if id == &"wind":
				_check(cover.sprite.texture is AtlasTexture and cover.scale == Vector2.ONE,
					"original plateau art at original scale " + end)
			else:
				species[cover.sprite.texture.resource_path] = true
		var tree: Node2D = plants.covers[0]
		player.position = tree.global_position + Vector2(0,-18)
		animal.position = player.position + Vector2(8,-7)
		var subjects := BRIDGE.sample_subjects(actors, player)
		_check(plants.update_cover(player, subjects, 0.3) > 0.4
			and tree.slots.has(str(animal.get_instance_id())), "%s grants separate cover to player and creature" % id)
		player.position = tree.global_position + Vector2(0,18)
		_check(is_zero_approx(plants.update_cover(player, BRIDGE.sample_subjects(actors, player), 0.3))
			or not tree.slots.has(str(player.get_instance_id())), "%s removes cover after passing the trunk" % id)
		plants.free()
		terrain.free()
	_check(species.size() == 4, "four original tree silhouettes are mounted")
	actors.free()
	print("CARLOS_ART02_NATURE ", JSON.stringify({"checks": checks, "errors": errors}))
	quit(0 if errors.is_empty() else 1)

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)
