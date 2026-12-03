"""Immutable state projection from strict, versioned domain events.

No game story or Carlos character state is imported by this module.
"""
from __future__ import annotations
from dataclasses import dataclass, field
from types import MappingProxyType
from typing import Any
from collections.abc import Mapping
from hashlib import sha256
import json

SCHEMA_VERSION = 54
RULES_VERSION = 85


def _thaw(value: Any) -> Any:
    # Most nodes in a world state are JSON scalars. Avoid an expensive
    # Mapping ABC check for every such leaf while retaining Mapping support.
    typ = type(value)
    if typ in (str, int, float, bool) or value is None:
        return value
    if typ is dict or typ is MappingProxyType:
        return {k: _thaw(v) for k, v in value.items()}
    if typ is tuple or typ is list:
        return [_thaw(v) for v in value]
    # Support arbitrary Mapping implementations in public-facing inputs.
    if isinstance(value, Mapping):
        return {k: _thaw(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_thaw(v) for v in value]
    return value


def _freeze(value: Any) -> Any:
    # Normalized projections contain many scalar leaves. Return exact JSON
    # primitives before the slower container checks used for custom inputs.
    typ = type(value)
    if typ in (str, int, float, bool) or value is None:
        return value
    if typ is dict:
        # Match the deterministic key order produced by the previous
        # json.dumps(sort_keys=True) + json.loads snapshot normalization,
        # including in the fast internal event-projection path.
        return MappingProxyType({k: _freeze(value[k]) for k in sorted(value)})
    if typ is list:
        return tuple(_freeze(v) for v in value)
    # Preserve support for dict/list subclasses at private callers too.
    if isinstance(value, dict):
        return MappingProxyType({k: _freeze(value[k]) for k in sorted(value)})
    if isinstance(value, list):
        return tuple(_freeze(v) for v in value)
    return value


def canonical(data: Any) -> str:
    return json.dumps(_thaw(data), sort_keys=True, ensure_ascii=False, separators=(",", ":"), allow_nan=False)


def canonical_hash(data: Any) -> str:
    return sha256(canonical(data).encode("utf-8")).hexdigest()


def _json_copy(value: Any) -> Any:
    """Enforce portable JSON values and sever caller-owned mutable references."""
    try:
        return json.loads(canonical(value))
    except (TypeError, ValueError) as exc:
        raise ValueError("payload must contain only finite JSON data") from exc


@dataclass(frozen=True)
class WorldState:
    world_id: str
    time: int = 0
    revision: int = 0
    schema_version: int = SCHEMA_VERSION
    rules_version: int = RULES_VERSION
    entities: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    locations: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    resources: Mapping[str, Mapping[str, int | None]] = field(default_factory=dict)
    scheduled: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    next_schedule_order: int = 1
    npcs: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    actions: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    routes: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    travels: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    observations: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    navigation: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    relations: Mapping[str, Mapping[str, int]] = field(default_factory=dict)
    social_messages: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    obligations: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    consumptions: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    gatherings: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    foraging_attempts: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    survival_progress: Mapping[str, Mapping[str, int]] = field(default_factory=dict)
    metabolism_policy: Mapping[str, int] = field(default_factory=dict)
    equipment_repair_services: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    rpg_profiles: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    player_needs: Mapping[str, Mapping[str, int]] = field(default_factory=dict)
    player_quests: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    injuries: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    treatments: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    environment_cycles: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    farm_plots: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    supply_circuits: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    courier_provisions: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    hydrology_sources: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    production_recipes: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    production_jobs: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    market_stalls: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    market_offers: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    market_trades: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    loan_contracts: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    loan_repayments: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    npc_temperaments: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    npc_routines: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    rumor_deliveries: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_takings: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_sightings: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_claims: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    local_institutions: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    complaint_desks: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_complaints: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_title_origins: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_custody_lots: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_custody_moves: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    property_permissions: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    registered_claim_balances: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    registered_claim_offers: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)
    registered_claim_transfers: Mapping[str, Mapping[str, Any]] = field(default_factory=dict)

    def __post_init__(self) -> None:
        object.__setattr__(self, "entities", _freeze(_json_copy(self.entities)))
        object.__setattr__(self, "locations", _freeze(_json_copy(self.locations)))
        object.__setattr__(self, "resources", _freeze(_json_copy(self.resources)))
        object.__setattr__(self, "scheduled", _freeze(_json_copy(self.scheduled)))
        object.__setattr__(self, "npcs", _freeze(_json_copy(self.npcs)))
        object.__setattr__(self, "actions", _freeze(_json_copy(self.actions)))
        object.__setattr__(self, "routes", _freeze(_json_copy(self.routes)))
        object.__setattr__(self, "travels", _freeze(_json_copy(self.travels)))
        object.__setattr__(self, "observations", _freeze(_json_copy(self.observations)))
        object.__setattr__(self, "navigation", _freeze(_json_copy(self.navigation)))
        object.__setattr__(self, "relations", _freeze(_json_copy(self.relations)))
        object.__setattr__(self, "social_messages", _freeze(_json_copy(self.social_messages)))
        object.__setattr__(self, "obligations", _freeze(_json_copy(self.obligations)))
        object.__setattr__(self, "consumptions", _freeze(_json_copy(self.consumptions)))
        object.__setattr__(self, "gatherings", _freeze(_json_copy(self.gatherings)))
        object.__setattr__(self, "foraging_attempts", _freeze(_json_copy(self.foraging_attempts)))
        object.__setattr__(self, "survival_progress", _freeze(_json_copy(self.survival_progress)))
        object.__setattr__(self, "metabolism_policy", _freeze(_json_copy(self.metabolism_policy)))
        object.__setattr__(self, "equipment_repair_services", _freeze(_json_copy(self.equipment_repair_services)))
        object.__setattr__(self, "rpg_profiles", _freeze(_json_copy(self.rpg_profiles)))
        object.__setattr__(self, "player_needs", _freeze(_json_copy(self.player_needs)))
        object.__setattr__(self, "player_quests", _freeze(_json_copy(self.player_quests)))
        object.__setattr__(self, "injuries", _freeze(_json_copy(self.injuries)))
        object.__setattr__(self, "treatments", _freeze(_json_copy(self.treatments)))
        object.__setattr__(self, "environment_cycles", _freeze(_json_copy(self.environment_cycles)))
        object.__setattr__(self, "farm_plots", _freeze(_json_copy(self.farm_plots)))
        object.__setattr__(self, "supply_circuits", _freeze(_json_copy(self.supply_circuits)))
        object.__setattr__(self, "courier_provisions", _freeze(_json_copy(self.courier_provisions)))
        object.__setattr__(self, "hydrology_sources", _freeze(_json_copy(self.hydrology_sources)))
        object.__setattr__(self, "production_recipes", _freeze(_json_copy(self.production_recipes)))
        object.__setattr__(self, "production_jobs", _freeze(_json_copy(self.production_jobs)))
        object.__setattr__(self, "market_stalls", _freeze(_json_copy(self.market_stalls)))
        object.__setattr__(self, "market_offers", _freeze(_json_copy(self.market_offers)))
        object.__setattr__(self, "market_trades", _freeze(_json_copy(self.market_trades)))
        object.__setattr__(self, "loan_contracts", _freeze(_json_copy(self.loan_contracts)))
        object.__setattr__(self, "loan_repayments", _freeze(_json_copy(self.loan_repayments)))
        object.__setattr__(self, "npc_temperaments", _freeze(_json_copy(self.npc_temperaments)))
        object.__setattr__(self, "npc_routines", _freeze(_json_copy(self.npc_routines)))
        object.__setattr__(self, "rumor_deliveries", _freeze(_json_copy(self.rumor_deliveries)))
        object.__setattr__(self, "property_takings", _freeze(_json_copy(self.property_takings)))
        object.__setattr__(self, "property_sightings", _freeze(_json_copy(self.property_sightings)))
        object.__setattr__(self, "property_claims", _freeze(_json_copy(self.property_claims)))
        object.__setattr__(self, "local_institutions", _freeze(_json_copy(self.local_institutions)))
        object.__setattr__(self, "complaint_desks", _freeze(_json_copy(self.complaint_desks)))
        object.__setattr__(self, "property_complaints", _freeze(_json_copy(self.property_complaints)))
        object.__setattr__(self, "property_title_origins", _freeze(_json_copy(self.property_title_origins)))
        object.__setattr__(self, "property_custody_lots", _freeze(_json_copy(self.property_custody_lots)))
        object.__setattr__(self, "property_custody_moves", _freeze(_json_copy(self.property_custody_moves)))
        object.__setattr__(self, "property_permissions", _freeze(_json_copy(self.property_permissions)))
        object.__setattr__(self, "registered_claim_balances", _freeze(_json_copy(self.registered_claim_balances)))
        object.__setattr__(self, "registered_claim_offers", _freeze(_json_copy(self.registered_claim_offers)))
        object.__setattr__(self, "registered_claim_transfers", _freeze(_json_copy(self.registered_claim_transfers)))

    def to_dict(self) -> dict[str, Any]:
        # Replay/projection states already passed full JSON normalization in
        # from_dict. Thawing their immutable payload is sufficient to hand
        # out a detached mutable copy without another JSON encode/decode.
        # Directly constructed WorldState instances retain the original strict
        # JSON validation, including the scalar fields.
        clone = _thaw if getattr(self, "_projection_normalized", False) else _json_copy
        return clone({"world_id": self.world_id, "time": self.time, "revision": self.revision,
                           "schema_version": self.schema_version, "rules_version": self.rules_version,
                           "entities": self.entities, "locations": self.locations, "resources": self.resources,
                           "scheduled": self.scheduled, "next_schedule_order": self.next_schedule_order,
                           "npcs": self.npcs, "actions": self.actions, "routes": self.routes,
                           "travels": self.travels, "observations": self.observations,
                           "navigation": self.navigation, "relations": self.relations,
                           "social_messages": self.social_messages, "obligations": self.obligations,
                           "consumptions": self.consumptions, "gatherings": self.gatherings,
                           "foraging_attempts": self.foraging_attempts,
                           "survival_progress": self.survival_progress,
                            "metabolism_policy": self.metabolism_policy,
                           "equipment_repair_services": self.equipment_repair_services, "rpg_profiles": self.rpg_profiles, "player_needs": self.player_needs,
                           "player_quests": self.player_quests, "injuries": self.injuries, "treatments": self.treatments,
                           "environment_cycles": self.environment_cycles, "farm_plots": self.farm_plots, "supply_circuits": self.supply_circuits,
                           "courier_provisions": self.courier_provisions,
                            "hydrology_sources": self.hydrology_sources,
                           "production_recipes": self.production_recipes,
                           "production_jobs": self.production_jobs,
                           "market_stalls": self.market_stalls,
                           "market_offers": self.market_offers,
                           "market_trades": self.market_trades,
                           "loan_contracts": self.loan_contracts,
                           "loan_repayments": self.loan_repayments,
                           "npc_temperaments": self.npc_temperaments,
                           "npc_routines": self.npc_routines,
                           "rumor_deliveries": self.rumor_deliveries, "property_takings": self.property_takings,
                           "property_sightings": self.property_sightings, "property_claims": self.property_claims,
                           "local_institutions": self.local_institutions,
                           "complaint_desks": self.complaint_desks, "property_complaints": self.property_complaints,
                           "property_title_origins": self.property_title_origins,
                           "property_custody_lots": self.property_custody_lots,
                           "property_custody_moves": self.property_custody_moves,
                           "property_permissions": self.property_permissions,
                           "registered_claim_balances": self.registered_claim_balances,
                           "registered_claim_offers": self.registered_claim_offers,
                           "registered_claim_transfers": self.registered_claim_transfers})

    @classmethod
    def from_dict(cls, d: dict[str, Any]) -> WorldState:
        """Validate and normalize caller-owned snapshots at the public boundary."""
        return cls._decode_checked(d, normalize_json=True)

    @classmethod
    def _from_internal_projection(cls, d: dict[str, Any]) -> WorldState:
        """Project a domain-reducer output assembled from normalized JSON values.

        This private path is ONLY for apply_event after WorldState.to_dict and
        strict DomainEvent round-tripping. It still runs EVERY world validator,
        but avoids re-encoding/re-decoding the same JSON-native data. External
        snapshots must use from_dict; never trust arbitrary data here.
        """
        return cls._decode_checked(d, normalize_json=False)

    @classmethod
    def _decode_checked(cls, d: dict[str, Any], *, normalize_json: bool) -> WorldState:
        if not isinstance(d, dict) or set(d) != {"world_id", "time", "revision", "schema_version", "rules_version", "entities", "locations", "resources", "scheduled", "next_schedule_order", "npcs", "actions", "routes", "travels", "observations", "navigation", "relations", "social_messages", "obligations", "consumptions", "gatherings", "foraging_attempts", "survival_progress", "metabolism_policy", "equipment_repair_services", "rpg_profiles", "player_needs", "player_quests", "injuries", "treatments", "environment_cycles", "farm_plots", "supply_circuits", "courier_provisions", "hydrology_sources", "production_recipes", "production_jobs", "market_stalls", "market_offers", "market_trades", "loan_contracts", "loan_repayments", "npc_temperaments", "npc_routines", "rumor_deliveries", "property_takings", "property_sightings", "property_claims", "local_institutions", "complaint_desks", "property_complaints", "property_title_origins", "property_custody_lots", "property_custody_moves", "property_permissions", "registered_claim_balances", "registered_claim_offers", "registered_claim_transfers"}:
            raise ValueError("invalid world snapshot")
        if d["schema_version"] != SCHEMA_VERSION or d["rules_version"] != RULES_VERSION:
            raise ValueError("unsupported world version")
        if not isinstance(d["world_id"], str) or not d["world_id"] or any(type(d[k]) is not int or d[k] < 0 for k in ("time", "revision")):
            raise ValueError("invalid world identity/time/revision")
        if type(d["next_schedule_order"]) is not int or d["next_schedule_order"] < 1:
            raise ValueError("invalid schedule order")
        if any(not isinstance(d[k], dict) for k in ("entities", "locations", "resources", "scheduled", "npcs", "actions", "routes", "travels", "observations", "navigation", "relations", "social_messages", "obligations", "consumptions", "gatherings", "foraging_attempts", "survival_progress", "metabolism_policy", "equipment_repair_services", "rpg_profiles", "player_needs", "player_quests", "injuries", "treatments", "environment_cycles", "farm_plots", "supply_circuits", "courier_provisions", "hydrology_sources", "production_recipes", "production_jobs", "market_stalls", "market_offers", "market_trades", "loan_contracts", "loan_repayments", "npc_temperaments", "npc_routines", "rumor_deliveries", "property_takings", "property_sightings", "property_claims", "local_institutions", "complaint_desks", "property_complaints", "property_title_origins", "property_custody_lots", "property_custody_moves", "property_permissions", "registered_claim_balances", "registered_claim_offers", "registered_claim_transfers")):
            raise ValueError("invalid state collections")
        for owner, balances in d["resources"].items():
            if owner not in d["entities"] and owner not in d["locations"]:
                raise ValueError("unknown resource owner")
            if not isinstance(balances, dict):
                raise ValueError("invalid resource group")
            for amount in balances.values():
                if amount is not None and (type(amount) is not int or amount < 0):
                    raise ValueError("invalid resource amount")
        orders = set()
        for ident, item in d["scheduled"].items():
            if not isinstance(ident, str) or not ident or not isinstance(item, dict) or set(item) != {"due", "order", "kind", "payload", "interrupt"}:
                raise ValueError("invalid scheduled item")
            if type(item["due"]) is not int or item["due"] < d["time"] or type(item["order"]) is not int or not 0 < item["order"] < d["next_schedule_order"]:
                raise ValueError("invalid scheduled timing")
            if item["order"] in orders:
                raise ValueError("duplicate schedule order")
            orders.add(item["order"])
            if item["kind"] != "signal" or type(item["interrupt"]) is not bool or not isinstance(item["payload"], dict):
                raise ValueError("invalid scheduled action")
        from .npc import validate_npc_state
        for ident, npc in d["npcs"].items():
            if ident not in d["entities"] or d["entities"][ident]["controller"] != "npc":
                raise ValueError("NPC profile must reference NPC-controlled entity")
            validate_npc_state(npc)
        from .actions import validate_actions
        validate_actions(d)
        from .movement import validate_movement
        validate_movement(d)
        from .movement import validate_player_schedules
        validate_player_schedules(d)
        from .player_foraging import validate_player_forage_schedules
        validate_player_forage_schedules(d)
        from .player_needs import validate_player_needs, validate_player_rest_schedules
        validate_player_needs(d)
        validate_player_rest_schedules(d)
        from .navigation import validate_navigation
        validate_navigation(d)
        from .social import validate_social
        validate_social(d)
        from .rumors import validate_rumors
        validate_rumors(d)
        from .assistance import validate_obligations
        validate_obligations(d)
        from .consumption import validate_consumptions
        validate_consumptions(d)
        from .survival import validate_survival_progress
        validate_survival_progress(d)
        from .gathering import validate_gatherings
        validate_gatherings(d)
        from .foraging import validate_foraging_attempts
        validate_foraging_attempts(d)
        from .environment import validate_environment_cycles
        validate_environment_cycles(d)
        from .agriculture import validate_farm_plots
        validate_farm_plots(d)
        from .farm_water import validate_access
        validate_access(d)
        from .supply import validate_supply_circuits
        validate_supply_circuits(d)
        from .courier_provisions import validate_courier_provisions
        validate_courier_provisions(d)
        from .hydrology import validate_sources
        validate_sources(d)
        from .production import validate_production_state
        validate_production_state(d)
        from .market import validate_market
        validate_market(d)
        from .property import validate_takings
        validate_takings(d)
        from .property_evidence import validate_property_evidence
        validate_property_evidence(d)
        from .local_institutions import validate_institutions
        validate_institutions(d)
        from .complaints import validate_complaints
        validate_complaints(d)
        from .rights import validate_origins
        validate_origins(d)
        from .custody import validate_lots
        validate_lots(d)
        from .rights_permissions import validate_permissions
        validate_permissions(d)
        from .registered_claims import validate_claims
        validate_claims(d)
        from .loans import validate_loans
        validate_loans(d)
        from .temperament import validate_temperaments
        validate_temperaments(d)
        from .routines import validate_routines
        validate_routines(d)
        from .rpg_state import validate_rpg_profiles
        validate_rpg_profiles(d)
        from .pixel_durability import validate_services
        validate_services(d)
        from .player_quests import validate_player_quests
        validate_player_quests(d)
        from .injury_events import validate_injury_state
        validate_injury_state(d)
        from .recovery_events import validate_treatment_state
        validate_treatment_state(d)
        # Public snapshots need full portable JSON normalization. Internal
        # projections have already been sourced from a detached, verified
        # WorldState and a portable DomainEvent. Both paths run the SAME
        # complete collection/domain validators above; never shortcut those.
        normalized = _json_copy(d) if normalize_json else d
        restored = object.__new__(cls)
        for name, value in normalized.items():
            object.__setattr__(restored, name, _freeze(value) if isinstance(value, dict) else value)
        object.__setattr__(restored, "_projection_normalized", True)
        return restored


