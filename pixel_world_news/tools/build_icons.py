"""Generate five original pixel stamps for the world noticeboard."""

from pathlib import Path
import struct
import zlib

OUT = Path(__file__).resolve().parents[1] / "assets"
PALETTE = {
    "#":"362a21", "g":"b57942", "G":"f1cd83", "b":"815442", "w":"f4e5b3",
    "s":"8ca0a0", "d":"597376", "r":"b85d4c", "R":"ef9873", "m":"678c6d",
}

GLYPHS = {
    "shop": """
....####....
...#rrrr#...
..#rRrrRr#..
.##RrrRrr##.
.##########.
..#GwGGwG#..
..#GwGGwG#..
..#GggggG#..
..#G#bb#G#..
..#G#bb#G#..
.##########.
............
""",
    "market": """
....#GG#....
...#GggG#...
...##gg##...
....#bb#....
...#Gggg#...
..#GGgggg#..
.#GGggbggb#.
.#GggGGggb#.
.#GgGwwggb#.
..#ggggbb#..
...######...
............
""",
    "supply": """
............
.##########.
.#GGGGGGGG#.
.#GbggggbG#.
.#GgbggbgG#.
.#GggbbggG#.
.#GggbbggG#.
.#GgbggbgG#.
.#GbggggbG#.
.#gggggggg#.
.##########.
............
""",
    "danger": """
....####....
....#GG#....
...#GbbG#...
...#GbbG#...
..#Gg##gG#..
..#Ggg#gg#..
.#Gggg#ggG#.
.#GggggggG#.
#Ggggg#gggG#
#GGGGGGGGGG#
############
............
""",
    "help": """
..###..###..
.#RRr##RRr#.
#RRRRrRRRrr#
#RRRRRRRrrr#
#RRRRRRrrrr#
.#RRRRrrrr#.
..#RRrrrr#..
...#Rrrr#...
....#rr#....
.....##.....
............
............
""",
    "bounty": """
....####....
..##rrrr##..
.#rrRRRRrr#.
.#rR####Rr#.
#rR#GGGG#Rr#
#rR#GbbG#Rr#
#rR#GbbG#Rr#
#rR#GGGG#Rr#
.#rR####Rr#.
.#rrRRRRrr#.
..##rrrr##..
....####....
""",
}


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def png(glyph):
    rows = glyph.strip().splitlines()
    assert len(rows) == 12 and all(len(row) == 12 for row in rows)
    pixels = b"".join(
        b"\0" + b"".join(bytes.fromhex(PALETTE[c] + "ff") if c != "." else bytes(4)
                          for c in ".." + row + "..")
        for row in ["." * 12] * 2 + rows + ["." * 12] * 2
    )
    header = struct.pack(">IIBBBBB", 16, 16, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(pixels, 9)) + chunk(b"IEND", b"")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for name, glyph in GLYPHS.items():
        (OUT / f"{name}.png").write_bytes(png(glyph))
