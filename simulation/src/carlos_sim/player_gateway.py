"""01-W: trusted offline gateway for one human-controlled player character.

This is NOT an HTTP authentication boundary. Only a trusted local process
may construct the object and hold a SQLiteEventStore capability.
"""
from __future__ import annotations

from dataclasses import dataclass
from hashlib import sha256
from typing import Any

from .domain import DomainEvent, _thaw
from .player_perception import recall_player_events
from .player_activity_scene import visible_player_activities
from .player_work_scene import local_work_details, work_wait_details
from .living_world import LivingWorldEngine
from .movement import player_travel_signal, _in_transit
from .social import NPCSocialService, KINDS
from .store import SQLiteEventStore, RevisionConflict, DuplicateCommand
from .time_engine import TimeEngine


@dataclass(frozen=True)
class PlayerCommandResult:
    """No WorldState or hidden NPC information crosses the player boundary."""
    world_id: str
    time: int
    revision: int
    status: str
    details: dict[str, Any]


class PlayerGateway:
    """Trusted local commands. Player actions are NEVER chosen by NPC policy."""

    def __init__(self, store: SQLiteEventStore, clock: TimeEngine, *,
                 world_id: str, player_id: str,
                 engine: LivingWorldEngine | None = None):
        if clock.store is not store:
            raise ValueError('player gateway and clock must share the same store')
        if (not isinstance(world_id, str) or not world_id
                or not isinstance(player_id, str) or not 0 < len(player_id) <= 80):
            raise ValueError('world and player IDs are required')
        if engine is not None and (engine.store is not store or engine.clock is not clock):
            raise ValueError('injected world engine must share store and clock')
        self.store, self.clock = store, clock
        self.world_id, self.player_id = world_id, player_id
        self.engine = engine if engine is not None else LivingWorldEngine(store, clock)

    def _state(self, expected_revision: int | None = None):
        self.clock._require_session(self.world_id)
        state = self.store.load(self.world_id)
        character = state.entities.get(self.player_id)
        if character is None or character['controller'] != 'player':
            raise PermissionError('gateway must be bound to a player-controlled entity')
        if expected_revision is not None and (
                type(expected_revision) is not int or expected_revision != state.revision):
            raise RevisionConflict('stale player command revision')
        return state

    @staticmethod
    def _command_id(command_id: str) -> str:
        if (not isinstance(command_id, str) or not 1 <= len(command_id) <= 64
                or not command_id[0].isascii()
                or not command_id[0].isalnum()
                or not all(ch.isascii() and (ch.isalnum() or ch in '._-')
                           for ch in command_id)):
            raise ValueError('command ID must be 1..64 ASCII letters/digits/._-')
        return command_id

    def inspect(self) -> PlayerCommandResult:
        """Reveal co-located presence and adjacent roads only, no remote truth."""
        state = self._state()
        transit = player_travel_signal(state, self.player_id)
        if transit is not None:
            _, schedule, trip = transit
            return PlayerCommandResult(state.world_id, state.time, state.revision,
                                       'traveling', {
                'route_id': trip['route_id'],
                'remaining_seconds': schedule['due'] - state.time,
            })
        place = state.entities[self.player_id]['location_id']
        # Use one detached state projection to check presence; do not
        # materialize the entire world repeatedly for each visible entity.
        projected = state.to_dict()
        present = tuple(
            {'id': ident, 'name': data['name']}
            for ident, data in sorted(state.entities.items())
            if data['location_id'] == place
            and not _in_transit(projected, ident)
        )
        exits = tuple(
            {'route_id': rid, 'destination': r['b'] if r['a'] == place else r['a'],
             'seconds': r['seconds']}
            for rid, r in sorted(state.routes.items())
            if place in (r['a'], r['b'])
        )
        from .player_foraging import player_forage_signal
        from .player_needs import player_rest_signal
        activity = None
        for kind, pending in (
            ('resting', player_rest_signal(state, self.player_id)),
            ('foraging', player_forage_signal(state, self.player_id)),
        ):
            if pending is not None:
                activity = {'kind': kind,
                            'remaining_seconds': pending[1]['due'] - state.time}
                break
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'present', {
            'location_id': place, 'location_name': state.locations[place]['name'],
            'occupants': present, 'exits': exits,
            # Present-only, qualitative behavior: never NPC intentions or
            # hidden medical facts. This is not a persistent player sighting.
            'activities': visible_player_activities(state, self.player_id),
            **local_work_details(state, self.player_id, place),
            **({'activity': activity} if activity is not None else {}),
        })

    def local_people(self) -> PlayerCommandResult:
        """Read local NPC presence, declared civil profession and visible activity.

        Only these civil roles are public professions in the demo contract.
        Unrecognized internal policy roles remain unknown. Never return goals,
        needs, inventory, private memories, medical facts or remote residents.
        Like inspect(), this neither advances time nor records an observation.
        """
        public_roles = frozenset(('baker', 'farmer', 'merchant', 'guard',
                                  'courier', 'explorer', 'resident', 'miner', 'blacksmith', 'woodcutter', 'charcoal_burner'))
        with self.store.read_consistent(self.world_id):
            scene = self.inspect()
            state = self._state()
            activities = {row['actor_id']: row['activity']
                          for row in scene.details.get('activities', ())}
            people = tuple(
                {'id': person['id'], 'name': person['name'],
                 'profession': (state.npcs[person['id']]['role']
                                if state.npcs[person['id']]['role'] in public_roles
                                else None),
                 'activity': activities.get(person['id'])}
                for person in scene.details.get('occupants', ())
                if person['id'] in state.npcs
            )
            return PlayerCommandResult(scene.world_id, scene.time, scene.revision,
                                       scene.status, {
                'location_id': scene.details.get('location_id'), 'people': people,
            })

    def observe(self, *, command_id: str,
                expected_revision: int) -> PlayerCommandResult:
        """Record explicitly chosen local sight; inspect stays read-only."""
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot observe while travelling')
        from .movement import _visible
        location = state.entities[self.player_id]['location_id']
        occupants = _visible(state.to_dict(), location)
        evidence = {'location_id': location, 'occupants': occupants}
        # Only an explicit `look` records the visible activity at this tick.
        # A plain scene/handoff never creates historical player memory.
        activities = visible_player_activities(state, self.player_id)
        if activities:
            evidence['activities'] = activities
        event = DomainEvent('PlayerObserved', self.player_id,
                            'player deliberately looked around locally',
                            state.time, evidence)
        self.store.append(self.world_id, 'player-observe:' + cid,
                          expected_revision, [event], movement_authorized=True)
        return self.inspect()

    def recall(self) -> PlayerCommandResult:
        """Only player's verified past sightings and addressed unverified speech."""
        state = self._state()
        memories = recall_player_events(self.store, state, self.player_id)
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'memory', memories)

    def status(self) -> PlayerCommandResult:
        """The player's own opt-in RPG record, never another entity's state."""
        state = self._state()
        profile = state.rpg_profiles.get(self.player_id)
        if profile is None:
            return PlayerCommandResult(state.world_id, state.time, state.revision,
                                       'rpg_uninitialized', {'configured': False})
        # Thaw a detached safe record; do not send the WorldState to a client.
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'rpg_status', {'configured': True,
                                                  'profile': _thaw(profile)})

    def supplies(self) -> PlayerCommandResult:
        """Show only initialized, entity-owned goods/money of this player.

        The resource ledger is NOT the unimplemented RPG equipment/inventory
        system. Missing owned quantities are unknown, not fabricated zero.
        """
        state = self._state()
        own = state.resources.get(self.player_id, {})
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'supplies', {
            'balances': {name: qty for name, qty in sorted(own.items())
                         if type(qty) is int and qty >= 0},
        })

    def quests(self) -> PlayerCommandResult:
        """Player-only, read-only quest availability and earned progress."""
        from .player_quests import player_quest_view
        state = self._state()
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   "quests", {"quests": player_quest_view(state, self.player_id)})

    def accept_quest(self, quest_id: str, *, command_id: str,
                     expected_revision: int) -> PlayerCommandResult:
        """Accept only a published scenario quest; no NPC actions are implied."""
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        committed = self.store.append(
            self.world_id, "player-quest:accept:" + cid, expected_revision,
            [DomainEvent("PlayerQuestAccepted", self.player_id,
                         "human explicitly accepted a published quest",
                         state.time, {"quest_id": quest_id})],
            rpg_authorized=True)
        return PlayerCommandResult(committed.world_id, committed.time,
                                   committed.revision, "quest_accepted",
                                   {"quest_id": quest_id})

    def claim_quest(self, quest_id: str, *, command_id: str,
                    expected_revision: int) -> PlayerCommandResult:
        """Claim one reward, conserved by the event reducer at the actual stall."""
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        committed = self.store.append(
            self.world_id, "player-quest:claim:" + cid, expected_revision,
            [DomainEvent("PlayerQuestRewardClaimed", self.player_id,
                         "human explicitly collected a funded local quest reward",
                         state.time, {"quest_id": quest_id})],
            rpg_authorized=True)
        return PlayerCommandResult(committed.world_id, committed.time,
                                   committed.revision, "quest_reward_claimed",
                                   {"quest_id": quest_id, "resource": "coin_copper",
                                    "quantity": 1})

    def purchases(self, limit: int = 20) -> PlayerCommandResult:
        """Return a bounded history of this player's own executed purchases.

        Completed receipts remain known after leaving a market; present-only
        offers do not. This is deliberately not the NPC trade ledger: private
        balances, other buyers and individual resource before/after values
        must never cross the player boundary.
        """
        if type(limit) is not int or not 1 <= limit <= 20:
            raise ValueError('purchase history limit must be an integer from 1 to 20')
        state = self._state()
        own = [(trade['executed_at'], ident, trade)
               for ident, trade in state.market_trades.items()
               if trade['buyer_id'] == self.player_id]
        # Use only persistent fields; equal-tick tie-breaking by ID is stable
        # after JSON snapshots and replay, not a claim of intra-tick order.
        own.sort(key=lambda item: (item[0], item[1]), reverse=True)
        recent = tuple({
            'trade_id': ident, 'offer_id': trade['offer_id'],
            'seller_id': trade['seller_id'], 'site_id': trade['site_id'],
            'resource': trade['resource'], 'quantity': trade['quantity'],
            'unit_price': trade['unit_price'],
            'payment_resource': trade['payment_resource'],
            'total_paid': trade['total_paid'],
            'executed_at': tick,
        } for tick, ident, trade in own[:limit])
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'purchases', {'total': len(own),
                                                 'recent': recent})

    def needs(self) -> PlayerCommandResult:
        """Own configured physiology and verified meals; never infer RPG ST."""
        state = self._state()
        from .player_sustenance import player_sustenance_view
        details = player_sustenance_view(self.store, state, self.player_id)
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'needs', details)

    def meals(self, limit: int = 20) -> PlayerCommandResult:
        """Only verified food actually consumed by this human player."""
        if type(limit) is not int or not 1 <= limit <= 20:
            raise ValueError('meal history limit must be an integer from 1 to 20')
        state = self._state()
        from .player_eating import player_meal_history
        details = player_meal_history(self.store, state, self.player_id, limit)
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'meals', details)

    def deposit_material(self, recipe_id: str, resource: str, quantity: int, *,
                         command_id: str,
                         expected_revision: int) -> PlayerCommandResult:
        """Carry owned inputs into the local site of this player's signed job."""
        cid = self._command_id(command_id)
        if not isinstance(recipe_id, str) or not recipe_id:
            raise ValueError('a contracted production recipe is required')
        from .production import MAX_BATCH, MAX_NAME, _valid_name, recipe_inputs
        if (not _valid_name(resource, MAX_NAME) or type(quantity) is not int
                or not 1 <= quantity <= MAX_BATCH):
            raise ValueError('valid material and bounded positive quantity required')
        state = self._state(expected_revision)
        event_id = 'player-workshop-deposit:' + cid
        if self.store.db.execute(
                'SELECT 1 FROM commands WHERE world_id=? AND command_id=?',
                (self.world_id, event_id)).fetchone():
            raise DuplicateCommand('player material deposit command already recorded')
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot deposit workshop material while travelling')
        recipe = state.production_recipes.get(recipe_id)
        if recipe is None or recipe.get('player_worker_id') != self.player_id:
            raise PermissionError('this player has no signed contract for that recipe')
        site = recipe['site_id']
        if state.entities[self.player_id]['location_id'] != site:
            raise ValueError('player must be physically present at the contracted worksite')
        if resource not in {name for name, _amount in recipe_inputs(recipe)}:
            raise ValueError('material is not an input to the contracted recipe')
        from .market import player_listing_stock
        stock=player_listing_stock(state,self.player_id).get(resource)
        if stock and stock['listed'] and quantity>stock['available']:
            raise ValueError('withdraw the listed material before depositing it')
        committed = self.store.append(
            self.world_id, event_id, expected_revision,
            [DomainEvent(
                'WorkshopMaterialDeposited', self.player_id,
                'player carried owned material into the contracted workshop',
                state.time, {'site_id': site, 'resource': resource,
                             'quantity': quantity},
            )], production_authorized=True, market_authorized=True)
        return PlayerCommandResult(
            committed.world_id, committed.time, committed.revision,
            'material_deposited', {
                'site_id': site, 'resource': resource,
                'quantity': quantity,
            })

    def work(self, recipe_id: str, *, command_id: str,
             expected_revision: int) -> PlayerCommandResult:
        """Start one explicitly contracted, local production job as Carlos.

        Only a recipe naming this player at trusted world bootstrap is usable.
        Inputs/tools stay at the real site; existing production completion and
        funded payroll reducers settle the result during an explicit wait.
        """
        cid = self._command_id(command_id)
        if not isinstance(recipe_id, str) or not recipe_id:
            raise ValueError('a contracted production recipe is required')
        state = self._state(expected_revision)
        if self.store.db.execute(
                'SELECT 1 FROM commands WHERE world_id=? AND command_id=?',
                (self.world_id, 'player-production:' + cid)).fetchone():
            raise DuplicateCommand('player production command already recorded')
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot start work while travelling')
        recipe = state.production_recipes.get(recipe_id)
        if recipe is None or recipe.get('player_worker_id') != self.player_id:
            raise PermissionError('this player has no signed contract for that recipe')
        site = recipe['site_id']
        if state.entities[self.player_id]['location_id'] != site:
            raise ValueError('player must be physically present at the contracted worksite')
        job_id = 'player-' + sha256(cid.encode('ascii')).hexdigest()[:32]
        event = DomainEvent(
            'ProductionStarted', self.player_id,
            'player explicitly started contracted local production',
            state.time, {'id': job_id, 'recipe_id': recipe_id,
                         'npc_id': self.player_id})
        committed = self.store.append(
            self.world_id, 'player-production:' + cid, expected_revision,
            [event], production_authorized=True)
        job = committed.production_jobs[job_id]
        return PlayerCommandResult(
            committed.world_id, committed.time, committed.revision,
            'production_started', {'job_id': job_id, 'recipe_id': recipe_id,
                                   'site_id': site, 'due': job['due']})

    def gifts(self, limit: int = 20) -> PlayerCommandResult:
        """Read only verified, bounded records of this player's delivered gifts.

        Never disclose another donor's transactions or the recipient's
        balances, private needs, relations or internal NPC decisions.
        """
        if type(limit) is not int or not 1 <= limit <= 20:
            raise ValueError('gift history limit must be an integer from 1 to 20')
        state = self._state()
        from .player_gift_history import player_gift_receipts
        details = player_gift_receipts(self.store, state, self.player_id, limit)
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'gifts', details)

    def conversations(self, limit: int = 20) -> PlayerCommandResult:
        """Only this player's completed, local speech and recorded NPC reaction.

        An NPC's reaction is not a verbatim quotation, an objective statement
        of trust, or access to the NPC's private beliefs or intentions.
        """
        if type(limit) is not int or not 1 <= limit <= 20:
            raise ValueError('conversation history limit must be an integer from 1 to 20')
        state = self._state()
        from .player_conversations import player_conversation_history
        details = player_conversation_history(self.store, state, self.player_id, limit)
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'conversations', details)

    def offers(self) -> PlayerCommandResult:
        """Show only physically actionable, posted, local public quotes."""
        state = self._state()
        from .market import _balance, _seller_present
        from .movement import _in_transit
        quotes = []
        from .player_foraging import player_forage_signal
        from .player_needs import player_rest_signal
        if (player_travel_signal(state, self.player_id) is None
                and player_forage_signal(state, self.player_id) is None
                and player_rest_signal(state, self.player_id) is None):
            site = state.entities[self.player_id]['location_id']
            raw = state.to_dict()
            for ident, o in sorted(state.market_offers.items()):
                if (o['site_id'] != site or o['status'] != 'open' or o['seller_id']==self.player_id
                        or not _seller_present(raw, o['seller_id'], site)):
                    continue
                stock = state.resources.get(o['stock_owner_id'], {}).get(o['resource'])
                available = min(o['remaining'], stock) if _balance(stock) else 0
                if available > 0:
                    quotes.append({
                        'offer_id': ident, 'seller_id': o['seller_id'],
                        'resource': o['resource'], 'available': available,
                        'payment_resource': o['payment_resource'],
                        'unit_price': o['unit_price'],
                    })
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'offers', {'offers': tuple(quotes)})

    def buy(self, offer_id: str, quantity: int, expected_unit_price: int, *,
            command_id: str, expected_revision: int) -> PlayerCommandResult:
        """Player-authorized, local, finite transfer from one posted NPC offer.

        Require a genuine human-bound command and exact observed quote terms.
        The event reducer enforces stock, coins, seller presence and conservation.
        """
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot purchase while travelling')
        from .market import MAX_QUANTITY, MAX_PRICE, _id
        from hashlib import sha256
        if (not _id(offer_id) or type(quantity) is not int
                or not 1 <= quantity <= MAX_QUANTITY
                or type(expected_unit_price) is not int
                or not 1 <= expected_unit_price <= MAX_PRICE):
            raise ValueError('valid offer, positive quantity and exact unit price required')
        trade_id = 'player-' + sha256(
            (self.player_id + ':' + cid).encode('utf-8')
        ).hexdigest()[:40]
        committed = self.store.append(
            self.world_id, 'player-buy:' + cid, expected_revision,
            [DomainEvent(
                'MarketTradeExecuted', self.player_id,
                'human player accepted a known local posted market offer',
                state.time, {'id': trade_id, 'buyer_id': self.player_id,
                             'offer_id': offer_id, 'quantity': quantity,
                             'expected_unit_price': expected_unit_price},
            )], market_authorized=True)
        receipt = committed.market_trades[trade_id]
        return PlayerCommandResult(committed.world_id, committed.time,
                                   committed.revision, 'purchased', {
            'trade_id': trade_id,
            'offer_id': offer_id,
            'resource': receipt['resource'],
            'quantity': receipt['quantity'],
            'payment_resource': receipt['payment_resource'],
            'total_paid': receipt['total_paid'],
        })

    def sell(self, resource: str, quantity: int, unit_price: int, *,
             command_id: str, expected_revision: int) -> PlayerCommandResult:
        """Post a real owned local quote; NPCs choose purchases themselves.

        Open quotes commit units for listing purposes. Payment and physical
        custody change only when the market records a purchase.
        """
        cid=self._command_id(command_id)
        state=self._state(expected_revision)
        self._deny_busy(state)
        if player_travel_signal(state,self.player_id) is not None:
            raise ValueError('cannot sell while travelling')
        from .market import MAX_PRICE, MAX_QUANTITY, _id, _positive, player_listing_stock
        if not _id(resource) or not _positive(quantity, MAX_QUANTITY) or not _positive(unit_price, MAX_PRICE):
            raise ValueError('valid listed resource, quantity and unit price required')
        offer_id='player-sale-'+sha256((self.player_id+':'+cid).encode()).hexdigest()[:40]
        if offer_id not in state.market_offers:
            stock=player_listing_stock(state,self.player_id).get(resource)
            if stock is None or quantity>stock['available']:
                raise ValueError('quantity exceeds unlisted owned inventory')
        committed=self.store.append(self.world_id,'player-sell:'+cid,expected_revision,[
            DomainEvent('MarketOfferPosted',self.player_id,'human player posted owned local sale',state.time,{
                'id':offer_id,'seller_id':self.player_id,'stock_owner_id':self.player_id,
                'site_id':state.entities[self.player_id]['location_id'],'resource':resource,
                'quantity':quantity,'payment_resource':'coin_copper','unit_price':unit_price})
        ],market_authorized=True)
        return PlayerCommandResult(committed.world_id,committed.time,committed.revision,'sale_posted',{
            'offer_id':offer_id,'resource':resource,'quantity':quantity,'unit_price':unit_price})

    def withdraw_sale(self, offer_id: str, *,command_id: str, expected_revision: int) -> PlayerCommandResult:
        cid=self._command_id(command_id);state=self._state(expected_revision);self._deny_busy(state)
        offer=state.market_offers.get(offer_id)
        if offer is None or offer['seller_id']!=self.player_id:
            raise PermissionError('only own sale may be withdrawn')
        committed=self.store.append(self.world_id,'player-withdraw:'+cid,expected_revision,[
            DomainEvent('MarketOfferClosed',self.player_id,'human player withdrew own local sale',state.time,{'id':offer_id})
        ],market_authorized=True)
        return PlayerCommandResult(committed.world_id,committed.time,committed.revision,'sale_withdrawn',{'offer_id':offer_id})

    def give(self, recipient_id: str, resource: str, quantity: int, *,
             command_id: str, expected_revision: int) -> PlayerCommandResult:
        """Offer a real owned resource to a nearby NPC who will accept it.

        Acceptance uses the NPC's existing social response to help offers.
        Neither trust nor health/hunger is changed by this transfer alone.
        """
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot hand over goods while travelling')
        from .market import _id, MAX_QUANTITY, player_listing_stock
        if (not _id(recipient_id) or not _id(resource)
                or type(quantity) is not int
                or not 1 <= quantity <= MAX_QUANTITY):
            raise ValueError('valid NPC, resource and quantity 1..1000 required')
        stock=player_listing_stock(state,self.player_id).get(resource)
        if stock and stock['listed'] and quantity>stock['available']:
            raise ValueError('withdraw the listed material before giving it')
        committed = self.store.append(
            self.world_id, 'player-gift:' + cid, expected_revision,
            [DomainEvent(
                'PlayerGiftDelivered', self.player_id,
                'human deliberately offered a physical resource to a nearby NPC',
                state.time, {
                    'recipient_id': recipient_id, 'resource': resource,
                    'quantity': quantity,
                },
            )], gift_authorized=True)
        return PlayerCommandResult(
            committed.world_id, committed.time, committed.revision, 'gifted',
            {'recipient_id': recipient_id, 'resource': resource,
             'quantity': quantity},
        )

    def _deny_busy(self, state) -> None:
        """Keep all existing action gates exclusive for both timed activities."""
        from .player_foraging import player_forage_signal
        from .player_needs import player_rest_signal
        from .production import is_producing
        if is_producing(state.to_dict(), self.player_id):
            raise ValueError('player busy working; wait for completion')
        if player_forage_signal(state, self.player_id) is not None:
            raise ValueError('player busy foraging; wait for completion')
        if player_rest_signal(state, self.player_id) is not None:
            raise ValueError('player busy resting; wait for completion')

    def rest(self, *, command_id: str, expected_revision: int, seconds: int = 1800) -> PlayerCommandResult:
        """Start explicit, location-locked rest; recovery occurs at its due tick."""
        from .player_needs import valid_rest_duration
        if not valid_rest_duration(seconds):
            raise ValueError('rest duration must be 1800..28800 in half-hour steps')
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        if self.store.db.execute(
                'SELECT 1 FROM commands WHERE world_id=? AND command_id=?',
                (self.world_id, 'player-rest:' + cid)).fetchone():
            raise DuplicateCommand('player rest command already recorded')
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot rest while travelling')
        if self.player_id not in state.player_needs:
            raise ValueError('player needs are not configured for this world')
        due = state.time + seconds
        if due > 2**63 - 1:
            raise ValueError('world time would overflow')
        site = state.entities[self.player_id]['location_id']
        schedule_id = 'player-rest:' + self.player_id + ':' + cid
        event = DomainEvent(
            'ScheduledEventCreated', None, 'human explicitly started local rest',
            state.time, {
                'id': schedule_id, 'due': due,
                'order': state.next_schedule_order, 'kind': 'signal',
                'interrupt': False,
                'payload': {'__player_rest': {
                    'player_id': self.player_id, 'site_id': site,
                    'started_at': state.time}},
            })
        saved = self.store.append(
            self.world_id, 'player-rest:' + cid, expected_revision,
            [event], movement_authorized=True, action_authorized=True)
        return PlayerCommandResult(
            saved.world_id, saved.time, saved.revision, 'resting',
            {'site_id': site, 'remaining_seconds': seconds})

    def cancel_rest(self, *, command_id: str, expected_revision: int) -> PlayerCommandResult:
        """Cancel only this player's rest, with no early recovery or refund."""
        from .player_needs import player_rest_signal
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        signal = player_rest_signal(state, self.player_id)
        if signal is None:
            raise ValueError('player is not resting')
        saved = self.store.append(self.world_id, 'player-rest-cancel:' + cid,
            expected_revision, [DomainEvent('ScheduledEventCancelled', None,
                'human explicitly cancelled own local rest', state.time, {'id': signal[0]})],
            movement_authorized=True, action_authorized=True)
        return PlayerCommandResult(saved.world_id, saved.time, saved.revision, 'rest_cancelled', {})

    def check_food(self) -> PlayerCommandResult:
        """See only a qualitative food source at the player's actual site."""
        state = self._state()
        from .player_foraging import local_food_view
        return PlayerCommandResult(state.world_id, state.time, state.revision,
                                   'local_food', local_food_view(state, self.player_id))

    def forage(self, *, command_id: str, expected_revision: int) -> PlayerCommandResult:
        """Start a non-interrupting 60-second, location-locked food search.

        No resource moves at start. A due signal resolves the physical source
        at completion; conflicting NPC/player activity can exhaust it first.
        """
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        if self.store.db.execute(
                'SELECT 1 FROM commands WHERE world_id=? AND command_id=?',
                (self.world_id, 'player-forage:' + cid)).fetchone():
            raise DuplicateCommand('player foraging command already recorded')
        self._deny_busy(state)
        from .player_foraging import local_food_view, FORAGE_SECONDS, forage_seconds
        view = local_food_view(state, self.player_id)
        if view['status'] == 'traveling':
            raise ValueError('cannot forage while travelling')
        if view['status'] == 'foraging':
            raise ValueError('player already foraging')
        if view['status'] != 'present':
            raise ValueError('no initialized, visible wild food to collect here')
        own = state.resources.get(self.player_id, {}).get('food')
        if type(own) is not int or own < 0:
            raise ValueError('player food must have an initialized balance')
        from .movement import _visible
        site = view['location_id']
        duration=forage_seconds(vars(state),self.player_id)
        due = state.time + duration
        if due > 2**63 - 1:
            raise ValueError('world time would overflow')
        schedule_id = 'player-forage:' + self.player_id + ':' + cid
        events = [
            DomainEvent('PlayerObserved', self.player_id,
                        'player inspected the local source before working', state.time,
                        {'location_id': site,
                         'occupants': _visible(state.to_dict(), site)}),
            DomainEvent('ScheduledEventCreated', None,
                        ('player started a sixty-second local forage' if duration==FORAGE_SECONDS else 'player started a skill-assisted local forage'), state.time,
                        {'id': schedule_id, 'due': due,
                         'order': state.next_schedule_order, 'kind': 'signal',
                         'interrupt': False,
                         'payload': {'__player_forage': {
                             'player_id': self.player_id, 'site_id': site,
                             'started_at': state.time}}}),
        ]
        saved = self.store.append(
            self.world_id, 'player-forage:' + cid, expected_revision,
            events, movement_authorized=True, action_authorized=True)
        return PlayerCommandResult(saved.world_id, saved.time, saved.revision,
                                   'foraging', {'site_id': site,
                                                'remaining_seconds': duration})

    def eat(self, resource: str = 'food', *, command_id: str,
            expected_revision: int) -> PlayerCommandResult:
        """Explicitly consume one unit of owned food/bread; no RPG health effects."""
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        if self.store.db.execute(
                'SELECT 1 FROM commands WHERE world_id=? AND command_id=?',
                (self.world_id, 'player-eat:' + cid)).fetchone():
            from .store import DuplicateCommand
            raise DuplicateCommand('player meal command already recorded')
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot eat while travelling')
        if type(resource) is not str or resource not in ('food', 'bread'):
            raise ValueError('only owned food or bread may be eaten')
        from .market import player_listing_stock
        stock=player_listing_stock(state,self.player_id).get(resource)
        if stock is None or stock['available'] < 1:
            raise ValueError('cannot eat absent or reserved food')
        done = self.store.append(
            self.world_id, 'player-eat:' + cid, expected_revision,
            [DomainEvent(
                'PlayerFoodEaten', self.player_id,
                'human explicitly consumed one own food unit with no assumed medical effect',
                state.time, {'resource': resource, 'quantity': 1})],
            consumption_authorized=True)
        details = {'resource': resource, 'quantity': 1,
                   'remaining_owned': done.resources[self.player_id][resource],
                   'health_effect': 'not_modeled'}
        if self.player_id in done.player_needs:
            details['hunger_before'] = state.player_needs[self.player_id]['hunger']
            details['hunger_after'] = done.player_needs[self.player_id]['hunger']
        return PlayerCommandResult(done.world_id, done.time, done.revision,
                                   'ate', details)

    def ask_food(self, recipient_id: str, site_id: str, *,
                 command_id: str, expected_revision: int) -> PlayerCommandResult:
        """Ask a present NPC about a known food site without forcing an answer.

        This is a single atomic, player-authored request_help interaction.
        Only the recipient's own prior belief can be shared, and only when
        the existing NPC reaction would be 'considered'. The answer is
        recorded as unverified hearsay, never a narrator assertion of fact.
        """
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot ask questions while travelling')
        if (not isinstance(recipient_id, str) or recipient_id not in state.npcs
                or type(site_id) is not str or not 1 <= len(site_id) <= 80
                or site_id not in state.locations):
            raise ValueError('an existing NPC and known food site are required')
        from .social import decision
        from .knowledge import FOOD_KEY_PREFIX, parse_food_claim, is_observation_source
        trust = state.relations.get(recipient_id, {}).get(self.player_id, 0)
        reaction, _ = decision('request_help', trust)
        key = FOOD_KEY_PREFIX + site_id
        belief = state.npcs[recipient_id]['beliefs'].get(key)
        can_share = (reaction == 'considered' and belief is not None
                     and parse_food_claim(belief['text']) is not None
                     and (is_observation_source(belief['source'])
                          or belief['received_at'] < state.time))
        message_id = 'player-ask-food-' + cid
        events = [
            DomainEvent('SocialMessageSent', self.player_id,
                        'player asked a nearby NPC about food', state.time,
                        {'id': message_id, 'recipient': recipient_id,
                         'kind': 'request_help',
                         'text': 'Have you seen food at ' + site_id + '?'}),
            DomainEvent('SocialMessageReceived', recipient_id,
                        'NPC independently interpreted the request', state.time,
                        {'id': message_id}),
        ]
        if can_share:
            events.append(DomainEvent(
                'PlayerHearsayReceived', recipient_id,
                'NPC shared its own existing food observation or hearsay',
                state.time, {'player_id': self.player_id,
                             'key': key, 'text': belief['text']}))
        committed = self.store.append(
            self.world_id, 'social:' + message_id, expected_revision,
            events, social_authorized=True)
        recorded = committed.social_messages[message_id]
        if recorded['reaction'] != reaction:
            raise RuntimeError('NPC reaction differed from committed decision')
        details = {'recipient_id': recipient_id, 'site_id': site_id,
                   'reaction': reaction, 'shared': bool(can_share)}
        if can_share:
            details['claim'] = {
                'key': key, 'text': belief['text'], 'status': 'unverified',
            }
        return PlayerCommandResult(committed.world_id, committed.time,
                                   committed.revision, 'asked_food', details)

    def move(self, route_id: str, *, command_id: str,
             expected_revision: int) -> PlayerCommandResult:
        """Start an adjacent journey; arrival occurs only when its due event fires."""
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('player already travelling')
        if not isinstance(route_id, str) or route_id not in state.routes:
            raise ValueError('route is not known at current location')
        route = state.routes[route_id]
        here = state.entities[self.player_id]['location_id']
        if here not in (route['a'], route['b']):
            raise ValueError('player cannot move along a nonadjacent route')
        there = route['b'] if route['a'] == here else route['a']
        trip_id = 'player-travel:' + self.player_id + ':' + cid
        due = state.time + route['seconds']
        event = DomainEvent('ScheduledEventCreated', None,
                            'human player chose an adjacent journey',
                            state.time, {
            'id': trip_id, 'due': due, 'order': state.next_schedule_order,
            'kind': 'signal', 'interrupt': False,
            'payload': {'__player_travel': {
                'player_id': self.player_id, 'route_id': route_id,
                'origin': here, 'destination': there,
                'started_at': state.time,
            }},
        })
        # Local-only trusted capability; never expose store.append to clients.
        committed = self.store.append(
            self.world_id, 'player-move:' + cid, expected_revision,
            [event], movement_authorized=True)
        return PlayerCommandResult(committed.world_id, committed.time,
                                   committed.revision, 'traveling',
                                   {'route_id': route_id, 'remaining_seconds': route['seconds']})

    def wait(self, seconds: int, *, command_id: str,
             expected_revision: int) -> PlayerCommandResult:
        """Advance NPC events and scheduled player arrival without an auto-player AI."""
        cid = self._command_id(command_id)
        before = self._state(expected_revision)
        from .player_foraging import player_forage_signal
        from .player_needs import player_rest_signal
        foraging_before = player_forage_signal(before, self.player_id)
        resting_before = player_rest_signal(before, self.player_id)
        if type(seconds) is not int or seconds <= 0:
            raise ValueError('wait seconds must be a positive integer')
        result = self.engine.advance(
            self.world_id, seconds=seconds, command_id='player-wait:' + cid,
            expected_revision=expected_revision,
            player_observer_id=self.player_id)
        now = result.state
        transit = player_travel_signal(now, self.player_id)
        still_foraging = player_forage_signal(now, self.player_id)
        still_resting = player_rest_signal(now, self.player_id)
        details = {
            'elapsed': result.elapsed_seconds, 'remaining': result.remaining_seconds,
            'interrupted': result.interrupted,
        }
        # The human may witness an NPC eat only when physically present
        # throughout this explicit wait. Never expose NPC hunger, quantities,
        # food ledgers or any remote meal event.
        if player_travel_signal(before, self.player_id) is None:
            witnessed_at = before.entities[self.player_id]['location_id']
            local_meals = []
            for meal_id in result.meals_consumed:
                meal = now.consumptions.get(meal_id)
                if (meal is not None and meal['location_id'] == witnessed_at
                        and before.time <= meal['consumed_at'] <= now.time):
                    local_meals.append({
                        'npc_id': meal['npc_id'], 'activity': 'eating',
                        'at': meal['consumed_at'],
                    })
            if local_meals:
                details['nearby_meals'] = tuple(local_meals)
            # Expose only qualitative *local* NPC-to-NPC speaking, never the
            # private message text, topic, trust delta or hidden intentions.
            nearby_talk = []
            for message_id in result.social_message_ids:
                message = now.social_messages.get(message_id)
                if (message is not None and message['sender'] in now.npcs
                        and message['recipient'] in now.npcs
                        and message['location_id'] == witnessed_at
                        and before.time <= message['sent_at'] <= now.time):
                    nearby_talk.append({
                        'sender_id': message['sender'],
                        'recipient_id': message['recipient'],
                        'activity': 'talking', 'at': message['sent_at'],
                    })
            if nearby_talk:
                details['nearby_conversations'] = tuple(nearby_talk)
        if foraging_before is not None:
            ident, _schedule, payload = foraging_before
            if ident in result.fired_ids:
                before_food = before.resources[self.player_id]['food']
                after_food = now.resources[self.player_id]['food']
                if after_food not in (before_food, before_food + 1):
                    raise RuntimeError('unexpected player food change during search')
                details['forage_result'] = (
                    'collected' if after_food == before_food + 1 else 'depleted')
                details['forage_site_id'] = payload['site_id']
            elif still_foraging is not None:
                details['forage_remaining_seconds'] = still_foraging[1]['due'] - now.time
        if resting_before is not None:
            ident, _schedule, payload = resting_before
            if ident in result.fired_ids:
                details['rest_result'] = 'completed'
                details['rest_site_id'] = payload['site_id']
            elif still_resting is not None:
                details['rest_remaining_seconds'] = still_resting[1]['due'] - now.time
        details.update(work_wait_details(before, now, self.player_id))
        return PlayerCommandResult(now.world_id, now.time, now.revision,
                                   'traveling' if transit is not None else
                                   'resting' if still_resting is not None else
                                   'foraging' if still_foraging is not None else 'ready',
                                   details)

    def interact(self, recipient_id: str, *, kind: str, text: str,
                 command_id: str, expected_revision: int) -> PlayerCommandResult:
        """Deliver only an explicit player speech act; NPC chooses its reaction."""
        cid = self._command_id(command_id)
        state = self._state(expected_revision)
        self._deny_busy(state)
        if player_travel_signal(state, self.player_id) is not None:
            raise ValueError('cannot interact while travelling')
        if (not isinstance(recipient_id, str)
                or recipient_id not in state.npcs or recipient_id == self.player_id):
            raise ValueError('recipient must be an existing NPC')
        if kind not in KINDS or not isinstance(text, str) or not 1 <= len(text) <= 500:
            raise ValueError('invalid social kind or message')
        response = NPCSocialService(self.store, self.clock).interact(
            self.world_id, self.player_id, recipient_id,
            kind=kind, text=text, message_id='player-' + cid,
            expected_revision=expected_revision)
        return PlayerCommandResult(response.state.world_id, response.state.time,
                                   response.state.revision, 'interacted', {
            'recipient_id': recipient_id, 'kind': kind,
            'reaction': response.reaction,
        })
