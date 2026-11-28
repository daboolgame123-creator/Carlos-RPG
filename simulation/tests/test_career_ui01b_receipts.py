"""Receipt projection and native work control unit tests."""
from copy import deepcopy
from types import SimpleNamespace
from shlex import split
from html import escape
from pathlib import Path
import sys

from carlos_sim.player_work_scene import work_wait_details
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scenarios" / "test_village"))
from play_village_work_panel import render_work_contracts, work_wait_notice


def job(who='carlos', status='running', paid=False, due=90):
    value = dict(npc_id=who, site_id='bakery', recipe_id='baker', status=status,
                 due=due, finished_at=due if status == 'completed' else None,
                 input_before=5, input_after=4)
    if paid:
        value['work_wage'] = dict(amount=2, paid_at=100, site_before=10, site_after=8,
                                  worker_id=who, worker_before=3, worker_after=5)
    return value


def state(time, **jobs):
    return SimpleNamespace(time=time, production_jobs=jobs, resources={'carlos': {'coin_copper': 10}})


def test_idle_legacy_unchanged():
    assert work_wait_details(state(0), state(10), 'carlos') == {}
    assert work_wait_notice({}) == ''


def test_partial_work_does_not_report_payment():
    a, b = state(0, own=job()), state(89, own=job())
    b.resources['carlos']['coin_copper'] = 999
    details = work_wait_details(a, b, 'carlos')
    assert details == {'work_remaining_seconds': 1}
    assert '1 ثانية' in work_wait_notice(details)
    assert 'استلم' not in work_wait_notice(details)


def test_completed_unpaid_then_later_receipt():
    a, b = state(89, own=job()), state(90, own=job(status='completed'))
    c = state(100, own=job(status='completed', paid=True))
    details = work_wait_details(a, b, 'carlos')
    assert details == {'work_updates': ({'kind':'completed','job_id':'own','recipe_id':'baker', 'at':90,'wage_recorded':False},)}
    assert 'لم يُسجّل دفع أجر' in work_wait_notice(details)
    assert 'استلم' not in work_wait_notice(details)
    details = work_wait_details(b, c, 'carlos')
    assert details == {'work_updates': ({'kind':'paid','job_id':'own','recipe_id':'baker','at':100,'amount':2},)}
    assert 'استلم كارلوس أجرًا فعليًا: 2 نحاس' in work_wait_notice(details)
    assert 'اكتمل' not in work_wait_notice(details)
    assert work_wait_details(c, state(120, own=job(status='completed', paid=True)), 'carlos') == {}


def test_completion_and_payment_same_wait_no_private_balances():
    a, b = state(89, own=job()), state(100, own=job(status='completed', paid=True))
    original = deepcopy(vars(b))
    details = work_wait_details(a, b, 'carlos')
    assert [r['kind'] for r in details['work_updates']] == ['completed','paid']
    assert 'site_before' not in str(details) and 'worker_before' not in str(details)
    assert 'لم يُسجّل' not in work_wait_notice(details)
    assert vars(b) == original


def test_no_other_workers_or_newly_invented_own_jobs():
    a = state(89, npc=job(who='basim'), other=job(who='other-player'))
    b = state(100, npc=job(who='basim',status='completed',paid=True),
              other=job(who='other-player',status='completed',paid=True),
              new=job(status='completed',paid=True))
    assert work_wait_details(a,b,'carlos') == {}


def test_multiple_receipts_in_stable_chronological_order():
    a = state(89, z=job(), a=job(status='completed',due=60))
    b = state(100, z=job(status='completed',paid=True), a=job(status='completed',due=60,paid=True))
    details = work_wait_details(a,b,'carlos')
    assert [(r['kind'],r['job_id']) for r in details['work_updates']] == [('completed','z'),('paid','a'),('paid','z')]


def contract(recipe_id='baker'):
    return dict(recipe_id=recipe_id, role='baker',duration_seconds=90,wage_coin=2)


def test_work_button_uses_exact_quoted_id_and_trusted_builder():
    calls=[]
    def button(cmd,label):
        calls.append((split(cmd),label))
        return f'<form action="/act" method="post"><input name="command" value="{escape(cmd,quote=True)}"><button>{escape(label)}</button></form>'
    recipe="contract with 'quote' <tag>"
    html=render_work_contracts({'work_contracts':(contract(recipe),)},work_button=button)
    assert calls == [(['اعمل',recipe],'ابدأ العمل: خباز')]
    assert html.count('<form') == 1 and '<tag>' not in html


def test_no_work_button_while_any_activity_running():
    def forbidden(*args):
        raise AssertionError('busy player must not get work form')
    for kind in ('working','resting','foraging'):
        html=render_work_contracts({'work_contracts':(contract(),),'activity':{'kind':kind}},work_button=forbidden)
        assert '<button' not in html and 'خباز' in html
    assert render_work_contracts({},work_button=forbidden)==''
