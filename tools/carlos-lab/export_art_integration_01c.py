"""Split the approved Landscape.blend into 40° ground, prop and shadow layers."""
import argparse
import hashlib
import json
import math
import re
import struct
import sys
import zlib
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.geometry import convex_hull_2d

ANGLE = math.radians(40)
S, C = math.sin(ANGLE), math.cos(ANGLE)
PPM = 1536 / 44
ATLAS = 2304
GROUND_SIZE = (1536, 960)
TARGET = 0.95
UP = Vector((0, S, C))
NORMAL = Vector((0, -C, S))
PROFILES = {
    "day": ((-8, -10, 16), (1, .90, .76), 2.60, (.65, .79, 1), .56, 0, 0),
    "dusk": ((-12, -7.8, 4.1), (1, .56, .27), 2.75, (.55, .68, 1), .45, 58, 42),
    "night": ((4, -7, 13), (.49, .68, 1), .74, (.44, .60, 1), .34, 122, 146),
}
SOURCE_SHA = "ef5554c04f62e93c7d075c4583dc423772ea096b992ee7a202eb3bb3545b9d5d"


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def screen(p):
    return (p.x * PPM, -(p.y * S + p.z * C) * PPM)


def corners(objects, transform=Matrix.Identity(4)):
    return [[transform @ ob.matrix_world @ Vector(p) for p in ob.bound_box]
            for ob in objects if ob.type == "MESH"]


def bounds(points, padding):
    low = [math.floor(min(p[i] for p in points)) - padding for i in range(2)]
    high = [math.ceil(max(p[i] for p in points)) + padding for i in range(2)]
    return (*low, high[0] - low[0], high[1] - low[1])


def height_at(layout, heights, x, y):
    gx = (x + layout["extent"][0]) / layout["spacing"]
    gy = (y + layout["extent"][1]) / layout["spacing"]
    ix, iy = int(gx), int(gy)
    u, v = gx - ix, gy - iy
    stride = layout["shape"][0]
    n = iy * stride + ix
    return float(heights[n] * (1 - max(u, v)) + heights[n + stride + 1] * min(u, v)
                 + (heights[n + 1] if u >= v else heights[n + stride]) * abs(u - v))


def grass_patches(scene, layout, heights):
    """Cut the source grass faces into individually movable terrain-scatter patches."""
    source = [o for o in scene.objects if o.name.startswith("Meadow scatter ")]
    patches = {}
    for obj in source:
        mesh = obj.data
        # A blade has two faces and the road scatter has four, all using five vertices.
        per_element = 4 if obj.name == "Meadow scatter 6" else 2
        for i in range(0, len(mesh.vertices), 5):
            a = mesh.vertices[i].co
            tile = (math.floor(a.x / 8), math.floor(a.y / 6))
            patch = patches.setdefault(tile, {})
            vertices, faces = patch.setdefault(obj.name, ([], []))
            base = len(vertices)
            vertices.extend(mesh.vertices[j].co.copy() for j in range(i, i + 5))
            first_face = i // 5 * per_element
            for k in range(first_face, first_face + per_element):
                faces.append(tuple(base + j - i for j in mesh.polygons[k].vertices))
    result = []
    for i, (tile, meshes) in enumerate(sorted(patches.items()), 1):
        x, y = (tile[0] + .5) * 8, (tile[1] + .5) * 6
        x, y = max(-20, min(20, x)), max(-11, min(11, y))
        anchor = Vector((x, y, height_at(layout, heights, x, y)))
        objects = []
        for name, (vertices, faces) in meshes.items():
            data = bpy.data.meshes.new("Editable grass")
            data.from_pydata(vertices, [], faces)
            data.materials.append(bpy.data.objects[name].data.materials[0])
            obj = bpy.data.objects.new("Editable grass", data)
            scene.collection.objects.link(obj)
            objects.append(obj)
        result.append(dict(id=f"Grass_{i:02}", objects=objects, anchor=anchor, shapes=[], grass=True))
    return result


