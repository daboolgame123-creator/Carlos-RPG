extends SceneTree
## Synthetic presentation contracts only; not a render benchmark.
const AMBIANCE=preload("res://presentation/p8d_ambiance.gd")
const BRIDGE=preload("res://presentation/p8_bridge_art.gd")
const CAVE=preload("res://cave_interior.gd")
const CLOCK=preload("res://world_clock.gd")
const WEATHER=preload("res://exploration_ledger.gd")
const PLAYER_ART=preload("res://presentation/p8b2_actor_art.gd")
const LATE:=Color(0.49,0.56,0.78)
var checks:=0
var failures: Array[String]=[]

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool,label: String) -> void:
	checks+=1
	if not value: failures.append(label)

func visible_count(a: Node2D) -> int:
	var count:=0
	for child in a.get_children():
		if child.visible: count+=1
	return count

func _run() -> void:
	var ambience:=AMBIANCE.new()
	root.add_child(ambience)
	check(ambience.z_index==-1 and ambience.get_child_count()==2,"two behind-actor ground accents only")
	for patch in ambience.get_children():
		check(patch is Sprite2D and not patch.visible and patch.get_child_count()==0,"accent is a hidden sprite, never collision/light")
	var near:=Vector2(2256,266)
	ambience.update_frame(&"forest",near,Color.WHITE,false,0.25)
	check(visible_count(ambience)==0,"day and dry, no unintended visibility change")
	var clock:=CLOCK.new()
	clock.hours=6.0
	check(WEATHER.weather(clock.hours)==&"mist","uses authored dawn mist")
	ambience.update_frame(&"forest",near,clock.daylight(),true,0.25)
	var alpha: float=ambience._patches[0].modulate.a
	check(visible_count(ambience)==2 and alpha>=0.06 and alpha<=0.085,"authored outdoor mist has capped opacity")
	ambience.update_frame(&"forest",near,clock.daylight(),false,0.25)
	check(ambience._patches[0].modulate.a<alpha,"no independent weather clock or lasting fake mist")
	check(clock.hours==6.0,"visual policy cannot write world clock")
	ambience.update_frame(&"hollow",Vector2(2692,888),LATE,false,0.25)
	check(visible_count(ambience)==2 and is_equal_approx(ambience._patches[1].modulate.a,0.024),"hollow night accents stay faint")
	ambience.update_frame(&"hollow",Vector2(1620,622),LATE,true,0.25)
	check(visible_count(ambience)==0,"distant ground accents culled")
	ambience.update_frame(&"rock_cave",CAVE.ARRIVAL,LATE,true,0.25)
	check(visible_count(ambience)==2 and is_zero_approx(ambience._mist),"cave uses existing entry torch anchors, not outdoor mist")
	check(ambience._patches[0].modulate.a<=0.062,"cave color capped below warning prominence")
	ambience.update_frame(&"oak",Vector2(2260,355),LATE,true,0.25)
	check(visible_count(ambience)==0,"no spill into unrelated regions")
	ambience.update_frame(&"forest",near,LATE,false,0.25)
	ambience.set_profile(0)
	ambience.update_frame(&"forest",near,LATE,true,0.25)
	check(visible_count(ambience)==0,"low disables extra decorative accents")
	ambience.set_profile(1)
	ambience.update_frame(&"forest",near,LATE,false,0.25)
	var anchor: Vector2=ambience._patches[0].position
	ambience.update_frame(&"forest",near,LATE,false,0.25)
	check(visible_count(ambience)==2 and anchor==ambience._patches[0].position,"balanced accents retain static anchors")
	ambience.update_frame(&"forest",Vector2.INF,LATE,true,0.25)
	check(visible_count(ambience)==0,"invalid view inputs cannot leave stale accents")
	check(AMBIANCE.readable_canopy(0.5,0.0)==0.5 and AMBIANCE.readable_canopy(0.0,1.0)==0.0,"day or open canopy unchanged")
	check(AMBIANCE.readable_canopy(1.0,1.0)==1.0,"peak lift is not increased")
	var prev:=0.0
	for i in range(1,21):
		var cover:=float(i)/20.0
		var lift:=AMBIANCE.readable_canopy(cover,1.0)
		check(lift>=prev and lift>=cover and lift<=1.0,"night lift bounded and monotonic %d"%i)
		prev=lift
	check(PLAYER_ART.visibility_tint(1.0,AMBIANCE.readable_canopy(0.5,1.0)).r>PLAYER_ART.visibility_tint(1.0,0.5).r,
		"partial canopy receives a small material lift, not a new light")

	var terrain:=Node2D.new()
	var actors:=Node2D.new()
	actors.y_sort_enabled=true
	root.add_child(terrain)
	root.add_child(actors)
	var actor:=CharacterBody2D.new()
	actor.position=Vector2(496,98)
	actors.add_child(actor)
	var bridge:=BRIDGE.new()
	bridge.set_decorative_profile(0)
	bridge.configure(terrain,actors)
	var durations: Array[float]=[]
	var lamp_energy: Array[float]=[]
	var canopy: Array[float]=[]
	for profile in range(3):
		bridge.set_decorative_profile(profile)
		bridge.update_art(actor,LATE,0.2)
		durations.append(bridge.river.material_water.get_shader_parameter("flow_time"))
		lamp_energy.append(bridge.lights[0].energy)
		canopy.append(bridge.player_cover(actor))
		check(bridge.river.surface.visible and bridge.river.profile == profile,"water shown at tier %d"%profile)
		check((float(bridge.covers[0].ink.get_shader_parameter("breeze_time"))>0.0)==(profile==2),
			"breeze animation activation tier %d"%profile)
		check(not bridge.lights[0].shadow_enabled and actors.y_sort_enabled,"quality cannot change shadow policy or Y-sort")
	check(durations[0]>0.0 and durations[1]>durations[0] and durations[2]>durations[1],"water moves on all three profiles")
	check(lamp_energy[0]>0.0 and lamp_energy[0]==lamp_energy[1] and lamp_energy[1]==lamp_energy[2],"lamps independent of profile")
	check(canopy[0]>0.0 and canopy[0]==canopy[1] and canopy[1]==canopy[2],"live subject occlusion independent of profile")
	bridge.set_decorative_motion(false)
	check(bridge.decorative_profile==0 and not bridge.decorative_motion,"B3 benchmark toggle retains low behavior")
	bridge.set_decorative_motion(true)
	check(bridge.decorative_profile==2 and bridge.decorative_motion,"B3 benchmark toggle retains full behavior")
	bridge.set_decorative_profile(1)
	bridge.update_art(actor,LATE,0.01)
	check(is_equal_approx(bridge.river.material_water.get_shader_parameter("flow_time"),durations[2]),"balanced throttles subinterval shader work")
	actors.free()
	terrain.free()
	ambience.free()
	clock.free()
	print("P8D ambiance: %d/%d passed; headless contracts only"%[checks-failures.size(),checks])
	for failure in failures: printerr("P8D_AMBIANCE_FAIL: "+failure)
	quit(0 if failures.is_empty() else 1)
