extends "res://verify_cave_guardian.gd"
const Hit=preload("res://hit_feedback.gd")
const Audio=preload("res://combat_audio.gd")

func model() -> void:
	var f:=Hit.new()
	expect(not f.active() and f.offset()==Vector2.ZERO,"initial response")
	for kind in [Hit.NORMAL,Hit.HEAVY,Hit.ARMOR]:
		f.begin(Vector2.RIGHT,kind)
		var peak:=f.offset()
		expect(peak.x>0.0 and is_zero_approx(peak.y),"response direction "+str(kind))
		expect(f.sparks().size()==Hit.PROFILES[kind].particles,"particle budget "+str(kind))
		var initial:=f.color(Color.BLACK)
		f.advance(float(Hit.PROFILES[kind].duration)*0.5)
		expect(f.offset().length()<peak.length() and f.color(Color.BLACK).r<initial.r,"decay "+str(kind))
		f.advance(1.0)
		expect(not f.active() and f.offset()==Vector2.ZERO and f.sparks().is_empty(),"expiry "+str(kind))
		f.begin(Vector2.RIGHT,kind)
		f.advance(0.12)
		var readable:=f.sparks()
		expect(f.active() and f.color(Color.BLACK).r>0.20 and readable.size()==Hit.PROFILES[kind].particles,"readability at 120ms "+str(kind))
		for spark in readable:
			expect(spark.position.is_finite() and spark.position.length()<=32.0 and spark.size>=2 and spark.size<=3 and spark.color.a>0.45,"bounded visible spark "+str(kind))
		f.advance(float(Hit.PROFILES[kind].recoil_duration))
		expect(f.offset().is_zero_approx(),"longer effect extended recoil "+str(kind))
	expect(Hit.PROFILES[Hit.NORMAL].duration<Hit.PROFILES[Hit.HEAVY].duration and Hit.PROFILES[Hit.ARMOR].spark.b>Hit.PROFILES[Hit.ARMOR].spark.r and Hit.PROFILES[Hit.NORMAL].spark.r>Hit.PROFILES[Hit.NORMAL].spark.b,"impact type contrast")
	f.begin(Vector2.RIGHT,Hit.HEAVY)
	var large:=f.offset().length()
	f.begin(Vector2.RIGHT,Hit.HEAVY,0.35)
	expect(f.offset().length()<large and f.offset().length()>0.0,"heavy enemy response")
	f.begin(Vector2.INF,Hit.NORMAL)
	expect(f.offset()==Vector2.ZERO and f.sparks().is_empty(),"unknown direction")
	var normal:=Audio.make_sample(Hit.NORMAL)
	var heavy:=Audio.make_sample(Hit.HEAVY)
	var armor:=Audio.make_sample(Hit.ARMOR)
	for sample in [normal,heavy,armor]:
		expect(sample.data.size()>0 and sample.data.size()%2==0 and sample.mix_rate==Audio.RATE and not sample.stereo,"PCM structure")
	expect(normal.data!=heavy.data and normal.data!=armor.data and armor.data!=heavy.data,"distinct sounds")
	expect(normal.data==Audio.make_sample(Hit.NORMAL).data,"deterministic audio")

