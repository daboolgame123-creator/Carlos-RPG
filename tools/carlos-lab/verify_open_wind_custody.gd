extends "res://verify_cave_guardian.gd"
## Real canonical bear, immutable identity and reward ledger. Controlled
## initial placement and one confirmed arrow-contact fixture only.
## The approach itself runs native AI against the real public crossing.
const MonsterActor=preload("res://monster_actor.gd")
const DT:=1.0/60.0
const ID:=&"bear_ruins"
var report: Dictionary={}

func bear(n: Node) -> Dictionary:
	for t in n.combat.all_threats():
		if t.id==ID: return t
	return {}

func settle(n: Node) -> bool:
	for i in range(300):
		n.stream.update_position(n.player.position)
		var ready:=true
		for id in n.stream._wanted:
			if not n.stream.loaded.has(id): ready=false
		if ready:
			n._update_context()
			n.mount.sync()
			await physics_frame
			await physics_frame
			return true
		OS.delay_msec(2)
		await physics_frame
	return false

func count_bears(n: Node,home: Vector2) -> int:
	var count:=0
	for actor in n._actors.get_children():
		if actor is MonsterActor and actor.kind==&"bear" and actor.home==home: count+=1
	return count

# The parent assertion records the result but returns void.
# Early exits need a separate boolean guard, not weaker assertions.
func require_check(ok: bool, label: String) -> bool:
	expect(ok,label)
	return ok

func finish(n: Node) -> void:
	n.free()
	await process_frame
	print("CARLOS_SEAM_CUSTODY ",JSON.stringify({"checks":checks,"errors":errors,"report":report,"method":"real canonical life; controlled initial pose and confirmed arrow contact; native AI crossing, real stream and disk, authoritative death and renewal"}))
	quit(0 if errors.is_empty() else 1)

func run() -> void:
	var n:=game()
	var home: Vector2=bear(n).home
	expect(home==Vector2(2036,424),"canonical home")
	for region in n.stream.definitions:
		expect(Combat.position_region(&"forest",region.bounds.get_center())==region.id,"authoritative region bounds "+str(region.id))
	expect(Combat.position_region(&"forest",Vector2(-1,306))==&"" and Combat.position_region(&"forest",Vector2(10,800))==&"","no fallback outside authored terrain")
	# Allow the whole actor body to clear the seam before evicting its
	# home, so the temporary gate never appears through the initial body.
	n.player.position=Vector2(2036,660)
	await settle(n)
	var t:=bear(n)
	if not require_check(n.stream.loaded.has(&"forest") and n.stream.loaded.has(&"hollow") and is_instance_valid(t.actor),"both real scenes and original bear"):
		await finish(n); return
	t.actor.position=Vector2(2036,566)
	t.actor.reset_physics_interpolation()
	t.position=t.actor.position
	await physics_frame
	await physics_frame
	expect(not n.combat._blocked(t.position,n.player.position),"actual portal line of sight")
	n.combat._arrow_damage(t,t.actor,1,Vector2.UP,false)
	expect(t.hp==9 and n.combat.ranged_alerts.has(ID),"confirmed surviving arrow response")
	var crossed:=false
	for i in range(180):
		n.combat._tick_threat(t,t.actor,DT)
		if t.actor.position.y>610.0:
			crossed=true
			break
		await physics_frame
	if not require_check(crossed and t.region==&"forest" and t.home==home,"native AI crosses without changing home"):
		await finish(n); return
	var visitor:Vector2=t.actor.position
	var original_actor:Node=t.actor
	expect(count_bears(n,home)==1 and n.world_audit().valid,"one live canonical actor")
	# A distant fixture position evicts the home scene, but the actor's
	# physical scene remains loaded. No AI ticks during this manipulation.
	n.player.position=Vector2(2036,850)
	await settle(n)
	if not require_check(not n.stream.loaded.has(&"forest") and n.stream.loaded.has(&"hollow") and is_instance_valid(original_actor) and t.actor==original_actor,"unload home retains visitor"):
		await finish(n); return
	expect(t.position==visitor and count_bears(n,home)==1,"visitor location and identity retained")
	var saved:Dictionary=n._snapshot.capture(n)
	var valid:Dictionary=n._snapshot.validate(saved)
	if not require_check(valid.ok,"legal cross-region snapshot "+str(valid.get("error",""))):
		await finish(n); return
	var invalid:=saved.duplicate(true)
	for record in invalid.combat.threats:
		if record.id==ID:
			record.position=Vector2(2900,700)
			record.pose.position=record.position
	expect(not n._snapshot.validate(invalid).ok,"unbounded foreign position refused")
	n=await roundtrip(n,"seam-canonical-visitor")
	t=bear(n)
	if not require_check(n.load_result.ok and n._snapshot.capture(n)==saved and is_instance_valid(t.actor),"exact visitor restored"):
		await finish(n); return
	expect(not n.stream.loaded.has(&"forest") and n.stream.loaded.has(&"hollow") and count_bears(n,home)==1 and t.actor.position==visitor,"restore physical scene without duplicate home actor")
	# Evict the physical scene itself and then load it again; the same
	# canonical life is materialized at its saved position, not at home.
	n.stream.ensure_region(&"oak")
	expect(not is_instance_valid(t.actor) and t.position==visitor,"physical eviction preserves model position")
	n.stream.ensure_region(&"hollow")
	await physics_frame
	await physics_frame
	if not require_check(is_instance_valid(t.actor) and t.actor.position==visitor and count_bears(n,home)==1,"physical reload materializes one visitor"):
		await finish(n); return
	n.player.position=visitor+Vector2(0,24)
	n.player.reset_physics_interpolation()
	n._update_context()
	await physics_frame
	await physics_frame
	var before:int=n.trade.player[&"hide"]
	expect(n.combat.damage_threat(t,t.actor,t.hp,&"sword"),"authoritative visitor death")
	expect(n.progression.state.total_xp==100 and n.lifecycle.state.lives[ID].generation==0,"one canonical XP and life")
	expect(n.combat.collect_loot() and not n.combat.collect_loot() and n.trade.player[&"hide"]==before+1,"one visitor loot")
	expect(n.world_audit().valid,"death/loot accounting")
	var due:float=n.lifecycle.state.lives[ID].due
	n.player.position=n.SPAWN
	n.stream.ensure_region(&"forest")
	n.lifecycle.advance(due-0.01,n.player.position)
	expect(t.hp==0,"no early renewal")
	n.lifecycle.advance(due,n.player.position)
	expect(t.hp==10 and t.region==&"forest" and t.home==home and t.position==home and n.lifecycle.state.lives[ID].generation==1,"one renewed life at original home")
	expect(is_instance_valid(t.actor) and t.actor.position==home and count_bears(n,home)==1 and n.progression.state.total_xp==100,"one renewed actor; no repeat reward")
	n.lifecycle.advance(due,n.player.position)
	expect(n.lifecycle.state.lives[ID].generation==1 and n.trade.player[&"hide"]==before+1 and n.world_audit().valid,"repeat advance cannot duplicate")
	report={"visitor":[visitor.x,visitor.y],"home":[home.x,home.y],"generation":n.lifecycle.state.lives[ID].generation,"xp":n.progression.state.total_xp,"hide_gained":n.trade.player[&"hide"]-before}
	# Fork the verified live visitor snapshot into an independent scenario.
	# Do not alter the already verified death/reward/renewal state above.
	n.free()
	await process_frame
	n=game(saved)
	await verify_wait_return(n,home,visitor)
	await finish(n)

