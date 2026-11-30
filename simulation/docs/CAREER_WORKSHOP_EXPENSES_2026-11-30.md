# Workshop expenses batch — reviewed before implementation, 30 November 2026

Base PR211 open/draft at bb4e7ad; actual code3681e13 full2107+1 per3.10/3.13,
run46456402131 success verified. Branch feature/carlos-workshop-expenses-20261130.
CHAT_EXECUTABLE / CLOSED_TECHNICALLY / EXTERNAL_REVIEW_DEFERRED_BY_OWNER. Continue the existing workshop-expense analysis
row in WORK_QUEUE; no parallel roadmap, no individual grants or price changes.

## Reviewed contract and three linked tasks

1. Trusted time-zero WorkshopExpenseAgreementConfigured attaches optional
input_expenses terms to an NPC recipe: named eligible employees and bounded
per-input price ceilings. No named player recipe, courier custody slot, money,
tool or unrelated commodity. A real, personally paid market receipt followed
by actual local delivery creates an expense payable, not spendable currency.
WorkshopExpenseDelivered atomically calls the existing material-deposit rules
and attaches deliveries/payments to that market receipt. Partial quantities
are allowed; total claimed cannot exceed the actual purchase, and a receipt
cannot serve two recipes/employers. Donations remain explicit legacy deposits;
a participating employee's automatic deposit cannot silently donate an
unapproved or already claimed receipt.

2. WorkshopExpensePaid transfers existing site copper to the actual free local
employee, exactly once per delivered quantity. It pays the full currently
outstanding receipt, or defers without a cash change. Protect courier-reserved
cash, actual running/completed unpaid cash wages, bounds and receiver capacity.
Both production+market capabilities and an active session are mandatory. Keep
salary and expense reimbursement as separate receipts. Reimbursement cannot
occur at a distant supplier, before delivery, from somebody else's receipt,
above the signed price cap, while traveling, or twice.

3. Contracts themselves enable the behavior in the living engine; no additional
volatile engine flag is needed to preserve their meaning after reopening.
Settle before new commitments, after deliveries and after actual sales/wages
on the SAME logical tick, to preserve command-chunk semantic parity. Existing
personal purchasing and knowledge-scoped travel remain; named participants
only buy within the actual signed cap. Opt-in scenario flags add agreements,
without reallocating or increasing opening money, materials, wages or prices.
Ain Safa uses a paired8-NPC comparison with the same25 coins (baker initial2)
to test a real capital constraint; ordinary default31-coin mode stays identical.
AE26 opt-in preserves60 and signs eligible ordinary material contracts, not
legacy supply/courier spending. Do not require survival or perfect sales.

## Exact files, compatibility and acceptance

New workshop_expenses.py; production.py optional terms validation; market.py
optional receipt attachment validation; domain.py/store.py dispatch/authority
and Schema48/Rules76; living_world.py causal delivery/settlement ordering;
professional_trade.py, multi_professional_trade.py, compound_professional_trade.py
local price caps; scenario hooks, focused tests and workflow. Genuine47/75
writer bb4e7ad must reopen unchanged rejected files; no migration/header edits.
Legacy receipts/recipes remain byte-equivalent except current version metadata.

Real8-NPC paired work, exact cash/commodity conservation and real paid wages;
delivery and reimbursement claims, denied duplicate/foreign/overprice/unfunded/
reserved-wage/overflow/remote/busy/unauthorized requests; partial receipts and
compound inputs; no unintended player contract authority. Snapshot/reopen,
genesis replay, same semantic state across wait chunkings (revision differs),
independent repeat and cross-Python state/report/ledger evidence as appropriate.
Run fast scoped checks first, then one full3.10/3.13 + needs/browser gate on the
final code/test SHA. Bounded AE question only after the short pair; no old12h/24h
re-runs. Story/main untouched; independent review deferred; P0/PLAY48 unapproved.

## Local reviewed evidence before final gates

Fast denial/budget/signature cases:34/34 in5.67s. The intermediate36-case file
(before final corrupt-resource and strict-profile cases) plus genuine47/75
refusal/original reader and legacy NPC scope passed51/51 in51.91s. All5 malformed receipt cases
including the added resource-type corruption passed in0.94s. Fixture-only
corrections: unique command IDs (avoid testing DuplicateCommand instead of
business refusal) and an actually local registered steward; both corrected
before interpreting denial results. No engine restriction was weakened.

Ain Safa matched25 opening coins: control1 bread batch/personal baker1/site6;
expense mode3 batches/personal baker5/site6,6 refunded cost, same prices and
wages. Queued expenses do not create coins. Independent chunk/reopen checks
match semantic state except revision for extra TimeAdvanced events.

Bounded AE4h pair passed locally in85.04s, preserving identical opening
resources and60 coins: both28 completed jobs/21 trades/26 meals. Expense mode
10 claims,10 copper paid,10 still owed. Nader personal4 vs2 (2 cost refunded);
Safiya5 in both (2 refunded while payroll remains subject to actual site cash).
Fahad1 personal copper, no expense paid yet; no guaranteed sale or new job.
This is valid bookkeeping and a measured capital improvement in the smaller
world, not a claim that the distributed economy now sustains everyone.

Contract and receipt validation reuses existing recipe/trade structures;
no new global spendable balance. Legacy player contracts and supply sites
are excluded by scenario setup. The final code/test SHA is 4a87b905d823629335b59d4ec97d1b02f826b507.
Focused82/82 + playable CLI + AE integration1/1 succeeded on Python3.10 and
3.13 in run46477008102; parity compares the complete reports including state
and ledger digests. Downloaded artifacts also match local3.12 reports exactly.
Needs/Arabic/Chromium run46477077743 succeeded on Linux3.10/3.13 and Windows3.13.
Full run46477077752 succeeded: 2146 passed + 1 skipped per Python3.10/3.13;
All90/90 steps per job succeeded. Pytest took1516.15s on3.10 and1197.94s
on3.13; focused82 took121.74s/132.51s, and the AE pair90.74s/98.24s.
One full final-code run only. This evidence closes the
three scoped tasks technically; no merge, production approval or independent review is claimed. Next planned scope after
closure: compose already verified shopping, recurring water/crops and expense
contracts in one playable setup, then measure natural daily activity rather
than continue individual financing fixes.

## Final gate links and deterministic artifacts

- [Draft PR212](https://github.com/daboolgame123-creator/Carlos-RPG/pull/212), based on PR211 bb4e7ad, never main.
- [Focused + paired AE + full report parity](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46477008102).
- [Full regression](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46477077752).
- [Player needs, Arabic, browser and old-save checks](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46477077743).

The expenses-3.10 and expenses-3.13 artifacts contain complete control/expenses
reports and match local Python3.12 exactly. SHA256 digests at4h:

| Arm | Semantic state | Event ledger |
|---|---|---|
| control | a88e4ccc085e5f18132bab99a999832bf88a384c1d8f75d73090c6a18707854e | b740b728115e893807c465830909343d250b01819d1fcf44ef1d4f1804788341 |
| expenses | 57a8f57d0c61a273ca5cb2481ba617506f22056f0c391c7e1ff2c5a8c60381cc | 743d99e9b1df22bf9d70dbcddff8356fd612932a7ffe5d5758164feb96588195 |

The AE comparison intentionally leaves shopping disabled; composed shopping +
recurring water/crops + expense terms is the next analysis, not a result claimed
here. Inexhaustible wells remain explicit owner-approved sources. Pending costs
are liabilities, never currency. Budget-constrained wages and unsold stock are
natural outcomes; this batch does not require a perfect economy or save every NPC.
