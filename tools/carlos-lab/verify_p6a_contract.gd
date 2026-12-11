extends "res://verify_cave_guardian.gd"
const Contract=preload("res://attack_contract.gd")
const Combo=preload("res://sword_combo.gd")
const Pool=preload("res://combat_resources.gd")
const Horse=preload("res://mount.gd")
const SnapshotModel=preload("res://snapshot.gd")
const DT:=1.0/60.0
var output_dir: String=""
var visual:=false
var reports: Array[Dictionary]=[]

func model() -> void:
	expect(Contract.phase(0.0,0.0,0.0)==Contract.IDLE,"idle")
	expect(Contract.phase(0.25,0.0,0.0)==Contract.WINDUP,"windup")
	expect(Contract.phase(0.0,0.13,0.0)==Contract.EXECUTION,"moving execution")
	expect(Contract.phase(0.0,0.0,0.84)==Contract.RECOVERY,"recovery")
	expect(Contract.countdown(0.05,0.1)==0.0,"clamp countdown")
	expect(not Contract.crosses_contact(0.0,0.09,0.1),"no early contact")
	expect(Contract.crosses_contact(0.09,0.1,0.1),"exact boundary contact")
	expect(Contract.crosses_contact(0.09,0.2,0.1),"overshoot contact")
	expect(not Contract.crosses_contact(0.1,0.2,0.1),"no replay at boundary")
	expect(not Contract.crosses_contact(0.2,0.3,0.1),"no replay after boundary")
	for phase in [Contract.IDLE,Contract.WINDUP,Contract.EXECUTION,Contract.RECOVERY]:
		expect(Contract.permits_interruption(phase,Contract.RECOVERY)==(phase==Contract.RECOVERY),"recovery cancellation policy "+str(phase))
		expect(Contract.permits_interruption(phase,Contract.EXECUTION)==(phase==Contract.EXECUTION),"intercept policy "+str(phase))
	var combo:=Combo.new()
	var pool:=Pool.new()
	expect(combo.phase()==Contract.IDLE,"sword initial phase")
	expect(combo.request_normal(Vector2.RIGHT,0.32,pool)==&"started" and combo.phase()==Contract.WINDUP,"sword commitment")
	expect(not combo.can_roll_cancel() and pool.state.stamina==92.0,"no windup roll or double cost")
	var contact:=Combo.contact_time(1,0.32)
	var hit:=combo.advance(contact,pool)
	expect(hit.size()==1 and hit[0].type==Contract.IMPACT and hit[0].aim==Vector2.RIGHT,"sword exact contact")
	expect(combo.phase()==Contract.RECOVERY and not combo.can_roll_cancel(),"early recovery remains locked")
	var saved:=combo.capture()
	var restored:=Combo.new()
	expect(restored.restore(saved) and restored.phase()==Contract.RECOVERY,"phase derived after restore")
	expect(restored.advance(0.001,pool).is_empty(),"no repeated restored contact")
	restored.advance(0.20,pool)
	expect(restored.can_roll_cancel(),"late recovery cancel retained")
	expect(pool.state.stamina==92.0,"restored action never spends twice")
	restored.reset()
	expect(restored.phase()==Contract.IDLE and restored.advance(1.0,pool).is_empty(),"cancel cannot hit later")
	for rate in [1,2,4]:
		var c:=Combo.new()
		var p:=Pool.new()
		expect(c.request_focus(Vector2.UP,0.32,p)==&"started" and c.phase()==Contract.WINDUP,"focused windup")
		var events:=c.advance(1.0,p)
		expect(events.size()==1 and events[0].type==Contract.IMPACT and events[0].aim==Vector2.UP and c.phase()==Contract.IDLE,"focus one contact under large delta fixture "+str(rate))

func find_threat(n: Node,id: StringName) -> Dictionary:
	for t in n.combat.all_threats():
		if t.id==id: return t
	return {}

func press_f8(n: Node) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=KEY_F8
	key.pressed=true
	n._input(key)

