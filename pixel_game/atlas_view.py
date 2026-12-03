"""Session atlas of confirmed player arrivals and locally disclosed roads.

No new locations, movement events, clocks, NPC facts or persistent save format.
Like the news board, this is a session-local projection of engine evidence.
"""
from carlos_sim.movement import player_travel_signal
from carlos_sim.pixel_combat import ARENA, ROAD
from walking import road_chain

LABELS={'market':'ساحة السوق','bakery':'المخبز','home':'المنزل',
        'farm':'المزرعة','well':'البئر',ARENA:'فسحة البرية'}
from world_content import PLACE_NAMES
LABELS.update(PLACE_NAMES)


class RoadAtlas:
    def __init__(self):
        self.visited=set()
        self.roads={}

    def observe(self, scene):
        if scene.status!='present':return
        here=scene.details['location_id']
        if here not in LABELS:return
        self.visited.add(here)
        for row in scene.details['exits']:
            if row['destination'] not in LABELS:continue
            self.roads[row['route_id']]={'id':row['route_id'],'a':here,
                'b':row['destination'],'seconds':row['seconds']}

    @property
    def known_places(self):
        return self.visited|{r[key] for r in self.roads.values() for key in ('a','b')}

    def path(self,state,origin,destination):
        if type(destination) is not str or destination not in self.known_places:
            raise ValueError('Unknown atlas destination')
        return road_chain(state,origin,destination,self.roads)

    def project(self,state,player,*,target=None,paused=True,speed=10):
        signal=player_travel_signal(state,player)
        journey=None
        here=state.entities[player]['location_id']
        origin=here
        remaining=0
        if signal:
            _,scheduled,trip=signal
            journey={'route_id':trip['route_id'],'origin':trip['origin'],
                     'destination':trip['destination'],'start':trip['started_at'],'due':scheduled['due']}
            origin=trip['destination'];remaining=max(0,scheduled['due']-state.time)
        combat=state.rpg_profiles.get(player,{}).get('combat')
        busy=bool(combat and combat['status']!='village')
        quotes=[]
        for place in sorted(self.known_places):
            try:path=self.path(state,origin,place)
            except ValueError:continue
            quotes.append({'destination':place,'route_ids':list(path),
                           'seconds':remaining+sum(state.routes[r]['seconds'] for r in path),
                           'entry':'combat_gate' if ROAD in path else 'road'})
        return {'format':'carlos-atlas-v1','revision':state.revision,'time_seconds':state.time,
                'location_id':here,'journey':journey,'target_id':target,
                'places':[{'id':p,'name':LABELS[p],'discovered':p in self.visited}
                          for p in sorted(self.known_places)],
                'roads':[dict(r) for r in self.roads.values()], 'quotes':quotes,
                'combat':busy,'zone':combat.get('zone') if combat else None,
                'simulation':{'paused':paused,'speed':speed}}
