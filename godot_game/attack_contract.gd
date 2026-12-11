extends RefCounted
## P6A: shared, stateless attack boundary contract.
## Existing weapon/creature clocks own state, aim, cost and presentation.
## No second timer, saved field, damage formula or animation controller.
const IDLE: StringName=&"idle"
const WINDUP: StringName=&"windup"
const EXECUTION: StringName=&"execution"
const RECOVERY: StringName=&"recovery"
const IMPACT: StringName=&"impact"

static func phase(windup_left: float,execution_left: float,recovery_left: float) -> StringName:
	# A moving committed execution takes precedence over the tell; native
	# ordinary attacks never have positive windup and execution together.
	if execution_left>0.0: return EXECUTION
	if windup_left>0.0: return WINDUP
	if recovery_left>0.0: return RECOVERY
	return IDLE

static func countdown(left: float,delta: float) -> float:
	return maxf(0.0,left-delta)

static func crosses_contact(before: float,after: float,boundary: float) -> bool:
	# Half-open interval (before, after]. Restoring exactly at a resolved
	# contact or advancing an already exhausted timer cannot repeat it.
	return before<boundary and after>=boundary

static func permits_interruption(current: StringName,permitted: StringName) -> bool:
	# The caller chooses its own policy and pays/validates its action.
	# Permission to interrupt never implies a refund or retroactive hit.
	return current!=IDLE and current==permitted
