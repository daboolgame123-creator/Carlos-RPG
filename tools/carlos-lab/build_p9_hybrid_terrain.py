"""Build the lab's two textures with no third-party image dependencies."""
import json
import math
import random
import struct
import zlib
from pathlib import Path

LAB = Path(__file__).resolve().parents[2] / "godot_game/world_authoring/hybrid_lab"
LAYOUT = json.loads((LAB / "layout.json").read_text(encoding="utf-8"))
SIZE = 256
MAP_SIZE = 1024
MASK_SIZE = 512


def png(path, width, height, pixels):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    rows = b"".join(b"\0" + pixels[i:i + width * 3] for i in range(0, len(pixels), width * 3))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def noise_grid(side, rng):
    return [[rng.random() for _ in range(side)] for _ in range(side)]


def noise(x, y, grid, spacing):
    gx, gy = x / spacing, y / spacing
    ix, iy = math.floor(gx), math.floor(gy)
    u, v = gx - ix, gy - iy
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    a, b = grid[iy % len(grid)], grid[(iy + 1) % len(grid)]
    i, j = ix % len(grid), (ix + 1) % len(grid)
    return ((1 - u) * a[i] + u * a[j]) * (1 - v) + ((1 - u) * b[i] + u * b[j]) * v


def materials():
    # Grass from the riverside reference, straw/earth from the lane, blue-green
    # river colors, and deeper olive for the shaded meadow.
    palettes = [(113, 130, 69), (129, 139, 75), (180, 148, 96), (63, 118, 122)]
    atlas = bytearray(SIZE * 2 * SIZE * 2 * 3)
    rng = random.Random(152)
    for kind, color in enumerate(palettes):
        broad = noise_grid(4, rng)
        fine = noise_grid(16, rng)
        offsets = [(0, 0), (-1, -1), (1, -2), (0, 1)] if kind < 2 else [(0, 0), (1, 0), (2, 0)]
        marks = {}
        for _ in range((640, 470, 460, 360)[kind]):
            x, y = rng.randrange(SIZE), rng.randrange(SIZE)
            sign = rng.choice([-1, 1, 1])
            steps = [(i, 0) for i in range(rng.randint(4, 12))] if kind == 3 else offsets
            for px, py in steps:
                marks[((x + px) % SIZE, (y + py) % SIZE)] = sign * (10 if kind < 2 else 8)
        for y in range(SIZE):
            for x in range(SIZE):
                value = noise(x, y, broad, 64) * 14 + noise(x, y, fine, 16) * 10 - 12
                tint = round(value / 3) * 3 + marks.get((x, y), 0)
                ax, ay = x + kind % 2 * SIZE, y + kind // 2 * SIZE
                at = (ay * SIZE * 2 + ax) * 3
                atlas[at:at + 3] = bytes(c + tint for c in color)
    png(LAB / "materials.png", SIZE * 2, SIZE * 2, atlas)


def segment_distance(x, y, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0, min(1, ((x - a[0]) * dx + (y - a[1]) * dy) / (dx * dx + dy * dy)))
    return math.hypot(x - a[0] - t * dx, y - a[1] - t * dy)


def encode(distance):
    return round(max(0, min(255, distance * 2 + 128)))


def mask():
    rng = random.Random(354)
    meadow = noise_grid(9, rng)
    broken_edge = noise_grid(32, rng)
    segments = list(zip(LAYOUT["road"], LAYOUT["road"][1:]))
    river = LAYOUT["river"]
    channel = bytearray()
    section = 0
    for row in range(MASK_SIZE):
        y = (row + 0.5) * MAP_SIZE / MASK_SIZE
        while y > river[section + 1][1]:
            section += 1
        a, b = river[section:section + 2]
        t = (y - a[1]) / (b[1] - a[1])
        center, width = a[0] + t * (b[0] - a[0]), a[2] + t * (b[2] - a[2])
        for col in range(MASK_SIZE):
            x = (col + 0.5) * MAP_SIZE / MASK_SIZE
            roughness = noise(x, y, broken_edge, 12) - 0.5
            path = min(segment_distance(x, y, a, b) for a, b in segments)
            path_width = 23 + 6 * math.sin(x / 45) + 9 * roughness
            stream = abs(x - center) - width + 7 * roughness
            field = noise(x, y, meadow, 130) + 0.13 * roughness
            channel.extend((encode(path_width - path), encode(-stream),
                            round(max(0, min(1, field)) * 255)))
    png(LAB / "blend_mask.png", MASK_SIZE, MASK_SIZE, channel)


if __name__ == "__main__":
    materials()
    mask()
