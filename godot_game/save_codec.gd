extends RefCounted

# Versioned plain-Variant data only. No object/resource deserializer is used.
const FORMAT_VERSION := 1
const LEGACY_RULES := &"CARLOS_GODOT_05"
const SOUL_RULES := &"CARLOS_GODOT_06"
const LEGACY_VERSION := 5
const RULES_VERSION := 6
const LEGACY_MAGIC := "CARLOS05"
const MAGIC := "CARLOS06"
const HEADER_SIZE := 52
const MAX_PAYLOAD := 2097152
const MAX_ITEMS := 100000
const MAX_DEPTH := 24

static func encode(state: Dictionary) -> Dictionary:
	var checked := check_plain(state)
	if not checked.ok:
		return checked
	var payload := var_to_bytes(state)
	if payload.is_empty() or payload.size() > MAX_PAYLOAD:
		return _failure("SAVE_SIZE_LIMIT")
	var modern: bool = state.get("rules") == SOUL_RULES
	var magic := MAGIC if modern else LEGACY_MAGIC
	var result := PackedByteArray()
	result.resize(HEADER_SIZE)
	for index in 8:
		result[index] = magic.unicode_at(index)
	result.encode_u32(8, FORMAT_VERSION)
	result.encode_u32(12, RULES_VERSION if modern else LEGACY_VERSION)
	result.encode_u32(16, payload.size())
	var digest := _digest(payload)
	for index in 32:
		result[20 + index] = digest[index]
	result.append_array(payload)
	return {"ok": true, "error": "", "bytes": result}

static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < HEADER_SIZE or bytes.size() > HEADER_SIZE + MAX_PAYLOAD:
		return _failure("SAVE_LENGTH_INVALID")
	var magic := bytes.slice(0, 8).get_string_from_ascii()
	if magic not in [MAGIC, LEGACY_MAGIC]:
		return _failure("SAVE_VERSION_UNSUPPORTED" if magic.begins_with("CARLOS") else "SAVE_MAGIC_INVALID")
	var modern := magic == MAGIC
	if bytes.decode_u32(8) != FORMAT_VERSION or bytes.decode_u32(12) != (RULES_VERSION if modern else LEGACY_VERSION):
		return _failure("SAVE_VERSION_UNSUPPORTED")
	var length := bytes.decode_u32(16)
	if length <= 0 or length > MAX_PAYLOAD or bytes.size() != HEADER_SIZE + length:
		return _failure("SAVE_LENGTH_INVALID")
	var payload := bytes.slice(HEADER_SIZE)
	if _digest(payload) != bytes.slice(20, HEADER_SIZE):
		return _failure("SAVE_CHECKSUM_INVALID")
	# bytes_to_var cannot construct encoded Objects. The *_with_objects API
	# must never be substituted here, even for files with a valid checksum.
	var decoded: Variant = bytes_to_var(payload)
	if not decoded is Dictionary:
		return _failure("SAVE_ROOT_INVALID")
	if modern and decoded.get("rules") != SOUL_RULES or not modern and decoded.get("rules") == SOUL_RULES:
		return _failure("SAVE_VERSION_UNSUPPORTED")
	var checked := check_plain(decoded)
	if not checked.ok:
		return checked
	return {"ok": true, "error": "", "state": decoded}

static func check_plain(value: Variant) -> Dictionary:
	var budget := [MAX_ITEMS]
	return {"ok": true, "error": ""} if _plain(value, 0, budget) else _failure("SAVE_DATA_INVALID")

static func _plain(value: Variant, depth: int, budget: Array) -> bool:
	budget[0] -= 1
	if depth > MAX_DEPTH or budget[0] < 0:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT:
			return true
		TYPE_FLOAT:
			return is_finite(value)
		TYPE_STRING, TYPE_STRING_NAME:
			return String(value).length() <= 8192
		TYPE_VECTOR2:
			return value.is_finite()
		TYPE_ARRAY:
			if value.size() > MAX_ITEMS:
				return false
			for item in value:
				if not _plain(item, depth + 1, budget):
					return false
			return true
		TYPE_DICTIONARY:
			if value.size() > MAX_ITEMS:
				return false
			for key in value:
				if typeof(key) not in [TYPE_STRING, TYPE_STRING_NAME, TYPE_INT] \
					or not _plain(key, depth + 1, budget) or not _plain(value[key], depth + 1, budget):
					return false
			return true
		TYPE_PACKED_VECTOR2_ARRAY:
			if value.size() > 256:
				return false
			for point in value:
				if not point.is_finite():
					return false
			return true
	return false

static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish()

static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "error": reason}
