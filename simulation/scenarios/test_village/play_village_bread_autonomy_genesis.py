"""01AE: independently purchased harvested grain becomes real regional bread."""
from dataclasses import replace

from play_village_farm_autonomy_genesis import prepare_career_farm_autonomy_genesis
from play_village_career_genesis import CAREER_RECIPE
from play_village_bakery_region_genesis import BAKER, BAKERY
from play_village_economic_genesis import CASH
from play_village_flax_genesis import FLAX_COPPER

BAKER_SHIFT_START = 8400


def prepare_career_bread_autonomy_genesis(events):
    """A separate finite opening-budget choice, not a new runtime transfer.

    Redeploy the old named-player baking payroll to Fahad's procurement
    wallet. The original bakery keeps its physical grain/ovens, ordinary
    NPC production and signed courier settlement rules. Its named player
    contract is withdrawn in this profile, and its opening operating
    copper is now zero. Earlier profiles preserve the original balance.
    """
    result = list(events)
    prepare_career_farm_autonomy_genesis(result)
    cause = 'trusted opt-in 01AE real regional bread procurement capital'

    def cash(owner, expected, new):
        i, = [i for i, e in enumerate(result) if e.event_type == 'ResourceChanged'
              and e.data['owner_id'] == owner and e.data['resource'] == CASH]
        old = result[i]
        if (old.data['current'] != expected or old.data['previous'] is not None
                or old.data['source'] != 'initialization'):
            raise ValueError('unexpected opening bread capital')
        result[i] = replace(old, cause=cause, data={**old.data, 'current': new})
        return old

    cash('bakery', 2, 0)
    template = cash(BAKER, 0, 2)
    i, = [i for i, e in enumerate(result) if e.event_type == 'ProductionRecipeConfigured'
          and e.data['id'] == CAREER_RECIPE]
    old = result[i]
    if (old.data.get('player_worker_id') != 'carlos' or old.data['site_id'] != 'bakery'
            or old.data['wage_coin'] != 2):
        raise ValueError('unexpected donor bakery contract')
    result.pop(i)

    if any(e.event_type == 'ResourceChanged' and e.data['owner_id'] == BAKER
           and e.data['resource'] == 'grain' for e in result):
        raise ValueError('unexpected baker grain slot')
    result.append(replace(template, cause=cause, data={
        'owner_id': BAKER, 'resource': 'grain', 'previous': None,
        'current': 0, 'source': 'initialization'}))
    i, = [i for i, e in enumerate(result) if e.event_type == 'NPCRoutineConfigured'
          and e.data['npc_id'] == BAKER]
    old = result[i]
    if (old.data['workplace_id'] != BAKERY or old.data['work_start'] != 0
            or old.data['work_end'] != 20000):
        raise ValueError('unexpected baker shift')
    result[i] = replace(old, cause=cause, data={**old.data, 'work_start': BAKER_SHIFT_START})

    if sum(e.data['current'] for e in result if e.event_type == 'ResourceChanged'
           and e.data['resource'] == CASH) != FLAX_COPPER:
        raise ValueError('bread autonomy must preserve opening copper')
    events[:] = result
