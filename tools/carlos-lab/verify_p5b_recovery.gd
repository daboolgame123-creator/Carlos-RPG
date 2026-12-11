extends "res://lab_p5b_e2b_parent.gd"
## Corrected-product assertions. The historical E2B/P5A source remains
## unchanged. Same physical fixtures and native clocks, plus early sight
## return; no writes to hp, cooldown or engagement after fixture setup.
func corrected_recovery(kind: StringName,gap: float,cover: bool,quick_return: bool) -> void:
	label="recovery-"+str(kind)+("-reappear" if quick_return else ("-cover" if cover else "-open"))
	var x:=fixture_probe(kind,Vector2(gap,-9))
	var c: Node=x.combat
	var p: Node=x.player
	var t: Dictionary=x.enemy
	var a: Node=t.actor
	var base: Dictionary=Combat.SPECIES[kind]
	if cover: wall(x.scene,Vector2(gap*0.5,11),Vector2(4,12))
	await physics_frame; await physics_frame
	expect(not c._blocked(a.position,p.position),"initial clear sight")
	expect(local_clear(a,float(base.radius)) and local_clear(p,7.0),"legal starting feet")
	var trace: Array[Dictionary]=[]
	var impact_tick:=-1
	var occlusion: Dictionary={}
	var first_drop: Dictionary={}
	var damage_through_wall:=0
	var unsafe:=0
	var retained:=0
	var post_recovery_search:=0
	var expired:=0
	var sight_returned:=false
	var first_reacquire: Dictionary={}
	for i in range(155):
		if p.hp<=0: break
		var dir:=Vector2.DOWN if impact_tick>=0 and i<=impact_tick+12 else Vector2.ZERO
		if quick_return and not occlusion.is_empty():
			dir=Vector2.UP if not sight_returned else Vector2.ZERO
		p.drive(dir,180.0 if dir!=Vector2.ZERO else 0.0,DT)
		var blocked: bool=c._blocked(a.position,p.position)
		var memory: Dictionary=c.pursuit_memory.get(t.id,{}).duplicate(true)
		var prev_cd: float=t.cooldown
		var prev_engaged: bool=t.engaged
		var prev_hp: int=p.hp
		var prev_mode: float=t.step_clock
		var prev_aim: Vector2=t.aim
		var prev_windup: float=t.windup
		var prev_lunge: float=t.lunge
		var recovery: bool=impact_tick>=0 and prev_cd>DT and prev_windup==0.0 and prev_lunge==0.0 and not Combat.HeavyPursuit.active(t)
		var prior_pos: Vector2=a.position
		c.tick(DT)
		if impact_tick<0 and p.hp<prev_hp and t.cooldown>0.0: impact_tick=i
		if blocked and p.hp<prev_hp: damage_through_wall+=prev_hp-p.hp
		if not local_clear(a,float(base.radius)) or not local_clear(p,7.0): unsafe+=1
		if quick_return and not sight_returned and not occlusion.is_empty() and not blocked and recovery and prev_engaged and not memory.is_empty():
			var refreshed: Dictionary=c.pursuit_memory.get(t.id,{})
			expect(t.engaged and t.windup==0.0 and t.lunge==0.0 and p.hp==prev_hp,"visible reappearance cannot skip recovery "+label)
			expect(absf(t.cooldown-maxf(0.0,prev_cd-DT))<0.00001,"reappearance real cooldown "+label)
			expect(not refreshed.is_empty() and refreshed.get("point",Vector2.INF)==p.position and absf(float(refreshed.get("left",0.0))-float(Combat.PURSUIT_MEMORY_SECONDS[kind]))<0.00001,"refresh only on actual sight "+label)
			sight_returned=true
			first_reacquire={"tick":i,"cooldown_before":prev_cd,"cooldown_after":t.cooldown,"point":p.position}
		var hidden_eligible: bool=blocked and prev_engaged and impact_tick>=0 and prev_windup==0.0 and prev_lunge==0.0 and not Combat.HeavyPursuit.active(t) and not memory.is_empty()
		# Memory may outlive cooldown (goblin). Assert the original observation
		# and its expiry even when recovery has already finished.
		if hidden_eligible and prev_cd<=DT and float(memory.left)>DT+0.000001:
			var after: Dictionary=c.pursuit_memory.get(t.id,{})
			expect(t.engaged and not after.is_empty(),"resume search after cooldown without losing valid observation "+label)
			expect(after.get("point",Vector2.INF)==memory.point and absf(float(after.get("left",0.0))-float(memory.left)+DT)<0.00001,"post-recovery search does not refresh hidden observation "+label)
			expect(t.cooldown==0.0 and t.windup==0.0 and t.lunge==0.0 and p.hp==prev_hp,"post-recovery hidden search cannot start attack "+label)
			post_recovery_search+=1
		if hidden_eligible and float(memory.left)<=DT+0.000001:
			expect(not t.engaged and not c.pursuit_memory.has(t.id),"finite hidden observation expires "+label)
			expired+=1
		if blocked and recovery and prev_engaged and not memory.is_empty() and float(memory.left)>DT+0.000001:
			var after: Dictionary=c.pursuit_memory.get(t.id,{})
			expect(t.engaged and not after.is_empty(),"retain acquired enemy in hidden recovery "+label)
			expect(after.get("point",Vector2.INF)==memory.point and absf(float(after.get("left",0.0))-float(memory.left)+DT)<0.00001,"hidden recovery ages original observation "+label)
			expect(absf(t.cooldown-maxf(0.0,prev_cd-DT))<0.00001 and t.step_clock==prev_mode and t.aim==prev_aim,"retain committed mode/aim/cooldown "+label)
			expect(t.windup==0.0 and t.lunge==0.0 and p.hp==prev_hp,"no new hidden attack or damage "+label)
			# These fixtures hide during a genuine initial rest, before any
			# goblin defensive choice. No hidden target steering.
			if not Combat.GoblinTactics.is_melee_kind(kind) or not Combat.GoblinTactics.maneuver_active(prev_mode,t.cooldown) and Combat.GoblinTactics.evade_progress(t)<0.0:
				expect(a.position.distance_to(prior_pos)<0.001,"ordinary hidden recovery holds feet "+label)
			retained+=1
			if occlusion.is_empty():
				occlusion={"tick":i,"cooldown_before":prev_cd,"cooldown_after":t.cooldown,"mode_before":prev_mode,"mode_after":t.step_clock,"point":memory.point,"left":memory.left,"engaged_after":t.engaged,"before":prior_pos,"after":a.position}
			if not t.engaged and first_drop.is_empty():
				first_drop={"tick":i,"cooldown_before":prev_cd,"cooldown_after":t.cooldown,"mode_before":prev_mode,"mode_after":t.step_clock}
		trace.append({"tick":i,"player":p.position,"enemy":a.position,"blocked":blocked,"engaged":t.engaged,"cooldown":t.cooldown,"mode":t.step_clock,"windup":t.windup,"lunge":t.lunge,"hp":p.hp})
		await physics_frame
	expect(impact_tick>=0,"actual native attack connected before recovery test")
	expect(unsafe==0 and a.hp==int(base.hp),"physical feet and no player attacks")
	expect(damage_through_wall==0,"no damage through real wall "+label)
	if cover:
		expect(not occlusion.is_empty() and retained>0 and first_drop.is_empty(),"actual valid recovery memory retained "+label)
		if quick_return: expect(sight_returned and not first_reacquire.is_empty(),"sight restored while recovery still committed "+label)
		else:
			expect(expired>0,"long hidden observation expires without refresh before or after recovery "+label)
			if float(occlusion.get("left",0.0))>float(occlusion.get("cooldown_before",0.0))+DT:
				expect(post_recovery_search>0,"remaining memory permits real search once cooldown ends "+label)
	else: expect(occlusion.is_empty() and retained==0 and expired==0,"unobstructed paired control")
	var row: Dictionary={"kind":kind,"cover":cover,"impact_tick":impact_tick,"first_occlusion":occlusion,"first_drop":first_drop,"damage_on_blocked_tick":damage_through_wall,"unsafe_ticks":unsafe,"frames":trace.size(),"final_hp":p.hp}
	row.merge({"quick_return":quick_return,"retained_ticks":retained,"post_recovery_search_ticks":post_recovery_search,"expired_ticks":expired,"first_reacquire":first_reacquire})
	recovery_rows.append(row)
	write_trace(label,{"case":row,"trace":trace})
	print("CARLOS_P5B_RECOVERY_CASE ",JSON.stringify(row))
	x.scene.free()
	await process_frame

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	for spec in [{"kind":&"slime","gap":28.0},{"kind":&"goblin","gap":36.0},{"kind":&"armored","gap":29.0}]:
		await corrected_recovery(spec.kind,spec.gap,false,false)
		await corrected_recovery(spec.kind,spec.gap,true,false)
		await corrected_recovery(spec.kind,spec.gap,true,true)
	expect(recovery_rows.size()==9,"three species, three recovery policies")
	var proof: Dictionary={"checks":checks,"errors":errors,"cases":recovery_rows,"method":"real initial contact, real physical occlusion and input; bounded memory, exact recovery clock and early reacquisition"}
	write_trace("p5b-recovery",proof)
	print("CARLOS_P5B_RECOVERY_GATE ",JSON.stringify({"checks":checks,"errors":errors,"cases":recovery_rows.size()}))
	quit(0 if errors.is_empty() else 1)
