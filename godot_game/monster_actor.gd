extends "res://actor.gd"

const OUTLINE := Color("#30272e")
const AMBER := Color("#f6c36c")
const DANGER := Color("#d76d50")
const DAMAGE_LAYER := 8
const BodyInk = preload("res://presentation/actor_ink.gd")
const P8B3Slime = preload("res://presentation/p8b3_slime_art.gd")
const GoblinTactics = preload("res://goblin_tactics.gd")
const ArcherTactics = preload("res://archer_tactics.gd")
const GuardianTactics = preload("res://guardian_tactics.gd")
const HeavyPursuit=preload("res://heavy_pursuit.gd")

var kind: StringName = &"wolf"
# Derived from region/species on spawn, not saved presentation state.
var physical_archer:=false
var body_radius := 8.0
var warning_range := 26.0
var warning_cone := 0.45
var loot_visible := false
const GroundLootView = preload("res://ground_loot_view.gd")
var ground_loot: GroundLootView
var guarding := false
var pursuit_phase: StringName=&""
var pursuit_progress:=0.0

func show_pursuit(threat: Dictionary) -> void:
	var sample:=HeavyPursuit.pose(threat)
	if pursuit_phase==sample.phase and is_equal_approx(pursuit_progress,sample.progress): return
	pursuit_phase=sample.phase
	pursuit_progress=sample.progress
	queue_redraw()
var evade_progress:=-1.0
var stagger_remaining:=0.0
var hammer_stun_remaining:=0.0
var _hammer_stun_cue: Node2D

func show_hammer_stun(remaining: float) -> void:
	if hammer_stun_remaining==remaining: return
	hammer_stun_remaining=remaining
	if remaining>0.0 and not is_instance_valid(_hammer_stun_cue):
		_hammer_stun_cue=Node2D.new()
		var ink:=CanvasItemMaterial.new()
		ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_hammer_stun_cue.material=ink
		_hammer_stun_cue.z_index=2
		add_child(_hammer_stun_cue)
		_hammer_stun_cue.draw.connect(_draw_hammer_stun_cue)
	if is_instance_valid(_hammer_stun_cue):
		_hammer_stun_cue.visible=remaining>0.0 and hp>0
		_hammer_stun_cue.queue_redraw()
	queue_redraw()

func _draw_hammer_stun_cue() -> void:
	# Gold diamonds above the body (not the compressed poise pose).
	for i in range(3):
		var p:=Vector2(-9.0+9.0*i,-36.0-2.0*sin(hammer_stun_remaining*8.0+float(i)))
		_hammer_stun_cue.draw_circle(p,3.2,Color("#392a20"))
		_hammer_stun_cue.draw_colored_polygon(PackedVector2Array([p+Vector2(0,-3),p+Vector2(2,0),p+Vector2(0,3),p+Vector2(-2,0)]),Color("#ffdf78"))

var spear_bleed_remaining:=0.0
var _spear_bleed_cue: Node2D

func show_spear_bleed(remaining: float) -> void:
	if spear_bleed_remaining==remaining: return
	spear_bleed_remaining=remaining
	if remaining>0.0 and not is_instance_valid(_spear_bleed_cue):
		_spear_bleed_cue=Node2D.new()
		var ink:=CanvasItemMaterial.new()
		ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_spear_bleed_cue.material=ink
		_spear_bleed_cue.z_index=2
		add_child(_spear_bleed_cue)
		_spear_bleed_cue.draw.connect(_draw_spear_bleed_cue)
	if is_instance_valid(_spear_bleed_cue):
		_spear_bleed_cue.visible=remaining>0.0 and hp>0
		_spear_bleed_cue.queue_redraw()

func _draw_spear_bleed_cue() -> void:
	# Small symbolic drop at the side, independent of cave lighting.
	var point:=Vector2(16,-30)
	_spear_bleed_cue.draw_circle(point,4.0,Color("#39262d"))
	_spear_bleed_cue.draw_colored_polygon(PackedVector2Array([point+Vector2(0,-4),point+Vector2(3,1),point+Vector2(1,3),point+Vector2(-1,3),point+Vector2(-3,1)]),Color("#ec7776"))

var _stagger_cue: Node2D

func show_stagger(remaining: float) -> void:
	if stagger_remaining==remaining: return
	stagger_remaining=remaining
	queue_redraw()
	if is_instance_valid(_stagger_cue):
		_stagger_cue.visible=remaining>0.0 and hp>0
		_stagger_cue.queue_redraw()
var guardian_mode:=0.0
var guardian_charge_progress:=-1.0
var guardian_recovery:=0.0
var guardian_cue_points:=PackedVector2Array()
var guardian_cue_travel:=0.0
var guardian_cue_refresh:=0.0

func guardian_cue_active() -> bool:
	return kind==&"guardian" and hp>0 and _warn_time>0.0 and not guardian_cue_points.is_empty()

func show_guardian_cue(points: PackedVector2Array,travel: float) -> void:
	guardian_cue_points=points
	guardian_cue_travel=travel
	queue_redraw()
	if is_instance_valid(_warning_overlay): _warning_overlay.queue_redraw()

func show_guardian(mode: float,charge_progress: float,recovery: float) -> void:
	if guardian_mode==mode and guardian_charge_progress==charge_progress and guardian_recovery==recovery: return
	guardian_mode=mode
	guardian_charge_progress=charge_progress
	guardian_recovery=recovery
	queue_redraw()

func show_evade(progress: float) -> void:
	if evade_progress==progress: return
	evade_progress=progress
	queue_redraw()

func show_guard(value: bool) -> void:
	if guarding != value:
		guarding = value
		queue_redraw()
var _warn_time := 0.0
var _warn_duration := 1.0
var _warn_aim := Vector2.RIGHT
# Detached pose fixtures do not need a physics area. Allocate only when
# the feet and the scene-owned collision hierarchy can be initialized.
var _hurtbox: Area2D
var _warning_overlay: Node2D

