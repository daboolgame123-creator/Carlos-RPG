"""Bake Carlos's original pixel river and pools using Pillow.

The old maps supply the shoreline coordinates, occlusion, and local palette.
The outputs are presentation overlays. No map or collision is rewritten.
"""
from math import cos, hypot, sin, tau
from random import Random

from PIL import Image, ImageDraw

from bake_p8_bridge import (
    LEGACY_ROCK, LEGACY_TREE, ROOT, SPRING, bank_span, blend, coherent,
    feet, inside_depth, smooth01, tinted,
)

OUT = ROOT / "art01_water"
HOLLOW = [(755, 415), (780, 391), (824, 387), (880, 395), (915, 423),
          (912, 457), (870, 477), (811, 475), (769, 453)]
SITES = {
    "river": ((631, 0, 886, 576), []),
    "spring": ((1098, 101, 1235, 190), SPRING),
    "hollow": ((737, 369, 934, 494), HOLLOW),
}
RIVER_ROCKS = [(744, 114, 12, 7), (780, 152, 8, 5), (711, 216, 13, 7),
               (802, 247, 10, 6), (824, 364, 16, 8), (753, 407, 9, 6),
               (786, 460, 13, 8), (728, 503, 10, 5)]
INHERITED_PROPS = LEGACY_ROCK | LEGACY_TREE | {(93, 89, 74), (36, 48, 40)}


def channel(value):
    return round(255 * max(0.0, min(1.0, value)))


def distance_and_flow(x, y, outline):
    if outline:
        distance = inside_depth(x, y, outline)
        return distance, 0.0, 0.0
    west, east = bank_span(y)
    # The derivative of a smoothed blend of both banks gives a flow
    # direction. Gradually turn with the near bank, even on either bend.
    before, after = max(0, y - 16), min(576, y + 16)
    west_before, east_before = bank_span(before)
    west_after, east_after = bank_span(after)
    across = min(1.0, max(0.0, (x - west) / (east - west)))
    dx = ((west_after - west_before) * (1 - across)
          + (east_after - east_before) * across) / (after - before)
    distance = min(x - west, east - x) / hypot(dx, 1)
    rate = (0.42 + 0.55 * smooth01(distance / 32)) / hypot(dx, 1)
    return distance, dx * rate, rate


def bed_pixel(x, y, distance, river):
    noise = coherent(x, y, 17) * 0.68 + coherent(x, y, 39) * 0.32
    grain = coherent(x, y, 3)
    depth = smooth01((distance + noise * 8) / (33 if river else 24))
    if distance < 1.5:
        ground = blend((77, 92, 60), (129, 108, 74),
                       smooth01((distance + 11) / 13) * (0.62 + 0.38 * smooth01(noise + 0.4)))
        mud = blend(ground, (91, 102, 77), smooth01((distance + 3) / 5))
        return tinted(mud, (noise * 16 + grain * 12,) * 3), depth
    shallow = blend((112, 141, 117), (84, 153, 141), smooth01((distance - 2) / 14))
    deep = (32, 82, 100) if river else (29, 78, 89)
    color = blend(shallow, deep, depth)
    soil = blend(color, (124, 135, 104), smooth01((noise - 0.12) * 1.9) * (1 - depth) * 0.43)
    return tinted(soil, (noise * 18 + grain * 4,) * 3), depth


