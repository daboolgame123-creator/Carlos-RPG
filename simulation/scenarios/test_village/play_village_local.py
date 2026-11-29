"""PLAY-31: actual offline seven-NPC village that Carlos can navigate.

Quick start (from simulation/):
    PYTHONPATH=src python scenarios/test_village/play_village_local.py

The entire session is a disposable, private SQLite world. No internet, no
network authentication, no autosave, no canonical Carlos story import.
"""
from __future__ import annotations

import json
import shlex
from pathlib import Path
from tempfile import TemporaryDirectory

from carlos_sim import LivingWorldEngine, SQLiteEventStore, TimeEngine, PlayerGateway
from carlos_sim.player_handoff import player_handoff
from carlos_sim.store import InvalidEvent, RevisionConflict, DuplicateCommand
from carlos_sim.time_engine import AdvanceLimitExceeded, SessionClosed
from play_physical_supply import WORLD, PLAYER, seed_physical_supply
from play_village_career_genesis import prepare_career_bakery_genesis
from play_village_economic_genesis import prepare_career_economy_genesis
from play_village_woodcutter_genesis import prepare_career_woodcutter_genesis
from play_village_charcoal_genesis import prepare_career_charcoal_genesis
from play_village_industry_genesis import prepare_career_industry_genesis
from play_village_industry_trade_genesis import prepare_career_industry_trade_genesis
from play_village_industry_autonomy_genesis import prepare_career_industry_autonomy_genesis
from play_village_farm_carpentry_genesis import prepare_career_farm_carpentry_genesis
from play_village_region_genesis import prepare_career_region_genesis
from play_village_river_genesis import prepare_career_river_genesis
from play_village_tools_genesis import prepare_career_tools_genesis
from play_village_ridge_farm_genesis import prepare_career_ridge_farm_genesis
from play_village_bakery_region_genesis import prepare_career_bakery_region_genesis
from play_village_regional_trader_genesis import prepare_career_regional_trader_genesis
from play_village_earned_trade_genesis import prepare_career_earned_trade_genesis
from play_village_net_genesis import prepare_career_net_genesis
from play_village_cove_genesis import prepare_career_cove_genesis
from play_village_cove_payroll_genesis import prepare_career_cove_payroll_genesis
from play_village_flax_genesis import prepare_career_flax_genesis
from play_village_crop_cycle_genesis import prepare_career_crop_cycle_genesis
from play_village_aquifer_genesis import prepare_career_aquifer_genesis
from play_village_abundant_well_genesis import prepare_career_abundant_well_genesis
from play_village_daily_needs_genesis import prepare_career_daily_needs_genesis
from play_village_earned_provisions_genesis import prepare_career_earned_provisions_genesis
from play_village_daily_livelihoods_genesis import prepare_career_daily_livelihoods_genesis

HELP = (
    "scene | look | remember | status | supplies | needs | offers | food | "
    "purchases | meals | gifts | conversations | quests | handoff | "
    "move <route-id> | wait <1-21600 seconds> | work <recipe-id> | "
    "talk <npc-id> <greeting|offer_help|request_help|threat> <words> | "
    "buy <offer-id> <quantity> <unit-price> | "
    "deposit <recipe-id> <resource> <quantity> | eat | rest | give <npc-id> <resource> <quantity> | "
    "forage | askfood <npc-id> <site-id> | "
    "accept <quest-id> | claim <quest-id> | help | quit"
)
MAX_WAIT = 21600


