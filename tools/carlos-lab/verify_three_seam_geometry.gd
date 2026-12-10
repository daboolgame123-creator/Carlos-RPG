extends "res://world/verify_regions.gd"
## All inherited map, road, resident and texture checks stay active.
## Only deliberately opened shared edges have new expectations.
var five: bool="--candidate-five-seams" in OS.get_cmdline_user_args()

func _check_boundaries(bounds: Rect2) -> void:
	for x in range(int(bounds.position.x) + 12, int(bounds.end.x) - 12, 8):
		for y in [bounds.position.y, bounds.end.y]:
			var north: bool = y == 0 and absi(x - 2436) <= 18
			var south: bool = y == 576 and absi(x - 2036) <= 18
			var wind_south: bool = y == 0 and absi(x - 700) <= 18
			var opened: bool = (y == 0 and x > 0 and x < 1536) or (five and x > 1536 and (y == 0 or y == 576))
			if not opened and not north and not south and not wind_south:
				_expect_blocked("horizontal boundary", Vector2(x, y))
	for y in range(int(bounds.position.y) + 12, int(bounds.end.y) - 12, 8):
		for x in [bounds.position.x, bounds.end.x]:
			if not (x == 1536 and y > -576 and y < 576):
				_expect_blocked("vertical boundary", Vector2(x, y))


func _check_portals() -> void:
	_clear("oak to forest road", PackedVector2Array([Vector2(1440, 306), Vector2(1632, 306)]))
	_clear("oak to wind road", PackedVector2Array([Vector2(700, 40), Vector2(700, -75)]))
	_clear("wind to willow road", PackedVector2Array([Vector2(1460, -270), Vector2(1632, -270)]))
	_clear("wind south off-road west",PackedVector2Array([Vector2(655,26),Vector2(655,-26)]))
	_clear("wind south off-road east",PackedVector2Array([Vector2(745,26),Vector2(745,-26)]))
	_clear("wind east off-road north",PackedVector2Array([Vector2(1510,-330),Vector2(1562,-330)]))
	_clear("wind east off-road south",PackedVector2Array([Vector2(1510,-210),Vector2(1562,-210)]))
	_clear("forest to willow road", PackedVector2Array([Vector2(2436, 58), Vector2(2436, -100)]))
	_clear("forest to hollow road", PackedVector2Array([Vector2(2036, 510), Vector2(2036, 665)]))
	_clear("willow footbridge to south bank", PackedVector2Array([Vector2(2861, -270), Vector2(2861, -51)]))
	_clear("old surface recess north of the closed gate", PackedVector2Array([
		Vector2(2656, 845), Vector2(2656, 796), Vector2(2696, 711),
		Vector2(2766, 737), Vector2(2835, 752), Vector2(2884, 748),
	]))
	_expect_blocked("cave gate",Vector2(2656,864))


func _check_obstacles() -> void:
	super._check_obstacles()
	# The world still has an outer western boundary at the new join.
	for point: Vector2 in [Vector2(0,-12),Vector2(0,-4),Vector2(0,0),Vector2(0,4),Vector2(0,12)]:
		_expect_blocked("continuous west exterior cap",point)
	# The two river-adjacent joins are deliberately still sealed outside
	# their public roads. Never change the existing water polygons here.
	if five:
		_check_final_joins()
	else:
		_expect_blocked("deferred north join",Vector2(2400,0))
		_expect_blocked("deferred south join",Vector2(2100,576))
	_expect_blocked("north river",Vector2(2236,12))
	_expect_blocked("south river",Vector2(2336,565))
	for x: int in [64,250,480,700,960,1100,1500]:
		_clear("wind-oak free land "+str(x),PackedVector2Array([Vector2(x,-26),Vector2(x,26)]))
	for y: int in [96,180,244,306,376,480]:
		_clear("oak-forest free land "+str(y),PackedVector2Array([Vector2(1510,y),Vector2(1562,y)]))

func _check_final_joins() -> void:
	for x: int in [1600,1786,2016,2136,2356,2436,2596,2726,3000]:
		_clear("willow-forest free land "+str(x),PackedVector2Array([Vector2(x,-26),Vector2(x,26)]))
	for x: int in [1600,1786,1936,2036,2136,2226,2506,2586,2766,3000]:
		_clear("forest-hollow free land "+str(x),PackedVector2Array([Vector2(x,550),Vector2(x,602)]))
	# Both old river mouths and the new water basins block the same disc.
	for p: Vector2 in [Vector2(2236,-45),Vector2(2236,-25),Vector2(2236,0),Vector2(2236,12),Vector2(2336,565),Vector2(2336,576),Vector2(2336,600),Vector2(2336,640)]:
		_expect_blocked("continuous natural water",p)
	for p: Vector2 in [Vector2(3072,-12),Vector2(3072,-4),Vector2(3072,0),Vector2(3072,4),Vector2(3072,12),Vector2(3072,572),Vector2(3072,576),Vector2(3072,580),Vector2(1536,580),Vector2(1536,588),Vector2(1532,576)]:
		_expect_blocked("continuous outer boundary at junction",p)
	_clear("four-way diagonal northwest-southeast",PackedVector2Array([Vector2(1510,-26),Vector2(1562,26)]))
	_clear("four-way diagonal northeast-southwest",PackedVector2Array([Vector2(1562,-26),Vector2(1510,26)]))
