extends Node2D

const Resident = preload("res://resident.gd")
const Definition = preload("res://residents/resident_definition.gd")
const WaterArt = preload("res://presentation/art01_water.gd")
const Routes = preload("res://horse_routes.gd")

const CREEK := [Vector2(0, 380), preload("res://assets/regions/west_creek_flow.png"), Vector2.ZERO, true]
const SPRING := [Vector2(161, 127), preload("res://assets/regions/west_spring_flow.png"), Vector2(24, 17), false]

var buildings: Array[Node2D] = []
var residents: Array[Resident] = []
var waters: Array[WaterArt] = []
var _actors: Node2D

func configure(patch: Node2D, actors: Node2D) -> void:
	_actors = actors
	for site in [CREEK, SPRING]:
		var water := WaterArt.new()
		add_child(water)
		water.configure_surface(site[0], null, site[1], site[2], site[3])
		waters.append(water)
	var mill: Marker2D
	var home: Marker2D
	for prop in patch.get_node("Props").get_children():
		if prop.has_method("present") or prop.has_method("set_daylight"):
			buildings.append(prop)
		if mill == null and prop.is_in_group("central_west_mill"):
			mill = prop.get_node("Door")
		if home == null and prop.is_in_group("central_west_home"):
			home = prop.get_node("Door")
	if mill == null:
		return
	var routes := Routes.new()
	if home != null:
		_add_resident(routes, &"west_miller", "الطحان", home.global_position, mill.global_position, 6.8, 18.5, "#82644b", "#d5b27d")
	_add_resident(routes, &"west_farmer", "مزارعة", to_global(Vector2(748, 266)), mill.global_position + Vector2(9, -7), 9.2, 10.3, "#716d4a", "#ceb265")
	_add_resident(routes, &"west_farmer_south", "مزارع", to_global(Vector2(830, 363)), mill.global_position + Vector2(19, -3), 15.0, 16.0, "#655949", "#bd9667")

func _add_resident(routes: Routes, id: StringName, title: String, from: Vector2, to: Vector2,
		start: float, end: float, cloth: String, trim: String) -> void:
	var route := routes.path(from, to)
	if route.size() < 2:
		return
	var data := Definition.new()
	data.id = id
	data.title = title
	data.region = &"central_west"
	data.route = route
	data.start_hour = start
	data.end_hour = end
	data.tint = Color(cloth)
	data.trim = Color(trim)
	var resident := Resident.new()
	resident.configure(data)
	add_child(resident)
	residents.append(resident)

func advance(hour: float, day: int, delta: float) -> void:
	for resident in residents:
		var slot := resident.definition
		var working: bool = hour >= slot.start_hour and hour < slot.end_hour
		var already_bound := is_instance_valid(resident.actor)
		var show := working or (already_bound and not resident.at_home)
		if slot.id == &"west_farmer":
			show = show and day % 2 == 1
		elif slot.id == &"west_farmer_south":
			show = show and day % 3 == 0
		if show:
			resident.bind(_actors)
			resident.advance(hour, delta)
		elif already_bound:
			resident.unbind()

func present(observer: Vector2, daylight: Color, delta: float) -> void:
	for water in waters:
		water.advance(observer, daylight, delta)
	for building in buildings:
		if building.has_method("present"):
			building.present(observer, daylight, delta)
		else:
			building.set_daylight(daylight)

func set_quality(tier: int) -> void:
	for water in waters:
		water.set_quality(tier)

func release() -> void:
	for resident in residents:
		resident.unbind()