@dataclass(frozen=True)
class DomainEvent:
    event_type: str
    actor_id: str | None
    cause: str
    time: int
    data: Mapping[str, Any]
    event_version: int = 1

    def __post_init__(self) -> None:
        object.__setattr__(self, "data", _freeze(_json_copy(self.data)))

    def to_dict(self) -> dict[str, Any]:
        return _json_copy({"event_type": self.event_type, "actor_id": self.actor_id,
                           "cause": self.cause, "time": self.time, "data": self.data,
                           "event_version": self.event_version})

    @classmethod
    def from_dict(cls, value: dict[str, Any]) -> DomainEvent:
        if not isinstance(value, dict) or set(value) != {"event_type", "actor_id", "cause", "time", "data", "event_version"}:
            raise ValueError("malformed event")
        if value["event_version"] != 1 or not isinstance(value["event_type"], str) or not isinstance(value["cause"], str) or not value["cause"]:
            raise ValueError("unsupported/malformed event")
        if value["actor_id"] is not None and (not isinstance(value["actor_id"], str) or not value["actor_id"]):
            raise ValueError("invalid actor")
        if type(value["time"]) is not int or value["time"] < 0 or not isinstance(value["data"], dict):
            raise ValueError("invalid event time or data")
        return cls(**_json_copy(value))


