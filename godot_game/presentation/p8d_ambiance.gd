extends Node2D
## Slice-only ground accents. No lights, masks, input, collision or world-clock
## ownership. The world still decides the weather; cave does not inherit mist.
const CAVE = preload("res://cave_interior.gd")
const MAX_PATCHES := 2
const NEAR := 200.0
const REACH := 430.0
const SETTLE := 3.0
const MIST_TINT := Color("#becfc7")
const NIGHT_TINT := Color("#b3c2a5")
const CAVE_TINT := Color("#f2c391")
const OUTDOOR_PATCHES := {
	&"forest":[Vector2(2256,266),Vector2(2334,350)],
	&"hollow":[Vector2(2512,907),Vector2(2692,888)],
}
var _profile := 2
var _region: StringName
var _mist := 0.0
var _style_time := 0.0
var _elapsed := 0.0
var _patches: Array[Sprite2D] = []

func _ready() -> void:
	name="P8DSliceAmbiance"
	# The region stream draws at -10 and the actors at 0. Leave both their
	# lighting masks and Y-sort order alone. None of these accents cover cues.
	z_index=-1
	var gradient := Gradient.new()
	gradient.offsets=PackedFloat32Array([0.0,0.42,0.77,1.0])
	gradient.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0.55),Color(1,1,1,0.16),Color(1,1,1,0)])
	var texture := GradientTexture2D.new()
	texture.width=64
	texture.height=32
	texture.gradient=gradient
	texture.fill=GradientTexture2D.FILL_RADIAL
	texture.fill_from=Vector2(0.5,0.5)
	texture.fill_to=Vector2(1.0,0.5)
	for i in MAX_PATCHES:
		var patch := Sprite2D.new()
		patch.texture=texture
		patch.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		patch.hide()
		add_child(patch)
		_patches.append(patch)

func set_profile(tier: int) -> void:
	var clean := clampi(tier,0,2)
	if clean==_profile: return
	_profile=clean
	_elapsed=1.0
	if _profile==0:
		for patch in _patches: patch.hide()

static func readable_canopy(canopy: float, night: float) -> float:
	var cover := clampf(canopy,0.0,1.0)
	# A slight lift at partial occlusion only, independent of quality. No
	# change to the maximum lift, open-field colors, trees or original cues.
	return cover+cover*(1.0-cover)*0.64*clampf(night,0.0,1.0)

func update_frame(region: StringName, observer_position: Vector2, daylight: Color, mist: bool, delta: float) -> void:
	if _patches.is_empty() or _profile==0: return
	if not observer_position.is_finite() or not is_finite(daylight.r):
		for patch in _patches: patch.hide()
		_region=&""
		return
	var cave := region==CAVE.REGION_ID
	var wanted := mist and not cave
	if _region!=region:
		_region=region
		_mist=0.0
		_elapsed=1.0
		if cave or not OUTDOOR_PATCHES.has(region):
			for patch in _patches: patch.hide()
	if not cave and not OUTDOOR_PATCHES.has(region): return
	var dt:=clampf(delta,0.0,0.25)
	_mist=move_toward(_mist,1.0 if wanted else 0.0,dt*SETTLE)
	_style_time=fmod(_style_time+dt,TAU*24.0)
	_elapsed+=dt
	if _elapsed<0.09: return
	_elapsed=0.0
	if cave: _show_cave(observer_position)
	else: _show_outdoor(region,observer_position,daylight)

func _show_cave(observer_position: Vector2) -> void:
	# Only existing, public entry torches. Do not reveal side passages.
	var nearest := [Vector2.INF,Vector2.INF]
	var ranges := [REACH*REACH,REACH*REACH]
	for i in 3:
		var point: Vector2=CAVE.ORIGIN+CAVE.TORCHES[i]+Vector2(0,14)
		var squared:=observer_position.distance_squared_to(point)
		if squared<ranges[0]:
			ranges[1]=ranges[0]
			nearest[1]=nearest[0]
			ranges[0]=squared
			nearest[0]=point
		elif squared<ranges[1]:
			ranges[1]=squared
			nearest[1]=point
	for i in MAX_PATCHES:
		_set_patch(i,nearest[i],sqrt(ranges[i]),Vector2(1.3,1.1),CAVE_TINT,0.062)

func _show_outdoor(region: StringName, observer_position: Vector2, daylight: Color) -> void:
	var night := clampf((1.0-daylight.r)/0.51,0.0,1.0)
	for i in MAX_PATCHES:
		var anchor: Vector2=OUTDOOR_PATCHES[region][i]
		var drift := Vector2.ZERO if _profile==1 else Vector2(roundf(sin(_style_time*0.35+i)*7.0),0)
		_set_patch(i,anchor+drift,observer_position.distance_to(anchor),Vector2(3.1,1.45),
			NIGHT_TINT.lerp(MIST_TINT,_mist),maxf(0.024*night,0.085*_mist))

func _set_patch(index: int, point: Vector2, distance: float, stretch: Vector2, tint: Color, peak: float) -> void:
	var patch := _patches[index]
	var opacity := peak*(1.0-smoothstep(NEAR,REACH,distance))
	if not point.is_finite() or opacity<=0.001:
		patch.hide()
		return
	patch.position=to_local(point)
	patch.scale=stretch
	tint.a=opacity
	patch.modulate=tint
	patch.show()
