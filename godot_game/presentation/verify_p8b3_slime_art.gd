extends "res://verify_cave_playthrough.gd"
## Same loaded forest simulation and actions, rendering flag off and on.
## Only the fixture's legal arrival position is chosen.
const Art = preload("res://presentation/p8b3_slime_art.gd")
const Frames = preload("res://presentation/p8b2_actor_art.gd")
const FRAMES := 108
const SAMPLE := &"slime_spring"
var output := ""
var visual := false

func _snapshot_row(n: Node, t: Dictionary) -> Dictionary:
	var actor: Node = t.actor
	return {"hp":n.player.hp, "player":n.player.position, "enemy":actor.position,
		"ehp":t.hp,"cooldown":t.cooldown,"windup":t.windup,"aim":t.aim,"swing":actor.swing,
		"warning":actor._warn_time,"warning_duration":actor._warn_duration,
		"step":t.step_clock,"radius":n.combat.SPECIES[t.kind].radius,
		"stamina":n.combat.resources.state.stamina,"xp":n.progression.state.total_xp,
		"hour":n.clock.hours,"cue":actor.slime_cue_pose()}

func capture(tag: String) -> void:
	if not visual: return
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if expect(not img.is_empty(),"non-empty actual viewport"):
		expect(img.save_png(output.path_join(tag+".png"))==OK,"saved "+tag)

func exercise(enabled: bool) -> Dictionary:
	metrics={"frames":0,"min_hp":8,"attacks":0}
	var n:=game()
	n.lifecycle.advance(n.clock.hours,n.player.position)
	var t:=get_threat(n,SAMPLE)
	if not expect(not t.is_empty() and n.stream.ensure_region(&"forest"),"loaded native spring slime"):
		n.free()
		return {}
	await physics_frame; await physics_frame
	if not expect(is_instance_valid(t.actor),"actual monster node"):
		n.free()
		return {}
	var actor: Node=t.actor
	var found:=false
	for direction in [Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
		var pos: Vector2=actor.position+direction*43.0
		if not n.mount.clear_at(pos,7.0) or n.combat._blocked(pos,actor.position): continue
		n.player.position=pos
		found=true
		break
	expect(found,"legal initial position on spring terrain")
	n._update_context(false)
	n._activate_player_camera()
	n.player.reset_physics_interpolation()
	var before:=_snapshot_row(n,t)
	actor.use_bridge_figure(enabled)
	expect(_snapshot_row(n,t)==before,"setting appearance does not affect the threat")
	expect(actor._bridge_figure==enabled and not actor.uses_ground_warning(),"scoped art and native body-only warning")
	var trace: Array[Dictionary]=[]
	var rows:= {}
	var snap: Dictionary={}
	var start_hp: int=n.player.hp
	var tags: Dictionary={}
	for i in FRAMES:
		await frame(n)
		trace.append(_snapshot_row(n,t))
		var cue: Dictionary=actor.slime_cue_pose()
		var row:=Art.row(cue,actor.moving,actor.stride,t.hp<=0)
		rows[row]=true
		if snap.is_empty() and cue.phase==&"prepare" and cue.amount>0.63:
			snap=n._snapshot.capture(n)
			expect(n._snapshot.validate(snap).ok,"valid real mid-warning snapshot")
		if enabled and visual:
			if is_instance_valid(n._p8_bridge_art):
				n._p8_bridge_art.update_art(n.player,n.clock.daylight(),DT)
			var tag:= "load" if row==7 else "contact" if row==8 else "settle" if row==11 else ""
			if not tag.is_empty() and not tags.has(tag):
				tags[tag]=true
				await capture("spring-slime-"+tag)
	expect(n.world_audit().valid,"native world conservation")
	expect(start_hp>n.player.hp and n.player.hp>0,"native warning led to damage")
	expect(rows.has(5) and rows.has(6) and rows.has(7),"all native preparation cels selected")
	expect(rows.has(8) and rows.has(9) and rows.has(10) and rows.has(11),"native contact and recovery cels selected")
	expect(not snap.is_empty(),"mid-warning snapshot taken")
	if enabled and visual: expect(tags.size()==3,"captured live charge/contact/settle")
	n.free()
	await process_frame
	return {"trace":trace,"snapshot":snap,"rows":rows.keys()}

func verify_atlas() -> void:
	var atlas: Image = Art.TEXTURE.get_image()
	expect(atlas.get_size()==Vector2i(448,624),"8 directions × 13 56×48 cels")
	for i in range(8):
		expect(Frames.bearing(Vector2.from_angle(PI/2.0-i*PI/4.0))==i,"heading parity for clip column %d"%i)
		var signatures: Dictionary={}
		for j in range(13):
			var slice:=atlas.get_region(Rect2i(i*56,j*48,56,48))
			var bbox:=slice.get_used_rect()
			expect(bbox.end.y==(45 if j==12 else 44) and bbox.position.x>0 and bbox.end.x<56,"ground contact/separation cel %d/%d"%[i,j])
			var fingerprint:=Marshalls.raw_to_base64(slice.get_data())
			expect(not signatures.has(fingerprint),"distinct native paint %d/%d"%[i,j])
			signatures[fingerprint]=true
	for i in range(4):
		expect(Art.row({},true,0.5+6.0*i,false)==i+1,"gait distance cel %d"%i)
	expect(Art.row({},false,13.0,false)==0 and Art.row({},true,15.0,true)==12,"idle and defeated selected without a new gameplay clock")

func run() -> void:
	label="P8B3 spring slime"
	for arg in OS.get_cmdline_user_args():
		if arg=="--visual": visual=true
		elif arg.begins_with("--output="): output=arg.trim_prefix("--output=")
	if visual and (DisplayServer.get_name()=="headless" or not output.is_absolute_path()):
		quit(2); return
	if visual: DirAccess.make_dir_recursive_absolute(output)
	verify_atlas()
	var base:=await exercise(false)
	var decorated:=await exercise(true)
	expect(not base.is_empty() and decorated==base,"trace/snapshot/rows identical over all %d ticks"%FRAMES)
	print("P8B3_SLIME_PROOF ",JSON.stringify({"checks":checks,"errors":errors,
		"ticks":base.get("trace",[]).size(),"rows":decorated.get("rows",[]),
		"rendered":visual}))
	quit(0 if errors.is_empty() else 1)
