extends RefCounted
## Optional view preference, deliberately outside Game/Snapshot. Profiles
## control purely decorative layers (including the cave veil/backing), not light used for telegraph legibility,
## AI, movement, timings, occlusion, view bounds or the world clock.
const FILE := "user://slice-graphics.cfg"
const LOW := 0
const BALANCED := 1
const FULL := 2
const NAMES := ["خفيفة", "متوازنة", "كاملة"]

static func normalize(value: Variant) -> int:
	if value is int and value >= LOW and value <= FULL: return value
	return FULL

static func read(path := FILE) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK: return FULL
	return normalize(cfg.get_value("presentation","detail",FULL))

static func write(value: int, path := FILE) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("presentation","detail",normalize(value))
	return cfg.save(path)
