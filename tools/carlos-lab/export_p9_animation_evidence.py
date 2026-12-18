"""Extract the transparent atlas cells and build the game-scale comparison."""
from io import BytesIO
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ATLAS = ROOT / "godot_game/world_authoring/character_animation"
OUT = ROOT / "docs/evidence/p9-character-animation"
DIRECTIONS = ("south","west","east","north")

with ZipFile(OUT / "transparent-frames.zip", "w", ZIP_DEFLATED) as archive:
    for action, columns in (("walk", 8), ("idle", 3)):
        sheet = Image.open(ATLAS / f"{action}.png").convert("RGBA")
        assert sheet.size == (64*columns,96*len(DIRECTIONS))
        for y, direction in enumerate(DIRECTIONS):
            for x in range(columns):
                frame = sheet.crop((x*64,y*96,(x+1)*64,(y+1)*96))
                stream = BytesIO()
                frame.save(stream,format="PNG",optimize=True)
                archive.writestr(f"{direction}/{action}-{x+1:02}.png",stream.getvalue())

comparison = Image.new("RGB",(1280,520))
for index,name in enumerate(("current-day","c-day")):
    photo = Image.open(OUT / f"{name}.png").convert("RGB")
    comparison.paste(photo.crop((320,0,960,520)),(640*index,0))
comparison.save(OUT / "game-scale.png",optimize=True)
