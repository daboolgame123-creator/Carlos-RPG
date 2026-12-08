extends RefCounted
## Local preference, not a world/save extension. Digital actions include
## the two analog triggers, encoded separately from JoyButton indices.
const TRIGGER_BASE:=100
const ACTIONS: Array[StringName]=[&"attack",&"special",&"dodge",&"guard",&"run",&"interact",&"talk",&"equipment",&"atlas",&"previous_weapon",&"next_weapon",&"progression",&"mount",&"quick_menu"]
const DEFAULT: Dictionary={
	&"attack":JOY_BUTTON_RIGHT_SHOULDER,&"special":TRIGGER_BASE+JOY_AXIS_TRIGGER_RIGHT,
	&"dodge":TRIGGER_BASE+JOY_AXIS_TRIGGER_LEFT,&"guard":JOY_BUTTON_LEFT_SHOULDER,
	&"run":JOY_BUTTON_LEFT_STICK,&"interact":JOY_BUTTON_A,&"talk":JOY_BUTTON_X,
	&"equipment":JOY_BUTTON_Y,&"atlas":JOY_BUTTON_BACK,&"previous_weapon":JOY_BUTTON_DPAD_LEFT,
	&"next_weapon":JOY_BUTTON_DPAD_RIGHT,&"progression":JOY_BUTTON_DPAD_UP,
	&"mount":JOY_BUTTON_DPAD_DOWN,&"quick_menu":JOY_BUTTON_B,
}
const LABELS: Dictionary={
	JOY_BUTTON_A:"A",JOY_BUTTON_B:"B",JOY_BUTTON_X:"X",JOY_BUTTON_Y:"Y",
	JOY_BUTTON_LEFT_SHOULDER:"LB",JOY_BUTTON_RIGHT_SHOULDER:"RB",
	TRIGGER_BASE+JOY_AXIS_TRIGGER_LEFT:"LT",TRIGGER_BASE+JOY_AXIS_TRIGGER_RIGHT:"RT",
	JOY_BUTTON_LEFT_STICK:"L3",JOY_BUTTON_BACK:"View",
	JOY_BUTTON_DPAD_LEFT:"D-pad ←",JOY_BUTTON_DPAD_RIGHT:"D-pad →",
	JOY_BUTTON_DPAD_UP:"D-pad ↑",JOY_BUTTON_DPAD_DOWN:"D-pad ↓",
}
const TITLES: Dictionary={&"attack":"هجوم عادي",&"special":"قدرة السلاح",&"dodge":"مراوغة",&"guard":"صد بالسيف",&"run":"جري (استمرار)",&"interact":"تفاعل",&"talk":"حديث",&"equipment":"حقيبة",&"atlas":"أطلس",&"previous_weapon":"السلاح السابق",&"next_weapon":"السلاح التالي",&"progression":"تطور الشخصية",&"mount":"الحصان",&"quick_menu":"قائمة الأدوات"}
const VERSION:=1
const PATH:="user://controller.cfg"

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size()!=ACTIONS.size(): return false
	var used: Dictionary={}
	for action in ACTIONS:
		if not data.has(action) or typeof(data[action])!=TYPE_INT: return false
		var code: int=data[action]
		if not LABELS.has(code) or used.has(code): return false
		used[code]=true
	return true

static func action_for(data: Dictionary,code: int) -> StringName:
	for action in ACTIONS:
		if data.get(action,-1)==code: return action
	return &""

static func label_for(data: Dictionary,action: StringName) -> String:
	return LABELS.get(data.get(action,DEFAULT.get(action,-1)),"?")

static func swapped(data: Dictionary,action: StringName,code: int) -> Dictionary:
	if not valid(data) or not DEFAULT.has(action) or not LABELS.has(code): return {}
	var result:=data.duplicate()
	var other:=action_for(data,code)
	if other==&"": return {}
	var previous: int=result[action]
	result[action]=code
	result[other]=previous
	return result

static func defaults(ok:=true) -> Dictionary:
	return {"ok":ok,"bindings":DEFAULT.duplicate(),"movement_facing":false,"aim_assist":false}

static func read(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path): return defaults()
	var config:=ConfigFile.new()
	if config.load(path)!=OK or config.get_value("controller","version",-1)!=VERSION:
		return defaults(false)
	var data: Variant=config.get_value("controller","bindings",{})
	# Optional v1 keys; legacy controller files retain their mapping.
	var movement: Variant=config.get_value("controller","movement_facing",false)
	var assist: Variant=config.get_value("controller","aim_assist",false)
	if not valid(data) or typeof(movement)!=TYPE_BOOL or typeof(assist)!=TYPE_BOOL: return defaults(false)
	return {"ok":true,"bindings":data.duplicate(),"movement_facing":movement,"aim_assist":assist}

static func write(path: String,data: Dictionary,movement_facing:=false,aim_assist:=false) -> bool:
	if not valid(data): return false
	# Empty path is deliberately in-memory only (isolated tests).
	if path.is_empty(): return true
	var config:=ConfigFile.new()
	config.set_value("controller","version",VERSION)
	config.set_value("controller","bindings",data)
	config.set_value("controller","movement_facing",movement_facing)
	config.set_value("controller","aim_assist",aim_assist)
	var temp:=path+".tmp"
	if config.save(temp)!=OK: return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))!=OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		return false
	return true
