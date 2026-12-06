extends SceneTree
const Scene = preload("res://game.tscn")
const Codec = preload("res://save_codec.gd")
var records := []
func _initialize() -> void: call_deferred("run")
func save(n: Node, name: String) -> void:
	n._update_context()
	var state: Dictionary = n._snapshot.capture(n)
	var valid: Dictionary = n._snapshot.validate(state)
	assert(valid.ok,valid.error)
	var encoded := Codec.encode(state)
	assert(encoded.ok)
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../engineering/evidence/godot07b1/legacy/"+name+".carlos"),FileAccess.WRITE)
	file.store_buffer(encoded.bytes)
	records.append({"name":name,"goblin":state.combat.threats[4],"life":state.extensions.lifecycle.lives[&"goblin_cave"],"xp":state.extensions.progression.total_xp,"iron":state.trade.player[&"iron_ore"]})
func run() -> void:
	assert(FileAccess.file_exists("res://../engineering/CARLOS_GODOT_07B1_PLAN.md"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../engineering/evidence/godot07b1/legacy"))
	var n = Scene.instantiate(); n.boot_mode = &"fresh"; n.persistence_enabled = false
	root.add_child(n); n.set_process(false); n.set_physics_process(false); n.clock.set_process(false)
	n.stream.ensure_region(&"hollow")
	var g: Dictionary = n.combat.threats[4]
	assert(g.id == &"goblin_cave" and g.region == &"hollow")
	n.player.position = g.home+Vector2(0,-28)
	await physics_frame; await physics_frame
	save(n,"alive")
	assert(n.combat.damage_threat(g,g.actor,3,&"sword",n.player.position))
	save(n,"wounded")
	assert(n.combat.damage_threat(g,g.actor,4,&"sword",n.player.position))
	save(n,"dead-uncollected")
	assert(n.combat.collect_loot())
	save(n,"collected")
	n.player.position = n.SPAWN; n.stream.ensure_region(&"oak")
	for tick in 14412: n._world_step(1.0/60.0,0.0)
	save(n,"generation-one")
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../engineering/evidence/godot07b1/legacy/fixtures.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"source_commit":"2e4f9e9129eec3b8c5cf6dcbc245f4958e69d414","cases":records},"\t"))
	n.free(); print("LEGACY07B1_FIXTURES PASS cases=5"); quit()