func enable_warning_contrast() -> void:
	if is_instance_valid(_warning_overlay): return
	_warning_overlay = Node2D.new()
	_warning_overlay.show_behind_parent = true
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_warning_overlay.material = ink
	add_child(_warning_overlay)
	_warning_overlay.draw.connect(func() -> void:
		if uses_ground_warning() and hp > 0 and (_warn_time > 0.0 or swing > 0.0): _draw_warning(_warning_overlay)
		elif guardian_cue_active(): _draw_guardian_cue(_warning_overlay)
		elif physical_archer and hp>0 and archer_pose().red:
			# A small unshaded accent on the bow itself, not a ground tell
			# or another expensive dynamic cave light.
			var pose:=archer_pose()
			_warning_overlay.draw_polyline(PackedVector2Array([pose.tip_a,pose.bow,pose.tip_b]),Color(1.0,0.17,0.12,0.32),8.0))

func uses_ground_warning() -> bool:
	return kind not in [&"wolf",&"archer",&"slime",&"bear",&"armored"] and not GoblinTactics.is_melee_kind(kind) and kind!=&"guardian" and not physical_archer and pursuit_phase==&""


func _ready() -> void:
	role = ROLE_WOLF
	super._ready()
	if GoblinTactics.is_melee_kind(kind):
		# Two brief high-contrast impact marks, independent of cave lighting
		# and outside the HP strip. No added lights, hitbox or physics motion.
		_stagger_cue=Node2D.new()
		var ink:=CanvasItemMaterial.new()
		ink.light_mode=CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_stagger_cue.material=ink
		_stagger_cue.z_index=2
		add_child(_stagger_cue)
		_stagger_cue.draw.connect(_draw_stagger_cue)
		_stagger_cue.visible=stagger_remaining>0.0 and hp>0
	var feet := get_child(0) as CollisionShape2D
	var circle := feet.shape as CircleShape2D
	circle.radius = body_radius
	_hurtbox = Area2D.new()
	_hurtbox.monitoring = false
	_hurtbox.collision_layer = DAMAGE_LAYER if hp > 0 else 0
	_hurtbox.collision_mask = 0
	var hurtbox_shape := CollisionShape2D.new()
	var hit_region := RectangleShape2D.new()
	hit_region.size = Vector2(22, 24) if kind != &"bear" else Vector2(32, 29)
	if kind == &"guardian": hit_region.size = Vector2(30, 36)
	hurtbox_shape.position = Vector2(0, -17 if kind == &"guardian" else -12)
	hurtbox_shape.shape = hit_region
	_hurtbox.add_child(hurtbox_shape)
	add_child(_hurtbox)


func disable_collisions() -> void:
	collision_layer = 0
	if is_instance_valid(_hurtbox): _hurtbox.collision_layer = 0


func show_warning(remaining: float, duration: float, aim: Vector2) -> void:
	# Zero is a semantic transition, not an approximate visual update.
	# A microscopic positive last tick must not suppress the clear.
	if (_warn_time>0.0)==(remaining>0.0) and is_equal_approx(_warn_time, remaining) and _warn_aim == aim and _warn_duration == duration:
		return
	_warn_time = remaining
	if kind==&"guardian" and remaining<=0.0:
		guardian_cue_points.clear()
		guardian_cue_refresh=0.0
		guardian_cue_travel=0.0
	_warn_duration = duration
	_warn_aim = aim
	queue_redraw()
	if is_instance_valid(_warning_overlay): _warning_overlay.queue_redraw()


func show_loot(visible_pickup: bool) -> void:
	loot_visible = visible_pickup
	if is_instance_valid(ground_loot): ground_loot.visible = visible_pickup

func place_loot(items: Array[StringName], point: Vector2) -> void:
	if not is_instance_valid(ground_loot):
		ground_loot = GroundLootView.new()
		add_child(ground_loot)
	ground_loot.global_position = point
	ground_loot.reset_physics_interpolation()
	ground_loot.configure(items)
	show_loot(not items.is_empty())


func _draw() -> void:
	if authored_figure:
		return
	if is_instance_valid(_warning_overlay): _warning_overlay.queue_redraw()
	if hp == 0:
		_draw_corpse()
		draw_set_transform(Vector2.ZERO)
		return
	if uses_ground_warning() and (_warn_time > 0.0 or swing > 0.0) and not is_instance_valid(_warning_overlay):
		_draw_warning()
	if guardian_cue_active() and not is_instance_valid(_warning_overlay): _draw_guardian_cue(self)
	if kind == &"wolf":
		_draw_wolf()
		draw_set_transform(Vector2.ZERO)
		return
	_pix(-13, -3, 26, 6, Color("#13192389"))
	match kind:
		&"slime":
			_draw_slime()
		&"goblin", &"goblin_veteran", &"archer", &"armored":
			_draw_goblin()
		&"bear":
			_draw_bear()
		&"guardian":
			_draw_guardian()
	draw_set_transform(Vector2.ZERO)
	_draw_health()
	draw_set_transform(Vector2.ZERO)


func _draw_warning(canvas: Node2D = null) -> void:
	var painter := self if canvas == null else canvas
	var angle := _warn_aim.angle()
	var half := acos(warning_cone)
	var progress := clampf(1.0 - _warn_time / _warn_duration, 0.0, 1.0)
	var glow := AMBER.lerp(DANGER, progress)
	var color := Color(glow, 0.63 if swing <= 0.0 else 0.95)
	if kind == &"guardian" and warning_cone == -1.0:
		# A full double ring is distinct from the directed sweep wedge.
		painter.draw_arc(Vector2.ZERO,warning_range,0.0,TAU,48,Color("#172124"),5)
		painter.draw_arc(Vector2.ZERO,warning_range,0.0,TAU,48,color,2)
		painter.draw_arc(Vector2.ZERO,warning_range*lerpf(0.35,0.88,progress),0.0,TAU,36,color,2)
		return
	if canvas != null:
		painter.draw_arc(Vector2.ZERO,warning_range,angle-half,angle+half,24,Color("#172124"),4)
		painter.draw_line(Vector2.ZERO,Vector2.from_angle(angle-half)*warning_range,Color("#172124"),3)
		painter.draw_line(Vector2.ZERO,Vector2.from_angle(angle+half)*warning_range,Color("#172124"),3)
		painter.draw_dashed_line(Vector2.ZERO,_warn_aim*warning_range,Color("#172124"),4,5)
	painter.draw_arc(Vector2.ZERO, warning_range, angle - half, angle + half, 24, color, 2.0)
	if kind != &"slime":
		var edge := Vector2.from_angle(angle - half) * warning_range
		var other := Vector2.from_angle(angle + half) * warning_range
		painter.draw_line(Vector2.ZERO, edge, Color(glow, 0.42), 1.0)
		painter.draw_line(Vector2.ZERO, other, Color(glow, 0.42), 1.0)
	if GoblinTactics.is_melee_kind(kind) or (kind == &"guardian" and warning_cone >= 0.94):
		painter.draw_dashed_line(Vector2.ZERO, _warn_aim * warning_range, color, 2.0, 5.0)
	elif kind == &"slime":
		var inner := warning_range * lerpf(0.45, 0.88, progress)
		painter.draw_arc(Vector2.ZERO, inner, 0.0, TAU, 20, Color(glow, 0.8), 1.0)


