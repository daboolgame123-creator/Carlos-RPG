extends SceneTree
## Headless selection and no-gameplay-delta checks for the real two actors.
const Actor := preload("res://actor.gd")
const Monster := preload("res://monster_actor.gd")
const Art := preload("res://presentation/p8b2_actor_art.gd")
const Pose := preload("res://combat_pose.gd")
var failures: Array[String]=[]
var checks:=0

func _initialize() -> void:
	call_deferred("run")

func claim(condition: bool, label: String) -> void:
	checks+=1
	if not condition: failures.append(label)

func run() -> void:
	var p := Actor.new()
	p.role=&"player"
	root.add_child(p)
	var wolf := Monster.new()
	wolf.role=&"wolf"
	wolf.kind=&"wolf"
	root.add_child(wolf)
	var directions:= [
		Vector2.DOWN,Vector2(1,1),Vector2.RIGHT,Vector2(1,-1),
		Vector2.UP,Vector2(-1,-1),Vector2.LEFT,Vector2(-1,1)
	]
	for i in range(directions.size()):
		p.face_aim(directions[i])
		claim(Art.bearing(p.facing)==i,"hero heading index %d"%i)
		wolf.face_aim(directions[i])
		claim(Art.bearing(wolf.wolf_cue_pose().aim)==i,"wolf heading index %d"%i)
	claim(Art.bearing(Vector2.ZERO)==0,"no-motion fallback")
	claim(Art.RANGER.get_size()==Vector2(448,864),"ranger atlas grid")
	claim(Art.WOLF.get_size()==Vector2(448,960),"wolf atlas grid")
	p.facing=Vector2.RIGHT
	p.velocity=Vector2.RIGHT*108.0
	for i in range(6):
		p.moving=true
		p.running=false
		p.stride=4.0*i+0.5
		claim(Art.ranger_row(p,p.render_combat_pose())==1+i,"walk frame %d"%i)
		p.running=true
		claim(Art.ranger_row(p,p.render_combat_pose())==7+i,"run frame %d"%i)
		wolf.moving=true
		wolf.stride=p.stride
		wolf.velocity=Vector2.LEFT*90.0
		claim(Art.wolf_row(wolf.wolf_cue_pose(),wolf.moving,wolf.velocity.length(),wolf.stride)==1+i,"wolf lope frame %d"%i)
		wolf.velocity=Vector2.LEFT*138.0
		claim(Art.wolf_row(wolf.wolf_cue_pose(),wolf.moving,wolf.velocity.length(),wolf.stride)==7+i,"wolf lunge stride %d"%i)
	p.running=false
	p.stride=0.5
	p.velocity=Vector2.LEFT*108.0
	claim(Art.ranger_row(p,p.render_combat_pose())==6,"backpedal reverses gait without changing aim")
	p.moving=false
	claim(Art.ranger_row(p,p.render_combat_pose())==0,"standing selects idle")
	p.set_sword_combo_presentation(1,0.20,Vector2.UP)
	var before:=p.render_combat_pose()
	claim(before.action!=Pose.IDLE and Art.ranger_row(p,before)==14,"native sword prepare chooses second planted body")
	p.set_sword_combo_presentation(1,0.0,Vector2.UP)
	claim(Art.ranger_row(p,p.render_combat_pose())==13,"sword starts in first armed stance")
	p.set_sword_combo_presentation(1,0.25,Vector2.UP)
	claim(Art.ranger_row(p,p.render_combat_pose())==15,"sword contact chooses extended leg")
	p.set_sword_combo_presentation(1,0.62,Vector2.UP)
	claim(Art.ranger_row(p,p.render_combat_pose())==16,"sword follow-through chooses settling leg")
	p.set_sword_combo_presentation(1,0.20,Vector2.UP)
	var radius: float = (p.get_child(0).shape as CircleShape2D).radius
	var location:=p.position
	p.use_bridge_figure(true)
	claim(p._bridge_figure and p.render_combat_pose()==before,"sample flag leaves sword pose and aim intact")
	claim((p.get_child(0).shape as CircleShape2D).radius==radius and p.position==location,"appearance does not alter feet collision or position")
	p.set_sword_combo_presentation(1,0.90,Vector2.UP)
	var recover:=p.render_combat_pose()
	claim(recover.hand!=before.hand and Art.ranger_row(p,recover)==17,"native recovery uses new footing and authoritative grip")
	p.use_p8b3_visibility(1.0,1.0)
	claim(p._p8b3_visibility_tint.r>1.0 and p._p8b3_visibility_tint.r<1.35 and p._p8b3_visibility_tint.a==1.0,"night plus canopy gives restrained material lift")
	claim(p.render_combat_pose()==recover,"visibility command does not modify combat pose")
	p.use_p8b3_visibility(0.0,0.0)
	claim(p._p8b3_visibility_tint==Color.WHITE,"open daytime material unchanged")
	p.show_dodge(true)
	p.set_combat_presentation(&"sword",0.0,0.24,Vector2.RIGHT,0.0,0.10)
	var roll1:=p.render_combat_pose()
	p.set_combat_presentation(&"sword",0.0,0.24,Vector2.RIGHT,0.0,0.55)
	var roll2:=p.render_combat_pose()
	claim(roll1.roll and roll2.roll and roll1.joints!=roll2.joints,"roll progresses on native joint clock")
	p.show_dodge(false)
	p.set_sword_combo_presentation(0,0.0,Vector2.ZERO)
	claim(not p.render_combat_pose().roll and Art.ranger_row(p,p.render_combat_pose())==0,"roll returns to standing source")
	wolf.show_warning(0.28,0.28,Vector2.LEFT)
	var load:=wolf.wolf_cue_pose()
	wolf.use_bridge_figure(true)
	claim(wolf._bridge_figure and wolf.wolf_cue_pose()==load and load.aim==Vector2.LEFT,"wolf sampler reads the same locked telegraph")
	claim(Art.wolf_row(load,false,0.0,0.0)==13,"wolf starts prepare art only at native warning")
	wolf.show_warning(0.14,0.28,Vector2.LEFT)
	claim(Art.wolf_row(wolf.wolf_cue_pose(),false,0.0,0.0)==14,"wolf looks up in middle warning")
	wolf.show_warning(0.015,0.28,Vector2.LEFT)
	claim(Art.wolf_row(wolf.wolf_cue_pose(),false,0.0,0.0)==15,"wolf plants hind paw before native contact")
	wolf.show_warning(0.0,0.28,Vector2.LEFT)
	wolf.strike()
	claim(Art.wolf_row(wolf.wolf_cue_pose(),false,0.0,0.0)==16,"native wolf strike selects extend")
	wolf.swing=0.05
	claim(Art.wolf_row(wolf.wolf_cue_pose(),false,0.0,0.0)==19,"native strike tail selects recover")
	wolf.swing=0.0
	claim(Art.wolf_row(wolf.wolf_cue_pose(),false,0.0,0.0)==0,"wolf on idle after completed strike")
	for texture: Texture2D in [Art.RANGER,Art.WOLF]:
		var img: Image=texture.get_image()
		var rows:=int(float(img.get_height())/Art.CELL.y)
		for col in 8:
			var frames: Dictionary={}
			for row in rows:
				var region:=img.get_region(Rect2i(col*int(Art.CELL.x),row*int(Art.CELL.y),int(Art.CELL.x),int(Art.CELL.y)))
				var ink:=region.get_used_rect()
				claim(ink.has_area() and ink.position.y>=0 and ink.end.y<=int(Art.ORIGIN.y)+4,"atlas silhouette near registered foot %d/%d"%[col,row])
				if row>0: frames[region.get_data().hex_encode()]=true
			claim(frames.size()>=rows-5,"authored sequence poses remain visually distinct in direction %d"%col)
	print("P8B2_ACTOR_PROOF ", JSON.stringify({"checks":checks,"failed":failures,"orientations":directions.size()}))
	root.remove_child(p)
	root.remove_child(wolf)
	p.free()
	wolf.free()
	quit(0 if failures.is_empty() else 1)
