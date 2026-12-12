"""Road wear, sedimentary landforms and river ends for the ART-03 bake."""

import math
import re
from random import Random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from bake_art01_water import bed_pixel, bank_span


ROAD_WIDTHS = {"oak": (8, 31, 9, 13, 11, 6, 8, 8, 12),
               "forest": (31, 15, 15, 10), "wind": (22, 15),
               "willow": (31, 8, 11, 15, 8, 8, 8), "hollow": (13, 7, 7, 7, 7, 9)}
VILLAGE_LANES = [(8, [(177, 306), (179, 350), (204, 366), (207, 448)]),
                 (8, [(263, 309), (265, 352), (313, 368), (315, 454)]),
                 (8, [(461, 309), (460, 351), (517, 367), (518, 452)])]
LOCAL_PATHS = {
    "oak": VILLAGE_LANES + [(9, [(787, 307), (793, 364), (837, 397), (839, 448)])],
    "willow": VILLAGE_LANES + [(13, [(540, 307), (557, 278), (586, 244), (586, 204)]),
                               (11, [(1086, 307), (1104, 361), (1123, 411), (1123, 477)]),
                               (9, [(760, 306), (761, 252), (773, 214)])],
    "forest": [(7, [(188, 306), (208, 255), (278, 199), (321, 196)]),
               (7, [(1249, 306), (1284, 352), (1320, 408), (1315, 445)])],
}
LAYERS = ((55, 64, 62), (73, 79, 73), (90, 95, 83), (108, 111, 94),
          (131, 132, 109), (154, 153, 128), (177, 174, 145))


def road_routes(site, origin, resource):
    text = resource.read_text(encoding="utf-8")
    packed = re.search(r"^roads = (.*)$", text, re.M)[1]
    routes = list(LOCAL_PATHS.get(site, ()))
    for width, line in zip(ROAD_WIDTHS[site], re.findall(r"PackedVector2Array\((.*?)\)", packed), strict=True):
        coordinates = [int(value) for value in line.split(",")]
        points = [(x - origin[0], y - origin[1])
                  for x, y in zip(coordinates[::2], coordinates[1::2])]
        routes.append((width, points))
    return routes


def road_footprint(size, routes):
    best = np.full(size[::-1], 8.0)
    cross = np.zeros_like(best)
    scale = np.ones_like(best)
    for width, points in routes:
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            dx, dy = bx - ax, by - ay
            span = math.hypot(dx, dy)
            if not span:
                continue
            pad = width + 13
            left, top = max(0, min(ax, bx) - pad), max(0, min(ay, by) - pad)
            right, bottom = min(size[0], max(ax, bx) + pad), min(size[1], max(ay, by) + pad)
            if left >= right or top >= bottom:
                continue
            area = np.s_[top:bottom, left:right]
            x, y = np.meshgrid(np.arange(left, right) - ax, np.arange(top, bottom) - ay)
            distance = np.clip((x * dx + y * dy) / span, 0, span)
            d = np.hypot(x - distance * dx / span, y - distance * dy / span) / width
            owned = d < best[area]
            best[area][owned] = d[owned]
            cross[area][owned] = ((y * dx - x * dy) / span)[owned]
            scale[area][owned] = width
    return best, cross, scale


