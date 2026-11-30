"""Bounded, atomic autonomous NPC lifecycle during explicitly requested play time.

This coordinator is opt-in: the ordinary TimeEngine remains a manual clock.
No wall-clock tasks, hidden knowledge, arbitrary scripts or real Carlos story data.
"""
from __future__ import annotations

from dataclasses import dataclass

from .actions import DURATIONS
from .domain import DomainEvent, WorldState, apply_event
from .npc import MIN_DECISION_COOLDOWN, choose_action
from .store import DuplicateCommand, InvalidEvent, SQLiteEventStore
from .time_engine import AdvanceLimitExceeded, TimeEngine
from .navigation import next_route, needs_survey
from .social_autonomy import MIN_SOCIAL_COOLDOWN, choose_social_intent
from .assistance_autonomy import choose_assistance_intent
from .consumption import choose_food_consumption, _meal_id
from .gathering import choose_gathering_intent
from .knowledge import make_observation_events, choose_food_sharing_round, known_food_sites
from .food_navigation import choose_food_route
from .market_navigation import (continue_known_market_target, choose_known_market_walk, choose_known_market_return,
                                wants_local_market)
from .routines import (
    choose_routine_route, is_work_shift, next_routine_boundary, routine_allows_work,
    signed_hungry_baker_return_allowed, keeper_must_stay_at_counter,
)
from .rumors import choose_rumor_round
from .agriculture import choose_local_growth
from .supply import choose_cargo_manifest, choose_courier_leg, next_courier_departure
from .production import choose_local_production_wage
from .economic_autonomy import (choose_local_production, choose_local_food_offer,
                                choose_local_food_purchase, choose_local_offer_retirement)


@dataclass(frozen=True)
class LivingAdvanceResult:
    state: WorldState
    requested_seconds: int
    elapsed_seconds: int
    remaining_seconds: int
    started_action_ids: tuple[str, ...]
    completed_action_ids: tuple[str, ...]
    fired_ids: tuple[str, ...]
    interrupted: bool
    event_count: int
    social_message_ids: tuple[str, ...] = ()
    assistance_transitions: tuple[tuple[str, str], ...] = ()
    meals_consumed: tuple[str, ...] = ()
    gathered_action_ids: tuple[str, ...] = ()
    knowledge_shares: tuple[str, ...] = ()
    economic_jobs: tuple[str, ...] = ()
    economic_offers: tuple[str, ...] = ()
    economic_trades: tuple[str, ...] = ()


