"""Bake Carlos's exterior terrain at its existing one-world-pixel resolution."""

from argparse import ArgumentParser
from pathlib import Path
from random import Random
import re

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import art03_landforms as landforms
import art03_architecture as architecture


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "godot_game" / "assets"
SIZE = (1536, 576)
ORIGINS = {"oak": (0, 0), "forest": (1536, 0), "wind": (0, -576),
           "willow": (1536, -576), "hollow": (1536, 576)}
PATCHES = {"oak": (28, 126), "forest": (316, 0), "wind": (188, 102)}
PALETTES = {
    "oak": ("5e704e", "65784f", "6c7e51", "748452", "7a7051", "81785b"),
    "forest": ("3e5540", "455b42", "4b6145", "516746", "605842", "6e654c"),
    "wind": ("5c7350", "637952", "6c8055", "758858", "7e7958", "8e8867"),
    "willow": ("5c744c", "637c4d", "69834f", "718951", "75754f", "858462"),
    "hollow": ("4c5849", "555e4e", "5d6651", "656d54", "68644f", "79745e"),
}
# The exposed soils follow the shape of each biome: worked margins, leaf
# hollows, dry windward shelves, a wet floodplain and run-off below the rocks.
EXPOSURES = {
    "oak": [(182, 249, 114, 31), (518, 435, 104, 29), (1043, 411, 165, 32),
            (1164, 276, 124, 37), (717, 138, 94, 28), (129, 405, 104, 30)],
    "forest": [(349, 397, 128, 34), (478, 463, 108, 38), (659, 391, 99, 33),
               (935, 399, 76, 25), (1148, 189, 106, 37), (1240, 429, 109, 38)],
    "wind": [(242, 158, 115, 32), (456, 255, 119, 31), (936, 218, 155, 43),
             (704, 385, 117, 29), (1079, 430, 109, 38), (1302, 339, 132, 33)],
    "willow": [(187, 396, 106, 24), (577, 410, 119, 33), (760, 464, 167, 30),
               (984, 491, 89, 30), (1302, 417, 157, 35), (1023, 229, 103, 31)],
    "hollow": [(234, 305, 142, 35), (455, 411, 139, 39), (671, 371, 123, 28),
               (840, 463, 132, 40), (1047, 349, 153, 31), (1321, 344, 152, 36)],
}


def rgb(code):
    return tuple(bytes.fromhex(code))


def load(path):
    return Image.open(path).convert("RGBA")


def art02_layers(site, source):
    """Recover the surface before ART-02 composited its ground vegetation."""
    flat = load(ASSETS / "regions" / f"{site}.png")
    patch = load(source / f"{site}_ground.png")
    if site in PATCHES:
        p8r = load(ASSETS / "p8r_landscape" / f"{site}.png")
        flat.alpha_composite(p8r, PATCHES[site])
        if site == "forest":
            silhouette = Image.new("L", SIZE)
            silhouette.paste(p8r.getchannel("A").point(lambda a: 255 if a >= 222 else 0),
                             PATCHES[site])
            patch.paste((0, 0, 0, 0), mask=silhouette)
    flat.alpha_composite(patch)
    live = np.asarray(load(ASSETS / "art02_nature" / f"{site}_ground.png"))
    substrate = np.asarray(flat)
    return substrate, live


def field(x, y, seed, span_x, span_y):
    """Sample a seeded value lattice in world coordinates, including at joins."""
    u, v = x / span_x, y / span_y
    i, j = np.floor(u).astype(np.int64), np.floor(v).astype(np.int64)
    u, v = u - i, v - j
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)

    def lattice(a, b):
        hashed = (a * 374761393 + b * 668265263 + seed * 1274126177) & 0xffffffff
        hashed = (hashed ^ (hashed >> 13)) * 2246822519 & 0xffffffff
        return (hashed ^ (hashed >> 16)) / 0xffffffff

    return ((1 - u) * ((1 - v) * lattice(i, j) + v * lattice(i, j + 1))
            + u * ((1 - v) * lattice(i + 1, j) + v * lattice(i + 1, j + 1)))


