"""Original pixel architecture at Carlos's existing building footprints."""

import math
import re
from random import Random

from PIL import Image, ImageDraw

from art03_landforms import LAYERS, shift


DARK = (49, 45, 39)
BEAM = (97, 74, 51)
GRAIN = (145, 113, 75)
RUBBLE = (92, 97, 81)
MORTAR = (65, 70, 61)
ROOFS = {
    "clay": (139, 81, 61),
    "slate": (85, 104, 105),
    "shake": (117, 94, 67),
    "straw": (150, 124, 75),
}


def masonry(draw, bounds, seed, stone=RUBBLE, course=6):
    left, top, right, bottom = bounds
    draw.rectangle(bounds, fill=MORTAR)
    rng = Random(seed)
    for y in range(top + 1, bottom, course):
        x = left + 1
        while x < right:
            w = min(right - x, rng.randrange(5, 14))
            end = min(bottom - 1, y + course - 2)
            color = shift(stone, rng.randrange(-13, 15) + (right - x) // 12)
            draw.rectangle((x, y, x + w - 1, end), fill=color)
            draw.line((x, y, x + w - 2, y), fill=shift(color, 19))
            if w > 6 and end > y + 1:
                draw.line((x + 2, end - 1, x + w - 3, end - 1), fill=shift(color, -13))
            x += w + 1


def roof(draw, coords, material, seed, shaded=False):
    """Stagger the finish on each separate projection plane."""
    color = shift(ROOFS[material], -22 if shaded else 0)
    xs, ys = zip(*coords)
    left, top, right, bottom = min(xs), min(ys), max(xs), max(ys)
    size = right - left + 1, bottom - top + 1
    stencil = Image.new("L", size)
    ImageDraw.Draw(stencil).polygon([(x - left, y - top) for x, y in coords], fill=255)
    paint = Image.new("RGBA", size, color)
    detail = ImageDraw.Draw(paint)
    rng = Random(seed)
    spacing = {"clay": 5, "slate": 6, "shake": 7, "straw": 4}[material]
    for row in range(1, size[1], spacing):
        detail.line((0, row, size[0], row + row // 18), fill=shift(color, -28))
        start = -rng.randrange(8)
        while start < size[0]:
            width = rng.randrange(4, 8) if material == "straw" else rng.randrange(6, 12)
            end = start + width - 2
            different = rng.randrange(-12, 15)
            detail.rectangle((start, row + 1, end, row + spacing - 1), fill=shift(color, different))
            detail.line((start + 1, row + 1, end, row + 1), fill=shift(color, different + 19))
            if width > 7:
                detail.line((start + 1, row + spacing - 1, end - 1, row + spacing - 1),
                            fill=shift(color, different - 12))
            start += width
    paint.putalpha(stencil)
    draw.alpha_composite(paint, (left, top))


def glass(ink, x, y, width=10, tall=11):
    ink.rectangle((x - 2, y - 2, x + width + 1, y + tall + 1), fill=DARK)
    ink.rectangle((x, y, x + width - 1, y + tall - 1), fill=(58, 75, 69))
    ink.line((x, y, x + width - 2, y), fill=(183, 149, 100))
    ink.polygon([(x + 1, y + 1), (x + width // 2, y + 1), (x + 1, y + tall - 2)], fill=(190, 161, 99))
    ink.line((x + width // 2, y, x + width // 2, y + tall), fill=BEAM)
    ink.line((x - 2, y + tall, x + width + 1, y + tall), fill=(150, 140, 109), width=2)


def portal(ink, x, y, width, height, closed=True):
    shoulder = max(4, width // 4)
    outer = [(x, y + height), (x, y + shoulder), (x + shoulder, y),
             (x + width - shoulder, y), (x + width, y + shoulder), (x + width, y + height)]
    ink.polygon(outer, fill=DARK)
    if closed:
        ink.polygon([(x + 2, y + height - 1), (x + 2, y + shoulder + 1),
                     (x + shoulder + 1, y + 2), (x + width - shoulder - 1, y + 2),
                     (x + width - 2, y + shoulder + 1), (x + width - 2, y + height - 1)], fill=BEAM)
        for px in range(x + 3, x + width - 1, 4):
            ink.line((px, y + shoulder + 2, px, y + height - 1), fill=GRAIN)
        for strap in (y + height // 3, y + height - 5):
            ink.line((x + 2, strap, x + width - 1, strap), fill=DARK, width=2)
        ink.point((x + width - 4, y + height // 2), fill=(209, 163, 86))
    return outer


def clear_cottage(image, turf, x, y):
    box = (x, y - 17, x + 81, y + 62)
    mask = Image.new("L", (81, 79))
    ink = ImageDraw.Draw(mask)
    ink.polygon([(0, 46), (24, 0), (56, 0), (80, 46)], fill=255)
    ink.rectangle((4, 37, 79, 78), fill=255)
    ink.rectangle((51, 0, 62, 24), fill=255)
    image.paste(turf.crop(box), box[:2], mask)


def cottage(image, turf, x, y, kind, seed, meadow):
    clear_cottage(image, turf, x, y)
    ink = ImageDraw.Draw(image)
    rng = Random(seed)
    wall = (175, 159, 125) if meadow else (193, 164, 121)
    if kind == "stone":
        wall = (137, 140, 116)
    ink.polygon([(x + 2, y + 53), (x + 68, y + 53), (x + 83, y + 62),
                 (x + 17, y + 63)], fill=(68, 75, 57))
    ink.rectangle((x + 7, y + 24, x + 73, y + 57), fill=DARK)
    ink.polygon([(x + 8, y + 24), (x + 63, y + 20), (x + 63, y + 53),
                 (x + 8, y + 55)], fill=wall)
    ink.polygon([(x + 64, y + 20), (x + 73, y + 26), (x + 73, y + 55),
                 (x + 64, y + 54)], fill=shift(wall, -32))
    if kind == "stone":
        masonry(ink, (x + 8, y + 29, x + 71, y + 55), seed, stone=wall)
    elif kind == "long":
        for row in range(y + 28, y + 55, 4):
            ink.line((x + 8, row, x + 67, row), fill=shift(wall, -23))
            ink.line((x + 13, row + 1, x + rng.randrange(27, 61), row + 1), fill=shift(wall, 10))
    else:
        for px in (x + 10, x + 29, x + 52, x + 67):
            ink.line((px, y + 27, px, y + 54), fill=BEAM, width=3)
        ink.line((x + 10, y + 51, x + 28, y + 31), fill=BEAM, width=2)
        ink.line((x + 55, y + 32, x + 67, y + 52), fill=BEAM, width=2)
    masonry(ink, (x + 7, y + 53, x + 73, y + 59), seed + 15, course=5)
    portal(ink, x + 34, y + 34, 14, 20)
    masonry(ink, (x + 32, y + 56, x + 51, y + 61), seed + 7, stone=LAYERS[4])
    glass(ink, x + 16, y + 36)
    glass(ink, x + 55, y + 35, 7, 10)
    if kind == "gable":
        front = [(x, y + 28), (x + 22, y - 24), (x + 47, y + 23), (x + 31, y + 30)]
        side = [(x + 22, y - 24), (x + 62, y - 13), (x + 80, y + 23), (x + 47, y + 23)]
        roof(image, side, "slate" if meadow else "clay", seed, True)
        roof(image, front, "slate" if meadow else "clay", seed + 1)
        ink.polygon([(x + 5, y + 28), (x + 23, y - 9), (x + 43, y + 27)], fill=shift(wall, -7))
        ink.line((x + 3, y + 28, x + 23, y - 12, x + 46, y + 28), fill=DARK, width=3)
        glass(ink, x + 20, y + 13, 6, 8)
    else:
        high = -13 if kind == "long" else -23
        ridge = [(x + 16, y + high), (x + 58, y + high + 5)]
        face = ridge + [(x + 80, y + 22), (x + 10, y + 28)]
        roof(image, face, {"stone": "straw", "long": "shake", "loft": "slate"}[kind], seed)
        roof(image, [(x, y + 24), ridge[0], (x + 10, y + 28)],
             "straw" if kind == "stone" else "shake", seed, True)
        ink.line((x, y + 25, x + 10, y + 29, x + 80, y + 23), fill=DARK, width=3)
        if kind == "loft":
            ink.polygon([(x + 33, y + 14), (x + 49, y - 9), (x + 65, y + 14)], fill=DARK)
            ink.polygon([(x + 37, y + 13), (x + 49, y - 5), (x + 60, y + 13)], fill=BEAM)
            glass(ink, x + 46, y + 4, 6, 6)
        if kind in ("stone", "long"):
            masonry(ink, (x + 55, y - 18, x + 64, y + 7), seed, stone=LAYERS[3], course=5)
            ink.line((x + 53, y - 19, x + 66, y - 19), fill=LAYERS[5], width=3)


def market(image, x, y, width, dye, seed):
    ink = ImageDraw.Draw(image)
    rng = Random(seed)
    ink.polygon([(x - 5, y + 29), (x + width, y + 27), (x + width + 5, y + 42),
                 (x - 3, y + 45)], fill=(103, 90, 65))
    ink.rectangle((x, y + 18, x + width - 1, y + 42), fill=DARK)
    for px in range(x + 3, x + width - 3, 5):
        ink.line((px, y + 25, px, y + 39), fill=shift(BEAM, rng.randrange(-5, 22)), width=3)
        ink.line((px + 1, y + 26, px + 1, y + 31), fill=GRAIN)
    for px in (x + 2, x + width - 5):
        ink.line((px, y - 14, px, y + 41), fill=DARK, width=4)
        ink.line((px - 1, y - 14, px - 1, y + 41), fill=GRAIN)
    for px in range(0, width, 6):
        color = dye if px % 12 == 0 else (195, 166, 117)
        right = min(width - 1, px + 5)
        ink.polygon([(x + px, y - 14), (x + right, y - 14),
                     (x + right - 1, y + 8), (x + px - 1, y + 8)], fill=color)
        ink.line((x + px, y + 5, x + right, y + 5), fill=shift(color, -28), width=3)
        ink.line((x + px, y - 13, x + right, y - 13), fill=shift(color, 24))
        ink.point((x + px + 2, y + 2), fill=shift(color, 15))
    ink.line((x, y + 20, x + width - 1, y + 20), fill=GRAIN, width=3)
    for px in range(x + 7, x + width - 5, 10):
        color = (152, 152, 122) if width > 50 else rng.choice([(210, 164, 72), (147, 94, 55)])
        ink.ellipse((px, y + 15, px + 5, y + 21), fill=color, outline=shift(color, -29))


def well(image, turf, x, y):
    box = (x - 23, y - 43, x + 24, y + 25)
    clear = Image.new("L", (47, 68))
    stencil = ImageDraw.Draw(clear)
    stencil.polygon([(0, 23), (13, 0), (34, 0), (46, 23)], fill=255)
    stencil.rectangle((5, 15, 41, 67), fill=255)
    image.paste(turf.crop(box), box[:2], clear)
    ink = ImageDraw.Draw(image)
    ink.ellipse((x - 20, y + 8, x + 22, y + 23), fill=(69, 79, 60))
    masonry(ink, (x - 15, y - 1, x + 15, y + 17), 156, course=6)
    ink.ellipse((x - 16, y - 9, x + 16, y + 7), fill=LAYERS[5])
    ink.ellipse((x - 12, y - 6, x + 12, y + 3), fill=(36, 56, 55))
    ink.line((x - 6, y, x + 8, y + 1), fill=(96, 133, 117))
    for px in (x - 14, x + 13):
        ink.line((px, y - 31, px, y + 8), fill=DARK, width=4)
        ink.line((px - 1, y - 30, px - 1, y + 5), fill=GRAIN)
    roof(image, [(x - 23, y - 19), (x - 3, y - 44), (x + 22, y - 19)], "shake", 936)
    ink.line((x - 23, y - 19, x + 22, y - 19), fill=DARK, width=2)
    ink.line((x + 1, y - 19, x + 1, y - 1), fill=(196, 172, 117))


def forge(image, x, y):
    ink = ImageDraw.Draw(image)
    masonry(ink, (x - 13, y - 24, x + 51, y + 13), 154, course=7)
    masonry(ink, (x - 6, y - 39, x + 15, y - 10), 347, stone=LAYERS[4])
    ink.line((x - 9, y - 38, x + 17, y - 38), fill=LAYERS[5], width=4)
    portal(ink, x - 7, y - 15, 25, 20, False)
    ink.polygon([(x - 1, y + 1), (x + 1, y - 8), (x + 5, y - 6),
                 (x + 7, y - 12), (x + 12, y - 6), (x + 15, y + 2)], fill=(184, 85, 49))
    ink.polygon([(x + 2, y + 1), (x + 6, y - 7), (x + 8, y - 3),
                 (x + 10, y - 8), (x + 12, y + 1)], fill=(245, 172, 77))
    roof(image, [(x + 20, y - 11), (x + 22, y - 27), (x + 47, y - 25),
                 (x + 55, y - 9)], "shake", 358)
    ink.polygon([(x + 25, y + 2), (x + 49, y + 1), (x + 45, y + 4),
                 (x + 41, y + 5), (x + 42, y + 9), (x + 33, y + 9),
                 (x + 34, y + 5)], fill=(65, 74, 74))
    ink.line((x + 25, y + 2, x + 49, y + 1), fill=(159, 157, 138), width=2)


def fence(image, x, y, width):
    ink = ImageDraw.Draw(image)
    for j in (2, 7):
        ink.line((x, y + j, x + width, y + j - 1), fill=BEAM, width=3)
        ink.line((x, y + j - 1, x + width, y + j - 2), fill=GRAIN)
    for px in range(x, x + width + 1, 12):
        ink.polygon([(px - 1, y + 13), (px - 1, y - 3), (px + 1, y - 5),
                     (px + 3, y - 2), (px + 3, y + 13)], fill=DARK)
        ink.line((px, y - 3, px, y + 11), fill=GRAIN)
        ink.point((px + 1, y + 4), fill=(169, 151, 113))


def bridge(image):
    ink = ImageDraw.Draw(image)
    rng = Random(24777)
    for x in range(673, 878, 6):
        stone = shift(BEAM, rng.randrange(15, 39))
        ink.rectangle((x, 284, x + 4, 326), fill=stone)
        ink.line((x, 285, x, 325), fill=shift(stone, 24))
        for _ in range(3):
            at = rng.randrange(286, 322)
            ink.line((x + 2, at, x + 2, at + rng.randrange(3, 9)), fill=shift(stone, -17))
        ink.point((x + 3, 288), fill=DARK)
        ink.point((x + 3, 323), fill=DARK)
    for y in (279, 328):
        ink.line((671, y + 3, 880, y + 3), fill=DARK, width=5)
        ink.line((672, y + 1, 879, y + 1), fill=GRAIN, width=2)
        for x in range(676, 879, 24):
            masonry(ink, (x - 2, y - 4, x + 5, y + 9), x, stone=LAYERS[3], course=6)
    for bounds in ((660, 274, 670, 286), (879, 322, 892, 337)):
        masonry(ink, bounds, bounds[0], stone=LAYERS[4], course=5)


def tower(image, x, y):
    ink = ImageDraw.Draw(image)
    rng = Random(23993)
    ink.ellipse((x - 43, y - 13, x + 43, y + 17), fill=(71, 79, 67))
    ink.ellipse((x - 36, y - 13, x + 35, y + 12), fill=LAYERS[4])
    for row in range(11):
        start = -31
        while start < 31:
            width = min(rng.randrange(6, 13), 31 - start)
            bow = round(4 * math.sqrt(max(0, 1 - ((start + width / 2) / 31) ** 2)))
            py = y - 79 + row * 7 + bow
            tone = shift(LAYERS[4], rng.randrange(-20, 14) - start // 2)
            ink.polygon([(x + start, py), (x + start + width - 2, py),
                         (x + start + width - 1, py + 5), (x + start, py + 6)], fill=tone)
            ink.line((x + start, py, x + start + width - 2, py), fill=shift(tone, 22))
            if width > 7 and row % 2:
                ink.line((x + start + 1, py + 5, x + start + 5, py + 4), fill=shift(tone, -16))
            start += width
    ink.ellipse((x - 35, y - 95, x + 35, y - 64), fill=LAYERS[3])
    ink.ellipse((x - 31, y - 94, x + 31, y - 69), fill=LAYERS[5])
    ink.ellipse((x - 24, y - 91, x + 24, y - 72), fill=(46, 59, 52))
    for part in (0, 2, 3, 5, 8, 10, 12, 13):
        theta = part * math.tau / 15
        px, py = x + round(30 * math.cos(theta)), y - 80 + round(13 * math.sin(theta))
        offset = rng.randrange(1, 7)
        masonry(ink, (px - 4, py - offset, px + 4, py + 4), part, stone=LAYERS[4], course=5)
    ink.rectangle((x - 5, y - 52, x + 4, y - 34), fill=(40, 51, 48))
    ink.line((x - 6, y - 33, x + 6, y - 33), fill=LAYERS[5], width=2)
    portal(ink, x - 10, y - 28, 20, 29)
    for layer in range(3):
        masonry(ink, (x - 15 - layer * 4, y + 2 + layer * 4,
                      x + 15 + layer * 4, y + 6 + layer * 4), 12 + layer, stone=LAYERS[4], course=4)
    for _ in range(48):
        px, py = x + rng.randrange(-29, -16), y - rng.randrange(6, 63)
        ink.line((px, py, px + rng.randrange(1, 5), py), fill=rng.choice([(100, 113, 77), (124, 133, 91)]))


def ruins(image, x, y):
    ink = ImageDraw.Draw(image)
    rng = Random(85021)
    for px, py, width in ((x - 47, y - 21, 33), (x + 23, y - 20, 25),
                           (x - 28, y + 1, 20), (x + 11, y + 10, 29)):
        masonry(ink, (px, py, px + width, py + rng.randrange(9, 15)), px, stone=LAYERS[4])
    for _ in range(25):
        px, py = x + rng.randrange(-41, 42), y + rng.randrange(-5, 23)
        tone = LAYERS[rng.randrange(2, 5)]
        ink.polygon([(px, py), (px + 2, py - 2), (px + 4, py - 1), (px + 5, py + 1)],
                    fill=tone)


def cave_entry(image):
    ink = ImageDraw.Draw(image)
    x, y = 1120, 288
    surround = [(x - 34, y), (x - 31, y - 25), (x - 19, y - 37),
                (x + 6, y - 42), (x + 25, y - 35), (x + 32, y - 24), (x + 34, y)]
    ink.polygon(surround, fill=LAYERS[2])
    for pos, width, high in ((-32, 11, 22), (22, 10, 25), (-24, 12, 29), (12, 12, 35),
                             (-13, 11, 35), (-2, 13, 38)):
        masonry(ink, (x + pos, y - high, x + pos + width, y - max(4, high - 15)),
                pos, stone=LAYERS[4], course=8)
    portal(ink, x - 22, y - 33, 44, 34, False)
    masonry(ink, (x - 23, y + 1, x + 23, y + 5), 133, stone=LAYERS[4], course=4)
    for px in (x - 30, x + 30):
        ink.line((px, y - 14, px, y), fill=BEAM, width=3)
        ink.rectangle((px - 2, y - 17, px + 2, y - 12), fill=(222, 164, 86), outline=DARK)


def calls(block, name, vector=True):
    pattern = rf"\t_{name}\(Vector2i\((\d+), (\d+)\)" if vector else rf"\t_{name}\((\d+), (\d+), (\d+)\)"
    return [tuple(map(int, point)) for point in re.findall(pattern, block)]


def apply(paintings, turf, design_path):
    design = design_path.read_text(encoding="utf-8")
    center = design.split("func _oak_center()", 1)[1].split("\nfunc ", 1)[0]
    for site in ("oak", "willow"):
        image = paintings[site]
        block = design.split(f"func paint_{site}(", 1)[1].split("\nfunc ", 1)[0]
        if site == "oak":
            block = center + block
        cottages = calls(block, "cottage")
        if site == "willow":
            cottages.extend([(547, 144), (1129, 434), (1401, 445)])
        for index, (x, y) in enumerate(cottages):
            kind = ("gable", "long", "stone", "loft")[(index + (1 if site == "willow" else 0)) % 4]
            cottage(image, turf[site], x, y, kind, x * 53 + y, site == "willow")
        for index, (x, y) in enumerate(calls(block, "stall")):
            color = ((152, 83, 60), (89, 119, 105)) if site == "oak" else ((94, 122, 119), (122, 131, 86))
            market(image, x, y, 68 if index == 0 else 41, color[index], x)
        for x, y in calls(block, "well"):
            well(image, turf[site], x, y)
        for x, y in calls(block, "forge"):
            forge(image, x, y)
        for x, y, width in calls(block, "fence", vector=False):
            fence(image, x, y, width)
        for x, y, width in calls(block, "stone_wall", vector=False):
            masonry(ImageDraw.Draw(image), (x, y, x + width, y + 9), x + y)
    bridge(paintings["forest"])
    tower(paintings["wind"], 410, 225)
    ruins(paintings["hollow"], 343, 392)
    cave_entry(paintings["hollow"])
