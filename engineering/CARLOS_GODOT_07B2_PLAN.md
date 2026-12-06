# GODOT-07B2 — أول اكتشاف اختياري في كهف الصخر

Status: CANDIDATE / CI AND OWNER PLAYTEST REQUIRED.

الأساس المعتمد للدفعة: `cd11b2793be46253042cbf844e2c9b417eb97adc` (07B1).
اعتمد المالك القتال الفعلي، ويستمر التطوير في المحادثة بوكيل واحد دون Codex.
الفروع التراكمية 07A–07B1 غير مدمجة؛ لا دمج في هذه الدفعة.

## Research and limits

- [Gómez-Maureira et al. 2021, CHI PLAY](https://doi.org/10.1145/3474698), N=254, 3D exploration experiment: patterns raised exploration, with effects moderated by explicit goals and compensation. Use one environmental cue/landmark, not mandatory objectives. This is not a direct test of Carlos or 2D caves.
- [Acevedo et al. 2024, CHI PLAY Companion](https://doi.org/10.1145/3665463.3678811), N=28 pilot: coin collection reduced spatial exploration. Do not add arbitrary copper or a collection checklist for this test.
- [Adam Robinson-Yu, A Short Hike developer interview](https://www.gamedeveloper.com/business/road-to-the-igf-adam-robinson-yu-s-a-short-hike-i-): the developer uses landmarks and implied secrets to make optional paths inviting. Developer experience, not a controlled experiment.

## Scope

Keep the existing cave topology, lighting, enemies, gates, horse, inventory, economy and combat unchanged. Add one optional, flat stone inscription to the existing west alcove with subtle visual traces. E near the stone, with line of sight, records the discovery once and displays acknowledgment. E again reads the inscription; the atlas retains the text and a selectable marker. The entire previously accepted cave plan and exit remain available; only the new marker is hidden until discovered. Existing loot and exits take precedence over reading. No quest, boss, new currency, item, XP, or procedural map.

Persist one known discovery ID through the existing world.discovered contract. No new save fields or economic source. Earlier saves retain their discoveries; older readers do not recognize the new ID after discovery. Keep executable and save backup before installation. No automatic overwrite of the player's saves.

## Verification and delivery

Targeted traversal, hidden/revealed marker, repeat interaction, far rejection, unchanged resource/XP state, disk roundtrip, legacy save and exterior atlas tests. Existing cave, combat, lifecycle, terrain and save checks remain. The targeted CI exports a Windows package with BUILD.json, source SHA and executable checksum, and startup smoke. No local Godot runtime available in this chat; CI and owner testing are pending until evidence actually exists. Do not claim a visual or full regression pass. After owner acceptance install to existing Game path with backup; no merge or unrelated changes. Full cumulative CI required before integration into prototype/godot-rpg.
