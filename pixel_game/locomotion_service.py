"""Bounded real-time village intent controller; no client clocks or positions."""
import time
from carlos_sim.domain import _thaw
from carlos_sim.movement import player_travel_signal
from carlos_sim.pixel_locomotion import IDLE,SITES,validate_input


class VillageLocomotion:
    def __init__(self,session,world,player):
        self.s,self.world,self.player=session,world,player
        self.buttons=dict(IDLE);self.last=time.monotonic();self.input_at=self.last
        self.credit=0.;self.error=None;self.watching=False

    def input(self,value):
        buttons=validate_input(value)
        state=self.s.store.load(self.world);profile=state.rpg_profiles[self.player]
        c=profile.get('combat')
        if not c or c['status']!='village' or c['paused']:
            raise ValueError('Village movement is not active')
        if buttons['mx'] or buttons['my']:
            if 'locomotion' not in profile:
                state=self.s.combat._record_from(state,'village_setup')
                self.last=time.monotonic();self.credit=0.
            # A genuine movement input owns the local visual pose, including
            # during an already scheduled trip. It cannot change engine site,
            # arrival time, or interaction authority.
            self.s.navigation_mode='manual'
        self.watching='locomotion' in state.rpg_profiles[self.player]
        self.buttons=buttons;self.input_at=time.monotonic()
        return self.view(state)

    def suspend(self):
        self.buttons=dict(IDLE);self.credit=0.;self.last=time.monotonic();self.input_at=self.last

    def sync_site(self,site_id=None):
        if not self.watching:return
        state=self.s.store.load(self.world);profile=state.rpg_profiles[self.player]
        if 'locomotion' not in profile:return
        actual=state.entities[self.player]['location_id']
        if actual not in SITES and site_id is None:
            # Combat and wilderness locations have their own authoritative
            # pose. Stop village intent at the boundary; do not treat them as
            # missing village anchors or pause the shared world clock.
            self.suspend()
            return
        if site_id is None:site_id=actual
        if site_id!=actual or site_id not in SITES or player_travel_signal(state,self.player):
            raise ValueError('Confirmed village anchor required')
        if profile.get('combat',{}).get('status')!='village':return
        target=SITES[site_id];pose=profile['locomotion']
        if (pose['x'],pose['y'])!=(target['x'],target['y']) or pose['sprinting']:
            self.s.combat._record_from(state,'village_anchor',site_id=site_id)
        self.suspend()

    def pump(self,now=None):
        now=time.monotonic() if now is None else now
        elapsed=max(0.,now-self.last);self.last=now
        if self.error or not self.watching:return
        self.credit=min(.25,self.credit+min(.25,elapsed))
        if self.credit+1e-9<.1:return
        state=self.s.store.load(self.world);profile=state.rpg_profiles[self.player]
        c=profile.get('combat')
        if not c or c['status']!='village' or c['paused'] or 'locomotion' not in profile:
            self.credit=0.;return
        for _ in range(min(2,int((self.credit+1e-9)/.1))):
            buttons=self.buttons if now-self.input_at<.5 else dict(IDLE)
            pair=state.rpg_profiles[self.player]['vitals']['st']
            debt=state.rpg_profiles[self.player]['combat'].get('sprint_debt',0)
            if not (buttons['mx'] or buttons['my'] or pair['current']<pair['max'] or debt):
                self.credit=0.;break
            state=self.s.combat._record_from(state,'village_step',milliseconds=100,input=buttons)
            self.credit=max(0.,self.credit-.1)

    def view(self,state=None):
        state=state or self.s.store.load(self.world);profile=state.rpg_profiles[self.player]
        self.watching='locomotion' in profile
        return {'format':'carlos-village-frame-v1','revision':state.revision,
                'world_time':state.time,'location_id':state.entities[self.player]['location_id'],
                'traveling':player_travel_signal(state,self.player) is not None,
                'vitals':_thaw(profile['vitals']),'locomotion':_thaw(profile.get('locomotion')),
                'error':'توقفت الحركة بسبب خطأ في المحرك.' if self.error else None}
