"""Bake the authored poses into atlas cells and transparent PNG contact sheets.

Pillow 12.2.0. All coordinates describe art on a 64x96 canvas. No interpolation
or sprite deformation is needed in Godot. East and west are drawn separately
so that the sash and pouch never switch shoulders or hips.
"""
from pathlib import Path
import json
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "godot_game/world_authoring/character_animation"
EVIDENCE = ROOT / "docs/evidence/p9-character-animation"
REFERENCE = OUT.parent / "characters/c.png"
CELL = (64, 96)
ORIGIN = (32, 72)
DIRECTIONS = ("south", "west", "east", "north")
WALK = 8
IDLE = 3
INK = "#191521"
PLUM = "#30202a"
HAIR = ("#30202a", "#513131", "#86513a")
SKIN = ("#79412e", "#a35937", "#c77345", "#e9975a", "#ffc888")
LINEN = ("#825e4d", "#ac8668", "#d2ad84", "#eac79d", "#ffe2b7", "#fff1d3")
RUST = ("#844030", "#b45335", "#db7448", "#f89e66")
BLUE = ("#252437", "#3a354c", "#514966", "#685f79")
TEAL = ("#1d313a", "#2b5059", "#457a7b", "#73aaa0")
LEATHER = ("#51332c", "#86513a", "#b57b4f", "#e8ad71")

# Shift of the crease at the sternum, the hips and the swing arcs at each
# contact/down/pass/up drawing. Paired sets swap the supporting leg.
TORSO = (0, 2, 0, -1, 0, 2, 0, -1)
PELVIS = (0, 1, 0, -1, 0, 1, 0, -1)
SWING = (-0.79, -0.65, -0.09, 0.64)
LIFT = (1, 4, 9, 5)
ARMS = (-8, -5, -1, 5, 8, 5, 1, -5)
CYCLE = (32.0, 38.4, 38.4, 32.0)


def poly(draw, points, fill, outline=INK):
    draw.polygon([(round(x), round(y)) for x, y in points], fill=fill, outline=outline)


def line(draw, points, fill, width=1):
    draw.line([(round(x), round(y)) for x, y in points], fill=fill, width=width)


def tape(draw, points, widths, colors):
    """Fill the silhouette and shade the lit face of a bent limb."""
    left = [(x - w, y) for (x, y), w in zip(points, widths)]
    right = [(x + w, y) for (x, y), w in zip(points, widths)]
    poly(draw, left + right[::-1], colors[0])
    lit = [(x - w + 1, y) for (x, y), w in zip(points, widths)]
    seam = [(x + w * .32, y) for (x, y), w in zip(points, widths)]
    poly(draw, lit + seam[::-1], colors[1], None)
    line(draw, [(x - w + 2, y) for (x, y), w in zip(points[:2], widths)], colors[2])


def boot(draw, foot, facing, roll, far):
    x, y = foot
    cast = LEATHER[0] if far else LEATHER[1]
    lit = LEATHER[1] if far else LEATHER[2]
    if facing in ("east", "west"):
        sign = 1 if facing == "east" else -1
        # The selected heel or toe is the origin of the contact drawing.
        toe = 7 if roll != "toe" else 0
        heel = -2 if roll != "toe" else -8
        lift = 3 if roll != "flat" else 0
        points = [(heel, -7-lift), (heel+4,-7-lift), (toe-2,-3),
                  (toe,-2 if roll != "heel" else -4), (toe,0 if roll != "heel" else -3),
                  (heel+1,0 if roll != "toe" else -4), (heel,-2-lift)]
        path = lambda coords: [(x+sign*a,y+b) for a,b in coords]
        poly(draw, path(points), cast)
        line(draw, path([(heel+1,-6-lift),(heel+4,-4-lift)]), lit)
        line(draw, path([(toe-3,-2),(toe-1,-2)]), lit)
        return (x + sign*(heel+2), y - 6 - lift)
    width = 3 if far else 4
    heel = 3 if roll == "toe" else 0
    poly(draw, [(x-width+1,y-8-heel), (x+width-1,y-8-heel), (x+width,y-3),
                (x+width-1,y), (x-width,y), (x-width-1,y-3)], cast)
    line(draw, [(x-width+1,y-6-heel),(x+width-2,y-6-heel)], lit)
    line(draw, [(x-width+1,y-2),(x+width-2,y-2)], lit if facing == "south" else cast)
    return (x, y-7-heel)


