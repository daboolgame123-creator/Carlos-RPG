# WORLD-04 — player output to autonomous industry (28 November 2026)

`CLOSED_TECHNICALLY / EXACT_SHA_FULL_CI_PASS / EXTERNAL_REVIEW_DEFERRED_BY_OWNER`. Independent bounded test on
`97a9cc81da07daadc20e9d74dad6626fab874fd0` (docs-only successor of PR #188 tested code
`af3551e51bcf393750fe500230d47accbb5a970c`).
PR #189 is still independently verifying; this scenario has no dependency on
its fixes: the player's named timber recipe consumes standing_timber, which is
not a procurement input in the material selector, and the charcoal worker
has its own ordinary wood-consuming contract at a different site.

## Analysis and scope

WORLD-01j proved the other direction (an NPC provides charcoal for Carlos).
WORLD-01k proved Carlos's finite timber production. Here, a single genuinely
player-produced wood unit becomes an autonomous NPC's industrial input.
The existing site-owned output, registered forest keeper, finite procurement
funds, surveyed 35-second road, physical deposit, and timed production
reducers remain authoritative. No manual NPC commands or seeded wood or charcoal.

A short, focused economy scenario starts Carlos at the forest with one
standing timber, one axe and two employer coins. The worker starts at the
kiln with one personal coin, one funded wage at the kiln, and no wood.
The 10-second timber contract finishes before the buyer's first road
arrival. This is a deliberately bounded fixture, not a change to production
times or a guarantee that NPCs wait for player work in every situation.
No new mechanics, runtime source, rules, schema, UI, story, or main changes.

## Acceptance before implementation

- No goods or wage before completion; exactly one produced wood unit,
  autonomous local quote and sale, actual buyer-paid copper, and physical
  outward/return road arrivals.
- One actual NPC-owned input deposit and one autonomous charcoal job with
  original 120-second duration. Exactly one charcoal unit; one wage each;
  four opening copper conserved and no additional source.
- No second timber job from depleted stock; atomic failed command, no
  changed ledger. Two independent executions match, final snapshot/replay,
  SQLite reopen and integrity checks.
- Full CI on the final code/test SHA, Python 3.10 and 3.13, and existing
  player-needs/browser checks. The local execution environment has previously
  failed to clone GitHub via DNS; no local test success is claimed.

One integration test implemented. The shared work queue/roadmap are left
unchanged in this independent branch until PR #189 and the integration line
are reconciled, avoiding conflicting edits. Production saves and independent
review remain separate gates. No multi-day or full-life economy claim.

## Final acceptance — 28 November 2026

On exact test SHA `255927891150dde7177fdb1865df8bc7c636b7eb`, [simulation CI #46167643251](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46167643251) passed 1,972 tests + 1 skipped on Python 3.10 (619.07s) and 3.13 (496.82s), 90/90 steps each. [Player/browser CI #46167643238](https://github.com/daboolgame123-creator/Carlos-RPG/actions/runs/46167643238) passed 13/13 steps on each of Linux Python 3.10/3.13 and Windows 3.13. No local execution claimed.

The integration test confirms one real player-produced wood unit, a registered keeper's autonomous quote, the NPC's purchase from its own wallet, physical round trip and deposit, one completed charcoal job, two funded wages, four conserved copper, failed retry without ledger mutation, deterministic repeat and SQLite replay/reopen. Acceptance covers this focused test only, not full-life or multi-day economic sustainability. PR #190 stays draft and unmerged; independent review deferred and production saves not approved. PR #189 has since passed independently; shared integration PR #191 and WORLD-05 PR #192 must still pass their own CI before all three branches are combined. No runtime changes in this documentation update.
