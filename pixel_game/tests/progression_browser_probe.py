"""Installed Chrome, real UI only: baking, combat, points and Arabic sheet.

Response observation and canvas position observation are read-only. No test
commands, injected player stats, teleportation or XP grants are used.
"""
from pathlib import Path
import json,subprocess,sys,time,urllib.request
from playwright.sync_api import sync_playwright, Error as PlaywrightError

ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'artifacts';PORT=8777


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
            page=browser.new_page(viewport={'width':1440,'height':900});errors=[];world={};view={}
            page.on('pageerror',lambda e:errors.append(str(e)))
            page.add_init_script("""(()=>{const f=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
              if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)window.__avatar={x:x+9,y:y-6};return f.call(this,x,y,w,h);};})()""")
            def capture(response):
                if response.status!=200:return
                if any(response.url.endswith(p) for p in ('/api/scene','/api/control','/api/combat/input')):
                    try:data=response.json()
                    except PlaywrightError as exc:
                        if 'No resource with given identifier' in str(exc) or 'navigated away' in str(exc):return
                        raise
                    if 'combat_view' in data:world.update(data);view.update(data['combat_view'])
                    elif 'combat' in data:view.update(data)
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
                if world['simulation']['paused']!=paused:page.locator('#clock-toggle').click()
                until(lambda:world['simulation']['paused']==paused)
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
            page.locator('#enter-village').click()
            until(lambda:view.get('development') is not None)
            page.locator('#time-speed').select_option('60');until(lambda:world['simulation']['speed']==60)
            page.keyboard.press('KeyC');page.locator('#character-dialog').wait_for(state='visible')
            assert page.locator('#character-attributes button:disabled').count()==5
            assert page.locator('#character-mastery article').count()==4
            page.screenshot(path=str(OUT/'07-character-initial.png'))
            page.locator('#close-character').click()
            page.locator('[data-route="bakery-market"]').click()
            until(lambda:world.get('location_id')=='bakery' and not world['player_travel'] and not world['navigation']['pending'])
            baker=[]
            for i in range(2):
                clock(True);page.locator('#open-economy').click();page.locator('[data-economy-tab="work"]').click()
                page.locator('[data-recipe="carlos-baker-contract"]').click()
                until(lambda:world['economy']['activity'] is not None)
                page.locator('#close-economy').click();clock(False)
                until(lambda:len([j for j in world['economy']['jobs'] if j['wage_paid'] is not None])==i+1)
                baker.append(dict(view['development']['baker']))
            assert baker==[{'level':1,'xp':20},{'level':2,'xp':10}],baker
            assert view['progress']['level']==1 and view['progress']['xp_current']==0
            page.keyboard.press('KeyC');page.screenshot(path=str(OUT/'07-baker.png'));page.locator('#close-character').click()
            page.locator('[data-route="farm-bakery"]').click()
            until(lambda:world.get('location_id')=='farm' and not world['player_travel'] and not world['navigation']['pending'])
            speed=page.evaluate("async()=>(await import('/core.mjs')).CLASSES.find(x=>x.id==='warrior').speed")
            village_axis('x',800,speed);village_axis('y',320,speed);village_axis('x',930,speed)
            page.locator('#enter-combat').wait_for(state='visible');page.keyboard.press('KeyE')
            until(lambda:view.get('combat',{}).get('status')=='active')
            def combat_x(target):
                p=view['combat']['player'];key='KeyD' if target>p['x'] else 'KeyA'
                page.locator('#world').focus();page.keyboard.down(key)
                until(lambda:view['combat']['player']['x']>=target if key=='KeyD' else view['combat']['player']['x']<=target,seconds=15)
                page.keyboard.up(key);page.wait_for_timeout(200)
            def aim(enemy):
                p=view['combat']['player'];camera={'x':max(0,min(320,round(p['x']-320))),'y':max(0,min(280,round(p['y']-180)))}
                box=page.locator('#world').bounding_box()
                page.mouse.move(box['x']+(enemy['x']-camera['x'])*box['width']/640,box['y']+(enemy['y']-camera['y'])*box['height']/360)
            for ident,target in [('slime',450),('wolf',650)]:
                combat_x(target);end=time.monotonic()+30
                aim(next(e for e in view['combat']['enemies'] if e['id']==ident))
                page.mouse.down()
                while True:
                    enemy=next(e for e in view['combat']['enemies'] if e['id']==ident)
                    if enemy['hp']==0:break
                    assert time.monotonic()<end and view['combat']['status']=='active',('combat failed',view)
                    aim(enemy);page.wait_for_timeout(150)
                page.mouse.up()
            until(lambda:view['progress']['level']==2)
            assert view['development']['points']==3
            assert view['development']['combat']['warrior']['level']==2
            assert view['development']['baker']=={'level':2,'xp':10}
            page.keyboard.press('KeyC');assert page.locator('#character-attributes button:disabled').count()==5
            page.screenshot(path=str(OUT/'07-earned-points.png'));page.locator('#close-character').click()
            combat_x(125);page.locator('#combat-return').click()
            until(lambda:view['combat']['status']=='village')
            until(lambda:world.get('location_id')=='farm' and not world['player_travel'])
            clock(True);page.keyboard.press('KeyC')
            for attribute in ['strength','vitality','endurance']:
                previous=view['development']['points'];page.locator(f'[data-attribute="{attribute}"]').click()
                until(lambda:view['development']['points']==previous-1)
            assert page.locator('#character-attributes button:disabled').count()==5
            assert view['vitals']['hp']['max']==148 and view['vitals']['st']['max']==106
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
            page.locator('#new-game').click();page.locator('#enter-village').click()
            until(lambda:view.get('development')==expected)
            assert not errors,errors
            summary={'chrome':browser.version,'baker_cycles':baker,'combat_level':view['progress']['level'],
                     'points_spent':3,'development':view['development'],'summary_ar':after,
                     'viewports':[1440,1024,390],'cpu_throttle_4x_sheet':True,'reload_preserved_session':True,'page_errors':errors}
            (OUT/'07-chrome.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
            print(json.dumps(summary,ensure_ascii=True),flush=True)
            page.remove_listener('response',capture);browser.close()
    finally:server.terminate();server.wait(timeout=10)


if __name__=='__main__':main()
