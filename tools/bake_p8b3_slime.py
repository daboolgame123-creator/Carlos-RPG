#!/usr/bin/env python3
"""Paint the named gel key cels on the common 56x48 native atlas grid.

This script is the editable source, outside the game export. No imported
images, per-frame geometry transforms, post scaling, or runtime dependencies.
"""
from pathlib import Path

from PIL import Image, ImageDraw


CELL = (56, 48)
PIVOT = (28, 43)
# Coordinates relative to the unchanged ground plane. Each silhouette is a
# separately keyed contour. y <= 0 during grounded poses, not a moved collider.
STAND = [(-16, -2), (-16, -6), (-14, -9), (-13, -13), (-10, -16), (-6, -20), (-1, -21),
         (5, -20), (9, -17), (12, -13), (14, -11), (14, -7), (17, -4), (16, -1), (10, 0), (-10, 0)]
MOVE0 = [(-17, -2), (-18, -5), (-15, -8), (-13, -14), (-9, -16), (-5, -19), (2, -20),
         (7, -18), (9, -14), (14, -12), (16, -9), (17, -5), (18, -2), (14, 0), (-12, 0)]
MOVE1 = [(-15, -3), (-16, -6), (-15, -10), (-12, -12), (-10, -17), (-5, -21), (0, -22),
         (5, -21), (8, -19), (11, -15), (12, -11), (15, -7), (16, -3), (12, 0), (-10, 0)]
MOVE2 = [(-14, -2), (-15, -5), (-13, -10), (-13, -14), (-10, -18), (-8, -21), (-2, -22),
         (3, -22), (7, -19), (10, -16), (13, -11), (15, -9), (17, -4), (16, -1), (10, 0), (-9, 0)]
MOVE3 = [(-17, -3), (-17, -6), (-14, -8), (-11, -13), (-8, -16), (-3, -19), (3, -19),
         (8, -18), (12, -14), (13, -10), (16, -8), (17, -4), (17, -1), (12, 0), (-12, 0)]
LOAD0 = [(-17, -2), (-18, -6), (-15, -9), (-13, -13), (-9, -15), (-4, -17), (0, -18),
         (6, -17), (10, -15), (13, -10), (17, -8), (18, -4), (16, -1), (12, 0), (-11, 0)]
LOAD1 = [(-19, -2), (-19, -6), (-16, -8), (-14, -11), (-9, -13), (-3, -15), (3, -15),
         (9, -14), (13, -12), (14, -9), (18, -7), (19, -4), (17, -1), (10, 0), (-12, 0)]
LOAD2 = [(-20, -2), (-20, -6), (-17, -9), (-13, -10), (-10, -12), (-4, -14), (4, -14),
         (8, -12), (13, -11), (17, -8), (20, -5), (19, -2), (15, 0), (-15, 0)]
HIT0 = [(-19, -2), (-18, -7), (-15, -10), (-13, -16), (-10, -16), (-9, -19), (-5, -21),
        (-2, -25), (0, -27), (3, -23), (7, -22), (11, -19), (13, -15), (15, -10),
        (19, -6), (20, -3), (17, -1), (12, 0), (-13, 0)]
HIT1 = [(-17, -2), (-18, -6), (-14, -10), (-11, -16), (-8, -18), (-6, -22), (-1, -25),
        (4, -24), (7, -20), (10, -17), (14, -14), (14, -10), (19, -5), (18, -2), (14, 0), (-12, 0)]
RECOVER0 = [(-19, -2), (-20, -6), (-17, -8), (-13, -12), (-8, -14), (-5, -18), (0, -19),
            (6, -17), (11, -13), (15, -11), (17, -9), (19, -4), (17, -1), (12, 0), (-14, 0)]
RECOVER1 = [(-16, -2), (-17, -6), (-14, -9), (-12, -13), (-8, -17), (-3, -19), (3, -19),
            (8, -17), (12, -14), (14, -9), (17, -5), (16, -2), (12, 0), (-12, 0)]
PUDDLE = [(-16, -2), (-14, -5), (-10, -7), (-4, -6), (1, -8), (5, -7), (10, -6),
          (15, -6), (17, -3), (15, -1), (10, 1), (1, 1), (-9, 0), (-14, 0)]
# Dedicated highlight ridges and individual core landmarks, not a resized
# copy of an idle texture. Remaining facets are painted into each silhouette.
# tuple: contour, ridge points, core center, core state
CELS = [
    (STAND, [(-10,-15),(-6,-17),(-3,-18),(1,-18),(4,-17)], (1,-10), "idle"),
    (MOVE0, [(-11,-13),(-8,-15),(-4,-16),(0,-17),(4,-16)], (-1,-9), "idle"),
    (MOVE1, [(-9,-15),(-6,-18),(-3,-19),(1,-19),(5,-18)], (0,-11), "idle"),
    (MOVE2, [(-10,-16),(-7,-19),(-3,-20),(2,-20),(5,-18)], (2,-11), "idle"),
    (MOVE3, [(-10,-12),(-6,-15),(-2,-16),(3,-16),(6,-15)], (2,-9), "idle"),
    (LOAD0, [(-13,-11),(-10,-13),(-5,-14),(0,-15),(4,-14)], (0,-9), "load"),
    (LOAD1, [(-13,-9),(-9,-11),(-4,-12),(1,-13),(5,-12)], (0,-7), "hot"),
    (LOAD2, [(-14,-8),(-9,-10),(-5,-11),(1,-11),(7,-10)], (0,-6), "hot"),
    (HIT0, [(-10,-14),(-8,-17),(-5,-18),(-2,-20),(-1,-23)], (0,-14), "break"),
    (HIT1, [(-10,-15),(-8,-16),(-6,-19),(-2,-21),(1,-22)], (2,-12), "break"),
    (RECOVER0, [(-12,-11),(-7,-13),(-4,-15),(0,-16),(4,-15)], (-1,-8), "cool"),
    (RECOVER1, [(-9,-13),(-5,-16),(-1,-17),(3,-16),(6,-16)], (1,-8), "idle"),
    (PUDDLE, [(-11,-4),(-8,-5),(-4,-4),(-1,-4),(3,-5),(7,-4)], (0,-3), "dead"),
]
EDGE = (31, 45, 40, 255)
RIM = (49, 88, 71, 255)
TINT = [(57,92,69,255),(70,108,79,255),(86,127,94,255),(102,142,110,255),
        (125,158,119,255),(146,170,129,255),(161,184,144,255)]


