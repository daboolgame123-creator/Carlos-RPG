"""Assemble review sheets from the before/after Godot viewport captures."""

from argparse import ArgumentParser
from hashlib import sha256
import json
from pathlib import Path
from statistics import mean

from PIL import Image, ImageDraw, ImageFont


PANELS = {
    "a": {
        "ground": [(site, "hour-11") for site in ("village", "forest", "plateau", "willow", "hollow")],
    },
    "b": {
        "roads-and-rock": [(site, "hour-11") for site in ("plateau", "hollow", "forge", "forest")],
        "camera-edges": [(site, "hour-11") for site in ("west-edge", "south-edge", "notch-edge")],
        "river-ends": [(site, shot) for site in ("willow-forest", "forest-hollow")
                       for shot in ("walk-060", "02-arrival")],
    },
    "c": {
        "architecture": [(site, "hour-11") for site in ("village", "forge", "willow", "bridge",
                                                         "tower", "cave")],
    },
    "d": {
        "day": [(site, "hour-11") for site in ("village", "willow", "forest", "plateau", "hollow")],
        "night": [(site, "hour-23") for site in ("village", "willow", "forest", "plateau", "hollow", "cave")],
        "joins": [(site, shot) for site in ("oak-forest", "oak-wind", "wind-willow",
                                            "willow-forest", "forest-hollow")
                  for shot in ("walk-060", "02-arrival")],
        "canopy": [("canopy", shot) for shot in ("behind-11", "attack-23")],
    },
}


def report(root, prefix, site):
    return json.loads((root / f"{prefix}-{site}" / "result.json").read_text())


def sheet(root, output, name, pairs, before, after):
    sheet_image = Image.new("RGB", (1280, 389 * len(pairs)), "#192523")
    labels = ImageDraw.Draw(sheet_image)
    font = ImageFont.load_default(size=17)
    for index, (site, shot) in enumerate(pairs):
        for column, prefix in enumerate((before, after)):
            x, y = column * 640, index * 389
            image = root / f"{prefix}-{site}" / f"{shot}.png"
            with Image.open(image) as scene:
                sheet_image.paste(scene.resize((640, 360), Image.Resampling.NEAREST), (x, y + 25))
            labels.text((x + 8, y + 2), f"{prefix.upper()}  /  {site}  /  {shot}",
                        fill="#eaddba", font=font)
    sheet_image.save(output / f"{name}.jpg", quality=92, subsampling=0, optimize=True)


def compare(root, before, after, sites):
    records = {}
    for site in sites:
        older, newer = (report(root, ref, site) for ref in (before, after))
        if older["camera_limits"] != newer["camera_limits"]:
            raise ValueError(f"{site}: camera bounds changed")
        if older["shots"].keys() != newer["shots"].keys():
            raise ValueError(f"{site}: missing or extra frames")
        for name, frame in older["shots"].items():
            new_frame = newer["shots"][name]
            if (frame["position"], frame["region"]) != (new_frame["position"], new_frame["region"]):
                raise ValueError(f"{site}/{name}: the player did not follow the same route")
            for ref, shot in ((before, frame), (after, new_frame)):
                path = root / f"{ref}-{site}" / f"{name}.png"
                if sha256(path.read_bytes()).hexdigest() != shot["sha256"]:
                    raise ValueError(f"{path.name}: viewport capture fingerprint differs")
        records[site] = {"before": older, "after": newer}
    return records


def performance(root):
    result = {}
    for site in ("forest", "village", "plateau", "hollow"):
        records = {ref: report(root, f"perf-{ref}", site) for ref in ("base", "d")}
        for key in ("adapter", "driver", "godot", "viewport", "camera_center"):
            if records["base"][key] != records["d"][key]:
                raise ValueError(f"{site}: benchmark {key} differs")
        summary = {}
        for tier in range(3):
            summary[tier] = {}
            for ref, record in records.items():
                samples = [sample for sample in record["samples"] if sample["tier"] == tier]
                if [sample["frames"] for sample in samples] != [150, 150]:
                    raise ValueError(f"{site}: incomplete benchmark at quality {tier}")
                summary[tier][ref] = {key: round(mean(sample[key] for sample in samples), 3)
                                      for key in ("p50_ms", "p95_ms", "draw_calls_p50")}
        result[site] = {"raw": records, "summary": summary}
    return result


def save_json(path, data):
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("phase", choices=PANELS)
    parser.add_argument("before")
    parser.add_argument("after")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    panels = PANELS[args.phase]
    sites = sorted({site for pairs in panels.values() for site, _ in pairs})
    records = compare(args.captures, args.before, args.after, sites)
    for name, pairs in panels.items():
        sheet(args.captures, args.output, name, pairs, args.before, args.after)
    save_json(args.output / f"{args.phase}-captures.json", records)
    if args.phase == "d":
        save_json(args.output / "measurements.json", performance(args.captures))


if __name__ == "__main__":
    main()
