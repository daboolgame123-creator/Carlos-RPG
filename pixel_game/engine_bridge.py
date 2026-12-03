"""PIXEL-04B: free-walk intentions through existing travel/perception/economy."""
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
from carlos_sim.market import player_listing_stock
from play_physical_supply import WORLD, PLAYER, PEOPLE, seed_physical_supply
from play_village_ar import NPC_NAMES
from play_village_career_genesis import prepare_career_bakery_genesis
from walking import next_road
from combat_service import CombatService
from locomotion_service import VillageLocomotion
from carlos_sim import DomainEvent
from carlos_sim.pixel_combat import ARENA,ROAD
from carlos_sim.store import InvalidEvent
from market_view import MarketCommandError, rejection_code, unavailable_offers
from workshop_view import configure_village_shifts, local_contracts, own_jobs
from news_view import BOARD_SITE, MarketBoard
from atlas_view import RoadAtlas
from reputation_view import RoadFaces, FIELDS as SOCIAL_FIELDS
from rest_control import RestControl
from world_content import NAMES as CONTENT_NAMES
from village_view import public_sight
NPC_NAMES={**NPC_NAMES,**CONTENT_NAMES}

PROFESSIONS = {'baker':'خباز', 'farmer':'مزارع', 'merchant':'تاجر',
               'guard':'حارس', 'courier':'ناقل', 'explorer':'مستكشف',
               'resident':'من سكان القرية'}
PROFESSIONS.update(miner='عامل منجم',blacksmith='حداد',woodcutter='حطاب',charcoal_burner='عامل فحم')
ACTIVITIES = {'resting':'يستريح', 'working':'يعمل', 'foraging':'يجمع الطعام',
              'producing':'ينتج في موقع العمل'}
# These are authored view anchors, NOT physical engine coordinates or routes.
SITES = (
    {'id':'market', 'name':'ساحة السوق', 'x':480, 'y':410, 'radius':145},
    {'id':'bakery', 'name':'المخبز', 'x':212, 'y':228, 'radius':86},
    {'id':'well', 'name':'البئر', 'x':480, 'y':350, 'radius':76},
    {'id':'farm', 'name':'المزرعة', 'x':700, 'y':546, 'radius':100},
    {'id':'home', 'name':'المنزل', 'x':223, 'y':482, 'radius':84},
    {'id':'iron_mine','name':'منجم الحديد','x':815,'y':190,'radius':64},
    {'id':'smithy','name':'الحدادة','x':690,'y':238,'radius':65},
    {'id':'charcoal_kiln','name':'فرن الفحم','x':350,'y':235,'radius':62},
    {'id':'lumberyard','name':'ساحة الحطابين','x':100,'y':340,'radius':68},
)
LOCAL_SLOTS = ((518,432), (400,373), (548,352), (401,456))
# Preserve every original resident's anchor for legacy sessions and parity.
ACTOR_ORDER=sorted(p[0] for p in PEOPLE)+sorted(CONTENT_NAMES)

