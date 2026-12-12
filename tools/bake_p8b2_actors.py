#!/usr/bin/env python3
"""Bake the approved P8B2 actor masters into the small, replayable game atlases.

Sources stay out of godot_game/. The contours, raycastable character positions,
weapon transforms and all game clocks are not inputs/outputs of this baker.
"""
import argparse
import hashlib
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "godot_game/assets/p8b2_actors"
CELL = (56, 48)
ORIGIN = (28, 43)  # one visual registration point, not a second collider
DIRECTIONS = (0, 1, 2, 3, 4, 3, 2, 1)  # S SE E NE N NW W SW
HERO_BOUNDS = [
    (152, 44, 375, 684), (564, 44, 775, 684), (985, 44, 1154, 684),
    (1384, 44, 1581, 681), (1794, 44, 2019, 681),
]
WOLF_BOUNDS = [
    (1913, 157, 2079, 567), (50, 173, 446, 561), (516, 157, 1046, 548),
    (1105, 128, 1477, 567), (1608, 128, 1757, 567),
]
HERO_SHA = "0a1698dbca395225d18b2bd82cba1cfe21f7be6ad7cfeb188d67a6b54487f287"
WOLF_SHA = "91673138986cc81ae4b8f0e1c1c181eb6dc010a236bc0533bb3fffd963c6f050"


def read_master(path: Path, sha: str) -> Image.Image:
    if hashlib.sha256(path.read_bytes()).hexdigest() != sha:
        raise ValueError(f"Unexpected master version: {path.name}")
    im = Image.open(path)
    if im.size != (2172, 724) or im.mode != "RGBA":
        raise ValueError(f"Master canvas mismatch: {path.name}")
    return im


