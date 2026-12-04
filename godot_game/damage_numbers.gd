extends Node2D

# Presentation only: fed once by an actual health subtraction, never by a hit
# prediction or snapshot restore. Bounded even during sustained combat.
const LIMIT := 12
const LIFETIME := 0.85
var entries: Array[Dictionary] = []
var incoming := false

func add_damage(amount: int) -> void:
	if amount <= 0: return
	if entries.size() >= LIMIT: entries.pop_front()
	entries.append({"amount": amount, "age": 0.0, "x": float((entries.size() % 3) - 1) * 9.0})
	set_process(true)
	queue_redraw()

func _ready() -> void:
	z_index = 100
	set_process(not entries.is_empty())

func _process(delta: float) -> void:
	for index in range(entries.size() - 1, -1, -1):
		entries[index].age += delta
		if entries[index].age >= LIFETIME: entries.remove_at(index)
	queue_redraw()
	if entries.is_empty(): set_process(false)

func _draw() -> void:
	var font := ThemeDB.fallback_font
	for entry in entries:
		var point := Vector2(entry.x - 3.0, -37.0 - entry.age * 22.0)
		var color := Color("#ff8c77") if incoming else Color("#ffe6a3")
		color.a = minf(1.0, (LIFETIME - entry.age) * 4.0)
		draw_string_outline(font, point, str(entry.amount), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0.08, 0.08, 0.08, color.a))
		draw_string(font, point, str(entry.amount), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
