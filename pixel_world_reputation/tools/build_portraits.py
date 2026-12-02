"""Generate original portraits for the three residents of Bandar al-Saru."""

from pathlib import Path
import struct
import zlib

OUT = Path(__file__).resolve().parents[1] / "assets"
COLORS = {
    "#":"132520", "g":"a57d4e", "G":"f3ce85", "b":"774e3e", "s":"d39977",
    "S":"f3c19b", "m":"518678", "M":"99c3aa", "v":"796693", "V":"c2a6d4",
    "d":"657f8b", "D":"a9c0bf", "r":"9e6b58", "R":"d5966f",
}

PORTRAITS = {
    "mariam": """
....####....
...#MMMM#...
..#MMmmmm#..
..#MmSSSm#..
..#MS#S#m#..
..#MSSSsm#..
..#MMsSmm#..
..#MMMmMM#..
.#MMMMmmmm#.
#MMMMGGmmrm#
#mmmMGgmmrr#
.##########.
""",
    "rashid": """
...######...
..#VVVVVv#..
.#VvvVVvvv#.
.##Vvvvv###.
..#bSSSb#...
..#S#S#S#...
..#SSSSs#...
...#bbS#....
..##gSg##...
.#RRgGgrr#..
#RRrgGgrrvv#
.##########.
""",
    "zahra": """
...######...
..#DDDDdd#..
.#DDdDDddd#.
.#DDDDDDdd#.
.##dSSSd###.
..#S#S#S#...
..#SSSSs#...
..##SSs##...
.#DDgGgdd#..
#DddgGgdddD#
#DddGgGdddD#
.##########.
""",
}


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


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
    for name, art in PORTRAITS.items():
        (OUT / f"{name}.png").write_bytes(png(art))
