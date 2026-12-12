"""Bake Carlos ART-02 pixel vegetation from original, seeded drawing recipes."""

from argparse import ArgumentParser
from math import cos, pi, sin
from pathlib import Path
from random import Random
import re

from PIL import Image, ImageDraw


GAME = Path(__file__).resolve().parents[1] / "godot_game"
ASSETS = GAME / "assets"
OUT = ASSETS / "art02_nature"
WOOD = ("#3d3833", "#565044", "#786853", "#9a8566")
NEEDLES = ("#273e37", "#345349", "#426555", "#52775b", "#68896a", "#7f9a73")
BIRCH = ("#3d503b", "#526644", "#657949", "#7a8f53", "#96a45f", "#afb774")
WILLOW = ("#344d41", "#456548", "#587b50", "#6e8c5a", "#87a369", "#9aaf76")


def save(image, name):
    image.save(OUT / (name + ".png"), optimize=True)


def blank(size):
    return Image.new("RGBA", size)


def cluster(draw, rng, x, y, rx, ry, palette):
    """Layer irregular leaf shapes and keep a lit shoulder on the upper left."""
    shape = []
    for i in range(13):
        a = i * 2 * pi / 13
        n = rng.uniform(.79, 1.13)
        shape.append((round(x + cos(a) * rx * n), round(y + sin(a) * ry * n)))
    draw.polygon(shape, palette[0])
    draw.polygon([(round(x + (u - x) * .85 - 1), round(y + (v - y) * .81 - 1))
                  for u, v in shape], palette[1])
    for _ in range(max(9, rx * ry // 3)):
        dx, dy = rng.uniform(-1, 1), rng.uniform(-1, 1)
        if dx * dx + dy * dy > .62:
            continue
        sx, sy = round(x + dx * rx), round(y + dy * ry)
        tone = min(5, max(1, int(3.1 - dx * .9 - dy * 1.4 + rng.uniform(-1, 1))))
        w = rng.randrange(1, max(3, rx // 3))
        draw.line((sx - w // 2, sy, sx + w // 2, sy), palette[tone], rng.choice((1, 1, 2)))


def pine(name, seed, wide):
    rng = Random(seed)
    image = blank((96, 100))
    d = ImageDraw.Draw(image)
    d.polygon([(44, 94), (45, 64), (44, 37), (47, 15), (50, 43),
               (49, 67), (52, 95), (49, 97)], WOOD[0])
    d.line([(47, 93), (47, 67), (46, 38), (48, 19)], WOOD[2], 2)
    d.line([(45, 88), (42, 93), (38, 94)], WOOD[1], 2)
    d.line([(49, 91), (54, 95), (58, 95)], WOOD[1], 2)
    # Each tier has left and right branch fans with separate pitches,
    # gaps and tips. Some of the bark shows through lower openings.
    for level in range(7, -1, -1):
        y = 19 + level * (7 if wide else 8)
        x = 49 - (level * 4 // 7 if wide else 0)
        for side in (-1, 1):
            span = int(7 + level * (3.1 if wide else 2.55) + rng.randrange(-3, 4))
            rise = rng.randrange(-5, 3)
            tip = (x + side * span, y + 9 + rise)
            elbow = (x + side * int(span * .5), y + 4)
            d.line([(x, y + 5), elbow, tip], WOOD[1], 2)
            for finger in range(4, -1, -1):
                f = (finger + 1) / 5
                bx = round(x + side * span * f)
                by = round(y + (8 + rise) * f)
                w = max(3, round(span * (.31 - f * .13)))
                points = [(bx - side * w, by + 4), (bx - side * w, by - 1),
                          (bx - side, by - rng.randrange(4, 8)),
                          (bx + side * w, by + rng.randrange(-3, 2)),
                          (bx + side * (w + 4), by + 4),
                          (bx + side * (w - 1), by + 3),
                          (bx + side * 2, by + 7)]
                d.polygon(points, NEEDLES[0])
                d.line([points[2], (bx + side * 2, by - 2), (bx + side * w, by + 1)], NEEDLES[3], 2)
                d.line((bx - 2, by + 2, bx + 3, by + 2), NEEDLES[2])
                if rng.random() < .75:
                    d.line((bx - 1, by - 2, bx + 2, by - 2), NEEDLES[rng.choice((4, 4, 5))])
        cluster(d, rng, x - 1, y + 1, 6 + level // 2, 5, NEEDLES)
    d.polygon([(47, 23), (49, 9 if not wide else 12), (51, 16), (55, 22),
               (50, 20), (53, 25)], NEEDLES[1])
    d.line([(47, 20), (49, 13), (50, 17)], NEEDLES[4])
    save(image, name)


def broadleaf(name, seed, willow=False):
    rng = Random(seed)
    image = blank((96, 100))
    d = ImageDraw.Draw(image)
    bark = WOOD if willow else ("#4b4540", "#776e5d", "#a59d83", "#cec1a5")
    trunks = [[(48, 94), (47, 75), (44, 61), (43, 40), (32, 25)],
              [(49, 93), (51, 75), (56, 62), (57, 48), (67, 30)],
              [(48, 76), (33, 58), (27, 37)]]
    for i, trunk in enumerate(trunks):
        d.line(trunk, bark[0], 7 if i == 0 else 5)
        d.line([(x - 1, y) for x, y in trunk], bark[2], 3 if i == 0 else 2)
        d.line([(x - 2, y) for x, y in trunk], bark[3])
    for y, x in [(70, 45), (77, 47), (85, 46), (62, 55), (67, 53), (90, 47)]:
        d.line((x - 1, y, x + (2 if willow else 3), y), bark[1])
    d.line([(36, 96), (43, 93), (48, 91), (53, 94), (60, 95)], bark[0], 2)
    if willow:
        lobes = [(19, 43, 13, 14), (70, 42, 15, 15), (37, 41, 21, 18),
                 (54, 41, 18, 17), (25, 31, 16, 12), (60, 27, 18, 13), (43, 24, 18, 13)]
        for x, y, w, h in lobes:
            for i in range(6):
                a = x + rng.randrange(-w + 2, w - 1)
                tip = y + rng.randrange(13, 30)
                d.line([(a, y), (a - 2, tip - 7), (a - 3, tip)], WILLOW[0], 3)
                d.line([(a - 1, y), (a - 3, tip - 8), (a - 3, tip - 2)], WILLOW[i % 3 + 2])
            cluster(d, rng, x, y, w, h, WILLOW)
    else:
        lobes = [(61, 55, 13, 12), (31, 49, 12, 12), (69, 42, 14, 13),
                 (53, 37, 14, 13), (27, 29, 13, 12), (42, 24, 14, 14),
                 (60, 24, 11, 11), (40, 39, 14, 11), (44, 16, 11, 10)]
        for x, y, w, h in lobes:
            cluster(d, rng, x, y, w, h, BIRCH)
    save(image, name)


def fern(d, rng, x, y, scale):
    for direction, length in [(-1, 13), (-.55, 16), (-.18, 18), (.4, 16), (1, 12)]:
        previous = (x, y)
        for i in range(1, length + 1):
            t = i / length
            sx = round(x + direction * t * t * 13 * scale)
            sy = round(y - (t * length - abs(direction) * t * t * 4) * scale)
            d.line((*previous, sx, sy), "#92a564" if direction < 0 else "#728d56")
            previous = (sx, sy)
            if i % 2 == 0:
                w = round(sin(t * pi) * 4 * scale)
                for sign in (-1, 1):
                    d.line((sx, sy, sx + sign * w, sy - 2), rng.choice(("#527342", "#679050", "#819b55")))


def understory(image, rng, kind, x, y):
    d = ImageDraw.Draw(image)
    if kind == "fern":
        fern(d, rng, x, y, rng.uniform(.64, 1.2))
    elif kind == "shrub":
        d.ellipse((x - 15, y - 4, x + 17, y + 4), "#344337a0")
        tones = ("#3c5140", "#4a6546", "#58784a", "#66884f", "#7f9959", "#90a961")
        for dx, dy, w, h in [(-11, -6, 8, 6), (6, -7, 12, 7), (-4, -12, 11, 8), (1, -7, 9, 7)]:
            cluster(d, rng, x + dx, y + dy, w, h, tones)
        if rng.random() < .48:
            for i in range(5):
                dx, dy = rng.randrange(-10, 10), rng.randrange(-14, -5)
                d.line((x + dx, y + dy, x + dx + 1, y + dy), "#b19470")
    elif kind == "mushroom":
        for i in range(rng.randrange(2, 5)):
            dx, dy = rng.randrange(-8, 9), rng.randrange(-3, 4)
            w, h = rng.randrange(2, 6), rng.randrange(3, 8)
            sx, sy = x + dx, y + dy
            d.line((sx, sy, sx, sy - h), "#d0b68c", 2)
            d.pieslice((sx - w, sy - h - 4, sx + w, sy - h + 3), 180, 360, "#a26951")
            d.line((sx - w + 1, sy - h - 2, sx + 1, sy - h - 2), "#cc9570")
    elif kind == "flower":
        tint = rng.choice(("#d3b67d", "#cab2a1", "#aaa0b0", "#dbd0ad"))
        for i in range(rng.randrange(4, 8)):
            sx, sy = x + rng.randrange(-13, 14), y + rng.randrange(-3, 4)
            direction, height = rng.choice((-1, 1)), rng.randrange(4, 10)
            tip = (sx + direction * 2, sy - height)
            d.line([(sx, sy), (sx, sy - 3), tip], "#627f46")
            d.line((sx, sy - 3, sx - direction * 3, sy - 5), "#81965b")
            d.line((tip[0] - 1, tip[1], tip[0] + 1, tip[1]), tint)
            d.point((tip[0], tip[1] - 1), tint)
    elif kind == "root":
        direction = rng.choice((-1, 1))
        for i in range(3):
            path = [(x, y + i), (x + direction * 5, y + i * 2),
                    (x + direction * 10, y + i * 3 - 2),
                    (x + direction * (13 + rng.randrange(7)), y + i * 5 - 3)]
            d.line(path, "#4b4437", 2)
            d.line([(u, v - 1) for u, v in path[1:]], "#806e51")
    else:
        for i in range(15):
            sx, sy = x + rng.randrange(-14, 15), y + rng.randrange(-6, 7)
            tint = rng.choice(("#7f7750", "#9a855b", "#a68a5b", "#6b6b49", "#887457"))
            d.line((sx, sy, sx + rng.randrange(1, 4), sy - 1), tint)


def grass_texture():
    image = blank((32, 22))
    d = ImageDraw.Draw(image)
    d.ellipse((5, 15, 27, 19), "#35483676")
    for x, lean, height, hue in [(8, -4, 7, "#7b9358"), (11, -4, 10, "#729355"),
                                 (14, -2, 14, "#9aab68"), (17, 2, 12, "#81995b"),
                                 (19, 5, 9, "#96a560"), (21, 6, 6, "#6b8450")]:
        d.polygon([(x - 1, 17), (x - 1, 13), (x + lean, 17 - height),
                   (x + 1, 14), (x + 1, 17)], "#496c44")
        d.line([(x, 16), (x, 13), (x + lean, 17 - height)], hue)
    save(image, "grass")


# Groves, garden verges and scree pockets. Keep the bridge, main roads,
# gathering places and the existing combat clearings open.
BEDS = {
    "forest": [(185, 262, "fern leaf mushroom"), (347, 227, "shrub fern leaf"),
               (428, 260, "fern mushroom root"), (569, 243, "fern shrub leaf"),
               (632, 399, "fern mushroom root"), (545, 470, "shrub fern leaf"),
               (934, 260, "fern mushroom shrub"), (1115, 218, "fern leaf mushroom"),
               (1195, 193, "fern leaf flower"), (995, 451, "fern mushroom leaf"),
               (1224, 424, "shrub root mushroom"), (1398, 405, "fern leaf shrub")],
    "oak": [(84, 271, "flower leaf"), (149, 271, "flower shrub"),
            (167, 361, "flower leaf"), (220, 361, "flower"),
            (299, 359, "shrub flower"), (395, 348, "flower"),
            (463, 349, "flower shrub"), (491, 433, "flower leaf"),
            (560, 271, "flower"), (562, 371, "flower leaf"),
            (675, 413, "shrub flower"), (1070, 391, "leaf flower"),
            (1357, 375, "shrub flower")],
    "wind": [(211, 258, "shrub leaf"), (303, 293, "flower leaf"),
             (336, 321, "flower"), (473, 316, "shrub flower"),
             (566, 323, "flower"), (536, 218, "leaf flower"),
             (639, 186, "flower shrub"), (719, 348, "flower leaf"),
             (976, 178, "shrub flower"), (1247, 258, "flower leaf"),
             (1048, 485, "shrub flower")],
    "hollow": [(387, 253, "root shrub"), (477, 286, "fern mushroom"),
               (542, 372, "shrub leaf root"), (695, 286, "shrub leaf"),
               (749, 377, "fern root"), (931, 442, "fern mushroom"),
               (1040, 399, "shrub root"), (1214, 449, "leaf shrub"),
               (1396, 372, "flower leaf")],
    "willow": [(690, 461, "flower shrub"), (835, 472, "flower leaf"),
               (752, 529, "fern leaf"), (963, 323, "flower"),
               (541, 269, "flower leaf"), (1259, 344, "shrub flower")],
}


def png(path):
    return Image.open(path).convert("RGBA")


def ground_and_layout(ground_source):
    save(png(ground_source / "wind_crowns.png"), "wind_crowns")
    p8r = png(ASSETS / "p8r_landscape" / "forest.png")
    detailed = set(re.findall(r"Vector2\((\d+),(\d+)\)", re.search(
        r"const TREES := \[(.*?)\]", (GAME / "presentation" / "p8_bridge_art.gd").read_text(), re.S)[1]))
    report = ["extends RefCounted", "## Generated by tools/bake_art02_nature.py.", "", "const TREES := {"]
    grass = ["", "const GRASS := {"]
    for index, (site, beds) in enumerate(BEDS.items()):
        rng = Random(83257 + index * 912)
        terrain = png(ASSETS / "regions" / (site + ".png"))
        patch = png(ground_source / (site + "_ground.png"))
        feet = [line.split(",") for line in (ground_source / (site + "_feet.txt")).read_text().splitlines()]
        report.append(f'\t&"{site}": [')
        grass.append(f'\t&"{site}": [')
        cover = blank(terrain.size)
        draw = ImageDraw.Draw(cover)
        for i, (fx, fy, *special) in enumerate(feet):
            inherited = site == "forest" and (fx, fy) in detailed
            x, y = int(fx), int(fy)
            art = special[0] if special else ("pine" if site in ("forest", "hollow") else "birch")
            if site == "willow" and (x + y) % 7 == 0:
                art = "willow"
            if not inherited:
                species = i if site == "wind" else ["pine", "birch", "willow"].index(art)
                report.append(f"\t\tVector3i({x}, {y}, {species}),")
            if site != "wind":
                for ox, oy, rx, ry, opacity in [(8, 3, 19, 6, 66), (3, 2, 12, 4, 55)]:
                    draw.ellipse((x + ox - rx, y + oy - ry, x + ox + rx, y + oy + ry), (37, 48, 38, opacity))
            if not inherited and site in ("forest", "hollow") and (x + y) % 3 == 0:
                understory(cover, rng, "root", x, y + 1)
        if site == "forest":
            # Keep the existing painted forest except where a remaining
            # tree footprint would show through a translucent edge.
            # The ground cutouts are composited above that layer at runtime.
            for x in range(316, 1408):
                for y in range(576):
                    if p8r.getpixel((x - 316, y))[3] >= 222:
                        patch.putpixel((x, y), (0, 0, 0, 0))
        if site == "forest":
            terrain.alpha_composite(p8r, (316, 0))
        elif site in ("oak", "wind"):
            pos = (28, 126) if site == "oak" else (188, 102)
            terrain.alpha_composite(png(ASSETS / "p8r_landscape" / (site + ".png")), pos)
        terrain.alpha_composite(patch)
        report.append("\t],")
        for cx, cy, mix in beds:
            kinds = mix.split()
            for i in range(6 if site == "forest" else 5):
                x, y = cx + rng.randrange(-26, 27), cy + rng.randrange(-13, 14)
                r, g, b, _ = terrain.getpixel((x, y))
                if g < r + 5 or g < b + 9:
                    continue
                understory(cover, rng, kinds[i % len(kinds)], x, y)
            for i in range(14 if site == "wind" else 10):
                x, y = cx + rng.randrange(-33, 34), cy + rng.randrange(-17, 18)
                r, g, b, _ = terrain.getpixel((x, y))
                if g < r + 5 or g < b + 9:
                    continue
                scale = rng.randrange(55, 111)
                grass.append(f"\t\tVector3i({x}, {y}, {scale}),")
        grass.append("\t],")
        terrain.alpha_composite(cover)
        save(terrain, site + "_ground")
    layout = "\n".join(report + ["}"] + grass + ["}", ""])
    (GAME / "presentation" / "art02_plant_layout.gd").write_text(layout, encoding="utf-8")


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("ground_source", type=Path, help="Output of the open-seam baker with --art02-ground")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    pine("pine", 9074, False)
    pine("scree_pine", 6017, True)
    broadleaf("birch", 4124)
    broadleaf("willow", 1355, willow=True)
    grass_texture()
    ground_and_layout(args.ground_source)


if __name__ == "__main__":
    main()
