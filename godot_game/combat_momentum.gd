extends RefCounted
## Shared combat meter; session boot selects its default. Ordinary committed attacks award at
## most once, on actual HP loss. No timer fills or decays this pool.
const MAX_POINTS:=100
const WEIGHTS: Dictionary={&"sword":15,&"axe":28,&"spear":20,&"bow":18,&"dagger":8}
var enabled:=false
var points:=0

func set_enabled(value: bool) -> void:
	if value==enabled: return
	enabled=value
	points=0

func ready() -> bool:
	return enabled and points>=MAX_POINTS

func award(family: StringName) -> void:
	if enabled:
		points=mini(MAX_POINTS,points+int(WEIGHTS.get(family,0)))

func consume() -> bool:
	if not ready(): return false
	points=0
	return true

func capture() -> Dictionary:
	return {"version":1,"points":points} if enabled else {}

static func valid(data: Variant) -> bool:
	return data is Dictionary and data.size()==2 and typeof(data.get("version"))==TYPE_INT and data.version==1 and typeof(data.get("points"))==TYPE_INT and data.points>=0 and data.points<=MAX_POINTS

func restore(data: Dictionary, default_enabled:=false) -> void:
	var stored:=not data.is_empty() and valid(data)
	enabled=stored or (data.is_empty() and default_enabled)
	points=int(data.points) if stored else 0
