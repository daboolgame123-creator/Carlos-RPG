extends RefCounted
## Shared two-phase commitment. Funding policy and execution effects
## belong to the caller; no extra timer or second attack state.
var family: StringName=&""

func reserve(id: StringName) -> void:
	family=id

func cancel() -> void:
	family=&""

func execute(id: StringName, spend: Callable) -> bool:
	if family==&"" or id!=family or not spend.is_valid(): return false
	# Clear before callback: a reentrant contact or a multi-hit event
	# cannot settle the same reservation twice.
	cancel()
	return bool(spend.call())

func capture() -> Dictionary:
	return {} if family==&"" else {"version":1,"family":family}

static func valid(data: Variant, armed_family: StringName, funded: bool) -> bool:
	return funded and armed_family!=&"" and data is Dictionary and data.size()==2 \
		and data.get("version") is int and data.version==1 \
		and data.get("family") is StringName and data.family==armed_family
