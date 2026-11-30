"""01AD: finite purchased hoe kit, installation, planting and grain harvest."""
from dataclasses import replace

from play_village_toolmaker_autonomy_genesis import prepare_career_toolmaker_autonomy_genesis
from play_village_farm_carpentry_genesis import (
    FIELD as EAST_FIELD, PLANT_RECIPE as EAST_PLANT, HARVEST_RECIPE as EAST_HARVEST,
)
from play_village_river_genesis import RIVER, PLAYER_RECIPE as RIVER_PLAYER
from play_village_ridge_farm_genesis import FIELD, KIT, INSTALL, PLANT, HARVEST
from play_village_bakery_region_genesis import FARMER
from play_village_economic_genesis import CASH
from play_village_flax_genesis import FLAX_COPPER

NPC_INSTALL = 'safiya-install-hoe'
NPC_PLANT = 'safiya-plant-grain'
NPC_HARVEST = 'safiya-harvest-grain'
FARM_SHIFT_START = 7200


def prepare_career_farm_autonomy_genesis(events):
    """Same physical assets and 60 coins; separate time-zero career allocation."""
    result = list(events)
    prepare_career_toolmaker_autonomy_genesis(result)
    cause = 'trusted opt-in 01AD finite farm capital and independent crop shift'

    def update_cash(owner, expected, new):
        i, = [i for i, e in enumerate(result) if e.event_type == 'ResourceChanged'
              and e.data['owner_id'] == owner and e.data['resource'] == CASH]
        old = result[i]
        if (old.data['current'] != expected or old.data['previous'] is not None
                or old.data['source'] != 'initialization'):
            raise ValueError('unexpected opening farm capital')
        result[i] = replace(old, cause=cause, data={**old.data, 'current': new})
        return old

    # Move only opening capital, not money after simulation starts.
    # The east field's two remaining coins become the farmer's purchase wallet.
    # Two of the three river coins (the old player-only opening allowance)
    # fund the missing farm payroll. Rami's first signed coin stays in place.
    update_cash(EAST_FIELD, 2, 0)
    update_cash(RIVER, 3, 1)
    update_cash(FIELD, 1, 3)
    template = update_cash(FARMER, 0, 2)

    # The reducer requires each named player contract's full wage at signing.
    # The donor field has no assigned worker in this profile; preserve its
    # unique planting and harvest recipes as inactive NPC opportunities,
    # without advertising unfunded named player contracts. Rami's existing
    # fishing recipe remains; withdraw the separate unfunded player contract.
    for recipe_id in (EAST_PLANT, EAST_HARVEST):
        i, = [i for i, e in enumerate(result)
              if e.event_type == 'ProductionRecipeConfigured' and e.data['id'] == recipe_id]
        old = result[i]
        terms = dict(old.data)
        if (terms.pop('player_worker_id') != 'carlos'
                or terms['site_id'] != EAST_FIELD or terms['wage_coin'] != 2):
            raise ValueError('unexpected east field contract')
        result[i] = replace(old, cause=cause, data=terms)
    i, = [i for i, e in enumerate(result)
          if e.event_type == 'ProductionRecipeConfigured' and e.data['id'] == RIVER_PLAYER]
    old = result[i]
    if (old.data.get('player_worker_id') != 'carlos'
            or old.data['site_id'] != RIVER or old.data['wage_coin'] != 2):
        raise ValueError('unexpected named river contract')
    result.pop(i)
    if any(e.event_type == 'ResourceChanged' and e.data['owner_id'] == FARMER
           and e.data['resource'] == KIT for e in result):
        raise ValueError('unexpected personal tool inventory')
    result.append(replace(template, cause=cause, data={
        'owner_id': FARMER, 'resource': KIT, 'previous': None,
        'current': 0, 'source': 'initialization'}))

    # A later real farm shift allows the earlier manufacturing shift to put
    # the tool on the market. It does not read a future completion or create
    # a guaranteed sale; the farmer may still fail to procure the item.
    i, = [i for i, e in enumerate(result) if e.event_type == 'NPCRoutineConfigured'
          and e.data['npc_id'] == FARMER]
    old = result[i]
    if old.data['workplace_id'] != FIELD or old.data['work_start'] != 0 or old.data['work_end'] != 20000:
        raise ValueError('unexpected previous farmer routine')
    result[i] = replace(old, cause=cause, data={**old.data, 'work_start': FARM_SHIFT_START})

    # The farm reducer requires a unique seed->seedling recipe at bootstrap.
    # Replace the three existing named contracts in place instead of adding
    # duplicates. This optional profile dedicates this field to its NPC.
    # Earlier profiles retain their player contracts and budgets.
    for player_recipe, npc_recipe in ((INSTALL, NPC_INSTALL), (PLANT, NPC_PLANT),
                                      (HARVEST, NPC_HARVEST)):
        i, = [i for i, e in enumerate(result) if e.event_type == 'ProductionRecipeConfigured'
              and e.data['id'] == player_recipe]
        old = result[i]
        terms = dict(old.data)
        if (terms.pop('player_worker_id') != 'carlos' or terms['site_id'] != FIELD
                or terms['role'] != 'farmer' or terms.get('wage_coin') != 1):
            raise ValueError('unexpected original field contract')
        terms['id'] = npc_recipe
        result[i] = replace(old, cause=cause, data=terms)

    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('farm autonomy must preserve opening copper')
    events[:] = result
