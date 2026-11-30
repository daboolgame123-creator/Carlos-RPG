"""Approved real expenses, finite repayment and eight independent NPCs."""
import sys
from pathlib import Path

import pytest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'scenarios'/'test_village'))
from play_recurring_crops import WORLD, FIELD, BAKERY, FARMER, BAKER, PLAYER, create_session, engine
from carlos_sim import DomainEvent, SQLiteEventStore, TimeEngine
from carlos_sim.workshop_expenses import delivered_quantity, covered_quantity, outstanding
from carlos_sim.store import InvalidEvent


def advance(db,g,target,step=300):
    s=db.load(WORLD)
    while s.time<target:
        g.wait(min(step,target-s.time),command_id=f'expenses-{s.time}-{target}',expected_revision=s.revision)
        s=db.load(WORLD);db.snapshot(WORLD)
    return s


def completed(s):
    return [j for j in s.production_jobs.values() if j['recipe_id']=='suhail-bread' and j['status']=='completed']


def test_eight_npc_purchase_expenses_recover_actual_working_capital(tmp_path):
    reports=[]
    for enabled in (False,True):
        with SQLiteEventStore(tmp_path/f'paired-{enabled}.sqlite') as db:
            c=TimeEngine(db);g=create_session(db,c,baker_cash=2,expenses=enabled)
            opening=db.load(WORLD)
            try:
                s=advance(db,g,2400)
                claims=[t for t in s.market_trades.values() if 'workshop_expense' in t]
                summary={'enabled':enabled,'bread_jobs':len(completed(s)),
                         'baker_cash':s.resources[BAKER]['coin_copper'],
                         'site_cash':s.resources[BAKERY]['coin_copper'],
                         'claims':len(claims),'paid':sum(covered_quantity(t)*t['unit_price'] for t in claims)}
                print('WORKSHOP_EXPENSES',summary,flush=True)
                assert len(s.npcs)==8
                assert sum(r.get('coin_copper',0) for r in s.resources.values())==25
                assert s.resources[PLAYER]==opening.resources[PLAYER]
                assert s.entities[PLAYER]==opening.entities[PLAYER]
                assert all(j['work_wage']['amount']==1 for j in completed(s))
                assert db.verify(WORLD).to_dict()==s.to_dict()
                reports.append(summary)
            finally:c.close_session(WORLD)
    assert reports[0]['bread_jobs']==1
    assert reports[1]['bread_jobs']>=3
    assert reports[1]['paid']==6


W='expense-proof'
EMPLOYEE='noura'
OTHER='widad'
WORK='workshop'
SOURCE='timber_stall'


def ev(kind,data,actor=None,at=0):
    return DomainEvent(kind,actor,'finite real purchase/delivery expense proof',at,data)