def soil_mask(site, x, y, variation):
    exposed = np.zeros(SIZE[::-1])
    for cx, cy, rx, ry in EXPOSURES[site]:
        # Oblique lobes fracture into turf along their downslope margin.
        extent = ((x - cx + (y - cy) * 0.58) / rx) ** 2 + ((y - cy) / ry) ** 2
        exposed = np.maximum(exposed, 1 - extent)
    return exposed + (variation - 0.5) * 0.96


def ground_palette(site, x, y, wx, wy, tone, exposure):
    colors = np.array([rgb(code) for code in PALETTES[site]], dtype=np.float32)
    shape = (field(wx, wy, 19, 173, 80) * 0.65
             + field(wx + wy * 0.37, wy, 41, 58, 19) * 0.35)
    ledges = np.digitize(shape + (tone - 0.5) * 0.16, [0.33, 0.49, 0.66])
    upland = colors[ledges]
    soil = exposure > 0.53
    warmth = np.clip((exposure[soil] - 0.53) * 2.1, 0.22, 1)[..., None]
    upland[soil] += (colors[4 + (tone[soil] > 0.74)] - upland[soil]) * warmth
    # Terrain outside each site's center shares the same material mixture.
    # At the edges each sample uses world-space inputs, even at four-way joins.
    distance = np.minimum.reduce([x, SIZE[0] - 1 - x, y, SIZE[1] - 1 - y])
    mixture = np.clip((distance - 6) / 112, 0, 1)
    mixture = (mixture * mixture * (3 - 2 * mixture))[..., None]
    shared = np.array([rgb(c) for c in ("52664a", "586c4d", "60734f", "677a52")])[ledges]
    return (upland * mixture + shared * (1 - mixture) + (tone - 0.5)[..., None] * 9).astype(np.uint8)


def grass_pixels(site, flat):
    r, g, b = flat[..., :3].astype(np.int16).transpose((2, 0, 1))
    # Turf sampled from the existing baker. Exclude water, structures,
    # stone, shaded trees and their roots from the replacement domain.
    upper = 183 if site == "wind" else 135
    land = ((g >= r + (2 if site == "hollow" else 5)) & (g >= b + 10)
            & (g > 72) & (g < upper) & (r > 49) & (r - b < 33) & (flat[..., 3] == 255))
    return land


def polygons(site):
    scene = ROOT / "godot_game" / "world" / "regions" / f"{site}.tscn"
    for coordinates in re.findall(r"^polygon = PackedVector2Array\(([^\n]+)\)", scene.read_text(), re.M):
        values = [round(float(value)) for value in coordinates.split(",")]
        yield list(zip(values[::2], values[1::2]))


def plateau_shelf_weights():
    mask = Image.new("L", SIZE)
    draw = ImageDraw.Draw(mask)
    for points in polygons("wind"):
        draw.polygon(points, fill=255)
        draw.line(points + points[:1], fill=255, width=22, joint="curve")
    return np.asarray(mask.filter(ImageFilter.GaussianBlur(4))) / 255


def paint_turf(site, color, mask, tone, exposure):
    """Draw grouped blades, chipped slate and dry leaf silhouettes at 1x."""
    art = Image.fromarray(color)
    draw = ImageDraw.Draw(art)
    rng = Random(38751 + list(ORIGINS).index(site) * 211)
    for y in range(9, SIZE[1] - 9, 6):
        for x in range(8, SIZE[0] - 8, 9):
            px, py = x + rng.randrange(-4, 5), y + rng.randrange(-2, 3)
            if not mask[py, px] or tone[py, px] < 0.40 or rng.random() > 0.64:
                continue
            base = color[py, px].astype(int)
            dark = tuple(np.clip(base - (9, 11, 7), 0, 255))
            light = tuple(np.clip(base + (15, 16, 8), 0, 255))
            length = rng.randrange(2, 7)
            if exposure[py, px] > 0.57:
                if site in ("hollow", "wind", "oak"):
                    draw.polygon([(px - 2, py), (px, py - 2), (px + length, py - 2),
                                  (px + length, py), (px + 1, py + 1)], dark)
                    draw.line((px, py - 2, px + length - 1, py - 2), fill=light)
                else:
                    draw.line((px, py, px + length, py - 2), fill=dark)
                    draw.point((px + length - 1, py - 2), fill=light)
            elif site in ("willow", "oak", "wind") or (px + py) % 4 == 0:
                draw.line((px - 1, py, px + 2, py), fill=dark)
                draw.line((px, py - 1, px - 2, py - rng.randrange(2, 5)), fill=light)
                draw.line((px + 1, py - 1, px + rng.randrange(2, 5), py - 3), fill=light)
            else:
                draw.line((px - 1, py, px + length, py - 1), fill=dark)
                draw.line((px + 1, py - 1, px + length - 1, py - 2), fill=light)
    return np.asarray(art)


