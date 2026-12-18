# Geographic review — P9-WORLD-MASTERPLAN-02

Audited source: f2efda8892f3f179ec499b71ac17ed426d68e08a.

Static checks using fetched JSON: 149/149 site centers on land, 149/149 assigned to exactly one region, 149 unique IDs and positions, 4 road/river centerline intersections. See crossings.json for proposed bridges and two independent secret pass candidates.

Actual regional counts: central 31, west 25, east 29, south 34, north 30. Total 149. These differ from the initial budget (32/27/30/31/29); retain as draft, not approved redistribution.

Open gates: unify coordinate representation (coast and regions still diagram coordinates with explicit transform); validate lake clearance, road connectivity and widths, mountain and landmark footprints, wall crossings and secret routes; regenerate SVG after geometry revisions. No runtime or Godot tests performed. No implementation approval implied.

## Follow-up at 8d421160cc4800fdea9269042185071b1f75f574
World coordinates normalized; 12/12 settlements connected in the abstract road graph before lake detours (endpoints retained). Lake centerline conflicts reduced from 3 to 0 by detours and moving oasis lake. Four river intersections recalculated; SVG regenerated. Closest site centers: tower_02 / farm_12 at 1323.8 units. Site centers inside lake ellipses: ruin_04. Actual footprints, river widths, elevation clearance, gate enforcement and secret route traversability remain unverified. Do not treat map as production-ready. Next proposed gate: limited blockout after resolving wet site conflicts and assigning provisional footprints. No game code changes or runtime tests.

## Provisional footprint gate
149 circular reservations evaluated against land boundary, pairwise distances and approximate expanded lake ellipses. Relocated ruin_04 by 750 units and farm_10 by 250 units; no remaining conflicts under this model. Settlements unchanged. SVG site positions synchronized. These are planning reservations, not collision geometry. River widths, mountain footprints, secret pass traversability and runtime streaming remain open blockout tasks. Recommend owner review before implementation; no game code or runtime tests.
