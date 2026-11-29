# 02F — العالم اليومي المتكامل: الجوع والتسوق والأجور

## Actual 02F results — 29 November 2026

Exact candidate 86083e37d6dedd0b63e8f6e9053529a863499141; [run 46238176477](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46238176477) completed successfully. Python 3.13: 15 passed in 136.09s; 3.10: 15 passed in 169.24s. Hourly 24h observation: DAY_24_COMPLETED_REPLAY_VERIFIED; 174.23s wall time; 29 NPCs, 23 sites, 64 known copper conserved (five owner balances remain unspecified); 37 completed jobs, four harvests, two paid water pumps, 13 trades including 10 food sales, eight meals, 597 arrivals of which 306 by Huda, 42 personal food +18 site food =60 remaining. Hunger100 five, hunger70+ eight, average54.66. Real food wages Basim1, Huda1, Salma0 (no main-market sale occurred in this calibrated day). Only one paid grain receipt of 13, compared with five in 02E. No production or trade in second half; last job23600s; last trade10140s; last meal82560s. Thus FOCUSED_PASS / DAY24_REPLAY_PASS, not sustained economy acceptance. The low-demand calibration preserves food and reduces extreme hunger, but does not prove every livelihood works or day-two production. 02D's original failed short-horizon test remains red. No player needs calibration, production-save claim, or main merge.

Browser lab first run 46238402005 stopped at its source-check guard because shallow checkout lacked HEAD^. The lab correction is infrastructure only; actual Chromium acceptance remains pending. Next: real browser probe, grouped regression on the selected playable candidate, then practical recurring production/funding; avoid rewriting the engine merely to chase every hungry resident.


## نتائج مستقلة مثبتة (29 نوفمبر 2026)

02E exact 5fc2f1886c089268f22bb2551c17570ef9a71383, [run 46237835987](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46237835987): 51 passed on Python 3.10 (8.49s) and 3.13 (6.80s). 24h replay/reopen/integrity successful, wall 166.31s. Compared with verified 02C: hunger100 29->4, hunger70+ 29->8, average hunger100->53.45, completed jobs36->37, arrivals733->573, personal food0->38, site food13->19, food sales15->10, meals54->11 (lower demand, not a new food supply), known copper64 conserved (unknown owners still five), last meal82800s. No late-half production or trade. Courier Huda still traveled306 legs. Player hunger/fatigue unchanged and separate.

02D exact 3e5c9df6dd7b62c4fd68a663a17b5dce3065553d, [run 46237639462](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46237639462): focused failed on both versions due to missing merchant wage by the shorter 12h window; 3.10 20 passed/1 failed. Its separate hourly 24h diagnostic succeeded (replay/reopen), 37 jobs, 58 meals, 791 trips, 16 food sales, 10 site food remaining, all 29 hunger100, known copper64. Actual wage count2 by hour1, third by hour13, fourth by hour19. Final food wages Basim1, Huda1, Salma2; 4 total. The merchant was not permanently blocked; different wait granularity and finite horizon also differ between the short test and diagnostic. Preserve the red focused result on its original branch; do not label it PASS or change its assertion retrospectively. No evidence requiring an alteration of existing seller quote authority. 

## New candidate

02F builds directly on green 02E and independently verified 02B c2cd57650c0192519e2060537b03f522954861b9 (40 passed each Python version, actual three worker wages/consumption, run46201849635). It does not build on the failing 02D head. Combine bounded shopping + daily needs policy + exact 02B signed provisions (production, steward, freight). No new economy policy, no changes to original source, contracts or runtime resource authorities, same opening 29 NPC/23 sites/64 declared copper. Existing 02E, 02B, 02C isolated modes preserved. Share the existing setup policy helper, not a new event shape. The new test verifies contracts and identical resources before simulation, trusted exclusive flags, actual Arabic browser gateway route home->carpentry->ridge workshop->ridge market with a real completed two-copper carpentry wage and no remote map disclosure. Also rerun the unchanged 02B contract test (including original 12h criterion), 02E and 02C focused checks. DAY observation uses actual hourly waits and receipt counts, not a fabricated expectation of immediate meal consumption: well-fed workers may retain earned food. Compare real wages, hunger, travel, trade and production before further changes. Candidate PREPARED; CI pending.

## تشغيل محلي تجريبي

From the exact candidate checkout, PowerShell:
```powershell
cd simulation
$env:PYTHONPATH = "src"
python scenarios/test_village/play_village_browser.py --career-daily-livelihoods
```
The existing loopback-only, temporary SQLite demo remains unchanged; closing it deletes the temporary world. No production save, main merge, remote hosting or Windows acceptance claimed. Tested launch command documented; this candidate's browser route check pending. Next use 02F measured outcome to choose one modest systemic improvement (if needed) or a grouped full regression/browser check and playable handoff, rather than chasing every hungry resident.
