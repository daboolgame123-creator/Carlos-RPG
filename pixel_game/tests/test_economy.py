"""Economic DTOs and hostile client commands against an isolated real engine."""
import unittest
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from engine_bridge import EngineReadSession,WORLD,PLAYER
from carlos_sim.store import InvalidEvent

class EconomyTests(unittest.TestCase):
    def setUp(self):
        self.s=EngineReadSession(economic_play=True)
        self.s.advance(170) # Wait for the real delivery and public market quote.
    def tearDown(self):self.s.close()
    def test_snapshot_matches_gateway_and_rejects_hostile_commands_atomically(self):
        s=self.s;view=s.snapshot();source=s.store.load(WORLD)
        self.assertEqual(view['economy']['balances'],dict(s.gateway.supplies().details['balances']))
        self.assertEqual(view['economy']['needs'],dict(s.gateway.needs().details))
        self.assertEqual(view['economy']['offers'],list(s.gateway.offers().details['offers']))
        self.assertEqual(source.resources[PLAYER]['coin_copper'],6)
        self.assertEqual(sum(r.get('coin_copper',0) for r in source.resources.values()),12)
        self.assertFalse(view['economy']['equipment_configured'])
        before=source.to_dict()
        quote=view['economy']['offers'][0]
        commands=[
            {'action':'buy','offer_id':quote['offer_id'],'quantity':True,'unit_price':2},
            {'action':'buy','offer_id':quote['offer_id'],'quantity':1,'unit_price':999},
            {'action':'buy','offer_id':quote['offer_id'],'quantity':1000,'unit_price':2},
            {'action':'buy','offer_id':quote['offer_id'],'quantity':1,'unit_price':2,'player_id':'salma'},
            {'action':'sell','resource':'coin_copper','quantity':1,'unit_price':1},
            {'action':'sell','resource':'food','quantity':1,'unit_price':1},
            {'action':'work','recipe_id':'carlos-baker-contract'}, # Remote
            {'action':'eat','resource':'food'}, # Unowned
            {'action':'rest','seconds':1},
            {'action':'withdraw','offer_id':quote['offer_id']}, # Other seller
        ]
        for i,c in enumerate(commands):
            with self.subTest(c=c):
                with self.assertRaises((ValueError,InvalidEvent,PermissionError)):
                    s.control({**c,'command_id':f'hostile-{i}'})
                self.assertEqual(s.store.load(WORLD).to_dict(),before)
        self.assertEqual(s.store.verify(WORLD).to_dict(),before)
    def test_quantity_buy_idempotency_sell_and_meal_are_real_transfers(self):
        s=self.s;view=s.snapshot();quote=next(o for o in view['economy']['offers'] if o['resource']=='food')
        command={'action':'buy','offer_id':quote['offer_id'],'quantity':2,'unit_price':quote['unit_price'],'command_id':'buy-two'}
        bought=s.control(command);after=s.store.load(WORLD).to_dict()
        self.assertEqual(bought['economy']['balances']['food'],2)
        self.assertEqual(bought['economy']['balances']['coin_copper'],2)
        self.assertEqual(s.control(command)['revision'],bought['revision'])
        self.assertEqual(s.store.load(WORLD).to_dict(),after)
        with self.assertRaises(ValueError):s.control({**command,'quantity':1})
        posted=s.control({'action':'sell','resource':'food','quantity':1,'unit_price':1,'command_id':'post-owned'})
        self.assertEqual(posted['economy']['balances']['coin_copper'],2)
        self.assertEqual(posted['economy']['sales'][0]['remaining'],1)
        eaten=s.control({'action':'eat','resource':'food','command_id':'eat-owned'})
        self.assertEqual(eaten['economy']['balances']['food'],1)
        self.assertEqual(eaten['economy']['needs']['hunger'],0)
        self.assertEqual(eaten['player_hp'],bought['player_hp'])
        self.assertEqual(s.store.verify(WORLD).to_dict(),s.store.load(WORLD).to_dict())

if __name__=='__main__':unittest.main()
