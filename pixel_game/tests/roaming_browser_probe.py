"""Chrome acceptance: real manual keys across the village, no F/route buttons.

QA observes coordinates passed to the existing avatar draw call. It never sets
player/engine state, replaces responses, or teleports a test character.
"""
from pathlib import Path
import json
import math
import subprocess
import sys
import time
import urllib.request
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'artifacts'

def main():
    OUT.mkdir(exist_ok=True)
    server=subprocess.Popen([sys.executable,str(ROOT/'run.py'),'--no-browser','--port','8766'],stdout=subprocess.PIPE)
    try:
        for _ in range(100):
            try:urllib.request.urlopen('http://127.0.0.1:8766/',timeout=1).close();break
            except OSError:time.sleep(.1)
        else:raise RuntimeError('Local server did not start')
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            page.add_init_script("""(()=>{const fill=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
                if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)
                  window.__drawnAvatar={x:x+9,y:y-6};
                return fill.call(this,x,y,w,h);
              };})()""")
            errors=[];latest={};commands=[]
            page.on('pageerror',lambda e:errors.append(str(e)))
            def response(r):
                if r.status==200 and any(r.url.endswith(p) for p in ('/api/scene','/api/control')):
                    data=r.json();latest.update(data)
            page.on('response',response)
            page.on('request',lambda r:commands.append(r.post_data_json) if r.url.endswith('/api/control') else None)
            page.goto('http://127.0.0.1:8766/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click();page.locator('#enter-village').click()
            def scene():page.wait_for_timeout(20);return latest.copy()
            def until(predicate,seconds=60):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    s=scene()
                    if predicate(s):return s
                    page.wait_for_timeout(200)
                page.screenshot(path=str(OUT/'04b-failure.png'))
                raise AssertionError('Timed out: '+str(latest))
            def pose():return page.evaluate('window.__drawnAvatar')
            def clock(paused):
                if scene()['simulation']['paused']!=paused:
                    page.locator('#clock-toggle').filter(has_text='إيقاف' if paused else 'استئناف').click()
                until(lambda s:s['simulation']['paused']==paused)
                page.locator('#clock-toggle').filter(has_text='استئناف' if paused else 'إيقاف').wait_for()
            def hold(key,milliseconds):
                page.locator('#world').focus();page.keyboard.down(key)
                page.wait_for_timeout(milliseconds);page.keyboard.up(key);page.wait_for_timeout(50)
            def walk_to(target):
                start=pose()
                points=page.evaluate("""async({a,b})=>{
                  const n=await import('/navigation.mjs'),c=await import('/core.mjs');
                  const raw=n.visualPath(a,b)?.points;if(!raw)return null;
                  // Draw telemetry is pixel rounded. Keep keyboard waypoints
                  // a few pixels away from solid edges rather than hugging them.
                  const points=raw.map((p,i)=>{if(i===0||c.canStand(p.x,p.y,10))return p;
                    return [-4,0,4].flatMap(dx=>[-4,0,4].map(dy=>({x:p.x+dx,y:p.y+dy})))
                      .filter(q=>c.canStand(q.x,q.y,10)).sort((q,r)=>Math.hypot(q.x-p.x,q.y-p.y)-Math.hypot(r.x-p.x,r.y-p.y))[0]??p;});
                  return points.slice(1).every((p,i)=>n.clearSegment(points[i],p))?points:null;
                }""",{'a':start,'b':target})
                assert points,'Real collision-safe route required'
                # Compress collinear waypoints; feedback reads actual rendered
                # position so slow frames cannot make timed keys skip a turn.
                waypoints=[]
                for i in range(1,len(points)-1):
                    a,b,c=points[i-1:i+2]
                    if (b['x']-a['x'])*(c['y']-b['y'])!=(b['y']-a['y'])*(c['x']-b['x']):waypoints.append(b)
                waypoints.append(points[-1])
                for end in waypoints:
                    deadline=time.monotonic()+12
                    while True:
                        current=pose();dx=end['x']-current['x'];dy=end['y']-current['y']
                        if math.hypot(dx,dy)<=3:break
                        assert time.monotonic()<deadline,('Keyboard path blocked',current,end)
                        if abs(dx)>2 and abs(dy)>2:
                            # Follow the verified diagonal around a corner;
                            # walking X first can correctly hit a solid tree.
                            keys=['KeyD' if dx>0 else 'KeyA','KeyS' if dy>0 else 'KeyW']
                            page.locator('#world').focus()
                            for key in keys:page.keyboard.down(key)
                            page.wait_for_timeout(min(250,max(20,(min(abs(dx),abs(dy))-1)*math.sqrt(2)/82*1000)))
                            for key in keys:page.keyboard.up(key)
                            page.wait_for_timeout(50)
                        else:
                            delta=dx if abs(dx)>=abs(dy) else dy
                            key=('KeyD' if dx>0 else 'KeyA') if abs(dx)>=abs(dy) else ('KeyS' if dy>0 else 'KeyW')
                            hold(key,min(250,max(20,(abs(delta)-1)/82*1000)))
                assert math.hypot(pose()['x']-target['x'],pose()['y']-target['y'])<=4
            until(lambda s:s.get('location_id')=='market' and not s['simulation']['paused'])
            page.locator('#clock-toggle').filter(has_text='إيقاف').wait_for();clock(True)
            page.locator('#time-speed').select_option('60');until(lambda s:s['simulation']['speed']==60)
            # Walk physically from market to well while the real engine is paused.
            # Then exceed BOTH old well radii (28/76) with no F/button/teleport.
            walk_to({'x':480,'y':350});walk_to({'x':610,'y':350})
            pending=until(lambda s:s.get('navigation',{}).get('target_id')=='well')
            assert pending['navigation']['pending'] and pending['player_travel']['destination']=='bakery'
            assert pending['time_seconds']<pending['player_travel']['due']
            assert pending['people']==[] and pending['economy']['offers']==[] and pending['economy']['contracts']==[]
            page.locator('#map-location').filter(has_text='البئر').wait_for()
            if '--reload-only' in sys.argv:
                count=sum(c['action']=='walk' for c in commands)
                page.reload();page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
                page.locator('#new-game').click();page.locator('#enter-village').click()
                until(lambda s:not s['simulation']['paused'])
                page.wait_for_timeout(1600);clock(True)
                assert scene()['navigation']['target_id']=='well','Reload must preserve the last human destination'
                assert sum(c['action']=='walk' for c in commands)==count,'Reload must not invent a walking instruction'
                summary={'reload_preserved_manual_target':True,'new_walk_requests_after_reload':0}
                (OUT/'04b-reload.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
                print(json.dumps(summary),flush=True)
                page.remove_listener('response',response);browser.close();return
            position=pose();stopped=pending['time_seconds'];revision=pending['revision']
            # Even an explicit hostile request cannot work from visual proximity.
            rejected=page.evaluate("""async()=>{const t=document.querySelector('meta[name=carlos-read-token]').content;
              return(await fetch('/api/control',{method:'POST',headers:{'X-Carlos-Read':t,'Content-Type':'application/json'},
              body:JSON.stringify({action:'work',recipe_id:'carlos-baker-contract',command_id:'probe-remote-work'})})).status;}""")
            assert rejected in (400,409)
            page.wait_for_timeout(600);assert scene()['time_seconds']==stopped and scene()['revision']==revision
            page.screenshot(path=str(OUT/'04b-paused-free-well.png'))
            clock(False)
            arrived=until(lambda s:s['location_id']=='well' and not s['navigation']['pending'])
            assert arrived['time_seconds']>=stopped+150
            clock(True)
            assert math.hypot(pose()['x']-position['x'],pose()['y']-position['y'])<=1,'Engine arrival must not snap a manual avatar'
            page.screenshot(path=str(OUT/'04b-no-snap.png'))
            # Every existing road in both directions, entirely through keys.
            roads=[];previous='well';clock(False)
            for destination in ['farm','bakery','market','home','market','bakery','farm','well']:
                site=next(s for s in scene()['sites'] if s['id']==destination)
                walk_to({'x':site['x']+12,'y':site['y']+8})
                until(lambda s:s['location_id']==destination and not s['navigation']['pending'])
                page.locator('#map-location').filter(has_text=site['name']).wait_for()
                roads.append([previous,destination]);previous=destination
                print('manual',roads[-1],flush=True)
                if destination=='bakery':
                    hold('KeyW',600);blocked=pose();hold('KeyW',300)
                    assert blocked==pose() and pose()['y']>=216,'Actual bakery wall must still collide'
                if destination=='farm':
                    walk_to({'x':845,'y':582})
                    assert math.hypot(pose()['x']-700,pose()['y']-546)>100
                    count=len(commands);hold('KeyD',1200);blocked=pose();hold('KeyD',300)
                    assert blocked==pose() and pose()['x']<=872,'Actual water bank must still collide'
                    assert len(commands)==count,'Movement within one region must not emit steps'
                    page.screenshot(path=str(OUT/'04b-farm-water.png'))
            manual_commands=commands.copy()
            assert not any(c['action']=='travel' for c in manual_commands),'Manual acceptance must never use F/route buttons'
            walking=[c for c in manual_commands if c['action']=='walk']
            assert 8<=len(walking)<=35,len(walking)
            # Optional automatic travel still uses a real journey and due arrival.
            page.locator('[data-route="well-farm"]').click()
            trip=until(lambda s:s['player_travel'] is not None)['player_travel']
            assert scene()['navigation']['mode']=='auto'
            until(lambda s:s['location_id']=='farm' and s['player_travel'] is None)
            assert scene()['time_seconds']>=trip['due']
            clock(True);p=pose();assert math.hypot(p['x']-700,p['y']-546)<=2
            # Manual takeover does not cancel or shorten an automatic journey.
            page.locator('[data-route="farm-bakery"]').click()
            trip=until(lambda s:s['player_travel'] is not None)['player_travel']
            hold('KeyD',150);taken=pose()
            until(lambda s:s['navigation']['mode']=='manual')
            assert scene()['player_travel']['due']==trip['due']
            clock(False);until(lambda s:s['location_id']=='farm' and not s['navigation']['pending'])
            clock(True);assert math.hypot(pose()['x']-taken['x'],pose()['y']-taken['y'])<=1
            for size in [{'width':1024,'height':768},{'width':390,'height':844}]:
                page.set_viewport_size(size);assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
            page.screenshot(path=str(OUT/'04b-narrow.png'))
            assert not errors,errors
            summary={'chrome':browser.version,'manual_roads':roads,'manual_walk_requests':len(walking),
                     'manual_auto_travel_requests':0,'paused_free_movement':True,'no_arrival_snap':True,
                     'remote_work_rejected':rejected,'real_building_water_collisions':True,
                     'automatic_travel_and_manual_takeover':True,'page_errors':errors}
            (OUT/'04b-chrome.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
            print(json.dumps(summary,ensure_ascii=False),flush=True)
            page.remove_listener('response',response);browser.close()
    finally:server.terminate();server.wait(timeout=10)

if __name__=='__main__':main()