def apply_event(state: WorldState, event: DomainEvent, *, bootstrap: bool = False, action_authorized: bool = False, movement_authorized: bool = False, social_authorized: bool = False, assistance_authorized: bool = False, consumption_authorized: bool = False, survival_authorized: bool = False, rpg_authorized: bool = False, production_authorized: bool = False, market_authorized: bool = False, loan_authorized: bool = False, taking_authorized: bool = False, claim_authorized: bool = False, complaint_authorized: bool = False, permission_authorized: bool = False, claim_transfer_authorized: bool = False, injury_authorized: bool = False, recovery_authorized: bool = False, gift_authorized: bool = False, agriculture_authorized: bool = False, supply_authorized: bool = False, hydrology_authorized: bool = False) -> WorldState:
    """Pure projection. Any rejected event leaves the original state unmodified."""
    data = event.to_dict()
    e = DomainEvent.from_dict(data)
    d = state.to_dict()
    if e.event_type in ("TimeAdvanced", "ScheduledEventFired"):
        # Both operations are system-driven; an NPC cannot impersonate the clock.
        if e.actor_id is not None:
            raise ValueError("system clock event must not impersonate an actor")
        if e.event_type == "ScheduledEventFired" and e.time != state.time:
            raise ValueError("scheduled firing cannot alter logical time")
    elif e.time != state.time:
        raise ValueError("ordinary event cannot advance or rewind simulation time")
    if e.actor_id is not None and e.actor_id not in state.entities:
        raise ValueError("event actor does not exist")
    p = e.data
    kind = e.event_type
    if kind == "LocationCreated":
        if set(p) != {"id", "name"} or not all(isinstance(p[k], str) and p[k] for k in p):
            raise ValueError("invalid location")
        if p["id"] in d["locations"] or p["id"] in d["entities"]:
            raise ValueError("duplicate location")
        d["locations"][p["id"]] = {"name": p["name"]}
    elif kind == "EntityCreated":
        if set(p) != {"id", "name", "location_id", "controller"} or not all(isinstance(p[k], str) and p[k] for k in p):
            raise ValueError("invalid entity")
        if p["controller"] not in ("player", "npc") or p["location_id"] not in d["locations"]:
            raise ValueError("invalid controller or entity location")
        if p["id"] in d["entities"] or p["id"] in d["locations"]:
            raise ValueError("duplicate entity")
        d["entities"][p["id"]] = {k: p[k] for k in ("name", "location_id", "controller")}
    elif kind == "NPCRoutineConfigured":
        from .routines import configure_routine
        configure_routine(d, e, bootstrap=bootstrap)
    elif kind == "NPCTemperamentConfigured":
        from .temperament import configure_temperament
        configure_temperament(d, e, bootstrap=bootstrap)
    elif kind == "MetabolismPolicyConfigured":
        from .survival import configure_metabolism_policy
        configure_metabolism_policy(d, e, bootstrap=bootstrap)
    elif kind in ("NPCConfigured", "NPCInformationDelivered", "NPCBeliefReceived", "NPCNeedChanged", "NPCDecisionRecorded"):
        from .npc import project_npc_event
        project_npc_event(d, e, bootstrap=bootstrap, survival_authorized=survival_authorized,
                          action_authorized=action_authorized)
    elif kind in ("RouteCreated", "NPCTravelStarted", "NPCObserved"):
        from .movement import project_movement_event
        project_movement_event(d, e, bootstrap=bootstrap, movement_authorized=movement_authorized)
    elif kind in ("NPCNavigationSurveyed", "NPCNavigationTargetSet", "NPCNavigationTargetReached"):
        from .navigation import project_navigation_event
        project_navigation_event(d, e, movement_authorized=movement_authorized)
    elif kind == "RumorDelivered":
        from .rumors import project_rumor_event
        project_rumor_event(d, e, social_authorized=social_authorized)
    elif kind in ("SocialMessageSent", "SocialMessageReceived"):
        from .social import project_social_event
        project_social_event(d, e, social_authorized=social_authorized)
    elif kind == "LoanProposed":
        from .loans import propose_loan
        propose_loan(d, e, loan_authorized=loan_authorized)
    elif kind == "LoanClosed":
        from .loans import close_offer
        close_offer(d, e, loan_authorized=loan_authorized)
    elif kind == "LoanAccepted":
        from .loans import accept_loan
        accept_loan(d, e, loan_authorized=loan_authorized)
    elif kind == "LoanRepaid":
        from .loans import repay_loan
        repay_loan(d, e, loan_authorized=loan_authorized)
    elif kind == "RegisteredClaimTransferOffered":
        from .registered_claims import offer_claim
        offer_claim(d, e, claim_transfer_authorized=claim_transfer_authorized)
    elif kind == "RegisteredClaimTransferAccepted":
        from .registered_claims import accept_claim
        accept_claim(d, e, claim_transfer_authorized=claim_transfer_authorized)
    elif kind == "RegisteredClaimTransferCancelled":
        from .registered_claims import cancel_claim
        cancel_claim(d, e, claim_transfer_authorized=claim_transfer_authorized)
    elif kind == "PropertyPermissionGranted":
        from .rights_permissions import issue_permission
        issue_permission(d, e, permission_authorized=permission_authorized)
    elif kind == "PropertyPermissionRevoked":
        from .rights_permissions import revoke_permission
        revoke_permission(d, e, permission_authorized=permission_authorized)
    elif kind == "PropertyTitleOriginRegistered":
        from .rights import register_origin
        register_origin(d, e, bootstrap=bootstrap)
    elif kind == "LocalInstitutionRegistered":
        from .local_institutions import register_institution
        register_institution(d, e, bootstrap=bootstrap)
    elif kind == "ComplaintDeskConfigured":
        from .complaints import configure_desk
        configure_desk(d, e, bootstrap=bootstrap)
    elif kind == "PropertyComplaintReceived":
        from .complaints import receive_complaint
        receive_complaint(d, e, complaint_authorized=complaint_authorized)
    elif kind == "PropertyComplaintAcknowledged":
        from .complaints import acknowledge_complaint
        acknowledge_complaint(d, e, complaint_authorized=complaint_authorized)
    elif kind == "PropertyClaimFiled":
        from .property_evidence import file_property_claim
        file_property_claim(d, e, claim_authorized=claim_authorized)
    elif kind == "PropertyTaken":
        from .property import project_taking
        project_taking(d, e, taking_authorized=taking_authorized)
    elif kind == "MarketStallConfigured":
        from .market import configure_market_stall
        configure_market_stall(d, e, bootstrap=bootstrap)
    elif kind == "MarketCommunityRationsSigned":
        from .community_food import sign_market_relief
        sign_market_relief(d, e, bootstrap=bootstrap)
    elif kind == "MarketCommunityRationIssued":
        from .community_food import pay_market_ration
        pay_market_ration(d, e, market_authorized=market_authorized)
    elif kind == "MarketStewardFoodContractSigned":
        from .steward_food_payroll import sign_steward_food_contract
        sign_steward_food_contract(d, e, bootstrap=bootstrap)
    elif kind == "MarketStewardFoodWagePaid":
        from .steward_food_payroll import pay_steward_food_wage
        pay_steward_food_wage(d, e, market_authorized=market_authorized)
    elif kind == "MarketOfferPosted":
        from .market import post_offer
        post_offer(d, e, market_authorized=market_authorized)
    elif kind == "MarketTradeExecuted":
        from .market import execute_trade
        execute_trade(d, e, market_authorized=market_authorized)
        from .player_quests import track_verified_purchase
        track_verified_purchase(d, e.data["id"])
    elif kind == "MarketOfferClosed":
        from .market import close_offer
        close_offer(d, e, market_authorized=market_authorized)
    elif kind == "PlayerGiftDelivered":
        from .player_gifts import deliver_player_gift
        deliver_player_gift(d, e, gift_authorized=gift_authorized)
    elif kind == "PlayerFoodCollected":
        # Rules 45+: direct/instant pickup is obsolete. The verified due
        # signal alone resolves a prepared, genuinely timed player action.
        raise ValueError("instant player food collection is disabled; start a timed forage")
    elif kind == "PlayerFoodEaten":
        from .player_eating import project_player_food_eaten
        project_player_food_eaten(d, e, bootstrap=bootstrap,
                                  consumption_authorized=consumption_authorized)
    elif kind == "ProductionRecipeConfigured":
        from .production import configure_recipe
        configure_recipe(d, e, bootstrap=bootstrap)
    elif kind == "ProductionCashWageSigned":
        from .production import sign_production_cash_wage
        sign_production_cash_wage(d, e, bootstrap=bootstrap)
    elif kind == "RecurringFreightWageSigned":
        from .freight_payroll import sign_contract
        sign_contract(d, e, bootstrap=bootstrap)
    elif kind == "GrainPurchaseSigned":
        from .grain_purchase import sign_contract
        sign_contract(d, e, bootstrap=bootstrap)
    elif kind == "LocalFreightFoodAgreementSigned":
        from .freight_payroll import agree_local_market_freight_wage
        agree_local_market_freight_wage(
            d, e, supply_authorized=supply_authorized,
            market_authorized=market_authorized)
    elif kind == "RecurringFreightWagePaid":
        from .freight_payroll import pay_wage
        pay_wage(d, e, supply_authorized=supply_authorized)
    elif kind == "ProductionStarted":
        from .production import start_production
        start_production(d, e, production_authorized=production_authorized)
    elif kind == "ProductionWagePaid":
        from .production import pay_completed_production_wage
        pay_completed_production_wage(d, e, production_authorized=production_authorized)
    elif kind == "ProductionFoodWagePaid":
        from .food_for_work import pay_site_food_wage
        pay_site_food_wage(d, e, production_authorized=production_authorized)
    elif kind == "WorkshopExpenseAgreementConfigured":
        from .workshop_expenses import configure_agreement
        configure_agreement(d, e, bootstrap=bootstrap)
    elif kind in ("WorkshopExpenseDelivered", "WorkshopExpensePaid"):
        from .workshop_expenses import deliver_expense, pay_expense
        handler = deliver_expense if kind == "WorkshopExpenseDelivered" else pay_expense
        handler(d, e, authorized=production_authorized and market_authorized)
    elif kind == "WorkshopMaterialDeposited":
        from .workshop_transfers import deposit_workshop_material
        deposit_workshop_material(
            d, e, authorized=production_authorized and market_authorized,
        )
    elif kind == "SupplyCircuitConfigured":
        from .supply import configure_circuit
        configure_circuit(d, e, bootstrap=bootstrap)
    elif kind == "CourierProvisionConfigured":
        from .courier_provisions import configure_provision
        configure_provision(d, e, bootstrap=bootstrap)
    elif kind == "CourierProvisionReplenished":
        from .courier_provisions import replenish_provision_from_delivered_market_food
        replenish_provision_from_delivered_market_food(
            d, e, supply_authorized=supply_authorized)
    elif kind == "CourierFarmProvisionReplenished":
        from .courier_provisions import replenish_farm_provision_from_returned_bread
        replenish_farm_provision_from_returned_bread(
            d, e, supply_authorized=supply_authorized)
    elif kind == "CourierProvisionPaid":
        from .courier_provisions import pay_courier_provision
        pay_courier_provision(d, e, supply_authorized=supply_authorized)
    elif kind == "CourierBakeryDeferredFoodPaid":
        from .deferred_bakery_payroll import pay_deferred_bakery_food
        pay_deferred_bakery_food(
            d, e, supply_authorized=supply_authorized,
            production_authorized=production_authorized)
    elif kind in ("SupplyCargoPicked", "SupplyCargoDelivered"):
        from .supply import project_cargo
        project_cargo(d, e, supply_authorized=supply_authorized)
    elif kind == "WaterSourceConfigured":
        from .hydrology import configure_source
        configure_source(d, e, bootstrap=bootstrap)
    elif kind == "RainWaterRecorded":
        from .hydrology import record_rain
        record_rain(d, e, hydrology_authorized=hydrology_authorized, bootstrap=bootstrap)
    elif kind == "FarmPlotConfigured":
        from .agriculture import configure_plot
        configure_plot(d, e, bootstrap=bootstrap)
    elif kind == "FarmWaterAccessConfigured":
        from .farm_water import configure_access
        configure_access(d, e, bootstrap=bootstrap)
    elif kind in ("FarmWaterTripStarted", "FarmWaterCollected", "FarmWaterDelivered", "FarmWaterTripAbandoned"):
        from .farm_water import project_water
        project_water(d, e, authorized=agriculture_authorized, bootstrap=bootstrap)
    elif kind == "CropGrowthStarted":
        from .agriculture import start_crop_growth
        start_crop_growth(d, e, agriculture_authorized=agriculture_authorized)
    elif kind == "EnvironmentalCycleConfigured":
        from .environment import configure_environment_cycle
        configure_environment_cycle(d, e, bootstrap=bootstrap)
    elif kind == "RecoveryStarted":
        from .recovery_events import begin_recovery
        begin_recovery(d, e, recovery_authorized=recovery_authorized)
    elif kind == "InjuryRecorded":
        from .injury_events import project_bootstrap_injury, project_exhaustion_injury
        if bootstrap:
            project_bootstrap_injury(d, e, bootstrap=True)
        else:
            project_exhaustion_injury(d, e, injury_authorized=injury_authorized)
    elif kind in ("PlayerQuestAccepted", "PlayerQuestRewardClaimed"):
        from .player_quests import project_quest_event
        project_quest_event(d, e, rpg_authorized=rpg_authorized)
    elif kind == 'EquipmentRepairServiceConfigured':
        from .pixel_durability import configure_service
        configure_service(d,e,bootstrap=bootstrap)
    elif kind == 'PlayerCombatAction':
        from .pixel_combat import project
        project(d,e,authorized=rpg_authorized)
    elif kind in ("PlayerRPGInitialized", "PlayerVitalChanged"):
        from .rpg_state import project_rpg_event
        project_rpg_event(d, e, bootstrap=bootstrap, rpg_authorized=rpg_authorized)
    elif kind == "PlayerNeedsInitialized":
        from .player_needs import initialize_player_needs
        initialize_player_needs(d, e, bootstrap=bootstrap)
    elif kind in ("PlayerObserved", "PlayerHearsayReceived"):
        from .player_perception import validate_player_perception_event
        validate_player_perception_event(
            d, e, movement_authorized=movement_authorized,
            social_authorized=social_authorized)
        # Player recollections derive from the immutable event log, never NPC state.
    elif kind in ("AssistanceRequested", "AssistanceResponded", "AssistanceFulfilled", "AssistanceCancelled"):
        from .assistance import project_assistance_event
        project_assistance_event(d, e, assistance_authorized=assistance_authorized)
    elif kind == "NPCFoodConsumed":
        from .consumption import project_food_consumed
        project_food_consumed(d, e, consumption_authorized=consumption_authorized)
    elif kind == "NPCFoodGathered":
        from .gathering import project_food_gathered
        project_food_gathered(d, e, action_authorized=action_authorized)
    elif kind == "NPCActionStarted":
        from .actions import start_action
        start_action(d, e, action_authorized=action_authorized)
    elif kind == "ResourceChanged":
        if set(p) != {"owner_id", "resource", "previous", "current", "source"}:
            raise ValueError("invalid resource change fields")
        owner, resource = p["owner_id"], p["resource"]
        if not isinstance(owner, str) or not isinstance(resource, str) or not resource or owner not in d["entities"] and owner not in d["locations"]:
            raise ValueError("invalid resource owner")
        balances = d["resources"].setdefault(owner, {})
        previous = balances.get(resource)  # Missing means unknown, never zero.
        if p["previous"] != previous or type(p["previous"]) is bool:
            raise ValueError("resource previous-value mismatch")
        current = p["current"]
        if current is not None and (type(current) is not int or current < 0):
            raise ValueError("invalid resource amount")
        if current == previous and type(current) is type(previous):
            raise ValueError("resource did not change")
        source = p["source"]
        if resource in ("labor_units", "investigation_attempts") and source != "initialization":
            raise ValueError("NPC action counters may only change through scheduled action completion")
        if source == "initialization":
            if not bootstrap or state.time != 0 or previous is not None or current is None or e.actor_id is not None:
                raise ValueError("resource initialization requires authorized bootstrap at time zero")
        elif source == "consumption":
            if bootstrap or owner != e.actor_id or owner not in state.entities:
                raise ValueError("resource consumption requires the owning actor")
            if type(previous) is not int or type(current) is not int or current >= previous:
                raise ValueError("consumption must decrease a known balance")
        else:
            raise ValueError("unsupported resource source; transfers/production not yet implemented")
        balances[resource] = current
    elif kind == "ScheduledEventCreated":
        if set(p) != {"id", "due", "order", "kind", "payload", "interrupt"}:
            raise ValueError("invalid schedule fields")
        if not isinstance(p["id"], str) or not p["id"] or p["id"] in d["scheduled"]:
            raise ValueError("duplicate or invalid schedule ID")
        if type(p["due"]) is not int or p["due"] <= state.time or type(p["order"]) is not int or p["order"] != state.next_schedule_order:
            raise ValueError("invalid due time or schedule order")
        if p["kind"] != "signal" or not isinstance(p["payload"], Mapping) or type(p["interrupt"]) is not bool:
            raise ValueError("unsupported scheduled action")
        if any(k in p["payload"] for k in ("__environment_cycle", "__production_job", "__loan_due", "__crop_growth")):
            raise ValueError("protected system appointment cannot be fabricated")
        if "__npc_recovery" in p["payload"]:
            from .recovery_events import validate_recovery_schedule
            validate_recovery_schedule(d, p, recovery_authorized=recovery_authorized)
        if "__npc_action_id" in p["payload"]:
            if not action_authorized or set(p["payload"]) != {"__npc_action_id"} or p["interrupt"]:
                raise ValueError("NPC action schedule requires trusted action capability")
        if "__npc_travel_id" in p["payload"]:
            if not movement_authorized or set(p["payload"]) != {"__npc_travel_id"} or p["interrupt"]:
                raise ValueError("NPC travel schedule requires trusted movement capability")
        if "__player_travel" in p["payload"]:
            if (not movement_authorized or e.actor_id is not None
                    or set(p["payload"]) != {"__player_travel"} or p["interrupt"]):
                raise ValueError("player travel requires trusted local movement capability")
        if "__player_forage" in p["payload"]:
            if (bootstrap or not action_authorized or e.actor_id is not None
                    or set(p["payload"]) != {"__player_forage"} or p["interrupt"]):
                raise ValueError("player foraging requires dedicated trusted runtime action")
            reservation = p["payload"]["__player_forage"]
            if (not isinstance(reservation, Mapping)
                    or type(reservation.get("started_at")) is not int
                    or reservation["started_at"] != state.time):
                raise ValueError("player forage must start at the current world time")
            who, site = reservation.get("player_id"), reservation.get("site_id")
            if (not isinstance(who, str) or who not in d["entities"]
                    or d["entities"][who]["controller"] != "player"
                    or not isinstance(site, str) or site not in d["locations"]
                    or d["entities"][who]["location_id"] != site
                    or type(d["resources"].get(site, {}).get("wild_food")) is not int
                    or d["resources"][site]["wild_food"] < 1
                    or type(d["resources"].get(who, {}).get("food")) is not int):
                raise ValueError("player forage needs known local source and owned food balance")
        if "__player_rest" in p["payload"]:
            if (bootstrap or not action_authorized or not movement_authorized
                    or e.actor_id is not None
                    or set(p["payload"]) != {"__player_rest"} or p["interrupt"]):
                raise ValueError("player rest requires dedicated trusted runtime action")
            reservation = p["payload"]["__player_rest"]
            if (not isinstance(reservation, Mapping)
                    or type(reservation.get("started_at")) is not int
                    or reservation["started_at"] != state.time):
                raise ValueError("player rest must start at the current world time")
        d["scheduled"][p["id"]] = {k: _thaw(p[k]) for k in ("due", "order", "kind", "payload", "interrupt")}
        d["next_schedule_order"] += 1
    elif kind == "ScheduledEventCancelled":
        if set(p) != {"id"} or not isinstance(p["id"], str) or p["id"] not in d["scheduled"]:
            raise ValueError("cannot cancel missing schedule")
        if any(a["status"] == "running" and a["schedule_id"] == p["id"] for a in d["actions"].values()):
            raise ValueError("cannot cancel an ongoing NPC action; explicit cancellation is not supported")
        if any(t["status"] == "traveling" and t["schedule_id"] == p["id"] for t in d["travels"].values()):
            raise ValueError("cannot cancel an ongoing NPC travel; explicit cancellation is not supported")
        if "__player_travel" in d["scheduled"][p["id"]]["payload"]:
            raise ValueError("cannot cancel an active player journey without an explicit policy")
        if "__player_forage" in d["scheduled"][p["id"]]["payload"]:
            raise ValueError("cannot cancel a timed player forage without an explicit policy")
        if "__player_rest" in d["scheduled"][p["id"]]["payload"]:
            if (bootstrap or e.actor_id is not None or not action_authorized or not movement_authorized):
                raise ValueError("player rest cancellation requires dedicated trusted action")
        if "__environment_cycle" in d["scheduled"][p["id"]]["payload"]:
            raise ValueError("cannot cancel an environmental renewal cycle")
        if "__production_job" in d["scheduled"][p["id"]]["payload"]:
            raise ValueError("cannot cancel a material-backed production job")
        if "__crop_growth" in d["scheduled"][p["id"]]["payload"]:
            raise ValueError("cannot cancel authenticated crop maturation")
        if "__loan_due" in d["scheduled"][p["id"]]["payload"]:
            raise ValueError("cannot cancel a legitimate loan deadline")
        if "__npc_recovery" in d["scheduled"][p["id"]]["payload"]:
            raise ValueError("cannot cancel paid recovery without explicit interruption policy")
        del d["scheduled"][p["id"]]
    elif kind == "ScheduledEventFired":
        if set(p) != {"id"} or not isinstance(p["id"], str) or p["id"] not in d["scheduled"]:
            raise ValueError("cannot fire missing schedule")
        scheduled = d["scheduled"][p["id"]]
        if scheduled["due"] != state.time:
            raise ValueError("scheduled event cannot fire before or after due time")
        earliest = min(d["scheduled"].items(), key=lambda x: (x[1]["due"], x[1]["order"], x[0]))[0]
        if earliest != p["id"]:
            raise ValueError("scheduled event fired out of order")
        if "__npc_action_id" in scheduled["payload"]:
            from .actions import resolve_action
            resolve_action(d, scheduled["payload"]["__npc_action_id"], p["id"], state.time)
        if "__npc_travel_id" in scheduled["payload"]:
            from .movement import complete_travel
            complete_travel(d, scheduled["payload"]["__npc_travel_id"], p["id"], state.time)
        if "__player_travel" in scheduled["payload"]:
            from .movement import complete_player_travel
            complete_player_travel(d, p["id"], scheduled["payload"]["__player_travel"], state.time)
        if "__player_forage" in scheduled["payload"]:
            from .player_foraging import complete_player_forage
            complete_player_forage(d, p["id"], scheduled["payload"]["__player_forage"], state.time)
        if "__player_rest" in scheduled["payload"]:
            from .player_needs import complete_player_rest
            complete_player_rest(d, p["id"], scheduled["payload"]["__player_rest"], state.time)
        if "__environment_cycle" in scheduled["payload"]:
            from .environment import complete_environment_cycle
            complete_environment_cycle(d, p["id"], scheduled["payload"], state.time)
        if "__production_job" in scheduled["payload"]:
            from .production import finish_production
            finish_production(d, p["id"], scheduled["payload"]["__production_job"], state.time)
        if "__crop_growth" in scheduled["payload"]:
            from .agriculture import mature_crop
            mature_crop(d, p["id"], scheduled["payload"], state.time)
        if "__loan_due" in scheduled["payload"]:
            from .loans import mark_due
            mark_due(d, p["id"], scheduled["payload"]["__loan_due"], state.time)
        if "__npc_recovery" in scheduled["payload"]:
            from .recovery_events import finish_recovery
            finish_recovery(d, p["id"], scheduled["payload"], state.time)
        del d["scheduled"][p["id"]]
    elif kind == "TimeAdvanced":
        if set(p) != {"from", "to"} or type(p["from"]) is not int or type(p["to"]) is not int:
            raise ValueError("invalid time advance")
        if p["from"] != state.time or p["to"] <= state.time or p["to"] != e.time:
            raise ValueError("invalid time transition")
        if d["scheduled"] and min(x["due"] for x in d["scheduled"].values()) < p["to"]:
            raise ValueError("time advancement would skip due scheduled event")
        if survival_authorized:
            from .survival import apply_survival_elapsed
            apply_survival_elapsed(d, p["to"] - p["from"])
        from .player_needs import apply_player_needs_elapsed
        apply_player_needs_elapsed(d, p["to"] - p["from"])
    else:
        raise ValueError(f"unknown event type: {kind}")
    # Reconcile every material stock delta against opt-in traceable lots.
    # Ambiguity degrades knowledge rather than assigning arbitrary units.
    if d["property_custody_lots"]:
        from .custody import reconcile_lots
        reconcile_lots(d, state, e)
    d["revision"] += 1
    d["time"] = e.time
    return WorldState._from_internal_projection(d)
