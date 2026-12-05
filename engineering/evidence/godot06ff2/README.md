# 06F-F2 native Godot acceptance

Base: a2f05aab9437dcb73bd35400d95ce340ace37acc. Branch:
`feature/godot-06ff2-village-livelihood`. One agent; no Python economic experiment.
No merge or desktop installation is authorized by this delivery.

Final code: `e50950d2e8db45f536ef23c1730c21fd9675a243`. Comprehensive CI
[47523885366](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47523885366)
completed SUCCESS (Windows suite plus all four90-day jobs). See `ci-results.json`
for jobs/artifact hashes and `summary.json` for the recorded30/90-day and last7
statistics. The four `*-90.json` files here are the final CI artifacts, downloaded
and verified against their GitHub SHA256 digests. `ci-legacy/` contains the same
commit's original endurance suite (old-save30 and fresh90). Final documentation
and raw evidence commits do not change the tested Godot tree. The Arabic owner
report is [here](../../CARLOS_GODOT_06FF2_REPORT.md).

Acceptance distinction: local subsistence is verified, including stress. This
does not certify perpetual commerce. The implemented shared sale path supplies
funded local firm inputs; a general direct commons-to-caravan exporter has not
been added or demonstrated. No further repair series was opened after results.

The native policy is dispatched from `Economy.advance`, including direct callers;
it reuses Resident walking, Economy conversion/events/meal accounting and the
existing snapshot validator. There is one active task per worker across shared,
paid and haul work. Primary occupations/purses/sites keep their old ownership.
Merchants have no shared labor assignments. Legacy funded orders settle; new
survival commissions and empty repeated shuttles are superseded. Retail food
imports follow a depleted two-loaf buffer, not the former survival target20.

Founding: common inventories and cash are zero, both fresh and on old load. New
explicit source rights permit TWO finite wild seed harvests at each local field,
6wood/day (quota cap12) and4water/day (cap8). Source rights are not stocked goods.
Only physical labor at the registered field/well/fuel site makes resources, with
source-tagged events and Economy produced counters. The source is distinct from
the pre-existing private seed/water/log stocks. No personal or market funds are
confiscated and no copper is created. Crops return their reserved seed. Eating
requires hunger12. Surplus sales require all reserve floors and a funded actual
firm input deficit; bought goods enter that present worker's haul inventory.

Functional sites reuse existing field/well terrain; Willow's local baking bench
is beside its market. Approach points avoid actual terrain collisions (Oak well
north edge, fuel beside the grove). No terrain art or map size changed.

Capacity in `seven-day.json`: a daily conservative cycle produces12loaves versus
10needed per village (five eaters, threshold12). Farmer work+walking is8.466h
in Oak/9.548h in Willow within11h shifts; baker5.526h within8.3h; collectors
6.063h/5.774h within8.1h/10h. These include morning commute and task road legs.
Daily source budget4wood/4water covers3wood/2water use. Endurance measures actual
walking, work and home time, enforces at least8h home rest from day3, and checks
exclusive reservations and per-step movement with physics-separation tolerance.

Run with Godot4.7.2 and isolated APPDATA, from repository root:

```powershell
$env:APPDATA = Join-Path $PWD 'engineering/evidence/godot06ff2/runtime-user'
$editor = Join-Path $env:LOCALAPPDATA 'CarlosRPG/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe'
& $editor --headless --fixed-fps 60 --path godot_game --script res://verify_village_livelihood.gd -- "--output=$PWD/engineering/evidence/godot06ff2/seven-day.json"
# Only after the seven-day gate passes:
& $editor --headless --fixed-fps 60 --path godot_game --script res://verify_village_livelihood.gd -- --days=90 --scenario=normal "--output=$PWD/engineering/evidence/godot06ff2/normal-90.json"
```

Other scenarios: `caravan_loss`, `tool_shortage`, `concentrated`.
Loss disables transport from day6 after the first100pixels out of the warehouse,
using the native travel capability;
cash/cargo/positions are neither deleted nor teleported. Road-stranded drivers
remain in separate caravan hunger statistics. Village food access is tested for
all eight residents; no driver is silently treated as fed or removed from totals.
Tools stress zeros only initial NPC installed-use capacity; physical tools are
already zero at genesis. Concentration transfers only400existing business copper
to Willow's market in the stress setup; no personal/player purse is touched.
These are harness perturbations, not new production rules or automatic transfers.

Each90-day run retains both day30 and90. JSON contains daily stock, quotas, source
harvests, private inventories/cash, caravans, hunger peaks, work/walk/rest and facts.
Hourly world audits include624copper and all core/module/guild resources. Snapshot
checks and isolated disk read/restore/next-step comparison occur at1/7/30/60/90.
The full CI preserves all original checks and gates a four-case90-day matrix on
the complete Windows suite (including the seven-day gate). CI artifacts, rather
than a report from an older SHA, determine final acceptance.

Migration tests use immutable authentic06F-C day5 and B-era paid-work fixtures.
Every old core section/extension stays equal on immediate load, including player
progress/discovery and balances. Current saves carry the new optional owner/task
module. Repeated load does not grant stock, refill original sources or repay wages.
Pending old input transport is a derived reversible escrow fixture with its
reserved tool cycle refunded; native movement then covers input/work/delivery.
Manual maintenance is reserved through the actual engine function and roundtripped
separately. No old obligation is manufactured merely to force current commerce.

`initial-seven-day.json` preserves the first implementation diagnostic (not an
accepted run). Its collision-blocked well approach and premature surplus sale
were corrected before the accepted seven-day test. The661-check accepted short
run (`final-seven-day.json` repeats it after the physical driver access correction)
and final CI/long-run data must be read separately from that initial probe. Two
additional targeted checks in final CI cover a disabled departure physically at
the warehouse versus a remote driver.

`pre-access-diagnostics/` retains the first four successful local90-day ledger
runs before that access correction and the precise road-loss setup. They are
diagnostics, not final-code acceptance. Final-code90-day results come from the
four-case CI matrix, and its artifacts are retained with the run SHA. The
PowerShell `summarize.ps1` only aggregates recorded Godot JSON; it does not run
an economic model. A null hourly minimum means that older observer did not
record intraday troughs; it must not be interpreted as a zero or a passed check.
