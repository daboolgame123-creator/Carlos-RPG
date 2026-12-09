extends "res://world/verify_wind_encounters.gd"
## Native movement and queued E interaction with one finite world item.
## Separate exact migration and rejection fixtures, no live save writes.
const Cache=preload("res://world/wind_cache.gd")

func cache_migration() -> void:
	label="armory v4 to v5"
	init_metrics()
	var n=game()
	var canonical: Dictionary=n._snapshot.capture(n)
	expect(n.armory.state.version==5 and n.armory.state.owners[Armory.WIND_SPEAR]==Armory.WIND_OWNER,"finite sealed genesis")
	expect(n.armory.owned_items()==[&"starter_sword"],"no free item")
	expect(not n._inspect_wind_cache() and not n.combat.equip(Armory.WIND_SPEAR) and n._snapshot.capture(n)==canonical,"remote access/equip rejected")
	var previous:=canonical.duplicate(true)
	previous.extensions.armory.version=4
	previous.extensions.armory.owners.erase(Armory.WIND_SPEAR)
	var before:=previous.duplicate(true)
	expect(n._snapshot.validate(previous).ok,"exact former ownership accepted")
	var restored=game(previous)
	expect(restored.load_result.ok and restored._snapshot.capture(restored)==canonical,"v4 migration adds only sealed identity")
	expect(previous==before,"caller not mutated")
	var bad:=canonical.duplicate(true)
	bad.extensions.armory.owners[Armory.WIND_SPEAR]=&"player"
	expect(not n._snapshot.validate(bad).ok,"unknown cache cannot have paid reward")
	bad=canonical.duplicate(true)
	bad.extensions.armory.owners[Armory.WIND_SPEAR]=&"oak"
	expect(not n._snapshot.validate(bad).ok,"undiscovered reward cannot be sold")
	bad=canonical.duplicate(true)
	bad.world.discovered.append(Cache.ID)
	expect(not n._snapshot.validate(bad).ok,"cache discovery outside known region")
	bad=canonical.duplicate(true)
	bad.extensions.armory.owners[&"starter_sword"]=Armory.WIND_OWNER
	expect(not n._snapshot.validate(bad).ok,"cache cannot hold arbitrary identities")
	bad=previous.duplicate(true)
	bad.world.discovered.append(&"wind")
	bad.world.discovered.append(Cache.ID)
	expect(not n._snapshot.validate(bad).ok,"old save cannot already know new secret")
	n.free()
	restored.free()
	await process_frame

func atlas_has_cache(n: Node) -> bool:
	for marker in n.atlas._listed:
		if marker.id==Cache.ID: return true
	return false

func cache_adventure() -> void:
	label="natural tower detour"
	init_metrics()
	var n=game()
	await at_wind(n,Vector2(510,-246))
	var view: Node2D=n.stream.loaded[&"wind"].get_node("WindCache")
	expect(is_instance_valid(view) and not view.revealed and not view.opened,"initial physical clue")
	var won: bool=await fight(n,WindIds[0],false,false)
	expect(won,"ordinary tower combat")
	if not won:
		release_controls()
		n.free()
		return
	for point: Vector2 in [Vector2(415,-261),Vector2(365,-261),Cache.POINT+Vector2(10,5)]:
		if not await walk_world(n,point):
			release_controls()
			n.free()
			return
	expect(Cache.ID not in n.discovered and not atlas_has_cache(n),"no automatic spoiler near cache")
	expect(n._near_wind_cache() and not n.combat._blocked(n.player.position,Cache.POINT),"reachable visible clue")
	var prior_xp: int=n.progression.state.total_xp
	var prior_goods: Dictionary=n.trade.player.duplicate(true)
	var prior_weapon: StringName=n.armory.state.equipped
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	expect(Cache.ID in n.discovered and view.revealed and not view.opened,"first E reveals chest")
	expect(n.armory.state.owners[Armory.WIND_SPEAR]==Armory.WIND_OWNER,"reveal grants no item")
	n._toggle_atlas()
	expect(atlas_has_cache(n),"new secret shown in atlas only after discovery")
	n.atlas.close()
	# The discovered-but-unclaimed state is itself a disk-valid boundary.
	var sealed: Dictionary=n._snapshot.capture(n)
	var store=Store.new(n._snapshot.validate,"user://saves/tests/wind-cache-"+str(Time.get_ticks_usec()))
	expect(store.write(sealed).ok,"revealed sealed cache save")
	var first: Dictionary=store.read()
	expect(first.ok and first.get("state",{})==sealed,"sealed disk parity")
	if first.ok:
		n.free()
		await process_frame
		n=game(first.state)
		view=n.stream.loaded[&"wind"].get_node("WindCache")
		expect(n.load_result.ok and n._snapshot.capture(n)==sealed and view.revealed and not view.opened,"revealed chest resumes sealed")
	await frame(n,Vector2.ZERO,false,Vector2.ZERO,true)
	expect(n.armory.state.owners[Armory.WIND_SPEAR]==&"player" and view.opened,"second E transfers item")
	expect(n.progression.state.total_xp==prior_xp and n.trade.player==prior_goods and n.armory.state.equipped==prior_weapon,"claim grants no unrelated XP/goods or autoequip")
	var claimed: Dictionary=n._snapshot.capture(n)
	expect(not n._inspect_wind_cache() and n._snapshot.capture(n)==claimed,"empty chest idempotent")
	expect(n.combat.equip(Armory.WIND_SPEAR),"normal equipment action")
	expect(n.combat.weapon_id==&"spear" and n.combat.weapon_profile(&"spear").range==76.0,"actual inherited spear profile")
	expect(Armory.base_profile(Armory.WIND_SPEAR).damage==Armory.base_profile(&"oak_spear").damage,"no damage tier")
	var saved: Dictionary=n._snapshot.capture(n)
	expect(store.write(saved).ok,"claimed save")
	var readback: Dictionary=store.read()
	expect(readback.ok and readback.get("state",{})==saved,"claimed disk parity")
	if readback.ok:
		n.free()
		await process_frame
		n=game(readback.state)
		view=n.stream.loaded[&"wind"].get_node("WindCache")
		expect(n.load_result.ok and n._snapshot.capture(n)==saved and view.revealed and view.opened,"claimed/equipped resumes")
		expect(not n._inspect_wind_cache(),"reloaded cache still empty")
		# A valid already-sold ownership fixture verifies the emptied state
		# derives from custody, not just whether the player owns the item.
		var sold:=saved.duplicate(true)
		sold.extensions.armory.owners[Armory.WIND_SPEAR]=&"oak"
		sold.extensions.armory.equipped=&"starter_sword"
		sold.combat.weapon_id=&"sword"
		sold.combat.effect._weapon=&"sword"
		sold.combat.effect._reach=Armory.base_profile(&"starter_sword").range
		expect(n._snapshot.validate(sold).ok,"sold identity valid only after discovery")
		expect(n.world_audit().valid,"final conservation")
	reports.append({"route":label,"combat":won,"frames":metrics.frames,"xp":n.progression.state.total_xp,"cache_discovered":Cache.ID in n.discovered,"reward_owner":n.armory.state.owners[Armory.WIND_SPEAR]})
	release_controls()
	n.free()
	await process_frame

func run() -> void:
	await cache_migration()
	await cache_adventure()
	print("CARLOS_WIND_CACHE ",JSON.stringify({"checks":checks,"errors":errors,"reports":reports}))
	quit(0 if errors.is_empty() else 1)
