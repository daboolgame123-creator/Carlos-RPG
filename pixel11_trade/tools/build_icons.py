"""Generate the market goods and merchant portraits as transparent pixel art."""

from pathlib import Path
import struct
import zlib

OUT = Path(__file__).resolve().parents[1] / "assets"
COLORS = {
    "#": "101e1b", "g": "c59551", "G": "f2ce7f", "b": "875643", "B": "ad734d",
    "w": "dce8dd", "s": "89a4a9", "d": "52686a", "m": "709971", "M": "bad79c",
    "r": "b5685a", "R": "e2a486", "p": "9b83b1",
}

TILES = {
    "wheat": """
........G...
.......Gg.G.
...G.G.g.Gg.
...ggg.gGg..
....ggGgg...
.G...gGg....
.gg.Ggg.....
..gggg.gG...
....gggG....
...g.ggg....
..ggGg......
...g........
""",
    "bread": """
............
.....#####..
...##GGGgB#.
..#GGBGGgBB#
.#GGBGGBggB#
#GGGgGBGgbB#
#GGgGGgggb#.
#Ggggggbb#..
#gggbbbb#...
.#######....
............
............
""",
    "iron": """
............
......####..
....##wwws#.
...#wwwssds#
..#wwssddd#.
..#ssddd##..
..##d###....
.##w#######.
#wwwwsssssd#
#ssssssdddd#
.##########.
............
""",
    "wood": """
............
......#####.
....##BbgBG#
...#BgbbGgB#
..#BbbBgGgB#
.#BgbBbBGgB#
#BbbBgB#BB#.
#BgGGBB##...
#BGbGB#.....
.##GB#......
...##.......
............
""",
    "herbs": """
............
..M.......M.
..Mmm....Mm.
...Mmm.MMm..
.M..mmmmM...
.MmmmmMm....
...MmMm..M..
...mmmmmMM..
....gmmm....
....bGg.....
....ggg.....
...gggg.....
""",
    "leather": """
............
..##.....##.
.#Bb#####Bb#
..#BBrrBB#..
..#BrBBbB#..
...#BBbb#...
...#BBBB#...
..#BBrBBb#..
.#BB####Bb#.
..##....##..
............
............
""",
    "kit": """
............
...##...##..
..#ss#.#ws#.
...#s#..#s#.
..#######s#.
.#gBGGGGBg#.
#GgGGGGGBbg#
#GgBBggBBbg#
#ggBgGBBgBg#
#GgBBBBbBbg#
.##########.
............
""",
    "salma": """
....####....
...#GGGG#...
..#GGgGGg#..
..#GbbRbg#..
..#GRRRRg#..
..#GR#R#g#..
..#GRRRRg#..
..##RRR##...
.##mMMMmm##.
#mmMwwwMmmm#
#mmMwwsMmmm#
############
""",
    "najib": """
....####....
..##ssss##..
.#sssssssd#.
.##########.
..#bRRRb#...
..#R#R#R#...
..#RRRRR#...
..#bbbRb#...
.##pbRbp###.
#pppBbBpppp#
#pppBbBpppp#
############
""",
}


def chunk(kind, data):
    length = struct.pack(">I", len(data))
    return length + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def png(art):
    rows = art.strip().splitlines()
    assert len(rows) == 12 and all(len(row) == 12 for row in rows)
    pixels = b"".join(
        b"\0" + b"".join(bytes.fromhex(COLORS[c] + "ff") if c != "." else bytes(4)
                          for c in ".." + row + "..")
        for row in ["." * 12] * 2 + rows + ["." * 12] * 2
    )
    header = struct.pack(">IIBBBBB", 16, 16, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(pixels, 9)) + chunk(b"IEND", b"")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for name, art in TILES.items():
        (OUT / f"{name}.png").write_bytes(png(art))
