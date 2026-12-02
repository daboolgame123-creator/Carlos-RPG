"""Paint the static pixel atlas and discovery fog with stdlib Python."""

import json
from math import hypot
from pathlib import Path
import random
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
DATA = json.loads((ROOT / "map-data.json").read_text(encoding="utf-8"))
WIDTH, HEIGHT = DATA["width"], DATA["height"]
RNG = random.Random(2871)


class Tile:
    def __init__(self, alpha=False):
        self.channels = 4 if alpha else 3
        self.rows = [bytearray(WIDTH * self.channels) for _ in range(HEIGHT)]

    def box(self, x, y, w, h, color):
        x0, x1 = max(0, x), min(WIDTH, x + w)
        if x0 >= x1:
            return
        pixels = bytes(color) * (x1 - x0)
        for yy in range(max(0, y), min(HEIGHT, y + h)):
            self.rows[yy][x0 * self.channels:x1 * self.channels] = pixels

    def shape(self, points, color):
        for y in range(max(0, min(p[1] for p in points)), min(HEIGHT, max(p[1] for p in points))):
            cuts = []
            for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
                if (ay > y + .5) != (by > y + .5):
                    cuts.append(round(ax + (y + .5 - ay) * (bx - ax) / (by - ay)))
            cuts.sort()
            for left, right in zip(cuts[::2], cuts[1::2]):
                self.box(left, y, right - left, 1, color)

    def stroke(self, points, size, color):
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            steps = max(abs(bx - ax), abs(by - ay), 1)
            for i in range(steps + 1):
                self.box(round(ax + (bx - ax) * i / steps) - size // 2,
                         round(ay + (by - ay) * i / steps) - size // 2, size, size, color)

    def save(self, name):
        def chunk(kind, data):
            return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

        header = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 6 if self.channels == 4 else 2, 0, 0, 0)
        pixels = b"".join(b"\0" + row for row in self.rows)
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
        png += chunk(b"IDAT", zlib.compress(pixels, 9)) + chunk(b"IEND", b"")
        (ROOT / "assets" / name).write_bytes(png)


def peak(tile, x, y, w, h, snow):
    left, right, top = x - w // 2, x + w // 2, y - h
    tile.shape([(left - 4,y + 4),(x,y - 3),(right + 4,y + 1),(right - 6,y + 7),(left,y + 8)], (66,80,61))
    tile.shape([(left,y),(x - 9,top + 10),(x,top),(x + 6,top + 7),(right,y)], (119,125,101))
    tile.shape([(x,top),(x + 6,top + 7),(right,y),(x - 5,y + 1),(x + 2,y - 8),(x - 3,y - 13)], (79,89,81))
    tile.shape([(left,y - 1),(x - 12,y - 7),(x - 7,y - 19),(x - 3,y - 10),(x - 13,y)], (145,144,113))
    if snow:
        tile.shape([(x - 12,top + 16),(x,top),(x + 7,top + 9),(x + 12,top + 16),
                    (x + 4,top + 13),(x,top + 18),(x - 4,top + 11)], (215,220,189))
        tile.shape([(x,top),(x + 7,top + 9),(x + 12,top + 16),(x + 4,top + 13),(x,top + 18)], (167,177,157))