def rel(point):
    return point[0] + PIVOT[0], point[1] + PIVOT[1]


def shade(x, y):
    # Native-pixel bands of moss green over muted translucent-looking amber.
    level = 4 if x + y < -19 else 3
    if x + y < -26:
        level += 1
    if x > 6 or y > -6:
        level -= 1
    if x > 10 and y > -9:
        level -= 1
    if (x * 29 + y * 11 + (x // 3) * 17) % 41 < 5:
        level += 1
    return TINT[max(0, min(len(TINT)-1, level))]


def cel(index, facing):
    contour, ridge, (cx, cy), state = CELS[index]
    mask = Image.new("1", CELL)
    ImageDraw.Draw(mask).polygon([rel(p) for p in contour], fill=1)
    image = Image.new("RGBA", CELL)
    pixels, stencil = image.load(), mask.load()
    for py in range(1, CELL[1]-1):
        for px in range(1, CELL[0]-1):
            if not stencil[px, py]:
                continue
            x, y = px-PIVOT[0], py-PIVOT[1]
            if not all(stencil[px+dx,py+dy] for dx,dy in [(-1,0),(1,0),(0,-1),(0,1)]):
                tone = EDGE
            elif not all(stencil[px+dx,py+dy] for dx,dy in [(-1,-1),(1,1),(-1,1),(1,-1)]):
                tone = RIM
            else:
                tone = shade(x, y)
            pixels[px, py] = tone
    painter = ImageDraw.Draw(image)
    painter.line([rel(p) for p in ridge], fill=(163,190,148,255))
    for p in ridge[:2]:
        painter.point(rel(p), fill=(193,208,159,255))
    # Internal refractory bands and plant fragments, not random speckles.
    for i, points in enumerate([
        [(-12,-6),(-9,-5),(-5,-5),(-2,-4),(3,-4),(8,-5),(12,-6)],
        [(-9,-3),(-6,-2),(1,-2),(6,-2),(10,-3)],
    ]):
        layer = Image.new("RGBA", CELL)
        ImageDraw.Draw(layer).line([rel(p) for p in points], fill=((149,174,131,255) if not i else (74,112,88,255)))
        # Copy these bands only where they fit inside the silhouette.
        for xy in [(x,y) for y in range(CELL[1]) for x in range(CELL[0])]:
            if layer.getpixel(xy)[3] and stencil[xy] and pixels[xy] != EDGE:
                pixels[xy] = layer.getpixel(xy)
    facing_x = (0, 1, 1, 1, 0, -1, -1, -1)[facing]
    facing_y = (1, 1, 0, -1, -1, -1, 0, 1)[facing]
    cx, cy = cx + facing_x * 2, cy + facing_y
    if state == "dead":
        painter.line([rel((-8,-4)), rel((-2,-3)), rel((4,-4))], fill=(97,133,94,255))
        return image
    rim, core, glint = {
        "idle": ((69,105,70,255),(117,144,82,255),(176,188,120,255)),
        "load": ((72,89,54,255),(177,157,83,255),(228,204,129,255)),
        "hot": ((85,81,50,255),(199,162,82,255),(246,215,138,255)),
        "break": ((83,111,68,255),(185,176,95,255),(219,218,155,255)),
        "cool": ((59,91,67,255),(128,149,87,255),(188,193,126,255)),
    }[state]
    core_points = [(cx-5,cy-1),(cx-2,cy-4),(cx+2,cy-4),(cx+5,cy-1),
                   (cx+3,cy+2),(cx,cy+3),(cx-4,cy+2)]
    painter.polygon([rel(p) for p in core_points], fill=rim)
    painter.polygon([rel((cx-3,cy-1)),rel((cx-1,cy-3)),rel((cx+2,cy-3)),
                     rel((cx+4,cy-1)),rel((cx+2,cy+1)),rel((cx-1,cy+2))], fill=core)
    painter.line([rel((cx-1,cy-2)),rel((cx+1,cy-2)),rel((cx+2,cy-1))], fill=glint)
    painter.point(rel((cx-1,cy-3)), fill=glint)
    for xy in [(-9,-9),(-6,-11),(8,-8),(9,-6),(-10,-6),(7,-12),(-6,-7)]:
        xy = rel(xy)
        if stencil[xy] and pixels[xy] not in (EDGE, RIM):
            painter.point(xy, fill=(85,115,75,255) if xy[0]%2 else (174,184,132,255))
    # Each cel should remain grounded in every facing. Not a game-space shadow.
    assert image.getbbox()[3] == PIVOT[1] + (2 if state == "dead" else 1)
    return image


def main():
    atlas = Image.new("RGBA", (CELL[0] * 8, CELL[1] * len(CELS)))
    for row in range(len(CELS)):
        for direction in range(8):
            atlas.paste(cel(row, direction), (direction*CELL[0], row*CELL[1]))
    destination = Path(__file__).resolve().parents[1] / "godot_game/assets/p8b3_slime/spring-gel.png"
    destination.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(destination, optimize=True)


if __name__ == "__main__":
    main()