# Body-only telegraph. Derive from the already saved native warning and
# strike clocks, never a second gameplay clock or synthetic attack state.
func wolf_cue_pose() -> Dictionary:
	var heading: Vector2=facing
	var phase: StringName=&"idle"
	var amount:=0.0
	if hp>0 and _warn_time>0.0:
		phase=&"prepare"
		heading=_warn_aim
		amount=lerpf(0.5,1.0,clampf(1.0-_warn_time/maxf(_warn_duration,0.001),0.0,1.0))
	elif hp>0 and swing>0.0:
		phase=&"strike"
		heading=attack_facing
		amount=clampf(swing/0.24,0.0,1.0)
	if heading.is_zero_approx(): heading=Vector2.RIGHT
	var side:= -1.0 if heading.x<0.0 else 1.0
	var origin:=Vector2.ZERO
	var scale_value:=Vector2(side,1.0)
	var head_drop:=0.0
	if phase==&"prepare":
		origin=Vector2(-heading.x*3.0*amount,2.0*amount)
		scale_value=Vector2(side*(1.0-0.12*amount),1.0-0.20*amount)
		head_drop=3.0*amount
	elif phase==&"strike":
		origin=Vector2(heading.x*4.0*amount,-2.0*amount)
		scale_value=Vector2(side*(1.0+0.12*amount),1.0-0.04*amount)
		head_drop=-amount
	return {"phase":phase,"aim":heading,"amount":amount,"origin":origin,"scale":scale_value,"head_drop":head_drop}

func _draw_wolf() -> void:
	var cue:=wolf_cue_pose()
	if _bridge_figure:
		P8B2Art.draw_wolf(self,cue)
		_draw_health()
		return
	_draw_classic_wolf(cue)
	_draw_health()

func uses_classic_creature_art() -> bool:
	return kind in [&"wolf", &"slime"] and not _bridge_figure

var _wolf_night := 0.0

func set_wolf_night(value: float) -> void:
	var shade := snappedf(clampf(value, 0.0, 1.0), 1.0 / 16.0)
	if shade != _wolf_night:
		_wolf_night = shade
		queue_redraw()

func _draw_classic_wolf(cue: Dictionary, fall := 0.0) -> void:
	var idle: bool = cue.phase == &"idle"
	var preparing: bool = cue.phase == &"prepare"
	var night := _wolf_night if hp > 0 else 0.0
	var fur := hit_color(Color("#b7aeb6").lerp(Color("#ddd0c9"), night))
	var muzzle := hit_color(Color("#d0bdaf").lerp(Color("#f4d6b4"), night))
	var outline := Color("#383141")
	var t: float = cue.amount
	var recovery := 0.0 if idle or preparing else sin(PI * smoothstep(0.0, 0.70, t))
	var heading: Vector2 = cue.aim
	var gait := sin(stride * TAU / 24.0) if moving and idle and fall == 0.0 else 0.0
	var reach := gait * (5.0 if velocity.length_squared() > 6400.0 else 3.0)
	if not idle:
		reach = (-3.0 if preparing else 6.0) * t - 2.0 * recovery
	var lift := roundf(absf(gait) * 1.6)
	var drop: float = roundf(cue.head_drop + 2.0 * recovery) - lift
	var scale_value: Vector2 = cue.scale
	scale_value.x *= lerpf(1.0, 0.76, smoothstep(0.45, 1.0, absf(heading.y)))
	scale_value.y *= lerpf(1.0, 0.32, fall)
	_pix(-14, -2, 28, 4, Color("#171b253f"))
	var origin: Vector2 = cue.origin
	body_transform(origin, hit_feedback.offset().x * 0.026 * (1.0 - fall), scale_value)
	var ink := BodyInk.new()
	_wolf_leg(ink, -10, -reach, 2.0 + maxf(0.0, -gait * 2.0), outline, fur.darkened(0.38))
	_wolf_leg(ink, 6, reach, 2.0 + maxf(0.0, gait * 2.0), outline, fur.darkened(0.38))
	var tail := roundf(gait * 2.0 - (3.0 * t if preparing else 0.0))
	ink.rect(-20,-15+tail,8,4,outline)
	ink.rect(-19,-14+tail,7,2,fur.darkened(0.27))
	ink.rect(-15,-14-lift,28,12,outline)
	ink.rect(-13,-16-lift,23,11,fur.darkened(0.23))
	ink.rect(-11,-15-lift,19,5,fur)
	ink.rect(-11,-13-lift,6,2,fur.lightened(0.18))
	ink.rect(-12,-16-lift,8,1,fur.lightened(0.14))
	ink.rect(-3,-15-lift,9,1,fur.lightened(0.10))
	ink.rect(3,-12-lift,5,2,fur.darkened(0.12))
	ink.rect(-2,-10-lift,10,4,fur.darkened(0.37))
	_wolf_leg(ink, -10, reach, maxf(0.0, gait * 3.0), outline, fur.darkened(0.20))
	_wolf_leg(ink, 6, -reach, maxf(0.0, -gait * 3.0), outline, fur.darkened(0.20))
	if preparing:
		var raised := roundf(3.0 * t)
		ink.rect(-10,-17-raised,4,3+raised,outline)
		ink.rect(-9,-16-raised,3,2+raised,fur)
		ink.rect(-5,-19-raised,5,5+raised,outline)
		ink.rect(-4,-18-raised,3,4+raised,fur.lightened(0.17))
		ink.rect(1,-17-raised,4,3+raised,fur)
	var head_x := -2.0 if heading.y < -0.72 else 0.0
	ink.rect(head_x+7,-18+drop,10,11,outline)
	ink.rect(head_x+8,-21+drop,3,5,fur)
	ink.rect(head_x+14,-21+drop,3,5,fur)
	ink.rect(head_x+9,-17+drop,8,7,fur)
	ink.rect(head_x+14,-14+drop,8,5,outline)
	ink.rect(head_x+14,-14+drop,7,3,muzzle)
	ink.rect(head_x+19,-14+drop,3,2,outline)
	ink.rect(head_x+10,-15+drop,4,2,fur.lightened(0.09))
	ink.rect(head_x+14,-17+drop,2,2,AMBER if preparing and t<0.82 else DANGER)
	if not idle and fall == 0.0 and (preparing or t > 0.58):
		ink.rect(head_x+16,-11+drop,2,2,Color("#f2e7d2"))
		ink.rect(head_x+19,-11+drop,2,1,Color("#f2e7d2"))
	body_ink_mesh = ink.paint(self)
	draw_set_transform(Vector2.ZERO)

