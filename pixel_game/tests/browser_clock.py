"""QA fixture for historical independent-clock regressions.

The ordinary UI intentionally no longer offers a world-only pause. These older
movement/economy probes still exercise the existing protected time API to freeze
their isolated fixture; actual Esc pause and allocation flows are tested through
the UI in progression_browser_probe.py. No XP, health or resources are injected.
"""
import uuid

def set_world_clock(page,paused):
    result=page.evaluate("""async ({paused,cid})=>{
      const token=document.querySelector('meta[name="carlos-read-token"]').content;
      const r=await fetch('/api/control',{method:'POST',
        headers:{'X-Carlos-Read':token,'Content-Type':'application/json'},
        body:JSON.stringify({action:'time',paused,speed:Number(document.getElementById('time-speed').value),command_id:cid})});
      if(!r.ok)throw Error('QA clock fixture rejected');
      return r.json();
    }""",{'paused':paused,'cid':'qa-clock-'+uuid.uuid4().hex})
    assert result['simulation']['paused']==paused
    page.locator('#refresh-scene').click()
    page.locator('#world-clock-status').filter(has_text='متوقف' if paused else 'جارٍ').wait_for()
    return result