def create_session(db: SQLiteEventStore, clock: TimeEngine, *,
                   player_needs_enabled: bool = False,
                   career_demo: bool = False,
                   career_economy: bool = False,
                   career_woodcutter: bool = False,
                   career_charcoal: bool = False,
                   career_industry: bool = False,
                   career_industry_trade: bool = False,
                   career_industry_autonomy: bool = False,
                   career_farm_carpentry: bool = False,
                   career_region: bool = False,
                   career_river: bool = False,
                   career_tools: bool = False,
                   career_ridge_farm: bool = False,
                   career_bakery_region: bool = False,
                   career_regional_trader: bool = False,
                   career_earned_trade: bool = False,
                   career_net: bool = False,
                   career_cove: bool = False,
                   career_cove_payroll: bool = False,
                   career_flax: bool = False,
                   career_crop_cycle: bool = False,
                   career_aquifer: bool = False,
                   career_abundant_well: bool = False,
                   career_food_access: bool = False,
                   career_bounded_food_access: bool = False,
                   career_daily_needs: bool = False,
                   career_earned_provisions: bool = False,
                   career_daily_livelihoods: bool = False) -> PlayerGateway:
    """A physically bounded village; player controls only Carlos."""
    if type(career_demo) is not bool:
        raise ValueError("career_demo must be a trusted boolean setup flag")
    if type(career_economy) is not bool:
        raise ValueError("career_economy must be a trusted boolean setup flag")
    if type(career_woodcutter) is not bool:
        raise ValueError("career_woodcutter must be a trusted boolean setup flag")
    if type(career_charcoal) is not bool:
        raise ValueError("career_charcoal must be a trusted boolean setup flag")
    if type(career_industry) is not bool:
        raise ValueError('career_industry must be a trusted boolean setup flag')
    if type(career_industry_trade) is not bool:
        raise ValueError('career_industry_trade must be a trusted boolean setup flag')
    if type(career_industry_autonomy) is not bool:
        raise ValueError('career_industry_autonomy must be a trusted boolean setup flag')
    if type(career_farm_carpentry) is not bool:
        raise ValueError('career_farm_carpentry must be a trusted boolean setup flag')
    if type(career_region) is not bool:
        raise ValueError('career_region must be a trusted boolean setup flag')
    if type(career_river) is not bool:
        raise ValueError('career_river must be a trusted boolean setup flag')
    if type(career_tools) is not bool:
        raise ValueError('career_tools must be a trusted boolean setup flag')
    if type(career_ridge_farm) is not bool:
        raise ValueError('career_ridge_farm must be a trusted boolean setup flag')
    if type(career_bakery_region) is not bool:
        raise ValueError('career_bakery_region must be a trusted boolean setup flag')
    if type(career_regional_trader) is not bool:
        raise ValueError('career_regional_trader must be a trusted boolean setup flag')
    if type(career_earned_trade) is not bool:
        raise ValueError('career_earned_trade must be a trusted boolean setup flag')
    if type(career_net) is not bool:
        raise ValueError('career_net must be a trusted boolean setup flag')
    if type(career_cove) is not bool:
        raise ValueError('career_cove must be a trusted boolean setup flag')
    if type(career_cove_payroll) is not bool:
        raise ValueError('career_cove_payroll must be a trusted boolean setup flag')
    if type(career_flax) is not bool:
        raise ValueError('career_flax must be a trusted boolean setup flag')
    if type(career_crop_cycle) is not bool:
        raise ValueError('career_crop_cycle must be a trusted boolean setup flag')
    if type(career_aquifer) is not bool:
        raise ValueError('career_aquifer must be a trusted boolean setup flag')
    if type(career_abundant_well) is not bool:
        raise ValueError('career_abundant_well must be a trusted boolean setup flag')
    if type(career_food_access) is not bool:
        raise ValueError('career_food_access must be a trusted boolean setup flag')
    if type(career_bounded_food_access) is not bool:
        raise ValueError('career_bounded_food_access must be a trusted boolean setup flag')
    if type(career_daily_needs) is not bool:
        raise ValueError('career_daily_needs must be a trusted boolean setup flag')
    if type(career_earned_provisions) is not bool:
        raise ValueError('career_earned_provisions must be a trusted boolean setup flag')
    if type(career_daily_livelihoods) is not bool:
        raise ValueError('career_daily_livelihoods must be a trusted boolean setup flag')
    if sum((career_demo, career_economy, career_woodcutter, career_charcoal, career_industry, career_industry_trade, career_industry_autonomy, career_farm_carpentry, career_region, career_river, career_tools, career_ridge_farm, career_bakery_region, career_regional_trader, career_earned_trade, career_net, career_cove, career_cove_payroll, career_flax, career_crop_cycle, career_aquifer, career_abundant_well, career_food_access, career_bounded_food_access, career_daily_needs, career_earned_provisions, career_daily_livelihoods)) > 1:
        raise ValueError("career profiles are mutually exclusive")
    hook = (prepare_career_daily_livelihoods_genesis if career_daily_livelihoods else
            prepare_career_earned_provisions_genesis if career_earned_provisions else
            prepare_career_daily_needs_genesis if career_daily_needs else
            prepare_career_abundant_well_genesis if (career_abundant_well or career_food_access or career_bounded_food_access) else
            prepare_career_aquifer_genesis if career_aquifer else
            prepare_career_crop_cycle_genesis if career_crop_cycle else
            prepare_career_flax_genesis if career_flax else
            prepare_career_cove_payroll_genesis if career_cove_payroll else
            prepare_career_cove_genesis if career_cove else
            prepare_career_net_genesis if career_net else
            prepare_career_earned_trade_genesis if career_earned_trade else
            prepare_career_regional_trader_genesis if career_regional_trader else
            prepare_career_bakery_region_genesis if career_bakery_region else
            prepare_career_ridge_farm_genesis if career_ridge_farm else
            prepare_career_tools_genesis if career_tools else
            prepare_career_river_genesis if career_river else
            prepare_career_region_genesis if career_region else
            prepare_career_farm_carpentry_genesis if career_farm_carpentry else
            prepare_career_industry_autonomy_genesis if career_industry_autonomy else
            prepare_career_industry_trade_genesis if career_industry_trade else
            prepare_career_industry_genesis if career_industry else
            prepare_career_charcoal_genesis if career_charcoal else
            prepare_career_woodcutter_genesis if career_woodcutter else
            prepare_career_economy_genesis if career_economy else
            prepare_career_bakery_genesis if career_demo else None)
    seed_physical_supply(
        db, personal_food=2, harvest_yield=3,
        initial_market_food=2, playable_demo=True,
        player_needs_enabled=player_needs_enabled,
        trusted_genesis_hook=hook,
    )
    clock.open_session(WORLD)
    return PlayerGateway(
        db, clock, world_id=WORLD, player_id=PLAYER,
        engine=LivingWorldEngine(
            db, clock, max_events_per_advance=5000, decision_cooldown=3600,
            navigation_enabled=True, routines_enabled=True,
            survival_enabled=True, consumption_enabled=True,
            supply_enabled=True, economic_enabled=True,
            agriculture_enabled=True, economy_only_enabled=False,
            finite_aquifer_pumping_enabled=(career_aquifer or career_abundant_well or career_food_access or career_bounded_food_access or career_daily_needs or career_earned_provisions or career_daily_livelihoods),
            shopping_routes_enabled=(career_food_access or career_bounded_food_access or career_daily_needs or career_daily_livelihoods),
            seek_alternative_food_market_enabled=(career_food_access or career_bounded_food_access or career_daily_needs or career_daily_livelihoods),
            remember_unbought_stalls_enabled=(career_food_access or career_bounded_food_access or career_daily_needs or career_daily_livelihoods),
            bounded_shopping_legs_enabled=(career_bounded_food_access or career_daily_needs or career_daily_livelihoods),
            food_for_work_enabled=(career_earned_provisions or career_daily_livelihoods),
            merchant_food_wage_enabled=(career_earned_provisions or career_daily_livelihoods),
            signed_steward_wage_quote_release_enabled=(career_earned_provisions or career_daily_livelihoods),
            integrated_livelihoods_enabled=(career_earned_provisions or career_daily_livelihoods),
            multi_professional_markets_enabled=(career_charcoal or career_industry or career_industry_trade or career_industry_autonomy or career_farm_carpentry or career_region or career_river or career_tools or career_ridge_farm or career_bakery_region or career_regional_trader or career_earned_trade or career_net or career_cove or career_cove_payroll or career_flax or career_crop_cycle or career_aquifer or career_abundant_well or career_food_access or career_bounded_food_access or career_daily_needs or career_earned_provisions or career_daily_livelihoods),
            compound_procurement_enabled=(career_charcoal or career_industry or career_industry_trade or career_industry_autonomy or career_farm_carpentry or career_region or career_river or career_tools or career_ridge_farm or career_bakery_region or career_regional_trader or career_earned_trade or career_net or career_cove or career_cove_payroll or career_flax or career_crop_cycle or career_aquifer or career_abundant_well or career_food_access or career_bounded_food_access or career_daily_needs or career_earned_provisions or career_daily_livelihoods),
            retry_known_supplier_enabled=(career_industry_autonomy or career_farm_carpentry or career_region or career_river or career_tools or career_ridge_farm or career_bakery_region or career_regional_trader or career_earned_trade or career_net or career_cove or career_cove_payroll or career_flax or career_crop_cycle or career_aquifer or career_abundant_well or career_food_access or career_bounded_food_access or career_daily_needs or career_earned_provisions or career_daily_livelihoods),
            regional_food_peddler_enabled=(career_regional_trader or career_earned_trade or career_net or career_cove or career_cove_payroll or career_flax or career_crop_cycle or career_aquifer or career_abundant_well or career_food_access or career_bounded_food_access or career_daily_needs or career_earned_provisions or career_daily_livelihoods),
            offshift_steward_homeward_enabled=(career_net or career_cove or career_cove_payroll or career_flax or career_crop_cycle or career_aquifer or career_abundant_well or career_food_access or career_bounded_food_access or career_daily_needs or career_earned_provisions or career_daily_livelihoods),
            professional_full_life_enabled=(career_charcoal or career_industry or career_industry_trade or career_industry_autonomy or career_farm_carpentry or career_region or career_river or career_tools or career_ridge_farm or career_bakery_region or career_regional_trader or career_earned_trade or career_net or career_cove or career_cove_payroll or career_flax or career_crop_cycle or career_aquifer or career_abundant_well or career_food_access or career_bounded_food_access or career_daily_needs or career_earned_provisions or career_daily_livelihoods),
        ),
    )


