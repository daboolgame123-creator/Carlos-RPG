extends "res://presentation/depth_cover.gd"
## Origin = centre of the front wall at ground level. Keep it on the actor Y-sort plane.

func _ready() -> void:
	configure_sprite($Art, $Art.get_rect())
	# No custom shader needed between occlusions.
	idle_ink = ink.duplicate()
	set_idle_static(true)

func advance_subjects(subjects: Array, delta: float) -> void:
	super.advance_subjects(subjects, delta)
	if not $Windows.visible: return
	# Attenuate lit panes as well as the facade if a player is behind them.
	var visibility := 1.0
	var bounds: Rect2 = $Windows.get_rect()
	for slot: Dictionary in slots.values():
		var point: Vector2 = slot.center.clamp(bounds.position, bounds.end)
		visibility = minf(visibility, alpha_at(point))
	$Windows.self_modulate.a = visibility

func set_daylight(light: Color) -> void:
	var dark := 1.0 - smoothstep(0.49, 0.80, light.r)
	$Windows.visible = dark > 0.0
	$Windows.modulate.a = dark * 0.91
	$CastShadow.modulate.a = 1.0 - dark * 0.55
