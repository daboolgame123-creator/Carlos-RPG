# CAREER-UI-01G-A — finite woodcutter trial preparation

Status: PREPARED / 01F_ACCEPTANCE_PENDING / NO_CI_YET. This branch starts at 01F candidate c66fcb255ad096a30226bf54bd6b5d9328aff5b3 (#203), not an approved release. Reconcile with the final verified 01F SHA before opening its own draft PR. No main merge.

Reuse WORLD-01K (finite standing timber, real axe, player-only recipe, 120 seconds, 2 copper wage) and the existing CAREER-01 work UI. The local map already projects actual known exits. No new mechanics.

A separate experimental --career-woodcutter option extends 01F and excludes the other career flags. Home connects to a real lumberyard via a 60-second road. Opening timber 1, wood 0, axe 1. Reallocate 2 of Carlos's 4 opening copper to the new site; village total remains 12. No added NPC and no control over any existing NPC. The ordinary village, 01C and 01F profiles remain separate. The wood contract pays once and exhausts its finite input. The actual test uses the survival-enabled village, travel, Arabic map, local work, 119+1 seconds, paid receipt, rejection without events, conservation, snapshot and replay/reopen. No results claimed before tests run.

Next slice 01G-B, gated on A: reuse WORLD-04 evidence, add a real wood seller/keeper and a funded buyer for the independent charcoal industry, physical road and deposit, prove sale and conversion. Do not seed wood/charcoal or give grants during play; explicitly account for any new genesis copper allocation. Do not assume the current village enables the multiprofessional market flag; inspect its existing policy and opt in only in the new profile if required. Do not claim sustainable wood supply or NPC food survival. No growth system or full economy refactor here.
