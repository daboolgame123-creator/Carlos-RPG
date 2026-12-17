extends SceneTree
## Offline import of the original transparent sheet. Run from godot_game.
const CROPS := {
	"slate": Rect2i(154, 10, 432, 472),
	"gallery": Rect2i(283, 492, 944, 520),
	"reed": Rect2i(837, 29, 544, 456),
}
# Shared ramps for slate, limestone, oak, earth, fired clay, cloth and herbs.
const RAMPS := """
292332 382636 452d34 503237 68403b 804c3f 995b40 b47046 d28c53 e9a962 f9ca87
302939 413746 504453 605766 726876 877e87 9c9595 b3acad ccc5b4
57403d 705149 856451 997662 ae8a71 c6a586 ddbb93 f3d8ac ffe8bb fff1d2
523134 713936 914336 ad5138 c76541 e6814f f29c5d f6b97a
583f37 71523c 896747 a17b54 bd9762 ddb777 f4d58e
744537 935740 af6e4a c4845a dd9c68 ebb47c f5c693 fddaa7
663846 94444a c66054 e78b71
263839 38504b 4b7568 60967e 8cb299
39402b 49572e 686d2e 878e36 a7ab46 d1c858 e9d478
"""
func _initialize() -> void:
	var sheet := Image.load_from_file(OS.get_cmdline_user_args()[0])
	if sheet == null or sheet.get_size() != Vector2i(1536, 1024) or sheet.detect_alpha() == Image.ALPHA_NONE:
		quit(1)
		return
	var palette: Array[Color] = []
	for hex in RAMPS.replace("\n", " ").split(" ", false):
		palette.append(Color(hex))
	for key: String in CROPS:
		var region: Rect2i = CROPS[key]
		var size := region.size / 4
		var art := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		for y in size.y:
			for x in size.x:
				var sum := Color.TRANSPARENT
				var origin := region.position + Vector2i(x,y)*4
				# Give the family doorway three more rows below its lintel.
				if key == "gallery" and x >= 69 and x < 96 and y >= 89 and y < 103:
					origin.y += 4 * mini(3,103-y)
				for j in 4:
					for i in 4:
						var sample := sheet.get_pixelv(origin + Vector2i(i,j))
						if sample.a > 0.5:
							sum += Color(sample.r,sample.g,sample.b,1)
				if sum.a >= 8:
					var pixel := sum / sum.a
					# Keep the small dark joints legible after reduction.
					var center := sheet.get_pixelv(origin + Vector2i(1,1))
					if center.a > 0.9:
						pixel = pixel.lerp(center, 0.30)
					pixel = pixel.lerp(Color(0.5,0.5,0.5), -0.08)
					var best := INF
					var swatch := Color.BLACK
					for color in palette:
						var d := Vector3(pixel.r-color.r,pixel.g-color.g,pixel.b-color.b).length_squared()
						if d < best:
							best = d
							swatch = color
					art.set_pixel(x,y,swatch)
		if not _windows(key, art) or art.save_png("res://world_authoring/houses/%s.png" % key) != OK:
			quit(1)
			return
		print(key, " ", size, " ", art.get_used_rect())
	quit()

# Only light the recesses. Preserve mullions, shutters, flowers and lattice.
const WINDOWS := {
	"slate": [Rect2i(70,83,10,13)],
	"gallery": [Rect2i(31,98,12,11), Rect2i(46,57,17,12)],
	"reed": [Rect2i(82,71,18,17)],
}

func _windows(key: String, art: Image) -> bool:
	var bounds: Rect2i = WINDOWS[key][0]
	for area: Rect2i in WINDOWS[key]:
		bounds = bounds.merge(area)
	var mask := Image.create(bounds.size.x,bounds.size.y,false,Image.FORMAT_RGBA8)
	for area: Rect2i in WINDOWS[key]:
		for x in range(area.position.x,area.end.x):
			for y in range(area.position.y,area.end.y):
				var color := art.get_pixel(x,y)
				if color.r > 0.42 or color.g > 0.32: continue
				var heat := float(y-area.position.y) / area.size.y
				var lit := Color("ef932f").lerp(Color("ffe497"), heat)
				mask.set_pixelv(Vector2i(x,y)-bounds.position, lit)
	return mask.save_png("res://world_authoring/houses/%s_light.png" % key) == OK