def collect(scene, layout, heights):
    result = []
    for key, x, y, *_ in layout["houses"]:
        if " " in key:
            continue
        records = [row for row in layout["houses"] if row[0].split()[0] == key]
        result.append(dict(id=key, objects=list(bpy.data.collections[key + " / residential library"].all_objects),
                           anchor=Vector((x, y, height_at(layout, heights, x, y))),
                           shapes=[["rect", *row[3:]] for row in records]))
    trees = [o for o in scene.objects if o.instance_collection and o.name.startswith("Oak grove")]
    bpy.context.view_layer.update()
    for i, (x, y, radius) in enumerate(layout["trunks_and_rocks"]):
        z = height_at(layout, heights, x, y)
        if i < len(trees):
            tree = min(trees, key=lambda o: (o.location.xy - Vector((x, y))).length_squared)
            assert (tree.location.xy - Vector((x, y))).length < 1e-4
            asset = dict(id=f"Oak_{i + 1:02}", objects=[tree],
                         geometry=corners(tree.instance_collection.all_objects, tree.matrix_world))
        else:
            index = i - len(trees) + 1
            asset = dict(id=f"Limestone_{index:02}", objects=list(bpy.data.collections[f"LAB-02 limestone {index}"].all_objects))
        result.append(dict(asset, anchor=Vector((x, y, z)), shapes=[["circle", radius]]))
    return result + grass_patches(scene, layout, heights)


def configure_lights(scene, profile, porch):
    direction, color, power, sky_color, sky_power, lamp, fill = PROFILES[profile]
    sun = bpy.data.objects["Directional key"]
    sun.rotation_euler = (-Vector(direction)).to_track_quat("-Z", "Y").to_euler()
    sun.data.color, sun.data.energy = color, power
    sun.data.angle = math.radians(8 if profile == "dusk" else 11)
    bpy.data.objects["Cool field bounce"].data.energy = fill
    for light in porch:
        light.data.energy = lamp * light["output"]
    background = scene.world.node_tree.nodes["Background"]
    background.inputs["Color"].default_value = (*sky_color, 1)
    background.inputs["Strength"].default_value = sky_power


def set_visibility(scene, assets):
    visible = {o.name for asset in assets for o in asset["objects"]}
    for obj in scene.objects:
        if obj.type not in {"CAMERA", "LIGHT"}:
            obj.hide_render = obj.name not in visible


def camera(scene, size, center):
    cam = scene.camera
    cam.rotation_euler = (math.pi / 2 - ANGLE, 0, 0)
    cam.location = Vector(center) + 42 * NORMAL
    cam.data.clip_end = 150
    cam.data.ortho_scale = max(size) / PPM
    scene.render.resolution_x, scene.render.resolution_y = size


def render(scene, output, name):
    scene.render.filepath = str(output / (name + ".png"))
    bpy.ops.render.render(write_still=True)


def pack(assets):
    pages = [[]]
    x = y = 0
    row_height = 0
    for asset in sorted(assets, key=lambda item: -item["rect"][3]):
        _, _, width, height = asset["rect"]
        if x + width + 6 > ATLAS:
            y += row_height
            x, row_height = 0, 0
        if y + height + 6 > ATLAS:
            pages.append([])
            x = y = row_height = 0
        asset["atlas"] = [len(pages) - 1, x, y, width, height]
        pages[-1].append(asset)
        x += width + 6
        row_height = max(row_height, height + 6)
    return pages


def save_rgba(path, pixels):
    h, w, _ = pixels.shape
    def chunk(kind, data):
        return (struct.pack("!I", len(data)) + kind + data
                + struct.pack("!I", zlib.crc32(kind + data)))
    rows = b"".join(b"\0" + row.tobytes() for row in pixels)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack("!2I5B", w, h, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))


