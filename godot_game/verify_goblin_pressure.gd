extends "res://verify_cave_guardian.gd"
const Tactics=preload("res://goblin_tactics.gd")
const Utility=preload("res://goblin_utility.gd")
const Poise=preload("res://goblin_poise.gd")
var observations: Array[Dictionary]=[]

func cave_game() -> Node:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	return n

func model() -> void:
	expect(Utility.select(Utility.pursuit_scores(Tactics.LEGACY,70.0,-40.0,true),"a")==Utility.RUSH,"observed retreat opens rush")
	for distance in [20.0,55.0,97.0,120.0]:
		expect(Utility.pursuit_scores(Tactics.LEGACY,distance,-40.0,true)[Utility.RUSH]==0.0,"rush distance gate")
	for speed in [0.0,30.0,-10.0]:
		expect(Utility.pursuit_scores(Tactics.LEGACY,70.0,speed,true)[Utility.RUSH]==0.0,"rush must observe retreat")
	expect(Utility.pursuit_scores(Tactics.RUSH,70.0,-40.0,true)[Utility.RUSH]==0.0,"no consecutive rush")
	expect(Utility.pursuit_scores(Tactics.QUICK,70.0,-40.0,false)[Utility.RUSH]==0.0,"no blocked rush")
	expect(is_equal_approx(Tactics.rush_time(Tactics.RUSH_COOLDOWN,0.0)*Tactics.RUSH_SPEED,Tactics.RUSH_DISTANCE),"rush bounded integrated travel")
	expect(Utility.select(Utility.chain_scores(true),"a")==Utility.CHAIN and Utility.select(Utility.chain_scores(false),"a")==Utility.PRESS,"chain eligibility")
	expect(Utility.select(Utility.attack_scores(Tactics.QUICK,30.0,1.0,0.0,false,true),"a")==Utility.COUNTER,"visible attack opening")
	expect(Utility.attack_scores(Tactics.FOLLOWUP,30.0,1.0,0.0,false,true)[Utility.COUNTER]==0.0,"counter cannot repeat on open cycle")
	expect(Utility.attack_scores(Tactics.LEGACY,30.0,1.0,0.0,false,true)[Utility.COUNTER]==0.0,"first ordinary tell remains")
	expect(Utility.recovery_scores(30.0,1.0,false,false,false,false,true,false,true,true)[Utility.COUNTER]>0.90,"opening competes at recovery")
	expect(Utility.recovery_scores(30.0,1.0,false,false,true,false,true,false,true,true)[Utility.COUNTER]==0.0,"recent hit cannot give instant counter")

func rush() -> void:
	var n=await cave_game()
	var g: Dictionary=n.combat.threats[4]
	var origin: Vector2=g.actor.position
	n.player.position=origin+Vector2(0,72)
	var hp: int=n.player.hp
	Input.action_press(&"move_down")
	await step(n,1)
	Input.action_release(&"move_down")
	expect(g.step_clock==Tactics.RUSH and g.cooldown==Tactics.RUSH_COOLDOWN and g.windup==0.0,"real retreat triggers rush")
	if g.step_clock!=Tactics.RUSH:
		observations.append({"kind":"rush_gate","distance":g.actor.position.distance_to(n.player.position),"velocity":str(n.player.velocity),"mode":g.step_clock,"cooldown":g.cooldown,"blocked":n.combat._blocked(g.actor.position,n.player.position),"choice":n.combat.goblin_decisions.get(g.id,{})})
		n.free(); await process_frame; return
	var heading: Vector2=g.aim
	var decision: int=n.combat.goblin_decisions[g.id].count
	n.player.position=origin+Vector2(28,78)
	await step(n,5)
	expect(g.actor.position.distance_to(origin)<0.1,"short rush preparation")
	await step(n,10)
	expect(g.actor.position.distance_to(origin)>10.0 and g.actor.goblin_pose().action==&"goblin_rush" and g.aim==heading and n.combat.goblin_decisions[g.id].count==decision,"real locked burst")
	expect(n.player.hp==hp,"movement-only burst did damage")
	var saved: Dictionary=n._snapshot.capture(n)
	var bad: Dictionary=saved.duplicate(true)
	bad.combat.threats[4].windup=0.10
	expect(not n._snapshot.validate(bad).ok,"rush cannot have attack tell")
	n=await roundtrip(n,"goblin-rush")
	g=n.combat.threats[4]
	expect(n._snapshot.capture(n)==saved and g.actor.goblin_pose().action==&"goblin_rush","rush save exact pose and heading")
	# Measure the burst through its motion interval, not the later chase.
	for i in range(30):
		if g.cooldown<=Tactics.RUSH_COOLDOWN-Tactics.RUSH_END: break
		await step(n,1)
	var travel: float=g.actor.position.distance_to(origin)
	expect(travel>25.0 and travel<=Tactics.RUSH_DISTANCE+2.0 and n.player.hp==hp,"rush bounded without contact damage")
	expect((g.actor.position-origin).normalized().dot(heading)>0.98,"rush did not home onto changed position")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"rush snapshot world")
	observations.append({"kind":"rush","travel":travel,"damage":hp-n.player.hp})
	n.free(); await process_frame

