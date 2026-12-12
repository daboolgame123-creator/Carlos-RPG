#!/usr/bin/env python3
"""P8B3 transform-free pose assembly from rigid artwork and authored pivots.

Locked masters and engine-facing atlas registration inherited from P8B2. Each
pose connects explicitly authored joint/paw positions; no whole-image warping
or simulation equations in the asset path. Timing is read from runtime clocks.
"""
from __future__ import annotations

import argparse
from hashlib import sha256
from pathlib import Path
from PIL import Image, ImageDraw
from bake_p8b2_actors import (
    CELL, ORIGIN, HERO_BOUNDS, WOLF_BOUNDS, HERO_SHA, WOLF_SHA,
    DIRECTIONS, read_master, register, combat_body,
)

OUT = Path(__file__).resolve().parents[1] / "godot_game/assets/p8b3_actors"

# (near foot travel, lift, far travel, lift, body rise), local pixel key poses.
# Left/right gaits consciously exchange the contact and passing silhouettes.
WALK = ((-4,0,4,0,0),(-3,0,1,1,0),(-1,0,-2,2,1),
        (4,0,-4,0,0),(1,1,-3,0,0),(-2,2,-1,0,1))
RUN = ((-6,0,6,1,0),(-2,0,2,4,1),(5,2,-5,5,2),
       (6,1,-6,0,0),(2,4,-2,0,1),(-5,5,5,2,2))
BRACE = ((1,0,-2,0,0),(-1,0,0,0,-1),(4,0,-3,0,-1),
         (3,0,-2,0,-1),(1,0,-1,0,0))

# (hind near, front near, hind far, front far): (travel, lift). 4 paw
# trajectories replace the old raster re-shaping of the whole hindquarter.
WOLF_IDLE = ((0,0),(0,0),(0,0),(0,0))
WOLF_WALK = (
    ((-3,0),(2,0),(2,1),(-2,0)), ((-1,0),(4,0),(4,0),(0,1)),
    ((1,1),(-3,1),(-3,0),(2,2)), ((2,1),(-2,0),(-3,0),(2,0)),
    ((4,0),(0,1),(-1,0),(4,0)), ((-3,0),(2,2),(1,1),(-3,1)),
)
WOLF_RUN = (
    ((-5,0),(5,1),(3,1),(-2,2)), ((-3,1),(5,0),(0,2),(3,1)),
    ((1,3),(-2,1),(-4,1),(5,0)), ((5,2),(-5,0),(-1,3),(2,1)),
    ((5,0),(-1,3),(4,2),(-5,0)), ((1,1),(3,4),(5,0),(-4,2)),
)
# Three weight transfers during warning; four separate strike/recovery poses.
# Each row describes body and head rigid translation, not their scale.
WOLF_ACTION = (
    (((0,0),(-1,0),(-1,0),(0,0)), -1,  0, -1,  1),
    (((1,0),(-2,0),( 0,0),(-1,0)), -2, -1, -1,  1),
    (((1,0),(-3,0),(-1,0),(-3,0)), -3, -1, -2,  2),
    (((-4,1),(6,0),(-3,1),(4,1)),   3,  1,  4, -1),
    (((-2,0),(4,0),(-2,0),(2,1)),   2,  0,  2,  0),
    (((-1,0),(3,0),(-1,0),(2,0)),   1,  0,  1,  0),
    (((0,0),(1,0),(0,0),(1,0)),     0,  0,  0,  0),
)

AXIS = ((0.0,1.0),(.72,.68),(1.0,.12),(.72,-.68),(0.0,-1.0))
BOOTS = (("#403932", "#67513e"),("#393632","#56483c"))
TROUSERS = (("#3e4139","#54564b"),("#323630","#464a3f"))
FUR = (("#4f4a41","#8a7b65"),("#403e38","#6e6456"))

def pt(x: float, y: float) -> tuple[int,int]:
    return round(x), round(y)

def leg(draw: ImageDraw.ImageDraw, h, k, a, width, tones, foot) -> None:
    draw.line((h,k,a), fill=tones[0], width=width+1)
    draw.line((h,k,a), fill=tones[1], width=width-1)
    # one native shade pixel, anchored to the same knee and boot across frames
    draw.point(k, fill=tones[1])
    draw.line((a, foot),fill=tones[0],width=2)

def torso_layer(base: Image.Image, bottom: int) -> Image.Image:
    return base.crop((0,0,CELL[0],bottom))

