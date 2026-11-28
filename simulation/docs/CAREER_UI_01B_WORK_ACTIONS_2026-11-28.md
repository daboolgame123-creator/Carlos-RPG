# CAREER-UI-01B — explicit work and actual wage receipts

Status: IMPLEMENTED / CI_PENDING. Verified base: fd4eb80a037b0f623a6e815e2c1beb4fc63e4219.
A full regression [46176887705](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46176887705): 2002 passed, 1 skipped per Python 3.10 and 3.13; 90/90 steps each. [Player/browser 46176887694](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46176887694): all three jobs succeeded.

B routes explicit English work / Arabic اعمل through the existing player gateway and existing native POST builder. No auto-player work, new production rules, schema or runtime dependency. Busy activities suppress work controls. Wait compares real job completion and new wage receipts, reporting completion even when wages are unpaid, including later receipts, never inferring payment from a wallet delta. Other workers and employer balances remain private. The default village is unchanged.

Eight isolated preparation tests passed locally. Ten candidate tests (eight unit tests and two actual SQLite/Arabic browser-session integration tests) require exact-head CI. The second integration test uses real simultaneous NPC and player jobs with finite employer copper to prove completion without pay. No full local checkout due to DNS restriction. C is a later opt-in bounded playable bakery setup, not implemented in this commit. No main merge, independent review or production save approval.
