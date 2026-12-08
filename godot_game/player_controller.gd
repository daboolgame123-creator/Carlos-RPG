extends RefCounted
## Single local player using normalized Xbox/SDL events. No InputMap
## mutation or synthetic keyboard events; UI and gameplay stay separate.
const Bindings=preload("res://controller_bindings.gd")
var bindings: Dictionary=Bindings.DEFAULT.duplicate()
var movement_facing:=false
var aim_assist:=false
const DEADZONE:=0.22
const TRIGGER_ON:=0.55
const TRIGGER_OFF:=0.35
const MENU_STICK_ON:=0.65
const MENU_STICK_OFF:=0.35
var device:=-1
var using_pad:=false
var left_raw:=Vector2.ZERO
var right_raw:=Vector2.ZERO
var left_blocked:=false
var right_blocked:=false
var guard_held:=false
var run_held:=false
var _buttons: Dictionary={}
var _triggers: Dictionary={}
var _menu_latches: Dictionary={0:false,1:false}

static func radial(raw: Vector2) -> Vector2:
	if not raw.is_finite(): return Vector2.ZERO
	var magnitude:=raw.length()
	if magnitude<=DEADZONE: return Vector2.ZERO
	return raw.normalized()*clampf((magnitude-DEADZONE)/(1.0-DEADZONE),0.0,1.0)

func movement() -> Vector2:
	return radial(left_raw) if using_pad and not left_blocked else Vector2.ZERO

func aim() -> Vector2:
	if not using_pad: return Vector2.ZERO
	var right:=radial(right_raw) if not right_blocked else Vector2.ZERO
	if not right.is_zero_approx(): return right.normalized()
	# Optional movement-facing; deliberate right-stick tilt still wins.
	return movement().normalized() if movement_facing else Vector2.ZERO

func set_aim_options(movement_mode: bool,assist: bool) -> void:
	suspend()
	movement_facing=movement_mode
	aim_assist=assist

func suspend() -> void:
	left_blocked=not radial(left_raw).is_zero_approx()
	right_blocked=not radial(right_raw).is_zero_approx()
	guard_held=false
	run_held=false

func use_keyboard() -> void:
	suspend()
	using_pad=false

func disconnected(id: int) -> bool:
	if device!=id: return false
	device=-1
	using_pad=false
	left_raw=Vector2.ZERO
	right_raw=Vector2.ZERO
	left_blocked=false
	right_blocked=false
	guard_held=false
	run_held=false
	_buttons.clear()
	_triggers.clear()
	_menu_latches={0:false,1:false}
	return true

func set_bindings(data: Dictionary) -> bool:
	if not Bindings.valid(data): return false
	suspend()
	bindings=data.duplicate()
	return true

func _release(code: int) -> void:
	var action:=Bindings.action_for(bindings,code)
	if action==&"guard": guard_held=false
	if action==&"run": run_held=false

func _press(code: int) -> StringName:
	var action:=Bindings.action_for(bindings,code)
	if action==&"guard": guard_held=true
	if action==&"run":
		run_held=true
		return &""
	return action

func observe(event: InputEvent,gameplay: bool) -> StringName:
	if not (event is InputEventJoypadMotion or event is InputEventJoypadButton): return &""
	if device!=-1 and event.device!=device: return &""
	if event is InputEventJoypadMotion:
		if not is_finite(event.axis_value): return &""
		var value:=clampf(event.axis_value,-1.0,1.0)
		var axis: int=event.axis
		if axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y,JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y,JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]: return &""
		if device==-1:
			if absf(value)<=DEADZONE: return &""
			device=event.device
		if axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
			var down: bool=_triggers.get(axis,false)
			if down and value<=TRIGGER_OFF:
				_triggers[axis]=false
				_release(Bindings.TRIGGER_BASE+axis)
			if not down and value>=TRIGGER_ON:
				_triggers[axis]=true
				using_pad=true
				if gameplay: return _press(Bindings.TRIGGER_BASE+axis)
			return &""
		match axis:
			JOY_AXIS_LEFT_X: left_raw.x=value
			JOY_AXIS_LEFT_Y: left_raw.y=value
			JOY_AXIS_RIGHT_X: right_raw.x=value
			JOY_AXIS_RIGHT_Y: right_raw.y=value
		if radial(left_raw).is_zero_approx(): left_blocked=false
		if radial(right_raw).is_zero_approx(): right_blocked=false
		var stick:=0 if axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y] else 1
		var raw:=left_raw if stick==0 else right_raw
		var blocked:=left_blocked if stick==0 else right_blocked
		var magnitude:=raw.length()
		if magnitude<=MENU_STICK_OFF: _menu_latches[stick]=false
		if gameplay:
			# An already held gameplay stick must return to neutral
			# before it can navigate the next panel.
			if magnitude>MENU_STICK_OFF: _menu_latches[stick]=true
			if not radial(raw).is_zero_approx() and not blocked: using_pad=true
		else:
			if magnitude>=MENU_STICK_ON and not _menu_latches[stick]:
				_menu_latches[stick]=true
				using_pad=true
				if absf(raw.x)>=absf(raw.y): return &"menu_right" if raw.x>0.0 else &"menu_left"
				return &"menu_down" if raw.y>0.0 else &"menu_up"
		return &""
	if device==-1:
		if not event.pressed: return &""
		device=event.device
	var button: int=event.button_index
	var down: bool=_buttons.get(button,false)
	_buttons[button]=event.pressed
	if not event.pressed:
		_release(button)
		return &""
	if down: return &""
	using_pad=true
	if button==JOY_BUTTON_START: return &"dismiss"
	if not gameplay:
		match button:
			JOY_BUTTON_B: return &"back"
			JOY_BUTTON_A: return &"menu_confirm"
			JOY_BUTTON_DPAD_LEFT: return &"menu_left"
			JOY_BUTTON_DPAD_RIGHT: return &"menu_right"
			JOY_BUTTON_DPAD_UP: return &"menu_up"
			JOY_BUTTON_DPAD_DOWN: return &"menu_down"
		return &""
	return _press(button)
