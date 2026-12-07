extends "res://verify_cave_guardian.gd"
const Poise=preload("res://goblin_poise.gd")
const Combo=preload("res://sword_combo.gd")
const Audio=preload("res://combat_audio.gd")
var observations: Array[Dictionary]=[]

func model() -> void:
	var p:=Poise.new()
	var id:=&"goblin_fixture"
	expect(not p.hit(id,0) and p.capture().is_empty(),"nonpilot contact")
	expect(not p.hit(id,1) and p.phase(id)==Poise.BUILD,"light builds pressure")
	p.advance(id,Poise.MEMORY+0.01)
	expect(p.capture().is_empty(),"isolated light expires")
	expect(not p.hit(id,2) and p.hit(id,1) and p.phase(id)==Poise.STAGGER,"two light hits break")
	for i in range(10):
		var before:=p.remaining(id)
		expect(not p.hit(id,3) and p.remaining(id)==before,"stagger cannot extend")
	p.advance(id,Poise.STAGGER_TIME)
	expect(p.phase(id)==Poise.RESIST and is_equal_approx(p.remaining(id),Poise.RESIST_TIME),"recovery to resistance")
	for i in range(10):
		expect(not p.hit(id,3),"protected contact cannot break")
		p.advance(id,0.10)
	expect(p.phase(id)==Poise.RESIST and is_equal_approx(p.remaining(id),0.20),"protected hits never restart clock")
	p.advance(id,0.21)
	expect(p.capture().is_empty() and p.hit(id,3),"strong finisher can break after resistance")
	p.advance(id,Poise.STAGGER_TIME+Poise.RESIST_TIME+0.01)
	expect(p.capture().is_empty(),"large tick ages both phases")
	expect(p.hit(id,3) and not p.hit(&"other",1) and p.phase(&"other")==Poise.BUILD,"per-target independence")
	p.clear(id)
	expect(p.phase(id)==&"" and p.phase(&"other")==Poise.BUILD,"reset scoped")
	expect(int(p.break_counts[id])==3,"diagnostic counts only genuine breaks")
	expect(Audio.make_sample(Audio.STAGGER_BREAK).data!=Audio.make_sample(Audio.SWORD_FINISH).data and Audio.make_sample(Audio.STAGGER_BREAK).data==Audio.make_sample(Audio.STAGGER_BREAK).data,"distinct deterministic break sample")