func _wolf_leg(ink: BodyInk, x: float, step: float, lift: float, outline: Color, fur: Color) -> void:
	var foot := Vector2(roundf(x + step), -roundf(lift))
	ink.line(Vector2(x,-8), foot - Vector2(0,1), outline, 5.0)
	ink.line(Vector2(x,-8), foot - Vector2(0,1), fur, 3.0)
	ink.rect(foot.x-2,foot.y-1,5,2,outline)
	ink.rect(foot.x-1,foot.y-1,3,1,fur)

# Ordinary attacks only. The committed heavy pursuit has its own
# established presentation; do not let the ordinary strike mask it.
func ordinary_body_cue() -> Dictionary:
	var phase: StringName=&"idle"
	var aim:=facing
	var amount:=0.0
	if hp>0 and pursuit_phase==&"":
		if _warn_time>0.0:
			phase=&"prepare"
			aim=_warn_aim
			amount=lerpf(0.36,1.0,smoothstep(0.0,1.0,clampf(1.0-_warn_time/maxf(0.001,_warn_duration),0.0,1.0)))
		elif swing>0.0:
			phase=&"strike"
			aim=attack_facing
			amount=clampf(swing/0.24,0.0,1.0)
	if aim.is_zero_approx(): aim=Vector2.RIGHT
	return {"phase":phase,"aim":aim,"amount":amount}

func slime_cue_pose() -> Dictionary:
	var cue:=ordinary_body_cue()
	var t: float=cue.amount
	cue.scale=Vector2(1.0+0.22*t,1.0-0.34*t) if cue.phase==&"prepare" else Vector2(1.0-0.10*t,1.0+0.20*t)
	return cue

func bear_cue_pose() -> Dictionary:
	var cue:=ordinary_body_cue()
	var t: float=cue.amount
	var d: Vector2=cue.aim
	cue.body=-d*3.0*t+Vector2(0,2.0*t) if cue.phase==&"prepare" else d*3.0*t
	cue.paw=Vector2(14,-12-12*t) if cue.phase==&"prepare" else Vector2(15+9*t,-8)
	return cue

func armored_cue_pose() -> Dictionary:
	var cue:=ordinary_body_cue()
	var t: float=cue.amount
	var d: Vector2=cue.aim
	cue.body=-d*2.5*t+Vector2(0,2.0*t) if cue.phase==&"prepare" else d*3.0*t
	cue.shield=d*(lerpf(10.0,5.0,t) if cue.phase==&"prepare" else lerpf(10.0,17.0,t))+Vector2(0,lerpf(-8.0,-19.0,t) if cue.phase==&"prepare" else -12.0)
	return cue

func _draw_slime() -> void:
	var cue:=slime_cue_pose()
	if _bridge_figure:
		P8B3Slime.draw(self,cue)
		return
	_draw_classic_slime(cue)

func _draw_classic_slime(cue: Dictionary, fall := 0.0) -> void:
	var hop := sin(PI * stride / 24.0) if moving else 0.0
	var aim: Vector2 = cue.aim
	var amount: float = cue.amount
	var lift := roundf(hop * 5.0)
	var offset := Vector2(0, -lift)
	var stretch: Vector2 = cue.scale
	if cue.phase == &"prepare":
		offset = Vector2(-aim.x * amount * 2.0, 0)
	elif cue.phase == &"strike":
		offset = Vector2(aim.x * amount * 3.0, -roundf(sin(PI * amount) * 7.0))
	stretch.x *= lerpf(1.06 - 0.14 * hop, 1.24, fall)
	stretch.y *= lerpf(0.95 + 0.15 * hop, 0.27, fall)
	body_transform(offset * (1.0 - fall),0.0,stretch)
	var green := _flash_color(Color("#63ad82"))
	_pix(-11,-11,22,12,OUTLINE)
	_pix(-8,-15,16,15,OUTLINE)
	_pix(-5,-17,10,7,OUTLINE)
	_pix(-9,-10,18,9,green.darkened(0.23))
	_pix(-7,-14,14,9,green)
	_pix(-4,-16,8,4,green.lightened(0.13))
	_pix(-5,-14,5,2,Color("#c4f5c4"))
	_pix(4,-12,2,1,Color("#92cd9b"))
	var eyes := roundf(aim.x * 2.0)
	_pix(eyes-5,-8,2,2,OUTLINE)
	_pix(eyes+3,-8,2,2,OUTLINE)
	_pix(-12, -3, 24, 4, green.darkened(0.17))
	_pix(-9,-2,7,1,green)
	if cue.phase==&"prepare":
		# Light inside the compressed body, not an expanding ground ring.
		_pix(-5,-12,10,5,Color("#386748"))
		_pix(-4,-12,8,4,Color("#e4e59a") if float(cue.amount)<0.82 else Color("#fff1bc"))
	elif cue.phase==&"strike":
		_pix(-7,-11,14,4,Color("#b8e6a3"))
	draw_set_transform(Vector2.ZERO)


