"""Rules77 player-owned quotes reuse conserved market trades and NPC demand."""
import pytest
from carlos_sim import DomainEvent,SQLiteEventStore,TimeEngine,PlayerGateway,LivingWorldEngine,NPCMarketService
from carlos_sim.store import InvalidEvent,DuplicateCommand
from carlos_sim.economic_autonomy import choose_local_food_purchase

@pytest.fixture
def sale_world(tmp_path):
    with SQLiteEventStore(tmp_path/'sale.sqlite') as db:
        db.create_world('sale')
        def e(kind,data):return DomainEvent(kind,None,'declared five-NPC test genesis',0,data)
        events=[e('LocationCreated',{'id':'market','name':'السوق'}),
                e('LocationCreated',{'id':'well','name':'البئر'}),
                e('RouteCreated',{'id':'road','a':'market','b':'well','seconds':10}),
                e('EntityCreated',{'id':'carlos','name':'كارلوس','controller':'player','location_id':'market'})]
        for who,role,cash,food,hunger in [('salma','merchant',0,3,10),('adel','guard',4,0,80),('nora','farmer',2,1,20),('basim','baker',0,1,20),('huda','courier',3,1,20)]:
            events.extend([e('EntityCreated',{'id':who,'name':who,'controller':'npc','location_id':'market'}),
                           e('NPCConfigured',{'npc_id':who,'role':role,'needs':{'hunger':hunger,'fatigue':0,'safety':0},'goals':{'earn':0,'explore':0,'survive':30}})])
            for resource,value in [('food',food),('coin_copper',cash),('labor_units',0),('investigation_attempts',0)]:
                events.append(e('ResourceChanged',{'owner_id':who,'resource':resource,'previous':None,'current':value,'source':'initialization'}))
        for resource,value in [('food',2),('coin_copper',4)]:
            events.append(e('ResourceChanged',{'owner_id':'carlos','resource':resource,'previous':None,'current':value,'source':'initialization'}))
        db.append('sale','setup',0,events,bootstrap=True)
        clock=TimeEngine(db);clock.open_session('sale')
        engine=LivingWorldEngine(db,clock,economic_enabled=True,adaptive_market_enabled=True)
        gw=PlayerGateway(db,clock,world_id='sale',player_id='carlos',engine=engine)
        NPCMarketService(db,clock).post('sale','salma','salma','market','salma-food','food',3,'coin_copper',2,expected_revision=db.load('sale').revision)
        yield db,clock,gw,engine

def quote(gw,cid='offer',quantity=2,price=1,resource='food'):
    return gw.sell(resource,quantity,price,command_id=cid,expected_revision=gw.inspect().revision)

def test_posting_is_not_payment_then_actual_npc_demand_buys(sale_world):
    db,clock,gw,engine=sale_world
    opening=db.load('sale');coins=sum(r.get('coin_copper',0) for r in opening.resources.values())
    posted=quote(gw);own=posted.details['offer_id']
    assert db.load('sale').resources['carlos']['coin_copper']==4
    assert own not in {o['offer_id'] for o in gw.offers().details['offers']}
    intent=choose_local_food_purchase(db.load('sale'),'adel',adaptive=True)
    assert intent is not None and intent.offer_id==own
    result=engine.advance('sale',seconds=1,command_id='real-npc-choice',expected_revision=posted.revision)
    trades=[t for t in result.state.market_trades.values() if t['seller_id']=='carlos']
    assert trades and trades[0]['buyer_id']=='adel' and trades[0]['total_paid']==1
    assert result.state.resources['carlos']['coin_copper']==5
    assert result.state.resources['carlos']['food']==1
    assert sum(r.get('coin_copper',0) for r in result.state.resources.values())==coins
    assert db.verify('sale').to_dict()==result.state.to_dict()

@pytest.mark.parametrize('quantity,price,resource',[(0,1,'food'),(-1,1,'food'),(True,1,'food'),(3,1,'food'),(1,0,'food'),(1,True,'food'),(1,1001,'food'),(1,1,'coin_copper'),(1,1,'labor_units'),(1,1,'unknown')])
def test_invalid_or_unowned_listing_is_atomic(sale_world,quantity,price,resource):
    db,_,gw,_=sale_world;before=db.load('sale').to_dict()
    with pytest.raises((ValueError,InvalidEvent)):
        quote(gw,quantity=quantity,price=price,resource=resource)
    assert db.load('sale').to_dict()==before

def test_departing_seller_is_not_a_remote_shop_and_duplicate_cannot_relist(sale_world):
    db,_,gw,_=sale_world;posted=quote(gw);state=db.load('sale')
    with pytest.raises(DuplicateCommand):quote(gw)
    assert db.load('sale').to_dict()==state.to_dict()
    gw.move('road',command_id='leave',expected_revision=state.revision)
    intent=choose_local_food_purchase(db.load('sale'),'adel',adaptive=True)
    assert intent is None or intent.offer_id!=posted.details['offer_id']
    before=db.load('sale').to_dict()
    with pytest.raises(ValueError):quote(gw,cid='remote')
    assert db.load('sale').to_dict()==before

def test_withdrawal_identity_and_legacy_npc_service_boundaries(sale_world):
    db,clock,gw,_=sale_world;posted=quote(gw);offer=posted.details['offer_id']
    service=NPCMarketService(db,clock);before=db.load('sale').to_dict()
    with pytest.raises(PermissionError):service.post('sale','carlos','carlos','market','forged','food',1,'coin_copper',1,expected_revision=before['revision'])
    with pytest.raises(PermissionError):service.close('sale','carlos',offer,expected_revision=before['revision'])
    with pytest.raises(PermissionError):gw.withdraw_sale('salma-food',command_id='bad-close',expected_revision=before['revision'])
    assert db.load('sale').to_dict()==before
    gw.withdraw_sale(offer,command_id='close',expected_revision=before['revision'])
    assert db.load('sale').market_offers[offer]['status']=='closed'
    assert db.verify('sale').to_dict()==db.load('sale').to_dict()
