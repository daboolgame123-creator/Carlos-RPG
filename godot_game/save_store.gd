extends RefCounted

const Codec = preload("res://save_codec.gd")
const SURFACE_BLOCKOUT_DIRECTORY := "user://saves/surface-blockout"
const PRIMARY := "world.carlos"
const BACKUP := "world.backup.carlos"

const LEGACY_STAGE := "world.legacy.pending.carlos"

var _validate: Callable
var _directory := ""
var _path_error := ""
# Tests may interrupt publication at these named boundaries. This instance
# field never comes from a save file and is empty in the application.
var test_fail_at := &""

func _init(validator: Callable = Callable(), directory := "user://saves") -> void:
	_validate = validator
	var simplified := directory.replace("\\", "/").simplify_path().trim_suffix("/")
	if directory != simplified or not (simplified in ["user://saves", SURFACE_BLOCKOUT_DIRECTORY] or simplified.begins_with("user://saves/tests/") or _is_profile_path(simplified) or _is_world_path(simplified)):
		_path_error = "SAVE_DIRECTORY_REFUSED"
		return
	_directory = ProjectSettings.globalize_path(simplified)

static func world_directory(world_id: StringName) -> String:
	var name := String(world_id)
	if not name.is_valid_identifier() or name != name.to_lower(): return ""
	return "user://saves/worlds".path_join(name)

static func _is_world_path(path: String) -> bool:
	return path.begins_with("user://saves/worlds/") and path == world_directory(StringName(path.get_file()))

static func _is_profile_path(path: String) -> bool:
	if not path.begins_with("user://saves/characters/"): return false
	var id := path.get_file()
	return path.get_base_dir() == "user://saves/characters" and (id == "legacy-world" or (id.length() == 32 and id == id.to_lower() and id.is_valid_hex_number(false)))

func _linked(path: String) -> bool:
	var parent := DirAccess.open(path.get_base_dir())
	return parent != null and parent.is_link(path.get_file())

func _safe_paths() -> bool:
	if not _path_error.is_empty(): return false
	# Reject linked containers as well as linked primary, backup and staging
	# files. These are local save safeguards, not a concurrent hostile-FS sandbox.
	var user_root := ProjectSettings.globalize_path("user://").trim_suffix("/")
	var dir := _directory
	while dir != user_root and dir.begins_with(user_root + "/"):
		if _linked(dir): return false
		dir = dir.get_base_dir()
	if dir != user_root: return false
	for name in [PRIMARY, BACKUP, "world.pending.carlos", "world.backup.pending.carlos", LEGACY_STAGE]:
		if _linked(_file(name)): return false
	return true

func has_primary() -> bool:
	return _safe_paths() and FileAccess.file_exists(_file(PRIMARY))

func has_backup() -> bool:
	return _safe_paths() and FileAccess.file_exists(_file(BACKUP))

func has_save() -> bool:
	return has_primary() or has_backup()

func read(prefer_backup := false) -> Dictionary:
	if not _safe_paths():
		return _failure("SAVE_DIRECTORY_REFUSED")
	var names := [BACKUP, PRIMARY] if prefer_backup else [PRIMARY, BACKUP]
	var errors: Array[String] = []
	for name in names:
		var loaded := _read_file(_file(name))
		if loaded.ok:
			loaded.source = name
			loaded.recovered = name == BACKUP
			return loaded
		if loaded.error == "SAVE_VERSION_UNSUPPORTED": return loaded
		errors.append("%s:%s" % [name, loaded.error])
	return _failure("SAVE_UNAVAILABLE " + "; ".join(errors))