def leg(draw, hip, foot, facing, rolling, lifted, far):
    # Boot top repeats the cut of the cuff. The knee arcs across the next
    # pose in the swing instead of drifting with a translated straight leg.
    x,y = foot
    side = 1 if facing == "east" else -1
    if facing in ("east", "west"):
        heel = -8 if rolling == "toe" else -2
        ankle = (x+side*(heel+2),y-6-(3 if rolling != "flat" else 0))
    else:
        ankle = (x,y-7-(3 if rolling == "toe" else 0))
    middle = ((hip[0]+ankle[0])*.5 + (side * lifted*.27 if facing in ("east","west") else 0),
              (hip[1]+ankle[1])*.49 + (1 if lifted else -1))
    colors = (BLUE[0], BLUE[1], BLUE[2]) if far else (BLUE[1], BLUE[2], BLUE[3])
    tape(draw, [hip, middle, ((middle[0]+ankle[0])*.5, (middle[1]+ankle[1])*.5), ankle], [5,4.5,3.5,2.5], colors)
    line(draw, [(middle[0]-2,middle[1]+3), (middle[0],middle[1]+2),(middle[0]+1,middle[1])],
         BLUE[0] if far else BLUE[1])
    line(draw, [(ankle[0]-2,ankle[1]-4),(ankle[0]+1,ankle[1]-2)], BLUE[0] if far else BLUE[1])
    boot(draw, foot, facing, rolling, far)


def arm(draw, shoulder, swing, facing, nearer, breath):
    sx,sy = shoulder
    spread = -1 if sx < ORIGIN[0] else 1
    if facing in ("east","west"):
        spread = 1 if facing == "east" else -1
        elbow = (sx + .37 * swing * spread - 2 * spread, sy+11)
        hand = (sx + swing*spread, sy+23 - abs(swing)*.46 + breath)
    else:
        elbow = (sx + spread * 1.5 + swing*.13, sy+11-swing*.32)
        hand = (elbow[0]-spread*(1 if nearer else 0), sy+22-swing*.53+breath)
    cuff = ((sx+elbow[0])*.5, (sy+elbow[1])*.5+1)
    palm = (hand[0]+(1 if nearer else -1), hand[1]-4)
    fabric = LINEN[1:4] if nearer else LINEN[:3]
    tape(draw, [(sx,sy), (sx,sy+2), cuff, elbow], [2,3.5,4,3], fabric)
    line(draw, [(elbow[0]-2,elbow[1]-1),(elbow[0]+2,elbow[1])], LINEN[2] if nearer else LINEN[1])
    skin = SKIN[1:4] if nearer else SKIN[:3]
    tape(draw, [elbow, palm, hand], [2.5,2.5,2], skin)


def front_cloth(reference, out, chest, pelvis, breath):
    # Transfer the approved folds and the asymmetric trim via a torso-only
    # stencil. The hem is redrawn for each stance, clean of the original legs.
    clip = Image.new("L", reference.size)
    poly(ImageDraw.Draw(clip), [(12,10),(19,10),(22,13),(23,19),(22,27),
                               (23,33),(22,36),(8,36),(7,30),(8,20),(7,15)], 255, None)
    tile = reference.copy()
    from PIL import ImageChops
    tile.putalpha(ImageChops.multiply(tile.getchannel("A"), clip))
    tile = tile.crop((0,10,32,34))
    out.alpha_composite(tile, (16, 15+chest))
    draw = ImageDraw.Draw(out)
    top = 35+chest
    bottom = 44+pelvis
    poly(draw, [(23,top),(38,top-1),(40,bottom),(38,bottom+1),
                 (25,bottom+1),(22,bottom-1)], LINEN[2])
    poly(draw, [(24,top+2),(28,top),(34,top+1),(30,bottom-1),(24,bottom)], LINEN[4], None)
    poly(draw, [(37,top),(39,bottom-1),(36,bottom),(34,top+2)], LINEN[1], None)
    line(draw, [(26,top+2+breath),(26,bottom-2),(25,bottom)], LINEN[5])
    draw_sash(draw, 24, 39, top, 37, bottom, breath)
    pouch(draw, 24, top+4)