def stone(draw, x, y, w, h, color):
    outline = [(x - w // 2, y), (x - w // 3, y - h + 1), (x + w // 5, y - h),
               (x + w // 2, y - h // 2), (x + w // 2 - 1, y + 1), (x - w // 5, y + 2)]
    draw.polygon(outline, tinted(color, (-21, -20, -16)))
    draw.polygon([outline[0], outline[1], outline[2], outline[3], (x + w // 6, y - 1)], color)
    draw.line([outline[1], outline[2], (x + w // 5 + 1, y - h + 1)],
              fill=tinted(color, (16, 15, 12)))
    if h >= 5:
        draw.polygon([(x - w // 3, y - 1), (x - w // 8, y - h + 1),
                      (x + w // 4, y - h // 2), (x + w // 7, y)], tinted(color, (8, 10, 6)))


def draw_details(art, flow, box, edge, active, foreground, river, rnd):
    left, top, right, bottom = box
    draw = ImageDraw.Draw(art)
    for _ in range(2650 if river else 770):
        x, y = rnd.randrange(7, right - left - 7), rnd.randrange(8, bottom - top - 6)
        d = edge[x, y]
        if not active[x, y] or not -10 < d < 20:
            continue
        # Gravel collects in patches and disappears into the deeper bed.
        patch = coherent(x + left, y + top, 18)
        if rnd.random() > (0.22 + max(0, patch) * 0.6) * (1 - smooth01((d - 8) / 14)):
            continue
        w = rnd.choice((2, 3, 3, 4, 5, 6))
        h = rnd.choice((1, 2, 2, 3))
        mean = art.getpixel((x, y))
        color = tinted(mean[:3], (rnd.randint(-14, 20), rnd.randint(-17, 11), rnd.randint(-17, 9)))
        stone(draw, x, y, w, h, color)
    for _ in range(260 if river else 83):
        x, y = rnd.randrange(9, right - left - 9), rnd.randrange(15, bottom - top - 8)
        d = edge[x, y]
        if not active[x, y] or not -11 < d < 4 or coherent(x + left, y + top, 23) < -0.08:
            continue
        # Roots and rushes are clustered, with full-length stems on land.
        if d < -4 and rnd.randrange(4) == 0:
            sign = rnd.choice((-1, 1))
            draw.line([(x - sign * 4, y - 3), (x, y), (x + sign * 5, y + 2)], fill=(74, 63, 48), width=2)
            draw.line([(x, y), (x + sign * 2, y + 4)], fill=(104, 85, 58))
        else:
            for j in range(rnd.randrange(3, 7)):
                sx = x + rnd.randrange(-3, 4)
                tip = sx + rnd.randrange(-4, 5)
                height = rnd.randrange(3, 10 if d > -3 else 14)
                ink = rnd.choice(((64, 83, 50), (86, 105, 54), (115, 125, 67), (142, 144, 81)))
                draw.line([(sx, y + j % 2), (sx, y - height // 2), (tip, y - height)], fill=ink)
                if height > 9 and j % 3 == 0:
                    draw.line([(tip, y - height), (tip, y - height - 2)], fill=(111, 88, 55))
    for world_x, world_y, w, h in RIVER_ROCKS if river else []:
        x, y = world_x - left, world_y - top
        stone(draw, x, y, w, h, (99, 116, 105))
        for yy in range(y-h, y+3):
            for xx in range(x-w//2, x+w//2+1):
                if art.getpixel((xx, yy))[:3] in [(99, 116, 105), (78, 96, 89), (115, 131, 117), (107, 126, 111)]:
                    flow.putpixel((xx, yy), (128, 128, 0, 0))
        for yy in range(y - h - 4, y + 17):
            for xx in range(x - w, x + w + 1):
                dist = hypot((xx - x) / (w * 0.64), (yy - y) / (h + 5))
                strength = smooth01(1 - abs(dist - 1) / 0.41)
                trail = smooth01((yy - y) / 6) * smooth01((y + 17 - yy) / 12)
                trail *= smooth01(1 - abs(xx - x + (yy-y)*0.2) / 4)
                r, g, b, _ = foreground.getpixel((xx, yy))
                patch = smooth01(0.54 + coherent(xx, yy, 3))
                foreground.putpixel((xx, yy), (r, g, b, channel(max(strength * 0.64, trail * 0.74) * patch)))


def reflect(box, site, art, flow, effects, inherited):
    left, top, right, bottom = box
    mask = Image.new("L", art.size)
    if site == "river":
        for index, (x, y) in enumerate(feet("TREES", "Rect_8x16")):
            west, east = bank_span(y)
            if min(abs(x - west), abs(x - east)) > 68:
                continue
            alder = index % 3 != 1
            image = Image.open(ROOT / "p8_bridge" / ("alder.png" if alder else "oak.png"))
            silhouette = image.convert("RGBA").getchannel("A").transpose(Image.Transpose.FLIP_TOP_BOTTOM)
            silhouette = silhouette.resize((silhouette.width, round(silhouette.height * 0.55)))
            toward = 24 if x < west else -24
            mask.paste(182, (x-left-silhouette.width//2+toward, y-top-2), silhouette)
    for y in range(bottom - top):
        world_y = y + top
        for x in range(right - left):
            if not flow.getpixel((x, y))[3]:
                continue
            world_x = x + left
            tree = mask.getpixel((x, y))
            bridge = lamp = 0
            if site == "river":
                if 339 <= world_y < 391:
                    mirror_y = 339 - round((world_y - 339) * 2.0)
                    r, g, b = inherited.getpixel((world_x, mirror_y))[:3]
                    if r - b > 20:
                        bridge = channel((1 - smooth01((world_y - 339) / 51)) * (0.35 + r / 410))
                for lamp_x, lamp_y in [(672, 252), (876, 314)]:
                    dy = world_y - lamp_y
                    if 0 < dy < 124:
                        dx = abs(world_x - lamp_x - (14 + 0.42 * dy) * (1 if lamp_x < 740 else -1))
                        glow = smooth01(1 - dx / (13 + dy * 0.22))
                        lamp = max(lamp, channel(glow * smooth01((dy - 7) / 35) * smooth01(1 - dy / 124)))
            _, _, _, foam = effects.getpixel((x, y))
            effects.putpixel((x, y), (tree, bridge, lamp, foam))


def bake_site(site, box, outline, inherited):
    left, top, right, bottom = box
    size = right - left, bottom - top
    art = Image.new("RGBA", size)
    flow = Image.new("RGBA", size, (128, 128, 0, 0))
    effects = Image.new("RGBA", size)
    active, edge = {}, {}
    river = site == "river"
    keep = Image.new("1", size)
    for y in range(top, bottom):
        for x in range(left, right):
            point = x-left, y-top
            old = inherited.getpixel((x, y))[:3]
            distance, u, v = distance_and_flow(x, y, outline)
            distance += coherent(x, y, 9) * 2 + coherent(x, y, 23) * 3
            edge[point] = distance
            blocked = (river and 271 <= y <= 341 and 657 <= x <= 894
                       or old in INHERITED_PROPS)
            eligible = distance > -14 and not blocked
            active[point] = eligible
            keep.putpixel(point, eligible)
            if not eligible:
                continue
            tint, depth = bed_pixel(x, y, distance, river)
            taper = smooth01(min(y, bottom - 1 - y) / 18) if river else 1
            feather = smooth01((distance + 14) / 11)
            dither = ((x * 13 ^ y * 17) % 11 - 5) * min(feather, 1 - feather) * 0.14
            opacity = taper * (feather + dither)
            art.putpixel(point, (*tint, channel(opacity)))
            wet = taper * smooth01((distance - 0.5) / 4)
            flow.putpixel(point, (channel(0.5 + u * 0.5), channel(0.5 + v * 0.5),
                                  channel(depth), channel(wet)))
    draw_details(art, flow, box, edge, active, effects, river, Random(9810 + left))
    # Clip details to the authorized bank extent and existing occluders.
    for y in range(size[1]):
        for x in range(size[0]):
            if not keep.getpixel((x, y)):
                art.putpixel((x, y), (0, 0, 0, 0))
            elif river and min(y, size[1] - 1 - y) < 18:
                r, g, b, a = art.getpixel((x, y))
                art.putpixel((x, y), (r, g, b, min(a, channel(smooth01(min(y, size[1] - 1 - y) / 18)))))
    reflect(box, site, art, flow, effects, inherited)
    for name, image in [("bed", art), ("flow", flow), ("effects", effects)]:
        if name != "effects" or river:
            image.save(OUT / f"{site}_{name}.png", optimize=True)


def bake_ripples():
    # Two seeded populations of chipped, tapered strokes in separate channels.
    # The texture wraps during advection and contains no external imagery.
    size = 160, 128
    rnd = Random(131714)
    channels = []
    for count, low, high in [(142, 4, 18), (58, 12, 43)]:
        tile = Image.new("L", size)
        draw = ImageDraw.Draw(tile)
        for _ in range(count):
            x, y = rnd.randrange(size[0]), rnd.randrange(size[1])
            width = rnd.randrange(low, high)
            slope = rnd.choice((-1, 0, 0, 1))
            value = rnd.randrange(80, 219)
            for dx in range(width):
                if dx > 1 and rnd.random() < 0.10:
                    continue
                arch = round(sin(dx / width * tau * 0.5) * (width / 15))
                at = (x + dx) % size[0], (y + arch + round(dx / width * slope)) % size[1]
                taper = smooth01(min(dx + 1, width - dx) / 5)
                draw.point(at, round(value * taper))
        channels.append(tile)
    Image.merge("RGB", (*channels, Image.new("L", size))).save(OUT / "ripples.png", optimize=True)


def main():
    OUT.mkdir(exist_ok=True)
    forest = Image.open(ROOT / "regions" / "forest.png").convert("RGBA")
    forest.alpha_composite(Image.open(ROOT / "p8r_landscape" / "forest.png").convert("RGBA"), (316, 0))
    hollow = Image.open(ROOT / "regions" / "hollow.png").convert("RGBA")
    for site, (box, outline) in SITES.items():
        bake_site(site, box, outline, hollow if site == "hollow" else forest)
    bake_ripples()


if __name__ == "__main__":
    main()
