extends "res://lab_p5c_diagnostic.gd"
## Corrected-product gate reuses diagnostic fixtures verbatim, then makes
## the expected improvements mandatory. Historical P5C1 remains immutable.
func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output_dir=arg.trim_prefix("--output=")
	if output_dir.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	for policy in ["crossing","queue","pursuit"]: await group_case(policy)
	for layout in ["double","corner","corridor"]:
		for kind in [&"wolf",&"bear"]: await route_case(kind,layout)
	await boundary_case()
	for count in [1,4,8,16]: await cost_case(count)
	await group_rect42_case(false)
	await group_rect42_case(true)
	expect(group_rows.size()==3 and route_rows.size()==6 and cost_rows.size()==4 and rect42_rows.size()==2 and boundary_rows.size()==2,"complete corrected matrix")
	for row in group_rows:
		expect(row.max_penetration<=0.1 and row.overlap_ticks==0,"no new creature overlap "+row.policy)
		expect(row.player_penetration<=0.1,"no player body penetration "+row.policy)
		if row.policy=="pursuit": expect(row.player_escaped and row.player_hp>0,"player can maneuver among three live opponents")
		else: expect(row.arrived_tick>=0,"all legal group destinations reached "+row.policy)
	for row in route_rows:
		expect(row.witness and row.arrived_tick>=0 and row.unsafe_ticks==0,"legal compound/corridor return arrives "+row.kind+"/"+row.layout)
		if row.layout=="corridor":
			expect((row.narrow_cross_ticks>0)==(row.radius<9.0),"real body-size-dependent route")
	expect(not boundary_rows[0].returned_home,"direct route cannot bypass forbidden segment")
	var straight: Dictionary=rect42_rows[0]
	var side: Dictionary=rect42_rows[1]
	expect(side.escaped or side.returned,"native Rect42 player has a legal escape or return")
	expect(straight.other_contacts==0 and side.other_contacts==0,"native blocker identity remains classified")
	if not straight.returned:
		expect(straight.monster_contacts>0 and straight.terrain_contacts==0,"natural body block, not terrain jam in original route")
	var proof: Dictionary={"checks":checks,"errors":errors,"groups":group_rows,"routes":route_rows,"boundary":boundary_rows,"cost":cost_rows,"rect42":rect42_rows,"method":"same P5C1 fixtures, strict corrected contracts; actual 60Hz, CPU wall-clock samples not FPS"}
	write_trace("p5c-corrected",proof)
	print("CARLOS_P5C_CORRECTED_GATE ",JSON.stringify({"checks":checks,"errors":errors,"groups":group_rows,"routes":route_rows,"boundary":boundary_rows,"cost":cost_rows,"rect42":rect42_rows}))
	quit(0 if errors.is_empty() else 1)