def proof(db, *, company_cash=6, price=2, quantity=2, compound=False,
          limit=2, workers=None, player_only=False, signed=True, employee_cash=10, own_output=0, buy=True, grain=False, second_recipe=False):
    db.create_world(W)
    e=[]
    for place in ('home',SOURCE,WORK):e.append(ev('LocationCreated',{'id':place,'name':place}))
    e.append(ev('RouteCreated',{'id':'supplier-road','a':SOURCE,'b':WORK,'seconds':10}))
    role='blacksmith' if compound else 'baker' if grain else 'carpenter'
    for who,r,place in ((EMPLOYEE,role,SOURCE),(OTHER,role,WORK),('yasser','merchant',SOURCE)):
        e.extend([ev('EntityCreated',{'id':who,'name':who,'controller':'npc','location_id':place}),
                  ev('NPCConfigured',{'npc_id':who,'role':r,'needs':{'hunger':0,'fatigue':0,'safety':0},
                                      'goals':{'earn':0,'explore':0,'survive':30}})])
    e.append(ev('EntityCreated',{'id':'carlos','name':'Carlos','controller':'player','location_id':'home'}))
    for who in (EMPLOYEE,OTHER):
        e.append(ev('NPCRoutineConfigured',{'npc_id':who,'home_id':'home','workplace_id':WORK,'work_start':0,'work_end':20000}))
    items=('iron_ore','charcoal') if compound else ('grain',) if grain else ('wood',)
    output,tool=('iron_fitting','forge') if compound else ('food','oven') if grain else ('plank','saw')
    stock={WORK:{**dict.fromkeys(items,0),output:0,tool:1,'coin_copper':company_cash},
           SOURCE:{**dict.fromkeys(items,quantity),'coin_copper':0},
           EMPLOYEE:{**dict.fromkeys(items,0),output:own_output,'coin_copper':employee_cash},OTHER:{**dict.fromkeys(items,0),output:0,'coin_copper':2}}
    for owner,resources in stock.items():
        for item,amount in resources.items():e.append(ev('ResourceChanged',{'owner_id':owner,'resource':item,'previous':None,'current':amount,'source':'initialization'}))
    e.append(ev('MarketStallConfigured',{'site_id':SOURCE,'keeper_id':'yasser'}))
    e.append(ev('MarketStallConfigured',{'site_id':WORK,'keeper_id':OTHER}))
    inputs={'inputs':[{'resource':i,'amount':1} for i in items]} if compound else {'input_resource':items[0],'input_amount':1}
    e.append(ev('ProductionRecipeConfigured',{'id':'job','site_id':WORK,'role':role,
        **inputs,'output_resource':output,'output_amount':1,'tool_resource':tool,'duration_seconds':60,
        'wage_coin':1,**({'player_worker_id':'carlos'} if player_only else {})}))
    if second_recipe:
        e.append(ev('ProductionRecipeConfigured',{**e[-1].data,'id':'job-two'}))
    if signed:
        for rid in (('job','job-two') if second_recipe else ('job',)):
            e.append(ev('WorkshopExpenseAgreementConfigured',{'recipe_id':rid,
                'worker_ids':[EMPLOYEE] if workers is None else workers,'unit_price_limits':dict.fromkeys(items,limit)}))
    db.append(W,'bootstrap',0,e,bootstrap=True)
    c=TimeEngine(db);c.open_session(W)
    for item in items:
        s=db.load(W)
        db.append(W,'purchase-'+item,s.revision,[
            ev('MarketOfferPosted',{'id':'offer-'+item,'seller_id':'yasser','stock_owner_id':SOURCE,
                'site_id':SOURCE,'resource':item,'quantity':quantity,'payment_resource':'coin_copper','unit_price':price},'yasser'),
            ev('MarketTradeExecuted',{'id':'bought-'+item,'offer_id':'offer-'+item,'buyer_id':EMPLOYEE,
                'quantity':quantity,'expected_unit_price':price},EMPLOYEE)] if buy else [
            ev('MarketOfferPosted',{'id':'offer-'+item,'seller_id':'yasser','stock_owner_id':SOURCE,
                'site_id':SOURCE,'resource':item,'quantity':quantity,'payment_resource':'coin_copper','unit_price':price},'yasser')],market_authorized=True)
    return c,items


def arrive(db,c):
    from carlos_sim import NPCMovementService
    s=db.load(W)
    NPCMovementService(db,c).start(W,EMPLOYEE,'supplier-road','real-input-trip',expected_revision=s.revision)
    c.advance(W,seconds=10,command_id='actual-arrival',expected_revision=db.load(W).revision)


def expense_event(db,kind,data,actor=None,*,prod=True,market=True,command=None):
    s=db.load(W)
    return db.append(W,command or f'{kind}-{s.revision}',s.revision,[ev(kind,data,actor,at=s.time)],production_authorized=prod,market_authorized=market)


def deliver(db,item='wood',amount=1,**kwargs):
    return expense_event(db,'WorkshopExpenseDelivered',{'recipe_id':'job','trade_id':'bought-'+item,'quantity':amount},EMPLOYEE,**kwargs)