def execute(gateway: PlayerGateway, line: str, serial: int):
    """Return a player-scoped gateway projection; never reveal WorldState."""
    words = shlex.split(line)
    if not words:
        return None
    verb, *args = words
    readonly = {
        "scene": gateway.inspect, "remember": gateway.recall,
        "status": gateway.status, "supplies": gateway.supplies,
        "needs": gateway.needs, "offers": gateway.offers,
        "food": gateway.check_food, "purchases": gateway.purchases,
        "meals": gateway.meals, "gifts": gateway.gifts,
        "conversations": gateway.conversations,
        "quests": gateway.quests,
    }
    if verb in readonly and not args:
        return readonly[verb]()
    if verb == "handoff" and not args:
        return player_handoff(gateway)
    if verb == "help" and not args:
        return HELP
    if verb in ("quit", "exit") and not args:
        return "quit"

    # Every actual command is a fresh, explicitly player-originated action.
    kwargs = {
        "command_id": f"village-{serial}",
        "expected_revision": gateway.store.load(gateway.world_id).revision,
    }
    if verb == "look" and not args:
        return gateway.observe(**kwargs)
    if verb == "move" and len(args) == 1:
        return gateway.move(args[0], **kwargs)
    if verb == "work" and len(args) == 1:
        return gateway.work(args[0], **kwargs)
    if verb == "wait" and len(args) == 1:
        seconds = int(args[0])
        if not 1 <= seconds <= MAX_WAIT:
            raise ValueError("wait must be from 1 to 21600 seconds")
        return gateway.wait(seconds, **kwargs)
    if verb == "talk" and len(args) >= 3:
        return gateway.interact(args[0], kind=args[1], text=" ".join(args[2:]), **kwargs)
    if verb == "accept" and len(args) == 1:
        return gateway.accept_quest(args[0], **kwargs)
    if verb == "claim" and len(args) == 1:
        return gateway.claim_quest(args[0], **kwargs)
    if verb == "buy" and len(args) == 3:
        return gateway.buy(args[0], int(args[1]), int(args[2]), **kwargs)
    if verb == "deposit" and len(args) == 3:
        return gateway.deposit_material(args[0], args[1], int(args[2]), **kwargs)
    if verb == "eat" and not args:
        return gateway.eat("food", **kwargs)
    if verb == "rest" and not args:
        return gateway.rest(**kwargs)
    if verb == "give" and len(args) == 3:
        return gateway.give(args[0], args[1], int(args[2]), **kwargs)
    if verb == "forage" and not args:
        return gateway.forage(**kwargs)
    if verb == "askfood" and len(args) == 2:
        return gateway.ask_food(args[0], args[1], **kwargs)
    raise ValueError("unknown command or arguments; type help")


