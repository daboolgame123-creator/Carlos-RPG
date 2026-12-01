"""PIXEL-03: bounded server clock + existing player/independent NPC engine."""
from collections import OrderedDict
from dataclasses import replace
from pathlib import Path
import sys
import time
from tempfile import TemporaryDirectory

REPO = Path(__file__).resolve().parents[1]
for directory in (REPO / 'simulation/src', REPO / 'simulation/scenarios/test_village'):
    if str(directory) not in sys.path:
        sys.path.insert(0, str(directory))

from carlos_sim import SQLiteEventStore, TimeEngine, PlayerGateway, LivingWorldEngine
from carlos_sim.movement import player_travel_signal, _in_transit
from play_physical_supply import WORLD, PLAYER, PEOPLE, seed_physical_supply
from play_village_ar import NPC_NAMES

PROFESSIONS = {'baker':'خباز', 'farmer':'مزارع', 'merchant':'تاجر',
               'guard':'حارس', 'courier':'ناقل', 'explorer':'مستكشف',
               'resident':'من سكان القرية'}
ACTIVITIES = {'resting':'يستريح', 'working':'يعمل', 'foraging':'يجمع الطعام',
              'producing':'ينتج في موقع العمل'}
# These are authored view anchors, NOT physical engine coordinates or routes.
SITES = (
    {'id':'market', 'name':'ساحة السوق', 'x':480, 'y':410, 'radius':145},
    {'id':'bakery', 'name':'المخبز', 'x':212, 'y':228, 'radius':62},
    {'id':'well', 'name':'البئر', 'x':480, 'y':350, 'radius':28},
    {'id':'farm', 'name':'المزرعة', 'x':700, 'y':546, 'radius':62},
    {'id':'home', 'name':'المنزل', 'x':223, 'y':482, 'radius':60},
)
LOCAL_SLOTS = ((518,432), (400,373), (548,352), (401,456))
ACTOR_ORDER=sorted(p[0] for p in PEOPLE)

