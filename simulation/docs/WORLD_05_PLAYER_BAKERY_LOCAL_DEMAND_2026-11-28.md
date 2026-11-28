# WORLD-05 — player baking, autonomous meals and wage recirculation

Status: IMPLEMENTED / VERIFICATION_PENDING (28 November 2026).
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
