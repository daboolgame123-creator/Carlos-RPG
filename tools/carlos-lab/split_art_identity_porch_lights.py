"""Separate the three local porch pools from the ground, preserving the Blender light profiles."""
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from export_art_integration_01c import (GROUND_SIZE, PPM, SOURCE_SHA, TARGET, camera,
                                       configure_lights, height_at, render, save_rgba,
                                       screen, set_visibility, sha)


def rgba(path):
    image = bpy.data.images.load(str(path), check_existing=False)
    image.colorspace_settings.name = "Non-Color"
    width, height = image.size
    pixels = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    bpy.data.images.remove(image)
    return pixels.reshape(height, width, 4)[::-1].copy()


def main():
    layout_path, output, scratch = map(Path, sys.argv[sys.argv.index("--") + 1:])
    output, scratch = output.resolve(), scratch.resolve()
    scratch.mkdir(parents=True, exist_ok=True)
    assert sha(Path(bpy.data.filepath)) == SOURCE_SHA
    layout = json.loads(layout_path.read_text(encoding="utf-8"))
    heights = np.frombuffer(layout_path.with_name("elevations.bin").read_bytes(), dtype="<f4")
    manifest_path = output / "environment.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    houses = {asset["id"]: asset for asset in manifest["assets"] if asset["id"] in ("H05", "H06", "H08")}
    scene = bpy.context.scene
    porch = [o for o in scene.objects if o.name.startswith("Porch light ")]
    ground = [o for o in scene.objects if o.name.startswith(("Meadow, paths", "Raised limestone tread", "Stone stair shoulder"))]
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.cycles.samples = 6
    scene.render.use_persistent_data = False
    set_visibility(scene, [dict(objects=ground)])
    eye = Vector((0, 0, TARGET))
    camera(scene, GROUND_SIZE, eye)
    radius = round(4.0 * PPM)
    for profile in ("dusk", "night"):
        configure_lights(scene, profile, porch)
        for lamp in porch:
            lamp.hide_render = True
        render(scene, scratch, f"ground_{profile}")
        ambient = scratch / f"ground_{profile}.png"
        original = output / f"ground_{profile}.png"
        delta = np.maximum(rgba(original) - rgba(ambient), 0.0)[:, :, :3]
        for lamp in porch:
            key = lamp.name.split()[-1]
            source = lamp.location.copy()
            source.z = height_at(layout, heights, source.x, source.y)
            sx, sy = screen(source - eye)
            center = (round(GROUND_SIZE[0] / 2 + sx), round(GROUND_SIZE[1] / 2 + sy))
            left, top = center[0] - radius, center[1] - radius
            anchor_x, anchor_y = screen(Vector(houses[key]["at"]) - eye)
            houses[key].setdefault("porch_layers", {})[profile] = [
                left - GROUND_SIZE[0] / 2 - anchor_x, top - GROUND_SIZE[1] / 2 - anchor_y]
            yy, xx = np.ogrid[-radius:radius, -radius:radius]
            mask = np.clip((1 - np.sqrt(xx * xx + yy * yy) / radius) / .42, 0, 1)
            layer = np.full((radius * 2, radius * 2, 4), 255, dtype=np.uint8)
            layer[:, :, :3] = np.rint(delta[top:top + radius * 2, left:left + radius * 2] * mask[:, :, None] * 255)
            save_rgba(output / f"{key}_porch_{profile}.png", layer)
        original.write_bytes(ambient.read_bytes())
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