def regularize(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    im = im.resize(size, resample=Image.Resampling.BOX, reducing_gap=None)
    # Compact, crisp pixel clusters; no pixels with hidden RGB, no halo.
    result = []
    for r, g, b, a in im.getdata():
        if a < 135:
            result.append((0, 0, 0, 0))
        else:
            result.append((min(255, 5 * round((r * 1.12 + 1) / 5)),
                           min(255, 5 * round((g * 1.11 + 1) / 5)),
                           min(255, 5 * round((b * 1.09 + 1) / 5)), 255))
    im.putdata(result)
    return im


def register(im: Image.Image, box: tuple[int, int, int, int], size: tuple[int, int], pivot: int) -> tuple[Image.Image, int]:
    native = regularize(im.crop(box), size)
    result = Image.new("RGBA", CELL)
    top = ORIGIN[1] - native.height
    result.paste(native, (ORIGIN[0] - pivot, top))
    return result, top


def shifted_pose(base: Image.Image, top: int, gait: int, frame: int, heading: int, wolf: bool) -> Image.Image:
    """Integer-pixel limb motion from material in the same five source views.
    gait=1 walk, gait=2 run. Displacement comes from travel in engine; this
    function contains only authored alternating silhouettes, not timing."""
    phase = (0.0, 0.87, 0.87, 0.0, -0.87, -0.87)[frame]
    lift = (0.0, 0.4, 0.9, 0.0, 0.4, 0.9)[frame]
    stride = (5.0 if wolf else 4.0) if gait == 2 else (3.0 if wolf else 2.5)
    side = (0.0, .70, 1.0, .70, 0.0)[heading]
    depth = (1.0, .70, .28, -.70, -1.0)[heading]
    split = ORIGIN[0] + (1 if heading == 2 else 0)
    begin = top + (16 if wolf else 22)
    out = Image.new("RGBA", CELL)
    s, d = base.load(), out.load()
    bob = -int(gait == 2 and frame in (2, 5))
    # Sample each half of the posing legs backwards instead of depositing
    # source pixels forwards; stretched feet must not get raster holes.
    for y in range(CELL[1]):
        for x in range(CELL[0]):
            src_y = y - bob
            if top <= src_y <= begin and s[x, src_y][3]:
                d[x, y] = s[x, src_y]
            for direction in (1, -1):
                limit = ORIGIN[1] - begin
                leg_lift = lift * (2.4 if gait == 2 else 1.2) if direction * phase > 0 else 0.0
                slope = 1 + (phase * stride * direction * depth * .65 - leg_lift - bob) / limit
                src_yf = begin + (y - begin - bob) / slope
                src_y = round(src_yf)
                if not begin < src_y < ORIGIN[1]:
                    continue
                fraction = (src_yf - begin) / limit
                src_x = x - round(fraction * phase * stride * direction * side)
                if not 0 <= src_x < CELL[0] or (src_x < split) != (direction == 1):
                    continue
                if s[src_x, src_y][3]:
                    d[x, y] = s[src_x, src_y]
    return out


def combat_body(base: Image.Image, top: int, heading: int) -> Image.Image:
    """Remove hanging arm silhouettes below shoulders for the true hand rigs."""
    out = base.copy()
    pix = out.load()
    for y in range(top + 11, top + 25):
        for x in range(CELL[0]):
            left = ORIGIN[0] - (5 if heading not in (2, 3) else 6)
            right = ORIGIN[0] + (5 if heading != 2 else 4)
            if x < left or x > right:
                pix[x, y] = (0, 0, 0, 0)
    return out


def wolf_pose(base: Image.Image, top: int, heading: int, pose: int) -> Image.Image:
    out = Image.new("RGBA", CELL)
    s, d = base.load(), out.load()
    power = (-1, 1, .36)[pose]
    h_heading = (0.0, .75, 1.0, .72, 0.0)[heading]
    scale = 1 + ((-power * 5.0 + (2.0 if pose == 0 else 0.0)) / -(ORIGIN[1] - top))
    for y in range(CELL[1]):
        iy = round(ORIGIN[1] + (y - ORIGIN[1]) / scale)
        if not top <= iy < ORIGIN[1]:
            continue
        height = (ORIGIN[1] - iy) / (ORIGIN[1] - top)
        shift = (power * 2.1 * h_heading) * height
        spread = 1 + power * .13 * h_heading * height
        for x in range(CELL[0]):
            ix = round(ORIGIN[0] + (x - ORIGIN[0] - shift) / spread)
            if 0 <= ix < CELL[0]:
                d[x, y] = s[ix, iy]
    return out


def bake(source: Image.Image, wolf: bool) -> Image.Image:
    dimensions = ([(13, 29), (37, 29), (44, 30), (34, 30), (13, 29)] if wolf
                  else [(15, 39), (14, 39), (12, 39), (14, 39), (15, 39)])
    pivots = [6, 20, 23, 17, 6] if wolf else [7, 7, 6, 7, 7]
    bounds = WOLF_BOUNDS if wolf else HERO_BOUNDS
    atlas = Image.new("RGBA", (8 * CELL[0], (16 if wolf else 14) * CELL[1]))
    for col, heading in enumerate(DIRECTIONS):
        b, top = register(source, bounds[heading], dimensions[heading], pivots[heading])
        frames = [b]
        for gait in (1, 2):
            frames.extend(shifted_pose(b, top, gait, f, heading, wolf) for f in range(6))
        if wolf:
            frames.extend(wolf_pose(b, top, heading, i) for i in range(3))
        else:
            frames = [combat_body(frame, top, heading) for frame in frames] + [combat_body(b, top, heading)]
        for row, f in enumerate(frames):
            if col >= 5:
                f = f.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                # Flip around the registration point, not between two pixels.
                mirrored = Image.new("RGBA", CELL)
                mirrored.paste(f, (1, 0))
                f = mirrored
            atlas.paste(f, (col * CELL[0], row * CELL[1]))
    return atlas


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("hero", type=Path)
    parser.add_argument("wolf", type=Path)
    parser.add_argument("--output", type=Path, default=OUT)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for filename, source, sha, wolf in (
        ("ranger.png", args.hero, HERO_SHA, False),
        ("wood-wolf.png", args.wolf, WOLF_SHA, True),
    ):
        im = bake(read_master(source, sha), wolf)
        path = args.output / filename
        im.save(path, optimize=True)
        print(hashlib.sha256(path.read_bytes()).hexdigest(), filename)


if __name__ == "__main__":
    main()
