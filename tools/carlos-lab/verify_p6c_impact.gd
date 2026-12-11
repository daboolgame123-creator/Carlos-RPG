extends "res://verify_cave_guardian.gd"
const Damage=preload("res://damage_contract.gd")
const Balance=preload("res://impact_balance.gd")
const Status=preload("res://status_contract.gd")
const Armory=preload("res://armory.gd")

func run() -> void:
	for kind in Damage.TYPES:
		expect(Damage.total({kind:4})==4,"typed impact "+str(kind))
	expect(Damage.total({&"cut":4,&"fire":4},&"neutral",{&"cut":0.75,&"fire":1.25})==8,"compound resolves once")
	expect(Damage.total({&"fire":1},&"neutral",{&"fire":0.0})==1,"no complete immunity")
	for bad in [{&"unknown":3},{&"fire":-1},{&"fire":"2"},{},-1]:
		expect(Damage.total(bad)==0,"malformed packet rejected")
	for kind in [&"bleed",&"burn",&"poison",&"slow"]:
		var rule: Dictionary=Status.RULES[kind]
		var expected: int=0 if rule.interval<=0.0 else roundi(rule.duration/rule.interval)
		expect(Status.ticks(kind,rule.duration,0.0)==expected,"separate status cadence "+str(kind))
		expect(Status.ticks(kind,0.0,0.0)==0,"no timed replay")
	expect(Status.ticks(&"bleed",1.5,0.75)==1 and Status.ticks(&"bleed",0.75,0.0)==1,"original bleed save boundaries")
	var pool:=Balance.new()
	expect(Balance.threshold(&"guardian",true)>Balance.threshold(&"guardian",false),"executing guardian is harder to interrupt")
	expect(Balance.threshold(&"guardian",false)>Balance.threshold(&"armored",false) and Balance.threshold(&"armored",false)>Balance.threshold(&"bear",false),"distinct size/armour profiles")
	expect(not pool.hit(&"x",&"guardian",5,false,true) and pool.phase(&"x")==Balance.BUILD,"protected attack builds only")
	expect(pool.hit(&"x",&"guardian",5,true),"focused pressure breaks later telegraph")
	expect(pool.hit(&"y",&"bear",5,true),"different target independently staggers")
	for i in range(20):
		expect(not pool.hit(&"x",&"guardian",60,true) and pool.states[&"x"].left==Balance.ENEMY_TIME,"group pressure cannot refresh stagger")
	pool.advance(&"x",Balance.ENEMY_TIME)
	expect(pool.phase(&"x")==Balance.RESIST,"mandatory window")
	for i in range(20):
		expect(not pool.hit(&"x",&"guardian",100,true) and pool.states[&"x"].left==Balance.RESIST_TIME,"group cannot refresh resistance")
	pool.advance(&"x",Balance.RESIST_TIME)
	expect(pool.phase(&"x")==&"","natural recovery")
	var n:=game()
	expect(n.armory.claim_mine_axe() and n.combat.equip(Armory.MINE_AXE),"real equipped heavy hammer")
	expect(n.stream.ensure_region(&"forest"),"native forest")
	await physics_frame
	await physics_frame
	var bear: Dictionary={}
	for t in n.combat.all_threats():
		if t.id==&"bear_ruins": bear=t
	expect(not bear.is_empty() and is_instance_valid(bear.actor),"real bear")
	n.player.position=bear.actor.position+Vector2(-26,0)
	n._update_context()
	bear.windup=0.27
	bear.engaged=true
	var before: int=bear.hp
	var damaged: bool=n.combat.damage_threat(bear,bear.actor,{&"crush":2,&"fire":1},&"axe",n.player.position)
	expect(damaged and bear.hp==before-3 and n.combat.balance.phase(bear.id)==Balance.STAGGER,"live heavy hit breaks existing bear")
	expect(bear.windup==0.0 and bear.lunge==0.0 and bear.actor._warn_time==0.0,"actual attack and tell cancelled")
	n=await roundtrip(n,"p6c-native-balance")
	expect(n.combat.balance.phase(&"bear_ruins")==Balance.STAGGER and n.world_audit().valid,"no restore reset or asset duplication")
	var bad: Dictionary=n._snapshot.capture(n)
	bad.extensions.impact_balance[&"bear_ruins"].pressure=100
	expect(not n._snapshot.validate(bad).ok,"malformed impact state rejected")
	var hp: int=n.player.hp
	expect(n.combat.receive_player_hit({&"crush":1,&"magic":1},Vector2.RIGHT,false,true,5)==2 and n.player.hp==hp-2 and n.combat.player_staggered(),"same damage and poise contracts on player")
	n.combat.attack(Vector2.RIGHT)
	expect(n.combat._pending_weapon==&"" and not n.combat.begin_special(Vector2.RIGHT),"player cannot attack while staggered")
	n=await roundtrip(n,"p6c-player-balance")
	expect(n.combat.player_staggered(),"player balance restored")
	n.combat.balance.advance(&"player",Balance.PLAYER_TIME)
	expect(not n.combat.player_staggered() and n.combat.balance.phase(&"player")==Balance.RESIST,"bounded player recovery")
	n.free()
	await process_frame
	print("CARLOS_P6C_IMPACT "+JSON.stringify({"checks":checks,"errors":errors}))
	quit(0 if errors.is_empty() else 1)