def surface(site, flat, live):
    x, y = np.meshgrid(np.arange(SIZE[0]), np.arange(SIZE[1]))
    ox, oy = ORIGINS[site]
    wx, wy = x + ox, y + oy
    tone = field(wx, wy, 37, 26, 13)
    exposure = soil_mask(site, x, y, field(wx, wy, 67, 37, 21))
    target = ground_palette(site, x, y, wx, wy, tone, exposure)
    mask = grass_pixels(site, flat)
    # Preserve the ART-02 silhouettes and composite the same shadow delta
    # into the replacement ground. Large differences belong to plants.
    overhead = live[..., :3].astype(np.int16) - flat[..., :3]
    shadow = np.all(overhead <= 0, axis=2) & (np.max(np.abs(overhead), axis=2) < 25)
    mask &= shadow | np.all(overhead == 0, axis=2)
    target = paint_turf(site, target, mask, tone, exposure)
    if site == "wind":
        weight = plateau_shelf_weights()[..., None] * 0.54
        target = np.rint(target * (1 - weight) + flat[..., :3] * weight).astype(np.uint8)
    result = live.copy()
    result[mask, :3] = np.clip(target[mask].astype(np.int16) + overhead[mask], 0, 255)
    return Image.fromarray(result), Image.fromarray(target).convert("RGBA")


