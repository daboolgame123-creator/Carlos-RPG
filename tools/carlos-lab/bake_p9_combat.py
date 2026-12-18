"""Author the sword prototype body cels on the approved C grid.

Requires Pillow. Arms and steel are attached by the Godot view to the
production grip. These cels keep the original head and directional wardrobe.
"""
from PIL import Image, ImageDraw
from bake_p9_walk import (
    OUT as WALK_DIR, REFERENCE, CELL, ORIGIN, DIRECTIONS, BLUE, LINEN, TEAL,
    front_cloth, turned_body, head, leg, line, poly,
)

OUT = WALK_DIR.parent / "combat_animation"

# Separate weight shifts and boot positions. Coordinates are at source density.
POSES = {
    "ready": (0, 0, (-7, 0), (7, -2)),
    "load": (2, 1, (-9, 0), (7, -4)),
    "strike": (0, 1, (-10, 0), (10, -2)),
    "recover": (1, 0, (-8, 0), (7, -2)),
    "guard": (3, 3, (-8, 0), (8, -3)),
    "hurt": (1, 2, (-6, 0), (9, -3)),
    "roll": (9, 8, (-6, -2), (6, -2)),
    "fall": (4, 3, (-5, 0), (7, -2)),
}


def cell(reference, facing, name):
    chest, pelvis, left_foot, right_foot = POSES[name]
    image = Image.new("RGBA", CELL)
    draw = ImageDraw.Draw(image)
    x, y = ORIGIN
    profile = facing in ("west", "east")
    direction = 1 if facing != "west" else -1
    feet = [left_foot, right_foot]
    if name == "roll":
        poly(draw, [(x-9,y-13),(x-11,y-23),(x-8,y-28),(x+2,y-26),
                    (x+9,y-23),(x+11,y-14),(x+6,y-9),(x-3,y-9)], BLUE[1])
        poly(draw, [(x-8,y-17),(x-8,y-24),(x-4,y-26),(x+4,y-23),(x+7,y-18),
                    (x+2,y-14),(x-6,y-14)], LINEN[2])
        line(draw, [(x-6,y-23),(x-2,y-21),(x+3,y-19),(x+6,y-18)], TEAL[1], 3)
        head(image, reference, facing, 36)
        return image
    for index, (fx, fy) in enumerate(feet):
        if profile:
            fx *= direction
        offset = (-2 if index == 0 else 2) if profile else (-5 if index == 0 else 5)
        hip = (x + offset, 41 + pelvis)
        y_foot = y + fy
        if name == "strike" and index == 1:
            y_foot += 3 if facing == "south" else -3
        leg(draw, hip, (x + fx, y_foot), facing, "flat", 0, index == 0)
    if facing == "south":
        front_cloth(reference, image, chest, pelvis, 0)
    else:
        turned_body(draw, facing, chest, pelvis, 0, 1 if name in ("strike","hurt") else 0)
    head(image, reference, facing, chest)
    return image


def main():
    reference = Image.open(REFERENCE).convert("RGBA")
    atlas = Image.new("RGBA", (CELL[0]*len(POSES), CELL[1]*len(DIRECTIONS)))
    for row, facing in enumerate(DIRECTIONS):
        for column, name in enumerate(POSES):
            atlas.paste(cell(reference, facing, name), (column*CELL[0], row*CELL[1]))
    atlas.save(OUT / "sword_poses.png", optimize=True)


if __name__ == "__main__":
    main()
