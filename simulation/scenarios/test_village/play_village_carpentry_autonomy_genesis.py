"""01AB: existing carpenter, existing workshop timber and shared payroll."""
from dataclasses import replace

from play_village_raw_materials_genesis import prepare_career_raw_materials_genesis
from play_village_farm_carpentry_genesis import CARPENTRY_RECIPE
from play_village_flax_genesis import FLAX_COPPER
from play_village_economic_genesis import CASH

NPC_PLANKS = 'yusuf-cut-planks'


def prepare_career_carpentry_autonomy_genesis(events):
    result = list(events)
    prepare_career_raw_materials_genesis(result)
    original, = [e for e in result if e.event_type == 'ProductionRecipeConfigured'
                 and e.data['id'] == CARPENTRY_RECIPE]
    terms = dict(original.data)
    if (terms.pop('player_worker_id') != 'carlos' or terms.get('wage_coin') != 2
            or terms.get('output_amount') != 2):
        raise ValueError('unexpected original carpentry contract')
    terms['id'] = NPC_PLANKS
    result.append(replace(original, cause='trusted opt-in 01AB independent carpenter',
                          data=terms))
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('carpentry autonomy must preserve opening copper')
    events[:] = result