def test_partial_deliveries_repay_only_actual_cost_and_never_duplicate(tmp_path):
    with SQLiteEventStore(tmp_path/'partial.sqlite') as db:
        c,_=proof(db);arrive(db,c)
        for n in (1,2):
            s=deliver(db,command=f'delivery-{n}')
            assert s.resources[WORK]['wood']==n
            assert outstanding(s.market_trades['bought-wood'])==2
            s=expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2},command=f'pay-{n}')
            assert covered_quantity(s.market_trades['bought-wood'])==n
            assert s.resources[EMPLOYEE]['coin_copper']==6+2*n
        assert sum(r.get('coin_copper',0) for r in s.resources.values())==18
        before=s.to_dict()
        for kind,payload,actor in (
            ('WorkshopExpenseDelivered',{'recipe_id':'job','trade_id':'bought-wood','quantity':1},EMPLOYEE),
            ('WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2},None)):
            with pytest.raises(InvalidEvent):expense_event(db,kind,payload,actor,command='duplicate-'+kind)
            assert db.verify(W).to_dict()==before
        c.close_session(W)


@pytest.mark.parametrize('variant',['remote','foreign-worker','overprice','too-many','unauthorized-production','unauthorized-market','extra-fields'])
def test_unapproved_deliveries_are_atomic_and_do_not_create_claims(tmp_path,variant):
    with SQLiteEventStore(tmp_path/'rejected.sqlite') as db:
        c,_=proof(db,price=3 if variant=='overprice' else 2)
        if variant!='remote':arrive(db,c)
        before=db.load(W).to_dict()
        payload={'recipe_id':'job','trade_id':'bought-wood','quantity':3 if variant=='too-many' else 1}
        if variant=='extra-fields':payload['amount']=100
        with pytest.raises(InvalidEvent):
            expense_event(db,'WorkshopExpenseDelivered',payload,
                OTHER if variant=='foreign-worker' else EMPLOYEE,
                prod=variant!='unauthorized-production',market=variant!='unauthorized-market')
        assert db.verify(W).to_dict()==before;c.close_session(W)


@pytest.mark.parametrize('variant',['before-delivery','unfunded','wrong-amount','impersonated','closed-session','wrong-receipt'])
def test_payments_require_a_real_local_funded_unpaid_cost(tmp_path,variant):
    with SQLiteEventStore(tmp_path/'payment.sqlite') as db:
        c,_=proof(db,company_cash=1 if variant=='unfunded' else 6);arrive(db,c)
        if variant!='before-delivery':deliver(db)
        if variant=='closed-session':c.close_session(W)
        before=db.load(W).to_dict()
        with pytest.raises(InvalidEvent):
            expense_event(db,'WorkshopExpensePaid',{'trade_id':'missing' if variant=='wrong-receipt' else 'bought-wood',
                'amount':3 if variant=='wrong-amount' else 2},EMPLOYEE if variant=='impersonated' else None,command='rejected-pay')
        assert db.verify(W).to_dict()==before;c.close_session(W)


def test_pending_delivery_survives_reopen_without_minting_credit(tmp_path):
    path=tmp_path/'pending.sqlite'
    with SQLiteEventStore(path) as db:
        c,_=proof(db,company_cash=1);arrive(db,c);s=deliver(db)
        db.snapshot(W);saved=s.to_dict()
        assert outstanding(s.market_trades['bought-wood'])==2
        assert s.resources[EMPLOYEE]['coin_copper']==6
        c.close_session(W)
    with SQLiteEventStore(path) as db:
        assert db.verify(W).to_dict()==saved
        c=TimeEngine(db);c.open_session(W)
        with pytest.raises(InvalidEvent):expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2})
        assert db.verify(W).to_dict()==saved;c.close_session(W)


