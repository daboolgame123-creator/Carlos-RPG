# 06F-F3 — bounded commons export integration

Base dab4a3c8974e09000f97ccd6e240c2f0df6864f2, same branch
feature/godot-06ff2-village-livelihood, one agent. F2 code CI47523885366
verified successful; documentation-only base retains that exact Godot tree.

Scope: add common surplus as a seller in the existing caravan purchase choice.
Keep F2 production, source quotas, labor/skills/shifts, rations, eating threshold,
reserve floors and founding unchanged. No new demand generator, order system,
money source, purse redistribution or map/desktop/save-owner mutation.

At the staffed origin stall a caravan can compare market retail asks with the
existing producer bid used by common local-input sales. Both are existing local
prices, not new fixed prices/subsidies. Common availability requires every F2
reserve floor and only the quantity above the item's floor. Choose by existing
profit, cargo-space, own cash-minus-travel-buffer and observed remote demand
limits. Origin transfer pays the common owner; caravan owns actual cargo/costs.
Existing physical departure, risks, delivery, buyer cash and settlement perform
the rest. A remote quote is a forecast, not a guarantee/reservation; delivery
must still satisfy actual demand and funds. Do not inspect remote live state
while choosing a purchase. Persist through existing caravan/common fields.

Tests: first run a native untouched-genesis world and trace an actual autonomous
common export through funded external demand, purchase, road movement, delivery,
settlement. Do not plant goods, prices, customers or budgets to force this proof.
Save/read/restore during transport and native caravan disablement; assert
cargo/cost/cash ownership, no duplicate seller payment or settlement and624copper.
Negative directed tests: reserves, absent merchant, remote/traveling seller,
funds/capacity, no/stale demand and failed destination funding. Use only isolated
test snapshots for deliberate perturbations; never present them as natural demand.

Run targeted tests, F2 native seven-day regression, then comprehensive Godot CI
including existing old-save30/fresh90 and four F2 endurance scenarios. Compare
meals, hunger, hourly food minima, common exports, real caravan trades and paid
wages with F2 evidence. No requirement for continuous90-day trade without genuine
demand. Stop at the proof/regression results for owner review; no merge/install
or new repair series. Classification: CHAT_EXECUTABLE; owner-review gate retained.