func live_damage() -> void:
	var n=game()
	n.stream.ensure_region(&"forest")
	await physics_frame; await physics_frame
	var wolf: Dictionary=n.combat.threats[0]
	n.player.position=wolf.actor.position-Vector2(30,0)
	n._update_context()
	for t in n.combat.all_threats(): n.combat.road_claims[t.id]=1
	await physics_frame
	var location: Vector2=wolf.actor.position
	var balance: int=n.trade.player[&"copper"]
	var sounds: int=n.combat.hit_audio.events
	n.combat.attack(Vector2.RIGHT)
	n.combat.tick(0.05)
	expect(wolf.hp==6 and not wolf.actor.hit_feedback.active() and n.combat.hit_audio.events==sounds,"miss/windup gave feedback")
	n.combat.tick(0.04)
	expect(wolf.hp==4 and wolf.actor.hit_feedback.kind==Hit.NORMAL and wolf.actor.hit_feedback.offset().x>0.0,"normal confirmed feedback")
	expect(wolf.actor.position==location and n.combat.hit_audio.last_kind==Hit.NORMAL and n.combat.hit_audio.events==sounds+1,"visual moved collision or wrong cue")
	var overlay: Node2D=wolf.actor._hit_spark_view
	expect(is_instance_valid(overlay) and overlay.visible and overlay.material.light_mode==CanvasItemMaterial.LIGHT_MODE_UNSHADED,"local contrast layer absent")
	var saved: Dictionary=n._snapshot.capture(n)
	expect(n._snapshot.validate(saved).ok and n.world_audit().valid and n.trade.player[&"copper"]==balance,"visual invalidated save or ledger")
	n.combat.tick(0.24)
	expect(not wolf.actor.hit_feedback.active() and wolf.actor.position==location and not overlay.visible,"stationary actor reaction failed to expire or left sparks")
	n.combat.attack(Vector2.LEFT)
	n.combat.tick(0.33)
	expect(wolf.hp==4 and n.combat.hit_audio.events==sounds+1 and not wolf.actor.hit_feedback.active(),"rear miss produced hit")
	expect(n.combat.begin_special(Vector2.RIGHT),"focused start")
	n.combat.tick(0.36)
	expect(wolf.hp==0 and wolf.actor.hit_feedback.kind==Hit.HEAVY and n.combat.hit_audio.last_kind==Hit.HEAVY,"focused heavy cue")
	expect(wolf.actor._hit_spark_view==overlay and overlay.visible,"repeat hit allocated another canvas or omitted fatal cue")
	expect(wolf.actor.position==location and wolf.actor.collision_layer==0,"fatal hit custody or collision")
	var count: int=n.combat.hit_audio.events
	expect(not n.combat.damage_threat(wolf,wolf.actor,4,&"sword",n.player.position) and n.combat.hit_audio.events==count,"corpse emitted repeat cue")
	var hp: int=n.player.hp
	var position: Vector2=n.player.position
	n.combat.receive_player_hit(2,Vector2.LEFT)
	expect(n.player.hp==hp-2 and n.player.hit_feedback.kind==Hit.HEAVY and n.player.hit_feedback.offset().x>0.0,"incoming directional cue")
	expect(n.player.position==position and n.player.render_combat_pose().body!=n.player.combat_pose().body,"visual recoil moved player or missing")
	n.combat.tick(0.31)
	expect(not n.player.hit_feedback.active() and n.player.position==position,"player recoil expiry")
	n.free(); await process_frame

func armor_and_guard() -> void:
	var n=game()
	n.stream.ensure_region(&"hollow")
	n.combat.lifecycle.advance(n.clock.hours,n.player.position)
	var armor: Dictionary=n.combat.extra_threats[1]
	armor.actor.facing=Vector2.LEFT
	n.player.position=armor.actor.position-Vector2(30,0)
	n._update_context()
	var hp: int=armor.hp
	expect(n.combat.damage_threat(armor,armor.actor,3,&"sword",n.player.position),"armored actual damage")
	expect(armor.hp==hp-2 and armor.actor.hit_feedback.kind==Hit.ARMOR and armor.actor.hit_feedback.offset().length()<1.0 and n.combat.hit_audio.last_kind==Hit.ARMOR,"armored distinct cue")
	n.combat.tick(0.23)
	expect(not armor.actor.hit_feedback.active() and not armor.actor._hit_spark_view.visible,"armor expiry")
	armor.actor.clear_hit_feedback()
	expect(not armor.actor._hit_spark_view.visible,"reset left a visual cue")
	n.player.position=Vector2(1000,306)
	expect(n.combat.begin_guard(Vector2.RIGHT),"guard fixture")
	var before: int=n.player.hp
	expect(n.combat.receive_player_hit(1,Vector2.RIGHT)==0 and n.player.hp==before and not n.player.hit_feedback.active(),"fully blocked hit produced injury")
	expect(n.combat.hit_audio.last_kind==Hit.ARMOR,"guard metal cue")
	n.free(); await process_frame

func run() -> void:
	model()
	await live_damage()
	await armor_and_guard()
	print("CARLOS_HIT_FEEDBACK ",JSON.stringify({"checks":checks,"errors":errors,"scope":"real confirmed damage, direction, bounded particles, local audio samples, collision invariance; no human quality claim"}))
	quit(0 if errors.is_empty() else 1)