def test_running_or_unpaid_real_wages_are_reserved_before_expenses(tmp_path):
    from carlos_sim import NPCProductionService
    from carlos_sim.workshop_expenses import available_cash
    with SQLiteEventStore(tmp_path/'wage-reserve.sqlite') as db:
        c,_=proof(db,company_cash=2);arrive(db,c);s=deliver(db)
        NPCProductionService(db,c).start(W,OTHER,'job','actual-widad-job',expected_revision=s.revision)
        s=db.load(W)
        assert available_cash(s.to_dict(),WORK)==1
        with pytest.raises(InvalidEvent):expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2})
        c.advance(W,seconds=60,command_id='finish-widad',expected_revision=db.load(W).revision)
        assert available_cash(db.load(W).to_dict(),WORK)==1
        assert db.verify(W).production_jobs['actual-widad-job']['status']=='completed'
        c.close_session(W)


def test_compound_inputs_have_distinct_approved_receipts(tmp_path):
    with SQLiteEventStore(tmp_path/'compound.sqlite') as db:
        c,items=proof(db,compound=True,quantity=1,price=1);arrive(db,c)
        for item in items:
            deliver(db,item,command='deliver-'+item)
            expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-'+item,'amount':1},command='pay-'+item)
        s=db.verify(W)
        assert s.resources[WORK]['iron_ore']==s.resources[WORK]['charcoal']==1
        assert s.resources[EMPLOYEE]['coin_copper']==10
        c.close_session(W)


@pytest.mark.parametrize('options',[{'limit':True},{'workers':['missing']},{'workers':['noura','noura']},{'player_only':True}])
def test_invalid_signatures_cannot_bootstrap_expense_authority(tmp_path,options):
    with SQLiteEventStore(tmp_path/'signature.sqlite') as db:
        with pytest.raises(InvalidEvent):proof(db,**options)
        assert db.load(W).revision==0


def test_reimbursement_cannot_teleport_to_a_supplier_or_a_traveling_worker(tmp_path):
    from carlos_sim import NPCMovementService
    with SQLiteEventStore(tmp_path/'local-pay.sqlite') as db:
        c,_=proof(db);arrive(db,c);deliver(db)
        movement=NPCMovementService(db,c)
        movement.start(W,EMPLOYEE,'supplier-road','outbound',expected_revision=db.load(W).revision)
        for at in (10,20):
            if at==20:c.advance(W,seconds=10,command_id='at-seller',expected_revision=db.load(W).revision)
            before=db.load(W).to_dict()
            with pytest.raises(InvalidEvent):expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2})
            assert db.verify(W).to_dict()==before
        movement.start(W,EMPLOYEE,'supplier-road','return-expenses',expected_revision=db.load(W).revision)
        c.advance(W,seconds=10,command_id='returned',expected_revision=db.load(W).revision)
        s=expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2})
        assert s.resources[EMPLOYEE]['coin_copper']==8
        assert outstanding(s.market_trades['bought-wood'])==0;c.close_session(W)


def test_real_other_income_cannot_overflow_a_reimbursement_wallet(tmp_path):
    from carlos_sim.market import MAX_AMOUNT
    with SQLiteEventStore(tmp_path/'overflow.sqlite') as db:
        c,_=proof(db,employee_cash=MAX_AMOUNT,own_output=1,quantity=1,price=1);arrive(db,c);deliver(db)
        s=db.load(W)
        db.append(W,'personal-output-sale',s.revision,[
            ev('MarketOfferPosted',{'id':'own-plank','seller_id':EMPLOYEE,'stock_owner_id':EMPLOYEE,
                'site_id':WORK,'resource':'plank','quantity':1,'payment_resource':'coin_copper','unit_price':1},EMPLOYEE,s.time),
            ev('MarketTradeExecuted',{'id':'actual-other-income','offer_id':'own-plank','buyer_id':OTHER,
                'quantity':1,'expected_unit_price':1},OTHER,s.time)],market_authorized=True)
        before=db.load(W).to_dict()
        assert before['resources'][EMPLOYEE]['coin_copper']==MAX_AMOUNT
        with pytest.raises(InvalidEvent):expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':1})
        assert db.verify(W).to_dict()==before;c.close_session(W)


