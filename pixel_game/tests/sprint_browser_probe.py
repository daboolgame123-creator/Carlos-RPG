"""Installed Chrome sprint acceptance using real keyboard movement input."""
import json
from pathlib import Path
import sys
from threading import Thread
import time

from playwright.sync_api import sync_playwright
from browser_clock import settings_controls

ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'engineering'/'evidence'


def main():
    OUT.mkdir(exist_ok=True)
    sys.path.insert(0,str(ROOT/'pixel_game'))
    from run import GameHTTPServer
    server=GameHTTPServer(('127.0.0.1',0))
    thread=Thread(target=server.serve_forever,daemon=True)
    thread.start()
    origin=f'http://127.0.0.1:{server.server_port}'
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900})
            errors=[]
            page.on('pageerror',lambda error:errors.append(str(error)))
            page.goto(origin+'/')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.locator('#new-game').click()
            page.locator('[data-class="warrior"] button').click()
            page.locator('#enter-village').click()
            page.wait_for_function("()=>document.body.dataset.screen==='village'")
            token=page.locator('meta[name="carlos-read-token"]').get_attribute('content')

            def scene():
                response=page.request.get(origin+'/api/scene',headers={'X-Carlos-Read':token})
                assert response.status==200
                return response.json()

            def wait_scene():
                page.wait_for_timeout(600)
                return scene()

            def press(*keys,milliseconds):
                page.locator('#world').focus()
                for key in keys:page.keyboard.down(key)
                page.wait_for_timeout(milliseconds)
                for key in reversed(keys):page.keyboard.up(key)
                page.wait_for_timeout(180)

            state=scene()
            for _ in range(10):
                if not state['simulation']['paused'] and state['economy']['equipment_configured']:
                    break
                page.wait_for_timeout(600);state=scene()
            assert state['location_id']=='market' and state['simulation']['speed']==60,state
            assert not state['simulation']['paused'],state['simulation']

            # Reach a clear, authored floor lane below the market building and tree.
            page.locator('#world').focus();page.keyboard.down('KeyS')
            lower=state
            for _ in range(10):
                lower=wait_scene()
                pose=lower['movement_view']['locomotion']
                if pose is not None and pose['y']>565:break
            page.keyboard.up('KeyS');page.wait_for_timeout(200)
            lower=scene();pose=lower['movement_view']['locomotion']
            assert pose and 565<pose['y']<624,pose

            # Measure each real movement pulse while the key remains held.
            walk_start=scene()['movement_view']
            page.locator('#world').focus();page.keyboard.down('KeyD')
            page.wait_for_timeout(1200)
            walk_sample=scene()['movement_view']
            page.keyboard.up('KeyD');page.wait_for_timeout(180)
            walk_distance=walk_sample['locomotion']['x']-walk_start['locomotion']['x']
            walk_clock=walk_sample['locomotion']['clock']-walk_start['locomotion']['clock']
            assert walk_distance>0 and walk_clock>0,(walk_distance,walk_clock)

            sprint_start=scene()['movement_view'];st_before=sprint_start['vitals']['st']['current']
            page.locator('#world').focus();page.keyboard.down('Shift');page.keyboard.down('KeyD')
            page.wait_for_timeout(1200)
            sprint_sample=scene()['movement_view']
            page.keyboard.up('KeyD');page.keyboard.up('Shift');page.wait_for_timeout(180)
            sprint_distance=sprint_sample['locomotion']['x']-sprint_start['locomotion']['x']
            sprint_clock=sprint_sample['locomotion']['clock']-sprint_start['locomotion']['clock']
            walk_speed=walk_distance/(walk_clock/1000)
            sprint_speed=sprint_distance/(sprint_clock/1000)
            ratio=sprint_speed/walk_speed
            st_after=sprint_sample['vitals']['st']['current']
            assert sprint_sample['locomotion']['sprinting'],sprint_sample['locomotion']
            assert 1.35<=ratio<=1.55,(walk_speed,sprint_speed,ratio)
            assert st_after<st_before,(st_before,st_after)

            idle_before=scene()['movement_view']['vitals']['st']['current']
            press('Shift',milliseconds=900)
            idle=scene()['movement_view']
            assert idle['vitals']['st']['current']>=idle_before
            assert not idle['locomotion']['sprinting']

            # Sweep a clear lane with real held keys until authoritative ST empties.
            page.locator('#world').focus();page.keyboard.down('Shift')
            exhausted=None
            direction=None
            for _ in range(20):
                current=scene()['movement_view']
                x=current['locomotion']['x']
                direction='KeyA' if x>800 else 'KeyD' if x<200 else ('KeyD' if direction=='KeyA' else 'KeyA')
                page.keyboard.down(direction);page.wait_for_timeout(900)
                current=scene()['movement_view']
                page.keyboard.up(direction)
                if current['vitals']['st']['current']==0:
                    exhausted=current;break
            page.keyboard.up('Shift')
            assert exhausted is not None,'Held Shift movement did not exhaust authoritative ST'

            start_x=exhausted['locomotion']['x']
            empty_direction='KeyA' if start_x>480 else 'KeyD'
            press('Shift',empty_direction,milliseconds=500)
            walking_empty=scene()['movement_view']
            empty_distance=abs(walking_empty['locomotion']['x']-start_x)
            assert 0<empty_distance<85,(start_x,empty_distance)

            recovered=walking_empty
            for _ in range(8):
                page.wait_for_timeout(1000)
                recovered=scene()['movement_view']
                if recovered['vitals']['st']['current']>0:break
            assert recovered['vitals']['st']['current']>0,recovered['vitals']
            final=scene()
            assert final['simulation']['speed']==60
            assert not errors,errors
            assert server.bridge.error is None,server.bridge.error

            def until_scene(predicate,timeout=35):
                end=time.monotonic()+timeout
                while time.monotonic()<end:
                    current=scene()
                    if predicate(current):return current
                    page.wait_for_timeout(100)
                raise AssertionError('Wilderness sprint setup timed out: '+str(scene().get('location_id')))

            def travel_to_farm():
                current=until_scene(lambda value:not value['player_travel']
                                    and not value['navigation']['pending'],45)
                next_site={'market':'bakery','bakery':'farm','home':'market','well':'farm'}
                while current['location_id']!='farm':
                    destination=next_site.get(current['location_id'])
                    assert destination,('No authored route plan to the existing wilderness gate',current)
                    exit=next((road for road in current['exits']
                               if road['destination']==destination),None)
                    assert exit,('Expected route not offered by the arrived site',current['location_id'],destination,current['exits'])
                    selector=f'[data-route="{exit["route_id"]}"]'
                    with settings_controls(page,routes=True):
                        button=page.locator(selector)
                        button.wait_for(state='visible',timeout=8000)
                        page.wait_for_function('(selector)=>{const b=document.querySelector(selector);return b&&!b.disabled}',selector)
                        button.click()
                    current=until_scene(lambda value:value['location_id']==destination
                                        and not value['player_travel'],50)
                return current

            # Confirm sprint remains active in a real encounter as well as village
            # locomotion. The existing two village roads and gate still set arrival.
            until_scene(lambda current:current['movement_view']['vitals']['st']['current']>=12,45)
            travel_to_farm()

            page.evaluate('''()=>{
                const fill=CanvasRenderingContext2D.prototype.fillRect;
                CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
                    if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1){
                        window.drawnVillagePose={x:x+9,y:y-6};
                    }
                    return fill.apply(this,arguments);
                };
            }''')

            def village_axis(key,axis,target,increasing):
                page.locator('#world').focus()
                page.keyboard.down(key)
                try:
                    page.wait_for_function(
                        '([axis,target,increasing])=>{const p=window.drawnVillagePose;'
                        'return p&&(increasing?p[axis]>=target:p[axis]<=target)}',
                        [axis,target,increasing],timeout=10000)
                finally:
                    page.keyboard.up(key)

            # Go below the farm-side trees before turning north along the river.
            village_axis('KeyS','y',575,True)
            village_axis('KeyD','x',856,True)
            village_axis('KeyW','y',325,False)
            village_axis('KeyD','x',921,True)
            page.locator('#enter-combat').wait_for(state='visible',timeout=8000)
            page.locator('#enter-combat').click()

            def character():
                response=page.request.get(origin+'/api/character',headers={'X-Carlos-Read':token})
                assert response.status==200
                return response.json()

            end=time.monotonic()+20
            while time.monotonic()<end:
                wilderness=character()
                if wilderness['combat']['status']=='active':break
                page.wait_for_timeout(120)
            assert wilderness['combat']['status']=='active',wilderness['combat']
            def wilderness_move(sprint):
                before=character();start_x=before['combat']['player']['x']
                if sprint:page.keyboard.down('Shift')
                page.keyboard.down('KeyD');page.wait_for_timeout(800);page.keyboard.up('KeyD')
                if sprint:page.keyboard.up('Shift')
                page.wait_for_timeout(120);after=character()
                assert after['combat']['status']=='active'
                return start_x,after['combat']['player']['x'],before['vitals']['st']['current'],after['vitals']['st']['current']
            walk_start,walk_end,_,_=wilderness_move(False)
            sprint_start,sprint_end,arena_st_before,arena_st_after=wilderness_move(True)
            arena_walk=walk_end-walk_start;arena_sprint=sprint_end-sprint_start
            arena_ratio=arena_sprint/arena_walk if arena_walk>0 else 0
            assert arena_walk>0 and 1.25<=arena_ratio<=1.65,(arena_walk,arena_sprint,arena_ratio)
            assert arena_st_after<arena_st_before,(arena_st_before,arena_st_after)
            assert wilderness['simulation']['speed']==60
            assert not errors,errors
            assert server.bridge.error is None,server.bridge.error
            page.screenshot(path=str(OUT/'PIXEL_WORLD_01B_SPRINT.png'))
            result={'chrome':browser.version,'class':'warrior','world_speed':final['simulation']['speed'],
                    'walk_distance_px':round(walk_distance,2),'walk_clock_ms':walk_clock,
                    'walk_speed_px_s':round(walk_speed,2),'sprint_distance_px':round(sprint_distance,2),
                    'sprint_clock_ms':sprint_clock,'sprint_speed_px_s':round(sprint_speed,2),
                    'sprint_ratio':round(ratio,3),'st_before_sprint':st_before,'st_after_sprint':st_after,
                    'idle_shift_spent_nothing':True,'exhausted_by_real_movement':True,
                    'walked_at_empty_stamina_px':round(empty_distance,2),
                    'stamina_regenerated':recovered['vitals']['st']['current'],
                    'wilderness_walk_distance_px':round(arena_walk,2),
                    'wilderness_sprint_distance_px':round(arena_sprint,2),
                    'wilderness_sprint_ratio':round(arena_ratio,3),
                    'wilderness_stamina_before':arena_st_before,'wilderness_stamina_after':arena_st_after,
                    'wilderness_uses_existing_gate':True,'world_clock_speed_unchanged':60,'page_errors':errors}
            (OUT/'PIXEL_WORLD_01B_SPRINT.json').write_text(
                json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
            print(json.dumps(result,ensure_ascii=False),flush=True)
            browser.close()
    finally:
        server.shutdown();thread.join(timeout=10);server.server_close()


if __name__=='__main__':main()
