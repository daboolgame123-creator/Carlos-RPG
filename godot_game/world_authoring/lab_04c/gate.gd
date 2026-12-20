@tool
extends Node2D
## View-projected hinges and the central passage. The posts stay fixed.

@export var passage_half_width := 24.0
var opened := false
var moving := false

func toggle(foot: Vector2) -> bool:
	if Engine.is_editor_hint() or moving:
		return false
	var local_foot := to_local(foot)
	if opened and Rect2(-passage_half_width-9,-11,passage_half_width*2+18,22).has_point(local_foot):
		return false
	opened = not opened
	moving = true
	var barrier := $Barrier/Footprint as CollisionShape2D
	if not opened:
		barrier.set_deferred("disabled",false)
	var amount := 0.16 if opened else 1.0
	var sweep := -8.0 if opened else 0.0
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	for leaf in [$Left,$Right]:
		tween.tween_property(leaf,"scale:x",amount,.28)
		tween.tween_property(leaf,"position:y",sweep,.28)
	await tween.finished
	if opened:
		barrier.set_deferred("disabled",true)
	moving = false
	return true