func chain(dodge_second: bool) -> void:
	var n=await cave_game()
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,22)
	n.player.facing=Vector2.UP
	var hp: int=n.player.hp
	await step(n,1)
	expect(g.step_clock==Tactics.QUICK and g.windup>0.0,"chain first readable strike")
	await step(n,28)
	expect(g.step_clock==Tactics.CHAIN_PENDING and n.player.hp==hp-1 and g.windup==0.0,"confirmed close hit commits one followup")
	if g.step_clock!=Tactics.CHAIN_PENDING:
		n.free(); await process_frame; return
	if dodge_second:
		var saved: Dictionary=n._snapshot.capture(n)
		var bad: Dictionary=saved.duplicate(true)
		bad.combat.threats[4].cooldown=Tactics.CHAIN_GAP+0.01
		expect(not n._snapshot.validate(bad).ok,"chain gap validator")
		n=await roundtrip(n,"goblin-chain-gap")
		g=n.combat.threats[4]
		expect(n._snapshot.capture(n)==saved,"chain gap exact save")
	for i in range(30):
		if g.windup>0.0: break
		await step(n,1)
	expect(g.step_clock==Tactics.FOLLOWUP and is_equal_approx(g.windup,Tactics.FOLLOW_TELL) and g.actor.goblin_pose().action==&"goblin_followup" and n.player.hp==hp-1,"second swing full independent warning")
	if g.windup<=0.0:
		n.free(); await process_frame; return
	var locked: Vector2=g.aim
	if dodge_second: n.player.position=g.actor.position+Vector2(30,0)
	await step(n,10)
	expect(n.player.hp==hp-1 and g.aim==locked,"second swing no early hit or tracking")
	await step(n,16)
	expect(n.player.hp==hp-(1 if dodge_second else 2) and g.windup==0.0 and g.cooldown>0.90,"second swing real dodgeable contact and recovery")
	for i in range(100):
		n.player.position=g.actor.position+Vector2(0,30)
		await step(n,1)
		if g.windup>0.0: break
	expect(g.step_clock in [Tactics.QUICK_SKIP,Tactics.HEAVY_SKIP] and g.windup>0.0,"chain ends with open next cycle")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"chain world snapshot")
	observations.append({"kind":"chain","dodged":dodge_second,"damage":hp-n.player.hp})
	n.free(); await process_frame

func counter() -> void:
	var n=await cave_game()
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,36)
	n.player.facing=Vector2.UP
	await step(n,1)
	n.player.position=g.actor.position+Vector2(30,0)
	n.player.facing=Vector2.RIGHT
	await step(n,28)
	await step(n,5)
	var hp: int=g.hp
	var player_hp: int=n.player.hp
	# Actual sword input pointed away; no fabricated recovery flag.
	n.combat.attack(Vector2.RIGHT)
	await step(n,12)
	expect(g.hp==hp,"real whiff")
	expect(g.step_clock==Tactics.FOLLOWUP and g.windup>0.0 and n.combat.goblin_decisions[g.id].action==Utility.COUNTER,"visible whiff follow-through prompted counter")
	if g.step_clock==Tactics.FOLLOWUP and g.windup>0.0:
		var locked: Vector2=g.aim
		n.player.position=g.actor.position+Vector2(0,36)
		await step(n,30)
		expect(n.player.hp==player_hp and g.aim==locked,"counter did not track escape")
	n.combat.damage_threat(g,g.actor,1,&"sword",n.player.position,false,true,3)
	expect(n.combat.goblin_poise.phase(g.id)==Poise.STAGGER and g.step_clock==0.0 and g.windup==0.0,"new pressure remains interruptible")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"counter snapshot world")
	observations.append({"kind":"counter","enemy_hp":hp,"dodged_damage":player_hp-n.player.hp})
	n.free(); await process_frame

func run() -> void:
	model()
	await rush()
	await chain(false)
	await chain(true)
	await counter()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"scope":"actual retreat motion, physical burst without damage, two independently telegraphed strikes, visible sword follow-through counter, interruption, save parity"}
	print("CARLOS_GOBLIN_PRESSURE ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("goblin-pressure.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
