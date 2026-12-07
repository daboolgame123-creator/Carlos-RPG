extends "res://verify_cave_guardian.gd"
const Tactics=preload("res://goblin_tactics.gd")
const Utility=preload("res://goblin_utility.gd")
var observations: Array[Dictionary]=[]

func model() -> void:
	for prior in Tactics.MODES:
		for distance in [16.0,30.0,36.0,44.0,60.0]:
			for health in [1.0,0.28]:
				for closing in [-40.0,0.0,40.0]:
					var scores:=Utility.attack_scores(prior,distance,health,closing,true)
					var choice:=Utility.select(scores,"same encounter")
					expect(scores.values().all(func(value): return value>=0.0 and value<=1.0),"attack scores normalized")
					expect(choice==Utility.select(scores,"same encounter"),"replay changed decision")
					expect(distance<=38.0 or scores[Utility.HEAVY]==0.0,"out-of-range heavy viable")
					if distance>46.0: expect(choice==&"","out-of-range attack selected")
					elif Tactics.defended(prior):
						expect(Utility.attack_mode(prior,choice) in [Tactics.QUICK_SKIP,Tactics.HEAVY_SKIP],"defense needs open cycle")
	var normal:=Utility.attack_scores(Tactics.QUICK,30.0,1.0,0.0,true)
	var leaving:=Utility.attack_scores(Tactics.QUICK,30.0,1.0,-40.0,true)
	var injured:=Utility.attack_scores(Tactics.QUICK,30.0,0.28,0.0,true)
	expect(Utility.select(normal,"a")==Utility.HEAVY and Utility.select(leaving,"a")==Utility.QUICK and Utility.select(injured,"a")==Utility.QUICK,"observed speed and health change attack")
	var guard:=Utility.recovery_scores(30.0,1.0,false,true,false,false,true,true,true)
	var flank:=Utility.recovery_scores(30.0,1.0,false,false,false,false,true,true,true)
	var retreat:=Utility.recovery_scores(30.0,0.28,false,true,false,false,true,true,true)
	expect(Utility.select(guard,"a")==Utility.GUARD and Utility.select(flank,"a")==Utility.FLANK and Utility.select(retreat,"a")==Utility.WITHDRAW,"facing and injury change recovery")
	var blocked:=Utility.recovery_scores(30.0,0.28,false,true,false,false,false,false,true)
	expect(Utility.select(blocked,"a")==Utility.GUARD and blocked[Utility.WITHDRAW]==0.0 and blocked[Utility.FLANK]==0.0,"blocked movement not viable")
	var evade:=Utility.recovery_scores(20.0,1.0,false,true,false,true,true,true,true)
	expect(Utility.select(evade,"a")==Utility.EVADE,"near escape")
	var recent:=Utility.recovery_scores(30.0,0.28,false,true,true,false,true,true,true)
	expect(Utility.select(recent,"a")==Utility.REACTIVE,"confirmed hit priority")
	var late:=Utility.recovery_scores(20.0,0.28,true,true,false,true,true,true,false)
	expect(Utility.select(late,"a")==Utility.PRESS,"late save does not start mid-maneuver")
	var ties: Dictionary={Utility.FLANK:0.80,Utility.PRESS:0.79,Utility.GUARD:0.40,Utility.EVADE:0.0}
	var picks: Dictionary={}
	for i in range(64):
		var chosen:=Utility.select(ties,str(i))
		picks[chosen]=true
		expect(chosen in [Utility.FLANK,Utility.PRESS],"tie escaped top band")
	expect(picks.size()==2,"near equal decisions lack bounded variety")

func encounter(injured: bool) -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,36)
	n.player.facing=Vector2.UP
	if injured: n.combat.damage_threat(g,g.actor,5,&"bow",n.player.position)
	await step(n,1)
	expect(g.step_clock==Tactics.QUICK and g.windup>0.0 and n.combat.goblin_decisions[g.id].action==Utility.QUICK,"first actual choice is readable quick")
	var locked: Vector2=g.aim
	var hp: int=n.player.hp
	# Player moves out of the announced attack line; facing is a visible
	# observation, no enemy mode, clock, score or pose fixture mutation.
	n.player.position=g.actor.position+Vector2(30,0)
	n.player.facing=Vector2.LEFT if injured else Vector2.RIGHT
	await step(n,28)
	expect(n.player.hp==hp and g.aim==locked,"committed attack did not track sidestep")
	var origin: Vector2=g.actor.position
	var chosen: StringName=Utility.WITHDRAW if injured else Utility.FLANK
	for i in range(24):
		if Tactics.maneuver(g.step_clock): break
		await step(n,1)
	expect(Tactics.maneuver(g.step_clock) and n.combat.goblin_decisions[g.id].action==chosen,"live recovery score selected "+str(chosen))
	if not Tactics.maneuver(g.step_clock):
		n.free(); await process_frame; return
	var heading: Vector2=g.aim
	var mode: float=g.step_clock
	var count: int=n.combat.goblin_decisions[g.id].count
	var scores: Dictionary=n.combat.goblin_decisions[g.id].scores.duplicate()
	await step(n,6)
	expect(g.actor.position.distance_to(origin)>1.0 and g.aim==heading and n.combat.goblin_decisions[g.id].count==count,"one committed physical maneuver")
	n.player.facing=-n.player.facing
	await step(n,4)
	expect(g.step_clock==mode and g.aim==heading and n.combat.goblin_decisions[g.id].count==count,"player turn cannot flip committed choice")
	var saved: Dictionary=n._snapshot.capture(n)
	var bad: Dictionary=saved.duplicate(true)
	bad.combat.threats[4].windup=0.1
	expect(not n._snapshot.validate(bad).ok,"maneuver plus tell rejected")
	n=await roundtrip(n,"utility-"+str(chosen))
	g=n.combat.threats[4]
	expect(n._snapshot.capture(n)==saved and g.aim==heading and g.step_clock==mode,"exact committed maneuver restore")
	var final_position: Vector2=g.actor.position
	for i in range(45):
		if not Tactics.maneuver_active(g.step_clock,g.cooldown): break
		final_position=g.actor.position
		await step(n,1)
	var travel:=final_position.distance_to(origin)
	expect(travel>4.0 and travel<=Tactics.maneuver_speed(mode)*(Tactics.MANEUVER_END-Tactics.RECOVERY_REST)+0.2,"bounded maneuver distance")
	expect((final_position-origin).normalized().dot(heading)>0.99,"no hidden retarget")
	for i in range(100):
		n.player.position=g.actor.position+Vector2(0,30)
		n.player.facing=Vector2.UP
		await step(n,1)
		if g.windup>0.0: break
	expect(g.windup>0.0 and (not injured or g.step_clock in [Tactics.QUICK_SKIP,Tactics.HEAVY_SKIP]),"maneuver cannot permanently avoid combat")
	expect(n.world_audit().valid and n._snapshot.validate(n._snapshot.capture(n)).ok,"world/save invariants")
	observations.append({"action":str(chosen),"scores":scores,"travel":travel,"health":g.hp,"next_attack":g.step_clock})
	n.free(); await process_frame

func run() -> void:
	model()
	await encounter(false)
	await encounter(true)
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"scope":"normalized choices, bounded deterministic ties, observation-only attack/recovery, real maneuver commitment, exact active save restore and fair next attack"}
	print("CARLOS_GOBLIN_UTILITY ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("goblin-utility.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
