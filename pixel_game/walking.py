"""Thin route intention coordinator; the existing gateway owns every journey.

This carries only the latest human destination in an ephemeral local session.
It neither advances time nor writes an arrival/location/resource event.
"""
from heapq import heappop,heappush

def next_road(state,origin,destination):
    queue=[(0,origin,())];visited=set()
    while queue:
        cost,here,path=heappop(queue)
        if here in visited:continue
        visited.add(here)
        if here==destination:return path[0] if path else None
        for ident,r in sorted(state.routes.items()):
            if here in (r['a'],r['b']):
                there=r['b'] if here==r['a'] else r['a']
                heappush(queue,(cost+r['seconds'],there,path+(ident,)))
    raise ValueError('No existing road chain to walking destination')
