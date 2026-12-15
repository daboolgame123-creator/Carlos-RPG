"""Repeat the production bake in a disposable project after a Godot scene edit."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
OWNER = Path("world/owner/forest_bridge_east.tscn")
GATE = "res://verify_p8_world_authoring.gd"
BAKER = "res://world/p8_authoring_proof_baker.gd"
DIAGNOSTIC = re.compile(r"^(SCRIPT ERROR|ERROR|WARNING|FATAL|Parse Error):", re.MULTILINE)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("godot", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--project", type=Path, default=ROOT / "godot_game")
    args = parser.parse_args()
    godot = args.godot.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="carlos-p8-world-proof-") as scratch:
        scratch = Path(scratch)
        project = scratch / "godot_game"
        source = args.project.resolve()
        source_hash = digest(source / OWNER)
        shutil.copytree(source, project, ignore=shutil.ignore_patterns(".godot"))
        shutil.copyfile(ROOT / "tools/carlos-lab/verify_p8_world_authoring.gd", project / Path(GATE).name)
        shutil.copyfile(ROOT / "tools/carlos-lab/bake_open_wind_seam.gd", project / "world" / Path(BAKER).name)
        environment = os.environ.copy()
        for key in ("APPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            directory = scratch / key
            directory.mkdir()
            environment[key] = str(directory)

        def run(tag, *flags):
            log = output / (tag + ".log")
            with log.open("wb") as stream:
                command = [str(godot), "--headless", "--path", str(project), *flags]
                result = subprocess.run(command, env=environment, stdout=stream, stderr=subprocess.STDOUT, timeout=180)
            text = log.read_text(encoding="utf-8", errors="replace")
            checked_text = text
            if os.name == "nt":
                checked_text = text.replace("ERROR: Failed to read the root certificate store.", "")
            if result.returncode or DIAGNOSTIC.search(checked_text):
                raise RuntimeError(f"{tag} failed, exit {result.returncode}: {log}")
            return text

        def gate(tag, *flags):
            text = run(tag, "--quit-after", "2000", "--fixed-fps", "60", "--script", GATE,
                       "--", str(output / tag), *flags)
            if "CARLOS_P8_WORLD_AUTHORING" not in text:
                raise RuntimeError(f"{tag} missing completion marker")

        run("initial-import", "--editor", "--import")
        gate("edit", "--edit-scene")
        edited = digest(project / OWNER)
        if edited == source_hash:
            raise RuntimeError("Godot did not save the scene edit")

        generated = [
            *(project / "world/regions" / f"{name}.tscn" for name in ("oak", "forest", "hollow", "willow", "wind")),
            *(project / "assets/regions" / f"{name}.png" for name in ("oak", "forest", "hollow", "willow", "wind")),
        ]
        generated_hashes = []
        owner_hashes = {}
        for index in (1, 2):
            tag = f"bake-{index}"
            text = run(tag, "--script", BAKER, "--", "--candidate-open-wind-seam",
                       "--candidate-three-seams", "--candidate-five-seams")
            if sum(line.startswith("Baked ") for line in text.splitlines()) != 5:
                raise RuntimeError(f"{tag} did not write all five regions")
            owner_hashes[tag] = digest(project / OWNER)
            generated_hashes.append({path.relative_to(project).as_posix(): digest(path) for path in generated})

        cover = project / "presentation/depth_cover.gd"
        before = cover.read_text(encoding="utf-8")
        old_timing = "const FADE_IN:=0.18"
        if before.count(old_timing) != 1:
            raise RuntimeError("Update the custody fixture for the current shared canopy timing")
        cover.write_text(before.replace(old_timing, "const FADE_IN:=0.20"), encoding="utf-8")
        owner_hashes["shared-cover-update"] = digest(project / OWNER)
        if any(value != edited for value in owner_hashes.values()) or digest(source / OWNER) != source_hash:
            raise RuntimeError("Owner scene changed outside the intended edit")
        if generated_hashes[0] != generated_hashes[1]:
            raise RuntimeError("Generated terrain differed across the two bakes")

        run("final-import", "--editor", "--import")
        gate("played-edited-scene", "--after-edit")
        proof = {"source_owner_sha256": source_hash, "edited_owner_sha256": edited,
                 "hash_after_each_operation": owner_hashes, "matching_generated_sha256": generated_hashes[0]}
        (output / "custody.json").write_text(json.dumps(proof, indent=2) + "\n", encoding="utf-8")
        print("CARLOS_P8_WORLD_CUSTODY PASS")


if __name__ == "__main__":
    main()
