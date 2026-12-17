extends SceneTree

const WEST := preload("res://world/owner/central_west_meadows.tscn")
const TREE := preload("res://world_authoring/templates/tree.tscn")
const ROCK := preload("res://world_authoring/templates/rock.tscn")
const FENCE := preload("res://world_authoring/templates/fence.tscn")
const CASES := ["added", "edited", "outside", "prop-overlap", "terrain-overlap", "blocked-road"]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var production := args.size() == 2 and args[1] == "--current"
	if OS.get_environment("CARLOS_P9_WEST_TEST") != "1" or (args.size() != 1 and not production) or not args[0].is_absolute_path():
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(2)
		return
	var cases := ["production-edited"] if production else CASES
	for case_name in cases:
		var scene := WEST.instantiate()
		edit_fixture(scene, case_name)
		var packed := PackedScene.new()
		var file := args[0].path_join(case_name + ".tscn")
		if FileAccess.file_exists(file) or packed.pack(scene) != OK or ResourceSaver.save(packed, file) != OK:
			scene.free()
			push_error("Could not write authoring fixture %s" % file)
			quit(1)
			return
		scene.free()
	print("CARLOS_P9_WEST_FIXTURES ", JSON.stringify(cases))
	quit()

func edit_fixture(scene: Node, case_name: String) -> void:
	match case_name:
		"production-edited":
			add_prop(scene, ROCK, &"ReviewMeadowStone", Vector2(434, 230))
			add_prop(scene, TREE, &"ReviewTrailBirch", Vector2(388, 255))
			scene.get_node("Props/MeadowBoulder").free()
			var mill := scene.get_node("Props/WaterMill") as Node2D
			mill.name = &"ReviewMill"
			mill.position.x -= 8.0
			var home := scene.get_node("Props/MillerHome") as Node2D
			home.position.x += 8.0
		"added":
			add_prop(scene, TREE, &"NewBirch", Vector2(370, 204))
			add_prop(scene, ROCK, &"NewRock", Vector2(606, 188))
		"edited":
			scene.get_node("Props/FieldFence").free()
			var tree := scene.get_node("Props/GladeEdgeTree") as Node2D
			tree.name = &"RenamedBirch"
			tree.position = Vector2(304, 182)
			var hill := scene.get_node("Props/HillTree") as Node2D
			hill.position = Vector2(573, 173)
			hill.rotation_degrees = 20
		"outside":
			add_prop(scene, ROCK, &"BeyondTheLine", Vector2(5, 80))
		"prop-overlap":
			# The footprints intersect at their edges, while both centers are clear of the other rock.
			add_prop(scene, ROCK, &"FirstRock", Vector2(373, 206))
			add_prop(scene, ROCK, &"SecondRock", Vector2(389, 206))
		"terrain-overlap":
			add_prop(scene, ROCK, &"InTheRiver", Vector2(440, 430))
		"blocked-road":
			add_prop(scene, FENCE, &"AcrossTheRoad", Vector2(750, 306))

func add_prop(scene: Node, template: PackedScene, prop_name: StringName, position: Vector2) -> void:
	var prop := template.instantiate() as Node2D
	prop.name = prop_name
	prop.position = position
	scene.get_node("Props").add_child(prop)
	prop.owner = scene