def draw_sash(draw, left, right, y, end, bottom, beat):
    poly(draw, [(left,y-2),(right,y-3),(right,y+1),(left+1,y+3)], TEAL[1], TEAL[0])
    line(draw, [(left+1,y),(right-1,y-1)], TEAL[2])
    poly(draw, [(end-3,y),(end+1,y-1),(end+beat+1,bottom-2),(end+beat-3,bottom-1)], TEAL[1], TEAL[0])
    line(draw, [(end-2,y+1),(end+beat-2,bottom-3)], TEAL[2])
    line(draw, [(end+beat-2,bottom-4),(end+beat,bottom-4)], LINEN[2])


def pouch(draw, x,y):
    poly(draw, [(x-3,y-2),(x+3,y-2),(x+4,y+4),(x+2,y+6),(x-3,y+5),(x-4,y+1)], LEATHER[0])
    poly(draw, [(x-3,y-1),(x+2,y-1),(x+3,y+1),(x,y+3),(x-2,y+2)], LEATHER[1], None)
    line(draw, [(x-2,y),(x+1,y)], LEATHER[2])
    draw.point((x,y+2),LEATHER[3])


def turned_body(draw, facing, chest, pelvis, breath, twist):
    profile = facing != "north"
    sign = 1 if facing == "east" else -1
    x = 32
    y = 17+chest
    bottom = 44+pelvis
    left = x-(7 if profile else 11)
    right = x+(7 if profile else 11)
    poly(draw, [(left+1,y+3),(x-3,y),(x+4,y),(right,y+3),
                (right-1,y+13),(right-3,y+19),(right,bottom-1),
                (right-4,bottom+1),(left+3,bottom),(left-1,bottom-1),(left+2,y+18),(left-1,y+9)], LINEN[2])
    poly(draw, [(left+2,y+4),(x-3,y+1),(x+1,y+4),(x-2,y+16),
                (x-3,bottom-2),(left+1,bottom-2),(left+3,y+18)], LINEN[4], None)
    poly(draw, [(x+2,y+4),(right-1,y+5),(right-4,y+18),(right-1,bottom-2),
                (right-5,bottom-1),(x+2,y+19)], LINEN[1], None)
    line(draw, [(left+5,y+8+breath),(left+4,y+19),(left+3,bottom-2)], LINEN[5])
    line(draw, [(right-4,y+9),(right-5,y+18),(right-2,bottom-3)], LINEN[0])
    if not profile:
        # Left shoulder is screen left from behind.
        route = [(left+2,y+1),(left+8,y+1),(x+twist,y+10),
                 (right-1,y+16),(right-2,y+20),(right-7,y+19),(x-3,y+13),(left+1,y+6)]
        poly(draw, route, RUST[1], RUST[0])
        line(draw, [route[0], (x-5,y+7),(x+1,y+12),(right-2,y+17)], RUST[2], 2)
        line(draw, [route[-1], (x-4,y+11),(x+1,y+15),(right-4,y+19)], BLUE[1])
        draw_sash(draw, left+2,right-2,y+20,left+5,bottom,twist)
        pouch(draw,right-2,y+24)
    elif sign == -1:
        # Camera on the traveler's left, with the shoulder drape visible.
        poly(draw, [(x-6,y+3),(x-3,y),(x+3,y+1),(x+5,y+5),(x+4,y+12),
                    (x+2,y+20),(x-3,y+18),(x-4,y+10)], RUST[1], RUST[0])
        line(draw, [(x-4,y+3),(x-2,y+5),(x-1,y+13),(x-2,y+17)], RUST[2], 2)
        line(draw, [(x+4,y+5),(x+3,y+13),(x+1,y+19)], BLUE[1])
        draw_sash(draw,left+2,right-2,y+19,x-1,bottom,twist)
    else:
        # The far shoulder and trim peek out at the neckline.
        poly(draw, [(x-6,y+3),(x-3,y),(x,y+1),(x-2,y+6),(x-6,y+9)], RUST[1], RUST[0])
        draw_sash(draw,left+2,right-2,y+19,left+3,bottom,twist)
        pouch(draw,x+3,y+23)


