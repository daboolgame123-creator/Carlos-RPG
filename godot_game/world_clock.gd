extends Node

const SECONDS_PER_HOUR := 20.0

var hours := 7.7
var managed := false
var rate := 1
var day: int:
	get:
		return floori(hours / 24.0) + 1
var hour: float:
	get:
		return fposmod(hours, 24.0)

func _process(delta: float) -> void:
	if not managed: hours += delta / SECONDS_PER_HOUR

func advance_step(delta: float) -> void:
	hours += delta / SECONDS_PER_HOUR

func display_time() -> String:
	var minute := floori(hour * 60.0)
	@warning_ignore("integer_division")
	return "%02d:%02d" % [minute / 60, minute % 60]

func daylight(at_hours := INF) -> Color:
	var night := Color(0.49, 0.56, 0.78)
	var dusk := Color(0.88, 0.72, 0.64)
	var local := fposmod(at_hours, 24.0) if is_finite(at_hours) else hour
	if local >= 7.0 and local < 17.0:
		return Color.WHITE
	if local >= 17.0 and local < 19.0:
		return Color.WHITE.lerp(dusk, (local - 17.0) / 2.0)
	if local >= 19.0 and local < 21.0:
		return dusk.lerp(night, (local - 19.0) / 2.0)
	if local >= 5.0 and local < 7.0:
		return night.lerp(Color.WHITE, (local - 5.0) / 2.0)
	return night