def test_same_command_retry_pays_once_and_new_duplicate_is_denied(tmp_path):
    with SQLiteEventStore(tmp_path/'idempotent.sqlite') as db:
        c,_=proof(db);arrive(db,c);s=deliver(db)
        payment=ev('WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2},at=s.time)
        first=db.append(W,'exact-retry',s.revision,[payment],production_authorized=True,market_authorized=True)
        count=db.db.execute('SELECT count(*) FROM events').fetchone()
        retried=db.append(W,'exact-retry',s.revision,[payment],production_authorized=True,market_authorized=True)
        assert retried.to_dict()==first.to_dict()
        assert db.db.execute('SELECT count(*) FROM events').fetchone()==count
        with pytest.raises(InvalidEvent):expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2},command='new-duplicate')
        assert db.verify(W).to_dict()==first.to_dict();c.close_session(W)


@pytest.mark.parametrize('mutation',['null','duplicate-pay','over-delivery','fake-balance','bad-resource'])
def test_forged_persisted_expense_attachments_fail_validation(tmp_path,mutation):
    from carlos_sim import WorldState
    with SQLiteEventStore(tmp_path/'malformed.sqlite') as db:
        c,_=proof(db);arrive(db,c);deliver(db)
        s=expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2})
        d=s.to_dict();claim=d['market_trades']['bought-wood']['workshop_expense']
        if mutation=='null':d['market_trades']['bought-wood']['workshop_expense']=None
        elif mutation=='duplicate-pay':claim['payments'].append(dict(claim['payments'][0]))
        elif mutation=='over-delivery':claim['deliveries']*=3
        elif mutation=='bad-resource':d['market_trades']['bought-wood']['resource']=[]
        else:claim['payments'][0]['worker_after']+=1
        with pytest.raises(ValueError):WorldState.from_dict(d)
        assert db.verify(W).to_dict()==s.to_dict();c.close_session(W)


@pytest.mark.parametrize('kind',['material','compound','grain'])
def test_autonomous_purchases_obey_signed_price_limits_not_personal_affordability(tmp_path,kind):
    from carlos_sim.multi_professional_trade import choose_local_material_purchase
    from carlos_sim.compound_professional_trade import choose_compound_purchase
    from carlos_sim.professional_trade import choose_local_grain_purchase
    choose={'material':choose_local_material_purchase,'compound':choose_compound_purchase,'grain':choose_local_grain_purchase}[kind]
    for signed in (False,True):
        with SQLiteEventStore(tmp_path/f'{kind}-{signed}.sqlite') as db:
            c,_=proof(db,buy=False,price=3,signed=signed,compound=kind=='compound',grain=kind=='grain')
            choice=choose(db.load(W),EMPLOYEE)
            assert (choice is None) is signed
            c.close_session(W)


def test_two_receipts_cannot_spend_the_same_company_coins(tmp_path):
    from carlos_sim.workshop_expenses import choose_payment
    with SQLiteEventStore(tmp_path/'budget.sqlite') as db:
        c,items=proof(db,compound=True,quantity=1,price=2,company_cash=3);arrive(db,c)
        for item in items:deliver(db,item,command='deliver-'+item)
        proposal=choose_payment(db.load(W));assert proposal['amount']==2
        expense_event(db,'WorkshopExpensePaid',proposal,command='one-funded-receipt')
        s=db.load(W)
        assert s.resources[WORK]['coin_copper']==1
        assert choose_payment(s) is None
        assert sum(outstanding(t) for t in s.market_trades.values())==2
        assert db.verify(W).to_dict()==s.to_dict();c.close_session(W)