func write(state: Dictionary) -> Dictionary:
	if not _safe_paths():
		return _failure("SAVE_DIRECTORY_REFUSED")
	var valid := _semantic(state)
	if not valid.ok:
		return valid
	var encoded := Codec.encode(state)
	if not encoded.ok:
		return encoded
	var error := DirAccess.make_dir_recursive_absolute(_directory)
	if error != OK:
		return _failure("SAVE_DIRECTORY_WRITE_FAILED:%d" % error)
	var old := _read_file(_file(PRIMARY))
	if old.error == "SAVE_VERSION_UNSUPPORTED": return old
	if state.get("rules") == Codec.SOUL_RULES:
		var source := old if old.ok else _read_file(_file(BACKUP))
		if source.error == "SAVE_VERSION_UNSUPPORTED": return source
		if source.ok and source.state.get("rules") == Codec.LEGACY_RULES:
			var archived := _archive_legacy(source.bytes)
			if not archived.ok: return archived
	var temporary := _file("world.pending.carlos")
	var backup_temporary := _file("world.backup.pending.carlos")
	var staged := _write_file(temporary, encoded.bytes)
	if not staged.ok:
		return staged
	if test_fail_at == &"after_stage":
		return _failure("SAVE_TEST_INTERRUPTED_AFTER_STAGE")
	var verified := _read_file(temporary)
	if not verified.ok:
		return _failure("SAVE_STAGE_VERIFY_FAILED:" + verified.error)
	# Only a semantically verified old primary may replace the last good
	# backup. A broken primary never destroys a usable recovery file.
	if old.ok:
		var copied := _write_file(backup_temporary, old.bytes)
		if not copied.ok: return copied
		var backup_checked := _read_file(backup_temporary)
		if not backup_checked.ok: return _failure("SAVE_BACKUP_VERIFY_FAILED")
		error = DirAccess.rename_absolute(backup_temporary, _file(BACKUP))
		if error != OK: return _failure("SAVE_BACKUP_PUBLISH_FAILED:%d" % error)
	if test_fail_at == &"before_publish":
		return _failure("SAVE_TEST_INTERRUPTED_BEFORE_PUBLISH")
	# Same-directory replacement leaves either the old file or the complete,
	# verified new file. The backup remains separate throughout publication.
	error = DirAccess.rename_absolute(temporary, _file(PRIMARY))
	if error != OK:
		return _failure("SAVE_PUBLISH_FAILED:%d" % error)
	return {"ok": true, "error": "", "path": _file(PRIMARY), "bytes": encoded.bytes.size()}

func _archive_legacy(bytes: PackedByteArray) -> Dictionary:
	var name := "world.legacy.%s.carlos" % Codec._digest(bytes).hex_encode()
	var target := _file(name)
	if _linked(target): return _failure("SAVE_LEGACY_ARCHIVE_REFUSED")
	if FileAccess.file_exists(target):
		var previous := _read_file(target)
		return {"ok": true} if previous.ok and previous.bytes == bytes else _failure("SAVE_LEGACY_ARCHIVE_INVALID")
	var stage := _file(LEGACY_STAGE)
	var written := _write_file(stage, bytes)
	if not written.ok: return written
	var copy := _read_file(stage)
	if not copy.ok or copy.bytes != bytes: return _failure("SAVE_LEGACY_ARCHIVE_INVALID")
	var error := DirAccess.rename_absolute(stage, target)
	return {"ok": true} if error == OK else _failure("SAVE_LEGACY_ARCHIVE_PUBLISH_FAILED:%d" % error)

func _read_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failure("SAVE_NOT_READABLE")
	var length := file.get_length()
	if length < Codec.HEADER_SIZE or length > Codec.HEADER_SIZE + Codec.MAX_PAYLOAD:
		file.close()
		return _failure("SAVE_LENGTH_INVALID")
	var bytes := file.get_buffer(length)
	file.close()
	var decoded := Codec.decode(bytes)
	if not decoded.ok:
		return decoded
	var checked := _semantic(decoded.state)
	if not checked.ok:
		return checked
	decoded.bytes = bytes
	return decoded

func _semantic(state: Dictionary) -> Dictionary:
	var plain := Codec.check_plain(state)
	if not plain.ok:
		return plain
	if _validate.is_valid():
		var result: Variant = _validate.call(state)
		if result is Dictionary and result.get("ok", false):
			return {"ok": true, "error": ""}
		return _failure(result.get("error", "SAVE_SEMANTICS_INVALID") if result is Dictionary else "SAVE_VALIDATOR_INVALID")
	return {"ok": true, "error": ""}

func _write_file(path: String, bytes: PackedByteArray) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _failure("SAVE_FILE_WRITE_FAILED")
	file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	return {"ok": true, "error": ""} if error == OK else _failure("SAVE_FILE_WRITE_FAILED:%d" % error)

func _file(name: String) -> String:
	return _directory.path_join(name)

func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