func _draw_stagger_cue() -> void:
	if not is_instance_valid(_stagger_cue) or stagger_remaining<=0.0 or hp<=0: return
	for side in [-1.0,1.0]:
		var center:=Vector2(side*15.0,-29.0)
		var mark:=PackedVector2Array([center+Vector2(side*7,-5),center+Vector2(side*2,-1),center+Vector2(side*6,1),center+Vector2(-side*2,7),center+Vector2(side*1,1),center+Vector2(-side*3,-1)])
		_stagger_cue.draw_colored_polygon(mark,Color("#2b211d"))
		var inner:=PackedVector2Array()
		for point in mark: inner.append(center+(point-center)*0.73)
		_stagger_cue.draw_colored_polygon(inner,Color("#ffe09a"))

func goblin_pose() -> Dictionary:
	if not GoblinTactics.is_melee_kind(kind): return Pose.sample(Pose.IDLE,facing,0.0)
	if stagger_remaining>0.0:
		var pose:=Pose.sample(Pose.IDLE,facing,0.0)
		var weight:=smoothstep(0.0,0.16,stagger_remaining)
		pose.action=&"goblin_stagger"
		pose.body=(-facing*4.0+Vector2(0,7))*weight
		pose.scale=Vector2(1.0+0.14*weight,1.0-0.30*weight)
		pose.angle=-facing.x*0.24*weight
		pose.hand=Vector2(0,-11)+facing*lerpf(9.0,4.0,weight)+Vector2(0,9.0*weight)
		pose.weapon_angle=lerp_angle(facing.angle(),PI*0.5,weight)
		return pose
	var heavy:=is_equal_approx(_warn_duration,GoblinTactics.HEAVY_TELL)
	var follow:=is_equal_approx(_warn_duration,GoblinTactics.FOLLOW_TELL)
	if follow and (_warn_time>0.0 or swing>0.0):
		var preparing:=_warn_time>0.0
		var d:=_warn_aim if preparing else attack_facing
		var t:=1.0-_warn_time/GoblinTactics.FOLLOW_TELL if preparing else 1.0-swing/0.24
		var pose:=Pose.sample(Pose.IDLE,d,0.0)
		var arc:=1.70*smoothstep(0.0,0.90,t) if preparing else -1.35*sin(PI*t)
		pose.action=&"goblin_followup" if preparing else &"goblin_followup_impact"
		pose.hand=Vector2(0,-11)+Vector2.from_angle(d.angle()+arc)*(10.0 if preparing else 12.0)
		pose.weapon_angle=d.angle()+arc
		pose.body=(-d*2.5 if preparing else d*3.0)*sin(PI*clampf(t,0.0,1.0))
		pose.angle=arc*0.12
		return pose
	if _warn_time>0.0: return Pose.sample(Pose.GOBLIN_HEAVY if heavy else Pose.GOBLIN,_warn_aim,1.0-_warn_time/maxf(0.001,_warn_duration))
	if swing>0.0: return Pose.sample(Pose.GOBLIN_HEAVY_IMPACT if heavy else Pose.SWORD,attack_facing,1.0-swing/0.24)
	if guarding: return Pose.goblin_brace(facing)
	if evade_progress>=0.0: return Pose.sample(Pose.GOBLIN_EVADE,facing,evade_progress)
	if running and moving:
		var pose:=Pose.sample(Pose.IDLE,facing,0.0)
		pose.action=&"goblin_rush"
		pose.body=facing*4.0+Vector2(0,1.5)
		pose.angle=facing.x*0.22
		pose.hand=Vector2(0,-9)-facing*9.0
		pose.weapon_angle=(-facing).angle()
		return pose
	return Pose.sample(Pose.IDLE,facing,0.0)

func render_goblin_pose() -> Dictionary:
	var pose:=goblin_pose()
	if GoblinTactics.is_melee_kind(kind): pose.angle+=hit_feedback.sword_lean()
	return pose