def head(out, reference, facing, chest):
    if facing == "south":
        out.alpha_composite(reference.crop((10,0,22,11)), (26,5+chest))
        return
    draw = ImageDraw.Draw(out)
    x,y = 32,5+chest
    if facing == "north":
        poly(draw, [(x-5,y+4),(x-4,y+1),(x-2,y),(x+3,y),(x+5,y+2),
                    (x+5,y+7),(x+3,y+9),(x+2,y+11),(x-2,y+11),(x-3,y+9),(x-5,y+8)], SKIN[2])
        poly(draw, [(x-5,y+3),(x-4,y+1),(x-1,y),(x+3,y),(x+5,y+2),
                    (x+5,y+7),(x+2,y+9),(x-3,y+9),(x-5,y+6)], HAIR[0])
        line(draw, [(x-4,y+3),(x-3,y+2),(x-1,y+2),(x,y+1)], HAIR[2])
        line(draw, [(x-3,y+5),(x-1,y+4),(x+1,y+5),(x+3,y+3)], HAIR[1], 2)
        line(draw, [(x-3,y+7),(x-2,y+6),(x+1,y+7)], HAIR[1])
    else:
        sign = 1 if facing == "east" else -1
        path = lambda coords: [(x+sign*a,y+b) for a,b in coords]
        poly(draw, path([(-5,3),(-4,1),(0,0),(4,2),(5,4),(5,5),(6,7),(4,7),
                         (4,9),(2,10),(1,12),(-2,11),(-2,9),(-5,7)]), SKIN[2])
        poly(draw, path([(-5,2),(-3,0),(0,0),(4,1),(5,3),(4,5),(2,3),
                         (0,5),(-1,7),(-4,8),(-5,6)]), HAIR[0])
        line(draw, path([(-4,3),(-2,2),(1,1),(3,2)]), HAIR[2])
        line(draw, path([(-4,5),(-2,4),(-1,4),(1,2)]), HAIR[1])
        line(draw, path([(2,4),(4,5),(4,6),(5,7)]), SKIN[3 if sign == 1 else 4])
        line(draw, path([(2,6),(3,6)]), PLUM)
        line(draw, path([(-1,6),(-1,7)]), SKIN[3])
        line(draw, path([(2,8),(3,8)]), SKIN[0])


