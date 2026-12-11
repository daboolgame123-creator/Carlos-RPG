extends SceneTree
## Reproducible import processing, no content painting or background replacement.
func _initialize() -> void:
	var source:=Image.load_from_file("res://p4c/assets/source-atlas.png")
	if source==null: quit(1); return
	var specs: Array=[ ["oak",Vector2i(0,0),160], ["arch",Vector2i(512,0),164], ["rocks",Vector2i(1024,0),66], ["ferns",Vector2i(0,512),48], ["hero",Vector2i(512,512),48], ["raider",Vector2i(1024,512),48] ]
	for spec in specs:
		var img:=source.get_region(Rect2i(spec[1],Vector2i(512,512)))
		# The generator supplies alpha. Reject nearly invisible matte pixels;
		# binary alpha is the documented sample pixel-grid contract.
		for y in img.get_height():
			for x in img.get_width():
				var c:=img.get_pixel(x,y)
				c.a=1.0 if c.a>=0.5 else 0.0
				img.set_pixel(x,y,c)
		img=img.get_region(img.get_used_rect())
		var height: int=spec[2]
		img.resize(maxi(1,roundi(float(img.get_width())*height/img.get_height())),height,Image.INTERPOLATE_NEAREST)
		var err:=img.save_png("res://p4c/assets/%s.png" % spec[0])
		if err!=OK: quit(2); return
		print("P4C_ASSET ",spec[0]," ",img.get_size())
	var animation:=Image.load_from_file("res://p4c/assets/source-animation.png")
	var cell:=animation.get_size()/4
	for row in 4:
		for column in 4:
			var frame:=animation.get_region(Rect2i(Vector2i(column,row)*cell,cell))
			frame.resize(56,56,Image.INTERPOLATE_NEAREST)
			for y in 56:
				for x in 56:
					var c:=frame.get_pixel(x,y)
					c.a=1.0 if c.a>=0.5 else 0.0
					frame.set_pixel(x,y,c)
			if frame.save_png("res://p4c/assets/frame-%d-%d.png" % [row,column])!=OK: quit(2); return
	var materials:=Image.load_from_file("res://p4c/assets/source-ground.png")
	var tile_size:=materials.get_size()/2
	for i in 4:
		var tile:=materials.get_region(Rect2i(Vector2i(i%2,i/2)*tile_size,tile_size))
		tile.resize(96,96,Image.INTERPOLATE_NEAREST)
		if tile.save_png("res://p4c/assets/tile-%d.png" % i)!=OK: quit(2); return
	quit()