func native_enemy(id: StringName,kind: StringName) -> void:
	var n:=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	expect(n.stream.ensure_region(&"forest"),"actual forest load")
	var t:=find_threat(n,id)
	if t.is_empty() or not is_instance_valid(t.actor):
		expect(false,"actual native threat missing "+str(id))
		n.free(); await process_frame
		return
	await physics_frame; await physics_frame
	var placed:=false
	for offset in [Vector2(-25,0),Vector2(25,0),Vector2(0,25),Vector2(0,-25)]:
		var target: Vector2=t.actor.position+offset
		if n.mount.clear_at(target,7.0) and not n.combat._blocked(t.actor.position,target):
			n.player.position=target
			placed=true
			break
	expect(placed,"native clear starting position "+str(id))
	if not placed:
		n.free(); await process_frame
		return
	n._update_context()
	await physics_frame; await physics_frame
	var initial_hp: int=n.player.hp
	var profile: Dictionary=Combat.SPECIES[kind]
	n.combat._tick_threat(t,t.actor,DT)
	expect(Combat.ordinary_attack_phase(t)==Contract.WINDUP and is_equal_approx(t.windup,profile.tell),"native preparation "+str(id))
	var aim: Vector2=t.aim
	var windup_ticks:=0
	var execution_ticks:=0
	var hits:=0
	var before_hp: int=n.player.hp
	for i in range(120):
		var prior_phase:=Combat.ordinary_attack_phase(t)
		if prior_phase==Contract.WINDUP: windup_ticks+=1
		if prior_phase==Contract.EXECUTION: execution_ticks+=1
		var landed: bool=n.combat._tick_threat(t,t.actor,DT)
		if landed: hits+=1
		expect(t.aim==aim,"locked native aim "+str(id))
		var phase:=Combat.ordinary_attack_phase(t)
		if phase in [Contract.WINDUP,Contract.EXECUTION]:
			expect(n.player.hp==initial_hp,"early native damage "+str(id))
		await physics_frame
		if phase==Contract.RECOVERY and t.windup<=0.0 and t.lunge<=0.0: break
	expect(hits==1 and n.player.hp==before_hp-int(profile.damage),"one actual native hit "+str(id))
	expect(windup_ticks>0 and (execution_ticks>0 if kind==&"wolf" else execution_ticks==0),"distinct moving vs instant execution "+str(id))
	expect(Combat.ordinary_attack_phase(t)==Contract.RECOVERY and is_equal_approx(t.cooldown,profile.cooldown),"native recovery "+str(id))
	var recovered_hp: int=n.player.hp
	for i in range(5):
		expect(not n.combat._tick_threat(t,t.actor,DT) and n.player.hp==recovered_hp,"no recovery contact replay "+str(id))
		await physics_frame
	expect(n.world_audit().valid,"native world conserved")
	reports.append({"case":str(id),"windup_ticks":windup_ticks,"execution_ticks":execution_ticks,"hits":hits,"damage":initial_hp-recovered_hp,"recovery":profile.cooldown,"aim":str(aim)})
	n.free(); await process_frame

func horse_grant() -> void:
	var n:=game()
	var original: Dictionary=n._snapshot.capture(n)
	var button: Button=n.developer_panel._horse_button
	expect(button.text=="الحصول على الحصان","Arabic F8 horse action")
	button.pressed.emit()
	expect(n._snapshot.capture(n)==original,"closed developer tools cannot grant")
	press_f8(n)
	expect(n.developer_panel.is_open() and button.is_visible_in_tree() and not button.disabled,"real F8 action available")
	var bounds:=Rect2(0,0,640,360)
	var rects: Array[Rect2]=[]
	for item in n.developer_panel._action_buttons:
		var rect: Rect2=item.get_global_rect()
		expect(bounds.encloses(rect),"developer button inside reference viewport")
		for prior in rects:
			expect(not prior.intersects(rect),"developer actions do not overlap")
		rects.append(rect)
	button.pressed.emit()
	var expected:=original.duplicate(true)
	expected.extensions[&"mount"].owner=&"player"
	var actual: Dictionary=n._snapshot.capture(n)
	expect(actual==expected,"only finite horse ownership changes")
	expect(n.mount.state.position==Horse.HOME and not n.player.mounted and n.mount.view.visible and n.mount.view.collision_layer==0,"same existing horse not teleported/mounted")
	expect(n.world_audit().valid and n.world_audit().horse.count==1 and n._snapshot.validate(actual).ok,"one horse valid save")
	button.pressed.emit()
	expect(n._snapshot.capture(n)==actual,"repeat button idempotent")
	expect(not n.mount.buy() and n._snapshot.capture(n)==actual,"ordinary purchase after grant rejected")
	if visual:
		for i in range(6): await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		var path:=output_dir.path_join("f8-horse.png")
		expect(not img.is_empty() and img.save_png(path)==OK,"rendered F8 evidence")
		reports.append({"case":"f8_render","width":img.get_width(),"height":img.get_height(),"sha256":FileAccess.get_sha256(path)})
	n=await roundtrip(n,"p6a-granted-horse")
	expect(n.mount.state.owner==&"player" and n._snapshot.capture(n)==actual,"granted horse exactly restored")
	press_f8(n)
	n.developer_panel._horse_button.pressed.emit()
	expect(n._snapshot.capture(n)==actual,"restored horse not duplicated")
	press_f8(n)
	n.player.position=Horse.HOME+Vector2(-28,0)
	await physics_frame; await physics_frame
	expect(n.mount.toggle() and n.player.mounted and n.mount.state.owner==&"player","granted horse uses ordinary mounting")
	n._update_context()
	n=await roundtrip(n,"p6a-granted-mounted")
	expect(n.player.mounted and n.mount.state.owner==&"player" and n.world_audit().horse.count==1,"mounted ownership survives actual disk restore")
	reports.append({"case":"horse","owner":n.mount.state.owner,"mounted":n.player.mounted,"count":n.world_audit().horse.count})
	n.free(); await process_frame

