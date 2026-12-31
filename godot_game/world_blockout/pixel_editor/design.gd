extends RefCounted

const Plan = preload("../surface_plan.gd")
const Atmos = preload("sky.gd")
const Water = preload("water.gd")
const Terrain = preload("terrain.gd")
const Nature = preload("nature.gd")
const FILE := "res://world_blockout/pixel_editor/surface_design.json"
const SAMPLE := Vector2(28480, 37265)
const HISTORY_LIMIT := 40

var data := {"version": 1, "strokes": [], "zones": [], "items": []}
var path := FILE
var error := ""
var _revision := ""
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _saved: Dictionary

func read(source := FILE) -> bool:
	path = source
	if not FileAccess.file_exists(source):
		error = "ملف التصميم مفقود"
		return false
	var raw := FileAccess.get_file_as_string(source)
	var parsed = JSON.parse_string(raw)
	if not parsed is Dictionary or parsed.get("version") != 1:
		error = "تعذر قراءة إصدار التصميم"
		return false
	if not Atmos.valid(parsed.get("sky",{})):
		error = "بيانات الإضاءة أو الطقس غير صالحة"
		return false
	for key in ["regions","presets"]:
		var profiles: Dictionary = parsed.get("sky",{}).get(key,{})
		for id in profiles:
			profiles[id] = Atmos.DEFAULT.merged(profiles[id],true)
	if not Water.valid(parsed.get("waters",[])):
		error = "تعذّر قراءة بيانات المياه"
		return false
	if not Terrain.valid(parsed.get("terrain",{})):
		error = "تعذّر قراءة بيانات الارتفاع"
		return false
	for key in ["strokes", "items", "zones"]:
		if not parsed.get(key) is Array:
			error = "بيانات غير مكتملة"
			return false
	# Godot decodes all JSON numbers as doubles. Restore integer identities
	# so history, group membership and reloaded placements compare exactly.
	for zone in parsed.zones:
		zone.uid = int(zone.uid)
		zone.seed = int(zone.seed)
	for item in parsed.items:
		item.zone = int(item.zone)
	data = parsed
	_saved = data
	_revision = raw.sha256_text()
	_undo.clear()
	_redo.clear()
	error = ""
	return true

func changed() -> bool:
	return data != _saved

func save() -> bool:
	# Write one complete document, including cross-tile operations. Do not
	# replace a newer file written by another editor.
	var absolute := ProjectSettings.globalize_path(path)
	var temp := absolute + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		error = "تعذّرت الكتابة في مجلد التصميم"
		return false
	var encoded := JSON.stringify(data, "", true, true) + "\n"
	file.store_string(encoded)
	file.close()
	if FileAccess.get_file_as_string(temp) != encoded:
		DirAccess.remove_absolute(temp)
		error = "تعذر التحقق من النسخة المؤقتة"
		return false
	var lock := absolute + ".lock"
	if DirAccess.make_dir_absolute(lock) != OK:
		DirAccess.remove_absolute(temp)
		error = "الحفظ مشغول، تحقق من جلسات المحرر"
		return false
	var previous := FileAccess.get_file_as_string(path).sha256_text() if FileAccess.file_exists(path) else ""
	var ok := false
	if previous != _revision:
		error = "تغيّر الملف خارجيًا. راجع النسخة الأخرى قبل إعادة الفتح"
	elif DirAccess.rename_absolute(temp, absolute) != OK:
		error = "لم يكتمل الحفظ"
	else:
		_revision = encoded.sha256_text()
		_saved = data
		error = ""
		ok = true
	DirAccess.remove_absolute(lock)
	if not ok:
		DirAccess.remove_absolute(temp)
	return ok

func copy_for_edit() -> Dictionary:
	# Only sculpt() changes heights, by copying the affected blocks.
	var next := data.duplicate()
	for key in ["strokes","zones","items","presets"]:
		if next.has(key):
			next[key] = data[key].duplicate(true)
	return next