def test_purchase_receipt_cannot_be_charged_to_a_second_approved_recipe(tmp_path):
    with SQLiteEventStore(tmp_path/'second-contract.sqlite') as db:
        c,_=proof(db,second_recipe=True);arrive(db,c);deliver(db)
        before=db.load(W).to_dict()
        with pytest.raises(InvalidEvent):
            expense_event(db,'WorkshopExpenseDelivered',{'recipe_id':'job-two','trade_id':'bought-wood','quantity':1},EMPLOYEE,command='second-contract')
        assert db.verify(W).to_dict()==before;c.close_session(W)


def test_expense_can_be_paid_after_reopen_only_when_actual_sale_funds_it(tmp_path):
    path=tmp_path/'sale-funding.sqlite'
    with SQLiteEventStore(path) as db:
        c,_=proof(db,company_cash=1);arrive(db,c);s=deliver(db);db.snapshot(W)
        before=s.to_dict();c.close_session(W)
    with SQLiteEventStore(path) as db:
        assert db.verify(W).to_dict()==before
        c=TimeEngine(db);c.open_session(W);s=db.load(W)
        # The company owns the delivered wood and can actually sell it locally.
        db.append(W,'actual-company-sale',s.revision,[
            ev('MarketOfferPosted',{'id':'company-wood','seller_id':OTHER,'stock_owner_id':WORK,
                'site_id':WORK,'resource':'wood','quantity':1,'payment_resource':'coin_copper','unit_price':1},OTHER,s.time),
            ev('MarketTradeExecuted',{'id':'real-company-income','offer_id':'company-wood','buyer_id':EMPLOYEE,
                'quantity':1,'expected_unit_price':1},EMPLOYEE,s.time)],market_authorized=True)
        s=expense_event(db,'WorkshopExpensePaid',{'trade_id':'bought-wood','amount':2},command='funded-after-sale')
        assert s.resources[WORK]['coin_copper']==0
        assert s.resources[EMPLOYEE]['coin_copper']==7
        assert outstanding(s.market_trades['bought-wood'])==0
        assert db.verify(W).to_dict()==s.to_dict();c.close_session(W)


def test_chunked_wait_and_reopen_preserve_the_same_expense_world(tmp_path):
    from carlos_sim import PlayerGateway
    states=[]
    for n,step in enumerate((100,300)):
        path=tmp_path/f'chunk-{n}.sqlite'
        with SQLiteEventStore(path) as db:
            c=TimeEngine(db);g=create_session(db,c,baker_cash=2,expenses=True)
            s=advance(db,g,1200,step);db.snapshot(WORLD);saved=s.to_dict();c.close_session(WORLD)
        with SQLiteEventStore(path) as db:
            assert db.verify(WORLD).to_dict()==saved
            c=TimeEngine(db);c.open_session(WORLD)
            g=PlayerGateway(db,c,world_id=WORLD,player_id=PLAYER,engine=engine(db,c))
            s=advance(db,g,2400,step)
            assert db.verify(WORLD).to_dict()==s.to_dict()
            assert db.db.execute('PRAGMA integrity_check').fetchone()==('ok',)
            states.append(s.to_dict());c.close_session(WORLD)
    for s in states:s.pop('revision')
    assert states[0]==states[1]


def test_expense_profile_flags_cannot_create_invalid_worlds(tmp_path):
    from play_village_local import create_session as create_ae
    for n,kwargs in enumerate(({'workshop_expenses':1},{'workshop_expenses':True})):
        with SQLiteEventStore(tmp_path/f'flag-{n}.sqlite') as db:
            with pytest.raises(ValueError):create_ae(db,TimeEngine(db),**kwargs)
            assert db.db.execute('SELECT count(*) FROM worlds').fetchone()==(0,)
    with SQLiteEventStore(tmp_path/'ain-flag.sqlite') as db:
        with pytest.raises(ValueError):create_session(db,TimeEngine(db),expenses=1)
        assert db.db.execute('SELECT count(*) FROM worlds').fetchone()==(0,)
