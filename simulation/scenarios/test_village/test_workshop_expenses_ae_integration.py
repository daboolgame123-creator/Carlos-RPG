"""Bounded4h paired integration of real employer expenses; outside daily tests."""
import json
import os
from pathlib import Path

from carlos_sim import SQLiteEventStore,TimeEngine
from carlos_sim.domain import canonical_hash
from carlos_sim.workshop_expenses import outstanding,covered_quantity
from play_village_local import create_session
from play_physical_supply import WORLD,PLAYER


def test_ae_expenses_use_only_existing_company_cash_and_delivered_receipts(tmp_path):
    openings=[];reports={}
    for label,enabled in (('control',False),('expenses',True)):
        path=tmp_path/(label+'.sqlite')
        with SQLiteEventStore(path) as db:
            c=TimeEngine(db)
            g=create_session(db,c,player_needs_enabled=True,career_bread_autonomy=True,
                             recurring_crop_cycle=True,workshop_expenses=enabled)
            s=db.load(WORLD);opening=s.to_dict();openings.append(opening['resources'])
            try:
                while s.time<14400:
                    g.wait(min(600,14400-s.time),command_id=f'expense-ae-{s.time}',expected_revision=s.revision)
                    s=db.load(WORLD);db.snapshot(WORLD)
                    assert sum(r.get('coin_copper',0) for r in s.resources.values())==60
                claims=[t for t in s.market_trades.values() if 'workshop_expense' in t]
                report={'arm':label,'time':s.time,'npcs':len(s.npcs),
                        'jobs':sum(j['status']=='completed' for j in s.production_jobs.values()),
                        'meals':sum(m['quantity'] for m in s.consumptions.values()),
                        'trades':len(s.market_trades),'claims':len(claims),
                        'paid':sum(covered_quantity(t)*t['unit_price'] for t in claims),
                        'unpaid':sum(outstanding(t) for t in claims),
                        'by_worker':{who:{'cash':s.resources[who]['coin_copper'],
                            'paid_expenses':sum(covered_quantity(t)*t['unit_price'] for t in claims if t['buyer_id']==who)}
                            for who in ('ridge_baker','ridge_farmer','tool_keeper','ridge_carpenter')},
                        'state_hash':canonical_hash(s.to_dict()),'state':s.to_dict(),
                        'ledger_hash':canonical_hash(tuple(db.db.execute(
                            'SELECT seq,command_id,payload,hash FROM events WHERE world_id=? ORDER BY seq',(WORLD,))))}
                print('AE_EXPENSES '+json.dumps({k:v for k,v in report.items() if k!='state'},sort_keys=True),flush=True)
                assert len(s.npcs)==26 and len(s.locations)==23
                if enabled:assert report['claims']>0 and report['paid']>0
                else:assert report['claims']==report['paid']==0
                assert s.resources[PLAYER]==opening['resources'][PLAYER]
                assert s.entities[PLAYER]==opening['entities'][PLAYER]
                assert db.verify(WORLD).to_dict()==s.to_dict()
                assert db.db.execute('PRAGMA integrity_check').fetchone()==('ok',)
                final=s.to_dict();reports[label]=report
            finally:c.close_session(WORLD)
        with SQLiteEventStore(path) as db:assert db.verify(WORLD).to_dict()==final
        if folder:=os.environ.get('CARLOS_EXPENSE_ARTIFACT_DIR'):
            destination=Path(folder);destination.mkdir(parents=True,exist_ok=True)
            (destination/(label+'.json')).write_text(json.dumps(report,sort_keys=True,ensure_ascii=False),encoding='utf-8')
    assert openings[0]==openings[1]
    # No required production/sales/survival advantage in this distributed world.