def pine(tile, x, y, s):
    tile.box(x - 1, y + 2, s + 3, 2, (54,81,54))
    tile.box(x, y - 1, 2, 4, (91,79,51))
    tile.shape([(x-s//2,y),(x-s//2+1,y-4),(x-2,y-4),(x-3,y-6),(x,y-s-2),
                (x+3,y-6),(x+2,y-5),(x+s//2+1,y)], (39,73,52))
    tile.shape([(x-s//2,y-1),(x,y-s-2),(x,y-4),(x+2,y-2)], (81,112,64))
    tile.box(x - 1,y - 4,2,1,(113,136,74))


def cottage(tile, x, y, roof):
    tile.box(x - 2,y + 4,14,3,(89,88,56))
    tile.box(x,y - 2,9,7,(191,163,109))
    tile.box(x + 7,y - 2,2,7,(133,102,76))
    tile.shape([(x - 2,y - 1),(x + 3,y - 9),(x + 6,y - 9),(x + 11,y - 1)], roof)
    tile.stroke([(x - 1,y - 2),(x + 3,y - 8),(x + 7,y - 8)],1,(209,147,104))
    tile.box(x + 4,y + 1,2,4,(79,59,43))
    tile.box(x + 1,y,2,2,(244,215,132))


def make_atlas():
    tile = Tile()
    tile.box(0,0,WIDTH,HEIGHT,(108,133,77))
    for x, y, w, h, color in [
        (176,193,80,56,(128,148,83)),(64,248,122,96,(118,140,80)),
        (365,233,90,52,(123,144,82)),(121,142,34,25,(140,155,86)),
    ]:
        tile.shape([(x-w,y-h//2),(x-w//2,y-h),(x+w//2,y-h+5),(x+w,y-7),
                    (x+w-13,y+h//2),(x+12,y+h),(x-w//2,y+h-8)],color)
    for _ in range(4200):
        x, y = RNG.randrange(WIDTH), RNG.randrange(HEIGHT)
        tile.box(x,y,RNG.choice([1,2,3,5]),RNG.choice([1,1,2]),
                 RNG.choice([(126,147,84),(100,124,72),(119,142,81),(146,151,92)]))

    coastline = [(560,127),(532,148),(536,173),(510,189),(508,218),(483,234),
                 (469,257),(479,280),(458,310),(422,327),(393,347),(368,350),(343,368),(560,368)]
    tile.stroke(coastline[:-1],7,(161,155,98))
    tile.shape(coastline,(55,108,108))
    tile.stroke(coastline[:-1],3,(103,155,140))
    tile.shape([(560,225),(546,247),(530,277),(514,293),(506,313),(465,343),(418,368),(560,368)],(44,91,99))
    for _ in range(340):
        x, y = RNG.randrange(347,560), RNG.randrange(135,368)
        if pixel(tile,x,y) in [(55,108,108),(44,91,99)]:
            tile.box(x,y,RNG.randint(2,8),1,RNG.choice([(71,124,122),(89,141,133),(50,99,106)]))

    for x, y, w, h, snow in [
        (33,52,49,45,True),(77,66,59,51,True),(111,42,67,43,True),
        (146,65,73,63,True),(197,61,80,57,True),(248,61,76,67,True),
        (294,54,68,52,True),(356,65,97,69,True),(412,62,88,62,True),
        (48,81,59,42,False),(93,93,69,41,False),(153,101,68,58,True),
        (206,90,70,47,True),(262,100,63,50,True),(314,93,62,54,True),
        (381,105,66,58,True),(424,119,56,46,False),(511,130,69,55,False),
        (217,113,44,36,False),(275,117,44,33,False),(375,130,41,37,False),
    ]:
        peak(tile,x,y,w,h,snow)

    river = [(341,0),(334,39),(335,66),(329,94),(311,118),(296,139),(291,157),
             (281,174),(273,194),(280,218),(295,235),(303,259),(302,279),
             (305,289),(313,309),(328,325),(343,349),(354,368)]
    for points, lining, flow in [(river,13,8), ([(420,82),(392,93),(371,109),(349,109),(321,105)],8,4)]:
        tile.stroke(points,lining,(82,105,69))
        tile.stroke(points,flow+2,(45,95,93))
        tile.stroke(points,flow,(79,145,139))
        tile.stroke([(x-1,y) for x,y in points],2,(127,170,147))

    route_dots = []
    for path in DATA["paths"]:
        for (ax,ay),(bx,by) in zip(path["points"],path["points"][1:]):
            for i in range(0,9):
                route_dots.append((ax+(bx-ax)*i/8,ay+(by-ay)*i/8))
    forest = []
    for cx, cy, rx, ry, count in [(87,138,78,42,95),(63,218,55,62,100),(164,165,60,42,80),
                                  (230,162,41,31,51),(388,150,62,35,61),(444,204,50,33,64),
                                  (117,300,60,32,65),(378,305,50,39,74),(242,316,47,27,49)]:
        for _ in range(count):
            x, y = RNG.randint(cx-rx,cx+rx), RNG.randint(cy-ry,cy+ry)
            if ((x-cx)/rx)**2 + ((y-cy)/ry)**2 > 1 or (x-116)**2+(y-146)**2 < 13**2:
                continue
            if pixel(tile,x,y) not in [(108,133,77),(128,148,83),(118,140,80),(123,144,82),
                                        (126,147,84),(100,124,72),(119,142,81),(146,151,92),(140,155,86)]:
                continue
            if any((x-px)**2+(y-py)**2 < 8**2 for px,py in route_dots):
                continue
            forest.append((x,y,RNG.randint(6,12)))
    for x,y,s in sorted(forest,key=lambda item:item[1]):
        pine(tile,x,y,s)

    for x,y,w,h in [(152,226,17,10),(157,246,19,13),(193,238,13,13),(217,239,19,10),
                    (429,266,16,9),(400,253,14,9),(324,275,14,8)]:
        tile.box(x,y,w,h,(137,114,65))
        for offset in range(1,w-1,3):
            tile.box(x+offset,y+1,1,h-2,(201,170,87))

    for path in DATA["paths"]:
        size = 3 if path.get("trail") else 5
        tile.stroke(path["points"],size+2,(123,112,70))
        tile.stroke(path["points"],size,(186,159,99))
        tile.stroke([(x,y-1) for x,y in path["points"]],1,(207,180,121))
    for x,y in [(275,189),(304,287),(290,142)]:
        tile.box(x-6,y-3,12,6,(115,83,55))
        for offset in range(-5,6,2):
            tile.box(x+offset,y-2,1,4,(211,171,108))
    for x,y,roof in [(169,229,(149,87,61)),(176,221,(165,100,65)),(186,231,(158,92,59)),
                     (182,245,(136,83,57)),(437,257,(146,84,60)),(453,250,(126,102,74)),
                     (459,265,(133,86,63)),(444,273,(151,99,63)),(324,288,(138,93,62))]:
        cottage(tile,x,y,roof)
    tile.stroke([(467,267),(483,267)],4,(138,99,57))
    tile.stroke([(481,265),(481,277)],3,(160,119,68))
    tile.box(240,102,15,7,(105,111,96))
    tile.box(243,96,5,8,(176,177,144))
    tile.box(252,98,5,8,(141,151,127))
    tile.box(245,104,5,5,(68,82,70))
    tile.save("atlas.png")


def pixel(tile, x, y):
    if not (0 <= x < WIDTH and 0 <= y < HEIGHT):
        return ()
    return tuple(tile.rows[y][x*3:x*3+3])


def make_fog():
    tile = Tile(alpha=True)
    for y in range(190):
        for x in range(350,WIDTH):
            dx, dy = (x-493)/119, (y-54)/118
            distortion = ((x//17 * 11 + y//13 * 7) % 9 - 4) / 72
            distance = hypot(dx,dy) + distortion
            if distance >= 1.1:
                continue
            alpha = 250 if distance < .82 else 196 if distance < .94 else 124 if distance < 1.03 else 53
            tint = ((x//23+y//19) % 3) * 4
            tile.box(x,y,1,1,(37+tint,64+tint,62+tint,alpha))
    tile.save("fog.png")


if __name__ == "__main__":
    (ROOT / "assets").mkdir(exist_ok=True)
    make_atlas()
    make_fog()
