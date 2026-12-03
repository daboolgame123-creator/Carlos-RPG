"""QA fixture for historical independent-clock regressions.

The ordinary UI intentionally no longer offers a world-only pause. These older
movement/economy probes still exercise the existing protected time API to freeze
their isolated fixture; actual Esc pause and allocation flows are tested through
the UI in progression_browser_probe.py. No XP, health or resources are injected.
"""
import uuid
from contextlib import contextmanager


@contextmanager
def settings_controls(page, routes=False):
    """Use the visible settings UI, returning to the prior task panel."""
    settings=page.locator('#settings-dialog')
    already=settings.evaluate('(dialog)=>dialog.open')
    previous=None
    buttons={'economy-dialog':('close-economy','open-economy'),
             'equipment-dialog':('close-equipment','open-equipment'),
             'character-dialog':('close-character','open-character'),
             'skills-dialog':('close-skills','open-skills'),
             'atlas-dialog':('close-atlas','open-atlas'),
             'reputation-dialog':('close-reputation','open-reputation'),
             'news-dialog':('close-news','open-news'),
             'person-dialog':('close-person','inspect-person'),
             'site-dialog':('close-site','interact-site')}
    if not already:
        opened=page.locator('dialog[open]')
        if opened.count():
            previous=opened.first.get_attribute('id')
            assert previous in buttons, 'Unexpected active QA panel: '+str(previous)
            page.locator('#'+buttons[previous][0]).click()
        page.locator('#open-settings').click()
        settings.wait_for(state='visible')
    if routes:
        details=page.locator('#settings-dialog > .settings-panel > .settings-details')
        if not details.evaluate('(node)=>node.open'):
            details.locator(':scope > summary').click()
    try:
        yield
    finally:
        if not already and settings.evaluate('(dialog)=>dialog.open'):
            page.locator('#close-settings').click()
        if previous and page.locator('body').get_attribute('data-screen')=='village':
            page.locator('#'+buttons[previous][1]).click()


def select_world_speed(page, speed):
    with settings_controls(page):
        page.locator('#time-speed').select_option(speed)


def refresh_scene(page):
    with settings_controls(page):
        page.locator('#refresh-scene').click()


def click_route(page, selector):
    with settings_controls(page, routes=True):
        page.locator(selector).click()


def pause_game(page):
    with settings_controls(page):
        page.locator('#pause-button').click()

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
    refresh_scene(page)
    page.locator('#world-clock-status').filter(has_text='متوقف' if paused else 'جارٍ').wait_for(state='attached')
    return result
