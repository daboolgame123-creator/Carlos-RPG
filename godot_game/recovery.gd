extends RefCounted

const QUIET := 8.0
const INTERVAL := 10.0
var state := {"version": 1, "quiet": 0.0, "elapsed": 0.0}

func interrupt(_amount := 0) -> void:
	state.quiet = 0.0
	state.elapsed = 0.0

func advance(player, delta: float, threatened: bool) -> bool:
	if threatened or player.hp <= 0:
		interrupt()
		return false
	var peaceful := maxf(0.0, delta - maxf(0.0, QUIET - state.quiet))
	state.quiet = minf(QUIET, state.quiet + delta)
	if player.hp >= player.max_hp:
		state.elapsed = 0.0
		return false
	state.elapsed += peaceful
	var restored := false
	while state.elapsed + 0.0000001 >= INTERVAL:
		state.elapsed = maxf(0.0, state.elapsed - INTERVAL)
		player.hp = mini(player.max_hp, player.hp + 1)
		restored = true
		if player.hp == player.max_hp:
			state.elapsed = 0.0
			break
	return restored

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.size() != 3 or data.get("version") != 1: return false
	for key in ["quiet", "elapsed"]:
		if not data.get(key) is float and not data.get(key) is int: return false
		if not is_finite(float(data[key])) or data[key] < 0.0: return false
	return data.quiet <= QUIET and data.elapsed < INTERVAL and (data.quiet == QUIET or data.elapsed == 0.0)
