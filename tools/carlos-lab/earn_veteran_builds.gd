extends "res://verify_combat_balance.gd"
## Earn the same pre-guardian state via the established real-input route.
## Spend only legitimate points in three independent restored characters.
func run() -> void:
	var out: String=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): out=arg.trim_prefix("--output=")
	if out.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	reset_metrics("veteran-earn-preboss")
	var n=game()
	connect_damage(n)
	var ready: bool=await west(n)
	if ready: ready=await east_until_guardian(n)
	var preboss: Dictionary={}
	if ready:
		expect(n.progression.state.total_xp==260 and n.progression.state.masteries[&"sword"].xp==260,"earned XP")
		expect(n.armory.state.equipped==Armory.CAVE_BLADE,"earned sword")
		expect(n._snapshot.validate(n._snapshot.capture(n)).ok and n.world_audit().valid,"earned state valid")
		preboss=n._snapshot.capture(n)
	n.free(); await process_frame
	expect(ready,"earn route")
	var rows: Array[Dictionary]=[]
	if ready and errors.is_empty():
		for build in ["base","balanced","damage"]:
			reset_metrics(build)
			n=game(preboss)
			expect(n.load_result.ok and n._snapshot.capture(n)==preboss,"exact preboss restore "+build)
			spend_build(n,build)
			var saved: Dictionary=n._snapshot.capture(n)
			var store=Store.new(n._snapshot.validate,"user://saves/tests/veteran-build-"+build)
			var write: Dictionary=store.write(saved)
			var read: Dictionary=store.read()
			expect(write.ok and read.ok and read.get("state",{})==saved and n.world_audit().valid,"earned allocated disk "+build)
			if write.ok and read.ok:
				rows.append({"build":build,"state":saved,"xp":n.progression.state.total_xp,"profile":n.combat.weapon_profile(&"sword"),"sha256":FileAccess.get_sha256(write.path)})
			n.free(); await process_frame
	expect(rows.size()==3,"three legal builds")
	var file:=FileAccess.open(out.path_join("earned-builds.bin"),FileAccess.WRITE)
	if file==null: expect(false,"build manifest write")
	else:
		file.store_var(rows)
		file.close()
	var result: Dictionary={"checks":checks,"errors":errors,"builds":rows.size()}
	print("CARLOS_VETERAN_EARN ",JSON.stringify(result))
	quit(0 if errors.is_empty() else 1)