func encounter(rate: int) -> void:
	var n=game()
	n.clock.rate=rate
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	var g: Dictionary=n.combat.threats[4]
	if not is_instance_valid(g.actor):
		expect(false,"cave goblin absent"); n.free(); return
	n.player.position=g.actor.position+Vector2(0,32)
	await step(n,1)
	var hp: int=g.hp
	var player_hp: int=n.player.hp
	var original: Vector2=g.actor.position
	expect(g.windup>0.0,"actual committed quick tell")
	n.combat.attack(Vector2.UP)
	await step(n,10)
	expect(g.hp==hp-2 and g.windup>0.0 and n.combat.goblin_poise.phase(g.id)==Poise.BUILD,"single light retains tell")
	expect(n.combat.sword_combo.buffer_open(),"real second stroke window")
	var built: Dictionary=n._snapshot.capture(n)
	var bad: Dictionary=built.duplicate(true)
	if bad.extensions.has(&"goblin_poise"):
		bad.extensions[&"goblin_poise"][g.id].time=2.0
		expect(not n._snapshot.validate(bad).ok,"excess pressure memory")
		bad=built.duplicate(true); bad.extensions[&"goblin_poise"][&"wolf_road"]=bad.extensions[&"goblin_poise"][g.id].duplicate()
		expect(not n._snapshot.validate(bad).ok,"non-goblin pressure")
	else: expect(false,"missing pressure extension")
	if rate==1:
		n=await roundtrip(n,"poise-build")
		g=n.combat.threats[4]
		expect(n._snapshot.capture(n)==built,"pressure exact resume")
	n.combat.attack(Vector2.UP)
	await step(n,16)
	expect(g.hp==hp-4 and n.player.hp==player_hp,"two contacts and interrupted damage")
	expect(g.windup==0.0 and g.lunge==0.0 and g.cooldown==0.0 and g.actor.position==original and not g.actor.guarding and g.actor.goblin_pose().action==&"goblin_stagger","real cancellation and pose, no teleport")
	expect(n.combat.goblin_poise.phase(g.id)==Poise.STAGGER and n.combat.goblin_poise.remaining(g.id)>Poise.STAGGER_TIME-0.05,"fresh bounded stagger")
	if n.combat.goblin_poise.phase(g.id)!=Poise.STAGGER:
		n.free(); await process_frame; return
	var broken: Dictionary=n._snapshot.capture(n)
	bad=broken.duplicate(true); bad.combat.threats[4].windup=0.10
	expect(not n._snapshot.validate(bad).ok,"stagger plus pending tell accepted")
	bad=broken.duplicate(true); bad.extensions[&"goblin_poise"][g.id].time=Poise.STAGGER_TIME+0.01
	expect(not n._snapshot.validate(bad).ok,"excess stagger accepted")
	if rate==1:
		n=await roundtrip(n,"poise-stagger")
		g=n.combat.threats[4]
		expect(n._snapshot.capture(n)==broken and g.actor.goblin_pose().action==&"goblin_stagger","stagger exact resume")
	# The previous 0.30s opening was too subtle in the owner playtest.
	# Verify a real longer pose and unshaded marks at the old expiry.
	await step(n,18)
	expect(n.combat.goblin_poise.phase(g.id)==Poise.STAGGER and g.actor.goblin_pose().action==&"goblin_stagger" and g.actor._stagger_cue.visible,"readable break persists beyond old duration")
	expect(g.actor.goblin_pose().scale.y<0.80 and is_equal_approx(g.actor.goblin_pose().weapon_angle,PI*0.5),"lowered club and crouch")
	# A fresh protected tell must still proceed under another contact.
	for i in range(48):
		if not n.combat.sword_combo.active() and n.combat.goblin_poise.phase(g.id)==Poise.RESIST: break
		await step(n,1)
	expect(not g.actor._stagger_cue.visible and g.windup>0.0,"cue clears and new tell starts")
	n.combat.attack(Vector2.UP)
	await step(n,6)
	expect(g.hp==hp-6 and n.combat.goblin_poise.phase(g.id)==Poise.RESIST,"protected goblin takes real damage")
	expect(g.windup>0.0 and g.actor.stagger_remaining==0.0,"fresh tell not interrupted")
	var protected: Dictionary=n._snapshot.capture(n)
	if rate==1:
		n=await roundtrip(n,"poise-resist")
		g=n.combat.threats[4]
		expect(n._snapshot.capture(n)==protected,"resistance exact resume")
	var tell: float=g.windup
	var resistance: float=n.combat.goblin_poise.remaining(g.id)
	await step(n,ceili(tell*60.0)+2)
	expect(n.player.hp<player_hp and g.windup==0.0,"enemy got a real counterattack")
	expect(n.combat.goblin_poise.remaining(g.id)<resistance,"contact extended resistance")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"poise altered world accounting")
	observations.append({"rate":rate,"first_damage":2,"second_damage":2,"stagger":Poise.STAGGER_TIME,"protection":Poise.RESIST_TIME,"protected_damage":hp-g.hp-4,"counter_damage":player_hp-n.player.hp})
	# Death must remove even a protected state and save canonically.
	n.combat.damage_threat(g,g.actor,g.hp,&"sword",n.player.position)
	expect(n.combat.goblin_poise.phase(g.id)==&"" and not n._snapshot.capture(n).extensions.has(&"goblin_poise"),"dead goblin retained pressure")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok,"death save invalid")
	n.free(); await process_frame

func road_handoff() -> void:
	# Use the real shared damage and guild adapter to exercise the ownership
	# boundary synchronously, not after the next combat tick.
	var n=game()
	n.stream.ensure_region(&"forest")
	await physics_frame; await physics_frame
	var g: Dictionary=n.combat.threats[3]
	if not is_instance_valid(g.actor):
		expect(false,"surface goblin absent"); n.free(); return
	n.player.position=g.actor.position+Vector2(0,30)
	n._update_context()
	var hp: int=g.hp
	expect(n.combat.damage_threat(g,g.actor,1,&"sword",n.player.position,false,true,3),"actual damage path")
	expect(n.combat.goblin_poise.phase(g.id)==Poise.STAGGER and g.actor.stagger_remaining>0.0,"finisher break through damage path")
	var adapter=preload("res://guild_combat_adapter.gd").new()
	adapter.configure(n.combat)
	expect(adapter.claim_threat(g.id,123),"road handoff failed")
	expect(n.combat.goblin_poise.phase(g.id)==&"" and g.actor.stagger_remaining==0.0,"player stagger followed road owner")
	adapter.sync_road_state(g.id,{"windup":0.20,"aim":Vector2.DOWN,"engaged":true})
	expect(not n._snapshot.capture(n).extensions.has(&"goblin_poise") and g.windup==0.20 and g.hp==hp-1,"handoff stale poise or changed damage")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"handoff invalidated save or economy")
	adapter.release_threat(g.id)
	expect(not n.combat.road_claims.has(g.id) and n.combat.goblin_poise.phase(g.id)==&"" and g.actor.stagger_remaining==0.0,"release resurrected stagger")
	n.free(); await process_frame

