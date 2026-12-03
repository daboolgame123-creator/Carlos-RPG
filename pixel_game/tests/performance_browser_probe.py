"""Real Chrome timing on the same host; actual keys, road and combat events."""
import argparse
from http.server import HTTPServer
import json
from pathlib import Path
import statistics
import sys
from threading import Thread
import time

from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from run import GameHTTPServer,GameHandler
from engine_bridge import EngineReadSession,WORLD


class ProbeServer(GameHTTPServer):
    def serve_forever(self,poll_interval=.1):
        self.bridge=EngineReadSession(economic_play=True)
        try:
            self.bridge.control(dict(action='walk',site_id='farm',command_id='perf-farm'))
            self.bridge.advance(100)  # Existing two roads, their full due times.
            for owner,name in ((self.bridge,'pump'),(self.bridge.combat,'pump')):
                original=getattr(owner,name)
                def timed(*args,_fn=original,_name=type(owner).__name__,**kw):
                    begin=time.perf_counter()
                    try:return _fn(*args,**kw)
                    finally:self.operations.append({'operation':_name,'ms':(time.perf_counter()-begin)*1000})
                setattr(owner,name,timed)
            self.ready=True
            HTTPServer.serve_forever(self,poll_interval)
        finally:self.bridge.close();self.bridge=None


class TimedHandler(GameHandler):
    def handle_one_request(self):
        begin=time.perf_counter();self.command=None
        try:return super().handle_one_request()
        finally:self.server.operations.append({'operation':self.command or 'idle-socket','ms':(time.perf_counter()-begin)*1000})


