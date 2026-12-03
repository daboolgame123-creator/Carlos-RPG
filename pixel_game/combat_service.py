"""One authoritative combat clock; same SQLite event store and RPG profile."""
import time
from carlos_sim import DomainEvent
from carlos_sim.pixel_combat import ARENA,ROAD,CLASSES,LAYOUT,IDLE,ITEMS,validate_input
from carlos_sim.movement import player_travel_signal

class CombatService:
    def __init__(self,session,world,player):
        self.s=session;self.world=world;self.player=player;self.serial=0
        self.buttons=dict(IDLE);self.last=time.monotonic();self.input_at=self.last
        self.pressed={k:False for k in ('attack','special','utility')}
        self.error=None
        self.credit=0.
        self.checkpoint=None
        state=self.s.store.load(self.world);c=state.rpg_profiles[self.player].get('combat')
        trip=player_travel_signal(state,self.player)
        self.watching=bool(c and (c['status']!='village' or state.entities[self.player]['location_id']==ARENA
                                  or (trip and trip[2]['destination']==ARENA)))
    def record(self,action,**data):
        return self._record_from(self.s.store.load(self.world),action,**data)
    def _record_from(self,state,action,**data):
        self.serial+=1
        result=self.s.store.append(self.world,f'combat-{state.revision}-{self.serial}',state.revision,[
            DomainEvent('PlayerCombatAction',self.player,
                        'Authoritative village movement' if action.startswith('village_') else 'Authoritative combat rule',
                        state.time,{'player_id':self.player,'action':action,**data})],rpg_authorized=True,checkpoint=True,previous_checkpoint=self.checkpoint)
        # Existing verified snapshots bound normal load cost. Full verify still
        # replays every combat input in tests/return, no separate save or DB.
        # Only discard this service's previous DERIVED checkpoint, never events
        # or village checkpoints. Latest snapshot remains checksum-validated.
        self.checkpoint=result.revision
        return result
    def repair(self,cid,data):
        return self.durable('repair','equipment-repair:',cid,data,{'item','method','service_id','expected_condition','expected_nonce'})
    def acquire_skill(self,cid,data):
        return self.durable('skill_acquire','skill-acquire:',cid,data,{'skill_id','expected_spent'})
    def durable(self,action,prefix,cid,data,fields):
        # Persist the external command identity. Retry uses the exact historical
        # event/revision, even after session cache eviction or process restart.
        import json
        from carlos_sim.store import DuplicateCommand
        from carlos_sim.domain import _thaw,canonical
        if set(data)!=fields:
            raise ValueError('Invalid durable command fields')
        key=prefix+cid
        row=self.s.store.db.execute('SELECT payload FROM events WHERE world_id=? AND command_id=? ORDER BY seq', (self.world,key)).fetchone()
        if row:
            old=DomainEvent.from_dict(json.loads(row[0]))
            expected={'player_id':self.player,'action':action,**data}
            # Python equality conflates False/0 and 1/1.0; command identity
            # compares canonical JSON, preserving the strict counter types.
            if canonical(_thaw(old.data))!=canonical(expected):raise DuplicateCommand('Command ID reused with different payload')
            return self.s.store.load(self.world)
        state=self.s.store.load(self.world)
        reason='Authoritative equipment repair' if action=='repair' else 'Authoritative skill acquisition'
        result=self.s.store.append(self.world,key,state.revision,[DomainEvent('PlayerCombatAction',self.player,reason,state.time,{'player_id':self.player,'action':action,**data})],rpg_authorized=True,checkpoint=True)
        return result
    def input(self,value,*,compact=False):
        self.buttons=validate_input(value);self.input_at=time.monotonic()
        for k in self.pressed:self.pressed[k]=self.pressed[k] or self.buttons[k]
        return self.view(compact=compact)
    def pump(self,now=None):
        if self.error or not self.watching:return
        now=time.monotonic() if now is None else now
        elapsed=now-self.last
        self.last=now
        state=self.s.store.load(self.world);c=state.rpg_profiles[self.player].get('combat')
        if c and c['status']=='returning' and not player_travel_signal(state,self.player) and state.entities[self.player]['location_id']=='farm':
            self._record_from(state,'returned');self.watching=False;return
        if c and c['status']=='village' and state.entities[self.player]['location_id']==ARENA and not player_travel_signal(state,self.player):
            self._record_from(state,'explore_enter');self.buttons=dict(IDLE);self.pressed={k:False for k in self.pressed};self.credit=0.;return
        if not c or c['status']!='active' or c['paused']:
            self.credit=0.;return
        self.credit=min(.25,self.credit+min(.25,max(0.,elapsed)))
        for _ in range(min(2,int((self.credit+1e-9)/.1))):
            buttons=({**self.buttons,**{k:self.buttons[k] or self.pressed[k] for k in self.pressed}}
                     if now-self.input_at<.5 else dict(IDLE))
            current=state.rpg_profiles[self.player]['combat']
            if current['status']!='active':self.credit=0.;break
            state=self._record_from(state,'explore_step',milliseconds=100,input=buttons);self.credit=max(0.,self.credit-.1)
            self.pressed={k:False for k in self.pressed}
    def view(self,*,compact=False,state=None):
        # Snapshot callers can pass their already verified immutable read
        # projection, avoiding a second full event replay in one HTTP read.
        state=self.s.store.load(self.world) if state is None else state
        p=state.rpg_profiles[self.player]
        from carlos_sim.domain import _thaw
        from carlos_sim.pixel_progression import view as development_view
        from carlos_sim.pixel_equipment import view as equipment_view
        from carlos_sim.pixel_durability import decorate
        from carlos_sim.pixel_skills import view as skills_view
        # Quote reads immutable collections; avoid copying the entire world and
        # event-derived economic history on every combat/character poll.
        trip=player_travel_signal(state,self.player)
        gear=decorate(vars(state),self.player,equipment_view(p,traveling=trip is not None))
        transition=None
        if trip is not None and trip[2]['route_id']==ROAD:
            transition={**{key:trip[2][key] for key in ('route_id','origin','destination')},
                        'start':trip[2]['started_at'],'due':trip[1]['due']}
        view={'revision':state.revision,'combat':_thaw(p.get('combat')),'vitals':_thaw(p['vitals']),
                'development':_thaw(development_view(p)),
                'gear':gear,
                'progress':{k:_thaw(p[k]) for k in ('level','xp_current','xp_goal','inventory','equipment')},
                'world_time':state.time,'simulation':{'speed':self.s.speed,'paused':self.s.paused,'lagging':self.s.lagging},
                'error':'توقف القتال بسبب خطأ في المحرك؛ أعد تشغيل التجربة.' if self.error else None,
                'location_id':state.entities[self.player]['location_id'],
                'traveling':trip is not None,'transition':transition}
        if compact:
            # Definitions and the closed skill tree are fetched by the existing
            # full character endpoint when opened, not sent ten times a second.
            return {'format':'carlos-combat-frame-v1',**view}
        return {**view,'items':_thaw(ITEMS),'classes':_thaw(CLASSES),
                'layout':_thaw(LAYOUT),'skills':skills_view(vars(state),self.player)}
    def command(self,action,data):
        state=self.s.store.load(self.world)
        if action=='combat_class':
            if set(data)!={'class_id'}:raise ValueError('Invalid class command')
            old=state.rpg_profiles[self.player].get('combat')
            if old and old['class_id']==data['class_id']:return
            self.record('explore_class',class_id=data['class_id'])
        elif action=='combat_enter':
            if data or state.entities[self.player]['location_id']!='farm' or player_travel_signal(state,self.player):raise ValueError('Confirmed farm arrival required')
            c=state.rpg_profiles[self.player].get('combat')
            if not c or c['status']!='village':raise ValueError('Class setup required')
            self.s.gateway.move(ROAD,command_id=f'combat-out-{state.revision}',expected_revision=state.revision)
            self.watching=True;self.last=time.monotonic()
            self.s.walk_target=None;self.s.navigation_mode='auto'
        elif action=='combat_leave':
            if data:raise ValueError('Invalid return command')
            self.record('leave')
            self.s.gateway.move(ROAD,command_id=f'combat-back-{state.revision}',expected_revision=self.s.store.load(self.world).revision)
        elif action=='combat_ruins' and not data:
            self.record('ruins')
            self.buttons=dict(IDLE);self.pressed={k:False for k in self.pressed}
        elif action=='combat_equip' and set(data)=={'item'}:
            self.record('equip',item=data['item'])
        elif action=='equipment_setup' and not data:
            if 'armory' not in state.rpg_profiles[self.player] or 'durability' not in state.rpg_profiles[self.player] or 'skills' not in state.rpg_profiles[self.player]:self.record('gear_setup')
        elif action=='equipment_equip' and set(data)=={'item'}:
            self.record('gear_equip',item=data['item'])
        elif action=='equipment_remove' and set(data)=={'slot'}:
            self.record('gear_remove',slot=data['slot'])
        elif action=='character_allocate' and set(data)=={'attribute','expected_spent'}:
            self.record('allocate',**data)
        elif action=='combat_pause':
            if set(data)!={'paused'} or type(data['paused']) is not bool:raise ValueError('Invalid pause')
            self.buttons=dict(IDLE);self.pressed={k:False for k in self.pressed};self.last=time.monotonic();self.credit=0.;self.record('pause',paused=data['paused'])
        else:raise ValueError('Unknown combat command')