def align_canopies(source, output):
    # Fit the trees to the existing foot at (48, 93). The art shares the
    # native ground grid and palette while each crown keeps its own outline.
    nature = ASSETS / "art02_nature"
    originals = (ASSETS / "p8_bridge" / "oak.png", ASSETS / "p8_bridge" / "alder.png",
                 nature / "birch.png", nature / "scree_pine.png")
    pivots = ((45, 77), (30, 66), (48, 93), (48, 93))
    atlas = Image.new("RGBA", (768, 300))
    sequence = (1, 0, 1, 2, 3, 0, 2, 0, 1, 1, 3, 2, 1, 3, 3, 0, 1, 2, 0)
    feet = (source / "wind_feet.txt").read_text().splitlines()
    if len(feet) != len(sequence):
        raise ValueError("The wind plateau tree anchors have changed")
    for index, species in enumerate(sequence):
        image = load(originals[species])
        pivot = pivots[species]
        scale = (91 + (index * 17) % 10) / 100
        size = tuple(round(n * scale) for n in image.size)
        image = image.resize(size, Image.Resampling.NEAREST)
        palette = np.array(image)
        color = palette[..., :3].astype(np.int16)
        leaf = (color[..., 1] > color[..., 2] + 7) & (color[..., 1] > color[..., 0] - 12)
        leaf[round((pivot[1] - 25) * scale):] = False
        color[leaf] += (-6, 1, 5)
        palette[..., :3] = np.clip(color, 0, 255)
        cell = Image.new("RGBA", (96, 100))
        cell.alpha_composite(Image.fromarray(palette),
                             (48 - round(pivot[0] * scale), 93 - round(pivot[1] * scale)))
        atlas.paste(cell, ((index % 8) * 96, (index // 8) * 100))
    atlas.save(output / "wind_crowns.png", optimize=True)
    for name in ("pine", "scree_pine"):
        pixels = np.array(load(nature / f"{name}.png"))
        color = pixels[..., :3].astype(np.int16)
        foliage = (color[..., 1] > color[..., 0] + 4) & (pixels[..., 3] > 0)
        color[foliage] += (7, 4, -3)
        pixels[..., :3] = np.clip(color, 0, 255)
        Image.fromarray(pixels).save(output / f"{name}.png", optimize=True)


def align_seam_land(paintings, turf):
    joins = (("wind", "willow", 1), ("oak", "forest", 1), ("wind", "oak", 0),
             ("willow", "forest", 0), ("forest", "hollow", 0))
    depth = 94
    for first, second, axis in joins:
        for site, near_end in ((first, True), (second, False)):
            image = paintings[site]
            current = np.array(image)
            guide = np.asarray(turf[site])
            width = current.shape[axis]
            pixels = np.arange(width)
            distance = width - 1 - pixels if near_end else pixels
            weight = np.clip((depth - distance) / (depth - 10), 0, 1)
            weight = weight * weight * (3 - 2 * weight)
            weight = weight[:, None] if axis == 0 else weight[None, :]
            r, g, b = current[..., :3].astype(np.int16).transpose((2, 0, 1))
            # Roads and water keep their own continuous materials. Match bare
            # vegetation tones broadly here so old bright polygons cannot
            # survive the exact seam as a flat stripe.
            grass = (g >= r + 2) & (g >= b + 7) & (r > 48) & (g < 190)
            weight = (weight * grass)[..., None]
            current[..., :3] = np.rint(current[..., :3] * (1 - weight) + guide[..., :3] * weight)
            paintings[site] = Image.fromarray(current)


def landforms_pass(paintings, flats, output):
    scenes = ROOT / "godot_game" / "world" / "regions"
    x, y = np.meshgrid(np.arange(SIZE[0]), np.arange(SIZE[1]))
    for site, painting in paintings.items():
        origin = ORIGINS[site]
        routes = landforms.road_routes(site, origin, ROOT / "godot_game" / "regions" / f"{site}.tres")
        painting = landforms.road_surface(painting, flats[site], grass_pixels(site, flats[site]),
                                          routes, x + origin[0], y + origin[1], field, site)
        if site == "wind":
            landforms.plateau_faces(painting, scenes.parent / "wind_plateau_design.gd", field)
        if site == "hollow":
            gate = painting.crop((1085, 249, 1155, 293))
            cave_outline = [(885, 181), (917, 112), (953, 80), (1018, 53), (1156, 48),
                            (1240, 68), (1390, 54), (1449, 73), (1485, 119),
                            (1470, 232), (1427, 278), (1196, 287), (1090, 285),
                            (974, 284), (917, 249)]
            landforms.taller_rock(painting, cave_outline, 721, field, 183)
            painting.paste(gate, (1085, 249))
        rocks = Image.new("RGBA", SIZE)
        draw = ImageDraw.Draw(rocks)
        for px, py, width in landforms.rock_anchors(scenes / f"{site}.tscn"):
            if site == "hollow" and py < 245 and px > 990:
                continue  # Historical internal rocks now sit behind the exterior façade.
            landforms.boulder(draw, px, py, width, px * 61 + py, site in ("hollow", "forest"))
        painting.alpha_composite(rocks)
        if site == "hollow":
            rocks.crop((737, 369, 934, 494)).save(output / "pool_stones.png", optimize=True)
        paintings[site] = painting
    landforms.river_ends(paintings, field)
    south, west = landforms.oak_perimeter(paintings["oak"], paintings["hollow"], field)
    south.save(output / "oak_south.png", optimize=True)
    west.save(output / "oak_west.png", optimize=True)


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="The ART-02 stripped painter layers")
    parser.add_argument("--output", type=Path, default=ASSETS / "art03_terrain")
    parser.add_argument("--stage", choices=("a", "b", "c", "d"), default="d")
    options = parser.parse_args()
    options.output.mkdir(parents=True, exist_ok=True)
    layers = {site: art02_layers(site, options.source) for site in ORIGINS}
    surfaces = {site: surface(site, *layers[site]) for site in ORIGINS}
    paintings = {site: surface_layer[0] for site, surface_layer in surfaces.items()}
    if options.stage in ("b", "c", "d"):
        landforms_pass(paintings, {site: layer[0] for site, layer in layers.items()}, options.output)
    turf = {site: layer[1] for site, layer in surfaces.items()}
    if options.stage == "d":
        align_seam_land(paintings, turf)
    if options.stage in ("c", "d"):
        architecture.apply(paintings, turf, ROOT / "godot_game" / "world" / "region_design.gd")
    if options.stage == "d":
        align_canopies(options.source, options.output)
    for site, painting in paintings.items():
        painting.save(options.output / f"{site}.png", optimize=True)


if __name__ == "__main__":
    main()