def shadows(asset, profile, output):
    """Rasterize the source component silhouettes in the corresponding sun direction."""
    if asset.get("grass"):
        return []
    direction = Vector(PROFILES[profile][0])
    foot = asset["anchor"]
    shapes = []
    for corners_ in asset["geometry"]:
        points = [Vector(screen(p - direction * max(0.0, (p.z - foot.z) / direction.z) - foot)) / 2
                  for p in corners_]
        hull = convex_hull_2d(points)
        if len(hull) > 2:
            shapes.append([points[i] for i in hull])
    if not shapes:
        return []
    x, y, w, h = bounds([point for poly in shapes for point in poly], 5)
    alpha = np.zeros((h, w), dtype=np.float32)
    for poly in shapes:
        for iy in range(max(0, int(min(p.y for p in poly) - y)), min(h, math.ceil(max(p.y for p in poly) - y))):
            scan = iy + y + .5
            edges = [a.x + (scan - a.y) * (b.x - a.x) / (b.y - a.y)
                     for a, b in zip(poly, poly[1:] + poly[:1]) if min(a.y, b.y) <= scan < max(a.y, b.y)]
            if edges:
                left, right = int(min(edges) - x), math.ceil(max(edges) - x)
                alpha[iy, left:right] = 1
    for _ in range(3):
        alpha = (4 * alpha + np.roll(alpha, 1, axis=0) + np.roll(alpha, -1, axis=0)
                 + np.roll(alpha, 1, axis=1) + np.roll(alpha, -1, axis=1)) / 8
    rgba = np.empty((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = (18, 24, 33)
    rgba[:, :, 3] = alpha * {"day": 67, "dusk": 79, "night": 54}[profile]
    save_rgba(output / f"{asset['id']}_shadow_{profile}.png", rgba)
    return [x * 2, y * 2]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("layout", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--houses-only", action="store_true")
    parser.add_argument("--atlas-only", choices=PROFILES)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    assert sha(Path(bpy.data.filepath)) == SOURCE_SHA
    raw = args.layout.with_name("elevations.bin").read_bytes()
    heights = np.frombuffer(raw, dtype="<f4")
    layout = json.loads(args.layout.read_text(encoding="utf-8"))
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    porch = [o for o in scene.objects if o.name.startswith("Porch light ")]
    assets = collect(scene, layout, heights)
    natural = [o for o in scene.objects if o.name.startswith(("Meadow, paths", "Raised limestone tread", "Stone stair shoulder"))]
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.cycles.samples = 6
    scene.render.use_persistent_data = False
    if args.atlas_only:
        scene.cycles.samples = 8
        scene.cycles.use_denoising = False

    for asset in assets:
        if "geometry" not in asset:
            asset["geometry"] = corners(asset["objects"])
        anchor = asset["anchor"]
        asset["rect"] = bounds([screen(p - anchor) for part in asset["geometry"] for p in part], 5)
        if not args.houses_only and not args.atlas_only:
            asset["shadow"] = {profile: shadows(asset, profile, output) for profile in PROFILES}
    houses = [asset for asset in assets if re.fullmatch(r"H\d+", asset["id"])]
    pages = pack([asset for asset in assets if asset not in houses])
    if not args.houses_only and not args.atlas_only:
        metadata = dict(source_sha=SOURCE_SHA, layout_sha=sha(args.layout),
                    elevations_sha=hashlib.sha256(raw).hexdigest(), pitch=40, pixels_per_metre=PPM,
                    assets=[dict(id=a["id"], at=list(a["anchor"]), shapes=a["shapes"], rect=a["rect"],
                                 shadow=a["shadow"], atlas=a.get("atlas", []), grass=a.get("grass", False))
                            for a in assets])
        (output / "environment.json").write_text(json.dumps(metadata, indent=2), encoding="utf-8")
    profiles = [args.atlas_only] if args.atlas_only else PROFILES
    for profile in profiles:
        configure_lights(scene, profile, porch)
        for lamp in porch:
            lamp.hide_render = False
        if not args.houses_only and not args.atlas_only:
            set_visibility(scene, [dict(objects=natural)])
            camera(scene, GROUND_SIZE, Vector((0, 0, TARGET)))
            render(scene, output, f"ground_{profile}")
        for asset in ([] if args.atlas_only else houses):
            set_visibility(scene, [asset])
            for lamp in porch:
                lamp.hide_render = not lamp.name.endswith(asset["id"])
            x, y, w, h = asset["rect"]
            camera(scene, (w, h), asset["anchor"] + Vector(((x + w / 2) / PPM, 0, 0)) - UP * ((y + h / 2) / PPM))
            render(scene, output, f"{asset['id']}_{profile}")

        if args.houses_only:
            continue

        for lamp in porch:
            lamp.hide_render = True
        for index, page in enumerate(pages):
            set_visibility(scene, page)
            moved = []
            for asset in page:
                x, y, _, _ = asset["rect"]
                _, ax, ay, _, _ = asset["atlas"]
                delta = Vector(((ax - x - ATLAS / 2) / PPM, 0, 0)) - UP * ((ay - y - ATLAS / 2) / PPM)
                delta -= asset["anchor"]
                for obj in asset["objects"]:
                    matrix = obj.matrix_world.copy()
                    moved.append((obj, matrix))
                    obj.matrix_world = Matrix.Translation(delta) @ matrix
            camera(scene, (ATLAS, ATLAS), Vector((0, 0, 0)))
            render(scene, output, f"props_{index}_{profile}")
            for obj, matrix in moved:
                obj.matrix_world = matrix


if __name__ == "__main__":
    main()
