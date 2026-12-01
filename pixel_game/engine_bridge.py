"""Narrow read-only adapter. One disposable engine session, no HTTP commands."""
from dataclasses import replace
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

REPO = Path(__file__).resolve().parents[1]
for directory in (REPO / 'simulation/src', REPO / 'simulation/scenarios/test_village'):
    if str(directory) not in sys.path:
        sys.path.insert(0, str(directory))

from carlos_sim import SQLiteEventStore, TimeEngine, PlayerGateway
from play_physical_supply import WORLD, PLAYER, seed_physical_supply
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
        self.temporary = TemporaryDirectory(prefix='carlos-pixel02-')
        try:
            self.store = SQLiteEventStore(Path(self.temporary.name) / 'preview.sqlite')
            seed_physical_supply(self.store, personal_food=2, harvest_yield=3,
                                 initial_market_food=2, playable_demo=True,
                                 trusted_genesis_hook=market_start)
            self.clock = TimeEngine(self.store)
            self.clock.open_session(WORLD)
            self.gateway = PlayerGateway(self.store, self.clock,
                                         world_id=WORLD, player_id=PLAYER)
        except Exception:
            if hasattr(self, 'store'):
                self.store.close()
            self.temporary.cleanup()
            raise

    def snapshot(self):
        with self.store.read_consistent(WORLD):
            view = self.gateway.local_people()
            status = self.gateway.status()
        if (view.time,view.revision)!=(status.time,status.revision):
            raise RuntimeError('Incoherent player view')
        profile=status.details.get('profile',{})
        hp=profile.get('vitals',{}).get('hp',{'current':None,'max':None})
        people = []
        # Unknown sites are never silently projected into market.
        if view.status == 'present' and view.details['location_id'] == 'market':
            for i, person in enumerate(view.details['people']):
                x,y = LOCAL_SLOTS[i] if i < len(LOCAL_SLOTS) else (380+(i%5)*38, 490+(i//5)*32)
                people.append({
                    'id':person['id'], 'name':NPC_NAMES.get(person['id'], person['name']),
                    'profession':PROFESSIONS.get(person['profession'], 'المهنة غير معلومة'),
                    'activity':ACTIVITIES.get(person['activity'], 'حاضر هنا؛ لا نشاط ظاهر مسجل'),
                    'location_id':'market', 'x':x, 'y':y,
                })
        return {'format':'carlos-pixel-read-v1', 'read_only':True,
                'time_seconds':view.time, 'revision':view.revision,
                'player_hp':dict(hp), 'player_level':profile.get('level'),
                'location_id':view.details['location_id'],
                'location_name':next((s['name'] for s in SITES
                                      if s['id'] == view.details['location_id']), 'موقع غير معروض'),
                'sites':[dict(s) for s in SITES], 'people':people}

    def close(self):
        self.store.close()
        self.temporary.cleanup()