def main():
    parser=argparse.ArgumentParser();parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args()
    server=ProbeServer(('127.0.0.1',0),TimedHandler);server.operations=[]
    thread=Thread(target=server.serve_forever,daemon=True);thread.start()
    try:
        limit=time.monotonic()+60
        while not getattr(server,'ready',False):
            assert thread.is_alive() and time.monotonic()<limit
            time.sleep(.05)
        with sync_playwright() as pw:
            browser=pw.chromium.launch(channel='chrome',headless=True)
            page=browser.new_page(viewport={'width':1440,'height':900});latest={};errors=[]
            page.on('pageerror',lambda error:errors.append(str(error)))
            def capture(response):
                if response.status==200 and any(response.url.endswith(p) for p in ('/api/scene','/api/control','/api/combat/input')):
                    value=response.json()
                    if 'combat_view' in value:latest.update(value['combat_view'])
                    elif 'combat' in value:latest.update(value)
            page.on('response',capture)
            page.add_init_script('''(()=>{
              window.__perf={network:[],raf:[],draw:[],long:[],enabled:false};
              const original=window.fetch;
              window.fetch=async(...args)=>{
                const begin=performance.now(),response=await original(...args);
                response.clone().arrayBuffer().then(body=>{
                  window.__perf.network.push({path:String(args[0]),ms:performance.now()-begin,bytes:body.byteLength,status:response.status});
                });return response;
              };
              let last;function frame(now){if(window.__perf.enabled&&last)window.__perf.raf.push(now-last);last=now;requestAnimationFrame(frame)}requestAnimationFrame(frame);
              new PerformanceObserver(list=>{if(window.__perf.enabled)window.__perf.long.push(...list.getEntries().map(e=>e.duration))}).observe({type:'longtask',buffered:false});
              const fill=CanvasRenderingContext2D.prototype.fillRect;
              CanvasRenderingContext2D.prototype.fillRect=function(x,y,w,h){
                if(this.canvas.id==='world'&&this.fillStyle==='#d5c484'&&w===18&&h===1)window.__avatar={x:x+9,y:y-6};
                return fill.call(this,x,y,w,h);
              };
            })()''')
            page.goto(f'http://127.0.0.1:{server.server_port}')
            page.wait_for_function("()=>typeof document.getElementById('new-game').onclick==='function'")
            page.evaluate('''async()=>{
              const {CombatUI}=await import('/combat.mjs'),draw=CombatUI.prototype.draw;
              CombatUI.prototype.draw=function(now){const start=performance.now();try{return draw.call(this,now)}finally{if(window.__perf.enabled)window.__perf.draw.push(performance.now()-start)}};
            }''')
            page.locator('#new-game').click();page.locator('#enter-village').click()
            def until(predicate,seconds=45):
                deadline=time.monotonic()+seconds
                while time.monotonic()<deadline:
                    if predicate():return
                    page.wait_for_timeout(80)
                raise AssertionError('Performance probe condition failed: '+str(latest.get('combat')))
            until(lambda:bool(latest.get('gear')))
            def axis(key,axis,target,positive):
                page.locator('#world').focus();page.keyboard.down(key)
                try:until(lambda:(page.evaluate('window.__avatar')[axis]>=target if positive else page.evaluate('window.__avatar')[axis]<=target),15)
                finally:page.keyboard.up(key)
            axis('KeyD','x',800,True);axis('KeyW','y',320,False);axis('KeyD','x',925,True)
            page.locator('#enter-combat').wait_for(state='visible')
            begin=time.perf_counter();page.locator('#enter-combat').click()
            until(lambda:bool(latest.get('traveling')))
            travel_ack_ms=(time.perf_counter()-begin)*1000
            until(lambda:latest.get('combat',{}).get('status')=='active')
            enter_ms=(time.perf_counter()-begin)*1000
            page.evaluate('()=>{window.__perf.enabled=true;window.__perf.network=[]}')
            before_clock=latest['combat']['clock'];start=time.perf_counter()
            page.locator('#world').focus();page.keyboard.down('KeyD')
            until(lambda:latest['combat']['player']['x']>=350,20);page.keyboard.up('KeyD')
            box=page.locator('#world').bounding_box();page.mouse.move(box['x']+box['width']*.72,box['y']+box['height']*.47)
            page.mouse.down();page.wait_for_timeout(5000);page.mouse.up();page.wait_for_timeout(500)
            elapsed=time.perf_counter()-start;clock_advanced=latest['combat']['clock']-before_clock
            data=page.evaluate('()=>{window.__perf.enabled=false;return window.__perf}')
            def summary(values):
                ordered=sorted(values)
                return {'count':len(values),'median_ms':statistics.median(values) if values else None,
                        'p95_ms':ordered[min(len(ordered)-1,int(len(ordered)*.95))] if ordered else None,
                        'max_ms':max(values) if values else None}
            inputs=[n for n in data['network'] if n['path'].endswith('/api/combat/input')]
            result={'chrome':browser.version,'python':sys.version,'viewport':[1440,900],
                    'travel_ack_ms':travel_ack_ms,'enter_active_ms':enter_ms,
                    'combat_wall_seconds':elapsed,'combat_clock_ms':clock_advanced,
                    'combat_clock_per_wall_second':clock_advanced/elapsed,
                    'input_response':summary([n['ms'] for n in inputs]),
                    'input_bytes':{'median':statistics.median(n['bytes'] for n in inputs),'total':sum(n['bytes'] for n in inputs)},
                    'raf':summary(data['raf']),'draw':summary(data['draw']),
                    'raf_over50ms':sum(n>50 for n in data['raf']),'long_tasks':summary(data['long']),
                    'network':data['network'],'player_x':latest['combat']['player']['x'],'errors':errors,
                    'server_slow_operations':[item for item in server.operations if item['ms']>=100]}
            assert not errors,errors
            args.output.parent.mkdir(parents=True,exist_ok=True)
            args.output.write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
            print(json.dumps({k:v for k,v in result.items() if k!='network'},ensure_ascii=True),flush=True)
            page.remove_listener('response',capture)
            browser.close()
    finally:server.shutdown();thread.join(timeout=15);server.server_close()


if __name__=='__main__':main()
