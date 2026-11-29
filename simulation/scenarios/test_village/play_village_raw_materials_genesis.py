"""01AA: existing resource workers can start their own finite paid jobs."""
from dataclasses import replace

from play_village_flax_genesis import prepare_career_flax_genesis, FLAX_COPPER
from play_village_woodcutter_genesis import WOOD_RECIPE
from play_village_industry_genesis import MINE_RECIPE
from play_village_economic_genesis import CASH

NPC_WOOD = 'npc-finite-timber'
NPC_ORE = 'npc-finite-iron-ore'


def prepare_career_raw_materials_genesis(events):
    """Same 01W materials and budgets, with two additional eligible contracts.

    Existing named player contracts remain. These are competing uses of the
    same finite physical resources, never separate allocations or guarantees
    that both workers can receive the same wage.
    """
    result = list(events)
    prepare_career_flax_genesis(result)
    cause = 'trusted opt-in 01AA existing workers and finite raw-material contracts'
    for player_recipe, npc_recipe in ((WOOD_RECIPE, NPC_WOOD),
                                      (MINE_RECIPE, NPC_ORE)):
        original, = [e for e in result
                     if e.event_type == 'ProductionRecipeConfigured'
                     and e.data['id'] == player_recipe]
        terms = dict(original.data)
        if terms.pop('player_worker_id') != 'carlos' or terms.get('wage_coin') != 2:
            raise ValueError('unexpected original resource extraction contract')
        terms['id'] = npc_recipe
        result.append(replace(original, data=terms, cause=cause))
    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('raw materials profile must preserve opening copper')
    events[:] = result