func _draw_goblin() -> void:
	var pose:=render_goblin_pose()
	if GoblinTactics.is_melee_kind(kind): body_transform(pose.body,pose.angle,pose.scale)
	elif kind==&"archer":
		var bow_pose:=archer_pose()
		body_transform(bow_pose.body,bow_pose.angle,bow_pose.scale)
	elif kind==&"armored" and pursuit_phase!=&"":
		var lean:= -0.12*pursuit_progress if pursuit_phase==&"load" else (0.18 if pursuit_phase==&"rush" else 0.10*(1.0-pursuit_progress))
		body_transform(facing*lean*12.0,lean*facing.x,Vector2(1.0,1.0-absf(lean)*0.6))
	elif kind==&"armored":
		var cue:=armored_cue_pose()
		body_transform(cue.body,0.0)
	else: body_transform()
	var phase := 0 if not moving else (1 if stride < 12.0 else -1)
	var green := _flash_color(Color("#91aa62"))
	var veteran:=kind==GoblinTactics.VETERAN_KIND
	var coat := _flash_color(Color("#a05240") if veteran else Color("#75588a"))
	var side := -1.0 if facing.x < 0.0 else 1.0
	_pix(-6, -25, 13, 18, OUTLINE)
	_pix(-8, -23, 17, 5, green.darkened(0.22))
	_pix(-5, -27, 11, 10, OUTLINE)
	_pix(-4, -25, 9, 7, green)
	_pix(-4, -17, 9, 9, coat)
	_pix(-4, -9, 9, 2, Color("#cb9d63"))
	if veteran:
		# Cloth, not armor or a new collision shape. Preserve the club tell.
		_pix(-5,-26,11,2,Color("#c28a4e"))
		_pix(-6,-18,4,8,coat.darkened(0.38))
		_pix(-5,-18,2,7,Color("#d4ad6b"))
	_pix(-5, -7, 4, 7 + phase, OUTLINE)
	if physical_archer and archer_pose().kick:
		var foot: Vector2=archer_pose().foot
		draw_line(Vector2(3,-8),foot.round(),OUTLINE,6.0)
		draw_line(Vector2(3,-8),foot.round(),coat.darkened(0.30),3.0)
		draw_rect(Rect2(foot.round()-Vector2(2,2),Vector2(5,4)),Color("#715645"))
	else:
		_pix(2, -7, 4, 7 - phase, OUTLINE)
	_pix(-2, -22, 2, 2, OUTLINE)
	_pix(3, -22, 2, 2, OUTLINE)
	if kind == &"armored":
		_pix(-5, -17, 11, 9, _flash_color(Color("#798a93")))
		var shield_offset:=10.0
		var shield_height:=-12.0 if guarding else -5.0
		if pursuit_phase==&"load":
			shield_offset=lerpf(10.0,4.0,pursuit_progress)
			shield_height=-14.0
		elif pursuit_phase==&"rush":
			shield_offset=16.0
			shield_height=-11.0
		elif pursuit_phase==&"recover": shield_offset=lerpf(15.0,10.0,pursuit_progress)
		var shield:=facing*shield_offset+Vector2(0,shield_height)
		var cue:=armored_cue_pose()
		var ordinary: bool=cue.phase!=&"idle"
		if ordinary:
			shield=cue.shield
			# Use the actual equipped shield as the striking surface;
			# no new weapon or guard window is granted.
			var shoulder:=Vector2(4*side,-15)
			draw_line(shoulder,shield,OUTLINE,6.0)
			draw_line(shoulder,shield,Color("#798a93"),4.0)
		draw_circle(shield,6.0,Color("#b9a46a") if guarding or pursuit_phase in [&"load",&"rush"] else Color("#68716c"))
		if pursuit_phase==&"load":
			draw_rect(Rect2(shield.round()+Vector2(-2,-2),Vector2(4,3)),AMBER if pursuit_progress<0.72 else DANGER)
		elif ordinary:
			var edge: Vector2=shield+cue.aim*4.0
			var along: Vector2=cue.aim.orthogonal()*4.0
			var metal:=AMBER if cue.phase==&"prepare" and float(cue.amount)<0.82 else DANGER
			draw_line(edge-along,edge+along,OUTLINE,4.0)
			draw_line(edge-along,edge+along,metal,2.0)
		return
	if kind == &"archer":
		# Shared physical bow drawing, NOT shared cave AI. The exterior
		# archer retains its existing ordinary projectile and timings.
		_draw_physical_bow(green,coat)
		return
	# Goblin hand and club follow the same locked threat direction.
	var inverse:=Transform2D(pose.angle,pose.scale,0.0,pose.body).affine_inverse()
	var arm: Vector2=(inverse*pose.hand).round()
	if GoblinTactics.is_melee_kind(kind) and pose.action==Pose.GUARD:
		var support: Vector2=(inverse*pose.support_hand).round()
		draw_line(Vector2(-4*side,-15),support,OUTLINE,6.0)
		draw_line(Vector2(-4*side,-15),support,coat,4.0)
		draw_rect(Rect2(support-Vector2(2,2),Vector2(4,4)),green)
	draw_line(Vector2(4*side,-15),arm,OUTLINE,6.0)
	draw_line(Vector2(4*side,-15),arm,coat,4.0)
	draw_rect(Rect2(arm-Vector2(2,2),Vector2(4,4)),green)
	body_transform(pose.hand.round(),pose.weapon_angle)
	draw_rect(Rect2(-3,-2,17,4),OUTLINE)
	draw_rect(Rect2(-2,-1,14,2),Color("#be8a56"))
	draw_rect(Rect2(9,-3,8,6),Color("#e5dcce"))
	if GoblinTactics.is_melee_kind(kind) and pose.action==Pose.GUARD:
		# Glint on the held metal, stronger only on actual mitigated contact.
		draw_rect(Rect2(10,-3,5,1),Color("#d2edff"))
		if hit_feedback.kind==&"armor":
			draw_rect(Rect2(12,-4,4,2),Color("#f0ffff"))
	elif GoblinTactics.is_melee_kind(kind) and pose.action==&"goblin_stagger":
		# The lowered club and hunched pose are the main cue. Two small
		# warm chips distinguish the actual break from ordinary recoil.
		draw_rect(Rect2(12,-3,3,2),AMBER)
	elif _warn_time>0.0 and _warn_time<=0.11:
		# A brief red glint on the club itself, no floor warning.
		draw_rect(Rect2(13,-4,5,5),Color("#22232b"))
		draw_rect(Rect2(14,-3,3,3),DANGER)
	elif _warn_time>0.0 and is_equal_approx(_warn_duration,GoblinTactics.HEAVY_TELL):
		# A small warm pixel on the raised weapon distinguishes the heavy tell.
		draw_rect(Rect2(13,-4,4,4),Color("#22232b"))
		draw_rect(Rect2(14,-3,2,2),AMBER)
	draw_set_transform(Vector2.ZERO)


func archer_pose() -> Dictionary:
	var red:=physical_archer and is_equal_approx(_warn_duration,ArcherTactics.RED_TELL)
	var kick:=physical_archer and is_equal_approx(_warn_duration,ArcherTactics.KICK_TELL)
	if _warn_time>0.0:
		return Pose.archer(Pose.ARCHER_KICK if kick else (Pose.ARCHER_RED_DRAW if red else Pose.ARCHER_DRAW),_warn_aim,1.0-_warn_time/maxf(0.001,_warn_duration))
	if swing>0.0:
		return Pose.archer(Pose.ARCHER_KICK_IMPACT if kick else (Pose.ARCHER_RED_RELEASE if red else Pose.ARCHER_RELEASE),attack_facing,1.0-swing/0.24)
	if physical_archer and evade_progress>=0.0: return Pose.archer(Pose.ARCHER_EVADE,facing,evade_progress)
	return Pose.archer(Pose.ARCHER_IDLE,facing,0.0)

