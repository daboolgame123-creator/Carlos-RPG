# WORLD-05 — player baking, autonomous meals and wage recirculation

Status: CLOSED_TECHNICALLY / EXACT_SHA_FULL_CI_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER (28 November 2026).
Independent focused integration test based on `97a9cc81da07daadc20e9d74dad6626fab874fd0`, the documentation
successor of the verified PR #188 code. PR #190 and the combined #191 remain
independent in verification; this test uses neither the wood industry fixture
nor the changed NPC procurement selectors. No runtime edits.

## Analysis and acceptance contract

Existing PLAY-LOOP proves that Carlos may earn and buy his own meal;
PLAYER-NPC-SHARED-FOOD proves competition for a preexisting finite unit.
WORLD-05 asks whether Carlos's *new production* meets independent local
demand and whether customer payment genuinely finances his next job.
The bakery begins with two grain, one oven, no food and just two copper
(one wage). Two NPCs have two copper each and hunger 75, the registered
keeper is at the bakery. Six opening coins in both cases.

Positive case: both customers at the bakery. Carlos explicitly starts a
90-second one-grain/one-food contract twice. No food, wage, sale or meal
before each due tick. At completion, the employer's existing wage is paid,
the keeper quotes real site-owned output, an independent customer pays
two copper, consumes the purchased unit and hunger goes 75 to 50. The
first sale is the only funding for the second wage; the second sale is
a distinct transaction and the second consumer is a different NPC. Exactly
two goods produced and consumed, two wages, six coins conserved. A third
job is rejected because grain is exhausted.

Negative control: same money, stock, needs and recipe, but both customers
are at another site with navigation disabled in this fixture. The first
job pays the only initial wage, the food remains, no sales or meals occur,
and the second job is rejected despite remaining grain. No credit, remote
purchase, guaranteed income, automatic player action or manufactured funds.

Both cases use focused economic mode with autonomous consumption, no
survival drift or general actions, intentionally isolating the causal
mechanism. Explicit player waits are the only time advancement; no manual
NPC purchase, quote or feeding is injected. Verify causal event order,
atomic refusal, two repeat executions, SQLite snapshot, replay and reopen.
A local meal sighting contains only qualitative activity and time, not
private hunger. No claim that all NPCs can eat or that the economy is
sustainable over multiple days. The parameters are test fixtures, not a
proposed balance change.

## Verification

Two test cases implemented; local GitHub clone was unavailable due to DNS.
CI on the exact final source/test SHA is required for acceptance. No
success or closure is claimed in advance. Keep the branch draft and
separate, and reconcile the queue/roadmap once combined branch validation
is available. No main, schema/rules, story or UI changes.

## Final verification — 28 November 2026

On exact test SHA `88cb5df75421d3ba47225bf2fc432d8f9ec1613f`, [simulation CI #46168188706](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46168188706) passed 1,973 tests + 1 skipped on Python 3.10 (852.33s) and 3.13 (786.43s), 90/90 steps each. [Player/browser CI #46168188590](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46168188590) passed 13/13 steps each across Linux Python 3.10/3.13 and Windows 3.13.

Both new cases passed. In the local-demand fixture, two player-produced loaves are purchased and eaten by two independent residents, hunger changes 75 to 50 for each, each actual two-copper sale replenishes the employer's wage funds, and two funded wages are paid. All six copper are conserved. In the remote-customer control, only the first wage is possible, one loaf remains, and the next job is refused despite remaining grain; there is no remote purchase or fabricated financing. These are bounded test results, not production balance changes or a multi-day sustainability claim. Replay, repeat execution, atomic refusal and SQLite integrity passed. No local run is claimed. PR #192 remains draft, unmerged; independent review deferred, production saves not approved. PR #190 and the combined #191 now also have full independent CI evidence. Next: combine their verified source/test blobs on a single integration head and verify that head before MAP-01 implementation.
