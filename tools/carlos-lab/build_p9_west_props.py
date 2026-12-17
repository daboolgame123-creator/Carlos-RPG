# Generates the original mill, cottage, wheel and low-volume mill loop.
# Run from the repository root with Python 3; requires only the standard library.
from pathlib import Path
import math
import random
import struct
import wave
import zlib

OUT = Path("godot_game/assets/p9_west")
OUT.mkdir(parents=True, exist_ok=True)


def rgb(value):
    return (*bytes.fromhex(value), 255)


class Sheet:
    def __init__(self, width, height):
        self.width = width
        self.height = height
        self.data = bytearray(width * height * 4)

    def pixel(self, x, y, color):
        if 0 <= x < self.width and 0 <= y < self.height:
            index = (y * self.width + x) * 4
            self.data[index:index + 4] = bytes(rgb(color))

    def rect(self, x, y, width, height, color):
        for dy in range(height):
            for dx in range(width):
                self.pixel(x + dx, y + dy, color)

    def polygon(self, vertices, color):
        for y in range(min(p[1] for p in vertices), max(p[1] for p in vertices)):
            points = []
            center = y + 0.5
            for a, b in zip(vertices, vertices[1:] + vertices[:1]):
                if min(a[1], b[1]) <= center < max(a[1], b[1]):
                    points.append(a[0] + (center - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
            points.sort()
            for left, right in zip(points[::2], points[1::2]):
                self.rect(math.ceil(left - 0.5), y, math.ceil(right - 0.5) - math.ceil(left - 0.5), 1, color)

    def save(self, name):
        def chunk(kind, data):
            return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
        width = self.width * 4
        scanlines = b"".join(b"\0" + self.data[y * width:(y + 1) * width] for y in range(self.height))
        header = struct.pack(">2I5B", self.width, self.height, 8, 6, 0, 0, 0)
        (OUT / name).write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(scanlines, 9)) + chunk(b"IEND", b""))


def building(name, size, wheelhouse):
    width, height = size
    art = Sheet(width, height)
    rng = random.Random(81 + width)
    ridge = width // 2 - 4
    eaves = height - 28
    bottom = height - 4
    left, right = 8, width - 10
    art.polygon([(left, eaves - 8), (right, eaves - 8), (right, bottom - 4), (right - 5, bottom), (left, bottom)], "3f3a2a")
    art.rect(left + 2, eaves, right - left - 8, bottom - eaves - 2, "a69776" if wheelhouse else "b3a178")
    art.rect(right - 7, eaves, 7, bottom - eaves - 4, "706951")
    for row, y in enumerate(range(eaves + 4, bottom - 3, 4)):
        for sx in range(left + 2 + (row % 2) * 3, right - 9, 7):
            art.rect(sx, y, min(6, right - 7 - sx), 3, rng.choice(("baaa88", "a29475", "988764", "867d63", "c0ac83")))
            if rng.random() < 0.65:
                art.rect(sx, y, 3, 1, "c3b28c")
    for sx in (left + 1, right - 8):
        art.rect(sx, eaves, 3, bottom - eaves, "62513c")
    door = ridge + 1
    art.rect(door - 4, bottom - 16, 11, 16, "4e4432")
    art.rect(door - 3, bottom - 14, 8, 12, "63513a")
    for step in (0, 3, 6):
        art.rect(door - 3 + step, bottom - 13, 1, 11, "8b6c49")
    art.pixel(door + 3, bottom - 7, "c3a36c")
    art.rect(door - 5, bottom - 2, 13, 2, "817557")
    y = bottom - 17
    x = left + 8
    art.rect(x - 1, y - 1, 9, 9, "584a37")
    art.rect(x, y, 7, 6, "494b3a")
    art.rect(x + 3, y, 1, 6, "9b8660")
    art.rect(x, y + 6, 9, 1, "c0a777")
    art.rect(right - 16, 7, 6, 13, "756c58")
    art.rect(right - 17, 6, 8, 3, "95856b")
    palette = ("ae7150", "975c43", "8a533c", "af7957", "82513a") if wheelhouse else ("a29256", "827744", "b1a16a", "948758", "766640")
    for y in range(5, eaves + 1):
        spread = min(1.0, (y - 5) / max(1, eaves - 5))
        edge_l = round(ridge - (ridge - 4) * spread)
        edge_r = round(ridge + (width - 4 - ridge) * spread)
        for x in range(edge_l, edge_r + 1):
            if x in (edge_l, edge_r) or y == eaves:
                color = "514032"
            elif y % 4 == 0:
                color = "704733" if wheelhouse else "776540"
            elif y % 4 == 1:
                color = palette[(x // 5 + y // 4) % len(palette)]
            else:
                color = rng.choice(palette) if rng.random() < 0.13 else palette[((x + 3 * (y // 4 % 2)) // 6 + y // 4) % len(palette)]
            if y % 4 != 0 and x > ridge + 5:
                color = "79503a" if wheelhouse else "80724b"
            art.pixel(x, y, color)
    art.rect(5, eaves, width - 9, 2, "534335")
    art.rect(8, eaves + 2, width - 16, 1, "75543e")
    art.save(name)


building("mill.png", (62, 62), True)
building("miller_home.png", (48, 48), False)
wheel = Sheet(32, 32)
for y in range(32):
    for x in range(32):
        dx, dy = x - 15.5, y - 15.5
        radius, angle = math.hypot(dx, dy), math.atan2(dy, dx)
        spoke = abs(math.sin(angle * 4))
        if 10.4 <= radius <= 14.6:
            wood = "695037" if radius < 13.4 else "473d2e"
            if abs(math.sin(angle * 8)) < 0.42:
                wood = "9d7750"
            wheel.pixel(x, y, wood)
        elif radius <= 3.7 or (radius < 12 and spoke < 0.16):
            wheel.pixel(x, y, "b28a55" if radius < 2 else "795d3c")
wheel.save("wheel.png")

hz, seconds = 16000, 8
random_source = random.Random(16)
filtered = 0.0
sound = bytearray()
for i in range(hz * seconds):
    time = i / hz
    filtered = filtered * 0.974 + random_source.uniform(-1.0, 1.0) * 0.026
    phase = time * 2.0 % 1.0
    envelope = min(time / 0.08, (seconds - time) / 0.08, 1.0)
    wood = math.exp(-phase * 24) * (math.sin(time * 188.496) * 0.45 + math.sin(time * 346.0) * 0.17)
    sound.extend(struct.pack("<h", int(envelope * (filtered * 0.41 + wood * 0.22) * 21000)))
with wave.open(str(OUT / "mill_drive.wav"), "wb") as output:
    output.setparams((1, 2, hz, len(sound) // 2, "NONE", "not compressed"))
    output.writeframes(sound)
