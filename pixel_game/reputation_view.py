"""Firsthand social read boundary; the existing engine owns every decision.

No relationship score, private NPC state, new events or save fields live here.
"""
import json

from carlos_sim.domain import canonical
from carlos_sim.market import FORBIDDEN
from carlos_sim.movement import player_travel_signal
from carlos_sim.store import DuplicateCommand

FIELDS = {
    'social_observe': set(),
    'social_speak': {'recipient_id', 'kind', 'text'},
    'social_gift': {'recipient_id', 'resource', 'quantity'},
    'social_food': {'recipient_id', 'site_id'},
}
PREFIX = {'social_observe': 'player-observe:', 'social_speak': 'social:player-',
          'social_gift': 'player-gift:', 'social_food': 'social:player-ask-food-'}
CAUSE = {'social_observe': 'player deliberately looked around locally', 'social_speak': 'local interaction',
         'social_gift': 'human deliberately offered a physical resource to a nearby NPC',
         'social_food': 'player asked a nearby NPC about food'}


class RoadFaces:
    def __init__(self, session, world, player, *, names=None):
        self.s, self.world, self.player = session, world, player
        self.names = names or {}

    def command(self, action, cid, data):
        if action not in FIELDS or set(data) != FIELDS[action]:
            raise ValueError('Invalid social command fields')
        # Read the durable engine receipt BEFORE current presence/busy checks.
        # A lost acknowledgement can be recovered after departure or restart.
        for old_action, prefix in PREFIX.items():
            row = self.s.store.db.execute(
                'SELECT payload FROM events WHERE world_id=? AND command_id=? ORDER BY seq LIMIT 1',
                (self.world, prefix + cid)).fetchone()
            if not row:
                continue
            event = json.loads(row[0])
            expected = self.receipt(action, cid, data)
            actual = {key: event.get(key) for key in ('event_type', 'actor_id', 'cause')}
            actual['data'] = event['data'] if action != 'social_observe' else {}
            if old_action != action or canonical(actual) != canonical(expected):
                raise DuplicateCommand('Social command ID reused with different payload')
            self.s.store.verify(self.world)
            return
        state = self.s.store.load(self.world)
        scene = self.s.gateway.inspect()
        combat = state.rpg_profiles.get(self.player, {}).get('combat')
        if (self.s.walk_pending(state) or player_travel_signal(state, self.player)
                or scene.details.get('activity') or (combat and combat['status'] != 'village')):
            raise ValueError('Confirmed idle village presence required')
        if action != 'social_observe':
            target = data['recipient_id']
            local = {p['id'] for p in self.s.gateway.local_people().details['people']}
            if type(target) is not str or target not in local:
                raise ValueError('Recipient is not locally visible')
        kw = {'command_id': cid, 'expected_revision': state.revision}
        if action == 'social_observe':
            self.s.gateway.observe(**kw)
        elif action == 'social_speak':
            self.s.gateway.interact(**data, **kw)
        elif action == 'social_gift':
            self.s.gateway.give(**data, **kw)
        else:
            # The gateway accepts existing sites. This adapter narrows that to
            # the player's actually disclosed atlas, never hidden world sites.
            if type(data['site_id']) is not str or data['site_id'] not in self.s.atlas.known_places:
                raise ValueError('Food question requires a disclosed site')
            self.s.gateway.ask_food(**data, **kw)

    def receipt(self, action, cid, data):
        if action == 'social_observe':
            kind, payload = 'PlayerObserved', {}
        elif action == 'social_gift':
            kind, payload = 'PlayerGiftDelivered', data
        else:
            kind = 'SocialMessageSent'
            if action == 'social_food':
                payload = {'id': 'player-ask-food-' + cid, 'recipient': data['recipient_id'],
                           'kind': 'request_help', 'text': 'Have you seen food at ' + data['site_id'] + '?'}
            else:
                payload = {'id': 'player-' + cid, 'recipient': data['recipient_id'],
                           'kind': data['kind'], 'text': data['text']}
        return {'event_type': kind, 'actor_id': self.player, 'cause': CAUSE[action], 'data': payload}

    def view(self):
        with self.s.store.read_consistent(self.world):
            state = self.s.store.load(self.world)
            # Existing memory verifier enforces authorized local witnessing;
            # other NPC dialogue is never reconstructed from raw event text.
            memory = self.s.gateway.recall().details
            scene = self.s.gateway.inspect()
            people = self.s.gateway.local_people()
            combat = state.rpg_profiles.get(self.player, {}).get('combat')
            unavailable = bool(self.s.walk_pending(state) or player_travel_signal(state, self.player)
                               or scene.details.get('activity') or (combat and combat['status'] != 'village'))
            local = {} if unavailable else {p['id']: p for p in people.details['people']}
            known, history = {}, []

            def remember(who):
                if who in state.npcs:
                    return known.setdefault(who, {'id': who, 'name': self.names.get(who, state.entities[who]['name']),
                                                 'last_seen': None, 'response': None})

            for seq, raw in self.s.store.db.execute(
                    'SELECT seq,payload FROM events WHERE world_id=? AND seq<=? ORDER BY seq',
                    (self.world, state.revision)):
                event = json.loads(raw)
                kind, actor, data = event['event_type'], event['actor_id'], event['data']
                row = None
                if kind == 'PlayerObserved' and actor == self.player:
                    ids = []
                    for who in data['occupants']:
                        person = remember(who)
                        if person is not None:
                            person['last_seen'] = {'site_id': data['location_id'], 'at': event['time']}
                            ids.append(who)
                    if ids:
                        row = {'type': 'sighting', 'people': ids, 'site_id': data['location_id']}
                elif kind == 'SocialMessageSent' and actor == self.player:
                    msg = state.social_messages.get(data['id'])
                    if msg and msg['status'] == 'received' and msg['sender'] == self.player:
                        person = remember(msg['recipient'])
                        if person is not None:
                            person['response'] = {'reaction': msg['reaction'], 'at': msg['sent_at']}
                            person['last_seen'] = {'site_id': msg['location_id'], 'at': msg['sent_at']}
                            row = {'type': 'speech', 'person_id': msg['recipient'], 'kind': msg['kind'],
                                   'text': msg['text'], 'reaction': msg['reaction'], 'site_id': msg['location_id']}
                            if event['cause'] == 'player asked a nearby NPC about food':
                                row['question_site'] = msg['text'][len('Have you seen food at '):-1]
                elif kind == 'PlayerGiftDelivered' and actor == self.player:
                    if remember(data['recipient_id']) is not None:
                        row = {'type': 'gift', 'person_id': data['recipient_id'],
                               'resource': data['resource'], 'quantity': data['quantity']}
                elif kind == 'PlayerHearsayReceived' and data['player_id'] == self.player:
                    if remember(actor) is not None:
                        row = {'type': 'hearsay', 'person_id': actor, 'claim': data['text'],
                               'key': data['key'], 'status': 'unverified'}
                if row is not None:
                    history.append({'id': seq, 'at': event['time'], **row})
            for who in local:
                remember(who)
            offers = self.s.gateway.offers().details['offers'] if not unavailable else ()
            for person in known.values():
                here = local.get(person['id'])
                person['local'] = here is not None
                # Do not read remote roles, positions, activities or inventories.
                person['profession'] = here['profession'] if here else None
                person['activity'] = here['activity'] if here else None
                person['offers'] = [dict(o) for o in offers if o['seller_id'] == person['id']]
            balances = self.s.gateway.supplies().details['balances']
            return {'format': 'carlos-road-faces-v1', 'revision': state.revision,
                    'time_seconds': state.time, 'can_interact': not unavailable,
                    'location_id': people.details['location_id'],
                    'people': sorted(known.values(), key=lambda p: (not p['local'], p['id'])),
                    'history': list(reversed(history[-80:])),
                    'witnesses': [dict(w) for w in reversed(memory.get('witnessed_events', ()))],
                    'gift_resources': {k: v for k, v in balances.items()
                                       if k not in FORBIDDEN and type(v) is int and v > 0},
                    'known_sites': [{'id': p, 'name': state.locations[p]['name']}
                                    for p in sorted(self.s.atlas.known_places)]}
