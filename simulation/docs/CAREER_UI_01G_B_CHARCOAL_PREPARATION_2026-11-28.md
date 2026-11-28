# CAREER-UI-01G-B — player timber to autonomous charcoal

Status: PREPARED / 01F_AND_01G_A_ACCEPTANCE_PENDING / NOT_TESTED. Based on 01G-A prep cc129e0d7f5176243d20a6badd429753a39b9ab0. Reconcile with verified predecessors before opening a PR or running full regression. No main merge or production approval.

Reuse WORLD-04 exact verified focused chain and WORLD-01J full-life engine configuration. The separate --career-charcoal browser launch extends A only; previous options remain unchanged. Existing full-life, compound procurement and multi-professional markets are enabled together only for this new profile (required by constructor guards). No engine source changes.

Add the kiln and a 35-second forest-kiln road, a forest keeper (Salem, woodcutter role; no independent timber recipe) and a charcoal worker (Hassan), both real NPCs with routine and opening provisions. NPC roster grows from 7 to 9. Reallocate Carlos's remaining 2 opening copper in A into the worker's 1 copper purchase budget and kiln's 1 copper wage budget. All village copper remains 12; Carlos starts at 0 in B, first cutting job still pays 2. Forest wood, worker wood and kiln wood/charcoal all start at zero. One finite timber unit becomes one wood and then one charcoal; no regeneration or runtime subsidy. Existing wood price 1, kiln duration 120 seconds, wage 1.

Acceptance uses the actual browser gateway with survival enabled: physical player travel, no early wage/output, exact one player-produced wood, locally purchased by the independent charcoal worker, actual outward/return travel, deposit and autonomous charcoal production, two funded wages, conservation and atomic refusal after exhaustion. Bounded test limit 10800 simulated seconds. Trace failure instead of forcing NPC behavior. Test scope is one production chain, not economic sustainability, renewable forests or production saves. Existing village cooldown retained; timing/knowledge/provisions must be validated in CI.

No local execution claimed. Do not infer results from WORLD-04 alone; it used a different focused fixture.
