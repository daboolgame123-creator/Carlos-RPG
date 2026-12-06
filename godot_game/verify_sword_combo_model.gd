extends SceneTree
const Combo = preload("res://sword_combo.gd")
const Resources = preload("res://combat_resources.gd")
var checks:=0
var errors: Array[String]=[]

func _initialize() -> void: call_deferred("run")

func expect(ok: bool, label: String) -> void:
	checks+=1
	if not ok: errors.append(label)

func count(events: Array[Dictionary], kind: StringName, move: int) -> int:
	var total:=0
	for event in events:
		if event.type==kind and event.get("move",0)==move: total+=1
	return total

func basic_chain() -> void:
	var c:=Combo.new()
	var r:=Resources.new()
	expect(c.request_normal(Vector2.RIGHT,0.32,r)==&"started","first input")
	expect(is_equal_approx(r.state.stamina,92.0),"first cost")
	expect(c.request_normal(Vector2.UP,0.32,r)==&"busy","early input rejected")
	expect(c.advance(0.07,r).is_empty(),"early impact")
	expect(count(c.advance(0.02,r),&"impact",1)==1,"first contact once")
	expect(c.advance(0.09,r).is_empty(),"repeat damage")
	expect(c.buffer_open(),"late follow-up window")
	expect(c.request_normal(Vector2.UP,0.32,r)==&"buffered","late input retained")
	expect(c.request_normal(Vector2.LEFT,0.32,r)==&"busy","only one input buffered")
	expect(is_equal_approx(r.state.stamina,92.0),"buffer spent before commitment")
	var events:=c.advance(0.20,r)
	expect(count(events,&"started",2)==1 and count(events,&"impact",2)==0,"second starts without premature impact")
	expect(c.state.move==2 and c.state.aim==Vector2.UP,"buffered aim preserved")
	expect(is_equal_approx(r.state.stamina,84.0),"second cost once")
	expect(count(c.advance(0.06,r),&"impact",2)==1,"second contact")
	c.advance(0.09,r)
	expect(c.request_normal(Vector2.LEFT,0.32,r)==&"buffered","third queued")
	events=c.advance(0.20,r)
	expect(count(events,&"started",3)==1,"third starts")
	expect(c.state.move==3 and c.state.aim==Vector2.LEFT,"third direction")
	expect(is_equal_approx(r.state.stamina,76.0),"three costs")
	expect(c.request_normal(Vector2.DOWN,0.32,r)==&"busy","no fourth queued attack")
	events=c.advance(1.0,r)
	expect(count(events,&"impact",3)==1 and not c.active(),"third hit and idle")
	expect(c.advance(1.0,r).is_empty() and is_equal_approx(r.state.stamina,76.0),"no automatic fourth hit")

func resources_and_focus() -> void:
	var c:=Combo.new()
	var r:=Resources.new()
	expect(r.spend_stamina(88.0),"resource fixture")
	expect(c.request_focus(Vector2.RIGHT,0.32,r)==&"stamina_low" and not c.active(),"focus insufficient")
	expect(c.request_normal(Vector2.RIGHT,0.32,r)==&"started","affordable regular")
	c.advance(0.20,r)
	expect(c.request_normal(Vector2.UP,0.32,r)==&"buffered","follow-up requested")
	var events:=c.advance(0.20,r)
	expect(events.size()==1 and events[0].type==&"rejected" and not c.active(),"unaffordable follow-up did not start")
	expect(is_equal_approx(r.state.stamina,4.0),"failed follow-up no cost")
	r.reset()
	expect(c.request_focus(Vector2.RIGHT,0.32,r)==&"started","focus start")
	expect(is_equal_approx(r.state.stamina,78.0) and r.state.mana==100.0,"focus uses existing stamina only")
	expect(c.request_normal(Vector2.UP,0.32,r)==&"busy","normal cannot overlap focus")
	expect(c.advance(0.34,r).is_empty(),"focus no damage during preparation")
	expect(count(c.advance(0.02,r),&"impact",4)==1,"focus contact")
	expect(c.advance(1.0,r).is_empty() and not c.active(),"focus no replay")
	expect(Combo.damage_factor(4)>Combo.damage_factor(3) and Combo.cost(4)>Combo.cost(1),"focus tradeoff")