func _draw_physical_bow(green: Color,coat: Color) -> void:
	var pose:=archer_pose()
	var d: Vector2=pose.aim
	var side:=d.orthogonal()
	var bow: Vector2=pose.bow
	var hand: Vector2=pose.hand
	var a: Vector2=pose.tip_a
	var b: Vector2=pose.tip_b
	var string: Vector2=pose.string
	var limbs:=PackedVector2Array([a,bow+d*2.0+side*5.0,bow+d*3.0,bow+d*2.0-side*5.0,b])
	draw_line(Vector2(-4,-15),bow.round(),OUTLINE,6.0)
	draw_line(Vector2(-4,-15),bow.round(),coat,4.0)
	draw_line(Vector2(4,-15),hand.round(),OUTLINE,6.0)
	draw_line(Vector2(4,-15),hand.round(),coat,4.0)
	if pose.red: draw_polyline(limbs,Color(0.8,0.10,0.05,0.45),7.0)
	draw_polyline(limbs,OUTLINE,4.0)
	draw_polyline(limbs,Color("#ff6556") if pose.red else Color("#be8a56"),2.0)
	draw_line(a,string,Color("#eee0c7"),1.0)
	draw_line(b,string,Color("#eee0c7"),1.0)
	draw_rect(Rect2(bow.round()-Vector2(2,2),Vector2(4,4)),green)
	draw_rect(Rect2(hand.round()-Vector2(2,2),Vector2(4,4)),green)
	if pose.nocked:
		var tip: Vector2=pose.arrow_tip
		var arrow_color:=Color("#ff907c") if pose.red else Color("#d9bc82")
		draw_line(string,tip,arrow_color,3.0 if pose.red else 2.0)
		draw_line(tip-d*4.0+side*2.0,tip,Color("#eee0c7"),1.0)
		draw_line(tip-d*4.0-side*2.0,tip,Color("#eee0c7"),1.0)
		# Brief highlight on the actual arrowhead, never on the floor.
		if _warn_time<=0.11:
			# Exterior tell must remain visible in daylight at native scale.
			if not physical_archer: draw_rect(Rect2(tip.round()-Vector2(2,2),Vector2(5,5)),OUTLINE)
			draw_rect(Rect2(tip.round()-Vector2.ONE,Vector2(3,3)),AMBER)

func guardian_pose() -> Dictionary:
	if _warn_time>0.0:
		return Pose.guardian_attack(guardian_mode,&"prepare",_warn_aim,1.0-_warn_time/maxf(0.001,_warn_duration))
	if guardian_charge_progress>=0.0:
		return Pose.guardian_attack(guardian_mode,&"charge",facing,guardian_charge_progress)
	if swing>0.0:
		return Pose.guardian_attack(guardian_mode,&"impact",attack_facing,1.0-swing/0.24)
	if guardian_recovery>0.0:
		var p:=GuardianTactics.profile(guardian_mode,{"cooldown":1.20})
		return Pose.guardian_attack(guardian_mode,&"recover",facing,1.0-guardian_recovery/float(p.cooldown))
	return Pose.guardian_attack(guardian_mode,&"idle",facing,0.0)

# Jagged stone fractures/gravel instead of a continuous ring, cone, or arrow.
# The far tips lie on the sampled footprint; every branch grows inward.
func _draw_guardian_cue(painter: Node2D) -> void:
	var t:=clampf(1.0-_warn_time/maxf(_warn_duration,0.001),0.0,1.0)
	var intensity:=lerpf(0.62,0.94,t)
	var tint:=Color(1.0,0.69,0.39,intensity)
	if guardian_mode==GuardianTactics.SLAM: tint=Color(1.0,0.55,0.28,intensity)
	for i in range(guardian_cue_points.size()):
		var point:=guardian_cue_points[i]
		var anchor:=GuardianTactics.cue_anchor(guardian_mode,point,_warn_aim,guardian_cue_travel)
		var outward:=(point-anchor).normalized()
		var side:=outward.orthogonal()*float(1 if i%2==0 else -1)
		var length:=7.0+float(i%3)*2.0
		var start:=point-outward*length
		var bend:=point-outward*4.0+side*2.0
		painter.draw_polyline(PackedVector2Array([start,bend,point]),Color(0.12,0.09,0.08,0.88),3.0)
		painter.draw_polyline(PackedVector2Array([start,bend,point]),tint,1.35)
		if guardian_mode==GuardianTactics.SLAM or guardian_mode==GuardianTactics.CHARGE:
			var chip:=point-outward*3.0-side*2.0
			painter.draw_rect(Rect2(chip.round(),Vector2(2,2)),Color(0.95,0.78,0.53,intensity*0.72))