def display_position(who,site_id):
    i=ACTOR_ORDER.index(who) if who in ACTOR_ORDER else sum(map(ord,who))%9
    if site_id=='market':
        slots=LOCAL_SLOTS+((440,500),(548,490),(376,420),
                           (588,420),(590,456),(480,476),(358,456),(376,500))
        return slots[i%len(slots)]
    site=next(s for s in SITES if s['id']==site_id)
    if i>=len(PEOPLE):
        # Extending the old three-column grid put actors in the lumberyard
        # tree and beside the smithy's tree. These separate authored anchors
        # are collision-safe at all village sites, without changing the map.
        offsets=((44,12),(44,28),(44,44),(-44,12),(-44,28))
        if site_id=='well':
            offsets=((44,12),(66,12),(88,12),(-44,12),(-66,12))
        dx,dy=offsets[(i-len(PEOPLE))%len(offsets)]
        return site['x']+dx,site['y']+dy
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
    def __init__(self, *, economic_play=False, world_content=False):
        if type(economic_play) is not bool:raise ValueError('economic_play must be trusted boolean')
        self.economic_play=economic_play
        if type(world_content) is not bool or world_content and not economic_play:
            raise ValueError('world content requires trusted economic play')
        self.world_content=world_content
        self.clock_origin_seconds=21600 if world_content else 0
        self.notice=None
        self.news_board=MarketBoard()
        self.atlas=RoadAtlas()
        self.walk_target=None
        self.walk_serial=0
        self.navigation_mode='auto'
        self.temporary = TemporaryDirectory(prefix='carlos-pixel03-')
        self.paused, self.speed = True, 60 if world_content else 10
        self.rest_control=RestControl(self,WORLD,PLAYER)
        self.last_wall = time.monotonic()
        self.credit = 0.0
        self.walk_clock = False
        self.serial = 0
        self.lagging = False
        self.error = None
        self.motions = OrderedDict()
        self.commands = OrderedDict()
        try:
            self.store = SQLiteEventStore(Path(self.temporary.name) / 'preview.sqlite')
            # This preview database is discarded when the launcher closes.
            # Keep atomic, replayable writes without a disk flush per movement tick.
            self.store.db.execute("PRAGMA journal_mode=WAL")
            self.store.db.execute("PRAGMA synchronous=NORMAL")
            def genesis(events):
                if economic_play:
                    prepare_career_bakery_genesis(events)
                    configure_village_shifts(events)
                    if world_content:
                        from world_content import configure_world_content
                        configure_world_content(events)
                        for i,event in enumerate(events):
                            if event.event_type=='NPCRoutineConfigured' and event.data['npc_id'] in {'nora','basim'}:
                                events[i]=replace(event,data={**event.data,
                                    'work_start':(event.data['work_start']-21600)%86400,
                                    'work_end':(event.data['work_end']-21600)%86400})
                    events.extend([
                        DomainEvent('LocationCreated',None,'PIXEL-05 declared arena',0,{'id':ARENA,'name':'فسحة البرية'}),
                        DomainEvent('RouteCreated',None,'PIXEL-05 existing travel contract',0,{'id':ROAD,'a':'farm','b':ARENA,'seconds':20})])
                market_start(events)
            seed_physical_supply(self.store, personal_food=2, harvest_yield=3,
                                 initial_market_food=2, playable_demo=True,
                                 player_needs_enabled=economic_play,
                                 trusted_genesis_hook=genesis)
            self.clock = TimeEngine(self.store)
            self.clock.open_session(WORLD)
            self.engine = LivingWorldEngine(
                self.store, self.clock, max_events_per_advance=2000,
                decision_cooldown=3600, navigation_enabled=True,
                routines_enabled=True, survival_enabled=True,
                consumption_enabled=True, supply_enabled=True,
                economic_enabled=True, agriculture_enabled=True,adaptive_market_enabled=economic_play,
                multi_professional_markets_enabled=world_content,
                compound_procurement_enabled=world_content,
                professional_full_life_enabled=world_content,
                retry_known_supplier_enabled=world_content)
            self.gateway = PlayerGateway(self.store, self.clock,
                                         world_id=WORLD, player_id=PLAYER, engine=self.engine)
            self.combat=CombatService(self,WORLD,PLAYER)
            self.locomotion=VillageLocomotion(self,WORLD,PLAYER)
            self.faces=RoadFaces(self,WORLD,PLAYER,names=NPC_NAMES)
            self.atlas.observe(self.gateway.inspect())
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
        before_trip = player_travel_signal(before,PLAYER)
        # Split this SAME bounded pulse at a real due event so accelerated
        # walking chains add no idle time between legs and no extra world time.
        trip=player_travel_signal(before,PLAYER) if self.walk_target is not None else None
        if trip is not None:
            due=trip[1]['due']
            if before.time<due<before.time+seconds:
                first=due-before.time
                self.advance(first)
                return self.advance(seconds-first)
        self.serial += 1
        result = self.engine.advance(WORLD, seconds=seconds,
                                     command_id=f'pixel-clock-{self.serial}',
                                     expected_revision=before.revision)
        # Existing verified SQLite checkpoints bound the replay tail; no cache
        # of mutable world state, migration, or weakening of final full replay.
        # A confirmed arrival is a natural checkpoint boundary. Otherwise the
        # entry command repeatedly replays the entire completed road's tail.
        if self.serial%12==0 or before_trip and before_trip[1]['due']<=result.state.time:
            self.store.snapshot(WORLD)
        after = result.state
        self.rest_control.finish_if_due(after)
        if player_travel_signal(after,PLAYER) is None and after.entities[PLAYER]['location_id'] not in self.atlas.visited:
            self.atlas.observe(self.gateway.inspect())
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
        self.follow_walk()
        if self.navigation_mode!='manual' and 'locomotion' in after.rpg_profiles[PLAYER]:
            if player_travel_signal(self.store.load(WORLD),PLAYER) is None:self.locomotion.sync_site()
        return result

    def follow_walk(self):
        if self.walk_target is None:return
        state=self.store.load(WORLD)
        if player_travel_signal(state,PLAYER) is not None:return
        here=state.entities[PLAYER]['location_id']
        if here==self.walk_target:return
        view=self.gateway.inspect()
        if view.details.get('activity') is not None:return
        road=next_road(state,here,self.walk_target,self.atlas.roads if self.navigation_mode=='map' else None)
        self.walk_serial+=1
        self.gateway.move(road,command_id=f'pixel-walk-{self.walk_serial}',expected_revision=state.revision)

    def walk_pending(self,state):
        return self.walk_target is not None and (player_travel_signal(state,PLAYER) is not None
            or state.entities[PLAYER]['location_id']!=self.walk_target)

    def pump(self, now=None):
        """Bound wall debt and work, including when no browser sends requests."""
        now = time.monotonic() if now is None else now
        elapsed=max(0.0,now-self.last_wall)
        buttons=self.locomotion.buttons
        walking=(now-self.locomotion.input_at<.5 and (buttons['mx'] or buttons['my'])
                 and self.rest_control.previous is None)
        if self.paused or self.error:
            self.last_wall=now
            self.credit=0
            self.walk_clock=False
            return
        if walking:
            self.walk_clock=True
        bounded=self.walk_clock
        if bounded:
            # Process at most one small clock slice per server pass. Carry
            # every earned second across passes, even after movement stops.
            limit=max(12,min(30,self.speed//20))
            earned=round(self.credit+elapsed*self.speed,9)
            draining=not walking and earned>=1
            if elapsed<.15 and earned<limit and not draining:
                return
        else:
            if elapsed<.25:
                return
            limit=30 if self.combat.watching else 300
            earned=self.credit+min(elapsed,.5)*self.speed
        self.last_wall=now
        self.lagging=earned>limit
        seconds=min(limit,int(earned))
        rest=self.rest_control.view(self.store.load(WORLD)) if self.rest_control.previous is not None else None
        if rest:seconds=min(seconds,rest['remaining_seconds'])
        self.credit=(earned if bounded else min(earned,limit))-seconds
        self.walk_clock=walking or (bounded and self.credit>=1)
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
            return self.control_view(command)
        if command.get('action') in SOCIAL_FIELDS:
            self.faces.command(command['action'],cid,{k:v for k,v in command.items() if k not in ('action','command_id')})
            return {**self.snapshot(),'relationships':self.relationships_view()}
        if command.get('action')=='skill_acquire':
            self.combat.acquire_skill(cid,{k:v for k,v in command.items() if k not in ('action','command_id')})
            return self.control_view(command)
        if command.get('action')=='equipment_repair':
            self.combat.repair(cid,{k:v for k,v in command.items() if k not in ('action','command_id')})
            return self.control_view(command)
        combat_state=self.store.load(WORLD).rpg_profiles[PLAYER].get('combat')
        if combat_state and combat_state['status']!='village' and command.get('action') not in ('time','combat_pause','combat_leave','combat_ruins','combat_equip','equipment_equip','equipment_remove'):
            raise ValueError('Finish or leave combat before village actions')
        if command.get('action') in ('combat_class','combat_enter','combat_leave','combat_pause','combat_ruins','combat_equip','character_allocate','equipment_setup','equipment_equip','equipment_remove'):
            self.combat.command(command['action'],{k:v for k,v in command.items() if k not in ('action','command_id')})
        elif command.get('action')=='time':
            if (set(command)!={'action','command_id','paused','speed'}
                    or type(command['paused']) is not bool or type(command['speed']) is not int
                    or command['speed'] not in (10,60,600,3600)):
                raise ValueError('Invalid clock control')
            if self.error and not command['paused']:
                raise ValueError('Engine stopped; restart the isolated session')
            if self.rest_control.previous is not None and command['speed']!=3600:
                raise ValueError('Cancel rest before changing its automatic speed')
            self.paused,self.speed=command['paused'],command['speed']
            self.last_wall=time.monotonic()
            self.credit=0
            self.walk_clock=False
        elif command.get('action')=='rest_cancel':
            if set(command)!={'action','command_id'}:raise ValueError('Invalid rest cancellation')
            self.rest_control.cancel(cid)
            self.last_wall=time.monotonic()
        elif command.get('action')=='travel':
            if set(command)!={'action','command_id','route_id'} or type(command['route_id']) is not str:
                raise ValueError('Invalid travel control')
            if command['route_id']==ROAD:
                raise ValueError('Use the combat entry gate')
            self.gateway.move(command['route_id'], command_id=cid,
                              expected_revision=self.gateway.inspect().revision)
            self.walk_target=None;self.navigation_mode='auto'
            self.locomotion.suspend()
            self.notice='بدأت رحلة فعلية؛ الوصول عند انتهاء زمن الطريق.'
        elif command.get('action') in ('walk','map_travel'):
            if self.store.load(WORLD).entities[PLAYER]['location_id']==ARENA:raise ValueError('Use arena return gate')
            if (set(command)!={'action','command_id','site_id'}
                    or type(command['site_id']) is not str
                    or command['site_id'] not in {s['id'] for s in SITES}):
                raise ValueError('Invalid village walking destination')
            state=self.store.load(WORLD)
            if command['action']=='map_travel':
                if self.gateway.inspect().details.get('activity') is not None:
                    raise ValueError('Finish the current activity before atlas travel')
                signal=player_travel_signal(state,PLAYER)
                origin=signal[2]['destination'] if signal else state.entities[PLAYER]['location_id']
                path=self.atlas.path(state,origin,command['site_id'])
                if ROAD in path:raise ValueError('Use the existing combat entry gate')
            next_road(state,state.entities[PLAYER]['location_id'],command['site_id'])
            # A new intention does not cancel the already committed journey.
            previous=(self.walk_target,self.navigation_mode)
            self.walk_target=command['site_id'];self.navigation_mode='map' if command['action']=='map_travel' else 'manual'
            if command['action']=='map_travel':self.locomotion.suspend()
            try:self.follow_walk()
            except Exception:
                self.walk_target,self.navigation_mode=previous
                raise
            self.motions.clear()
        elif command.get('action') in ('buy','sell','withdraw','eat','work','rest','deposit'):
            action=command['action']
            state=self.store.load(WORLD)
            if self.walk_pending(state):
                if action in ('buy','sell','withdraw'):
                    raise MarketCommandError('not_local', 400,
                                             message='Walking destination has no confirmed local arrival')
                raise ValueError('Walking destination has no confirmed local arrival')
            fields={
                'buy':{'offer_id','quantity','unit_price'},'sell':{'resource','quantity','unit_price'},
                'withdraw':{'offer_id'},'eat':{'resource'},'work':{'recipe_id'},'rest':{'seconds'} if 'seconds' in command else set(),
                'deposit':{'recipe_id','resource','quantity'},
            }[action]
            if set(command)!=fields|{'action','command_id'}:raise ValueError('Invalid economy command fields')
            for field in ('quantity','unit_price'):
                if field in fields and (type(command[field]) is not int or not 1<=command[field]<=1000):raise ValueError('Positive bounded integer required')
            for field in fields-{'quantity','unit_price','seconds'}:
                if type(command[field]) is not str or not 1<=len(command[field])<=64:raise ValueError('Invalid economy identifier')
            kw={'command_id':cid,'expected_revision':self.gateway.inspect().revision}
            if action in ('buy','sell','withdraw'):
                try:
                    if action=='buy':
                        self.gateway.buy(command['offer_id'],command['quantity'],command['unit_price'],**kw)
                        self.notice='تم الشراء ودُفع الثمن من رصيدك الفعلي.'
                    elif action=='sell':
                        self.gateway.sell(command['resource'],command['quantity'],command['unit_price'],**kw)
                        self.notice='نُشر عرض البيع؛ يتحقق الدفع عندما يختار مشترٍ شراءه فعليًا.'
                    else:
                        self.gateway.withdraw_sale(command['offer_id'],**kw)
                        self.notice='أُلغي عرضك المحلي.'
                except (ValueError, PermissionError, InvalidEvent) as exc:
                    raise MarketCommandError(rejection_code(state, PLAYER, command)) from exc
            elif action=='eat':
                self.gateway.eat(command['resource'],**kw);self.notice='تناولت وحدة من طعامك المملوك؛ حُدثت احتياجاتك في المحرك.'
            elif action=='work':
                self.gateway.work(command['recipe_id'],**kw);self.notice='بدأ العمل؛ الأجر يُعرض مدفوعًا بعد تسجيل إيصال فعلي.'
            elif action=='deposit':
                self.gateway.deposit_material(command['recipe_id'],command['resource'],command['quantity'],**kw)
                self.notice='أُودعت المواد المملوكة فعليًا في الورشة.'
            else:
                self.rest_control.start(cid,command.get('seconds',1800))
                self.last_wall=time.monotonic()
                self.walk_clock=False
                self.notice='بدأت الاستراحة؛ الزمن مسرّع تلقائيًا ويمكن إلغاؤها.'
        else:
            raise ValueError('Unsupported action')
        self.commands[cid]=signature
        while len(self.commands)>256:
            self.commands.popitem(last=False)
        return self.control_view(command)

    def control_view(self, command):
        cv=self.combat.view()
        if command.get('action') in ('character_allocate','time','equipment_setup','equipment_equip','equipment_remove','equipment_repair','skill_acquire'):
            return {'player_only':True,'time_seconds':cv['world_time'],**cv}
        if cv['transition'] or cv['combat'] and cv['combat']['status']!='village':return {'combat_only':True,**cv}
        # Walking can submit a new target while the movement key is held.
        # Project its acknowledgement like the regular scene poll.
        return self.snapshot(verify=command.get('action')!='walk')

    def snapshot(self,*,verify=True):
        read_scope=self.store.read_consistent if verify else self.store.read_latest
        with read_scope(WORLD):
            view = self.gateway.local_people()
            status = self.gateway.status()
            scene = self.gateway.inspect()
            self.atlas.observe(scene)
            state = self.store.load(WORLD)
            signal = player_travel_signal(state,PLAYER)
            bag=self.gateway.supplies().details
            needs=self.gateway.needs().details
            quotes=self.gateway.offers().details['offers']
            walking_pending=self.walk_pending(state)
        if (view.time,view.revision)!=(status.time,status.revision):
            raise RuntimeError('Incoherent player view')
        profile=status.details.get('profile',{})
        hp=profile.get('vitals',{}).get('hp',{'current':None,'max':None})
        people = []
        # Unknown sites are never silently projected into market.
        if view.status == 'present' and not walking_pending:
            for i, person in enumerate(view.details['people']):
                site=next((s for s in SITES if s['id']==view.details['location_id']),None)
                if site is None:continue
                x,y=display_position(person['id'],site['id'])
                people.append({
                    'id':person['id'], 'name':NPC_NAMES.get(person['id'], person['name']),
                    'profession':PROFESSIONS.get(person['profession'], 'المهنة غير معلومة'),
                    'activity':ACTIVITIES.get(person['activity'], 'حاضر هنا؛ لا نشاط ظاهر مسجل'),
                    'activity_code':person['activity'],
                    'location_id':site['id'], 'x':x, 'y':y,
                })
        journey=None
        if signal:
            _,schedule,trip=signal
            journey={'route_id':trip['route_id'],'origin':trip['origin'],
                     'destination':trip['destination'],'start':trip['started_at'],'due':schedule['due']}
        sales=[{'offer_id':key,'site_id':o['site_id'],'resource':o['resource'],
                'quantity':o['quantity'],'remaining':o['remaining'],'unit_price':o['unit_price'],
                'status':o['status']} for key,o in state.market_offers.items() if o['seller_id']==PLAYER]
        open_sales=[offer for offer in sales if offer['status']=='open']
        recent_sales=[offer for offer in sales if offer['status']!='open'][-20:]
        trades=[{'resource':o['resource'],'quantity':o['quantity'],'total_paid':o['total_paid'],
                 'at':o['executed_at']} for o in state.market_trades.values() if o['seller_id']==PLAYER][-20:]
        contracts=() if walking_pending or journey else scene.details.get('work_contracts',())
        unavailable = (unavailable_offers(state, view.details['location_id'], people, quotes)
                       if not (walking_pending or journey or scene.details.get('activity')) else [])
        economy={'balances':bag['balances'],'needs':needs,'offers':[] if walking_pending else [dict(q) for q in quotes],
                 'unavailable_offers':unavailable,
                 'sales':open_sales+recent_sales,'sale_stock':player_listing_stock(state,PLAYER),
                 'sale_receipts':trades,'jobs':own_jobs(state, PLAYER),
                 'contracts':local_contracts(state, contracts),
                 'activity':scene.details.get('activity'),
                 'inventory_configured':'armory' in state.rpg_profiles[PLAYER],
                 'equipment_configured':'armory' in state.rpg_profiles[PLAYER],
                 'vitals':profile.get('vitals',{}),
                 'rest':self.rest_control.view(state), 'notice':self.notice}
        board = (self.news_board.read(state, economy, people, PLAYER)
                 if view.status == 'present' and view.details['location_id'] == BOARD_SITE
                 and not (walking_pending or journey or economy['activity']) else None)
        return {'format':'carlos-pixel-read-v1', 'read_only':True,
                'time_seconds':view.time, 'clock_origin_seconds':self.clock_origin_seconds, 'revision':view.revision,
                'player_hp':dict(hp), 'player_level':profile.get('level'),
                'economy':economy,'player_activity':scene.details.get('activity'),
                'news_board':board,
                'combat_view':self.combat.view(state=state),
                'movement_view':self.locomotion.view(state),
                'location_id':view.details['location_id'],
                'location_name':next((s['name'] for s in SITES
                                      if s['id'] == view.details['location_id']), 'موقع غير معروض'),
                'sites':[dict(s) for s in SITES if s['id'] in state.locations], 'people':people,
                'sight':public_sight(state,PLAYER,SITES,NPC_NAMES,display_position,manual=self.navigation_mode=='manual') if self.world_content else None,
                'navigation':{'mode':self.navigation_mode,'target_id':self.walk_target,'pending':walking_pending},
                'player_travel':journey, 'motions':[] if walking_pending else [m for m in self.motions.values() if m['origin']==view.details['location_id']],
                'exits':[dict(r) for r in scene.details.get('exits',())],
                'simulation':{'paused':self.paused,'speed':self.speed,
                              'lagging':self.lagging,
                              'error':'توقفت نبضة المحرك؛ أعد تشغيل الجلسة المؤقتة.' if self.error else None}}

    def atlas_view(self):
        with self.store.read_consistent(WORLD):
            scene=self.gateway.inspect()
            self.atlas.observe(scene)
            state=self.store.load(WORLD)
            view=self.atlas.project(state,PLAYER,target=self.walk_target,paused=self.paused,speed=self.speed)
            view['activity']=scene.details.get('activity')
            view['clock_origin_seconds']=self.clock_origin_seconds
            return view

    def relationships_view(self):
        return self.faces.view()

    def close(self):
        self.store.close()
        self.temporary.cleanup()