def road_surface(image, original, turf, routes, x, y, field, site):
    source = np.asarray(image)
    distance, cross, width = road_footprint(image.size, routes)
    r, g, b = original[..., :3].astype(np.int16).transpose((2, 0, 1))
    grass = turf & (g >= r + 6)
    old_road = ((r >= g - 2) & (g >= b + 13) & (r > 107) & (r < 216)
                & (r - g < 43) & (distance < 1.45))
    yy, xx = np.indices(distance.shape)
    if site == "hollow":
        nearby = np.asarray(Image.fromarray(old_road).convert("L").filter(ImageFilter.MaxFilter(7))) > 0
        old_road |= nearby & (distance < 0.96) & (r >= g - 2) & (g >= b + 11) & (r > 91)
    if site == "oak":
        old_road &= ~((xx > 269) & (xx < 442) & (yy > 216) & (yy < 335))
    if site == "forest":
        old_road &= ~((xx > 650) & (xx < 900) & (yy > 249) & (yy < 347))
    breakup = field(x, y, 166, 13, 9)
    grain = field(x, y, 73, 7, 4)
    coarse = field(x, y, 98, 76, 39)
    old_edge = np.asarray(Image.fromarray(old_road).convert("L").filter(ImageFilter.MaxFilter(9))) > 0
    new_edge = old_edge & grass & (distance > 0.82) & (distance < 1.18 + (breakup - 0.5) * 0.25)
    signed = np.abs(cross + (breakup - 0.5) * 3)
    rut = np.exp(-((signed - width * 0.42) / np.maximum(1.5, width * 0.09)) ** 2)
    rut *= np.clip((field(x, y, 103, 62, 22) - 0.25) * 2, 0, 1)
    verge = np.clip((distance - 0.68) * 1.8, 0, 0.8)
    base = np.array((166, 146, 107) if site in ("oak", "willow", "wind") else (154, 136, 101))
    border = np.minimum.reduce([xx, image.width - 1 - xx, yy, image.height - 1 - yy])
    blend = np.clip((border - 5) / 63, 0.0, 1.0)[..., None]
    base = base * blend + np.array((160, 141, 103)) * (1 - blend)
    hue = ((coarse - 0.5) * 12 + (breakup - 0.5) * 9 + (grain - 0.5) * 8
           - rut * np.where(width > 18, 11, 2) - verge * 24)
    material = np.clip(base + (np.round(hue / 3) * 3)[..., None], 0, 255).astype(np.uint8)
    result = source.copy()
    result[old_road, :3] = material[old_road]
    result[new_edge, :3] = ((material[new_edge].astype(float) + source[new_edge, :3].astype(float) * 2) / 3)
    art = Image.fromarray(result)
    ink = Image.new("RGBA", image.size)
    draw = ImageDraw.Draw(ink)
    rng = Random(60813 + sum(ord(letter) for letter in site))
    for _ in range(5200):
        px, py = rng.randrange(4, image.width - 6), rng.randrange(3, image.height - 3)
        if not old_road[py, px] or (breakup[py, px] < 0.51 and verge[py, px] < 0.26):
            continue
        n = rng.choice((1, 2, 2, 3, 4))
        tone = tuple(int(value) for value in material[py, px])
        draw.line((px, py, px + n, py), fill=shift(tone, -22))
        if n > 1:
            draw.line((px, py - 1, px + n - 1, py - 1), fill=shift(tone, 23))
    ink.putalpha(Image.composite(ink.getchannel("A"), Image.new("L", image.size),
                                 Image.fromarray(old_road).convert("L")))
    art.alpha_composite(ink)
    return art


def shift(color, amount):
    return tuple(max(0, min(255, int(value) + amount)) for value in color)


def rock_anchors(scene):
    data = scene.read_text(encoding="utf-8")
    shapes = re.findall(
        r'^\[node[^\n]+type="CollisionShape2D"[^\n]+\]\nposition = Vector2\(([^,]+), ([^)]+)\)\n'
        r'shape = SubResource\("Rect_(\d+)x10"\)', data, re.M)
    for px, py, width in shapes:
        width = int(width) + 4
        if 17 <= width <= 40:
            yield int(float(px)), round(float(py) + 1), width


