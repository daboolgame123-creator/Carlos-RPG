"""Real projectile travel and deterministic retaliation, including the leash."""
from copy import deepcopy
import unittest
from test_progression import character
from carlos_sim.pixel_combat import enter,step,IDLE,AGGRO,validate_record

def arena(kind='ranger'):
    p=character(kind);enter(p);c=p['combat']
    c['player'].update(x=205.,y=320.)
    c['enemies']=c['enemies'][:1]
    c['practice']={'slime':75}
    return p

class RangedRepairTests(unittest.TestCase):
    def test_normal_projectiles_provoke_both_ranged_classes_beyond_detection(self):
        for kind in ('ranger','mage'):
            with self.subTest(kind=kind):
                p=arena(kind);c=p['combat'];e=c['enemies'][0];distances=[]
                for i in range(15):
                    distance=((e['x']-c['player']['x'])**2+(e['y']-320)**2)**.5
                    before=e['hp']
                    step(p,100,{**IDLE,'attack':i==0,'target_x':e['x'],'target_y':e['y']},progression=True)
                    if e['hp']<before:
                        distances.append(distance);break
                self.assertTrue(distances)
                self.assertGreater(distances[0],AGGRO['detect'])
                self.assertEqual(e['mode'],'alert')
                x=e['x']
                for _ in range(5):step(p,100,IDLE,progression=True)
                self.assertLess(e['x'],x);self.assertLess(e['hp'],75)
                validate_record(c)

    def test_piercing_arrow_at_long_range_provokes_without_extending_detection(self):
        p=arena();c=p['combat'];e=c['enemies'][0]
        e.update(x=580.,y=320.,home_x=580.,home_y=320.)
        for i in range(12):
            step(p,100,{**IDLE,'special':i==0},progression=True)
            if e['hp']<75:break
        self.assertEqual(e['hp'],39);self.assertEqual(e['mode'],'alert')
        # Without an actual hit, the same distance does not start a pursuit.
        q=arena();other=q['combat']['enemies'][0]
        other.update(x=580.,y=320.,home_x=580.,home_y=320.)
        step(q,100,IDLE,progression=True);self.assertEqual(other['mode'],'patrol')

    def test_safety_strip_stealth_and_home_leash_override_retaliation(self):
        for x in (100.,189.,195.):
            p=arena();c=p['combat'];c['player']['x']=x
            before=p['vitals']['st']['current'];step(p,100,{**IDLE,'attack':True},progression=True)
            self.assertEqual(c['shots'],[]);self.assertEqual(p['vitals']['st']['current'],before)
        for restriction in ('safe','stealth','home','distance'):
            p=arena();c=p['combat'];e=c['enemies'][0];e.update(mode='alert',hp=50)
            if restriction=='safe':c['player']['x']=100.
            if restriction=='stealth':c['stealth_until']=1000
            if restriction=='home':e.update(x=760.,y=320.,home_x=490.,home_y=320.)
            if restriction=='distance':e.update(x=700.,y=320.,home_x=700.,home_y=320.)
            step(p,100,IDLE,progression=True)
            self.assertIn(e['mode'],('return','patrol'))
            self.assertNotEqual(e['mode'],'alert')

    def test_hits_do_not_restart_telegraphs_or_duplicate_mastery(self):
        p=arena();c=p['combat'];e=c['enemies'][0]
        from carlos_sim.pixel_combat import hurt_enemy
        for mode in ('windup','recover'):
            e.update(mode=mode,due=900)
            hurt_enemy(c,e,1)
            self.assertEqual((e['mode'],e['due']),(mode,900))
        # Retreat still returns the enemy rather than making it chase forever.
        e['mode']='alert';c['player']['x']=100.
        step(p,100,IDLE,progression=True)
        self.assertIn(e['mode'],('return','patrol'))
        self.assertEqual(p['development']['combat']['ranger'],{'level':1,'xp':0})

if __name__=='__main__':unittest.main()