def display_position(who,site_id):
    i=ACTOR_ORDER.index(who) if who in ACTOR_ORDER else sum(map(ord,who))%9
    if site_id=='market':
        slots=LOCAL_SLOTS+((440,500),(548,490),(376,420))
        return slots[i%len(slots)]
    site=next(s for s in SITES if s['id']==site_id)
    return site['x']+(i%3-1)*22,site['y']+12+(i//3)*16


def market_start(events):
    """Choose the observer's start at genesis; preserve every NPC and resource."""
    indices = [i for i,e in enumerate(events)
               if e.event_type == 'EntityCreated' and e.data['id'] == PLAYER]
    if len(indices) != 1:
        raise ValueError('Expected one player in existing fixture')
    i = indices[0]
    events[i] = replace(events[i], cause='trusted PIXEL-02 observer market start',
                        data={**events[i].data, 'location_id':'market'})


class EngineReadSession:
    def __init__(self):
        self.temporary = TemporaryDirectory(prefix='carlos-pixel03-')
        self.paused, self.speed = True, 10
        self.last_wall = time.monotonic()
        self.credit = 0.0
        self.serial = 0
        self.lagging = False
        self.error = None
        self.motions = OrderedDict()
        self.commands = OrderedDict()
        try:
            self.store = SQLiteEventStore(Path(self.temporary.name) / 'preview.sqlite')
            seed_physical_supply(self.store, personal_food=2, harvest_yield=3,
                                 initial_market_food=2, playable_demo=True,
                                 trusted_genesis_hook=market_start)
            self.clock = TimeEngine(self.store)
            self.clock.open_session(WORLD)
            self.engine = LivingWorldEngine(
                self.store, self.clock, max_events_per_advance=2000,
                decision_cooldown=3600, navigation_enabled=True,
                routines_enabled=True, survival_enabled=True,
                consumption_enabled=True, supply_enabled=True,
                economic_enabled=True, agriculture_enabled=True)
            self.gateway = PlayerGateway(self.store, self.clock,
                                         world_id=WORLD, player_id=PLAYER, engine=self.engine)
        except Exception:
            if hasattr(self, 'store'):
                self.store.close()
            self.temporary.cleanup()
            raise

    def advance(self, seconds):
        """Trusted bounded clock pulse; never a client-supplied time jump."""
        if type(seconds) is not int or not 1 <= seconds <= 300:
            raise ValueError('Clock step must be 1..300 seconds')
        before = self.store.load(WORLD)
        self.serial += 1
        result = self.engine.advance(WORLD, seconds=seconds,
                                     command_id=f'pixel-clock-{self.serial}',
                                     expected_revision=before.revision)
        # Existing verified SQLite checkpoints bound the replay tail; no cache
        # of mutable world state, migration, or weakening of final full replay.
        if self.serial%12==0:
            self.store.snapshot(WORLD)
        after = result.state
        # A stationary observer can witness the start of a local departure.
        # No remote location/activity lookup is exported after that sighting.
        if player_travel_signal(before, PLAYER) is None:
            here = before.entities[PLAYER]['location_id']
            before_raw=before.to_dict()
            known = {who for who in before.npcs
                     if before.entities[who]['location_id'] == here and not _in_transit(before_raw,who)}
            for ident,trip in after.travels.items():
                arrived_here=any(previous['npc_id']==trip['npc_id']
                                 and previous['destination']==here and previous['status']=='arrived'
                                 and before.time<=previous['due']<=trip['start']
                                 for previous in after.travels.values())
                if (ident not in self.motions and (trip['npc_id'] in known or arrived_here)
                        and trip['origin'] == here and before.time <= trip['start'] <= after.time):
                    who=trip['npc_id']
                    self.motions[ident] = {
                        'id':ident, 'actor_id':who, 'name':NPC_NAMES.get(who,before.entities[who]['name']),
                        'origin':trip['origin'], 'destination':trip['destination'],
                        'route_id':trip['route_id'], 'start':trip['start'], 'due':trip['due'],
                        'from_x':display_position(who,trip['origin'])[0],
                        'from_y':display_position(who,trip['origin'])[1],
                        'to_x':display_position(who,trip['destination'])[0],
                        'to_y':display_position(who,trip['destination'])[1],
                    }
            while len(self.motions)>32:
                self.motions.popitem(last=False)
        return result

    def pump(self, now=None):
        """Bound wall debt and work, including when no browser sends requests."""
        now = time.monotonic() if now is None else now
        elapsed=max(0.0,now-self.last_wall)
        if elapsed < .25:
            return
        self.last_wall=now
        if self.paused or self.error:
            self.credit=0
            return
        self.credit += min(elapsed,.5)*self.speed
        self.lagging=self.credit>300
        seconds=min(300,int(self.credit))
        self.credit=min(self.credit,300)-seconds
        if seconds:
            try:
                self.advance(seconds)
            except Exception as exc:
                self.paused=True
                self.error=f'{type(exc).__name__}: {exc}'
                self.credit=0

    def control(self, command):
        if type(command) is not dict:
            raise ValueError('Invalid command')
        cid=command.get('command_id')
        if type(cid) is not str or not 1<=len(cid)<=64 or not all(c.isascii() and (c.isalnum() or c in '._-') for c in cid):
            raise ValueError('Invalid command ID')
        signature=repr(sorted(command.items()))
        if cid in self.commands:
            if self.commands[cid]!=signature:
                raise ValueError('Command ID reused with different payload')
            return self.snapshot()
        if command.get('action')=='time':
            if (set(command)!={'action','command_id','paused','speed'}
                    or type(command['paused']) is not bool or type(command['speed']) is not int
                    or command['speed'] not in (10,60,600,3600)):
                raise ValueError('Invalid clock control')
            if self.error and not command['paused']:
                raise ValueError('Engine stopped; restart the isolated session')
            self.paused,self.speed=command['paused'],command['speed']
            self.last_wall=time.monotonic()
            self.credit=0
        elif command.get('action')=='travel':
            if set(command)!={'action','command_id','route_id'} or type(command['route_id']) is not str:
                raise ValueError('Invalid travel control')
            self.gateway.move(command['route_id'], command_id=cid,
                              expected_revision=self.gateway.inspect().revision)
        else:
            raise ValueError('Unsupported action')
        self.commands[cid]=signature
        while len(self.commands)>256:
            self.commands.popitem(last=False)
        return self.snapshot()

    def snapshot(self):
        with self.store.read_consistent(WORLD):
            view = self.gateway.local_people()
            status = self.gateway.status()
            scene = self.gateway.inspect()
            state = self.store.load(WORLD)
            signal = player_travel_signal(state,PLAYER)
        if (view.time,view.revision)!=(status.time,status.revision):
            raise RuntimeError('Incoherent player view')
        profile=status.details.get('profile',{})
        hp=profile.get('vitals',{}).get('hp',{'current':None,'max':None})
        people = []
        # Unknown sites are never silently projected into market.
        if view.status == 'present':
            for i, person in enumerate(view.details['people']):
                site=next(s for s in SITES if s['id']==view.details['location_id'])
                x,y=display_position(person['id'],site['id'])
                people.append({
                    'id':person['id'], 'name':NPC_NAMES.get(person['id'], person['name']),
                    'profession':PROFESSIONS.get(person['profession'], 'المهنة غير معلومة'),
                    'activity':ACTIVITIES.get(person['activity'], 'حاضر هنا؛ لا نشاط ظاهر مسجل'),
                    'location_id':site['id'], 'x':x, 'y':y,
                })
        journey=None
        if signal:
            _,schedule,trip=signal
            journey={'route_id':trip['route_id'],'origin':trip['origin'],
                     'destination':trip['destination'],'start':trip['started_at'],'due':schedule['due']}
        return {'format':'carlos-pixel-read-v1', 'read_only':True,
                'time_seconds':view.time, 'revision':view.revision,
                'player_hp':dict(hp), 'player_level':profile.get('level'),
                'location_id':view.details['location_id'],
                'location_name':next((s['name'] for s in SITES
                                      if s['id'] == view.details['location_id']), 'موقع غير معروض'),
                'sites':[dict(s) for s in SITES], 'people':people,
                'player_travel':journey, 'motions':list(self.motions.values()),
                'exits':[dict(r) for r in scene.details.get('exits',())],
                'simulation':{'paused':self.paused,'speed':self.speed,
                              'lagging':self.lagging,
                              'error':'توقفت نبضة المحرك؛ أعد تشغيل الجلسة المؤقتة.' if self.error else None}}

    def close(self):
        self.store.close()
        self.temporary.cleanup()
