extends "res://world/bake_regions.gd"
## WORLD-02C1 candidate only. Run in a disposable checkout.
## Use the existing deterministic painters; remove ONLY the two vertical
## wall rectangles on each side of wind/willow. Other region edges,
## objects, roads, coordinates and collision geometry remain unchanged.
const W := 1536
const H := 576
const OPEN_TOP := 8
const OPEN_BOTTOM := 568

func open_side(design, x: int) -> bool:
	var expected: Array[Rect2i]=[Rect2i(x,8,8,264),Rect2i(x,340,8,228)]
	var original_count: int=design.solids.size()
	for rect in expected:
		if design.solids.count(rect)!=1:
			push_error("Unexpected seam collider: "+str(rect))
			return false
		design.solids.erase(rect)
	return design.solids.size()==original_count-2

func blend_seam(wind: Image, willow: Image) -> bool:
	var west: Image=wind.duplicate()
	var east: Image=willow.duplicate()
	for y in range(OPEN_TOP,OPEN_BOTTOM):
		# Original road opening and its matched pixels are not redrawn.
		if y>=272 and y<340: continue
		# Sample authentic grass inside each side; remove wall and highlight
		# pixels, blending over a shallow strip with no authored objects.
		var west_grass:=west.get_pixel(W-18,y)
		var east_grass:=east.get_pixel(12,y)
		var joint:=west_grass.lerp(east_grass,0.5)
		for d in range(40):
			var x:=W-1-d
			var base:=west.get_pixel(x,y) if d>=10 else west.get_pixel(W-11-d,y)
			wind.set_pixel(x,y,base.lerp(joint,1.0-smoothstep(0.0,39.0,float(d))))
		for d in range(18):
			var base:=east.get_pixel(d,y) if d>=10 else east.get_pixel(11+d%6,y)
			willow.set_pixel(d,y,base.lerp(joint,1.0-smoothstep(0.0,17.0,float(d))))
	for y in range(H):
		if wind.get_pixel(W-1,y)!=willow.get_pixel(0,y):
			push_error("Open seam pixel mismatch y="+str(y))
			return false
	return true

func _initialize() -> void:
	if not "--candidate-open-wind-seam" in OS.get_cmdline_user_args():
		push_error("Explicit disposable candidate flag required")
		quit(2)
		return
	var oak:=Design.new()
	oak.paint_oak(true)
	var willow:=Design.new()
	willow.paint_willow(true)
	var wind:=Wind.new()
	wind.paint_connected(oak.image(),willow.image())
	var original_wind: int=wind.solids.size()
	var original_willow: int=willow.solids.size()
	if not open_side(wind,W-8) or not open_side(willow,0):
		quit(1)
		return
	if not blend_seam(wind.image(),willow.image()):
		quit(1)
		return
	if not _write_region("Wind",wind) or not _write_region("Willow",willow):
		quit(1)
		return
	print("CARLOS_OPEN_SEAM_BAKE ",JSON.stringify({"wind_before":original_wind,"wind_after":wind.solids.size(),"willow_before":original_willow,"willow_after":willow.solids.size(),"open_span":560,"texture_edge_matches":576,"product_commit":false}))
	quit(0)
