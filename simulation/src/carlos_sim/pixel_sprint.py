"""Bounded sprint accounting shared by village and encounter movement.

The fractional ST debt belongs to the existing combat profile so changing
areas/classes never discards the fraction of a genuinely traversed sprint.
"""
from math import hypot
from .village_geometry import GEOMETRY

MULTIPLIER=GEOMETRY['sprint_multiplier']
COST_PER_SECOND=GEOMETRY['sprint_cost_per_second']


def regenerate_stamina(profile,clock,milliseconds,rate,*,eligible):
    """Use the existing integer regen rate, first settling fractional sprint."""
    units=clock['regen_st']+(milliseconds*rate if eligible else 0)
    combat=profile['combat']
    if eligible and combat.get('sprint_debt',0):
        recovered=min(units,combat['sprint_debt'])
        combat['sprint_debt']-=recovered;units-=recovered
    amount,clock['regen_st']=divmod(units,1000)
    pair=profile['vitals']['st']
    pair['current']=min(pair['max'],pair['current']+amount)


def move_with_sprint(profile, clock, position, dx, dy, milliseconds, speed, move,
                     *, requested=False, permitted=True):
    """Move with a bounded ST budget; charge actual sprint displacement only."""
    combat=profile['combat']
    if not requested and 'sprint_debt' not in combat:
        move(position,dx,dy,speed*milliseconds/1000)
        return False
    combat.setdefault('sprint_debt',0)
    combat.setdefault('sprinting',False)
    pair=profile['vitals']['st']
    available=max(0,pair['current']*1000-combat['sprint_debt'])
    sprint_ms=min(milliseconds,available/COST_PER_SECOND) if requested and permitted else 0
    actual=0.0
    if sprint_ms and hypot(dx,dy):
        before=(position['x'],position['y'])
        move(position,dx,dy,speed*MULTIPLIER*sprint_ms/1000)
        actual=hypot(position['x']-before[0],position['y']-before[1])
        # Rounding a pose cannot create extra charge beyond this pulse budget.
        units=min(round(sprint_ms*COST_PER_SECOND),
                  max(0,round(actual/(speed*MULTIPLIER)*COST_PER_SECOND*1000)))
        debt=combat['sprint_debt']+units
        cost=debt//1000
        pair['current']-=cost
        combat['sprint_debt']=debt%1000
        if units:clock['spent_at']=clock['clock']
    if milliseconds>sprint_ms:
        move(position,dx,dy,speed*(milliseconds-sprint_ms)/1000)
    return actual>0
