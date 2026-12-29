extends RefCounted
## P8B3 visual-only adapter. Does not advance time, interpret input, alter
## strike geometry or edit world state. The caller's existing draw transform
## still carries combat recoil / body scale and roll.
const Clip := preload("res://presentation/pixel_actor_clip.gd")
const SwordCombo := preload("res://sword_combo.gd")
const RANGER := preload("res://assets/p8b3_actors/ranger-sequence.png")
const WOLF := preload("res://assets/p8b3_actors/wolf-sequence.png")
const CELL := Vector2(56, 48)
const ORIGIN := Vector2(28, 43)
const INK := Color("#242622")
const LEATHER := Color("#7c6450")
const COAT := Color("#4e6059")
const WOOL := Color("#44443f")
const FACE := Color("#b98464")
const BRASS := Color("#ddbf78")
const FELT := Color("#554738")
const WOLF_CUE_MANE := [
	Vector2(-3,-13), Vector2(3,-12), Vector2(1,-14), Vector2(-1,-12),
	Vector2(-3,-14), Vector2(-1,-12), Vector2(-3,-14), Vector2(-5,-12)
]
const WOLF_CUE_EYE := [
	Vector2(2,-18), Vector2(12,-17), Vector2(11,-19), Vector2.INF,
	Vector2.INF, Vector2.INF, Vector2(-12,-19), Vector2(-13,-17)
]

## S SE E NE N NW W SW, using the locked aim where present. Cardinal and
## diagonal direction choices reuse the same original master at the same P5 scale.
static func bearing(direction: Vector2) -> int:
	return Clip.bearing(direction)

static func row_for_stride(moving: bool, running: bool, distance: float, backward := false) -> int:
	if not moving: return 0
	var phase := Clip.phase_index(fposmod(distance,24.0)/24.0,6)
	if backward: phase = 5-phase
	return (7 if running else 1)+phase

static func wolf_row(cue: Dictionary, moving: bool, speed: float, distance: float) -> int:
	match cue.phase:
		&"prepare": return 13 + Clip.phase_index((float(cue.amount)-0.5)*2.0,3)
		&"strike": return 16 + Clip.phase_index(1.0-float(cue.amount),4)
	return row_for_stride(moving,speed>=124.0,distance)

static func frame(a: Node2D, texture: Texture2D, col: int, row: int, modulate := Color.WHITE) -> void:
	Clip.frame(a,texture,col,row,CELL,ORIGIN,modulate)

static func visibility_tint(night: float, canopy: float) -> Color:
	# Warm edge values are just the same material multiplied by a small
	# amount, not a light, aura, depth override or outline. Full daylight
	# in the open remains the original palette.
	var strength := clampf(night,0.0,1.0)*0.16 + clampf(canopy,0.0,1.0)*0.18
	return Color(1.0+strength,1.0+strength*0.84,1.0+strength*0.68)

static func _limb(a: Node2D, shoulder: Vector2, elbow: Vector2, end: Vector2, tint: Color, far: bool) -> void:
	a.draw_line(shoulder.round(),elbow.round(),INK,4.0 if far else 5.0)
	a.draw_line(elbow.round(),end.round(),INK,4.0)
	a.draw_line(shoulder.round(),elbow.round(),tint,2.0 if far else 3.0)
	a.draw_line(elbow.round(),end.round(),LEATHER.darkened(0.16) if far else LEATHER,2.0)
	a.draw_rect(Rect2(end.round()-Vector2(1,1),Vector2(3,3)),FACE.darkened(0.15) if far else FACE)
	if not far: a.draw_rect(Rect2(end.round()+Vector2(0,-1),Vector2(2,1)),BRASS.darkened(0.18))

static func ranger_row(a: Node2D, pose: Dictionary) -> int:
	var committed: bool=pose.get("action",&"idle")!=&"idle" or pose.has("dagger_pair")
	if not committed:
		return row_for_stride(a.moving,a.running,a.stride,a.velocity.dot(a.facing)<-2.0)
	# Choose staged footing from the pose clocks. The true grip, sword
	# angle and hit instant still come from the unmodified combat pose.
	var action: String = str(pose.get("action",&"idle"))
	var progress := clampf(float(pose.get("progress",0.0)),0.0,1.0)
	var contact := 0.35
	# Adapt the tower's load/recovery separation to this atlas. The live
	# pose determines the row, including attacks that miss or get interrupted.
	if a._projected_pixel_view:
		if action.ends_with("_load") or action.ends_with("_draw") or action == "hammer_leap":
			return 13 + Clip.phase_index(progress, 2)
		if action.ends_with("_recover") or action.ends_with("_release") or action == "hammer_land" \
				or action.ends_with("_strike") or action == "dagger_crosscut":
			return 15 + Clip.phase_index(progress, 3)
	if action.begins_with("sword_combo_"):
		var move := clampi(int(action.trim_prefix("sword_combo_")),1,SwordCombo.MOVES.size())
		progress=clampf(float(pose.get("sweep_phase",a._combo_progress)),0.0,1.0)
		contact=float(SwordCombo.MOVES[move-1].contact)
	elif action=="sword":
		progress=1.0-a.sword_time/maxf(0.001,a.sword_duration) if a.sword_time>0.0 else 1.0-a.swing/0.24
	if progress<contact:
		return 13+Clip.phase_index(progress/maxf(0.01,contact),2)
	return 15+Clip.phase_index((progress-contact)/maxf(0.01,1.0-contact),3)

