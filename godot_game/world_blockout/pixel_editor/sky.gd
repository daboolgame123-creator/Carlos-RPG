extends ColorRect
## Scene-local materials and clock. A draft hour never advances the play clock.
const Clock = preload("res://world_clock.gd")
const Exploration = preload("res://exploration_ledger.gd")
const Trial := "res://world_blockout/pixel_editor/sky_trial.json"
const DEFAULT := {"minute":720,"weather":0,"density":62,"speed":72,"direction":18,"wind":35,
	"ambient":"d9e6ff","light":"fff3dc","energy":100,"contrast":100,"saturation":100,"warmth":0,
	"follow":true,"angle":34,"length":100,"shade":65,"softness":35,"fade":2}
const LIMITS := {"minute":[0,1439],"weather":[0,5],"density":[0,100],"speed":[0,200],
	"direction":[-180,180],"wind":[0,100],"energy":[0,180],"contrast":[40,170],"saturation":[0,180],
	"warmth":[-100,100],"angle":[-180,180],"length":[0,200],"shade":[0,100],"softness":[0,100],"fade":[0,12]}
const NAMES := ["فجر ضبابي","صباح صافٍ","ظهيرة غائمة","غروب ذهبي","مساء ممطر","ليل ثلجي"]
const SAMPLES := [
	{"minute":355,"weather":4,"density":63,"warmth":22,"wind":15},
	{"minute":532,"weather":0,"wind":30,"warmth":6},
	{"minute":740,"weather":1,"density":86,"wind":55,"speed":100},
	{"minute":1105,"weather":0,"warmth":39,"shade":85,"length":122,"saturation":116},
	{"minute":1165,"weather":2,"density":82,"wind":85,"direction":28,"speed":120,"warmth":-28},
	{"minute":1320,"weather":3,"density":78,"wind":40,"direction":-14,"speed":72,"warmth":-19}]
const MAX_LIGHTS := 16
var clock := Clock.new()
var fx := ShaderMaterial.new()
var canopy := ShaderMaterial.new()
var shadows := ShaderMaterial.new()
var profile := {}
var lamps := []
var active := false
var playing := false
var climate := Vector4.ZERO
var target := Vector4.ZERO
var start := Vector4.ZERO
var elapsed := 0.
var breeze_time := 0.
var drift := Vector2.ZERO
var terrain_materials := []
var sun := Vector4(.46,.29,1.,-1.)
var center := Vector2.ZERO
var extent := Vector2.ONE

static func sample(i: int) -> Dictionary:
	return DEFAULT.merged(SAMPLES[i],true)

static func _number(value: Variant, low: float, high: float) -> bool:
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and is_finite(value) and value>=low and value<=high

static func _color(value: Variant) -> bool:
	return value is String and value.length()==6 and value.is_valid_html_color()

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not _number(data.get("start",720),0,1439):
		return false
	for key in ["regions","presets"]:
		var group = data.get(key,{})
		if not group is Dictionary:
			return false
		for v in group.values():
			if not v is Dictionary or not _color(v.get("ambient")) or not _color(v.get("light")) or not v.get("follow") is bool:
				return false
			for name in LIMITS:
				if not _number(v.get(name),LIMITS[name][0],LIMITS[name][1]) or v[name]!=roundf(v[name]):
					return false
	if not data.get("lamps",[]) is Array:
		return false
	for lamp in data.get("lamps",[]):
		if not lamp is Dictionary or not _color(lamp.get("color")) or not _number(lamp.get("radius"),24,600) or not _number(lamp.get("power"),0,200):
			return false
		if not _number(lamp.get("x"),0,75000) or not _number(lamp.get("y"),0,75000):
			return false
	return true

static func configured(data: Dictionary, region: String) -> bool:
	var regions: Dictionary = data.get("regions",{})
	return regions.has(region) or regions.has("world")

static func resolve(data: Dictionary, region: String) -> Dictionary:
	var regions: Dictionary = data.get("regions",{})
	return regions.get(region,regions.get("world",DEFAULT))

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	fx.shader = preload("sky.gdshader")
	canopy.shader = preload("breeze.gdshader")
	shadows.shader = preload("cast.gdshader")
	fx.set_shader_parameter("noise_map",preload("terrain_view.gd")._detail_map())
	material = fx
	clock.managed = true
	add_child(clock)
	hide()

func attach(view: Polygon2D) -> void:
	if terrain_materials.size()>=32:
		terrain_materials = terrain_materials.filter(func(ref): return ref.get_ref()!=null)
	terrain_materials.append(weakref(view.material))
	view.material.set_shader_parameter("sun",sun)

func set_profile(settings: Dictionary, lights: Array, instant := false) -> void:
	lamps = lights
	var first := not active
	active = true
	show()
	profile = settings.duplicate()
	if not playing:
		clock.hours = profile.minute/60.
	_update_weather(first or instant)
	_upload_lamps()
	_illuminate()

func disable() -> void:
	active = false
	hide()
	shadows.set_shader_parameter("enabled",false)
	canopy.set_shader_parameter("wind",Vector2.ZERO)
	_set_sun(Vector4(.46,.29,1.,-1.))

