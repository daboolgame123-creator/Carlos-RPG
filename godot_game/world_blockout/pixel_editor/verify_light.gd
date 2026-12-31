extends SceneTree
## Run with -- --light-trial. The fixture is only read.
const A = preload("sky.gd")
const Design = preload("design.gd")
var total := 0
var failures := []

func check(ok: bool, label: String) -> void:
	total += 1
	if not ok:
		failures.append(label)
		printerr(label)

func _initialize():
	if "--light-trial" not in OS.get_cmdline_user_args():
		quit(2)
		return
	call_deferred("_run")

func _run():
	var ui = load("res://world_blockout/pixel_editor/editor.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var s = ui.sky
	var panel = ui.sky_tools
	var before := FileAccess.get_file_as_string(A.LIGHT_TRIAL)
	check(ui.design.path==A.LIGHT_TRIAL and s.liquid.size()>0,"isolated water scene")
	var old: Dictionary = JSON.parse_string(before).sky
	check(A.valid(old) and A.resolve(old,"world").has("rays"),"06 migration")
	panel.choose(2)
	panel.change("beam","facd72")
	for k in ["rays","spread","blur","spark","sheen","pack","snow_cap","build","melt","dry","quality"]:
		panel.change(k,A.LIMITS[k][1])
	var expected: Dictionary = panel.profile.duplicate()
	panel.title.text = "sun test"
	panel.store_preset()
	panel.choose(6)
	panel.choose(panel.presets.item_count-1)
	check(panel.profile==expected,"preset stores all controls")
	ui._history(false)
	check(not ui.design.data.sky.get("presets",{}).has("sun test"),"undo")
	ui._history(true)
	check(ui.design.data.sky.presets.get("sun test")==expected,"redo")
	var copy := Design.new()
	copy.path = "user://light-check-%d-%d.json"%[OS.get_process_id(),Time.get_ticks_usec()]
	copy.apply(ui.design.data)
	check(copy.save(),"write "+copy.error)
	var reloaded := Design.new()
	check(reloaded.read(copy.path),"read "+reloaded.error)
	if not reloaded.error.is_empty():
		printerr(reloaded.error)
	else:
		# JSON numbers are read as doubles. Compare the values individually.
		for key in expected:
			check(reloaded.data.sky.presets["sun test"].get(key)==expected[key],"saved field "+key)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(copy.path))
	var bad := expected.duplicate()
	bad.quality = 3
	check(not A.valid({"regions":{"world":bad}}),"reject quality")
	var am := A.sample(1)
	s.set_profile(am,[],true)
	var morning: Vector4 = s.sun
	var reflection: float = s.beam_data.z
	s.set_profile(am.merged({"weather":1},true),[],true)
	check(s.beam_data.z<reflection,"cloud dimming")
	s.set_profile(am.merged({"minute":750},true),[],true)
	check(morning.length_squared()>s.sun.length_squared(),"shorter midday shadows")
	s.set_profile(A.sample(3),[],true)
	check(s.sun.x<0 and s.beam_data.y>.8,"golden evening")
	s.set_profile(A.sample(5),[],true)
	s._process(3.)
	var early: float = s.snow
	s._process(10.)
	check(early>0. and s.snow>early and s.snow<=.901,"snow build")
	s.set_profile(am,[],true)
	var peak: float = s.snow
	s._process(3.)
	check(s.snow<peak and s.snow>0.,"partial melt")
	s._process(15.)
	check(s.snow==0.,"melt complete")
	s.set_profile(A.sample(4),[],true)
	s._process(3.)
	check(s.wet>.95 and s.liquid[0].get_shader_parameter("rainfall")>.5,"wet surfaces and rings")
	s.set_profile(am,[],true)
	s._process(3.)
	check(s.wet>0. and s.wet<1.,"drying")
	s._process(12.)
	check(s.wet==0.,"dry")
	s.set_profile(am.merged({"energy":20,"weather":2,"angle":153,"follow":false},true),[],false,true)
	s._process(1.)
	check(s.visible_profile.energy>20 and s.visible_profile.energy<100 and s.climate.y>0. and s.climate.y<s.target.y,"regional blend")
	s._process(2.)
	check(s.visible_profile.energy==20 and s.blend==1.,"settled profile")
	s.set_profile(am.merged({"quality":0},true),[],true)
	s._process(.1)
	check(s.fx.get_shader_parameter("quality")==0 and s.beam_data.z==0.,"basic tier")
	check(FileAccess.get_file_as_string(A.LIGHT_TRIAL)==before,"trial unchanged")
	print("WORLD-06R ",total," failures ",failures)
	quit(0 if failures.is_empty() else 1)