func persistence() -> void:
	var c:=Combo.new()
	var r:=Resources.new()
	c.request_normal(Vector2.RIGHT,0.44,r)
	c.advance(0.05,r)
	var saved:=c.capture()
	expect(Combo.validate(saved),"pre-impact save valid")
	var restored:=Combo.new()
	expect(restored.restore(saved),"pre-impact restore")
	expect(count(restored.advance(0.07,r),&"impact",1)==1,"restored impact once")
	saved=restored.capture()
	expect(c.restore(saved),"post-impact restore")
	expect(c.advance(0.13,r).is_empty(),"post-impact no duplicate")
	c.advance(0.06,r)
	expect(c.request_normal(Vector2.UP,0.44,r)==&"buffered","save buffer fixture")
	saved=c.capture()
	expect(restored.restore(saved),"restore while intent buffered")
	expect(restored.advance(1.0,r).is_empty() and not restored.active(),"uncommitted intent not replayed")
	expect(is_equal_approx(r.state.stamina,92.0),"restore never spends")
	var bad:=saved.duplicate()
	bad.elapsed=Combo.duration(bad.move,bad.period)
	expect(not restored.restore(bad) and not restored.active(),"invalid completed state refused")
	bad=saved.duplicate()
	bad.aim=Vector2(10,0)
	expect(not Combo.validate(bad),"invalid aim refused")
	expect(restored.restore(Combo.idle()),"old save default idle")

func timing_and_pose() -> void:
	for period in [0.24,0.32,0.44]:
		for move in range(1,5):
			var total:=Combo.duration(move,period)
			var impact:=Combo.contact_time(move,period)
			expect(total>impact and impact>0.0,"contact within action")
			expect(Combo.movement_factor(move)>0.0 and Combo.movement_factor(move)<1.0,"movement retained but slowed")
			for aim in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
				var start:=Combo.sample_pose(move,aim,0.0)
				var prepare:=Combo.sample_pose(move,aim,impact/total*0.5)
				var hit:=Combo.sample_pose(move,aim,impact/total)
				var follow:=Combo.sample_pose(move,aim,(1.0+impact/total)*0.5)
				var end:=Combo.sample_pose(move,aim,1.0)
				expect(prepare.hand!=hit.hand and follow.hand!=hit.hand,"visible windup and follow-through")
				expect(Vector2.from_angle(hit.weapon_angle).dot(aim)>0.999,"weapon points toward actual contact")
				expect(end.hand.is_equal_approx(start.hand) and end.body.is_zero_approx(),"returns to idle")
				expect(hit.body.length()<12.0 and hit.hand.length()<30.0,"pixel scale bounded")
			expect(Combo.duration(4,period)>Combo.duration(3,period),"focus longer than regular")
	var first:=Combo.sample_pose(1,Vector2.RIGHT,0.125)
	var second:=Combo.sample_pose(2,Vector2.RIGHT,0.15)
	var third:=Combo.sample_pose(3,Vector2.RIGHT,0.19)
	expect(first.weapon_angle*second.weapon_angle<0.0,"first and second opposite sweeps")
	expect(third.hand!=first.hand and third.body!=first.body,"third distinct pose")

func run() -> void:
	basic_chain()
	resources_and_focus()
	persistence()
	timing_and_pose()
	print("CARLOS_SWORD_COMBO_MODEL ",JSON.stringify({"checks":checks,"errors":errors,"scope":"isolated timeline and pose prototype; not live combat"}))
	quit(0 if errors.is_empty() else 1)
