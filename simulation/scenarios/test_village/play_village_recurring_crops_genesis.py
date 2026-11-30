"""Explicit AE opt-in: assigned well access; no new copper or stored water."""
from dataclasses import replace


def prepare_recurring_crops_genesis(events):
    from play_village_bakery_region_genesis import FARMER
    from play_village_ridge_farm_genesis import FIELD
    template = next(e for e in events if e.event_type == 'LocationCreated')
    for owner, item in (('well', 'well'), (FARMER, 'water')):
        if any(e.event_type == 'ResourceChanged' and e.data['owner_id'] == owner
               and e.data['resource'] == item for e in events):
            raise ValueError('unexpected prior water-access inventory')
        events.append(replace(template, event_type='ResourceChanged',
            cause='trusted recurring crops explicit well access, not a stored-water refill',
            data={'owner_id': owner, 'resource': item, 'previous': None,
                  'current': 1 if item == 'well' else 0, 'source': 'initialization'}))
    events.append(replace(template, event_type='FarmWaterAccessConfigured',
        cause='owner-approved inexhaustible well; assigned farmer must physically collect and carry',
        data={'site_id': FIELD, 'worker_id': FARMER, 'source_id': 'well', 'unlimited': True}))
