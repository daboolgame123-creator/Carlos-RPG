"""Real work/wage/buy/eat/return loop; no client-side balances."""
from pathlib import Path
import json
import platform
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim.store import InvalidEvent

def main():
    s=EngineReadSession(economic_play=True)
    serial=0
    def act(action,**data):
        nonlocal serial
        serial+=1
        return s.control({'action':action,'command_id':f'econ-probe-{serial}',**data})
    def state():return s.store.load(WORLD)
    coins=lambda v:sum(r.get('coin_copper',0) for r in v.resources.values())
    try:
        initial=state();copper=coins(initial);cycles=[]
        for i in range(2):
            act('travel',route_id='bakery-market');s.advance(40)
            before=state().resources[PLAYER]['coin_copper']
            act('work',recipe_id='carlos-baker-contract')
            s.advance(89);assert state().resources[PLAYER]['coin_copper']==before
            s.advance(1);assert state().resources[PLAYER]['coin_copper']==before+2
            act('travel',route_id='bakery-market');s.advance(40)
            offers=s.snapshot()['economy']['offers'];assert offers, 'Real local stock is required'
            offer=next(o for o in offers if o['resource']=='food')
            act('buy',offer_id=offer['offer_id'],quantity=1,unit_price=offer['unit_price'])
            hunger=state().player_needs[PLAYER]['hunger']
            act('eat',resource='food')
            assert state().player_needs[PLAYER]['hunger']==max(0,hunger-35)
            assert coins(state())==copper
            cycles.append({'paid':2,'food_bought':1,'unit_price':offer['unit_price'],
                           'hunger_before':hunger,'hunger_after':state().player_needs[PLAYER]['hunger']})
        act('travel',route_id='bakery-market');s.advance(40)
        final=state()
        assert s.store.verify(WORLD).to_dict()==final.to_dict()
        assert final.resources['bakery']['coin_copper']==0
        try:act('work',recipe_id='carlos-baker-contract')
        except (ValueError,InvalidEvent):pass
        else:raise AssertionError('Unfunded third wage must not be promised')
        food_grain=sum(r.get('food',0)+r.get('grain',0) for r in final.resources.values())
        npc_eaten=sum(m['quantity'] for m in final.consumptions.values())
        player_eaten=2
        assert food_grain+npc_eaten+player_eaten==20
        summary={'python':platform.python_version(),'schema':final.schema_version,'rules':final.rules_version,
                 'cycles':cycles,'player_site':final.entities[PLAYER]['location_id'],
                 'copper_initial':copper,'copper_final':coins(final),
                 'player_cash':final.resources[PLAYER]['coin_copper'],'bakery_cash':final.resources['bakery']['coin_copper'],
                 'paid_jobs':len([j for j in final.production_jobs.values() if j['npc_id']==PLAYER and 'work_wage' in j]),
                 'food_grain_plus_eaten':food_grain+npc_eaten+player_eaten,'replay_equal':True}
        out=Path(__file__).resolve().parents[1]/'artifacts';out.mkdir(exist_ok=True)
        (out/f'economy-{platform.python_version()}.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
        print(json.dumps(summary,ensure_ascii=False),flush=True)
    finally:s.close()

if __name__=='__main__':main()
