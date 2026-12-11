extends RefCounted
## A profile ID identifies a world, never a display name. The legacy slot has
## a reserved ID so importing is idempotent, even after interruption.
const Store = preload("res://save_store.gd")
const LEGACY := "legacy-world"
const ROOT := "user://saves/characters"

static func valid_id(id: String) -> bool:
	return id == LEGACY or (id.length() == 32 and id == id.to_lower() and id.is_valid_hex_number(false))

static func path_for(id: String, root := ROOT) -> String:
	if not valid_id(id): return ""
	return root.path_join(id)

static func new_id(root := ROOT) -> String:
	for attempt in 4:
		var id := Crypto.new().generate_random_bytes(16).hex_encode()
		if valid_id(id) and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path_for(id, root))):
			return id
	return ""

static func legacy_available() -> bool:
	var path := ProjectSettings.globalize_path(path_for(LEGACY))
	var parent := DirAccess.open(ProjectSettings.globalize_path(ROOT))
	if parent != null and parent.is_link(LEGACY): return false
	for filename in [Store.PRIMARY, Store.BACKUP]:
		# A broken published file is still a publication. Do not silently
		# roll its world back by re-importing the original.
		if FileAccess.file_exists(path.path_join(filename)): return false
		var dir := DirAccess.open(path)
		if dir != null and dir.is_link(filename): return false
	return true

static func entries(root := ROOT) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var directory := DirAccess.open(root)
	if directory == null: return result
	for id in directory.get_directories():
		if not valid_id(id) or directory.is_link(id): continue
		var slot := Store.new(Callable(), path_for(id, root))
		if not slot.has_save(): continue
		var result_read := slot.read()
		var display := "حفظ تالف"
		if result_read.ok:
			var ext: Variant = result_read.state.get("extensions", {})
			var progression: Variant = ext.get(&"progression", {}) if ext is Dictionary else {}
			if progression is Dictionary and progression.get("name") is String:
				display = progression.name
			else:
				display = "كارلوس"
		result.append({"id": id, "label": "%s · %s" % [display, id.left(8)]})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	return result