func verify_wait_return(n: Node,home: Vector2,visitor: Vector2) -> void:
	var t:=bear(n)
	if not require_check(n.load_result.ok and is_instance_valid(t.actor) and not n.stream.loaded.has(&"forest") and n.stream.loaded.has(&"hollow"),"return fixture resumes with home absent"):
		return
	var actor:Node=t.actor
	var hp:int=n.player.hp
	var stayed_loaded:=true
	var last_y:float=actor.position.y
	var waiting_point:Vector2=actor.position
	var max_wait_drift:=0.0
	for i in range(120):
		n.combat._tick_threat(t,t.actor,DT)
		stayed_loaded=stayed_loaded and t.actor==actor and actor.position.y>=576.0 and n.stream.contains_loaded_point(actor.position)
		if i==60: waiting_point=actor.position
		if i>60: max_wait_drift=maxf(max_wait_drift,actor.position.distance_to(waiting_point))
		await physics_frame
	last_y=actor.position.y
	var gate_x:float=actor.position.x
	expect(stayed_loaded and last_y<visitor.y and last_y>=576.0,"visitor approaches but never enters missing home")
	expect(max_wait_drift<0.1 and not actor.moving and actor.velocity.length()<0.1 and not t.engaged and not n.combat.ranged_alerts.has(ID),"waits at temporary gate after disengaging")
	expect(n.player.hp==hp and count_bears(n,home)==1 and t.hp==9 and n.world_audit().valid,"waiting retains one live wounded actor without damage or rewards")
	# Restore the neighborhood through the ordinary player-driven prefetch
	# path, not ensure_region(), which would evict the visitor's scene.
	n.player.position=Vector2(2036,700)
	if not require_check(await settle(n) and n.stream.loaded.has(&"forest") and n.stream.loaded.has(&"hollow") and t.actor==actor,"ordinary prefetch restores home without replacing visitor"):
		return
	var ticks:=0
	for i in range(360):
		n.combat._tick_threat(t,t.actor,DT)
		ticks+=1
		if actor.position.distance_to(home)<3.0: break
		await physics_frame
	expect(actor.position.distance_to(home)<3.0 and not t.engaged and t.region==&"forest","native return completes after load")
	expect(n.player.hp==hp and t.hp==9 and n.lifecycle.state.lives[ID].generation==0 and n.progression.state.total_xp==0 and count_bears(n,home)==1 and n.world_audit().valid,"return preserves health, life, rewards and world")
	report["return_wait"]={"gate_y":last_y,"gate_x":gate_x,"max_wait_drift":max_wait_drift,"wait_ticks":120,"resume_ticks":ticks,"home_distance":actor.position.distance_to(home),"same_actor":t.actor==actor}
