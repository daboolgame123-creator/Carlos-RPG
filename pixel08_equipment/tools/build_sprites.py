"""Build original, transparent pixel sprites with Python's standard library."""

from pathlib import Path
import struct
import zlib

SIZE = 24
OUT = Path(__file__).resolve().parents[1] / "assets"
INK = "#101c1b"
STEEL = ("#657d84", "#afccd0", "#e2ece8")
GOLD = ("#95643a", "#d6a759", "#f8dc93")
WOOD = ("#674031", "#a56a46", "#d59661")
JADE = ("#416a58", "#73a982", "#bfdca6")
VIOLET = ("#574c89", "#9e7ed4", "#e0b5f6")


class Sprite:
    def __init__(self):
        self.pixels = [bytearray(SIZE * 4) for _ in range(SIZE)]

    def dot(self, x, y, color):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.pixels[y][x * 4 : x * 4 + 4] = bytes.fromhex(color[1:] + "ff")

    def box(self, x, y, w, h, color):
        for row in range(y, y + h):
            for col in range(x, x + w):
                self.dot(col, row, color)

    def shape(self, points, color):
        for y in range(SIZE):
            for x in range(SIZE):
                inside = False
                for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
                    if (ay > y + .5) != (by > y + .5):
                        if x + .5 < ax + (y + .5 - ay) * (bx - ax) / (by - ay):
                            inside = not inside
                if inside:
                    self.dot(x, y, color)

    def line(self, ax, ay, bx, by, color, width=1):
        steps = max(abs(bx - ax), abs(by - ay), 1)
        for i in range(steps + 1):
            x = round(ax + (bx - ax) * i / steps)
            y = round(ay + (by - ay) * i / steps)
            self.box(x - width // 2, y - width // 2, width, width, color)

    def shaft(self, ax, ay, bx, by):
        self.line(ax, ay, bx, by, INK, 5)
        self.line(ax, ay, bx, by, WOOD[0], 3)
        self.line(ax, ay, bx, by, WOOD[2])

    def write(self, name):
        def chunk(kind, data):
            crc = zlib.crc32(kind + data)
            return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", crc)

        header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
        pixels = b"".join(b"\x00" + row for row in self.pixels)
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
        png += chunk(b"IDAT", zlib.compress(pixels, 9)) + chunk(b"IEND", b"")
        (OUT / f"{name}.png").write_bytes(png)


def sword(name, palette, short=False):
    sprite = Sprite()
    start = 8 if short else 11
    sprite.shaft(4, 20, start, 24 - start)
    tip = 16 if short else 22
    sprite.shape([(start-3, 25-start), (tip-5, 25-tip), (tip+1, 23-tip),
                  (tip, 29-tip), (start+2, 28-start)], INK)
    sprite.line(start, 24-start, tip-2, 26-tip, palette[0], 5)
    sprite.line(start+1, 24-start, tip-1, 25-tip, palette[1], 3)
    sprite.line(start+1, 23-start, tip-1, 24-tip, palette[2])
    sprite.line(start-3, 23-start, start+2, 28-start, INK, 4)
    sprite.line(start-3, 23-start, start+2, 28-start, GOLD[0], 2)
    sprite.line(start-3, 23-start, start+1, 27-start, GOLD[2])
    sprite.box(3, 20, 3, 2, GOLD[1])
    sprite.write(name)


def axe():
    sprite = Sprite()
    sprite.shaft(5, 20, 16, 7)
    sprite.shape([(9,2),(18,2),(22,6),(22,12),(18,15),(14,12),
                  (15,9),(11,9),(8,7)], INK)
    sprite.shape([(10,3),(17,3),(21,6),(21,11),(18,14),(15,12),
                  (16,8),(11,8),(9,6)], STEEL[0])
    sprite.shape([(10,3),(17,3),(20,5),(20,8),(16,7),(11,7),(9,6)], STEEL[1])
    sprite.line(11, 3, 17, 3, STEEL[2])
    sprite.line(21, 7, 21, 11, STEEL[2])
    sprite.write("axe")


def spear():
    sprite = Sprite()
    sprite.shaft(3, 21, 16, 8)
    sprite.shape([(12,6),(21,1),(23,1),(23,3),(18,12),(13,12)], INK)
    sprite.shape([(13,7),(22,2),(17,11),(14,11)], STEEL[1])
    sprite.line(15, 8, 21, 3, STEEL[2])
    sprite.line(12, 10, 14, 12, GOLD[1], 2)
    sprite.write("spear")


def bow():
    sprite = Sprite()
    sprite.line(5, 4, 20, 19, "#cbb58e")
    curve = [(5,4),(10,2),(16,4),(20,9),(22,15),(20,19)]
    for (ax, ay), (bx, by) in zip(curve, curve[1:]):
        sprite.line(ax, ay, bx, by, INK, 5)
        sprite.line(ax, ay, bx, by, WOOD[1], 3)
        sprite.line(ax, ay - 1, bx, by - 1, GOLD[2])
    sprite.line(4, 20, 20, 4, JADE[1], 2)
    sprite.shape([(16,3),(22,2),(21,9)], STEEL[2])
    sprite.line(3, 17, 4, 21, JADE[2], 2)
    sprite.write("bow")


def staff():
    sprite = Sprite()
    sprite.shaft(4, 21, 16, 8)
    sprite.line(13, 10, 17, 12, GOLD[1], 2)
    sprite.shape([(13,1),(19,1),(23,6),(20,12),(14,13),(11,8)], INK)
    sprite.shape([(14,2),(18,2),(22,6),(19,11),(15,12),(12,8)], VIOLET[1])
    sprite.shape([(14,2),(17,2),(18,6),(15,9),(12,8)], VIOLET[2])
    sprite.shape([(18,6),(22,6),(19,11),(15,12)], VIOLET[0])
    sprite.dot(22, 1, VIOLET[2])
    sprite.write("staff")


def armor(name, palette, weight):
    sprite = Sprite()
    edge = [(2,6),(7,3),(10,4),(14,4),(17,3),(22,6),(23,11),
            (20,14),(20,20),(17,22),(7,22),(4,20),(4,14),(1,11)]
    sprite.shape(edge, INK)
    sprite.shape([(3,7),(7,4),(10,5),(14,5),(17,4),(21,7),(22,11),
                  (19,13),(19,19),(17,21),(7,21),(5,19),(5,13),(2,11)], palette[0])
    sprite.shape([(6,6),(9,6),(12,8),(15,6),(18,6),(19,11),(16,17),
                  (8,17),(5,11)], palette[1])
    sprite.line(7, 5, 10, 7, palette[2], 2)
    sprite.line(17, 5, 14, 7, palette[2], 2)
    sprite.box(6, 17, 12, 3, WOOD[0])
    sprite.box(10, 17, 4, 3, GOLD[1])
    if weight > 0:
        sprite.line(7, 10, 11, 12, palette[2])
        sprite.line(17, 10, 13, 12, palette[2])
    if weight == 2:
        sprite.box(3, 7, 4, 3, GOLD[1])
        sprite.box(17, 7, 4, 3, GOLD[1])
        sprite.box(11, 10, 2, 4, GOLD[2])
    sprite.write(name)


def avatar():
    sprite = Sprite()
    sprite.box(6, 2, 12, 9, INK)
    sprite.box(7, 2, 10, 5, WOOD[0])
    sprite.box(8, 3, 8, 2, WOOD[1])
    sprite.box(8, 6, 8, 5, "#d5a77c")
    sprite.box(9, 7, 2, 1, INK)
    sprite.box(13, 7, 2, 1, INK)
    sprite.box(6, 11, 12, 8, INK)
    sprite.box(7, 11, 10, 7, JADE[0])
    sprite.box(8, 12, 8, 3, JADE[1])
    sprite.box(10, 11, 4, 2, GOLD[1])
    sprite.box(4, 12, 3, 6, WOOD[1])
    sprite.box(17, 12, 3, 6, WOOD[1])
    sprite.box(7, 19, 4, 3, STEEL[0])
    sprite.box(13, 19, 4, 3, STEEL[0])
    sprite.box(6, 21, 5, 2, INK)
    sprite.box(13, 21, 5, 2, INK)
    sprite.write("avatar")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    sword("sword", STEEL)
    sword("dawn-sword", GOLD)
    sword("dagger", JADE, short=True)
    axe()
    spear()
    bow()
    staff()
    armor("light-armor", JADE, 0)
    armor("medium-armor", STEEL, 1)
    armor("heavy-armor", GOLD, 2)
    avatar()
