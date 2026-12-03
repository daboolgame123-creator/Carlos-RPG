"""Installed Chrome, real UI only: baking, combat, points and Arabic sheet.

Response observation and canvas position observation are read-only. No test
commands, injected player stats, teleportation or XP grants are used.
"""
from pathlib import Path
import json,subprocess,sys,time,urllib.request
from playwright.sync_api import sync_playwright
from browser_clock import select_world_speed, click_route, Error as PlaywrightError

ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'artifacts'
KIND=sys.argv[sys.argv.index('--class')+1] if '--class' in sys.argv else 'warrior'
assert KIND in ('warrior','ranger','mage')
PORT={'warrior':8777,'ranger':8778,'mage':8779}[KIND]
ALLOCATIONS={'warrior':['strength','vitality','endurance'],'ranger':['strength']*3,'mage':['intelligence']*3}[KIND]


def main():
    OUT.mkdir(exist_ok=True)
    server=subprocess.Popen([sys.executable,str(ROOT/'run.py'),'--no-browser','--port',str(PORT)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    try:
        for _ in range(100):
            try:urllib.request.urlopen(f'http://127.0.0.1:{PORT}/',timeout=1).close();break
            except OSError:time.sleep(.1)
        else:raise AssertionError('Server failed to start')
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900});errors=[];world={};view={};retaliation=[];scene_requests=[]
            page.on('request',lambda r:scene_requests.append(r.url) if r.url.endswith('/api/scene') else None)
            page.on('pageerror',lambda e:errors.append(str(e)))
            page.add_init_script("""(()=>{const f=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
              if(this.canvas.id==='world'&&w===640&&h===360)window.__worldDraws=(window.__worldDraws??0)+1;
              if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)window.__avatar={x:x+9,y:y-6};return f.call(this,x,y,w,h);};})()""")
            def capture(response):
                if response.status!=200:return
                if any(response.url.endswith(p) for p in ('/api/scene','/api/control','/api/combat/input','/api/character')):
                    try:data=response.json()
                    except PlaywrightError as exc:
                        if 'No resource with given identifier' in str(exc) or 'navigated away' in str(exc):return
                        raise
                    if 'combat_view' in data:world.update(data);view.update(data['combat_view'])
                    elif 'combat' in data:
                        old=view.get('combat')
                        if KIND!='warrior' and old and not retaliation:
                            previous=next((e for e in old['enemies'] if e['id']=='slime'),None)
                            enemy=next((e for e in (data.get('combat') or {}).get('enemies',[]) if e['id']=='slime'),None)
                            if previous and enemy and enemy['hp']<previous['hp']:
                                p=old['player'];distance=((previous['x']-p['x'])**2+(previous['y']-p['y'])**2)**.5
                                retaliation.append({'class':KIND,'mode_on_hit':enemy['mode'],'distance_before_hit':distance})
                        if data.get('revision',-1)>=view.get('revision',-1):view.update(data)
                        if data.get('player_only'):world['simulation']=data['simulation']
            page.on('response',capture)
            def until(predicate,seconds=40):
                end=time.monotonic()+seconds
                while time.monotonic()<end:
                    page.wait_for_timeout(100)
                    if predicate():return
                page.screenshot(path=str(OUT/'07-failure.png'))
                raise AssertionError('UI timeout: '+json.dumps({'view':view,'world':world},ensure_ascii=False))
            def hold(key,ms):
                page.locator('#world').focus();page.keyboard.down(key);page.wait_for_timeout(ms);page.keyboard.up(key);page.wait_for_timeout(160)
            def clock(paused):
                until(lambda:bool(world))
                # Ordinary gameplay now has only full Esc pause. This flow
                # keeps the world running, including while the sheet is open.
                if world['simulation']['paused']:page.locator('#resume').click()
                until(lambda:not world['simulation']['paused'])
            def village_axis(axis,target,speed):
                end=time.monotonic()+15
                while True:
                    p=page.evaluate('window.__avatar');delta=target-p[axis]
                    if abs(delta)<4:return
                    assert time.monotonic()<end,('village obstacle',p)
                    key=('KeyD' if delta>0 else 'KeyA') if axis=='x' else ('KeyS' if delta>0 else 'KeyW')
                    hold(key,min(250,max(20,(abs(delta)-1)/speed*1000)))
            page.goto(f'http://127.0.0.1:{PORT}/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();assert page.locator('.class-card').count()==4
            page.locator(f'[data-class="{KIND}"] button').click()
            page.locator('#enter-village').click()
            until(lambda:view.get('development') is not None)
            assert page.locator('#clock-toggle').count()==0
            assert page.get_by_role('button',name='إيقاف الزمن',exact=True).count()==0
            select_world_speed(page,'60');until(lambda:world['simulation']['speed']==60)
            skill_checks=None
            if '--skills' in sys.argv:
                from skills_browser_steps import SkillsChecks
                skill_checks=SkillsChecks(page,world,view,until,OUT)
                skill_checks.initial()
            unified=None
            if '--unified' in sys.argv:
                from unified_browser_steps import UnifiedChecks
                unified=UnifiedChecks(page,world,view,until,OUT)
                unified.classes_and_board(KIND)
            # Class choice no longer silently replaces an owned weapon. Select
            # the class's starting weapon through the real equipment interface.
            wanted={'warrior':'training-sword','ranger':'practice-bow','mage':'ash-staff'}[KIND]
            until(lambda:bool(view.get('gear')))
            page.locator('#open-equipment').click()
            page.locator(f'[data-gear-item="{wanted}"]').click()
            until(lambda:not page.locator('#gear-action').is_disabled())
            if view['gear']['equipped'].get('weapon')!=wanted:
                page.locator('#gear-action').click()
                until(lambda:view['gear']['equipped'].get('weapon')==wanted)
            page.locator('#close-equipment').click()
            page.keyboard.press('KeyC');page.locator('#character-dialog').wait_for(state='visible')
            assert page.locator('#character-attributes button:disabled').count()==5
            assert page.locator('#character-mastery article').count()==4
            page.screenshot(path=str(OUT/'07-character-initial.png'))
            page.locator('#close-character').click()
            click_route(page,'[data-route="bakery-market"]')
            until(lambda:world.get('location_id')=='bakery' and not world['player_travel'] and not world['navigation']['pending'])
            baker=[]
            for i in range(2):
                clock(True);page.locator('#open-economy').click();page.locator('[data-economy-tab="work"]').click()
                if unified:unified.workshop()
                page.locator('[data-recipe="carlos-baker-contract"]').click()
                until(lambda:world['economy']['activity'] is not None)
                page.locator('#close-economy').click();clock(False)
                until(lambda:len([j for j in world['economy']['jobs'] if j['wage_paid'] is not None])==i+1)
                baker.append(dict(view['development']['baker']))
            assert baker==[{'level':1,'xp':20},{'level':2,'xp':10}],baker
            assert view['progress']['level']==1 and view['progress']['xp_current']==0
            page.keyboard.press('KeyC');page.screenshot(path=str(OUT/'07-baker.png'));page.locator('#close-character').click()
            if unified:unified.market_and_news()
            click_route(page,'[data-route="farm-bakery"]')
            until(lambda:world.get('location_id')=='farm' and not world['player_travel'] and not world['navigation']['pending'])
            speed=page.evaluate("async k=>(await import('/core.mjs')).CLASSES.find(x=>x.id===k).speed",KIND)
            village_axis('x',800,speed);village_axis('y',320,speed);village_axis('x',930,speed)
            page.locator('#enter-combat').wait_for(state='visible');page.keyboard.press('KeyE')
            until(lambda:view.get('combat',{}).get('status')=='active')
            def combat_x(target):
                if KIND!='warrior' and target==205:
                    end=time.monotonic()+20
                    while view['combat']['player']['x']<200:
                        assert time.monotonic()<end,('ranged approach',view['combat']['player'])
                        hold('KeyD',150);page.wait_for_timeout(200)
                    return
                p=view['combat']['player'];key='KeyD' if target>p['x'] else 'KeyA'
                page.locator('#world').focus();page.keyboard.down(key)
                until(lambda:view['combat']['player']['x']>=target if key=='KeyD' else view['combat']['player']['x']<=target,seconds=15)
                page.keyboard.up(key);page.wait_for_timeout(200)
            def aim(enemy):
                p=view['combat']['player'];camera={'x':max(0,min(320,round(p['x']-320))),'y':max(0,min(280,round(p['y']-180)))}
                box=page.locator('#world').bounding_box()
                page.mouse.move(box['x']+(enemy['x']-camera['x'])*box['width']/640,box['y']+(enemy['y']-camera['y'])*box['height']/360)
            for ident,target in [('slime',450 if KIND=='warrior' else 205),('wolf',650)]:
                combat_x(target);end=time.monotonic()+30
                aim(next(e for e in view['combat']['enemies'] if e['id']==ident))
                page.mouse.down()
                while True:
                    enemy=next(e for e in view['combat']['enemies'] if e['id']==ident)
                    if enemy['hp']==0:break
                    assert time.monotonic()<end and view['combat']['status']=='active',('combat failed',view)
                    distance=((enemy['x']-view['combat']['player']['x'])**2+(enemy['y']-view['combat']['player']['y'])**2)**.5
                    if KIND=='mage' and view['vitals']['hp']['current']<45:
                        page.keyboard.press('Space')
                    aim(enemy);page.wait_for_timeout(100)
                page.mouse.up()
            until(lambda:view['progress']['level']==2)
            assert view['development']['points']==3
            assert view['development']['combat'][KIND]['level']==2
            if KIND!='warrior':
                assert retaliation and retaliation[0]['distance_before_hit']>260 and retaliation[0]['mode_on_hit']=='alert',retaliation
            # Esc freezes both authoritative clocks and stops idle combat polls.
            page.mouse.up();page.keyboard.press('Escape')
            until(lambda:view['combat']['paused'] and view['simulation']['paused'])
            token=page.locator('meta[name="carlos-read-token"]').get_attribute('content')
            def current():return page.request.get(f'http://127.0.0.1:{PORT}/api/character',headers={'X-Carlos-Read':token}).json()
            stopped=current();page.wait_for_timeout(500);still=current()
            assert still['world_time']==stopped['world_time'] and still['combat']['clock']==stopped['combat']['clock']
            page.locator('#pause-confirmation').filter(has_text='العالم متوقف').wait_for()
            page.locator('#resume').click();until(lambda:not view['combat']['paused'] and not view['simulation']['paused'])
            assert view['development']['baker']=={'level':2,'xp':10}
            # The atlas reads confirmed exploration location during combat,
            # without enabling village travel or requesting a village scene.
            page.keyboard.press('KeyM')
            page.locator('#atlas-dialog').wait_for()
            until(lambda:'أنت في الاستكشاف' in page.locator('#atlas-status').inner_text())
            assert page.locator('#atlas-go').is_disabled()
            page.screenshot(path=str(OUT/'atlas-combat.png'))
            page.keyboard.press('KeyM');assert page.locator('#atlas-dialog').is_hidden()
            scene_count=len(scene_requests)
            page.keyboard.press('KeyC');assert page.locator('#character-attributes button:disabled').count()==5
            page.screenshot(path=str(OUT/'07-earned-points.png'));page.locator('#close-character').click()
            combat_x(125);assert len(scene_requests)==scene_count,'Combat sheet must not request a full village replay'
            page.locator('#combat-return').click()
            until(lambda:view['combat']['status']=='village')
            until(lambda:world.get('location_id')=='farm' and not world['player_travel'])
            if skill_checks:skill_checks.earned()
            clock(True);page.keyboard.press('KeyC')
            until(lambda:page.locator('[data-attribute="strength"]').is_enabled())
            allocation_requests=[];allocation_service_ms=[];dropped=[]
            def intercept(route):
                payload=route.request.post_data_json
                if payload.get('action')!='character_allocate':route.continue_();return
                allocation_requests.append(payload);started=time.perf_counter();response=route.fetch()
                allocation_service_ms.append(round((time.perf_counter()-started)*1000,2))
                if not dropped:
                    dropped.append(payload['command_id']);route.abort('failed')
                else:route.fulfill(response=response)
            page.route('**/api/control',intercept)
            cdp=page.context.new_cdp_session(page);cdp.send('Emulation.setCPUThrottlingRate',{'rate':4})
            draws_before=page.evaluate('window.__worldDraws')
            node=page.locator(f'[data-attribute="{ALLOCATIONS[0]}"]').element_handle()
            original_y=node.bounding_box()['y']
            started=time.perf_counter()
            for attribute in ALLOCATIONS:
                box=page.locator(f'[data-attribute="{attribute}"]').bounding_box()
                page.mouse.click(box['x']+box['width']/2,box['y']+box['height']/2)
            until(lambda:view['development']['points']==0 and not page.locator('#character-notice').inner_text().startswith('قيد'))
            allocation_batch_ms=round((time.perf_counter()-started)*1000,2)
            assert allocation_batch_ms<4000,allocation_batch_ms
            assert node.evaluate('(e)=>e.isConnected'),'Allocation buttons must retain identity'
            assert abs(node.bounding_box()['y']-original_y)<1,'Feedback must not move allocation buttons'
            assert page.evaluate('window.__worldDraws')==draws_before,'Modal background should not be redrawn'
            assert len(allocation_requests)==4 and len({r['command_id'] for r in allocation_requests})==3,allocation_requests
            for key in view['development']['allocated']:
                assert view['development']['allocated'][key]==ALLOCATIONS.count(key)
            page.unroute('**/api/control',intercept);cdp.send('Emulation.setCPUThrottlingRate',{'rate':1})
            assert page.locator('#character-attributes button:disabled').count()==5
            assert view['vitals']['hp']['max']==view['classes'][KIND]['hp']+8*ALLOCATIONS.count('vitality') and view['vitals']['st']['max']==view['classes'][KIND]['st']+6*ALLOCATIONS.count('endurance')
            after=page.locator('#character-summary').inner_text()
            page.screenshot(path=str(OUT/'07-character-developed.png'))
            for width,height in [(1024,768),(390,844)]:
                page.set_viewport_size({'width':width,'height':height});page.wait_for_timeout(250)
                assert page.locator('#character-dialog').evaluate('(e)=>e.scrollWidth<=e.clientWidth+1')
                page.screenshot(path=str(OUT/f'07-character-{width}.png'))
            page.set_viewport_size({'width':1440,'height':900});page.locator('#close-character').click()
            cdp=page.context.new_cdp_session(page)
            cdp.send('Emulation.setCPUThrottlingRate',{'rate':4})
            page.keyboard.press('KeyC');page.locator('#character-dialog').wait_for(state='visible')
            assert page.locator('#character-attributes article').count()==5
            page.locator('#close-character').click();cdp.send('Emulation.setCPUThrottlingRate',{'rate':1})
            # Reload reconnects to the same running engine, without adding XP.
            expected=json.loads(json.dumps(view['development']));view.clear();page.reload()
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator(f'[data-class="{KIND}"] button').click();page.locator('#enter-village').click()
            until(lambda:view.get('development')==expected and not world['simulation']['paused'])
            unified_result=unified.daylight_and_finish(expected) if unified else None
            if skill_checks:skill_checks.finish(browser.version)
            assert not errors,errors
            summary={'class':KIND,'allocation_batch_ms':allocation_batch_ms,'allocation_service_ms':allocation_service_ms,
                     'lost_ack_retried_once':True,'stable_buttons':True,'stable_button_positions':True,'allocation_pattern':ALLOCATIONS,'modal_background_frozen':True,
                     'esc_freezes_both_clocks':True,'retaliation':retaliation,'chrome':browser.version,'baker_cycles':baker,'combat_level':view['progress']['level'],
                     'points_spent':3,'development':view['development'],'summary_ar':after,
                     'viewports':[1440,1024,390],'cpu_throttle_4x_sheet':True,'reload_preserved_session':True,'page_errors':errors}
            if unified:summary['unified']=unified_result
            (OUT/f'07-repair-{KIND}.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
            print(json.dumps(summary,ensure_ascii=True),flush=True)
            page.remove_listener('response',capture);browser.close()
    finally:server.terminate();server.wait(timeout=10)


if __name__=='__main__':main()
