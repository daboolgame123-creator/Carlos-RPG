"""Bounded existing26-NPC integration, outside daily testpaths; no survival gate."""
import json
import os
from pathlib import Path
from carlos_sim import SQLiteEventStore, TimeEngine
from carlos_sim.domain import canonical_hash
from play_village_local import create_session
from play_physical_supply import WORLD, PLAYER


def test_ae_farmer_physically_rewaters_existing_field(tmp_path):
    path=tmp_path/'ae-cycle.sqlite'
    with SQLiteEventStore(path) as db:
        c=TimeEngine(db)
        g=create_session(db,c,player_needs_enabled=True,career_bread_autonomy=True,recurring_crop_cycle=True)
        s=db.load(WORLD);opening=s.to_dict()
        initial_water=sum(r.get('water',0) for r in s.resources.values())
        try:
            while s.time<14400:
                g.wait(min(600,14400-s.time),command_id=f'cycle-{s.time}',expected_revision=s.revision)
                s=db.load(WORLD);db.snapshot(WORLD)
                assert sum(r.get('coin_copper',0) for r in s.resources.values())==60
                drawn=sum(p.get('water_access',{}).get('drawn',0) for p in s.farm_plots.values())
                used=sum(p['started'] for p in s.farm_plots.values())
                assert initial_water+drawn==used+sum(r.get('water',0) for r in s.resources.values())
            access=s.farm_plots['ridge_field']['water_access']
            report={'water':dict(access),'matured':s.farm_plots['ridge_field']['matured'],
                    'jobs':{recipe:sum(j['recipe_id']==recipe and j['status']=='completed' for j in s.production_jobs.values())
                        for recipe in ('safiya-plant-grain','safiya-harvest-grain','fahad-ridge-bread')},
                    'field':dict(s.resources['ridge_field']), 'bakery':dict(s.resources['ridge_bakery']),
                    'npc_count':len(s.npcs),'time':s.time,'state_hash':canonical_hash(s.to_dict()),
                    'state':s.to_dict()}
            print('AE_RECURRING '+json.dumps({k:v for k,v in report.items() if k!='state'},sort_keys=True),flush=True)
            assert access['drawn']>=1 and access['delivered']>=1
            assert report['jobs']['safiya-harvest-grain']>=2
            assert s.resources[PLAYER]==opening['resources'][PLAYER]
            assert s.entities[PLAYER]==opening['entities'][PLAYER]
            assert db.verify(WORLD).to_dict()==s.to_dict()
            assert db.db.execute('PRAGMA integrity_check').fetchone()==('ok',)
            final=s.to_dict()
            if folder:=os.environ.get('CARLOS_RECURRING_ARTIFACT_DIR'):
                destination=Path(folder);destination.mkdir(parents=True,exist_ok=True)
                (destination/'ae.json').write_text(json.dumps(report,sort_keys=True,ensure_ascii=False),encoding='utf-8')
        finally:c.close_session(WORLD)
    with SQLiteEventStore(path) as db:assert db.verify(WORLD).to_dict()==final