func apply(next: Dictionary) -> void:
	if next == data:
		return
	_undo.append(data)
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	data = next
	_redo.clear()

func history(forward: bool) -> bool:
	var source := _redo if forward else _undo
	if source.is_empty():
		return false
	var destination := _undo if forward else _redo
	destination.append(data)
	data = source.pop_back()
	return true

static func position(item: Dictionary) -> Vector2:
	return Vector2(item.x, item.y)

static func extent(record: Dictionary) -> Rect2:
	var rect := Rect2(Plan.point(record.points[0]), Vector2.ZERO)
	for pair in record.points:
		rect = rect.expand(Plan.point(pair))
	return rect.grow(record.radius + 26.0) if record.has("radius") else rect

static func paths(state: Dictionary) -> Array:
	return Nature.prepare_paths(state.strokes)

static func item_allowed(plan: RefCounted, state: Dictionary, item: Dictionary, point: Vector2, omit := -1) -> bool:
	if not Nature.allowed(plan, item.id, point) or Nature.on_path(point, paths(state), item.id):
		return false
	var footprint := Nature.footprint(item.id)
	if footprint == Vector2.ZERO:
		return true
	for index in state.items.size():
		if index == omit:
			continue
		var other: Dictionary = state.items[index]
		var other_size := Nature.footprint(other.id)
		if other_size != Vector2.ZERO and position(other).distance_to(point) < (footprint.length() + other_size.length()) * 0.5:
			return false
	return true

static func populate(plan: RefCounted, state: Dictionary, zone: Dictionary) -> void:
	state.items = state.items.filter(func(item): return item.pinned or item.zone != zone.uid)
	var settings := zone.duplicate()
	settings.paths = paths(state)
	var generated := Nature.generate_mix(plan, settings, state.items) if zone.preset == "custom" else Nature.generate(plan, settings, state.items)
	state.items.append_array(generated)

static func brush_changes(plan: RefCounted, state: Dictionary, trace: PackedVector2Array,
		settings: Dictionary, mode: int, radius: float) -> Dictionary:
	var changes := {"added": [], "removed": {}}
	if trace.is_empty() or settings.mix.is_empty():
		return changes
	if mode == 0:
		settings = settings.duplicate()
		var area := Rect2(trace[0], Vector2.ZERO)
		for point in trace:
			area = area.expand(point)
		area = area.grow(radius + 256.0)
		settings.paths = paths(state).filter(func(path): return path.bounds.intersects(area))
		changes.added = Nature.generate_mix(plan, settings, state.items, trace, radius)
		return changes
	var rect := Rect2(trace[0], Vector2.ZERO)
	for point in trace:
		rect = rect.expand(point)
	rect = rect.grow(radius + 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(settings.seed)
	for index in state.items.size():
		var item: Dictionary = state.items[index]
		var at := position(item)
		if item.pinned or not settings.mix.has(item.id) or not rect.has_point(at):
			continue
		var remove := mode == 2 or rng.randf() < float(settings.density)
		if remove and Nature.brush_hits(at, trace, radius):
			changes.removed[index] = true
	return changes

static func tile_index(state: Dictionary, field: RefCounted = null) -> Dictionary:
	var result := {}
	if field != null:
		var blocks: Dictionary = field.tile_blocks()
		for tile in blocks:
			result[tile] = {"strokes":[],"items":[],"blocks":blocks[tile]}
	for kind in ["strokes", "zones", "items"]:
		for record in state[kind]:
			if kind == "items":
				var key := Plan.tile_at(position(record))
				if not result.has(key):
					result[key] = {"strokes": [], "items": []}
				result[key].items.append(record)
				continue
			var rect := extent(record)
			var first := Plan.tile_at(rect.position)
			var last := Plan.tile_at(rect.end)
			for x in range(first.x, last.x + 1):
				for y in range(first.y, last.y + 1):
					var tile := Vector2i(x,y)
					if not result.has(tile):
						result[tile] = {"strokes": [], "items": []}
					if kind != "zones":
						result[tile][kind].append(record)
	return result
