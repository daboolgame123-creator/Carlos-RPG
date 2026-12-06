# GODOT-07B1 evidence

- `legacy/`: five native `.carlos` files produced on untouched base
  `2e4f9e9129eec3b8c5cf6dcbc245f4958e69d414`, before production edits.
  `fixtures.json` records their state. `make-legacy.gd` reproduces them on that base
  (copy into the Godot project before running; use isolated APPDATA).
- `targeted/`: final 196-check combat result and targeted regression logs.
- `windows/`: scripted rendered Windows editor playtest, ten screenshots,
  three native disk saves and complete state trace. Ordinary movement/attack/E
  inputs after initial positioning; no direct damage, inventory or XP editing.
- `exported-windows/`: a normal 120-frame rendered startup of the exported binary;
  `BUILD.json` identifies executable hash and source tree. Local export is a
  candidate; CI independently builds the committed SHA and supplies its own manifest.
- `SHA256SUMS.txt`: raw-byte hashes for evidence files (excluding this README,
  the hash list and Git attributes). `.carlos` and images are never normalized.

The first playtest used a disallowed save-store directory; the harness was fixed
to use `user://saves/tests/` without changing the save-store restriction. Final
results here supersede that failed harness run. An initial sandboxed export could
not write the editor's external temp file despite exit0; it was discarded. The
working build uses a temporary copy of the same pinned editor and template.
The release template ignores `--script` (Godot4.7 path override restriction), so
the full combat input playtest uses the editor runner, not the exported executable.
Headless local tools log a certificate-store read denial. Rendered runs use ANGLE
on this IntelHD4000 driver. See final logs for actual diagnostics, not just exit status.