class LivingWorldEngine:
    """Run NPC intentions/actions alongside an explicit in-world time command.

    One clock request is simulated in memory, then persisted as a single atomic
    event batch. An interruption commits *only* the portion through that signal.
    An event limit failure commits nothing, including any NPC decisions.
    """

    def __init__(self, store: SQLiteEventStore, clock: TimeEngine, *,
                 max_events_per_advance: int = 1000,
                 decision_cooldown: int = MIN_DECISION_COOLDOWN,
                 navigation_enabled: bool = False, social_enabled: bool = False,
                 social_cooldown: int = MIN_SOCIAL_COOLDOWN,
                 assistance_enabled: bool = False, aid_relay_enabled: bool = False,
                 consumption_enabled: bool = False,
                 survival_enabled: bool = False, gathering_enabled: bool = False,
                 foraging_enabled: bool = False, knowledge_enabled: bool = False,
                 food_navigation_enabled: bool = False,
                 scarcity_enabled: bool = False,
                 routines_enabled: bool = False,
                 rumors_enabled: bool = False,
                 economic_enabled: bool = False,
                 adaptive_market_enabled: bool = False,
                 agriculture_enabled: bool = False,
                 recurring_crops_enabled: bool = False,
                 economy_only_enabled: bool = False,
                 shopping_routes_enabled: bool = False,
                 supply_enabled: bool = False,
                 professional_procurement_enabled: bool = False,
                 multi_professional_markets_enabled: bool = False,
                 compound_procurement_enabled: bool = False,
                 professional_full_life_enabled: bool = False,
                 grain_material_procurement_enabled: bool = False,
                 early_courier_food_wage_enabled: bool = False,
                 market_sourced_wage_refill_enabled: bool = False,
                 farm_sourced_wage_refill_enabled: bool = False,
                 hungry_woodcutter_work_enabled: bool = False,
                 retry_known_supplier_enabled: bool = False,
                 remember_unbought_stalls_enabled: bool = False,
                 food_for_work_enabled: bool = False,
                 seek_alternative_food_market_enabled: bool = False,
                 food_peddler_enabled: bool = False,
                 regional_food_peddler_enabled: bool = False,
                 food_peddler_self_meal_reserve_enabled: bool = False,
                 finite_aquifer_pumping_enabled: bool = False,
                 merchant_food_wage_enabled: bool = False,
                 deferred_bakery_grain_wage_enabled: bool = False,
                 integrated_livelihoods_enabled: bool = False,
                 community_food_enabled: bool = False,
                 cashless_relief_walk_enabled: bool = False,
                 desperate_paid_harvest_enabled: bool = False,
                 reserve_signed_relief_offer_enabled: bool = False,
                 desperate_funded_planting_enabled: bool = False,
                 hungry_paid_baker_return_enabled: bool = False,
                 signed_steward_wage_quote_release_enabled: bool = False,
                 offshift_steward_homeward_enabled: bool = False,
                 local_emergency_courier_help_enabled: bool = False,
                 hunter_well_visit_enabled: bool = False,
                 local_market_freight_wage_enabled: bool = False,
                 resting_market_ration_enabled: bool = False):
        if clock.store is not store:
            raise ValueError('the clock and living-world coordinator must share a store')
        if type(max_events_per_advance) is not int or max_events_per_advance < 1:
            raise ValueError('max_events_per_advance must be a positive integer')
        if type(decision_cooldown) is not int or decision_cooldown < MIN_DECISION_COOLDOWN:
            raise ValueError('decision_cooldown must be at least 60 simulation seconds')
        self.store = store
        if (type(integrated_livelihoods_enabled) is not bool
                or (integrated_livelihoods_enabled and not (
                    economic_enabled and consumption_enabled and survival_enabled
                    and supply_enabled and professional_full_life_enabled))):
            raise ValueError("integrated livelihoods require full physical economy and needs")
        self.integrated_livelihoods_enabled = integrated_livelihoods_enabled
        self.clock = clock
        self.max_events_per_advance = max_events_per_advance
        if type(navigation_enabled) is not bool:
            raise ValueError("navigation_enabled must be boolean")
        self.decision_cooldown = decision_cooldown
        self.navigation_enabled = navigation_enabled
        if type(social_enabled) is not bool:
            raise ValueError("social_enabled must be a boolean")
        if type(social_cooldown) is not int or social_cooldown < MIN_SOCIAL_COOLDOWN:
            raise ValueError("social_cooldown must be at least 180 simulated seconds")
        self.social_enabled = social_enabled
        self.social_cooldown = social_cooldown
        if type(assistance_enabled) is not bool:
            raise ValueError("assistance_enabled must be boolean")
        self.assistance_enabled = assistance_enabled
        if (type(local_emergency_courier_help_enabled) is not bool
                or (local_emergency_courier_help_enabled
                    and not (economic_enabled and consumption_enabled
                             and survival_enabled and navigation_enabled))):
            raise ValueError('voluntary emergency courier assistance needs real economy, hunger, food consumption and navigation')
        self.local_emergency_courier_help_enabled = local_emergency_courier_help_enabled
        if (type(hunter_well_visit_enabled) is not bool or
                (hunter_well_visit_enabled and not local_emergency_courier_help_enabled)):
            raise ValueError("hunter well visit needs co-present authorized local assistance")
        self.hunter_well_visit_enabled = hunter_well_visit_enabled
        if (type(local_market_freight_wage_enabled) is not bool or
                (local_market_freight_wage_enabled and not
                 (integrated_livelihoods_enabled and supply_enabled and economic_enabled))):
            raise ValueError("local freight food wages require physical integrated economy and supply")
        self.local_market_freight_wage_enabled = local_market_freight_wage_enabled
        if (type(aid_relay_enabled) is not bool or
                (aid_relay_enabled and not (
                    assistance_enabled and consumption_enabled and survival_enabled
                    and navigation_enabled and economic_enabled))):
            raise ValueError("aid_relay_enabled requires assistance, consumption, "
                             "survival, navigation and economy; and boolean flag")
        self.aid_relay_enabled = aid_relay_enabled
        if type(consumption_enabled) is not bool:
            raise ValueError("consumption_enabled must be boolean")
        self.consumption_enabled = consumption_enabled
        if type(survival_enabled) is not bool:
            raise ValueError("survival_enabled must be boolean")
        self.survival_enabled = survival_enabled
        if type(gathering_enabled) is not bool:
            raise ValueError("gathering_enabled must be boolean")
        self.gathering_enabled = gathering_enabled
        if type(foraging_enabled) is not bool:
            raise ValueError("foraging_enabled must be boolean")
        self.foraging_enabled = foraging_enabled
        if type(knowledge_enabled) is not bool:
            raise ValueError("knowledge_enabled must be boolean")
        self.knowledge_enabled = knowledge_enabled
        if type(food_navigation_enabled) is not bool:
            raise ValueError("food_navigation_enabled must be boolean")
        if food_navigation_enabled and not (
                self.navigation_enabled and self.knowledge_enabled
                and self.foraging_enabled):
            raise ValueError(
                "food_navigation_enabled requires navigation_enabled, "
                "knowledge_enabled and foraging_enabled"
            )
        self.food_navigation_enabled = food_navigation_enabled
        if type(scarcity_enabled) is not bool:
            raise ValueError("scarcity_enabled must be boolean")
        if scarcity_enabled and not (self.food_navigation_enabled
                                    and self.assistance_enabled):
            raise ValueError(
                "scarcity_enabled requires food_navigation_enabled and assistance_enabled"
            )
        self.scarcity_enabled = scarcity_enabled
        if type(routines_enabled) is not bool:
            raise ValueError('routines_enabled must be boolean')
        if routines_enabled and not navigation_enabled:
            raise ValueError('routines_enabled requires navigation_enabled')
        self.routines_enabled = routines_enabled
        if type(rumors_enabled) is not bool:
            raise ValueError('rumors_enabled must be boolean')
        self.rumors_enabled = rumors_enabled
        if type(economic_enabled) is not bool:
            raise ValueError('economic_enabled must be boolean')
        self.economic_enabled = economic_enabled
        if (type(merchant_food_wage_enabled) is not bool or
                (merchant_food_wage_enabled and not (
                    economic_enabled and consumption_enabled))):
            raise ValueError("steward food wages require real economy and consumption")
        self.merchant_food_wage_enabled = merchant_food_wage_enabled
        if (type(signed_steward_wage_quote_release_enabled) is not bool
                or (signed_steward_wage_quote_release_enabled
                    and not merchant_food_wage_enabled)):
            raise ValueError('signed steward wage quote release requires enabled earned merchant food wages')
        self.signed_steward_wage_quote_release_enabled = signed_steward_wage_quote_release_enabled
        if (type(community_food_enabled) is not bool or
                (community_food_enabled and not (
                    economic_enabled and consumption_enabled and survival_enabled))):
            raise ValueError("community market food requires real economy and hunger")
        self.community_food_enabled = community_food_enabled
        if (type(resting_market_ration_enabled) is not bool
                or (resting_market_ration_enabled and not community_food_enabled)):
            raise ValueError("resting ration receipt requires signed local community food")
        self.resting_market_ration_enabled = resting_market_ration_enabled
        if (type(reserve_signed_relief_offer_enabled) is not bool
                or (reserve_signed_relief_offer_enabled and not community_food_enabled)):
            raise ValueError("owner-approved quote reallocation needs signed market relief")
        self.reserve_signed_relief_offer_enabled = reserve_signed_relief_offer_enabled
        if (type(cashless_relief_walk_enabled) is not bool
                or (cashless_relief_walk_enabled and not community_food_enabled)):
            raise ValueError("cashless relief walking requires signed community food policy")
        self.cashless_relief_walk_enabled = cashless_relief_walk_enabled
        if (type(desperate_paid_harvest_enabled) is not bool
                or (desperate_paid_harvest_enabled and not (
                    economic_enabled and agriculture_enabled
                    and survival_enabled and integrated_livelihoods_enabled))):
            raise ValueError("desperate paid harvest needs genuine agriculture and economy")
        self.desperate_paid_harvest_enabled = desperate_paid_harvest_enabled
        if (type(desperate_funded_planting_enabled) is not bool
                or (desperate_funded_planting_enabled and not (
                    desperate_paid_harvest_enabled and integrated_livelihoods_enabled
                    and agriculture_enabled and economic_enabled and survival_enabled))):
            raise ValueError("desperate_funded_planting_enabled requires actual paid harvest livelihood")
        self.desperate_funded_planting_enabled = desperate_funded_planting_enabled
        if (type(hungry_paid_baker_return_enabled) is not bool
                or (hungry_paid_baker_return_enabled and not (
                    economic_enabled and consumption_enabled and survival_enabled
                    and food_for_work_enabled and routines_enabled and navigation_enabled))):
            raise ValueError("hungry baker return needs genuine signed paid-work economy")
        self.hungry_paid_baker_return_enabled = hungry_paid_baker_return_enabled
        if (type(deferred_bakery_grain_wage_enabled) is not bool
                or (deferred_bakery_grain_wage_enabled and not (
                    supply_enabled and consumption_enabled
                    and economic_enabled and agriculture_enabled))):
            raise ValueError("deferred bakery payroll requires real physical production, consumption and supply")
        self.deferred_bakery_grain_wage_enabled = deferred_bakery_grain_wage_enabled
        if (type(food_for_work_enabled) is not bool
                or (food_for_work_enabled and not (
                    economic_enabled and consumption_enabled and survival_enabled))):
            raise ValueError("food-for-work requires economic, consumption and survival")
        self.food_for_work_enabled = food_for_work_enabled
        if (type(finite_aquifer_pumping_enabled) is not bool
                or (finite_aquifer_pumping_enabled
                    and not (economic_enabled and routines_enabled))):
            raise ValueError("finite aquifer needs true timed economic work")
        self.finite_aquifer_pumping_enabled = finite_aquifer_pumping_enabled
        if (type(food_peddler_enabled) is not bool
                or (food_peddler_enabled and not (
                    economic_enabled and navigation_enabled and
                    shopping_routes_enabled and routines_enabled))):
            raise ValueError("physical food peddler requires economy, routes and routines")
        self.food_peddler_enabled = food_peddler_enabled
        if (type(regional_food_peddler_enabled) is not bool or
                (regional_food_peddler_enabled and (food_peddler_enabled or not (
                    economic_enabled and navigation_enabled and routines_enabled
                    and consumption_enabled and survival_enabled and professional_full_life_enabled)))):
            raise ValueError('regional food trader requires full-life professions and a separate route')
        self.regional_food_peddler_enabled = regional_food_peddler_enabled
        from .food_peddler import LEGACY_ROUTE, REGIONAL_ROUTE
        self._food_peddler_route = REGIONAL_ROUTE if regional_food_peddler_enabled else LEGACY_ROUTE
        if (type(food_peddler_self_meal_reserve_enabled) is not bool or
                (food_peddler_self_meal_reserve_enabled and
                 not food_peddler_enabled)):
            raise ValueError("trader self-meal cargo reserve requires real food peddler")
        self.food_peddler_self_meal_reserve_enabled = food_peddler_self_meal_reserve_enabled
        if type(adaptive_market_enabled) is not bool or (adaptive_market_enabled and not economic_enabled):
            raise ValueError("adaptive_market_enabled requires economic_enabled=True")
        self.adaptive_market_enabled = adaptive_market_enabled
        if type(agriculture_enabled) is not bool or (agriculture_enabled and not economic_enabled):
            raise ValueError("agriculture_enabled requires boolean economic_enabled=True")
        if type(economy_only_enabled) is not bool or (economy_only_enabled and not agriculture_enabled):
            raise ValueError("economy_only_enabled requires agriculture_enabled")
        if (type(recurring_crops_enabled) is not bool or (recurring_crops_enabled
                and not (agriculture_enabled and navigation_enabled and routines_enabled
                         and consumption_enabled and survival_enabled))):
            raise ValueError("recurring crops require agriculture, navigation, routines, consumption and survival")
        self.recurring_crops_enabled = recurring_crops_enabled
        self.agriculture_enabled = agriculture_enabled
        self.economy_only_enabled = economy_only_enabled
        if type(shopping_routes_enabled) is not bool or (shopping_routes_enabled and not (
                (economy_only_enabled or professional_full_life_enabled)
                and navigation_enabled and consumption_enabled and survival_enabled)):
            raise ValueError(
                'shopping_routes_enabled requires focused economy or full-life '
                'professions, with navigation, consumption and survival'
            )
        self.shopping_routes_enabled = shopping_routes_enabled
        if (type(seek_alternative_food_market_enabled) is not bool
                or (seek_alternative_food_market_enabled and not (
                    shopping_routes_enabled and economic_enabled
                    and navigation_enabled))):
            raise ValueError("alternate food markets require genuine economic shopping roads")
        self.seek_alternative_food_market_enabled = seek_alternative_food_market_enabled
        if (type(remember_unbought_stalls_enabled) is not bool
                or (remember_unbought_stalls_enabled and not (
                    shopping_routes_enabled and professional_full_life_enabled))):
            raise ValueError(
                "remember_unbought_stalls_enabled requires full-life shopping"
            )
        self.remember_unbought_stalls_enabled = remember_unbought_stalls_enabled
        if (type(professional_procurement_enabled) is not bool or
                (professional_procurement_enabled and not (
                    economic_enabled and agriculture_enabled and economy_only_enabled
                    and navigation_enabled and routines_enabled
                    and not shopping_routes_enabled))):
            raise ValueError(
                "professional_procurement_enabled requires focused economic "
                "simulation, navigation, routines, and no concurrent hunger shopping"
            )
        self.professional_procurement_enabled = professional_procurement_enabled
        if (type(multi_professional_markets_enabled) is not bool or
                (multi_professional_markets_enabled and not (
                    economic_enabled and agriculture_enabled
                    and (economy_only_enabled or professional_full_life_enabled)
                    and navigation_enabled and routines_enabled
                    and (not shopping_routes_enabled or professional_full_life_enabled)
                    and not professional_procurement_enabled))):
            raise ValueError(
                'multi_professional_markets_enabled requires focused economy or full-life '
                'opt-in; separate procurement is incompatible, and concurrent shopping '
                'requires full-life professions'
            )
        self.multi_professional_markets_enabled = multi_professional_markets_enabled
        if (type(compound_procurement_enabled) is not bool or
                (compound_procurement_enabled and
                 not multi_professional_markets_enabled)):
            raise ValueError(
                "compound_procurement_enabled requires "
                "multi_professional_markets_enabled=True"
            )
        self.compound_procurement_enabled = compound_procurement_enabled
        if (type(retry_known_supplier_enabled) is not bool
                or (retry_known_supplier_enabled
                    and not compound_procurement_enabled)):
            raise ValueError("supplier retry requires actual compound procurement")
        self.retry_known_supplier_enabled = retry_known_supplier_enabled
        if (type(professional_full_life_enabled) is not bool or
                (professional_full_life_enabled and not (
                    multi_professional_markets_enabled
                    and compound_procurement_enabled
                    and economic_enabled and agriculture_enabled
                    and survival_enabled and consumption_enabled
                    and navigation_enabled and routines_enabled
                    and not economy_only_enabled))):
            raise ValueError(
                "professional_full_life_enabled requires full survival, "
                "consumption, navigation, routines and compound markets; "
                "economy_only is incompatible"
            )
        self.professional_full_life_enabled = professional_full_life_enabled
        if (type(grain_material_procurement_enabled) is not bool
                or (grain_material_procurement_enabled and not professional_full_life_enabled)):
            raise ValueError("grain material procurement requires full-life professions")
        self.grain_material_procurement_enabled = grain_material_procurement_enabled
        if (type(offshift_steward_homeward_enabled) is not bool
                or (offshift_steward_homeward_enabled and not (
                    professional_full_life_enabled and routines_enabled
                    and navigation_enabled))):
            raise ValueError('offshift steward homeward requires real work routines and navigation')
        self.offshift_steward_homeward_enabled = offshift_steward_homeward_enabled
        if (type(hungry_woodcutter_work_enabled) is not bool
                or (hungry_woodcutter_work_enabled
                    and not professional_full_life_enabled)):
            raise ValueError("hungry_woodcutter_work_enabled requires real full-life jobs")
        self.hungry_woodcutter_work_enabled = hungry_woodcutter_work_enabled
        if type(supply_enabled) is not bool or (supply_enabled and not agriculture_enabled):
            raise ValueError("supply_enabled requires opt-in agriculture_enabled")
        self.supply_enabled = supply_enabled
        if (type(early_courier_food_wage_enabled) is not bool
                or (early_courier_food_wage_enabled and not
                    (supply_enabled and consumption_enabled))):
            raise ValueError("early courier food wage requires true flag, supply and consumption")
        self.early_courier_food_wage_enabled = early_courier_food_wage_enabled
        if (type(market_sourced_wage_refill_enabled) is not bool
                or (market_sourced_wage_refill_enabled and not (
                    supply_enabled and consumption_enabled and economic_enabled
                    and early_courier_food_wage_enabled))):
            raise ValueError("market wage refill requires opt-in active paid economy")
        self.market_sourced_wage_refill_enabled = market_sourced_wage_refill_enabled
        if (type(farm_sourced_wage_refill_enabled) is not bool
                or (farm_sourced_wage_refill_enabled and not (
                    supply_enabled and consumption_enabled and economic_enabled
                    and early_courier_food_wage_enabled))):
            raise ValueError("farm wage renewal requires opted-in real paid supply economy")
        self.farm_sourced_wage_refill_enabled = farm_sourced_wage_refill_enabled

    def _professional_life_emergency(self, state: WorldState,
                                     npc_id: str) -> bool:
        """Safety/food/rest overrides optional material trade and production.

        This never gives the worker remote knowledge or changes reducer rules;
        only opt-in full-life NPCs use this precedence.
        """
        if not self.professional_full_life_enabled:
            return False
        from .npc import _injury_rest_decision
        needs = state.npcs[npc_id]["needs"]
        # PLAY48-M opt-in: a hungry *but still capable* woodcutter may
        # CHOOSE genuine paid work before severe hunger (90). Merely having
        # a real job does not transfer food/copper or override injuries,
        # danger, fatigue, or the engine's existing work limit of 89.
        # Default unchanged: hunger>=75 causes safety-first precedence.
        if (self.hungry_woodcutter_work_enabled
                and state.npcs[npc_id]["role"] == "woodcutter"
                and 75 <= needs["hunger"] < 90
                and needs["fatigue"] < 70 and needs["safety"] < 75):
            from .npc import _injury_rest_decision
            if _injury_rest_decision(state.injuries, npc_id) is None:
                return False
        # PLAY48 practical baker survival: at 75-89 hunger, a worker with
        # real local grain, a real oven and a safe available short shift may
        # complete a genuine baking job rather than being diverted into a
        # generic "work" action that produces neither food nor wages. The
        # existing production selector remains authoritative (including
        # injuries, fatigue, tools, stock, shift and signed food terms).
        # No exemption at hunger>=90 or unsafe/injured conditions.
        if (self.integrated_livelihoods_enabled
                and state.npcs[npc_id]["role"] == "baker"
                and 75 <= needs["hunger"] < 90
                and needs["fatigue"] < 70 and needs["safety"] < 75
                and _injury_rest_decision(state.injuries, npc_id) is None
                and choose_local_production(
                    state, npc_id,
                    agriculture_enabled=self.agriculture_enabled,
                    finite_aquifer_enabled=self.finite_aquifer_pumping_enabled,
                ) is not None):
            return False
        return (needs["hunger"] >= 75 or needs["fatigue"] >= 70
                or needs["safety"] >= 75
                or _injury_rest_decision(state.injuries, npc_id) is not None)

    def advance(self, world_id: str, *, seconds: int, command_id: str,
                expected_revision: int,
                player_observer_id: str | None = None) -> LivingAdvanceResult:
        self.clock._require_session(world_id)
        if type(seconds) is not int or seconds <= 0:
            raise ValueError('seconds must be a positive integer')
        if not isinstance(command_id, str) or not command_id:
            raise ValueError('command ID is required')
        if type(expected_revision) is not int or expected_revision < 0:
            raise ValueError('expected revision must be nonnegative')
        if self.store.db.execute('SELECT 1 FROM commands WHERE world_id=? AND command_id=?',
                                 (world_id, command_id)).fetchone():
            raise DuplicateCommand('living-world command already executed')
        original = self.store.load(world_id)
        if original.revision != expected_revision:
            from .store import RevisionConflict
            raise RevisionConflict(f'expected {expected_revision}, current {original.revision}')
        if player_observer_id is not None:
            if (type(player_observer_id) is not str
                    or not command_id.startswith('player-wait:')
                    or player_observer_id not in original.entities
                    or original.entities[player_observer_id]['controller'] != 'player'):
                raise PermissionError('witness must be an existing player during their wait')
        target = original.time + seconds
        current = original
        expense_contracts = any('input_expenses' in r for r in original.production_recipes.values())
        events: list[DomainEvent] = []
        started: list[str] = []
        completed: list[str] = []
        fired: list[str] = []
        interrupted = False
        social_messages: list[str] = []
        assistance_transitions: list[tuple[str, str]] = []
        meals_consumed: list[str] = []
        recorded_player_sighting = False
        gathered_actions: list[str] = []
        knowledge_shares: list[str] = []
        economic_jobs: list[str] = []
        economic_offers: list[str] = []
        economic_trades: list[str] = []

        def append(event: DomainEvent, *, action_capability: bool = False,
                   movement_capability: bool = False,
                   social_capability: bool = False,
                   assistance_capability: bool = False,
                   consumption_capability: bool = False,
                   survival_capability: bool = False,
                   production_capability: bool = False,
                   market_capability: bool = False,
                   agriculture_capability: bool = False,
                   supply_capability: bool = False) -> None:
            nonlocal current
            # Keep the entire high-level command fail-closed and bounded.
            if len(events) >= self.max_events_per_advance:
                raise AdvanceLimitExceeded('autonomous simulation event budget exhausted')
            try:
                current = apply_event(current, event, action_authorized=action_capability,
                                      movement_authorized=movement_capability,
                                      social_authorized=social_capability,
                                      assistance_authorized=assistance_capability,
                                      consumption_authorized=consumption_capability,
                                      survival_authorized=survival_capability,
                                      production_authorized=production_capability,
                                      market_authorized=market_capability,
                                      agriculture_authorized=agriculture_capability,
                                      supply_authorized=supply_capability)
            except (ValueError, TypeError) as exc:
                raise InvalidEvent(str(exc)) from exc
            events.append(event)

        def settle_expenses():
            if not expense_contracts:
                return
            from .workshop_expenses import choose_payment
            while (payment := choose_payment(current)) is not None:
                append(DomainEvent('WorkshopExpensePaid', None,
                    'repay actual delivered purchase from unreserved local employer cash',
                    current.time, payment), production_capability=True, market_capability=True)

        while True:
            # Scheduled occurrences at the current tick always have priority
            # over newly planned NPC decisions. Stable ordering is persisted.
            due = sorted(((ident, item) for ident, item in current.scheduled.items()
                          if item['due'] == current.time),
                         key=lambda x: (x[1]['order'], x[0]))
            if due:
                ident, item = due[0]
                append(DomainEvent('ScheduledEventFired', None,
                                   'scheduled signal became due', current.time, {'id': ident}))
                fired.append(ident)
                if '__npc_action_id' in item['payload']:
                    finished_id = item['payload']['__npc_action_id']
                    completed.append(finished_id)
                    if self.gathering_enabled:
                        # The scheduled investigate completion is authoritative:
                        # its event has already projected effort and time cost.
                        # Each contender now observes ONLY the remaining food
                        # at its own site, in durable due-signal order.
                        intent = choose_gathering_intent(current, finished_id)
                        if intent is not None:
                            append(DomainEvent(
                                'NPCFoodGathered', intent.npc_id,
                                'autonomous local recovery after completed investigation',
                                current.time,
                                {'npc_id': intent.npc_id,
                                 'action_id': intent.action_id,
                                 'site_id': intent.site_id}),
                                action_capability=True)
                            gathered_actions.append(intent.action_id)
                    if self.knowledge_enabled:
                        action_info = current.actions.get(finished_id) if isinstance(finished_id, str) else None
                        if (action_info is not None and action_info["action"] == "forage"
                                and action_info["status"] == "completed"):
                            who = action_info["npc_id"]
                            site = current.entities[who]["location_id"]
                            for event in make_observation_events(current, who, site, current.time, 'forage'):
                                append(event)
                                if event.event_type == 'NPCInformationDelivered':
                                    knowledge_shares.append(event.data['delivery_id'])
                # A travel completion has a "__npc_travel_id" payload, never
                # "__npc_action_id". Handle it as a sibling of action completion
                # so arrival observations cannot be skipped.
                if '__npc_travel_id' in item['payload'] and self.knowledge_enabled:
                    travel_id = item['payload']['__npc_travel_id']
                    travel = current.travels.get(travel_id) if isinstance(travel_id, str) else None
                    if (travel is not None and travel['status'] == 'arrived'
                            and travel['arrived_at'] == current.time):
                        who = travel['npc_id']
                        site = current.entities[who]['location_id']
                        for event in make_observation_events(current, who, site, current.time, 'arrival'):
                            append(event)
                            if event.event_type == 'NPCInformationDelivered':
                                knowledge_shares.append(event.data['delivery_id'])
                if item['interrupt']:
                    interrupted = True
                    break
                continue

            busy = {a['npc_id'] for a in current.actions.values()
                    if a['status'] == 'running'}
            busy.update(t['npc_id'] for t in current.travels.values()
                        if t['status'] == 'traveling')
            busy.update(j['npc_id'] for j in current.production_jobs.values()
                        if j['status'] == 'running')
            def eat_owned_food(npc_id):
                nonlocal recorded_player_sighting
                quantity = choose_food_consumption(current, npc_id)
                if quantity is None:
                    return
                if player_observer_id is not None:
                    from .movement import _in_transit, _visible
                    raw = current.to_dict()
                    place = raw['entities'][player_observer_id]['location_id']
                    if (not _in_transit(raw, player_observer_id)
                            and not _in_transit(raw, npc_id)
                            and place == raw['entities'][npc_id]['location_id']):
                        append(DomainEvent('PlayerObserved', player_observer_id,
                            'player witnessed a nearby NPC eating', current.time,
                            {'location_id': place, 'occupants': _visible(raw, place)}),
                            movement_capability=True)
                        recorded_player_sighting = True
                meal_id = _meal_id(npc_id, current.time)
                append(DomainEvent('NPCFoodConsumed', npc_id,
                    'NPC ate owned food before a new optional commitment', current.time,
                    {'id': meal_id, 'npc_id': npc_id, 'quantity': quantity}),
                    consumption_capability=True)
                meals_consumed.append(meal_id)

            if self.integrated_livelihoods_enabled:
                for npc_id in sorted(current.npcs):
                    eat_owned_food(npc_id)
                if self.food_for_work_enabled:
                    # Settle an ALREADY COMPLETED baker's signed food wage
                    # before a freight courier loads the only remaining loaf
                    # for market. Existing stock quotes, cargo reservations,
                    # earned barter and 36h wage cooldown remain protected by
                    # choose_site_food_wage and the strict payment reducer.
                    # The normal later salary loop will never double pay.
                    from .food_for_work import choose_site_food_wage
                    for job_id in sorted(current.production_jobs):
                        job = current.production_jobs[job_id]
                        if job["site_id"] != "bakery":
                            continue
                        portions = choose_site_food_wage(current, job_id)
                        if portions is None:
                            continue
                        append(DomainEvent("ProductionFoodWagePaid", None,
                            "real baker's completed-job meal before outbound freight",
                            current.time, {"job_id": job_id, "amount": portions}),
                            production_capability=True)
                        eat_owned_food(job["npc_id"])
            if self.supply_enabled:
                # A courier may transfer exactly one local unit at an authentic
                # stop and then traverse a physically configured adjacent road.
                for courier in sorted(current.supply_circuits):
                    if self.local_market_freight_wage_enabled:
                        from .freight_payroll import (
                            choose_local_market_freight_agreement,
                            choose_market_wage_quote_retirement)
                        if choose_local_market_freight_agreement(current, courier):
                            employer = current.market_stalls["market"]["keeper_id"]
                            append(DomainEvent("LocalFreightFoodAgreementSigned", employer,
                                "present employer signs earned market food wage for authentic grain freight",
                                current.time,
                                {"courier_id": courier, "site_id": "market",
                                 "resource": "food", "interval_seconds": 12 * 3600}),
                                market_capability=True, supply_capability=True)
                        old_quote = choose_market_wage_quote_retirement(current, courier)
                        if old_quote is not None:
                            append(DomainEvent("MarketOfferClosed",
                                current.market_stalls["market"]["keeper_id"],
                                "owner retires stale unsold market quote to honor physical freight wage",
                                current.time, {"id": old_quote}), market_capability=True)
                    if self.integrated_livelihoods_enabled:
                        from .freight_payroll import choose_payment
                        earned = choose_payment(current, courier)
                        if earned is not None:
                            append(DomainEvent('RecurringFreightWagePaid', None,
                                'local food for independently recorded physical freight',
                                current.time, {'courier_id': courier, 'delivery': earned}),
                                supply_capability=True)
                            eat_owned_food(courier)
                    # At this REAL worksite settle a proved worker wage
                    # BEFORE reserving the next market-bound food parcel.
                    # This is not salary priority over any *posted* customer
                    # quote: _available_site_food already excludes those
                    # commitments, farm barter and courier custody.
                    # No food is created and no route is changed.
                    if self.deferred_bakery_grain_wage_enabled:
                        from .deferred_bakery_payroll import choose_deferred_bakery_payment
                        earned = choose_deferred_bakery_payment(current, courier)
                        if earned is not None:
                            cid, service = earned
                            append(DomainEvent("CourierBakeryDeferredFoodPaid", None,
                                "local owned surplus after a later genuine bakery batch "
                                "for a prior authenticated grain delivery",
                                current.time, {"id": cid, "courier_id": courier,
                                               "service_deliveries": service,
                                               "amount": 1}),
                                supply_capability=True, production_capability=True)
                    for _ in range(2):
                        # One authoritative manifest for both policy and
                        # reducer. A signed grain/bread farm-return leg can
                        # carry actual FOOD instead of the old index-4 COPPER.
                        # Never guess cargo type from the fixed stop index.
                        manifest = choose_cargo_manifest(current, courier)
                        if manifest is None:
                            break
                        act, resource = manifest
                        append(DomainEvent(act, courier,
                                           "courier physically transfers known local owned cargo",
                                           current.time,
                                           {"courier_id": courier,
                                            "resource": resource}),
                               supply_capability=True)
                        if (self.local_market_freight_wage_enabled
                                and act == 'SupplyCargoDelivered'):
                            from .freight_payroll import choose_market_wage_quote_retirement
                            old_quote = choose_market_wage_quote_retirement(current, courier)
                            if old_quote is not None:
                                append(DomainEvent("MarketOfferClosed",
                                    current.market_stalls["market"]["keeper_id"],
                                    "owner retires unpaid quote for actual delivered cargo wage",
                                    current.time, {"id": old_quote}), market_capability=True)
                        if (self.integrated_livelihoods_enabled
                                and act == 'SupplyCargoDelivered'):
                            # The newly recorded service must settle BEFORE
                            # this loop can reserve a second outgoing parcel.
                            from .freight_payroll import choose_payment
                            earned = choose_payment(current, courier)
                            if earned is not None:
                                append(DomainEvent('RecurringFreightWagePaid', None,
                                    'earned local wage before the next cargo reservation',
                                    current.time, {'courier_id': courier, 'delivery': earned}),
                                    supply_capability=True)
                            eat_owned_food(courier)
                        if (self.early_courier_food_wage_enabled
                                and act == "SupplyCargoDelivered"
                                and resource == "water"):
                            # Water must actually arrive at the farm first.
                            # Its OWN prepaid bread is already escrowed in
                            # that exact farm contract; this is not an in-world
                            # market→field teleport or a second wage for idling.
                            from .courier_provisions import choose_courier_provision
                            earned = choose_courier_provision(current, courier)
                            if (earned is not None
                                    and current.courier_provisions[earned[0]]["payer_site"]
                                    == current.supply_circuits[courier]["stops"][1]):
                                append(DomainEvent("CourierProvisionPaid", None,
                                    "farm's already-owned bread for a real water delivery",
                                    current.time, {"id": earned[0],
                                                   "courier_id": courier,
                                                   "service_deliveries": earned[1],
                                                   "proof": "farm_water_delivery"}),
                                    supply_capability=True)
                        if (self.early_courier_food_wage_enabled
                                and act == "SupplyCargoDelivered"
                                and resource == "grain"):
                            # The bakery must have PRE-FUNDED its own in-kind
                            # wage at genesis. No transfer from a distant
                            # market and no pay without a real local grain
                            # delivery in this very atomic command.
                            from .courier_provisions import choose_courier_provision
                            earned = choose_courier_provision(current, courier)
                            if (earned is not None
                                    and current.courier_provisions[earned[0]]["payer_site"]
                                    == "bakery"):
                                append(DomainEvent("CourierProvisionPaid", None,
                                    "one pre-funded bakery loaf after delivered grain",
                                    current.time, {"id": earned[0],
                                                   "courier_id": courier,
                                                   "service_deliveries": earned[1],
                                                   "proof": "bakery_grain_delivery"}),
                                    supply_capability=True)
                        if act == "SupplyCargoDelivered" and resource == "food":
                            from .courier_provisions import choose_courier_provision
                            eligible = choose_courier_provision(current, courier)
                            if eligible is not None:
                                contract_id, service_number = eligible
                                append(DomainEvent("CourierProvisionPaid", None,
                                    "one signed escrowed loaf for completed physical food delivery",
                                    current.time, {"id": contract_id,
                                                   "courier_id": courier,
                                                   "service_deliveries": service_number}),
                                    supply_capability=True)
                            elif self.market_sourced_wage_refill_enabled:
                                # Only this worker's old SIGNED market contract
                                # may claim one MORE authentic, on-site,
                                # employer-owned loaf after actually delivering
                                # customer food. Keep a saleable market loaf
                                # and prove all 3 events in the SAME command.
                                from .courier_provisions import choose_market_owned_food_refill
                                refill = choose_market_owned_food_refill(current, courier)
                                if refill is not None:
                                    contract_id, service_number = refill
                                    append(DomainEvent("CourierProvisionReplenished", None,
                                        "real local market food covers newly earned wage",
                                        current.time, {"id": contract_id,
                                                       "courier_id": courier,
                                                       "service_deliveries": service_number}),
                                        supply_capability=True)
                                    append(DomainEvent("CourierProvisionPaid", None,
                                        "re-funded personally earned loaf from local market",
                                        current.time, {"id": contract_id,
                                                       "courier_id": courier,
                                                       "service_deliveries": service_number}),
                                        supply_capability=True)
                        if (self.farm_sourced_wage_refill_enabled
                                and act == "SupplyCargoDelivered" and resource == "food"):
                            # The return leg arrived physically at FARM.
                            # Only a specifically PRE-SIGNED higher wage
                            # ceiling permits a single genuine returned
                            # loaf to enter escrow; NO immediate worker pay.
                            from .courier_provisions import choose_farm_owned_food_refill
                            refill = choose_farm_owned_food_refill(current, courier)
                            if refill is not None:
                                contract_id, service_number = refill
                                append(DomainEvent("CourierFarmProvisionReplenished", None,
                                    "farm escrows an owned returned loaf against future water service",
                                    current.time, {"id": contract_id,
                                                   "courier_id": courier,
                                                   "service_deliveries": service_number}),
                                    supply_capability=True)
                    # H3 opt-in: a worker PHYSICALLY present at the hiring
                    # market after completed real supply receipts may collect
                    # one previously reserved employer loaf before food is
                    # necessarily available for delivery. No site stock is
                    # read remotely; the employer already debited this food
                    # when the trusted contract was signed. The reducer
                    # verifies active circuit, local physical presence,
                    # recorded service count and distinct paid receipt.
                    if self.integrated_livelihoods_enabled:
                        from .freight_payroll import choose_payment
                        earned = choose_payment(current, courier)
                        if earned is not None:
                            append(DomainEvent('RecurringFreightWagePaid', None,
                                'local earned freight wage after genuine delivery',
                                current.time, {'courier_id': courier, 'delivery': earned}),
                                supply_capability=True)
                        eat_owned_food(courier)
                    if self.early_courier_food_wage_enabled:
                        from .courier_provisions import choose_courier_provision
                        eligible = choose_courier_provision(current, courier)
                        if (eligible is not None
                                and current.courier_provisions[eligible[0]]["payer_site"]
                                == "market") and any(
                                e.event_type == "SupplyCargoDelivered"
                                and e.actor_id == courier
                                and e.data.get("courier_id") == courier
                                and e.data.get("resource") in ("water", "grain", "food")
                                and e.time <= current.time for e in events):
                            # Same-command receipts are indispensable:
                            # an employer cannot pay on the basis of an
                            # unverified prior-command or forged delivery.
                            contract_id, service_number = eligible
                            append(DomainEvent("CourierProvisionPaid", None,
                                "contracted courier earns real market food after completed service",
                                current.time, {"id": contract_id,
                                               "courier_id": courier,
                                               "service_deliveries": service_number,
                                               "proof": "prior_market_service"}),
                                supply_capability=True)
                    # A documented grain worker may wait ON SITE for up to
                    # one real simulated hour while a bakery completes later
                    # bread; no opening-loaf escrow or route teleport.
                    # Once paid, or if no bread becomes available, she resumes
                    # her genuine known-road circuit. Default mode unchanged.
                    if self.deferred_bakery_grain_wage_enabled:
                        from .deferred_bakery_payroll import courier_waits_for_due_bakery_food
                        if courier_waits_for_due_bakery_food(current, courier):
                            continue
                    # Survey only the currently visible adjacent roads
                    # BEFORE selecting the next leg. Otherwise an existing
                    # navigation profile blocks discovery of the next road.
                    if self.integrated_livelihoods_enabled:
                        from .freight_payroll import waits_for_local_payment
                        if waits_for_local_payment(current, courier):
                            busy.add(courier)
                            continue
                    if needs_survey(current, courier):
                        append(DomainEvent("NPCNavigationSurveyed", courier,
                            "courier learns locally adjacent professional road",
                            current.time, {"npc_id": courier}),
                            movement_capability=True)
                    journey = choose_courier_leg(current, courier)
                    if journey is None:
                        continue
                    rid, origin, destination, due_at = journey
                    tid = f"supply-trip:{courier}:{current.time}"
                    sid = "npc-travel:" + tid
                    if tid in current.travels or sid in current.scheduled:
                        raise InvalidEvent("duplicate professional cargo journey")
                    append(DomainEvent("ScheduledEventCreated", None,
                        "authentic scheduled courier arrival", current.time,
                        {"id": sid, "due": due_at,
                         "order": current.next_schedule_order, "kind": "signal",
                         "payload": {"__npc_travel_id": tid},
                         "interrupt": False}), movement_capability=True)
                    append(DomainEvent("NPCTravelStarted", courier,
                        "courier traverses one surveyed adjacent road", current.time,
                        {"id": tid, "npc_id": courier,
                         "route_id": rid, "origin": origin,
                         "destination": destination, "due": due_at,
                         "schedule_id": sid}), movement_capability=True)
                    busy.add(courier)
            # A player's explicitly contracted production job belongs to the
            # action they started, even in worlds where autonomous NPC trade
            # is disabled. Settle only its existing funded site wage; this
            # does not enable any NPC market or production policy.
            for job_id in sorted(current.production_jobs):
                job = current.production_jobs[job_id]
                recipe = current.production_recipes[job["recipe_id"]]
                if recipe.get("player_worker_id") != job["npc_id"]:
                    continue
                wage = choose_local_production_wage(current, job_id)
                if wage is None:
                    continue
                append(DomainEvent("ProductionWagePaid", None,
                    "funded wage for completed player-contracted work",
                    current.time, {"job_id": job_id, "amount": wage}),
                    production_capability=True)
            if self.recurring_crops_enabled:
                # A delivered input must be visible to the SAME-tick work pass.
                # Otherwise an arbitrary player wait boundary delays planting.
                from .farm_water import water_intent
                for field in sorted(current.farm_plots):
                    access = current.farm_plots[field].get('water_access')
                    if access is not None and water_intent(current, field) == ('FarmWaterDelivered', None):
                        append(DomainEvent('FarmWaterDelivered', access['worker_id'],
                            'farmer delivers carried water before local planting decisions',
                            current.time, {'site_id': field}), agriculture_capability=True)
            if self.economic_enabled:
                # PLAY-41: money already walked by a real courier can pay
                # *one completed, pre-agreed job* locally. A job remains
                # unpaid without site funds or a physically present worker.
                # Settlement happens before new production reservations.
                for job_id in sorted(current.production_jobs):
                    wage = choose_local_production_wage(current, job_id)
                    if wage is None:
                        continue
                    append(DomainEvent("ProductionWagePaid", None,
                        "locally funded, one-time completed labor receipt",
                        current.time, {"job_id": job_id, "amount": wage}),
                        production_capability=True)
                settle_expenses()
                if self.food_for_work_enabled:
                    # Only a completed job at its original, local worksite.
                    # Existing customer quotes and cargo remain protected.
                    from .food_for_work import choose_site_food_wage
                    for job_id in sorted(current.production_jobs):
                        portions = choose_site_food_wage(current, job_id)
                        if portions is None:
                            continue
                        append(DomainEvent("ProductionFoodWagePaid", None,
                            "real local employer food for completed labor",
                            current.time, {"job_id": job_id, "amount": portions}),
                            production_capability=True)
                if self.community_food_enabled:
                    from .community_food import choose_market_ration
                    if self.reserve_signed_relief_offer_enabled:
                        from .community_food import choose_market_relief_quote_retirement
                        old_quote = choose_market_relief_quote_retirement(
                            current, preserve_paid_wage_quote_age=
                            self.local_market_freight_wage_enabled)
                        if old_quote is not None:
                            keeper = current.market_stalls["market"]["keeper_id"]
                            append(DomainEvent('MarketOfferClosed', keeper,
                                'on-site owner reassigns aged unsold offer to signed relief',
                                current.time, {'id': old_quote}),
                                market_capability=True)
                    recipient = choose_market_ration(
                        current,
                        receive_while_resting=self.resting_market_ration_enabled)
                    if recipient is not None:
                        from .community_food import _resting_recipient_on_site
                        receiving_during_rest = (
                            self.resting_market_ration_enabled
                            and _resting_recipient_on_site(
                                current.to_dict(), recipient))
                        ration = {"site_id": "market",
                                  "recipient_id": recipient, "amount": 1}
                        if receiving_during_rest:
                            ration["receive_while_resting"] = True
                        reason = (
                            "market-owned unquoted ration for present penniless hungry resident"
                            if not receiving_during_rest else
                            "owner transfers an actual unquoted ration to a co-present resting resident")
                        append(DomainEvent("MarketCommunityRationIssued", None,
                            reason, current.time, ration), market_capability=True)
                        # The loaf is now the resting resident's *owned* good.
                        # Eating is separately forbidden until their scheduled
                        # rest completes; no meal or hunger is forged here.
                        if not receiving_during_rest:
                            eat_owned_food(recipient)
                if (self.professional_procurement_enabled or
                        self.multi_professional_markets_enabled):
                    from .professional_trade import choose_workshop_input_deposit
                    if self.multi_professional_markets_enabled:
                        from .multi_professional_trade import (
                            choose_workshop_material_deposit)
                        from functools import partial
                        choose_workshop_input_deposit = partial(
                            choose_workshop_material_deposit,
                            include_grain=self.grain_material_procurement_enabled)
                    if self.compound_procurement_enabled:
                        from .compound_professional_trade import (
                            has_compound_recipe, choose_compound_deposit)
                        old_deposit = choose_workshop_input_deposit
                        def choose_workshop_input_deposit(state, worker):
                            return (choose_compound_deposit(state, worker)
                                    if has_compound_recipe(state, worker)
                                    else old_deposit(state, worker))
                    # A purchased bag item is still private property until
                    # physically deposited; only then may ordinary production
                    # consume workshop-owned grain on the same local tick.
                    for worker_id in sorted(current.npcs):
                        if self._professional_life_emergency(current, worker_id):
                            continue
                        intent = choose_workshop_input_deposit(current, worker_id)
                        if intent is None:
                            continue
                        if expense_contracts:
                            from .workshop_expenses import choose_delivery
                            signed, delivery = choose_delivery(current, worker_id,
                                intent.site_id, intent.resource, intent.quantity)
                            if signed:
                                if delivery is not None:
                                    append(DomainEvent('WorkshopExpenseDelivered', worker_id,
                                        'actual purchased inputs delivered under signed expense terms',
                                        current.time, delivery),
                                        production_capability=True, market_capability=True)
                                continue
                        append(DomainEvent('WorkshopMaterialDeposited', worker_id,
                            'autonomous physically delivered professional input',
                            current.time,
                            {'site_id': intent.site_id, 'resource': intent.resource,
                             'quantity': intent.quantity}),
                            production_capability=True, market_capability=True)
                settle_expenses()
                # PLAY-24: pure NPC proposals, executed through the SAME reducer
                # capabilities as explicit local production and market commands.
                # Each pass sees only state already changed by previous events.
                for worker_id in sorted(current.npcs):
                    if self.integrated_livelihoods_enabled:
                        eat_owned_food(worker_id)
                    intent = choose_local_production(
                        current, worker_id,
                        agriculture_enabled=self.agriculture_enabled,
                        recurring_crops_enabled=self.recurring_crops_enabled,
                        finite_aquifer_enabled=self.finite_aquifer_pumping_enabled,
                        desperate_paid_harvest_enabled=self.desperate_paid_harvest_enabled,
                        desperate_funded_planting_enabled=self.desperate_funded_planting_enabled)
                    if intent is None:
                        continue
                    if self._professional_life_emergency(current, worker_id):
                        # No blanket hunger immunity: a physically present
                        # farmer may choose ONE genuine, employer-funded
                        # short harvest of an already-ripe crop. All other
                        # professional hunger safety gates remain intact.
                        if not (current.npcs[worker_id]["needs"]["hunger"] >= 90
                                and current.npcs[worker_id]["role"] == "farmer"
                                and ((self.desperate_paid_harvest_enabled
                                      and intent.recipe_id in (
                                          "finite-harvest", "east-finite-harvest"))
                                     or (self.desperate_funded_planting_enabled
                                         and intent.recipe_id in (
                                             "seed-planting", "east-seed-planting")))):
                            continue
                    append(DomainEvent('ProductionStarted', worker_id,
                                       'autonomous production: ' + intent.reason,
                                       current.time,
                                       {'id': intent.job_id, 'recipe_id': intent.recipe_id,
                                        'npc_id': worker_id}), production_capability=True)
                    economic_jobs.append(intent.job_id)
                    busy.add(worker_id)
                if self.agriculture_enabled:
                    for site in sorted(current.farm_plots):
                        if choose_local_growth(current, site):
                            append(DomainEvent("CropGrowthStarted", None,
                                "local seedling grows using finite water and time",
                                current.time, {"site_id": site}),
                                agriculture_capability=True)
                if self.adaptive_market_enabled:
                    for keeper_id in sorted(current.npcs):
                        stale = choose_local_offer_retirement(current, keeper_id)
                        if stale is not None:
                            append(DomainEvent('MarketOfferClosed', keeper_id,
                                    'autonomous retired impossible quote: ' + stale.reason,
                                    current.time, {'id': stale.offer_id}),
                                    market_capability=True)
                if (self.professional_procurement_enabled or
                        self.multi_professional_markets_enabled):
                    from .professional_trade import choose_local_grain_offer
                    if self.multi_professional_markets_enabled:
                        from .multi_professional_trade import (
                            choose_local_material_offer as choose_local_grain_offer)
                    if self.compound_procurement_enabled:
                        from .compound_professional_trade import choose_charcoal_offer
                        old_offer = choose_local_grain_offer
                        def choose_local_grain_offer(state, keeper):
                            return (old_offer(state, keeper)
                                    or choose_charcoal_offer(state, keeper))
                    for keeper_id in sorted(current.npcs):
                        grain = choose_local_grain_offer(current, keeper_id)
                        if grain is None:
                            continue
                        append(DomainEvent('MarketOfferPosted', keeper_id,
                            'real farmer offers locally owned grain; ' + grain.reason,
                            current.time,
                            {'id': grain.offer_id, 'seller_id': keeper_id,
                             'stock_owner_id': grain.site_id,
                             'site_id': grain.site_id,
                             'resource': (grain.resource if self.multi_professional_markets_enabled
                                          else 'grain'),
                             'quantity': grain.quantity,
                             'payment_resource': 'coin_copper',
                             'unit_price': grain.unit_price}),
                             market_capability=True)
                        economic_offers.append(grain.offer_id)
                for keeper_id in sorted(current.npcs):
                    quote = choose_local_food_offer(
                        current, keeper_id, adaptive=self.adaptive_market_enabled,
                        reserve_signed_relief=self.reserve_signed_relief_offer_enabled)
                    if quote is None:
                        continue
                    append(DomainEvent('MarketOfferPosted', keeper_id,
                                       'autonomous market: ' + quote.reason,
                                       current.time,
                                       {'id': quote.offer_id, 'seller_id': keeper_id,
                                        'stock_owner_id': quote.site_id,
                                        'site_id': quote.site_id, 'resource': 'food',
                                        'quantity': quote.quantity,
                                        'payment_resource': 'coin_copper',
                                        'unit_price': quote.unit_price}),
                           market_capability=True)
                    economic_offers.append(quote.offer_id)
                if self.food_peddler_enabled or self.regional_food_peddler_enabled:
                    from .food_peddler import choose_withdrawal, choose_offer
                    peddler_route = self._food_peddler_route
                    TRADER = peddler_route.trader
                    if TRADER in current.npcs:
                        withdraw = choose_withdrawal(current, route=peddler_route)
                        if withdraw is not None:
                            append(DomainEvent("MarketOfferClosed", TRADER,
                                "trader withdraws owned food before eating",
                                current.time, {"id": withdraw.offer_id}),
                                market_capability=True)
                        sale = choose_offer(
                            current, reserve_self_meal=self.food_peddler_self_meal_reserve_enabled,
                            route=peddler_route)
                        if sale is not None:
                            append(DomainEvent("MarketOfferPosted", TRADER,
                                "personal goods walked physically from wild site",
                                current.time, {
                                "id": sale.offer_id, "seller_id": TRADER,
                                "stock_owner_id": TRADER,
                                "site_id": peddler_route.destination, "resource": "food",
                                "quantity": sale.quantity,
                                "payment_resource": "coin_copper",
                                "unit_price": peddler_route.sale_price,
                            }), market_capability=True)
                            economic_offers.append(sale.offer_id)
                for buyer_id in sorted(current.npcs):
                    purchase = choose_local_food_purchase(
                        current, buyer_id, adaptive=self.adaptive_market_enabled)
                    if purchase is None:
                        continue
                    append(DomainEvent('MarketTradeExecuted', buyer_id,
                                       'autonomous purchase: ' + purchase.reason,
                                       current.time,
                                       {'id': purchase.trade_id,
                                        'offer_id': purchase.offer_id,
                                        'buyer_id': buyer_id, 'quantity': 1,
                                        'expected_unit_price': purchase.price}),
                           market_capability=True)
                    economic_trades.append(purchase.trade_id)
                if self.food_peddler_enabled or self.regional_food_peddler_enabled:
                    from .food_peddler import choose_purchase
                    peddler_route = self._food_peddler_route
                    TRADER = peddler_route.trader
                    if TRADER in current.npcs:
                        bought = choose_purchase(
                            current, reserve_self_meal=self.food_peddler_self_meal_reserve_enabled,
                            route=peddler_route)
                        if bought is not None:
                            append(DomainEvent("MarketTradeExecuted", TRADER,
                                "trader buys actual on-site wild food with owned copper",
                                current.time, {
                                "id": bought.trade_id, "offer_id": bought.offer_id,
                                "buyer_id": TRADER, "quantity": bought.quantity,
                                "expected_unit_price": bought.unit_price,
                            }), market_capability=True)
                            economic_trades.append(bought.trade_id)
                # Pay only previously signed merchant labor from *unpromised*
                # on-site food, after real completed sales and delivery.
                # All courier cash/commodity slots and customer quotes remain intact.
                if self.merchant_food_wage_enabled:
                    from .steward_food_payroll import choose_steward_food_wage
                    if self.signed_steward_wage_quote_release_enabled:
                        from .steward_food_payroll import choose_steward_earned_wage_quote_retirement
                        old_quote = choose_steward_earned_wage_quote_retirement(current)
                        if old_quote is not None:
                            keeper = current.market_stalls['market']['keeper_id']
                            append(DomainEvent('MarketOfferClosed', keeper,
                                'owner withdraws aged unsold quote for already earned wage',
                                current.time, {'id': old_quote}),
                                market_capability=True)
                    for steward_site in sorted(current.market_stalls):
                        earned = choose_steward_food_wage(current, steward_site)
                        if earned is None:
                            continue
                        append(DomainEvent("MarketStewardFoodWagePaid", None,
                            "two confirmed local food sales earn one unquoted site loaf",
                            current.time, {"site_id": steward_site,
                                           "trade_id": earned, "amount": 1}),
                            market_capability=True)
                if (self.professional_procurement_enabled or
                        self.multi_professional_markets_enabled):
                    from .professional_trade import choose_local_grain_purchase
                    if self.multi_professional_markets_enabled:
                        from .multi_professional_trade import (
                            choose_local_material_purchase)
                        from functools import partial
                        choose_local_grain_purchase = partial(
                            choose_local_material_purchase,
                            include_grain=self.grain_material_procurement_enabled)
                    if self.compound_procurement_enabled:
                        from .compound_professional_trade import (
                            has_compound_recipe, choose_compound_purchase)
                        old_purchase = choose_local_grain_purchase
                        def choose_local_grain_purchase(state, buyer):
                            return (choose_compound_purchase(state, buyer)
                                    if has_compound_recipe(state, buyer)
                                    else old_purchase(state, buyer))
                    for buyer_id in sorted(current.npcs):
                        if self._professional_life_emergency(current, buyer_id):
                            continue
                        grain_buy = choose_local_grain_purchase(current, buyer_id)
                        if grain_buy is None:
                            continue
                        append(DomainEvent('MarketTradeExecuted', buyer_id,
                            'on-site professional grain purchase; ' + grain_buy.reason,
                            current.time,
                            {'id': grain_buy.trade_id,
                             'offer_id': grain_buy.offer_id, 'buyer_id': buyer_id,
                             'quantity': 1,
                             'expected_unit_price': grain_buy.unit_price}),
                             market_capability=True)
                        economic_trades.append(grain_buy.trade_id)
                    # A baker paid only after its real bread sale must receive
                    # those earnings at the sale's SAME logical tick. Otherwise
                    # a single 900-second wait delays wage/procurement to 900,
                    # while many short waits pay at 211 and start a second job.
                    # Keep this second pass strictly behind the opt-in flag;
                    # it uses the same existing once-only production reducer.
                    for job_id in sorted(current.production_jobs):
                        wage = choose_local_production_wage(current, job_id)
                        if wage is None:
                            continue
                        append(DomainEvent('ProductionWagePaid', None,
                            'same-tick sale-backed professional wage',
                            current.time, {'job_id': job_id, 'amount': wage}),
                            production_capability=True)
            if self.economic_enabled:
                settle_expenses()
            if self.local_emergency_courier_help_enabled:
                from .local_emergency_aid import choose_local_emergency_courier_help
                urgent = choose_local_emergency_courier_help(
                    current, allow_hunter=self.hunter_well_visit_enabled)
                if urgent is not None:
                    recipient, donor = urgent
                    request_id = f'p9-well:{recipient}:{current.time}'
                    if request_id in current.obligations:
                        raise InvalidEvent('duplicate physical emergency assistance request')
                    append(DomainEvent('AssistanceRequested', recipient,
                        'starving courier personally asks passing neighbor for one real loaf',
                        current.time, {'id': request_id, 'provider': donor,
                                       'resource': 'food', 'quantity': 1}),
                        assistance_capability=True)
                    append(DomainEvent('AssistanceResponded', donor,
                        'healthy local neighbor voluntarily accepts one-loaf request',
                        current.time, {'id': request_id, 'accept': True}),
                        assistance_capability=True)
                    append(DomainEvent('AssistanceFulfilled', donor,
                        'personally handed conserved owned loaf to stranded courier',
                        current.time, {'id': request_id}),
                        assistance_capability=True)
                    eat_owned_food(recipient)
            if self.assistance_enabled:
                if self.aid_relay_enabled:
                    from .npc_food_relief import (
                        choose_aid_relay, defer_regular_reply, event_id as aid_event_id
                    )
                # The fixed passes are independent of lexical NPC ID ordering:
                # settle old promises, then respond, request, and respond to
                # requests created in this tick. A provider can only make one
                # choice per tick; physical delivery requires a later tick.
                acted: set[str] = {
                    j['npc_id'] for j in current.production_jobs.values()
                    if j['status'] == 'running'
                }
                # Relay mission decisions use only a previously co-present
                # request, the provider's own purse and learned roads.
                # They remain bounded to existing market/movement/help events.
                if self.aid_relay_enabled:
                    for donor_id in sorted(current.npcs):
                        intent = choose_aid_relay(current, donor_id)
                        if intent is None:
                            continue
                        if intent.kind == 'travel':
                            rid = intent.route_id
                            route = current.routes[rid]
                            here = current.entities[donor_id]['location_id']
                            destination = route['b'] if route['a'] == here else route['a']
                            travel_id = aid_event_id('route', donor_id, current.time)
                            sid = 'npc-travel:' + travel_id
                            due_at = current.time + route['seconds']
                            if travel_id in current.travels or sid in current.scheduled:
                                raise InvalidEvent('duplicate aid-journey identifier')
                            append(DomainEvent('ScheduledEventCreated', None,
                                'learned road in response to local food plea',
                                current.time,
                                {'id': sid, 'due': due_at,
                                 'order': current.next_schedule_order, 'kind': 'signal',
                                 'payload': {'__npc_travel_id': travel_id},
                                 'interrupt': False}), movement_capability=True)
                            append(DomainEvent('NPCTravelStarted', donor_id,
                                'personally funded aid across surveyed roads',
                                current.time, {'id': travel_id, 'npc_id': donor_id,
                                               'route_id': rid, 'origin': here,
                                               'destination': destination, 'due': due_at,
                                               'schedule_id': sid}),
                                movement_capability=True)
                            acted.add(donor_id)
                            busy.add(donor_id)
                        elif intent.kind == 'buy':
                            trade_id = aid_event_id('buy', donor_id, current.time)
                            if trade_id in current.market_trades:
                                raise InvalidEvent('duplicate local aid-market receipt')
                            append(DomainEvent('MarketTradeExecuted', donor_id,
                                'donor pays for locally observed food from own funds',
                                current.time, {'id': trade_id,
                                               'offer_id': intent.offer_id,
                                               'buyer_id': donor_id, 'quantity': 1,
                                               'expected_unit_price': intent.price}),
                                market_capability=True)
                            economic_trades.append(trade_id)
                            acted.add(donor_id)
                        elif intent.kind == 'respond':
                            append(DomainEvent('AssistanceResponded', donor_id,
                                'voluntary acceptance after verified personal purchase',
                                current.time,
                                {'id': intent.request_id, 'accept': True}),
                                assistance_capability=True)
                            acted.add(donor_id)
                            assistance_transitions.append((intent.request_id, 'promised'))
                        else:
                            raise InvalidEvent('unknown autonomous aid intent')
                # Preserve default same-tick help when the relief flag is off.
                # Under relay, a newly signed plea is allowed one subsequent
                # planning tick before a penniless provider can decline.
                phases = (('settle', 'respond', 'request')
                          if self.aid_relay_enabled else
                          ('settle', 'respond', 'request', 'respond'))
                for phase in phases:
                    for actor_id in sorted(current.npcs):
                        if actor_id in acted:
                            continue
                        if (self.aid_relay_enabled and phase == 'respond'
                                and defer_regular_reply(current, actor_id)):
                            continue
                        intent = choose_assistance_intent(
                            current, actor_id, phase,
                            scarcity_enabled=self.scarcity_enabled,
                            single_loaf_requests=self.aid_relay_enabled)
                        if intent is None:
                            continue
                        append(DomainEvent(intent.event_type, actor_id,
                            'autonomous assistance: ' + intent.reason, current.time,
                            {'id': intent.request_id, **intent.fields}),
                            assistance_capability=True)
                        acted.add(actor_id)
                        assistance_transitions.append((intent.request_id,
                                                       current.obligations[intent.request_id]['status']))
            if self.consumption_enabled:
                # An actual meal debits food and relieves that NPC's hunger in
                # one event. Do not mistake inventory ownership for eating.
                for npc_id in sorted(current.npcs):
                    # A worker cannot eat during the very production job that
                    # physically occupies them in this opt-in economic mode.
                    # Older survival worlds keep their existing decision order.
                    if self.economic_enabled and any(
                            job['npc_id'] == npc_id and job['status'] == 'running'
                            for job in current.production_jobs.values()):
                        continue
                    # The consumption policy and reducer subtract any consigned
                    # food parcel before checking personal ownership. A courier
                    # may eat only their own surplus, never customer cargo.
                    quantity = choose_food_consumption(current, npc_id)
                    if quantity is None:
                        continue
                    meal_id = _meal_id(npc_id, current.time)
                    # PLAY-16: record an adjacent verified sighting only when
                    # a human player is actually present at this meal's tick.
                    if player_observer_id is not None:
                        from .movement import _in_transit, _visible
                        visible_state = current.to_dict()
                        place = visible_state['entities'][player_observer_id]['location_id']
                        if (not _in_transit(visible_state, player_observer_id)
                                and not _in_transit(visible_state, npc_id)
                                and place == visible_state['entities'][npc_id]['location_id']):
                            append(DomainEvent('PlayerObserved', player_observer_id,
                                               'player witnessed a nearby NPC eating',
                                               current.time,
                                               {'location_id': place,
                                                'occupants': _visible(visible_state, place)}),
                                   movement_capability=True)
                            recorded_player_sighting = True
                    append(DomainEvent('NPCFoodConsumed', npc_id,
                                       'NPC ate owned food to relieve personal hunger',
                                       current.time,
                                       {'id': meal_id, 'npc_id': npc_id, 'quantity': quantity}),
                           consumption_capability=True)
                    meals_consumed.append(meal_id)
            if self.food_peddler_enabled or self.regional_food_peddler_enabled:
                from .food_peddler import choose_walk
                peddler_route = self._food_peddler_route
                TRADER = peddler_route.trader
                if TRADER in current.npcs and TRADER not in busy:
                    if needs_survey(current, TRADER):
                        append(DomainEvent("NPCNavigationSurveyed", TRADER,
                            "self-funded trader sees only adjacent physical roads",
                            current.time, {"npc_id": TRADER}),
                            movement_capability=True)
                    walk = choose_walk(current, route=peddler_route)
                    if walk is not None:
                        here = current.entities[TRADER]["location_id"]
                        edge = current.routes[walk.route_id]
                        there = edge["b"] if edge["a"] == here else edge["a"]
                        tid = f"auto-nav:{TRADER}:{current.time}"
                        sid = "npc-travel:" + tid
                        if tid in current.travels or sid in current.scheduled:
                            raise InvalidEvent("duplicate real food-trader travel ID")
                        due_at = current.time + edge["seconds"]
                        append(DomainEvent("ScheduledEventCreated", None,
                            "scheduled real one-leg food-carrier arrival",
                            current.time, {"id": sid, "due": due_at,
                            "order": current.next_schedule_order, "kind": "signal",
                            "payload": {"__npc_travel_id": tid}, "interrupt": False}),
                            movement_capability=True)
                        append(DomainEvent("NPCTravelStarted", TRADER,
                            "self-funded food merchant physically walks known road",
                            current.time, {"id": tid, "npc_id": TRADER,
                            "route_id": walk.route_id, "origin": here,
                            "destination": there, "due": due_at,
                            "schedule_id": sid}), movement_capability=True)
                        busy.add(TRADER)
            if self.hunter_well_visit_enabled:
                from .hunter_well_visit import (
                    hunter_seeks_well, choose_hunter_well_leg,
                    hunter_waits_at_well, PREFIX)
                for who in sorted(current.npcs):
                    if who in busy:
                        continue
                    # The decision to visit a public well is made without
                    # knowing distant hunger, occupants or inventories.
                    if hunter_seeks_well(current, who):
                        if needs_survey(current, who):
                            append(DomainEvent("NPCNavigationSurveyed", who,
                                "hunter studies only adjoining real public roads",
                                current.time, {"npc_id": who}),
                                movement_capability=True)
                        rid = choose_hunter_well_leg(current, who)
                        if rid is not None:
                            here = current.entities[who]["location_id"]
                            edge = current.routes[rid]
                            dest = edge["b"] if here == edge["a"] else edge["a"]
                            due = current.time + edge["seconds"]
                            tid = f"{PREFIX}{who}:{current.time}"
                            sid = "npc-travel:" + tid
                            if tid in current.travels or sid in current.scheduled:
                                raise InvalidEvent("duplicate volunteer hunter journey")
                            append(DomainEvent("ScheduledEventCreated", None,
                                "hunter scheduled actual adjacent-road arrival",
                                current.time, {"id": sid, "due": due,
                                  "order": current.next_schedule_order,
                                  "kind": "signal", "payload": {"__npc_travel_id": tid},
                                  "interrupt": False}), movement_capability=True)
                            append(DomainEvent("NPCTravelStarted", who,
                                "hunter visits communal well via a known physical road",
                                current.time, {"id": tid, "npc_id": who,
                                "route_id": rid, "origin": here,
                                "destination": dest, "due": due,
                                "schedule_id": sid}), movement_capability=True)
                            busy.add(who)
                            continue
                    if hunter_waits_at_well(current, who):
                        busy.add(who)
            if self.recurring_crops_enabled:
                from .farm_water import water_intent
                from .economic_autonomy import _free
                for field in sorted(current.farm_plots):
                    access = current.farm_plots[field].get('water_access')
                    if access is None:
                        continue
                    who = access['worker_id']
                    if not _free(current, who):
                        continue
                    # Every edge is learned at the actor's actual physical tile.
                    if needs_survey(current, who):
                        append(DomainEvent('NPCNavigationSurveyed', who,
                            'farmer observes local roads for signed water access', current.time,
                            {'npc_id': who}), movement_capability=True)
                    for _ in range(2):
                        intent = water_intent(current, field)
                        if intent is None:
                            break
                        kind, route_id = intent
                        if kind != 'travel':
                            append(DomainEvent(kind, who, 'signed physical farm water errand',
                                current.time, {'site_id': field}), agriculture_capability=True)
                            continue
                        road = current.routes[route_id]
                        here = current.entities[who]['location_id']
                        there = road['b'] if road['a'] == here else road['a']
                        tid = f'farm-water:{who}:{current.time}'
                        sid = 'npc-travel:' + tid
                        due = current.time + road['seconds']
                        append(DomainEvent('ScheduledEventCreated', None,
                            'water carrier real road arrival', current.time,
                            {'id': sid, 'due': due, 'order': current.next_schedule_order,
                             'kind': 'signal', 'payload': {'__npc_travel_id': tid},
                             'interrupt': False}), movement_capability=True)
                        append(DomainEvent('NPCTravelStarted', who,
                            'farmer walks a surveyed road for a recorded water request', current.time,
                            {'id': tid, 'npc_id': who, 'route_id': route_id,
                             'origin': here, 'destination': there, 'due': due,
                             'schedule_id': sid}), movement_capability=True)
                        busy.add(who)
                        break
            if self.shopping_routes_enabled:
                from .npc import _injury_rest_decision

                # Food errands get first choice of travel when both planners run.
                # PLAY-42: only hungry solvent NPCs look for a LOCAL market.
                # An unvisited road can be surveyed only from their real site;
                # each physical leg has a deterministic clock cost. This
                # pass neither reads a distant quote nor reserves food.
                repeat_errands = self.professional_full_life_enabled
                for shopper_id in sorted(current.npcs):
                    from .economic_autonomy import _free
                    if not _free(current, shopper_id):
                        continue
                    nav = current.navigation.get(shopper_id)
                    here = current.entities[shopper_id]['location_id']
                    if nav is not None and nav['target'] == here:
                        append(DomainEvent('NPCNavigationTargetReached', shopper_id,
                            'recorded destination physically reached', current.time,
                            {'npc_id': shopper_id, 'target': here}), movement_capability=True)
                        if needs_survey(current, shopper_id):
                            append(DomainEvent('NPCNavigationSurveyed', shopper_id,
                                'shopper observes roads at the actual destination', current.time,
                                {'npc_id': shopper_id}), movement_capability=True)
                    if (self.integrated_livelihoods_enabled
                            and current.npcs[shopper_id]['needs']['fatigue'] >= 70):
                        continue  # Rest before optional shopping, as for freight/work.
                    if (self.professional_full_life_enabled and
                            _injury_rest_decision(current.injuries, shopper_id) is not None):
                        continue
                    # Physically reaching a market is a FIRST-HAND visit even
                    # if the buyer cannot afford anything. Record its nearby
                    # roads and visited tile once, preventing a hungry worker
                    # from rediscovering the same market after returning home.
                    market_here = current.entities[shopper_id]['location_id']
                    if (shopper_id not in busy and market_here in current.market_stalls
                            and any(t['npc_id'] == shopper_id
                                    and t['status'] == 'arrived'
                                    and t['destination'] == market_here
                                    for t in current.travels.values())
                            and needs_survey(current, shopper_id)):
                        append(DomainEvent('NPCNavigationSurveyed', shopper_id,
                            'shopper surveys the physically reached local market',
                            current.time, {'npc_id': shopper_id}),
                            movement_capability=True)
                    # An initiated homeward journey has priority over a
                    # second hungry exploration impulse at each intermediate
                    # road tile. This remains a pure projection of completed
                    # physical travel history; no teleport or new schema.
                    nav = current.navigation.get(shopper_id)
                    walk = (continue_known_market_target(current, shopper_id)
                            if nav is not None and nav['target'] is not None else
                            choose_known_market_return(
                                current, shopper_id, repeat_errands=repeat_errands,
                                seek_relief=self.cashless_relief_walk_enabled))
                    if walk is None and wants_local_market(
                            current, shopper_id, repeat_errands=repeat_errands,
                            seek_alternative_if_unaffordable=
                            self.seek_alternative_food_market_enabled,
                            seek_relief=self.cashless_relief_walk_enabled):
                        if needs_survey(current, shopper_id):
                            append(DomainEvent('NPCNavigationSurveyed', shopper_id,
                                'shopper sees roads adjoining their physical location',
                                current.time, {'npc_id': shopper_id}),
                                movement_capability=True)
                        walk = choose_known_market_walk(
                            current, shopper_id, repeat_errands=repeat_errands,
                            remember_unbought_stalls=self.remember_unbought_stalls_enabled,
                            seek_alternative_if_unaffordable=
                            self.seek_alternative_food_market_enabled,
                            seek_relief=self.cashless_relief_walk_enabled,
                        )
                    if walk is None:
                        continue
                    if current.navigation[shopper_id]['target'] is None:
                        append(DomainEvent('NPCNavigationTargetSet', shopper_id,
                            'autonomous known-road itinerary chosen', current.time,
                            {'npc_id': shopper_id, 'target': walk.destination}), movement_capability=True)
                    route = current.routes[walk.route_id]
                    here = current.entities[shopper_id]['location_id']
                    there = route['b'] if route['a'] == here else route['a']
                    tid = f'auto-nav:{shopper_id}:{current.time}'
                    if tid in current.travels:
                        raise InvalidEvent('duplicate market shopping travel ID')
                    due_at = current.time + route['seconds']
                    sid = 'npc-travel:' + tid
                    append(DomainEvent('ScheduledEventCreated', None,
                        'physical market search arrival appointment', current.time,
                        {'id': sid, 'due': due_at,
                         'order': current.next_schedule_order, 'kind': 'signal',
                         'payload': {'__npc_travel_id': tid}, 'interrupt': False}),
                         movement_capability=True)
                    append(DomainEvent('NPCTravelStarted', shopper_id,
                        walk.reason, current.time,
                        {'id': tid, 'npc_id': shopper_id, 'route_id': walk.route_id,
                         'origin': here, 'destination': there, 'due': due_at,
                         'schedule_id': sid}), movement_capability=True)
                    busy.add(shopper_id)
            if (self.professional_procurement_enabled or
                    self.multi_professional_markets_enabled):
                from .professional_trade import (has_workshop_recipe,
                    choose_professional_known_road)
                if self.multi_professional_markets_enabled:
                    from .multi_professional_trade import (
                        has_material_workshop_recipe, choose_material_known_road)
                    from functools import partial
                    has_workshop_recipe = partial(
                        has_material_workshop_recipe,
                        include_grain=self.grain_material_procurement_enabled)
                    choose_professional_known_road = partial(
                        choose_material_known_road,
                        include_grain=self.grain_material_procurement_enabled,
                        recurring_crops_enabled=self.recurring_crops_enabled)
                if self.compound_procurement_enabled:
                    from .compound_professional_trade import (
                        has_compound_recipe, choose_compound_known_road)
                    old_has, old_walk = has_workshop_recipe, choose_professional_known_road
                    def has_workshop_recipe(state, worker):
                        return (has_compound_recipe(state, worker)
                                or old_has(state, worker))
                    def choose_professional_known_road(state, worker):
                        return (choose_compound_known_road(
                            state, worker,
                            retry_after_seconds=3600
                            if self.retry_known_supplier_enabled else None
                        )
                                if has_compound_recipe(state, worker)
                                else old_walk(state, worker))
                for buyer_id in sorted(current.npcs):
                    if (buyer_id in busy
                            or self._professional_life_emergency(current, buyer_id)
                            or not has_workshop_recipe(current, buyer_id)):
                        continue
                    routine = current.npc_routines.get(buyer_id)
                    if (self.professional_full_life_enabled and routine is not None
                            and not is_work_shift(routine, current.time)):
                        # Optional procurement must yield to a full-life
                        # worker's homeward commute once their shift ends.
                        continue
                    if needs_survey(current, buyer_id):
                        append(DomainEvent('NPCNavigationSurveyed', buyer_id,
                            'professional learns only roads visible from current site',
                            current.time, {'npc_id': buyer_id}),
                            movement_capability=True)
                    journey = choose_professional_known_road(current, buyer_id)
                    if journey is None:
                        # Merely returning no professional route is not
                        # enough: the generic routine commute below would
                        # immediately send this real customer home before
                        # the visible shopkeeper finishes the needed wood.
                        # Suppress movement ONLY while they physically see
                        # a bounded, authenticated local production job.
                        if self.multi_professional_markets_enabled:
                            from .multi_professional_trade import (
                                is_waiting_at_actual_local_material_job
                            )
                            if is_waiting_at_actual_local_material_job(
                                    current, buyer_id,
                                    include_grain=self.grain_material_procurement_enabled):
                                busy.add(buyer_id)
                        continue
                    edge = current.routes[journey.route_id]
                    here = current.entities[buyer_id]['location_id']
                    there = edge['b'] if edge['a'] == here else edge['a']
                    tid = f'auto-nav:{buyer_id}:{current.time}'
                    sid = 'npc-travel:' + tid
                    if tid in current.travels or sid in current.scheduled:
                        raise InvalidEvent('duplicate professional travel identifier')
                    append(DomainEvent('ScheduledEventCreated', None,
                        'professional known-road journey arrival',
                        current.time,
                        {'id': sid, 'due': current.time + edge['seconds'],
                         'order': current.next_schedule_order, 'kind': 'signal',
                         'payload': {'__npc_travel_id': tid}, 'interrupt': False}),
                         movement_capability=True)
                    append(DomainEvent('NPCTravelStarted', buyer_id,
                        'professional input procurement; ' + journey.reason,
                        current.time,
                        {'id': tid, 'npc_id': buyer_id,
                         'route_id': journey.route_id,
                         'origin': here, 'destination': there,
                         'due': current.time + edge['seconds'],
                         'schedule_id': sid}),
                         movement_capability=True)
                    busy.add(buyer_id)
            if self.knowledge_enabled:
                # Bounded, deterministic food-knowledge sharing pass. Never
                # touches next_decision_at, never adds to busy, never emits a
                # decision; it is a pure sharing limit, not a decision delay.
                busy_now = {a['npc_id'] for a in current.actions.values()
                            if a['status'] == 'running'}
                busy_now.update(t['npc_id'] for t in current.travels.values()
                                if t['status'] == 'traveling')
                # One frozen per-round proposal, one recipient/site delivery.
                # No instantaneous re-sharing of newly acquired hearsay.
                for event in choose_food_sharing_round(current):
                    append(event)
                    if event.event_type == "NPCInformationDelivered":
                        knowledge_shares.append(event.data["delivery_id"])
            if self.rumors_enabled:
                # Frozen-source planning: no same-tick rumor amplification.
                for event in choose_rumor_round(current):
                    append(event, social_capability=True)
            # Deterministic tie breaking between independently eligible NPCs.
            for npc_id in sorted(current.npcs):
                if self.economy_only_enabled:
                    break  # Focused economic endurance, not full village life.
                if npc_id in busy:
                    continue
                if self.deferred_bakery_grain_wage_enabled:
                    # The worker physically delivered grain, has a signed
                    # bounded claim, and is at the actual paying bakery.
                    # A short *unstarted* generic NPC action (180 seconds)
                    # would block her real earned bread finished 90 seconds
                    # later, letting the courier planner convert her wage
                    # into outgoing market cargo. This is a narrow
                    # wage-collection appointment, not hunger immunity:
                    # never suppress an already-running task, severe
                    # hunger>=90, fatigue>=70, danger>=75 or an injury
                    # requiring rest. All source and stock checks remain
                    # canonical in the payment reducer.
                    from .npc import _injury_rest_decision
                    needs = current.npcs[npc_id]["needs"]
                    if (needs["hunger"] < 90
                            and needs["fatigue"] < 70
                            and needs["safety"] < 75
                            and _injury_rest_decision(
                                current.injuries, npc_id) is None):
                        from .deferred_bakery_payroll import courier_waits_for_due_bakery_food
                        if courier_waits_for_due_bakery_food(current, npc_id):
                            busy.add(npc_id)
                            continue
                existing = current.npcs[npc_id]['last_decision']
                pending_action = existing is not None and existing['at'] == current.time
                if (self.professional_full_life_enabled and not pending_action
                        and not self._professional_life_emergency(current, npc_id)):
                    # A real on-duty stall keeper cannot simultaneously run a
                    # generic NPC action and trade at their own physical till:
                    # market._present() explicitly rejects busy sellers.
                    # Likewise, a professional on shift should remain free
                    # for the existing production/road selectors, not start a
                    # fictitious generic 'work' action. Once food, fatigue,
                    # danger or injury is urgent, ordinary full-life decisions
                    # take precedence instead.
                    site = current.entities[npc_id]["location_id"]
                    keeper = keeper_must_stay_at_counter(
                        current, npc_id,
                        offshift_homeward_enabled=self.offshift_steward_homeward_enabled)
                    professional = (
                        routine_allows_work(current, npc_id)
                        and any(recipe["site_id"] == site
                                and recipe["role"] == current.npcs[npc_id]["role"]
                                for recipe in current.production_recipes.values())
                    )
                    from .freight_payroll import waits_for_departure
                    courier_idle = (self.integrated_livelihoods_enabled
                                    and waits_for_departure(current, npc_id))
                    from .food_peddler import regional_trader_waits
                    trader_idle = (self.regional_food_peddler_enabled
                                   and regional_trader_waits(current, npc_id))
                    if keeper or professional or courier_idle or trader_idle:
                        continue
                # A social exchange is an instantaneous *speech act*, not an
                # executed favor. Both events share this one authorized command.
                if self.social_enabled and not pending_action:
                    intent = choose_social_intent(current, npc_id,
                                                  cooldown=self.social_cooldown)
                    if intent is not None:
                        message_id = f'auto-social:{npc_id}:{current.time}'
                        if message_id in current.social_messages:
                            raise InvalidEvent('autonomous social message ID collision')
                        # PLAY-18: the waiting human witnesses only that two
                        # physically nearby NPCs spoke, never their words,
                        # intentions or private relationship changes.
                        if player_observer_id is not None:
                            from .movement import _in_transit, _visible
                            visible_state = current.to_dict()
                            place = visible_state['entities'][player_observer_id]['location_id']
                            if (not _in_transit(visible_state, player_observer_id)
                                    and not _in_transit(visible_state, npc_id)
                                    and not _in_transit(visible_state, intent.recipient_id)
                                    and place == visible_state['entities'][npc_id]['location_id']
                                    == visible_state['entities'][intent.recipient_id]['location_id']):
                                append(DomainEvent('PlayerObserved', player_observer_id,
                                    'player witnessed nearby NPCs speaking', current.time,
                                    {'location_id': place,
                                     'occupants': _visible(visible_state, place)}),
                                    movement_capability=True)
                                recorded_player_sighting = True
                        append(DomainEvent('SocialMessageSent', npc_id,
                            f'autonomous social initiative: {intent.reason}', current.time,
                            {'id': message_id, 'recipient': intent.recipient_id,
                             'kind': intent.kind, 'text': intent.text}), social_capability=True)
                        append(DomainEvent('SocialMessageReceived', intent.recipient_id,
                            'autonomous local recipient acknowledges the speech act',
                            current.time, {'id': message_id}), social_capability=True)
                        social_messages.append(message_id)
                # New 01-S survival intent must be considered before starting
                # optional autonomous exploration/travel. Otherwise a hungry
                # NPC ignores visible food here whenever a road is available.
                # The same pure predicate is used later by choose_action and
                # event replay; it inspects this NPC plus this site only.
                from .npc import _injury_rest_decision
                injury_requires_rest = (
                    _injury_rest_decision(current.injuries, npc_id) is not None)
                local_forage_wins = False
                if self.foraging_enabled and not pending_action and not injury_requires_rest:
                    from .foraging import choose_local_foraging
                    local_site = current.entities[npc_id]['location_id']
                    local_forage_wins = choose_local_foraging(
                        npc_id, current.npcs[npc_id], local_site,
                        current.resources) is not None
                if (self.navigation_enabled and not pending_action
                        and not local_forage_wins and not injury_requires_rest
                        and not (self.routines_enabled and npc_id in current.npc_routines
                                 and (current.npcs[npc_id]["needs"]["fatigue"] >= 70
                                      or (current.npcs[npc_id]["needs"]["hunger"] >= 75
                                          and not (self.hungry_paid_baker_return_enabled
                                              and signed_hungry_baker_return_allowed(current, npc_id)))
                                      or current.npcs[npc_id]["needs"]["safety"] >= 75))):
                    if needs_survey(current, npc_id):
                        append(DomainEvent('NPCNavigationSurveyed', npc_id,
                            'NPC surveys locally observable roads', current.time,
                            {'npc_id': npc_id}), movement_capability=True)
                    food_intent = (
                        choose_food_route(current, npc_id,
                                          scarcity_enabled=self.scarcity_enabled)
                        if self.food_navigation_enabled else None
                    )
                    if (self.food_navigation_enabled
                            and current.time < current.npcs[npc_id]['next_decision_at']):
                        # U-3: both fallback exploration and hungry food travel
                        # respect the previous decision cooldown in opt-in mode.
                        continue
                    routine_intent = (choose_routine_route(
                                          current, npc_id,
                                          hungry_paid_baker_return=self.hungry_paid_baker_return_enabled)
                                      if self.routines_enabled and food_intent is None
                                      else None)
                    route_id = (food_intent.route_id if food_intent is not None
                                else routine_intent.route_id if routine_intent is not None
                                else (None if self.routines_enabled and npc_id in current.npc_routines
                                      else next_route(current, npc_id)))
                    if route_id is not None:
                        route = current.routes[route_id]
                        here = current.entities[npc_id]['location_id']
                        there = route['b'] if route['a'] == here else route['a']
                        travel_id = f'auto-nav:{npc_id}:{current.time}'
                        if travel_id in current.travels:
                            raise InvalidEvent('autonomous journey identifier collision')
                        due_at = current.time + route['seconds']
                        schedule_id = 'npc-travel:' + travel_id
                        travel_reason = 'autonomous movement over a learned road'
                        if routine_intent is not None:
                            travel_reason = (f'{routine_intent.reason}; '
                                             f'destination={routine_intent.destination}')
                        if food_intent is not None:
                            travel_reason = (
                                f'autonomous food journey; belief_site={food_intent.destination}; '
                                f'source={food_intent.source}; observed_at={food_intent.observed_at}; '
                                f'effective_confidence={food_intent.confidence}; '
                                f'known_cost_seconds={food_intent.total_seconds}'
                            )
                        append(DomainEvent('ScheduledEventCreated', None,
                            'scheduled autonomous travel arrival', current.time,
                            {'id': schedule_id, 'due': due_at,
                             'order': current.next_schedule_order, 'kind': 'signal',
                             'payload': {'__npc_travel_id': travel_id}, 'interrupt': False}),
                             movement_capability=True)
                        append(DomainEvent('NPCTravelStarted', npc_id,
                            travel_reason, current.time,
                            {'id': travel_id, 'npc_id': npc_id, 'route_id': route_id,
                             'origin': here, 'destination': there, 'due': due_at,
                             'schedule_id': schedule_id}), movement_capability=True)
                        busy.add(npc_id)
                        continue
                # A prior NPCService.decide call can leave a valid, unstarted
                # intention at this exact tick. Execute it rather than waiting
                # for its decision cooldown and silently leaving the NPC idle.
                profile = current.npcs[npc_id]
                pending = profile['last_decision']
                if pending is not None and pending['at'] == current.time:
                    verb = pending['action']
                else:
                    decision = choose_action(current, npc_id, survival_enabled=self.survival_enabled,
                                             foraging_enabled=self.foraging_enabled)
                    if decision is None:
                        continue
                    verb = decision.action
                if (verb == 'work' and not routine_allows_work(current, npc_id)):
                    # The strict action reducer checks configured work shifts even
                    # when autonomous routine/navigation planning is disabled.
                    # Mirror that invariant here to avoid aborting a whole
                    # atomic world advance for an otherwise harmless choice.
                    continue
                # The deterministic ID may not be reused, even after completion.
                action_id = f'auto:{npc_id}:{current.time}'
                if action_id in current.actions:
                    raise InvalidEvent('autonomous action identifier collision')
                if pending is None or pending['at'] != current.time:
                    append(DomainEvent('NPCDecisionRecorded', npc_id,
                                       'deterministic autonomous NPC policy', current.time,
                                       {'npc_id': npc_id, 'action': decision.action,
                                        'score': decision.score, 'reason': decision.reason,
                                        'next_decision_at': current.time + self.decision_cooldown,
                                        **({'policy': 'local-forage-v1'}
                                           if decision.action == 'forage' else {})}),
                           survival_capability=self.survival_enabled,
                           action_capability=decision.action == 'forage')
                schedule_id = 'npc-action:' + action_id
                action_due = current.time + DURATIONS[verb]
                append(DomainEvent('ScheduledEventCreated', None,
                                   'autonomous NPC action completion appointment', current.time,
                                   {'id': schedule_id, 'due': action_due,
                                    'order': current.next_schedule_order, 'kind': 'signal',
                                    'payload': {'__npc_action_id': action_id},
                                    'interrupt': False}), action_capability=True)
                append(DomainEvent('NPCActionStarted', npc_id,
                                   'autonomous NPC action began', current.time,
                                   {'action_id': action_id, 'npc_id': npc_id,
                                    'action': verb, 'schedule_id': schedule_id,
                                    'due': action_due}), action_capability=True)
                started.append(action_id)
                busy.add(npc_id)

            if current.time >= target:
                break
            # Schedule both completed actions and re-evaluations of idle NPCs.
            next_ticks = [target]
            next_ticks.extend(item['due'] for item in current.scheduled.values())
            if self.recurring_crops_enabled:
                next_ticks.extend(plot['water_access']['retry_after']
                    for plot in current.farm_plots.values() if 'water_access' in plot
                    and plot['water_access']['retry_after'] > current.time)
            if self.supply_enabled:
                resume = next_courier_departure(current)
                if resume is not None:
                    next_ticks.append(resume)
                if self.integrated_livelihoods_enabled:
                    from .freight_payroll import (next_wait_boundary,
                                                 next_departure_wait_boundary)
                    for courier in current.supply_circuits:
                        for boundary in (next_wait_boundary(current, courier),
                                         next_departure_wait_boundary(current, courier)):
                            if boundary is not None:
                                next_ticks.append(boundary)
            if self.routines_enabled or self.agriculture_enabled:
                next_boundary = next_routine_boundary(current)
                if next_boundary is not None:
                    next_ticks.append(next_boundary)
            if not self.economy_only_enabled:
                next_ticks.extend(profile['next_decision_at'] for npc_id, profile
                                  in current.npcs.items()
                                  if npc_id not in busy
                                  and profile['next_decision_at'] > current.time)
            next_tick = min(t for t in next_ticks if t > current.time)
            append(DomainEvent('TimeAdvanced', None, 'authorized player time',
                               next_tick, {'from': current.time, 'to': next_tick}),
                   survival_capability=self.survival_enabled)

        # A complete unit of work: no partial SQLite commits for multiple NPCs.
        player_contract_payroll = any(
            event.event_type == "ProductionWagePaid"
            and (job := current.production_jobs.get(
                event.data.get("job_id"))) is not None
            and current.production_recipes[job["recipe_id"]].get(
                "player_worker_id") == job["npc_id"]
            for event in events
        )
        committed = self.store.append(world_id, command_id, expected_revision, events,
                                      clock_authorized=True, npc_authorized=True,
                                      action_authorized=True,
                                      movement_authorized=(self.navigation_enabled or self.supply_enabled or recorded_player_sighting),
                                      social_authorized=(self.social_enabled or self.rumors_enabled),
                                      assistance_authorized=(self.assistance_enabled or
                                          self.local_emergency_courier_help_enabled),
                                      consumption_authorized=self.consumption_enabled,
                                      survival_authorized=self.survival_enabled,
                                      production_authorized=(self.economic_enabled
                                                             or player_contract_payroll),
                                      market_authorized=self.economic_enabled,
                                      agriculture_authorized=self.agriculture_enabled,
                                      supply_authorized=self.supply_enabled)
        elapsed = committed.time - original.time
        return LivingAdvanceResult(committed, seconds, elapsed, seconds - elapsed,
                                   tuple(started), tuple(completed), tuple(fired),
                                   interrupted, len(events), tuple(social_messages),
                                   tuple(assistance_transitions), tuple(meals_consumed),
                                   tuple(gathered_actions), tuple(knowledge_shares),
                                   tuple(economic_jobs), tuple(economic_offers),
                                   tuple(economic_trades))
