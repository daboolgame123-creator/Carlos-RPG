"""Render the blacksmith's original pixel portrait with stdlib Python."""

from pathlib import Path
import struct
import zlib

ART = """
....####....
...#ssss#...
..#sssssd#..
..########..
..#bRRRb#...
..#R#R#R#...
..#bRRRb#...
...#bbb#....
..##ggg##...
.##rgGgr##..
#rrgGGggrr#.
#rbgGGgbrr#.
#rbgGGgbrr#.
.#########..
"""
PALETTE = {
    "#":"12211e", "s":"a5b9b9", "d":"5e7779", "b":"774d3e",
    "R":"e5a684", "r":"a96951", "g":"956743", "G":"d39e64",
}


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


if __name__ == "__main__":
    rows = ART.strip().splitlines()
    assert len(rows) == 14 and all(len(row) == 12 for row in rows)
    pixels = b"".join(
        b"\0" + b"".join(bytes.fromhex(PALETTE[c] + "ff") if c != "." else bytes(4)
                          for c in ".." + row + "..")
        for row in ["." * 12] + rows + ["." * 12]
    )
    header = struct.pack(">IIBBBBB", 16, 16, 8, 6, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
    data += chunk(b"IDAT", zlib.compress(pixels, 9)) + chunk(b"IEND", b"")
    (Path(__file__).resolve().parents[1] / "assets" / "smith.png").write_bytes(data)