func audio_lifetime() -> void:
	for i in range(32):
		var detached:=Combat.new()
		expect(is_instance_valid(detached.hit_audio) and detached.hit_audio.get_parent()==detached,"detached combat owns audio")
		detached.hit_audio.trigger(&"normal")
		expect(detached.hit_audio.events==0,"pre-ready audio retains silent trigger behavior")
		var detached_reference: WeakRef=weakref(detached.hit_audio)
		detached.free()
		expect(detached_reference.get_ref()==null,"detached combat frees audio")
	for i in range(16):
		var pose_actor:=preload("res://monster_actor.gd").new()
		pose_actor.kind=&"archer"
		expect(pose_actor._hurtbox==null,"detached pose does not allocate physics area")
		pose_actor.disable_collisions()
		pose_actor.free()
	for i in range(12):
		var snapshot:=SnapshotModel.new()
		expect(snapshot!=null,"detached snapshot roster constructed")
	var n:=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	expect(n.stream.ensure_region(&"forest"),"live collision scene")
	var wolf:=find_threat(n,&"forest_south_wolf")
	expect(not wolf.is_empty() and is_instance_valid(wolf.actor) and is_instance_valid(wolf.actor._hurtbox),"live scene builds hurtbox")
	var hurtbox_reference: WeakRef=weakref(wolf.actor._hurtbox)
	expect(wolf.actor._hurtbox.get_parent()==wolf.actor and wolf.actor._hurtbox.collision_layer==8 and wolf.actor._hurtbox.get_child_count()==1,"existing hit geometry is scene-owned")
	var audio: Node=n.combat.hit_audio
	expect(is_instance_valid(audio) and audio.get_parent()==n.combat,"live audio owned by combat")
	var prior: int=audio.events
	audio.trigger(&"normal")
	expect(audio.events==prior+1,"live hit audio event retained")
	var reference: WeakRef=weakref(audio)
	n.free(); await process_frame
	expect(reference.get_ref()==null,"actual scene frees audio")
	expect(hurtbox_reference.get_ref()==null,"actual scene frees hurtbox")
	reports.append({"case":"audio_lifetime","detached_combat":32,"snapshot_constructions":12,"detached_pose_actors":16,"owned_and_freed":true})

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
		elif arg=="--visual": visual=true
	if output_dir.is_empty() or (visual and DisplayServer.get_name()=="headless"):
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	if visual:
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(960,540)
		await horse_grant()
	else:
		model()
		await native_enemy(&"forest_south_wolf",&"wolf")
		await native_enemy(&"slime_spring",&"slime")
		await horse_grant()
		await audio_lifetime()
	var proof: Dictionary={"checks":checks,"errors":errors,"visual":visual,"reports":reports,"method":"shared model boundaries; native ordinary creature attacks in actual forest scene with controlled starting placement; real F8 and disk restore; audio lifetime"}
	var f:=FileAccess.open(output_dir.path_join("p6a.json"),FileAccess.WRITE)
	if f==null: errors.append("write evidence")
	else:
		f.store_string(JSON.stringify(proof,"\t"))
		f.close()
	print("CARLOS_P6A_CONTRACT ",JSON.stringify(proof))
	quit(0 if errors.is_empty() else 1)
