"""Opt-in expense agreements; never reallocate money, goods, wages or prices."""
from dataclasses import replace

from carlos_sim.multi_professional_trade import LOCAL_OFFER_PRICE
from carlos_sim.production import recipe_inputs


def prepare_workshop_expenses_genesis(events):
    prices = {**LOCAL_OFFER_PRICE, 'charcoal': 1}
    template = next(e for e in events if e.event_type == 'LocationCreated')
    roles = {e.data['npc_id']: e.data['role'] for e in events if e.event_type == 'NPCConfigured'}
    workplaces = {e.data['npc_id']: e.data['workplace_id'] for e in events if e.event_type == 'NPCRoutineConfigured'}
    legacy_sites = {site for e in events if e.event_type == 'SupplyCircuitConfigured' for site in e.data['stops']}
    for event in tuple(events):
        if event.event_type != 'ProductionRecipeConfigured':
            continue
        recipe = event.data
        if 'player_worker_id' in recipe or recipe['site_id'] in legacy_sites:
            continue
        items = [item for item,_ in recipe_inputs(recipe)]
        workers = sorted(who for who,role in roles.items()
                         if role == recipe['role'] and workplaces.get(who) == recipe['site_id'])
        if not workers or any(item not in prices for item in items):
            continue
        events.append(replace(template, event_type='WorkshopExpenseAgreementConfigured',
            cause='employer signs bounded real input-cost reimbursement, no opening cash transfer',
            data={'recipe_id':recipe['id'], 'worker_ids':workers,
                  'unit_price_limits':{item:prices[item] for item in items}}))