def ranger_pose(base: Image.Image, heading: int, sample) -> Image.Image:
    near, lift, far, far_lift, rise = sample
    x,y = ORIGIN
    ax,ay = AXIS[heading]
    spread = (3.2,2.8,1.9,2.6,3.2)[heading]
    f = Image.new("RGBA", CELL)
    draw = ImageDraw.Draw(f)
    for i,(travel,up) in enumerate(((far,far_lift),(near,lift)),start=0):
        side = (-1,1)[i]
        # Depth is foreshortening, not a y-scale transform of the artwork.
        foot = pt(x+side*spread+travel*ax, y-1+0.35*travel*ay-up)
        hip = pt(x+side*spread*.72,25-rise)
        knee = pt((hip[0]+foot[0])*.5 + ax*(1.8+1.0*up),
                  (hip[1]+foot[1])*.5 - .60*up)
        leg(draw,hip,knee,foot,4,TROUSERS[1-i],
            pt(foot[0]+1.7*ax, foot[1]+max(0,ay)))
        draw.line((pt(foot[0]-.6,foot[1]-2),foot),fill=BOOTS[1-i][1],width=2)
    f.alpha_composite(torso_layer(base,29), (0,-rise))
    return f

def wolf_pose(base: Image.Image, heading: int, sample, body_forward=0,
              rise=0, head_forward=0, head_lower=0) -> Image.Image:
    x,y = ORIGIN
    ax,ay = AXIS[heading]
    f = Image.new("RGBA", CELL)
    draw = ImageDraw.Draw(f)
    # Each direction has existing original shoulder/haunch projections.
    flank = (1,8,11,7,1)[heading]
    hflank = (1,8,11,6,1)[heading]
    near_y = (29,28,29,27,27)[heading]
    for i in (2,3,0,1):
        step,up = sample[i]
        front = i%2
        far = i>=2
        base_x = x + (flank if front else -hflank)
        base_x += (-2 if far else 2) if heading in (0,4) else (-2 if far else 1)
        socket = pt(base_x+ax*body_forward,near_y-rise-(2 if far else 0))
        foot = pt(base_x+step*ax, y-2-(3 if far else 0)-up+step*ay*.3)
        bend = pt((socket[0]+foot[0])*.5+(1.3 if front else -2.1)*ax,
                  (socket[1]+foot[1])*.5-(1 if up else 0))
        leg(draw,socket,bend,foot,3,FUR[1 if far else 0],pt(foot[0]+ax,foot[1]))
    # Head and rest of torso are rigid parts copied from the same master.
    # Feather the seam by overdraw of a few native overlap pixels, no rescale.
    body = torso_layer(base,32)
    if heading in (1,2,3) and (head_forward or head_lower):
        split = x+(7 if heading in (1,2) else 4)
        head = body.crop((split-6,0,CELL[0],28))
        ImageDraw.Draw(body).rectangle((split,0,CELL[0],27),fill=(0,0,0,0))
        f.alpha_composite(body,pt(body_forward*ax,-rise))
        f.alpha_composite(head,pt(split-6+(head_forward+body_forward)*ax,-rise+head_lower))
    else:
        f.alpha_composite(body,pt(body_forward*ax,-rise+0.32*body_forward*ay))
    return f

def assemble(source: Image.Image, wolf: bool) -> Image.Image:
    dims = ([(13,29),(37,29),(44,30),(34,30),(13,29)] if wolf
            else [(15,39),(14,39),(12,39),(14,39),(15,39)])
    pivots = [6,20,23,17,6] if wolf else [7,7,6,7,7]
    atlas = Image.new("RGBA",(8*CELL[0],(20 if wolf else 18)*CELL[1]))
    for col,heading in enumerate(DIRECTIONS):
        base,top = register(source,(WOLF_BOUNDS if wolf else HERO_BOUNDS)[heading],
                            dims[heading],pivots[heading])
        if wolf:
            frames = [wolf_pose(base,heading,WOLF_IDLE)]
            frames += [wolf_pose(base,heading,s) for s in WOLF_WALK]
            frames += [wolf_pose(base,heading,s,0,1 if i in (1,4) else 0)
                       for i,s in enumerate(WOLF_RUN)]
            frames += [wolf_pose(base,heading,*s) for s in WOLF_ACTION]
        else:
            base = combat_body(base,top,heading)
            frames = [ranger_pose(base,heading,(0,0,0,0,0))]
            frames += [ranger_pose(base,heading,s) for s in (*WALK,*RUN,*BRACE)]
        assert len(frames)==(20 if wolf else 18)
        for row,frame in enumerate(frames):
            if col>=5:
                old=frame
                frame=Image.new("RGBA",CELL)
                frame.alpha_composite(old.transpose(Image.Transpose.FLIP_LEFT_RIGHT),(1,0))
            atlas.alpha_composite(frame,(col*CELL[0],row*CELL[1]))
    return atlas

def main() -> None:
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("hero",type=Path)
    parser.add_argument("wolf",type=Path)
    parser.add_argument("--output",type=Path,default=OUT)
    a=parser.parse_args()
    a.output.mkdir(parents=True,exist_ok=True)
    for name,src,expected,is_wolf in (
        ("ranger-sequence.png",a.hero,HERO_SHA,False),
        ("wolf-sequence.png",a.wolf,WOLF_SHA,True),
    ):
        file=a.output/name
        assemble(read_master(src,expected),is_wolf).save(file,optimize=True)
        print(sha256(file.read_bytes()).hexdigest(),name)
if __name__=="__main__":
    main()
