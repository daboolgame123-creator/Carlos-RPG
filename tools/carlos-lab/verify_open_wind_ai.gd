extends "res://verify_cave_guardian.gd"
## Diagnostic fixtures, not new monsters in the playable roster.
## Exercise the existing AI with real terrain and real actors. No canonical
## save, XP, lifecycle generation, or loot mutation from a synthetic ID.
const DT:=1.0/60.0
var observations: Array[Dictionary]=[]

func settle(n: Node) -> bool:
	for i in range(300):
		n.stream.update_position(n.player.position)
		var ready:=true
		for id in n.stream._wanted:
			if not n.stream.loaded.has(id): ready=false
		if ready:
			await physics_frame
			await physics_frame
			return n.stream.loaded.has(&"wind") and n.stream.loaded.has(&"willow")
		OS.delay_msec(2)
		await physics_frame
	return false

func probe(kind: StringName, cross: bool, opened: bool) -> void:
	var n:=game()
	# At y=-330 the west-side control ray intersects a tree collider
	# (wind Rect14 at x=1435, local y=241.5). At local y=186
	# neither side has an authored obstacle over the chosen approach.
	# Both old-wall and same-side line-of-sight checks remain mandatory.
	var home:=Vector2(1510,-390)
	var target:=Vector2(1596,-390) if cross else Vector2(1424,-390)
	n.player.position=target
	n.player.reset_physics_interpolation()
	var tag: String=str(kind)+"/"+str(cross)+"/"+str(opened)
	expect(await settle(n),tag+" both terrain scenes mounted")
	var t: Dictionary=n.combat._threat(StringName("lab_"+str(kind)),&"wind",kind,home)
	n.combat._spawn(t)
	await physics_frame
	await physics_frame
	var clear: bool=not n.combat._blocked(home,target)
	expect(clear== (not cross or opened),tag+" authentic terrain line of sight")
	var eligible: bool=n.combat._response_target(t,t.actor,target)
	var ever_engaged:=false
	var crossed:=false
	var nearest:=home.distance_to(target)
	var initial_hp:int=n.player.hp
	# Tick only this existing species' native AI. The fixture is not part
	# of all_threats(), so it cannot create a canonical life or reward.
	for i in range(90):
		n.combat._tick_threat(t,t.actor,DT)
		ever_engaged=ever_engaged or t.engaged
		crossed=crossed or t.actor.position.x>=1536.0
		nearest=minf(nearest,t.actor.position.distance_to(target))
		if n.player.hp<initial_hp: break
		await physics_frame
	expect(t.region==&"wind" and t.home==home and t.hp==Combat.SPECIES[kind].hp,tag+" immutable home identity")
	if not cross:
		expect(eligible and ever_engaged and nearest<home.distance_to(target),tag+" same-side positive AI control")
	if cross and not opened:
		expect(not crossed,tag+" real original wall blocks crossing")
	observations.append({"case":tag,"species":str(kind),"cross_target":cross,"open_geometry":opened,"clear_line":clear,"eligible":eligible,"engaged":ever_engaged,"crossed":crossed,"nearest":nearest,"end":[t.actor.position.x,t.actor.position.y],"hp_lost":initial_hp-n.player.hp})
	# Future fix must also prove return, not just engagement.
	if cross and opened and crossed:
		n.player.position=Vector2(2000,-390)
		for i in range(300):
			n.combat._tick_threat(t,t.actor,DT)
			if t.actor.position.distance_to(home)<3.0: break
			await physics_frame
		observations[-1]["returned_home"]=t.actor.position.distance_to(home)<3.0
		observations[-1]["return_distance"]=t.actor.position.distance_to(home)
	n.free()
	await process_frame

func run() -> void:
	var opened:bool="--open-seam" in OS.get_cmdline_user_args()
	var require_pursuit:bool="--require-open-pursuit" in OS.get_cmdline_user_args()
	for kind: StringName in [&"wolf",&"goblin",&"bear"]:
		await probe(kind,false,opened)
		await probe(kind,true,opened)
	expect(observations.size()==6,"all native AI probes")
	var gaps: Array[String]=[]
	if opened:
		for item in observations:
			if item.cross_target and not (item.engaged and item.crossed and item.get("returned_home",false)):
				gaps.append(item.species)
	if require_pursuit: expect(opened and gaps.is_empty(),"open pursuit and return contract")
	print("CARLOS_OPEN_SEAM_AI ",JSON.stringify({"checks":checks,"errors":errors,"observations":observations,"open_pursuit_gaps":gaps,"pursuit_contract_enforced":require_pursuit,"method":"diagnostic synthetic actors, no product roster or save modifications"}))
	quit(0 if errors.is_empty() else 1)