def frame(reference, row, beat, idle=False):
    facing = DIRECTIONS[row]
    out = Image.new("RGBA", CELL)
    draw = ImageDraw.Draw(out)
    x,y = ORIGIN
    chest = 0 if idle else TORSO[beat]
    pelvis = 0 if idle else PELVIS[beat]
    breath = beat if idle else 0
    profile = facing in ("east","west")
    span = CYCLE[row] / 2  # half-cycle travel in source pixels at .5x scale
    if not idle:
        span *= 2
    phase = beat % 4
    supported = beat // 4
    stride = span * (.375-phase*.25)
    swing = span*.5*SWING[phase]
    facing_sign = -1 if facing in ("west","north") else 1
    positions = []
    for side in range(2):
        contact = not idle and side == supported
        offset = 0 if idle else stride if contact else swing
        lift = 0 if idle or contact else LIFT[phase]
        roll = "flat" if idle else (
            ("heel","flat","flat","toe")[phase] if contact else ("toe","toe","flat","heel")[phase])
        if profile:
            foot = (x + facing_sign*offset + (-1 if side == 0 else 1),
                    y-3 + side*3 - lift)
            hip = (x + (-1 if side == 0 else 1), 41+pelvis)
        else:
            foot = (x + (-5 if side == 0 else 5), y-1+facing_sign*offset*(.79 if contact else .69)-lift*.72)
            hip = (foot[0], 40+pelvis)
        positions.append((hip, foot, roll, lift, contact))
    order = ([0,1] if facing == "east" else [1,0]) if profile else sorted(range(2), key=lambda side: positions[side][1][1])
    shoulders = [(x-9,20+chest), (x+9,20+chest)]
    if profile:
        shoulders = [(x+facing_sign*2,19+chest),(x-facing_sign*3,20+chest)]
    far_arm = order[0] if profile else (0 if facing == "north" else 1)
    near_arm = 1-far_arm
    angles = [0,0] if idle else [ARMS[beat], -ARMS[beat]]
    arm(draw, shoulders[far_arm], angles[far_arm], facing, False, breath//2)
    for side in order:
        hip, foot, roll, lift, _ = positions[side]
        leg(draw, hip, foot, facing, roll, lift, side == order[0])
    if facing == "south":
        front_cloth(reference,out,chest,pelvis,breath)
    else:
        turned_body(draw,facing,chest,pelvis,breath,0 if idle else (1 if ARMS[beat] > 0 else -1))
    arm(draw, shoulders[near_arm], angles[near_arm], facing, True, breath//2)
    if facing == "west":
        line(ImageDraw.Draw(out), [(29,21+chest),(30,19+chest),(32,20+chest)], RUST[2], 2)
    if idle and breath:
        draw = ImageDraw.Draw(out)
        # Move one crease and a collar highlight. The head, boots and origin
        # stay where they were during the previous breathing drawing.
        line(draw, [(31,20),(32,20+breath),(33,21+breath)], LINEN[3])
    head(out,reference,facing,chest)
    plant = positions[supported][1] if not idle else None
    return out, [round(axis) for axis in plant] if plant else None


def bake(rows, name, reference, idle=False):
    columns = IDLE if idle else WALK
    sheet = Image.new("RGBA", (CELL[0]*columns, CELL[1]*len(rows)))
    support = []
    for index,row in enumerate(rows):
        anchors = []
        for col in range(columns):
            sprite, anchor = frame(reference,row,col,idle)
            bounds = sprite.getbbox()
            assert bounds and min(bounds[:2]) > 0 and bounds[2] < CELL[0] and bounds[3] < CELL[1]
            sheet.paste(sprite,(col*CELL[0],index*CELL[1]))
            anchors.append(anchor)
        support.append(anchors)
    sheet.save(OUT / f"{name}.png", optimize=True)
    return support


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--front-only", action="store_true")
    args = parser.parse_args()
    reference = Image.open(REFERENCE).convert("RGBA")
    rows = range(1 if args.front_only else 4)
    plants = bake(rows,"walk",reference)
    bake(rows,"idle",reference,True)
    (OUT / "poses.json").write_text(json.dumps({
        "cell":CELL,"origin":ORIGIN,"directions":DIRECTIONS[:len(rows)],
        "cycle_world_px":CYCLE[:len(rows)],"support_px":plants
    },indent=2)+"\n",encoding="utf-8")
    backdrop = (36,43,45)
    for row in rows:
        frames = []
        for phase in range(WALK):
            sprite,_ = frame(reference,row,phase)
            card = Image.new("RGB",CELL,backdrop)
            card.paste(sprite,mask=sprite.getchannel("A"))
            frames.append(card.resize((256,384),Image.Resampling.NEAREST))
        frames[0].save(EVIDENCE / f"{DIRECTIONS[row]}.gif",save_all=True,
                       append_images=frames[1:],duration=[40,50,40,50]*2 if row in (1,2) else [40,40,30,40]*2,loop=0,
                       disposal=2,optimize=True)
    sheet = Image.open(OUT / "walk.png")
    sheet.resize((sheet.width*2,sheet.height*2),Image.Resampling.NEAREST).save(EVIDENCE / ("front-draft.png" if args.front_only else "poses.png"))


if __name__ == "__main__":
    main()
