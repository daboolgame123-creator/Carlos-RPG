"""Actual Chrome/SQLite: all starting families, compare/remove and genuine loot.

All mutations use player UI or explicit hostile HTTP requests which must fail.
Canvas telemetry observes position; no pose, XP, health or item grants are injected.
"""
import json
from pathlib import Path
import sys
from threading import Thread
import time
import uuid
from playwright.sync_api import sync_playwright
from browser_clock import select_world_speed, click_route,Error as PlaywrightError

ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'artifacts'
sys.path.insert(0,str(ROOT))
from run import GameHTTPServer


def main():
    OUT.mkdir(exist_ok=True);server=GameHTTPServer(('127.0.0.1',0))
    thread=Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            view,scene,errors,shots={},{},[],[]
            page.add_init_script("""(()=>{const f=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
                if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)
                  window.__gearAvatar={x:x+9,y:y-6};return f.call(this,x,y,w,h);};})()""")
            page.on('pageerror',lambda e:errors.append(str(e)))
            def capture(response):
                if response.status!=200 or response.url.rsplit('/',1)[-1] not in ('scene','control','character','input'):return
                try:data=response.json()
                except PlaywrightError as exc:
                    if 'No resource with given identifier' in str(exc) or 'navigated away' in str(exc):return
                    raise
                candidate=data.get('combat_view',data if 'gear' in data else None)
                if candidate and candidate.get('revision',-1)>=view.get('revision',-1):
                    view.update(candidate)
                    shots.extend(s['family'] for s in (candidate.get('combat') or {}).get('shots',[]) if 'family' in s)
                if data.get('format')=='carlos-pixel-read-v1':scene.update(data)
            page.on('response',capture)
            def until(predicate,seconds=35):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    page.wait_for_timeout(70)
                    if predicate():return
                page.screenshot(path=str(OUT/'08b-failure.png'))
                raise AssertionError('Equipment UI timeout: '+json.dumps(view,ensure_ascii=True))
            def open_gear():
                page.locator('#open-equipment').click()
                until(lambda:not page.locator('#gear-summary').inner_text().startswith('جارٍ')
                      and page.locator('#gear-bag button').count()>0)
            def equip(item):
                page.locator(f'[data-gear-item="{item}"]').click()
                until(lambda:page.locator('#gear-action').is_enabled())
                slot=next(row['slot'] for row in view['gear']['items'] if row['id']==item)
                if view['gear']['equipped'].get(slot)!=item:
                    page.locator('#gear-action').click()
                    until(lambda:view['gear']['equipped'].get(slot)==item)
                    until(lambda:page.locator('#gear-notice').inner_text()=='أكد المحرك تغيير المعدات.')
            page.goto(f'http://127.0.0.1:{server.server_port}/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click()
            until(lambda:bool(view.get('gear')))
            assert view['combat']['class_id']=='warrior' and len(view['gear']['items'])==7
            page.locator('#world').focus();page.keyboard.press('KeyI')
            until(lambda:page.locator('#gear-bag button').count()==7)
            node=page.locator('[data-gear-item="training-sword"]').element_handle()
            families=[]
            for item in ('training-sword','woodland-axe','trail-dagger','reed-spear','practice-bow','ash-staff'):
                equip(item);families.append(view['gear']['effective']['family'])
                assert node.evaluate('(e)=>e.isConnected'),'Bag buttons must survive engine acknowledgements'
                assert len(view['gear']['items'])==7
            assert len(set(families))==6
            page.locator('#gear-action').click();until(lambda:'weapon' not in view['gear']['equipped'])
            assert view['gear']['effective']['family']=='unarmed' and len(view['gear']['items'])==7
            equip('woodland-axe');page.screenshot(path=str(OUT/'08b-equipment-desktop.png'))
            page.set_viewport_size({'width':390,'height':844})
            page.locator('[data-gear-filter="armor"]').click()
            assert page.locator('#gear-bag button:visible').count()==1
            page.locator('[data-gear-filter="all"]').click();equip('practice-bow')
            assert page.locator('#equipment-dialog').evaluate('(e)=>e.scrollWidth<=e.clientWidth+1')
            page.screenshot(path=str(OUT/'08b-equipment-mobile.png'))
            page.set_viewport_size({'width':1440,'height':900})
            page.locator('#gear-open-resources').click();page.locator('#economy-dialog').wait_for()
            page.locator('[data-economy-tab="bag"]').click()
            page.locator('[data-economy-action="equipment"]').click();page.locator('#equipment-dialog').wait_for()
            page.keyboard.press('Escape');assert page.locator('#equipment-dialog').is_hidden()
            token=page.locator('meta[name="carlos-read-token"]').get_attribute('content')
            origin=f'http://127.0.0.1:{server.server_port}'
            def authority():
                return page.request.get(origin+'/api/character',headers={'X-Carlos-Read':token}).json()
            def hostile(payload):
                return page.request.post(origin+'/api/control',headers={'X-Carlos-Read':token},
                    data={'command_id':'qa-hostile-'+uuid.uuid4().hex,**payload}).status
            assert hostile({'action':'equipment_equip','item':'gate-plate'})==409
            assert hostile({'action':'equipment_equip','item':'training-sword','damage':999})==400
            page.locator('#world').focus();page.keyboard.press('Escape')
            until(lambda:view['simulation']['paused'])
            stopped=authority();page.wait_for_timeout(500);still=authority()
            assert stopped['world_time']==still['world_time']
            assert stopped['combat']['clock']==still['combat']['clock']
            page.locator('#resume').click();until(lambda:not view['simulation']['paused'])
            select_world_speed(page,'60');until(lambda:view['simulation']['speed']==60)
            for route,destination in [('bakery-market','bakery'),('farm-bakery','farm')]:
                click_route(page,f'[data-route="{route}"]')
                until(lambda:scene.get('location_id')==destination and not scene.get('player_travel'))
            def walk(axis,target):
                deadline=time.monotonic()+15
                while True:
                    pose=page.evaluate('window.__gearAvatar');delta=target-pose[axis]
                    if abs(delta)<3:return
                    assert time.monotonic()<deadline,('Blocked physical path',pose,target)
                    key=('KeyD' if delta>0 else 'KeyA') if axis=='x' else ('KeyS' if delta>0 else 'KeyW')
                    page.locator('#world').focus();page.keyboard.down(key)
                    page.wait_for_timeout(min(200,max(20,(abs(delta)-1)/82*1000)));page.keyboard.up(key);page.wait_for_timeout(50)
            walk('x',800);walk('y',320);walk('x',930)
            page.locator('#enter-combat').wait_for();page.keyboard.press('KeyE')
            until(lambda:view['combat']['status']=='active')
            assert view['gear']['effective']['family']=='bow' and view['combat']['class_id']=='warrior'
            until(lambda:view['gear']['can_change'])
            page.locator('#world').focus();page.keyboard.down('KeyD')
            until(lambda:view['combat']['player']['x']>=205,seconds=10);page.keyboard.up('KeyD')
            until(lambda:not view['gear']['can_change'])
            open_gear();page.locator('[data-gear-item="woodland-axe"]').click()
            assert page.locator('#gear-action').is_disabled()
            assert hostile({'action':'equipment_equip','item':'woodland-axe'})==409
            page.keyboard.press('KeyI')
            deadline=time.monotonic()+25
            while next(e for e in view['combat']['enemies'] if e['id']=='slime')['hp']:
                assert time.monotonic()<deadline,'Real slime combat timed out'
                p=view['combat']['player'];enemy=next(e for e in view['combat']['enemies'] if e['id']=='slime')
                camera={'x':max(0,min(320,round(p['x']-320))),'y':max(0,min(280,round(p['y']-180)))}
                box=page.locator('#world').bounding_box()
                page.mouse.move(box['x']+(enemy['x']-camera['x'])*box['width']/640,
                                box['y']+(enemy['y']-camera['y'])*box['height']/360)
                page.mouse.down();page.wait_for_timeout(150)
            page.mouse.up()
            until(lambda:any(row['id']=='iron-sword' for row in view['gear']['items']))
            assert 'bow' in shots and view['progress']['xp_current']==25
            bow_condition=next(row['condition'] for row in view['gear']['items'] if row['id']=='practice-bow')
            assert 0<bow_condition<1000, 'Actual Chrome bow hits must wear the equipped bow'
            assert view['gear']['durability_enabled']
            loot=next(row for row in view['gear']['items'] if row['id']=='iron-sword')
            assert loot['source']=='loot:slime'
            page.locator('#world').focus();page.keyboard.down('KeyA')
            until(lambda:view['combat']['player']['x']<125,seconds=10);page.keyboard.up('KeyA')
            until(lambda:view['gear']['can_change'])
            open_gear();equip('iron-sword');page.screenshot(path=str(OUT/'08b-real-loot.png'))
            owned=dict(view['progress']['inventory']);equipped=dict(view['gear']['equipped'])
            page.locator('#close-equipment').click();page.reload()
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click()
            until(lambda:view.get('gear',{}).get('equipped')==equipped and view['combat']['status']=='active')
            assert view['progress']['inventory']==owned
            assert not errors,errors
            summary={'chrome':browser.version,'families_equipped':families,'remove_preserves_ownership':True,
                     'comparison_engine_values':True,'stable_bag_nodes':True,'mobile_width':390,
                     'esc_freezes_both_clocks':True,'forged_and_unsafe_commands_rejected':True,
                     'warrior_fired_bow':True,'bow_condition_after_real_hits':bow_condition,'genuine_loot':{'item':'iron-sword','source':loot['source'],'xp':25},
                     'reload_kept_equipment':equipped,'page_errors':errors}
            (OUT/'08b-chrome.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
            print(json.dumps(summary,ensure_ascii=True));page.remove_listener('response',capture);browser.close()
    finally:server.shutdown();thread.join();server.server_close()


if __name__=='__main__':main()
