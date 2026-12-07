# GODOT-08D9B — Guardian range readability

Owner accepted 08D9A provisionally, but could not reliably judge the safe distance. 08D9B adds short-lived, floor-integrated fracture/gravel details alongside the existing body tells. No continuous warning rings, filled cones, new lights, or changes to damage, stamina, health, loot, save format or attack timing.

- Sweep/follow-up and legacy thrust use their committed profile reach and cone; slam uses its actual radial reach. Charge uses its swept contact capsule, not the acquisition cone: maximum center travel 72 and contact radius 22. The preview clips at walls/floor/leash using the same movement predicate; damage can terminate the rush early on first contact. Marks are samples, not a guaranteed exact pixel outline. Rays filter samples behind obstacles; prediction refreshes at 0.12 s while preparing. Marks are derived on the next combat tick after loading and disappear at execution/cancel/death.
- Existing cave contrast overlay, no additional dynamic lights or persistent particle nodes. Clamp impact debris centers to the slam radius. Keep all existing combat timings and owner-approved other enemies intact.
- Tests cover sample membership and extent, live windups, cleared cues, save/reload reconstruction, physical wall clipping, and rendered pose preview presence. Human test still required for legibility and aesthetics, including the second phase. No merge requested.

Research: Mike Stout, [Enemy Attacks and Telegraphing](https://www.gamedeveloper.com/design/enemy-attacks-and-telegraphing); [Unity, How Enemy AI Works](https://unity.com/blog/how-enemy-ai-works-video-games). The cue should communicate the action and give a fair chance to react without unnecessary visual clutter.