func _draw_guardian() -> void:
	var pose:=guardian_pose()
	# Debris appears only after an actual radial impact, never a warning
	# circle. All particles are short-lived drawing primitives.
	if pose.action==&"impact" and guardian_mode==GuardianTactics.SLAM:
		var t: float=pose.progress
		for i in range(16):
			var d:=Vector2.from_angle(float(i)*TAU/16.0)
			var radial:=d*minf(warning_range,lerpf(24.0,warning_range,t)+float(i%3)*3.0)
			draw_line(radial-d*8.0,radial,Color(0.73,0.59,0.39,(1.0-t)*0.72),3.0)
			draw_rect(Rect2(radial.round(),Vector2(3,2)),Color(0.80,0.70,0.52,1.0-t))
	elif pose.action==&"charge":
		for i in range(5):
			var d: Vector2=pose.aim
			var dust: Vector2=-d*(10.0+float(i)*5.0)+d.orthogonal()*float((i%3)-1)*7.0
			draw_rect(Rect2(dust.round(),Vector2(5,3)),Color(0.68,0.55,0.40,0.22))
	body_transform(pose.body,pose.angle)
	var stone := _flash_color(Color("#818c86"))
	var bronze := _flash_color(Color("#b8a376"))
	var phase := 0 if not moving else (3 if stride < 12.0 else -3)
	_pix(-17,-5,34,6,Color("#18201d99"))
	_pix(-14,-32,28,27,OUTLINE)
	_pix(-11,-31,22,24,stone.darkened(0.22))
	_pix(-8,-34,16,13,OUTLINE)
	_pix(-6,-32,12,9,stone)
	_pix(-7,-38,4,7,bronze)
	_pix(3,-38,4,7,bronze)
	var cracked:=hp<=GuardianTactics.ESCALATION_HP
	var eye:=Color("#ffad63") if cracked else Color("#f7d28c")
	_pix(-5,-28,3,2,eye)
	_pix(2,-28,3,2,eye)
	_pix(-10,-22,20,14,stone)
	_pix(-8,-21,16,3,bronze)
	_pix(-3,-18,6,7,Color("#484f4b"))
	if cracked:
		_pix(-2,-17,4,5,Color("#ff8b4d"))
		draw_line(Vector2(-8,-22),Vector2(-2,-16),Color("#ffb263"),2.0)
		draw_line(Vector2(1,-15),Vector2(6,-9),Color("#f28649"),2.0)
		draw_line(Vector2(6,-29),Vector2(3,-24),Color("#de7043"),1.0)
	_pix(-9,-7,6,7+phase,OUTLINE)
	_pix(3,-7,6,7-phase,OUTLINE)
	# Draw connected limbs and hammer using the same sampled points.
	var hand: Vector2=pose.hand
	var support: Vector2=pose.support
	var head: Vector2=pose.head
	var shaft: Vector2=pose.shaft
	draw_line(Vector2(-13,-20),support,OUTLINE,9.0)
	draw_line(Vector2(-13,-20),support,bronze,6.0)
	draw_line(Vector2(13,-20),hand,OUTLINE,9.0)
	draw_line(Vector2(13,-20),hand,bronze,6.0)
	draw_line(hand-shaft*7.0,head,OUTLINE,6.0)
	draw_line(hand-shaft*7.0,head,Color("#766351"),3.0)
	draw_rect(Rect2(hand.round()-Vector2(3,3),Vector2(6,6)),stone)
	draw_rect(Rect2(support.round()-Vector2(3,3),Vector2(6,6)),stone)
	var side:=shaft.orthogonal()
	var corners:=PackedVector2Array([head-shaft*5.0-side*10.0,head+shaft*5.0-side*10.0,head+shaft*5.0+side*10.0,head-shaft*5.0+side*10.0])
	draw_colored_polygon(corners,OUTLINE)
	var inner:=PackedVector2Array([head-shaft*3.0-side*8.0,head+shaft*3.0-side*8.0,head+shaft*3.0+side*8.0,head-shaft*3.0+side*8.0])
	draw_colored_polygon(inner,stone.lightened(0.16))
	draw_line(head-side*7.0,head+side*7.0,bronze,2.0)
	if pose.action==&"prepare" and cracked:
		draw_line(head-side*6.0,head+side*6.0,Color("#e5884d"),2.0)
	draw_set_transform(Vector2.ZERO)

func _draw_bear() -> void:
	var bob := 2 if moving and stride < 12.0 else 0
	var brown := _flash_color(Color("#98694e"))
	var side := -1.0 if facing.x < 0.0 else 1.0
	var crouch:=pursuit_progress if pursuit_phase==&"load" else (0.30*(1.0-pursuit_progress) if pursuit_phase==&"recover" else 0.0)
	var thrust:=1.0 if pursuit_phase==&"rush" else 0.0
	var cue:=bear_cue_pose()
	var ordinary: bool=cue.phase!=&"idle"
	if ordinary:
		var aim: Vector2=cue.aim
		side=-1.0 if aim.x<0.0 else 1.0
		var weight: float=cue.amount
		body_transform(cue.body,side*(-0.14*weight if cue.phase==&"prepare" else 0.12*weight),Vector2(side,1.0+0.12*weight if cue.phase==&"prepare" else 1.0))
	else:
		body_transform(-facing*4.0*crouch+facing*4.0*thrust+Vector2(0,5.0*crouch),side*(0.10*thrust-0.12*crouch),Vector2(side*(1.0+0.12*thrust),1.0-0.23*crouch))
	_pix(-19, -21 - bob, 32, 19, OUTLINE)
	_pix(-16, -24 - bob, 27, 17, brown.darkened(0.12))
	_pix(-14, -22 - bob, 23, 9, brown)
	_pix(-15, -8, 6, 8, brown.darkened(0.38))
	_pix(7, -7, 6, 7, brown.darkened(0.35))
	_pix(7, -25, 13, 17, OUTLINE)
	_pix(8, -29, 4, 5, brown)
	_pix(15, -28, 4, 5, brown)
	_pix(9, -23, 10, 11, brown)
	_pix(15, -16, 8, 6, Color("#c5a17e"))
	_pix(13, -20, 2, 2, OUTLINE)
	_pix(21, -15, 2, 3, OUTLINE)
	if pursuit_phase==&"load": _pix(13,-20,3,2,AMBER if pursuit_progress<0.72 else DANGER)
	if ordinary:
		var paw: Vector2=cue.paw
		draw_line(Vector2(5,-13),paw,OUTLINE,9.0)
		draw_line(Vector2(5,-13),paw,brown,6.0)
		draw_rect(Rect2(paw.round()-Vector2(3,3),Vector2(7,6)),brown.darkened(0.18))
		for claw in range(3):
			_pix(paw.x+3,paw.y-3+2*claw,3,1,Color("#f1d7a7"))
	draw_set_transform(Vector2.ZERO)


func _draw_corpse() -> void:
	var tone := Color("#7f7883")
	match kind:
		&"slime":
			tone = Color("#588d73")
		&"goblin":
			tone = Color("#7a6886")
		&"goblin_veteran":
			tone = Color("#a05240")
		&"bear":
			tone = Color("#88634e")
	var fall := smoothstep(0.0, 0.83, hit_feedback.progress())
	if kind == &"slime" and _bridge_figure:
		P8B3Slime.draw(self,slime_cue_pose(),true)
	elif kind == &"slime":
		_draw_classic_slime(slime_cue_pose(), fall)
	elif kind == &"wolf" and not _bridge_figure:
		_draw_classic_wolf(wolf_cue_pose(), fall)
	else:
		_pix(-13, -5, 26, 7, OUTLINE)
		_pix(-10, -7, 20, 5, tone)


func _draw_health() -> void:
	if kind == &"guardian":
		_pix(-20,-47,40,5,OUTLINE)
		_pix(-19,-46,38.0*hp/max_hp,3,DANGER)
		return
	if hp == max_hp:
		return
	var height := -36.0 if kind != &"slime" else (-32.0 if _bridge_figure else -24.0)
	_pix(-13, height, 26, 4, OUTLINE)
	_pix(-12, height + 1, 24.0 * hp / max_hp, 2, DANGER)


func _flash_color(color: Color) -> Color:
	return hit_color(color)
