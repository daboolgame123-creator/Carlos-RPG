"""Turn the Blender projection manifest into ordinary Godot authoring scenes."""
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "godot_game/world/art_identity"
RES = "res://world/art_identity/"
UNITS = 20
EXTENT = (418, 234)
PORCH_SCALES = {"H05": .87, "H06": .88, "H08": .88}


def fmt(*values):
    return ", ".join(f"{value:.6g}" for value in values)


def write(name, lines):
    (ROOT / name).write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")


def build_asset(asset):
    key = asset["id"]
    atlas, rect = asset["atlas"], asset["rect"]
    source = f"{atlas[0]}:{key}" if atlas else key
    header = ["[gd_scene format=3]", "",
              f'[ext_resource type="Script" path="{RES}prop.gd" id="1"]', ""]
    solids, shape_names = [], []
    for index, (kind, *values) in enumerate(asset["shapes"], 1):
        name = "Solid" if index == 1 else f"Solid{index}"
        shape_names.append(name)
        if kind == "circle":
            header += [f'[sub_resource type="CircleShape2D" id="Shape{index}"]',
                       f"radius = {values[0] * UNITS:.6g}", ""]
            placement = []
        else:
            rotation, left, bottom, right, top = values
            angle = math.radians(rotation)
            x, y = (left + right) * UNITS / 2, (bottom + top) * UNITS / 2
            center = (x * math.cos(angle) - y * math.sin(angle), -x * math.sin(angle) - y * math.cos(angle))
            size = ((right - left) * UNITS, (top - bottom) * UNITS)
            header += [f'[sub_resource type="RectangleShape2D" id="Shape{index}"]',
                       f"size = Vector2({fmt(*size)})", ""]
            placement = [f"position = Vector2({fmt(*center)})", f"rotation = {-angle:.7f}"]
        solids += [f'[node name="{name}" type="StaticBody2D" parent="."]', "collision_mask = 0", *placement, "",
                   f'[node name="Footprint" type="CollisionShape2D" parent="{name}"]',
                   f'shape = SubResource("Shape{index}")', ""]
    groups = ' groups=["surface_decoration"]' if asset["grass"] else ""
    scene = [f'[node name="{key}" type="Node2D"{groups}]', 'script = ExtResource("1")',
             f'source_id = "{source}"', f'image_rect = Rect2({fmt(*rect)})', 'metadata/_edit_group_ = true']
    if atlas:
        scene.append(f"atlas_rect = Rect2({fmt(*atlas[1:])})")
    shadows = [coord for profile in ("day", "dusk", "night") for coord in asset["shadow"][profile]]
    if shadows:
        scene.append(f"shadow_offsets = PackedVector2Array({fmt(*shadows)})")
    if asset["grass"]:
        scene.append("surface_scatter = true")
    if key in PORCH_SCALES:
        angle = math.radians(asset["shapes"][0][1])
        x, y = -.38 * PORCH_SCALES[key] * UNITS, -2.49 * PORCH_SCALES[key] * UNITS
        scene.append(f"porch_offset = Vector2({fmt(x * math.cos(angle) - y * math.sin(angle), -x * math.sin(angle) - y * math.cos(angle))})")
    if "porch_layers" in asset:
        lights = [part for profile in ("dusk", "night") for part in asset["porch_layers"][profile]]
        scene.append(f"porch_layers = PackedVector2Array({fmt(*lights)})")
    if len(shape_names) > 1:
        scene.append(f'metadata/authoring_solids = PackedStringArray({", ".join(json.dumps(name) for name in shape_names)})')
    write(f"library/{key}.tscn", header + scene + [""] + solids)


def main():
    (ROOT / "library").mkdir(exist_ok=True)
    assets = json.loads((ROOT / "rendered/environment.json").read_text(encoding="utf-8"))["assets"]
    header = ["[gd_scene format=3]", "",
              '[ext_resource type="Script" path="res://world_authoring/authored_patch.gd" id="patch"]',
              f'[ext_resource type="Texture2D" path="{RES}rendered/ground_day.png" id="ground"]']
    props = []
    for asset in assets:
        build_asset(asset)
        key = asset["id"]
        x, y, _ = asset["at"]
        header.append(f'[ext_resource type="PackedScene" path="{RES}library/{key}.tscn" id="{key}"]')
        props += [f'[node name="{key}" parent="Props" instance=ExtResource("{key}")]',
                  f"position = Vector2({fmt(EXTENT[0] + x * UNITS, EXTENT[1] - y * UNITS)})", ""]
    write("placements.tscn", header + [
        "", '[node name="LandscapePlacements" type="Node2D"]',
        'script = ExtResource("patch")', "y_sort_enabled = true",
        "editable_bounds = Rect2(-52, -144, 940, 756)",
        "allow_surface_decorations = true", "allow_circular_footprints = true",
        "", '[node name="EditorReference" type="Node2D" parent="."]', "z_index = -4", "metadata/_edit_lock_ = true",
        "", '[node name="Ground" type="Sprite2D" parent="EditorReference"]',
        "texture_filter = 2", "position = Vector2(418, 219.445156)", "scale = Vector2(0.572916667, 0.572916667)",
        'texture = ExtResource("ground")', "",
        '[node name="Props" type="Node2D" parent="."]', "y_sort_enabled = true", "",
    ] + props)


if __name__ == "__main__":
    main()
