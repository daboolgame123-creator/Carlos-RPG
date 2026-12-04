extends RefCounted

const QUIET := 5.0
const INTERVAL := 4.0
var state := {"version": 2, "quiet": 0.0, "elapsed": 0.0, "started": false}

static func upgrade_save(data: Dictionary) -> Dictionary:
	# An older 18/10 timer never becomes a retroactive health award.
	return {"version": 2, "quiet": 0.0, "elapsed": 0.0, "started": false} if data.version == 1 else data.duplicate()

func interrupt(_amount := 0) -> void:
	state.quiet = 0.0
	state.elapsed = 0.0
	state.started = false

func advance(player, delta: float, threatened: bool) -> bool:
	if threatened or player.hp <= 0:
		interrupt()
		return false
	var peaceful := maxf(0.0, delta - maxf(0.0, QUIET - state.quiet))
	state.quiet = minf(QUIET, state.quiet + delta)
	if player.hp >= player.max_hp:
		state.elapsed = 0.0
		return false
	var restored := false
	if not state.started and state.quiet + 0.0000001 >= QUIET:
		state.quiet = QUIET
		state.started = true
		player.hp = mini(player.max_hp, player.hp + 1)
		restored = true
	state.elapsed += peaceful
	while state.elapsed + 0.0000001 >= INTERVAL:
		state.elapsed = maxf(0.0, state.elapsed - INTERVAL)
		player.hp = mini(player.max_hp, player.hp + 1)
		restored = true
		if player.hp == player.max_hp:
			state.elapsed = 0.0
			break
	return restored

static func validate(data: Variant) -> bool:
	if not data is Dictionary or data.get("version") not in [1,2]: return false
	if data.size() != (3 if data.version == 1 else 4): return false
	for key in ["quiet", "elapsed"]:
		if not data.get(key) is float and not data.get(key) is int: return false
		if not is_finite(float(data[key])) or data[key] < 0.0: return false
	if data.version == 1: return data.quiet <= 8.0 and data.elapsed < 10.0 and (data.quiet == 8.0 or data.elapsed == 0.0)
	if not data.get("started") is bool: return false
	return data.quiet <= QUIET and data.elapsed < INTERVAL and (data.quiet == QUIET or not data.started) \
		and (data.started or data.elapsed == 0.0)