def boulder(draw, x, y, w, seed, wet=False):
    rng = Random(seed)
    half = w // 2
    a, b = rng.randrange(-5, -1), rng.randrange(1, 6)
    left = (x - half, y + 3)
    rise = (x - half + 3, y - 6)
    high = (x + a - 2, y - 13)
    crest = (x + b + half // 3, y - 12)
    side = (x + half, y - 5)
    foot = (x + half, y + 4)
    center = (x + b, y - 5)
    draw.ellipse((x - half - 2, y, x + half + 4, y + 5), fill=(44, 53, 48, 170))
    draw.polygon([left, rise, high, crest, side, foot], fill=LAYERS[1])
    draw.polygon([rise, high, crest, center, (x - 3, y + 2), left], fill=LAYERS[4])
    draw.polygon([crest, side, foot, (x - 3, y + 2), center], fill=LAYERS[2])
    draw.polygon([rise, high, crest, (x + a + 2, y - 9), (x - half + 4, y - 4)], fill=LAYERS[5])
    draw.line([(x - half + 4, y - 7), high, (crest[0] - 2, crest[1])], fill=LAYERS[6])
    draw.line([(x - half + 3, y - 2), (x - 4, y - 4), center, (x + half - 2, y - 1)], fill=LAYERS[3])
    draw.line([(x - 4, y - 3), (x + 1, y - 3), (x + b, y - 4)], fill=LAYERS[5])
    for _ in range(9):
        px, py = x + rng.randrange(-half + 4, half - 3), y + rng.randrange(-7, 1)
        draw.line((px, py, px + rng.randrange(1, 4), py), fill=rng.choice(LAYERS[3:6]))
    if wet:
        draw.line([(left[0] + 1, y + 1), (x - 4, y), (x + 1, y + 2), (foot[0] - 2, y + 3)],
                  fill=(106, 126, 92), width=2)
        draw.line((x - half + 4, y - 5, x - 4, y - 6), fill=(123, 135, 92))


def taller_rock(image, outline, seed, field, height):
    """Paint angled bedding and discontinuous strata within an authored hull."""
    mask = Image.new("L", image.size)
    ImageDraw.Draw(mask).polygon(outline, fill=255)
    left, top, right, bottom = mask.getbbox()
    window = (left, top, right, bottom)
    stencil = np.asarray(mask.crop(window)) > 0
    yy, xx = np.indices(stencil.shape)
    x, y = xx + left, yy + top
    dapples = field(x, y, seed, 42, 26)
    faults = field(x, y, seed + 1, 24, 91)
    seam = y + x * 0.17 + (20 if height > 35 else 6) * faults
    spacing = 10 if height < 35 else 24
    bands = seam % spacing
    fractures = field(x + y * 0.3, y, seed + 2, 24, 64)
    top_of_face = np.argmax(stencil, axis=0)
    base_of_face = stencil.shape[0] - np.argmax(stencil[::-1], axis=0) - 1
    altitude = (yy - top_of_face) / np.maximum(1, base_of_face - top_of_face)
    left_face = 0.85 - (xx / stencil.shape[1]) * 0.85
    brightness = 2 + 2.8 * (1 - altitude) + left_face + (dapples - 0.5) * 2.1
    bedding = np.ones(stencil.shape) if height <= 35 else field(x, y, seed + 7, 93, 37)
    brightness -= np.where(bands < 1.8, 1.6 * bedding, 0.0)
    brightness += np.where((bands >= 1.8) & (bands < 3.1), bedding, 0.0)
    brightness -= np.where(fractures < 0.30, 0.8, 0.0)
    if height > 35:
        fissures = field(x + y * 0.38, y, seed + 9, 42, 84)
        brightness -= np.where((fissures < 0.29) & (dapples < 0.63), 0.9, 0.0)
    pigment = np.array(LAYERS)[np.clip(brightness.astype(int), 0, 6)]
    pigment = np.clip(pigment + (dapples[..., None] - 0.5) * 16, 0, 255).astype(np.uint8)
    rgba = np.dstack((pigment, np.where(stencil, 255, 0).astype(np.uint8)))
    image.alpha_composite(Image.fromarray(rgba), (left, top))


def plateau_faces(image, design, field):
    # This is the same visual outline passed to the existing plateau painter.
    block = design.read_text(encoding="utf-8")
    for index, coordinates in enumerate(re.findall(r"\t_cliff\(\[([^\n]+)\]\)", block)):
        outline = [(int(x), int(y)) for x, y in re.findall(r"Vector2i\((\d+),(\d+)\)", coordinates)]
        for a, b in zip(outline, outline[1:] + outline[:1]):
            if a[0] > b[0]:
                a_top, b_top = (a[0], a[1] - 17), (b[0], b[1] - 17)
                taller_rock(image, [a, b, b_top, a_top], 432 + index, field, 18)


def river_ends(paintings, field):
    # Bake the old connected water footprint as one strip across both joins.
    # ART-01 still animates the river and takes this artwork as its end blend.
    left, right = 618, 900
    shape = Image.new("L", (right-left, 784))
    silhouette = ImageDraw.Draw(shape)
    north = [(657, 576), (648, 553), (640, 530), (648, 511), (675, 498),
             (708, 500), (738, 515), (761, 543), (755, 576)]
    south = [(753, 0), (854, 0), (869, 26), (860, 64), (832, 90), (802, 100),
             (773, 83), (748, 52), (738, 25)]
    # Use the original basin slopes and the ART-01 banks on one raster so the
    # seam has neither a separately outlined end cap nor a change in depth.
    silhouette.polygon([(x-left, y-480) for x, y in north], fill=255)
    silhouette.polygon([(x-left, y+672) for x, y in south], fill=255)
    for row in range(576):
        west, east = bank_span(row)
        silhouette.line((round(west)-left, row+96, round(east)-left, row+96), fill=255)
    wet = np.asarray(shape) != 0
    yy, xx = np.indices(wet.shape)
    x, y = xx + left, yy - 96
    edge = shape
    distance = np.full(wet.shape, 18, dtype=int)
    for n in range(1, 18):
        edge = edge.filter(ImageFilter.MinFilter(3))
        distance[(np.asarray(edge) == 0) & (distance == 18)] = n
    original = np.concatenate([np.asarray(paintings["willow"])[480:, left:right],
                               np.asarray(paintings["forest"])[:, left:right],
                               np.asarray(paintings["hollow"])[:112, left:right]])
    rendered = original.copy()
    main = (y >= 0) & (y < 576)
    ends = ~main | (y < 76) | (y >= 500)
    safe = wet & ends
    weather = field(x, y, 110, 14, 10)
    for py, px in zip(*np.nonzero(safe)):
        depth = distance[py, px] + (weather[py, px] - 0.5) * 3.0
        color, _ = bed_pixel(int(x[py, px]), int(y[py, px]), depth, False)
        rendered[py, px, :3] = color
    outer = shape
    runout = np.zeros(wet.shape)
    for n in range(1, 12):
        outer = outer.filter(ImageFilter.MaxFilter(3))
        runout[(np.asarray(outer) != 0) & ~wet & (runout == 0)] = 1.0 - n / 12
    watercolor = field(x, y, 61, 16, 11)
    shore = (runout > 0) & ends
    weight = (runout[shore] * (0.58 + 0.30 * watercolor[shore]))[..., None]
    rendered[shore, :3] = original[shore, :3] * (1 - weight) + np.array((123, 109, 79)) * weight
    art = Image.fromarray(rendered)
    draw = ImageDraw.Draw(art)
    rng = Random(81642)
    for _ in range(1900):
        px, py = rng.randrange(4, wet.shape[1] - 7), rng.randrange(2, wet.shape[0] - 2)
        if safe[py, px] and distance[py, px] < 10 and watercolor[py, px] > 0.50:
            color = tuple(rendered[py, px, :3])
            if np.all(wet[py, px:px + 3]):
                draw.line((px, py, px + 2, py), fill=shift(color, 16))
                draw.point((px + 1, py + 1), fill=shift(color, -13))
        elif shore[py, px] and watercolor[py, px] > 0.70:
            color = tuple(rendered[py, px, :3])
            draw.line((px, py, px + 2, py), fill=shift(color, -19))
            if py % 4 == 0:
                draw.line((px, py, px - 1, py - 5), fill=(106, 119, 77))
    for name, area, at in (("willow", (0, 0, right-left, 96), (left, 480)),
                           ("forest", (0, 96, right-left, 672), (left, 0)),
                           ("hollow", (0, 672, right-left, 784), (left, 0))):
        paintings[name].paste(art.crop(area), at)


def oak_perimeter(painting, hollow, field):
    # The camera covers the enclosing rectangle while oak ends at y=576.
    # Give its south shelf and narrow west overscan their own visible ground.
    yy, xx = np.indices((224, 1584))
    x, y = xx - 48, yy + 576
    h = field(x, y, 48, 76, 41)
    st = field(x, y, 57, 21, 14)
    ledge = np.minimum(1.0, yy / 200)
    start = np.array((86, 104, 76))
    end = np.array((47, 62, 54))
    colors = start + (end - start) * ledge[..., None] + ((h - 0.5) * 19 + st * 5)[..., None]
    hollow_edge = np.asarray(hollow)[:224, :12, :3].mean(axis=1)
    meeting = np.clip((xx - 1430) / 154, 0, 1)[..., None] * 0.82
    colors = colors * (1 - meeting) + hollow_edge[:, None, :] * meeting
    result = Image.fromarray(np.dstack((colors.astype(np.uint8), np.full(yy.shape, 255, dtype=np.uint8))))
    rng = Random(33402)
    draw = ImageDraw.Draw(result)
    rim = Image.new("RGBA", (1584, 42))
    cut = ImageDraw.Draw(rim)
    profile = [(px, 9 + round(4 * math.sin(px / 48)) + rng.randrange(-2, 3))
               for px in range(0, 1590, 12)]
    toe = [(px, py + rng.randrange(12, 25)) for px, py in profile]
    cut.polygon(profile + toe[::-1], fill=(64, 72, 61))
    cut.polygon(profile + [(px, py - 4) for px, py in toe[::-1]], fill=(82, 90, 73))
    cut.line(profile, fill=(110, 121, 91), width=2)
    for (px, top), (_, bottom) in zip(profile, toe):
        bend = rng.randrange(-4, 5)
        if px % 36 != 0:
            cut.line((px, top + 3, px + bend, bottom - 5), fill=(58, 67, 57))
        cut.line((px + 2, top + 7, px + 9, top + 9), fill=(102, 108, 84))
    grass_edge = painting.crop((0, 566, 1536, 567))
    for py in range(568, 576):
        painting.paste(grass_edge, (0, py))
    painting.alpha_composite(rim.crop((48, 0, 1584, 13)), (0, 563))
    result.alpha_composite(rim.crop((0, 13, 1584, 42)), (0, 0))
    for _ in range(340):
        px, py = rng.randrange(6, 1580), rng.randrange(32, 221)
        color = tuple(colors[py, px].astype(int))
        draw.line((px - 4, py, px + 2, py - 1), fill=shift(color, -12))
        draw.line((px, py - 1, px - 2, py - 5), fill=shift(color, 12))
    west = Image.new("RGBA", (48, 576))
    west_draw = ImageDraw.Draw(west)
    for py in range(576):
        reference = painting.getpixel((8, py))[:3]
        for px in range(48):
            color = tuple(round(value * 0.4 + other * 0.6) for value, other in zip(reference, (65, 82, 65)))
            west_draw.point((px, py), fill=shift(color, round((px - 47) / 4)))
    return result, west
