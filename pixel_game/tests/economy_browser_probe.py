"""Actual installed Chrome: visible gates, all roads and economic player loop.

Only UI actions mutate the server. Protected snapshots verify the displayed
results; imported geometry guides real keyboard walking, never teleports it.
"""
from pathlib import Path
import json
import subprocess
import sys
import time
import urllib.request
from playwright.sync_api import sync_playwright
from browser_clock import set_world_clock, select_world_speed, click_route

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
            errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
            latest={}
            def capture(response):
                if response.status==200 and any(response.url.endswith(p) for p in ('/api/scene','/api/control')):
                    data=response.json()
                    latest.update(data)
            page.on('response',capture)
            page.goto('http://127.0.0.1:8766/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click()
            assert page.locator('.class-card').count()==4
            page.locator('#enter-village').click()
            def scene():
                page.wait_for_timeout(10) # Dispatch real frontend network events.
                return latest.copy()
            def until(predicate,seconds=50):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    s=scene()
                    if predicate(s):return s
                    page.wait_for_timeout(250)
                raise AssertionError('Engine/UI condition timed out: '+str(scene()))
            def clock(paused):
                result=set_world_clock(page,paused)
                until(lambda s:s['simulation']['paused']==paused)
                return result
            until(lambda s:s.get('location_id')=='market' and not s['simulation']['paused'])
            page.locator('#world-clock-status').filter(has_text='جارٍ').wait_for(state='attached')
            clock(True)
            select_world_speed(page,'60')
            until(lambda s:s['simulation']['speed']==60)
            # A geometric path reaches each visible gate through real keys.
            roads=[]
            def travel(destination,gate=False):
                before=scene();clock(True)
                route=next(r for r in before['exits'] if r['destination']==destination)
                if gate:
                    path=page.evaluate("""async({s,d})=>{const n=await import('/navigation.mjs');
                      const site=s.sites.find(x=>x.id===s.location_id);
                      const gate=n.siteGates(site,s.exits,s.sites).find(x=>x.destination===d);
                      return n.visualPath(site,gate).points;}""",{'s':before,'d':destination})
                    # Consecutive equal directions merge to limit timing drift.
                    segments=[]
                    for a,b in zip(path,path[1:]):
                        dx,dy=b['x']-a['x'],b['y']-a['y']
                        keys=tuple(k for delta,k in [(dx,'KeyD' if dx>0 else 'KeyA'),(dy,'KeyS' if dy>0 else 'KeyW')] if abs(delta)>.01)
                        length=(dx*dx+dy*dy)**.5
                        if segments and segments[-1][0]==keys:segments[-1]=(keys,segments[-1][1]+length)
                        else:segments.append((keys,length))
                    page.locator('#world').focus()
                    for keys,length in segments:
                        for k in keys:page.keyboard.down(k)
                        page.wait_for_timeout(length/82*1000)
                        for k in keys:page.keyboard.up(k)
                    page.locator('#travel-status').filter(has_text='F · السفر إلى').wait_for(state='attached')
                    page.keyboard.press('KeyF')
                else:click_route(page,f'[data-route="{route["route_id"]}"]')
                trip=until(lambda s:s['player_travel'] is not None)['player_travel']
                assert trip['destination']==destination
                clock(False)
                arrived=until(lambda s:s['player_travel'] is None and s['location_id']==destination)
                clock(True)
                page.locator('#engine-location').filter(has_text=arrived['location_name']).wait_for(state='attached')
                assert arrived['time_seconds']>=trip['due']
                roads.append([before['location_id'],destination,'F' if gate else 'button'])
                print('travel',roads[-1],flush=True)
            def panel(tab):
                if not page.locator('#economy-dialog').evaluate('(e)=>e.open'):
                    page.locator('#open-economy').click()
                page.locator(f'[data-economy-tab="{tab}"]').click()
            def close():page.locator('#close-economy').click()
            baseline=scene();assert baseline['economy']['balances']['coin_copper']==6
            cycles=[];stable_draft=False;stable_progress=False
            for i in range(2):
                travel('bakery')
                if i==0:
                    select_world_speed(page,'10')
                    until(lambda s:s['simulation']['speed']==10)
                before=scene()['economy']['balances']['coin_copper']
                panel('work')
                recipe=page.locator('.workshop-card')
                contract=scene()['economy']['contracts'][0]
                grain=contract['inputs'][0]
                assert recipe.get_by_text(f"مطلوب {grain['required']} · في الورشة {grain['available']}").is_visible()
                assert recipe.get_by_text('الأجر المتفق عليه 2 نحاسية',exact=False).is_visible()
                page.wait_for_function("()=>document.querySelector('.workshop-banner img')?.naturalWidth>0")
                if i==0:page.screenshot(path=str(OUT/'crafting-recipe.png'))
                page.locator('[data-recipe="carlos-baker-contract"]').click()
                started=until(lambda s:s['economy']['activity'] is not None)
                assert started['economy']['balances']['coin_copper']==before
                page.locator('#economy-content').filter(has_text='تعمل الآن').wait_for()
                page.screenshot(path=str(OUT/f'04-work-{i+1}.png'))
                close();clock(False)
                if i==0:
                    panel('work')
                    progress=page.locator('[data-work-start] progress')
                    initial_progress=progress.evaluate('(node)=>{window.workProgressNode=node;return node.value;}')
                    page.wait_for_function('(initial)=>window.workProgressNode.value>initial && window.workProgressNode.isConnected',arg=initial_progress)
                    stable_progress=True
                    close()
                paid=until(lambda s:len([j for j in s['economy']['jobs'] if j['wage_paid'] is not None])==i+1)
                clock(True);assert paid['economy']['balances']['coin_copper']==before+2
                if i==0:
                    select_world_speed(page,'60')
                    until(lambda s:s['simulation']['speed']==60)
                panel('work')
                receipt=page.locator('#economy-content .paid').first
                receipt.get_by_text('أجر مدفوع فعليًا: 2 نحاسية').wait_for()
                assert receipt.get_by_text('أُضيف إلى الورشة 1 خبز').is_visible()
                if i==0:page.screenshot(path=str(OUT/'crafting-receipt.png'))
                close()
                travel('market');panel('buy')
                quantity=2 if i==0 else 1
                offer=next(o for o in scene()['economy']['offers'] if o['resource']=='food')
                form=page.locator('form[data-action="buy"]').filter(has=page.locator(f'input[value="{offer["offer_id"]}"]'))
                field=form.locator('[name="quantity"]')
                assert page.locator('.market-vendor').filter(has_text='سلمى').count()==1
                assert 'salma.png' in page.locator('.market-vendor img').get_attribute('src')
                assert page.locator('.market-coins').inner_text()
                if i==0:
                    form.locator('[data-market-step="1"]').click()
                    assert field.input_value()=='2'
                    field.focus()
                    field.evaluate('(node)=>{window.marketDraft=node;}')
                    for _ in range(2):
                        page.wait_for_event('response',predicate=lambda r:r.url.endswith('/api/scene') and r.status==200)
                    assert field.evaluate('(node)=>node===window.marketDraft && document.activeElement===node')
                    stable_draft=True
                    page.screenshot(path=str(OUT/'trade-buy.png'))
                field.fill(str(quantity))
                assert f'{quantity*offer["unit_price"]} نحاسية' in form.locator('output').inner_text()
                cash=scene()['economy']['balances']['coin_copper']
                form.locator('[type="submit"]').click()
                bought=until(lambda s:s['economy']['balances']['coin_copper']==cash-quantity*offer['unit_price'])
                page.locator('#economy-notice').filter(has_text='تم الشراء').wait_for()
                panel('bag');hunger=bought['economy']['needs']['hunger'];food=bought['economy']['balances']['food']
                page.locator('[data-economy-action="eat"][data-resource="food"]').click()
                eaten=until(lambda s:s['economy']['balances']['food']==food-1)
                assert eaten['economy']['needs']['hunger']==max(0,hunger-35)
                page.screenshot(path=str(OUT/f'04-bag-{i+1}.png'))
                cycles.append({'paid':2,'bought':quantity,'price':offer['unit_price'],'hunger_before':hunger,'hunger_after':eaten['economy']['needs']['hunger']})
                close()
            # Publishing an owned quote and cancelling it never pays the player.
            cash=scene()['economy']['balances']['coin_copper']
            panel('sell');page.locator('[name="resource"]').select_option('food')
            page.locator('[aria-label="كمية البيع"]').fill('1');page.locator('[aria-label="سعر البيع"]').fill('1')
            assert 'قيمة العرض 1 نحاسية' in page.locator('form[data-action="sell"] output').inner_text()
            page.locator('form[data-action="sell"] [type="submit"]').click()
            listed=until(lambda s:any(o['status']=='open' for o in s['economy']['sales']))
            assert listed['economy']['balances']['coin_copper']==cash
            page.locator('#economy-content').filter(has_text='معروض 1').wait_for()
            page.screenshot(path=str(OUT/'04-sale.png'))
            page.locator('[data-economy-action="withdraw"]').click()
            until(lambda s:all(o['status']!='open' for o in s['economy']['sales']))
            close();travel('bakery');panel('work')
            assert 'wage' in scene()['economy']['contracts'][0]['blockers']
            assert page.locator('[data-recipe="carlos-baker-contract"]').is_disabled()
            assert page.get_by_text('رصيد الورشة لا يكفي لدفع الأجر.').is_visible()
            close()
            # Explicit automatic routes remain optional. PIXEL-04B's separate
            # browser probe walks every route manually without F or these buttons.
            travel('market')
            for d in ['bakery','farm','well','farm','bakery','market','home','market']:
                travel(d)
            page.screenshot(path=str(OUT/'04-gates.png'))
            # Pause, privacy information and responsive layout remain usable.
            page.locator('#world').focus();page.keyboard.press('Escape')
            page.locator('#resume').wait_for(state='visible');assert scene()['simulation']['paused']
            # Await the UI resume acknowledgement before the separate QA
            # fixture issues its pause; otherwise those two requests can race.
            with page.expect_response(lambda r:r.url.endswith('/api/control') and r.request.method=='POST'
                                      and r.request.post_data_json.get('action')=='time'
                                      and r.request.post_data_json.get('paused') is False) as resumed_ui:
                page.locator('#resume').click()
            assert not resumed_ui.value.json()['simulation']['paused']
            clock(True)
            panel('bag')
            for size in [{'width':1024,'height':768},{'width':390,'height':844}]:
                page.set_viewport_size(size);assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
            page.screenshot(path=str(OUT/'04-narrow.png'))
            panel('buy')
            assert page.evaluate('document.documentElement.scrollWidth===innerWidth')
            page.screenshot(path=str(OUT/'trade-narrow.png'))
            panel('work')
            assert page.locator('.workshop-board').is_visible()
            assert page.locator('#economy-content').evaluate('(node)=>node.scrollWidth<=node.clientWidth')
            page.screenshot(path=str(OUT/'crafting-narrow.png'))
            close()
            page.locator('#sim-time').filter(has_text='ليل').wait_for()
            page.screenshot(path=str(OUT/'crafting-night.png'))
            select_world_speed(page,'3600')
            until(lambda s:s['simulation']['speed']==3600)
            resumed=clock(False)
            assert resumed['simulation']['speed']==3600,'Resume must preserve the selected speed'
            assert page.locator('#time-speed').input_value()=='3600'
            dawn=until(lambda s:14400<=s['time_seconds']<21600,seconds=180)
            assert dawn['simulation']['speed']==3600
            page.locator('#sim-time').filter(has_text='فجر').wait_for()
            page.screenshot(path=str(OUT/'crafting-dawn.png'))
            day=until(lambda s:21600<=s['time_seconds']<72000,seconds=180)
            assert day['simulation']['speed']==3600
            page.locator('#sim-time').filter(has_text='نهار').wait_for()
            page.screenshot(path=str(OUT/'crafting-day.png'))
            assert not errors,errors
            summary={'chrome':browser.version,'roads':roads,'cycles':cycles,'sale_post_no_payment':True,
                     'unfunded_job_disabled':True,'stable_market_draft':stable_draft,'stable_work_progress':stable_progress,
                     'dawn_seconds':dawn['time_seconds'],'day_seconds':day['time_seconds'],
                     'resume_speed':resumed['simulation']['speed'],'dawn_speed':dawn['simulation']['speed'],'day_speed':day['simulation']['speed'],
                     'page_errors':errors,'viewports':3}
            (OUT/'04-chrome.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
            print(json.dumps(summary,ensure_ascii=False),flush=True)
            page.remove_listener('response',capture)
            browser.close()
    finally:
        server.terminate();server.wait(timeout=10)

if __name__=='__main__':main()
