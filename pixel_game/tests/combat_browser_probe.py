"""Actual Chrome combat through keys/mouse/visible gate; no engine test hooks."""
from pathlib import Path
import json,math,subprocess,sys,time,urllib.request
from playwright.sync_api import sync_playwright
from browser_clock import select_world_speed, click_route
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'artifacts'

def main():
    OUT.mkdir(exist_ok=True)
    server=subprocess.Popen([sys.executable,str(ROOT/'run.py'),'--no-browser','--port','8766'],stdout=subprocess.PIPE)
    try:
        for _ in range(100):
            try:urllib.request.urlopen('http://127.0.0.1:8766/',timeout=1).close();break
            except OSError:time.sleep(.1)
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            page.add_init_script("""(()=>{const f=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
              if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)window.__avatar={x:x+9,y:y-6};return f.call(this,x,y,w,h);};})()""")
            world={};view={};errors=[];windup=[];camera_offsets=[];page.on('pageerror',lambda e:errors.append(str(e)))
            def capture(r):
                if r.status!=200:return
                if r.url.endswith('/api/scene') or r.url.endswith('/api/control'):
                    data=r.json()
                    if 'combat_view' in data:world.update(data);view.update(data['combat_view'])
                    elif data.get('combat_only') or data.get('player_only'):
                        view.update(data)
                        if data.get('player_only'):world['simulation']=data['simulation']
                elif r.url.endswith('/api/combat/input') or r.url.endswith('/api/character'):view.update(r.json())
                if view.get('combat'):
                    for e in view['combat']['enemies']:
                        if e['mode']=='windup':windup.append(e['heavy'])
            page.on('response',capture)
            def until(test,seconds=35):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    page.wait_for_timeout(100)
                    if test():return
                page.screenshot(path=str(OUT/'05-failure.png'))
                raise AssertionError('UI/engine timeout: '+str(view))
            def hold(key,ms):
                page.locator('#world').focus();page.keyboard.down(key);page.wait_for_timeout(ms);page.keyboard.up(key);page.wait_for_timeout(120)
            def walk_axis(axis,target,speed):
                deadline=time.monotonic()+12
                while True:
                    p=page.evaluate('window.__avatar');delta=target-p[axis]
                    if abs(delta)<3:break
                    assert time.monotonic()<deadline,('blocked physical path',p,axis,target)
                    key=('KeyD' if delta>0 else 'KeyA') if axis=='x' else ('KeyS' if delta>0 else 'KeyW')
                    hold(key,min(300,max(20,(abs(delta)-1)/speed*1000)))
            def aim_enemy():
                c=view['combat'];p=c['player'];enemy=next(e for e in c['enemies'] if e['hp']>0)
                # Aim in the camera actually drawn, not the newer engine pose.
                # Dodge interpolation can put those cameras a full body apart.
                camera=page.evaluate('window.__combatCamera')
                assert camera and camera['class_id']==c['class_id'],'Actual rendered camera required'
                camera_offsets.append(math.hypot(camera['x']-max(0,min(320,round(p['x']-320))),camera['y']-max(0,min(280,round(p['y']-180)))))
                box=page.locator('#world').bounding_box()
                page.mouse.move(box['x']+(enemy['x']-camera['x'])*box['width']/640,box['y']+(enemy['y']-camera['y'])*box['height']/360)
            page.goto('http://127.0.0.1:8766/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.evaluate('''async()=>{
              const {CombatUI}=await import('/combat.mjs'),draw=CombatUI.prototype.draw;
              CombatUI.prototype.draw=function(now){const result=draw.call(this,now);
                window.__combatCamera={...this.camera,class_id:this.view?.combat?.class_id};return result;};
            }''')
            page.locator('#new-game').click()
            results=[]
            for kind in ['mage','ranger','goblin','warrior']:
                if results:
                    page.locator('#world').focus();page.keyboard.press('Escape');page.locator('#change-class').click()
                page.locator(f'[data-class="{kind}"] button').click();page.locator('#enter-village').click()
                until(lambda:(world.get('combat_view',{}).get('combat') or {}).get('class_id')==kind and not world['simulation']['paused'])
                # Weapons now remain owned/equipped across class changes.
                # Select each class's starting weapon explicitly for this probe.
                wanted={'warrior':'training-sword','ranger':'practice-bow','mage':'ash-staff','goblin':'trail-dagger'}[kind]
                until(lambda:bool(view.get('gear')))
                page.locator('#open-equipment').click();page.locator(f'[data-gear-item="{wanted}"]').click()
                until(lambda:page.locator('#gear-action').is_enabled())
                if view['gear']['equipped'].get('weapon')!=wanted:
                    page.locator('#gear-action').click();until(lambda:view['gear']['equipped'].get('weapon')==wanted)
                page.locator('#close-equipment').click()
                select_world_speed(page,'60');until(lambda:world['simulation']['speed']==60)
                if world['location_id']=='market':
                    for route,dest in [('bakery-market','bakery'),('farm-bakery','farm')]:
                        click_route(page,f'[data-route="{route}"]');until(lambda:world['location_id']==dest and world['player_travel'] is None)
                until(lambda:world['location_id']=='farm' and not world['navigation']['pending'])
                speed=page.evaluate("async k=>(await import('/core.mjs')).CLASSES.find(x=>x.id===k).speed",kind)
                page.wait_for_timeout(100)
                walk_axis('x',800,speed);walk_axis('y',320,speed);walk_axis('x',930,speed)
                page.locator('#enter-combat').wait_for(state='visible');page.keyboard.press('KeyE')
                page.locator('#combat-hud').wait_for(state='visible')
                until(lambda:view.get('combat',{}).get('status')=='active')
                assert view['location_id']=='glade' and view['combat']['class_id']==kind
                assert not view.get('error'),view.get('error')
                if kind=='mage':
                    # Real economy speed changes must not multiply attack/cooldown time.
                    select_world_speed(page,'3600');until(lambda:view['simulation']['speed']==3600)
                    t=view['combat']['clock'];w=view['world_time'];wall=time.monotonic()
                    until(lambda:view['world_time']-w>=120,seconds=10)
                    assert 100<=view['combat']['clock']-t<=(time.monotonic()-wall)*1300+300
                    select_world_speed(page,'10')
                    page.keyboard.press('Escape');until(lambda:view['combat']['paused'])
                    t=view['combat']['clock'];page.wait_for_timeout(500);assert view['combat']['clock']==t
                    page.locator('#resume').click();until(lambda:not view['combat']['paused'])
                page.locator('#world').focus();page.keyboard.down('KeyD')
                until(lambda:view['combat']['player']['x']>=370,seconds=12)
                page.keyboard.up('KeyD');page.wait_for_timeout(120);aim_enemy()
                until(lambda:any(e['mode']=='windup' for e in view['combat']['enemies']),seconds=8)
                if kind=='mage':until(lambda:view['vitals']['hp']['current']<view['vitals']['hp']['max'],seconds=8)
                hp=view['vitals']['hp']['current'];before=view['vitals']['mp' if kind=='mage' else 'st']['current']
                hold('Space',250)
                if kind=='warrior':
                    page.keyboard.down('Space');until(lambda:view['combat']['guard']);page.wait_for_timeout(700);page.keyboard.up('Space')
                else:until(lambda:view['combat']['cooldowns']['utility']>view['combat']['clock'])
                if kind=='mage':assert view['vitals']['hp']['current']>hp and view['vitals']['mp']['current']<before
                if kind=='goblin':assert view['combat']['stealth_until']>view['combat']['clock']
                if kind=='goblin':
                    deadline=time.monotonic()+6
                    while True:
                        p=view['combat']['player'];e=next(e for e in view['combat']['enemies'] if e['hp']>0)
                        dx=e['x']-p['x'];dy=e['y']-p['y']
                        if (dx*dx+dy*dy)**.5<32:break
                        assert time.monotonic()<deadline,'Dagger must approach melee range'
                        keys=[]
                        if abs(dx)>5:keys.append('KeyD' if dx>0 else 'KeyA')
                        if abs(dy)>5:keys.append('KeyS' if dy>0 else 'KeyW')
                        for key in keys:page.keyboard.down(key)
                        page.wait_for_timeout(140)
                        for key in keys:page.keyboard.up(key)
                        page.wait_for_timeout(100)
                enemy_hp=sum(e['hp'] for e in view['combat']['enemies'])
                aim_enemy();page.mouse.down();attack_until=time.monotonic()+.7
                try:
                    while time.monotonic()<attack_until:
                        aim_enemy();page.wait_for_timeout(max(0,min(50,(attack_until-time.monotonic())*1000)))
                finally:page.mouse.up()
                until(lambda:sum(e['hp'] for e in view['combat']['enemies'])<enemy_hp,seconds=6)
                if kind=='goblin':assert view['combat']['stealth_until']==0
                aim_enemy();hold('KeyQ',250)
                until(lambda:view['combat']['cooldowns']['special']>view['combat']['clock'])
                page.screenshot(path=str(OUT/f'05-{kind}.png'))
                results.append({'class':kind,'primary_damage':True,'special_cooldown':True,'utility':True})
                if kind=='warrior':
                    hold('KeyD',2900)
                    until(lambda:view['combat']['status']=='dead',seconds=40)
                    assert view['vitals']['hp']['current']==0
                    page.screenshot(path=str(OUT/'05-death.png'))
                else:
                    # Dodge/dash can end beside the rock; retreat through the
                    # clear path, not straight through a physical obstacle.
                    if view['combat']['player']['y']<315:
                        page.keyboard.down('KeyS');until(lambda:view['combat']['player']['y']>=320,seconds=8);page.keyboard.up('KeyS')
                    page.keyboard.down('KeyA');until(lambda:view['combat']['player']['x']<130,seconds=12);page.keyboard.up('KeyA')
                page.locator('#combat-return').click()
                until(lambda:view['combat']['status']=='village',seconds=45)
                returned_revision=view['revision']
                if kind=='warrior':assert view['vitals']['hp']['current']==70
                page.locator('#combat-hud').wait_for(state='hidden')
                until(lambda:world['location_id']=='farm' and world['player_travel'] is None and world['revision']>=returned_revision)
                assert world['economy']['balances']['coin_copper']==6
                if kind=='warrior':assert world['player_hp']['current']==70
            assert any(windup) and windup,'Heavy warning must actually have appeared'
            assert not errors,errors
            summary={'chrome':browser.version,'classes':results,'speed_independent':True,'pause_resume':True,'heavy_warning_seen':True,'death_and_actual_return':True,'player_cash_preserved':6,'page_errors':errors,
                     'aim_uses_actual_rendered_camera':True,'maximum_camera_offset_pixels':max(camera_offsets),'primary_attack_hold_ms':700,'damage_timeout_seconds':6}
            (OUT/'05-chrome.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
            print(json.dumps(summary,ensure_ascii=False),flush=True)
            page.remove_listener('response',capture);browser.close()
    finally:server.terminate();server.wait(timeout=10)

if __name__=='__main__':main()