func training_repeat() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.player.position=Cave.OUTSIDE_PORTAL
	n._interact(); await step(n,2)
	var g: Dictionary=n.combat.threats[4]
	n.player.position=g.actor.position+Vector2(0,32)
	n._open_developer_panel()
	for option in [&"player_survive",&"enemy_survive",&"stamina",&"poise_debug"]:
		n.developer_panel._buttons[option].pressed.emit()
	n.developer_panel.close()
	n._refresh_poise_readout()
	expect(n.developer_panel._poise_card.visible,"F8 diagnostic actually visible")
	# Reproduce the owner's surviving 1-HP opponent with the true damage
	# path, then use ordinary sword input for every subsequent contact.
	n.combat.damage_threat(g,g.actor,100,&"bow",n.player.position)
	expect(g.hp==1 and g.actor.hp==1,"training floor")
	await step(n,1)
	var xp: int=n.progression.state.masteries[&"sword"].xp
	var sounds: int=n.combat.hit_audio.stagger_events
	n.combat.attack(Vector2.UP); await step(n,10)
	expect(n.combat.goblin_poise.phase(g.id)==Poise.BUILD,"first ordinary floor hit builds")
	n.combat.attack(Vector2.UP); await step(n,16)
	expect(n.combat.goblin_poise.phase(g.id)==Poise.STAGGER and g.hp==1 and n.combat.hit_audio.stagger_events==sounds+1,"second ordinary floor hit breaks exactly once")
	n._refresh_poise_readout()
	expect("اختلال التوازن" in n.developer_panel._poise_label.text and "1" in n.developer_panel._poise_label.text,"actual break readout")
	await step(n,18)
	expect(g.actor._stagger_cue.visible and g.windup==0.0,"floor break still visible after 300ms")
	for i in range(48):
		if n.combat.goblin_poise.phase(g.id)==Poise.RESIST and not n.combat.sword_combo.active(): break
		await step(n,1)
	n.combat.attack(Vector2.UP); await step(n,6)
	expect(g.hp==1 and g.windup>0.0 and n.combat.hit_audio.stagger_events==sounds+1 and not g.actor._stagger_cue.visible,"protected floor hit does not replay break")
	await step(n,75)
	expect(n.combat.goblin_poise.phase(g.id)==&"" and n.progression.state.masteries[&"sword"].xp==xp,"no repeated interruption or phantom XP")
	n._open_developer_panel()
	n._developer_action(&"reset")
	n.developer_panel.close()
	n._refresh_poise_readout()
	expect(not n.developer_panel._poise_card.visible and not n.combat.test_enemy_survive,"F8 reset diagnostic")
	expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"training floor snapshot and world")
	n.free(); await process_frame

func run() -> void:
	model()
	for rate in [1,2,4]: await encounter(rate)
	await road_handoff()
	await training_repeat()
	var proof: Dictionary={"checks":checks,"errors":errors,"observations":observations,"method":"two actual ordinary sword contacts, canceled tell, bounded immunity to interruption only, live retaliation, disk restore, world rates; human playtest pending","godot":Engine.get_version_info().string}
	print("CARLOS_GOBLIN_POISE ",JSON.stringify(proof))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			var folder:=arg.trim_prefix("--output=")
			DirAccess.make_dir_recursive_absolute(folder)
			var file:=FileAccess.open(folder.path_join("goblin-poise.json"),FileAccess.WRITE)
			if file!=null: file.store_string(JSON.stringify(proof,"\t"))
	quit(0 if errors.is_empty() else 1)
