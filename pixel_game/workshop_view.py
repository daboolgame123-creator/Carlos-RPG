"""Read signed local production terms and the player's own receipts."""
from dataclasses import replace

from carlos_sim.production import MAX_QUANTITY, recipe_inputs


def configure_village_shifts(events):
    """Set the playable village's hours via the existing trusted routine event."""
    hours = {'nora': (4, 12), 'basim': (6, 14)}
    for i, event in enumerate(events):
        if event.event_type == 'NPCRoutineConfigured' and event.data['npc_id'] in hours:
            start, end = hours[event.data['npc_id']]
            events[i] = replace(event, data={
                **event.data, 'work_start': start * 3600, 'work_end': end * 3600,
            })


def local_contracts(state, terms):
    """Enrich only workshop contracts already visible through the player gateway."""
    contracts = []
    for term in terms:
        recipe = state.production_recipes[term['recipe_id']]
        site = recipe['site_id']
        stock = state.resources.get(site, {})
        inputs = [
            {'resource': item, 'required': quantity, 'available': stock.get(item),
             'missing': max(0, quantity - stock[item]) if stock.get(item) is not None else None}
            for item, quantity in recipe_inputs(recipe)
        ]
        tool = recipe['tool_resource']
        reserved = sum(
            job['status'] == 'running' and job['site_id'] == site
            and state.production_recipes[job['recipe_id']]['tool_resource'] == tool
            for job in state.production_jobs.values()
        )
        tools = stock.get(tool)
        product = recipe['output_resource']
        quantity = recipe['output_amount']
        output_stock = stock.get(product)
        blockers = []
        if any(item['missing'] is None or item['missing'] > 0 for item in inputs):
            blockers.append('inputs')
        if tools is None or tools <= reserved:
            blockers.append('tool')
        if output_stock is None or output_stock + quantity > MAX_QUANTITY:
            blockers.append('output')
        if (stock.get('coin_copper') or 0) < term['wage_coin']:
            blockers.append('wage')
        contracts.append({
            **term, 'inputs': inputs, 'tool': {'resource': tool, 'available': tools,
                                             'reserved': reserved},
            'output': {'resource': product, 'quantity': quantity, 'in_stock': output_stock},
            'blockers': blockers,
        })
    return contracts


def own_jobs(state, player_id):
    jobs = []
    for key, job in state.production_jobs.items():
        if job['npc_id'] != player_id:
            continue
        result = None
        if job['status'] == 'completed':
            result = {
                'resource': state.production_recipes[job['recipe_id']]['output_resource'],
                'quantity': job['output_after'] - job['output_before'],
            }
        wage = job.get('work_wage', {})
        jobs.append({
            'job_id': key, 'site_id': job['site_id'], 'recipe_id': job['recipe_id'],
            'status': job['status'], 'start': job['started_at'], 'due': job['due'],
            'wage_paid': wage.get('amount'), 'paid_at': wage.get('paid_at'), 'result': result,
        })
    return jobs[-20:]
