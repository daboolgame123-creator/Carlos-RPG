# CAREER-UI-01C — optional playable bakery (28 November 2026)

Status: IMPLEMENTED / EXACT_HEAD_CI_PENDING. Base d6fc737b7df19d991d83297bb2cc2eeb8dc022a1 passed 2012 tests + 1 skipped per Python 3.10/3.13 (90/90 steps), all three browser jobs and Arabic CLI. See PR #198 and simulation run 46178203388.

Follow issue #199 (reuse verified PLAY-LOOP, CAREER-01, WORLD-01k, WORLD-04/05 and shared workshop guards). The first increment is bounded initial employment, not autonomous economic sustainability or dynamic employment.

From simulation/, with src on PYTHONPATH, run:
    python scenarios/test_village/play_village_browser.py --career-demo

Default invocation is unchanged. The flag is trusted process startup only; HTTP cannot enable or grant these stocks. A fresh temporary village uses four initial grain and two ovens, zero initial bakery food, four employer copper reallocated from Carlos's original ten (he starts with six, village total twelve), and an explicit one-grain-to-one-food, 90-second, two-copper named contract. Basim keeps his original independent recipe and the two workers share actual resources. No resource creation during play, save migration, permanent career assignment, or engine rules change.

Acceptance candidates: default genesis equality; local visibility and travel; explicit one-job starts; atomic conflicting actions and exhausted resources/funding; no player output/wage before due; exact production and wage receipts; independent Basim job; total copper conservation; SQLite snapshot/replay/reopen; actual Chromium mobile JS and desktop native POST/303 work in separate fresh sessions. Seven isolated genesis tests passed locally (0.03s); the three new source/test files compile and match the uploaded blobs. Actual engine and browser tests await CI; no local integration success claimed.

Follow-on sale-funded payroll is separate: use WORLD-05 positive/negative evidence, real buyers, actual ownership and transport; the original village has market at market, not bakery. Do not assume its revenue instantly reaches the bakery. Do not reopen PLAY-48 or claim multi-day survival, external review, production-save approval or main merge.
