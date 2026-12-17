extends SceneTree
const J=preload("res://journey_state.gd")
const Cave=preload("res://cave_interior.gd")
var checks:=0
var errors:Array[String]=[]
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: errors.append(label)
func run() -> void:
	var g = load("res://game.tscn").instantiate()
	g.character_id="8".repeat(32)
	g.boot_mode=&"fresh"
	root.add_child(g)
	g.set_physics_process(false)
	g.set_process(false)
	var oak:Vector2=J.POINTS[&"oak"].position
	var willow:Vector2=J.POINTS[&"willow"].position
	check(g._near_rest()==&"oak" and g._rest_here(),"real starting camp discovered")
	check(not g._travel_to_rest(&"willow"),"undiscovered travel refused")
	g.stream.ensure_region(&"willow")
	g.player.position=willow
	g.player.hp=1
	g.combat.resources.spend_stamina(50)
	check(g._rest_here() and g.player.hp==g.player.max_hp and g.combat.resources.full(),"second camp replenishes resources")
	check(g.journey.state.last==&"willow" and g.journey.state.visited.size()==2,"separate camp discovery")
	var purse:int=g.trade.player[&"copper"]
	check(g._travel_to_rest(&"oak") and g.player.position==oak and g.trade.player[&"copper"]==purse,"ordinary fast travel does not charge")
	check(g._rest_here(),"update last-used checkpoint only on rest")
	check(g._begin_rest_wait(19.0),"wait plan starts at refuge")
	for i in 100:
		if g._rest_wait_until<=0.0: break
		g._step_rest_wait()
	check(absf(g.clock.hour-19.0)<0.001 and g._rest_wait_until==0.0,"native world reaches evening in bounded slices")
	check(g.economy.now>7.7 and g.world_audit().valid,"wait really advanced and preserved economy")
	for threat in g.combat.threats:
		if threat.id == &"slime_spring":
			g.combat.damage_threat(threat, threat.actor, 100, &"sword")
			check(not g.combat.damage_threat(threat, threat.actor, 100, &"sword"), "repeated death rejected")
			break
	var earned: int = g.journey.state.essence
	check(earned == J.SOULS.slime, "slime funded the death fixture automatically")
	var owned_before:Dictionary=g.armory.state.duplicate(true)
	var xp_before:int=g.progression.state.total_xp
	g.stream.ensure_region(Cave.REGION_ID)
	g.player.position=Cave.ARRIVAL
	# Wait for actual authored collision shapes to register.
	await physics_frame
	g.combat.momentum.points=44
	g.player.hp=0
	g._return_to_village()
	check(g.player.position==oak and g.journey.state.essence==0 and g.journey.state.drop.amount==earned and g.combat.momentum.points==0,"cave death drops only essence and resets momentum")
	check(g.trade.player[&"copper"]==purse and g.armory.state==owned_before and g.progression.state.total_xp==xp_before,"death retains separate material custody and experience")
	var drop:Vector2=g.journey.state.drop.point
	check(Cave.contains_floor(drop),"valid cave drop stays in cave")
	check(not g._recover_essence(),"town cannot remotely recover cave essence")
	var saved:Dictionary=g._snapshot.capture(g)
	var before:Dictionary=g._snapshot.validate(saved)
	check(before.ok,"save after death: "+before.error)
	if before.ok:
		var r:Dictionary=g._snapshot.apply_validated(g,saved)
		check(r.ok and g.journey.state.drop.point==drop,"same drop after checkpoint re-open")
	g.stream.ensure_region(Cave.REGION_ID)
	g.player.position=drop
	await physics_frame
	check(g._recover_essence() and not g._recover_essence() and g.journey.state.essence==earned,"recover exact amount once")
	g.player.hp=0
	g._return_to_village()
	g.player.hp=0
	g._return_to_village()
	check(g.journey.state.drop.is_empty() and g.journey.state.lost==earned,"second death retires old drop")
	check(not g._recover_essence() and J.valid(g.journey.state),"lost essence cannot be recovered")
	var edge:Vector2=g._death_drop_point(Vector2(100000,100000),oak)
	check(edge==oak,"outside/invalid terrain falls back to known rest marker")
	var f:Dictionary=g._snapshot.capture(g)
	f.extensions.journey.essence=1
	check(not g._snapshot.validate(f).ok,"minted balance rejected")
	var trial=J.new()
	trial.record_damage(&"guardian",&"guardian",0,18,18,true,true)
	var cost: int = trial.level_cost()
	check(trial.buy_level(1,cost) and not trial.buy_level(1,cost) and trial.state.essence == J.SOULS.guardian - cost
		and J.valid(trial.state), "level purchase debits exactly once")
	g.queue_free()
	await process_frame
	print("CARLOS_P7D_JOURNEY ",JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