func _update_weather(instant: bool) -> void:
	var kind := int(profile.weather)
	if kind==5:
		kind = 4 if Exploration.weather(clock.hours)==&"mist" else 0
	var amount: float = profile.density*.01
	var next: Vector4 = [Vector4.ZERO,Vector4(1,0,0,0),Vector4(.87,1,0,.18),
		Vector4(.48,0,1,.14),Vector4(.22,0,0,1)][kind]
	next *= amount
	if target!=next:
		start = climate
		target = next
		elapsed = 0.
	if instant or profile.fade==0:
		climate = target
		start = target

func frame(at: Vector2, span: Vector2) -> void:
	if at==center and span==extent:
		return
	center = at
	extent = span
	fx.set_shader_parameter("center",at)
	fx.set_shader_parameter("span",span)
	if active and lamps.size()>MAX_LIGHTS:
		_upload_lamps()

func _upload_lamps() -> void:
	var nearest := lamps.duplicate()
	if nearest.size()>MAX_LIGHTS:
		nearest.sort_custom(func(a,b):
			return center.distance_squared_to(Vector2(a.x,a.y)) < center.distance_squared_to(Vector2(b.x,b.y)))
	var sites := PackedVector4Array()
	var colors := PackedVector3Array()
	for i in mini(nearest.size(),MAX_LIGHTS):
		var lamp: Dictionary = nearest[i]
		sites.append(Vector4(lamp.x,lamp.y,lamp.radius,lamp.power*.01))
		var c := Color.from_string(lamp.color,Color.WHITE)
		colors.append(Vector3(c.r,c.g,c.b))
	fx.set_shader_parameter("count",sites.size())
	sites.resize(MAX_LIGHTS)
	colors.resize(MAX_LIGHTS)
	fx.set_shader_parameter("lamps",sites)
	fx.set_shader_parameter("hues",colors)

func _set_sun(value: Vector4) -> void:
	if sun==value:
		return
	sun = value
	for i in range(terrain_materials.size()-1,-1,-1):
		var mat = terrain_materials[i].get_ref()
		if mat==null:
			terrain_materials.remove_at(i)
		else:
			mat.set_shader_parameter("sun",sun)

func _illuminate() -> void:
	var hour: float = clock.hour
	var daylight := clock.daylight()
	var elevation := clampf(sin((hour-6.)*PI/13.),0.,1.)
	var night := 1.-smoothstep(4.75,7.2,hour)* (1.-smoothstep(17.7,20.75,hour))
	var evening := smoothstep(15.6,18.4,hour)*(1.-smoothstep(18.6,20.5,hour))
	var dawn := smoothstep(4.8,6.2,hour)*(1.-smoothstep(6.2,8.4,hour))
	var tint := daylight.lerp(Color(.27,.36,.62),night).lerp(Color(1.,.69,.46),evening*.82)
	tint = tint.lerp(Color(1.,.79,.71),dawn*.73)
	var angle := deg_to_rad(profile.angle)
	var length: float = profile.length*.006
	if profile.follow:
		angle = lerpf(.29,PI-.29,clampf((hour-5.5)/14.,0.,1.))
		length *= 1.88-1.22*elevation
	var dir := Vector2.from_angle(angle)
	var cast := dir*length
	var strength: float = profile.shade*.015*(1.-climate.x*.67)*(1.-night*.75)
	var soft: float = profile.softness*.01
	_set_sun(Vector4(cast.x,cast.y,strength,soft))
	shadows.set_shader_parameter("enabled",true)
	shadows.set_shader_parameter("sun",sun)
	shadows.set_shader_parameter("axis",dir)
	fx.set_shader_parameter("phase",Vector3(night,evening,dawn))
	fx.set_shader_parameter("direct",tint*Color.from_string(profile.light,Color.WHITE))
	fx.set_shader_parameter("ambient",Color.from_string(profile.ambient,Color.WHITE))
	fx.set_shader_parameter("grade",Vector4(profile.energy,profile.contrast,profile.saturation,profile.warmth)*.01)

func _process(delta: float) -> void:
	if playing:
		clock.advance_step(delta)
	if not active:
		return
	if playing and profile.weather==5:
		_update_weather(false)
	if climate!=target:
		elapsed += delta
		climate = start.lerp(target,smoothstep(0.,maxf(.01,profile.fade),elapsed))
	if playing or climate!=target or elapsed>0.:
		_illuminate()
		if climate==target:
			elapsed = 0.
	var dir := Vector2.from_angle(deg_to_rad(90.-profile.direction))
	var speed: float = profile.speed*.01
	breeze_time += delta*speed
	drift += dir*delta*speed
	fx.set_shader_parameter("travel",drift)
	fx.set_shader_parameter("weather",climate)
	fx.set_shader_parameter("bearing",dir)
	fx.set_shader_parameter("seconds",breeze_time)
	canopy.set_shader_parameter("wind",Vector2(dir.x,dir.y*.32)*profile.wind*.01)
	RenderingServer.global_shader_parameter_set(&"art02_breeze",Vector4(breeze_time,2.,center.x,center.y))
