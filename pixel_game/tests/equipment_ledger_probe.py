"""Genuine deterministic battles against all four existing monsters.

Only normal movement/attack/special inputs are recorded. No HP, XP,
coordinates or inventory mutations and no new monsters or equipment sources.
"""
import json
from math import hypot
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim.pixel_combat import IDLE,ruins_monsters


def main():
    out=Path(__file__).resolve().parents[1]/'artifacts';out.mkdir(exist_ok=True)
    with_session=EngineReadSession(economic_play=True)
    try:
        s=with_session;serial=0
        def command(action,**data):
            nonlocal serial
            serial+=1;return s.control({'action':action,'command_id':f'loot-proof-{serial}',**data})
        def profile():return s.store.load(WORLD).rpg_profiles[PLAYER]
        def pulse(**buttons):s.combat.record('explore_step',milliseconds=100,input={**IDLE,**buttons})
        def walk_x(target):
            for _ in range(220):
                p=profile()['combat']['player'];delta=target-p['x']
                if abs(delta)<7:return
                pulse(mx=1 if delta>0 else -1)
            raise AssertionError('Actual movement could not reach '+str(target))
        def center():
            for _ in range(150):
                delta=320-profile()['combat']['player']['y']
                if abs(delta)<7:return
                pulse(my=1 if delta>0 else -1)
            raise AssertionError('Actual movement could not reach the central path')
        def recover():
            center();walk_x(100)
            for _ in range(80):pulse()
        def fight(ident,floor):
            for _ in range(300):
                c=profile()['combat'];e=next(e for e in c['enemies'] if e['id']==ident)
                if not e['hp']:
                    print('defeated',ident,dict(profile()['vitals']['hp']),flush=True);return
                assert c['status']=='active',(ident,'player died',dict(e),dict(c['player']),dict(profile()['vitals']))
                p=c['player'];close=hypot(e['x']-p['x'],e['y']-p['y'])<150
                # Walk out of the telegraphed target, using normal movement.
                evade=-1 if e['mode']=='windup' and p['y']>190 else (1 if p['y']<310 and e['mode']!='windup' else 0)
                pulse(mx=-1 if close and p['x']>floor else 0,attack=True,special=True,
                      my=evade,
                      target_x=e['x'],target_y=e['y'])
            raise AssertionError('Actual battle could not defeat '+ident)
        command('combat_class',class_id='ranger');command('equipment_setup')
        money=dict(s.store.load(WORLD).resources[PLAYER])
        command('walk',site_id='farm');s.advance(100);command('combat_enter');s.advance(20)
        s.combat.pump(s.combat.last+1)
        walk_x(260);fight('slime',250)
        walk_x(520);fight('wolf',480)
        recover()
        command('equipment_equip',item='ring-mail')
        walk_x(880);s.combat.record('ruins')
        walk_x(260);fight('stalker',250)
        recover()
        walk_x(520);fight('warden',500)
        p=profile();bag=dict(p['inventory']);sources=dict(p['armory']['sources'])
        assert len(bag)==15 and set(p['equipment'])=={'weapon','armor'}
        assert p['level']==3 and p['xp_current']==100 and p['development']['points']==6
        assert p['development']['combat']['ranger']=={'level':4,'xp':110}
        assert {sources[k] for k in ('iron-sword','fang','watch-spear','dawn-blade')}=={
            'loot:slime','loot:wolf','loot:stalker','loot:warden'}
        assert bag['fang']==bag['warden_seal']==1
        assert [e['id'] for e in ruins_monsters(p)]==['stalker']
        center();walk_x(100)
        for _ in range(20):pulse()
        command('equipment_equip',item='gate-plate')
        heavy=s.combat.view()['gear']['effective']
        command('equipment_equip',item='scout-vest')
        light=s.combat.view()['gear']['effective']
        assert heavy['defense']>light['defense'] and heavy['speed']<light['speed'] and heavy['dodge_ms']<light['dodge_ms']
        final=s.store.load(WORLD)
        assert dict(final.resources[PLAYER])==money
        assert dict(profile()['inventory'])==bag and dict(profile()['armory']['sources'])==sources
        condition=dict(profile()['durability']['items'])
        assert set(condition)==set(bag)-{'warden_seal'}
        assert 0<condition['practice-bow']<1000
        assert condition['fang']==condition['dawn-blade']==1000
        assert s.store.verify(WORLD).to_dict()==final.to_dict()
        summary={'schema':final.schema_version,'rules':final.rules_version,'monsters_defeated':['slime','wolf','stalker','warden'],
                 'owned_items':bag,'sources':sources,'level':p['level'],'xp_current':p['xp_current'],
                 'mastery':dict(p['development']['combat']['ranger']),'legacy_loot_kept':True,
                 'boss_does_not_respawn':True,'all_three_armor_types_obtained':True,
                 'money_unchanged':money,'replay_matches':True,'revision':final.revision,
                 'condition':condition,'all_loot_condition_registered':True}
        (out/'08b-ledger.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
        print(json.dumps(summary))
    finally:with_session.close()


if __name__=='__main__':main()
