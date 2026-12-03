"""Bounded public sight from a verified village pose, separate from transactions.

No NPC needs, goals, inventory or remote live lookup leaves this projection.
The fixed map's collision paths are derived scenery, never engine travel rules.
"""
from functools import lru_cache
from heapq import heappop, heappush
from math import hypot

from carlos_sim.pixel_locomotion import can_stand, GEOMETRY
from carlos_sim.movement import player_travel_signal

SIGHT_RADIUS=220
STEP=8


def clear_segment(a,b):
    count=max(1,int(hypot(b[0]-a[0],b[1]-a[1])/2)+1)
    return all(can_stand(a[0]+(b[0]-a[0])*i/count,a[1]+(b[1]-a[1])*i/count) for i in range(count+1))


def cell(point):
    choices=[]
    for dy in range(-2,3):
        for dx in range(-2,3):
            c=(round(point[0]/STEP)+dx,round(point[1]/STEP)+dy)
            p=(c[0]*STEP,c[1]*STEP)
            if clear_segment(point,p):choices.append((hypot(point[0]-p[0],point[1]-p[1]),c))
    return min(choices)[1] if choices else None


@lru_cache(maxsize=64)
def collision_path(a,b):
    """Small immutable map-only cache; no state/revision or authorization cache."""
    if clear_segment(a,b):return (a,b)
    start,end=cell(a),cell(b)
    if start is None or end is None:return ()
    costs={start:0};parents={start:None};pending=[(0,start)]
    width,height=GEOMETRY['width']//STEP,GEOMETRY['height']//STEP
    while pending:
        _,current=heappop(pending)
        if current==end:break
        for dx,dy in ((-1,0),(1,0),(0,-1),(0,1)):
            nxt=(current[0]+dx,current[1]+dy)
            if not (0<=nxt[0]<width and 0<=nxt[1]<height) or not can_stand(nxt[0]*STEP,nxt[1]*STEP):continue
            value=costs[current]+1
            if value>=costs.get(nxt,float('inf')):continue
            costs[nxt]=value;parents[nxt]=current
            heappush(pending,(value+abs(nxt[0]-end[0])+abs(nxt[1]-end[1]),nxt))
    if end not in parents:return ()
    points=[];current=end
    while current is not None:
        points.append((current[0]*STEP,current[1]*STEP));current=parents[current]
    result=(a,*reversed(points),b)
    return tuple(p for i,p in enumerate(result) if i==0 or p!=result[i-1])


def path_position(a,b,fraction):
    points=collision_path(tuple(a),tuple(b))
    if not points:return None
    lengths=[hypot(y[0]-x[0],y[1]-x[1]) for x,y in zip(points,points[1:])]
    distance=sum(lengths)*max(0,min(1,fraction));remaining=distance
    for i,length in enumerate(lengths):
        if remaining<=length or i==len(lengths)-1:
            start,end=points[i],points[i+1];t=remaining/length if length else 0
            dx,dy=end[0]-start[0],end[1]-start[1]
            return {'x':start[0]+dx*t,'y':start[1]+dy*t,'walkDistance':distance,
                    'direction':('right' if dx>0 else 'left') if abs(dx)>abs(dy) else ('down' if dy>0 else 'up')}
        remaining-=length
    return {'x':a[0],'y':a[1],'walkDistance':0,'direction':'down'}


def observer_pose(state,player,sites,manual=False):
    profile=state.rpg_profiles.get(player,{})
    pose=profile.get('locomotion')
    if manual and pose:return {'x':pose['x'],'y':pose['y']}
    trip=player_travel_signal(state,player)
    anchors={s['id']:s for s in sites}
    if trip:
        _,schedule,journey=trip
        a,b=anchors.get(journey['origin']),anchors.get(journey['destination'])
        if a and b:
            point=path_position((a['x'],a['y']),(b['x'],b['y']),
                (state.time-journey['started_at'])/(schedule['due']-journey['started_at']))
            if point:return {'x':point['x'],'y':point['y']}
    site=anchors.get(state.entities[player]['location_id'])
    return {'x':site['x'],'y':site['y']} if site else None


def public_sight(state,player,sites,names,position,*,manual=False):
    observer=observer_pose(state,player,sites,manual)
    if observer is None:return None
    ongoing={trip['npc_id']:trip for trip in state.travels.values() if trip['status']=='traveling'}
    activities={action['npc_id']:action['action'] for action in state.actions.values() if action['status']=='running'}
    activities.update({job['npc_id']:'producing' for job in state.production_jobs.values() if job['status']=='running'})
    actors=[]
    mapped={s['id'] for s in sites}
    for who in state.npcs:
        site=state.entities[who]['location_id']
        if site not in mapped:continue
        trip=ongoing.get(who)
        motion=None
        if trip:
            if trip['origin'] not in mapped or trip['destination'] not in mapped:continue
            a,b=position(who,trip['origin']),position(who,trip['destination'])
            point=path_position(a,b,(state.time-trip['start'])/(trip['due']-trip['start']))
            if point is None:continue
            motion={'actor_id':who,'origin':trip['origin'],'destination':trip['destination'],
                'start':trip['start'],'due':trip['due'],'from_x':a[0],'from_y':a[1],'to_x':b[0],'to_y':b[1]}
            points=collision_path(tuple(a),tuple(b));lengths=[0]
            for start,end in zip(points,points[1:]):lengths.append(lengths[-1]+hypot(end[0]-start[0],end[1]-start[1]))
            motion['path']={'points':[{'x':x,'y':y} for x,y in points],'lengths':lengths,'total':lengths[-1]}
        else:
            x,y=position(who,site);point={'x':x,'y':y,'direction':'down','walkDistance':0}
        if hypot(point['x']-observer['x'],point['y']-observer['y'])>SIGHT_RADIUS:continue
        actors.append({'id':who,'name':names.get(who,state.entities[who]['name']),
            **point,'activity_code':None if trip else activities.get(who),'motion':motion})
    return {'format':'carlos-village-sight-v1','time_seconds':state.time,
        'observer':observer,'radius':SIGHT_RADIUS,'actors':actors}