static func draw_ranger(a: Node2D, pose: Dictionary) -> void:
	var col:=bearing(a.facing)
	var action: StringName=pose.get("action",&"idle")
	var committed:=action!=&"idle" or pose.has("dagger_pair")
	var value: Color=a._p8b3_visibility_tint
	frame(a,RANGER,col,ranger_row(a,pose),a.hit_color(value))
	if pose.is_empty(): return
	# Same hand target and same affine inverse used by inherited visuals.
	# A missing support_hand means that arm remains on the source pose.
	var transform := Transform2D(pose.angle,pose.scale,0.0,pose.body)
	var have_second:=pose.has("support_hand")
	var hand: Vector2=transform.affine_inverse()*pose.hand
	var side: float=1.0 if hand.x>=0 else -1.0
	var shoulder := Vector2(3.0*side,-26.0)
	var elbow := shoulder.lerp(hand,0.54)+Vector2(2.0*side,1.0)
	var far := Vector2(-2.5*side,-25.0)
	var far_step:=sin(a.stride*TAU/24.0) if a.moving and not committed else 0.0
	var second := (transform.affine_inverse()*Vector2(pose.support_hand) if have_second
		else far + Vector2(-3.0*side+far_step*2.0,11.0-absf(far_step)))
	_limb(a,far,far.lerp(second,0.5)-Vector2(side,0),second,a.hit_color(COAT.darkened(0.22)*value),true)
	_limb(a,shoulder,elbow,hand,a.hit_color(COAT*value),false)

static func draw_roll(a: Node2D, pose: Dictionary) -> void:
	var j: Dictionary=pose.joints
	var value: Color=a._p8b3_visibility_tint
	a.paint_transform(pose.body,pose.angle,Vector2(pose.scale.x*pose.roll_side,pose.scale.y))
	# Preserve all inherited pose joints, foot position and rotation while
	# carrying the new outfit materials and smaller, more natural head.
	a._roll_limb(j.hip,j.back_knee,j.back_foot,WOOL.darkened(0.18),3.0)
	a.draw_rect(Rect2(j.back_foot.round()+Vector2(-3,-2),Vector2(5,3)),FELT.darkened(0.25))
	_limb(a,j.shoulder,j.back_elbow,j.back_hand,COAT.darkened(0.2),true)
	a.draw_line(j.shoulder.round(),j.hip.round(),INK,11.0)
	a.draw_line(j.shoulder.round(),j.hip.round(),a.hit_color(COAT*value),8.0)
	a.draw_line(j.shoulder.round()+Vector2(-3,-1),j.hip.round()+Vector2(-4,0),FELT,3.0)
	a.draw_line(j.shoulder.round()+Vector2(0,-2),j.hip.round()+Vector2(-1,-1),LEATHER,2.0)
	a.draw_line(j.hip.round()+Vector2(-3,0),j.hip.round()+Vector2(4,0),LEATHER,2.0)
	a.draw_rect(Rect2(j.hip.round()+Vector2(2,-1),Vector2(1,1)),BRASS)
	a._roll_limb(j.hip,j.front_knee,j.front_foot,WOOL,4.0)
	a.draw_rect(Rect2(j.front_foot.round()+Vector2(-2,-2),Vector2(6,3)),FELT)
	_limb(a,j.shoulder,j.front_elbow,j.front_hand,a.hit_color(COAT*value),false)
	var head: Vector2=j.head.round()
	a.draw_rect(Rect2(head+Vector2(-3,-4),Vector2(7,8)),INK)
	a.draw_rect(Rect2(head+Vector2(-2,-3),Vector2(5,6)),FACE)
	a.draw_rect(Rect2(head+Vector2(-3,-4),Vector2(6,3)),FELT)
	a.draw_rect(Rect2(head+Vector2(1,-1),Vector2(2,1)),LEATHER.darkened(0.4))
	a.paint_transform(Vector2.ZERO)

static func draw_wolf(a: Node2D, cue: Dictionary) -> void:
	var col:=bearing(cue.aim)
	var row:=wolf_row(cue,a.moving,a.velocity.length(),a.stride)
	var standing: bool=cue.phase==&"idle"
	# Low alpha silhouette shadow, from the old ground anchor. No moving
	# collider or phase-dependent floor telegraph.
	var width := 15 if col in [0,4] else 25
	a.draw_rect(Rect2(Vector2(-width*0.5,-2).round(),Vector2(width,4)),Color("#13201b4d"))
	a.body_transform()
	frame(a,WOLF,col,row,a.hit_color(Color.WHITE))
	if not standing and cue.phase==&"prepare":
		var accent:=Color("#edbd7c") if cue.amount<0.82 else Color("#e58d57")
		var glint: Vector2=WOLF_CUE_EYE[col]
		# Visible snout warning only for forward / side silhouettes. Viewed
		# from behind, raised hackles carry the same warm accent instead.
		if glint.is_finite():
			a.draw_rect(Rect2(glint+Vector2(-1,-1),Vector2(4,3)),INK)
			a.draw_rect(Rect2(glint,Vector2(2,1)),accent)
		var mane: Vector2=WOLF_CUE_MANE[col]
		a.draw_rect(Rect2(mane,Vector2(4,1)),accent.darkened(0.12))
		a.draw_rect(Rect2(mane+Vector2(2,2),Vector2(2,1)),accent.darkened(0.25))
	a.paint_transform(Vector2.ZERO)
