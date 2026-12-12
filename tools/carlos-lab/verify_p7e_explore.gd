extends SceneTree
const X=preload("res://exploration_ledger.gd")
const J=preload("res://journey_state.gd")
const Cave=preload("res://cave_interior.gd")
var checks:=0
var errors:Array[String]=[]
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: errors.append(label)
func run() -> void:
	var g=load("res://game.tscn").instantiate()
	g.character_id="9".repeat(32)
	g.boot_mode=&"fresh"
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	check(g.exploration.cells.size()==1,"first world reveals only visited cell")
	check(not g.discovered.has(X.QUIET_ID),"future secret absent")
	g.stream.ensure_region(&"willow")
	g.player.position=X.QUIET_POINT
	await physics_frame
	g.clock.hours=12.0
	g._update_context()
	check(g.exploration.cells.size()==2 and g.atlas._map._progressive,"cross-region exploration records second cell only")
	check(not g._discover_quiet_place(),"no noon clue")
	g.clock.hours=7.7
	check(X.weather(g.clock.hours)==&"mist" and g._discover_quiet_place() and not g._discover_quiet_place(),"bounded morning weather discovery once")
	g._toggle_atlas()
	g.atlas._journal_button.pressed.emit()
	check(g.atlas._journal_index==0 and g.atlas._listed.size()>0 and not g.atlas._map.visible,"Arabic journal starts on quest section")
	for i in 3: g.atlas._journal_button.pressed.emit()
	check(g.atlas._journal_index==3,"all four journal sections accessible")
	var seen:=false
	for row in g.atlas._listed:
		if row.name==X.QUIET.name: seen=true
	check(seen,"discovery listed only after visiting lawful clue")
	g.atlas.close()
	check(not g._travel_to_rest(&"oak"),"travel from outside rest refused even on road")
	check(g.mount.grant_test_horse(),"fixture owns one existing horse")
	check(g.mount.set_following(true) and g.mount.state.position.distance_to(g.player.position)>40.0,"calling horse moves no ownership/position instantly")
	var stamina:float=g.combat.resources.state.stamina
	var sprint:float=g.exploration.horse_predicted_speed(1.0,true)
	check(sprint>240.0 and g.exploration.horse_energy==80.0 and g.combat.resources.state.stamina==stamina,"separate horse sprint reservoir")
	for i in 10: g.exploration.horse_predicted_speed(1.0,true)
	check(g.exploration.horse_predicted_speed(1.0,true)==240.0 and g.exploration.horse_energy>=0.0,"empty horse still walks")
	var saved:Dictionary=g._snapshot.capture(g)
	check(g._snapshot.validate(saved).ok and saved.extensions.exploration.weather==&"mist","weather, map and mount progress snapshot: "+g._snapshot.validate(saved).error)
	var forged:Dictionary=saved.duplicate(true)
	forged.extensions.exploration.weather=&"clear"
	check(not g._snapshot.validate(forged).ok,"weather/clock mismatch refused")
	check(g._snapshot.apply_validated(g,saved).ok and g.exploration.horse_energy==saved.extensions.exploration.horse_energy and g.exploration.cells.size()==2,"resume exact exploration")
	g.stream.ensure_region(Cave.REGION_ID)
	g.player.position=Cave.ARRIVAL
	check(not g.mount.toggle() and g.mount.last_error==&"cave_horse" and not g.mount.set_following(true),"no horse in cave")
	check(not g._travel_to_rest(&"willow"),"no fast travel from dungeon")
	g.queue_free()
	await process_frame
	print("CARLOS_P7E_EXPLORE ",JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
