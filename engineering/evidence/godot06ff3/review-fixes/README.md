# Two independent-review fixes at ea2f48d

Base: `ea2f48d841157d05ac2acc352f7ea89b0de92725`.
Branch: `feature/godot-06ff2-village-livelihood`. One agent, targeted tests only.
Status: `TARGETED_VERIFIED / USUAL_CI_PENDING / STOP_BEFORE_MERGE`.

`targeted.json`: final 257 checks, no failures, Godot 4.7.2 Windows.
`baseline.json`: identical test against the original base economy; exit1,
reproducing unfunded/over-budget bread quotes and blocked low-hunger meals.
The corrected economy was restored before the final successful run.

The test covers zero copper, one-loaf budget, funded common export with real
road travel and settlement, budget exhaustion during transport with retained
cargo/cost/seller payment, manual meals at any positive hunger, rejected
zero-hunger/no-food commands, and unchanged resident/driver threshold12.
Additional stock/budget boundaries run for both villages. All trade cases
conserve624 copper and pass the world resource audit; no prices are edited.
Fixtures explicitly account synthetic production and transfer existing cash;
they are component tests, not a new untouched-genesis endurance result.
Travel advances only the caravan model; other world decisions are disabled.
No owner saves are read or written. No local30/90-day runs.

After importing the project once, use an isolated APPDATA directory:

```powershell
$env:APPDATA = Join-Path $PWD '.test-review-user'
& $GodotEditor --headless --fixed-fps 60 --path godot_game --script res://verify_review_fixes.gd -- "--output=$PWD/review-fixes.json"
```

The usual CI invokes this script before the existing common-export proof and
uploads its JSON in `Carlos-06FF3-export-proof`. All original checks and
endurance jobs remain enabled; no manual dispatch or reruns requested.
Earlier successful CI47532425062 is base evidence only, not approval of this fix.

Final local source SHA256 (before Git newline normalization):

| File | SHA256 |
|---|---|
| economy.gd | `27f40e8e345f156a1dd387ffd8f3ed7589403c0cdc0eba5ee18e1424106a0013` |
| verify_review_fixes.gd | `01ac2e70e06e53741792e3709238d21d0d2e1bc82f5e41c08498fe5ec240a49a` |
| godot-prototype.yml | `e876cae4085a3734079f5f27888af5278c88718cbfcc30705977de29cc8823ad` |
