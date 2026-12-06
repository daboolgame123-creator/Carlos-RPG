# GODOT-07C — cumulative cave integration and release gate

Status: full CI requested; NOT a release approval. No merge, owner update or visual acceptance yet.

Base integration target: `3d3a2555cf9b8cbef4ad35176b7fff64a37b035d` (prototype/godot-rpg).
Cumulative gameplay candidate: `d60767365cd73f9ba3c4c8e55c223db42eaf6895` (07B6).
GitHub compare before this batch: ahead 15, behind 0. The earlier standalone cave drafts #217/#218 are not independent integration candidates; retain them for history and review, do not merge or close them in this batch.

## Verified 07B6 measurements
[Targeted CI 47633352363](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/47633352363), exact head d6076736, success. Guardian 42/42. Both input-driven routes 45/45 with conservation and exit-save-resume parity. 8098 exterior terrain physics samples, no failures.

| Metric | Starter sword | Earned wayfarer blade |
| --- | ---: | ---: |
| Entire scripted route (seconds) | 20.3167 | 23.25 |
| Guardian fight (seconds) | 5.5 | 4.2 |
| Guardian attack requests accepted | 9 | 6 |
| Guardian tells | 3 | 2 |
| Total route damage received | 1 | 1 |
| Guardian damage received | 0 | 0 |
| Minimum player HP | 7 | 7 |
| Final XP | 250 | 310 |
| Collected iron ore | 2 | 3 |
| Complete adventure, audit, save/resume | PASS | PASS |

Both start with the real gate fixture and fresh unupgraded character. After gate positioning the scripted controller uses ordinary movement, queued attacks, E and normal equip; no teleportation, direct damage, injected equipment or health resets. Its state-aware evasion is not human input latency or skill. The archer died in 0.85s with zero tells during close pressure in the earned-blade route; the separate 45-case archer suite already exercised actual aiming, projectile, dodge and save/resume. The guardian fights are short for an ideal controller. Retain current values rather than guessing at increased health; human owner feedback on challenge, readability and appearance is still required. These are synthetic timings, not frame-rate or real-user performance claims.

## Full regression
Run the established Windows workflow once at the new integration branch. It retains region/collision, progression, armory, lifecycle, combat repairs, horse/follow, economies, caravans, guild, sessions, installer and exported-game checks, 30/90-day endurance and all four village scenarios. Add all six cumulative cave suites to the full gate, rather than relying solely on the older targeted run. The Windows artifact must include the source SHA, run ID, engine version and verified executable hash. Do not suppress unexpected regression failures, disable an existing test or change unrelated runtime to make CI pass.

## Delivery and owner acceptance
No new runtime features in this integration commit. The owner explicitly requested no intermediate installs and no manual ZIP download. After the complete gate succeeds, deliver the exact verified branch/commit and use the established local update-local.ps1 (Godot 4.7.2, Git, Windows), which exports, verifies and replaces the existing Game/Carlos-RPG.exe and retains previous executable. Before installation close the app and back up the actual APPDATA/CarlosRPG/saves to a distinct timestamped folder. Old saves upgrade one-way; use matching save backup for rollback. Do not modify or overwrite owner data from CI. No direct access to owner's Windows machine in this chat, so local install and visual acceptance remain owner actions. No automatic updater feature. Review draft PR against the actual baseline and stop before merge. Human acceptance covers cave atmosphere, navigation, readable tells, reward value, boss challenge, ordinary play, resume and existing app shortcut.