def render(message):
    if message is None:
        return
    if isinstance(message, str):
        print(message)
    elif isinstance(message, dict):
        print(json.dumps(message, ensure_ascii=False, sort_keys=True))
    else:
        print(f"[t={message.time} rev={message.revision}] {message.status}")
        for name, detail in message.details.items():
            print(f"  {name}: {detail}")


def main():
    print("CARLOS / PLAY-31 — 7 autonomous NPCs, 5 places, real roads and finite resources")
    print("Offline disposable world: all events discarded on exit; NOT the canonical story.")
    print("Try: scene | move home-market | wait 90 | scene | offers | talk salma greeting Hello")
    print(HELP)
    with TemporaryDirectory(prefix="carlos-play31-") as folder:
        with SQLiteEventStore(Path(folder) / "demo.sqlite") as db:
            clock = TimeEngine(db)
            gateway = create_session(db, clock)
            serial = 0
            try:
                render(gateway.inspect())
                while True:
                    try:
                        line = input("carlos> ")
                    except (EOFError, KeyboardInterrupt):
                        break
                    if line.strip() in ("quit", "exit"):
                        break
                    try:
                        serial += 1
                        render(execute(gateway, line, serial))
                    except (ValueError, InvalidEvent, RevisionConflict,
                            DuplicateCommand, AdvanceLimitExceeded,
                            SessionClosed, PermissionError) as error:
                        print(f"Rejected: {error}")
            finally:
                clock.close_session(WORLD)
    print("Session ended. Temporary world destroyed; the story was never modified.")


if __name__ == "__main__":
    main()
