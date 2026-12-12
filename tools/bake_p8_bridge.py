"""Bake the P8B bridge sample; Pillow required, but no runtime dependency.

Pass optional original transparent 1254x1254 atlas to rebake props.
Source forest art remains untouched. Geometry stays in forest.tscn.
"""
from argparse import ArgumentParser
from pathlib import Path
from random import Random
from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "godot_game" / "assets"
OUTPUT = ROOT / "p8_bridge"
RECT = (470, 68, 1090, 533)
# Trunks use centers of existing 8x16 collision rectangles. Rock centers
# use their existing 22x10 rectangles. The visual pivot is at the footprint.
TREES = [(496,115),(536,223),(568,170),(625,247),(647,125),(877,179),
         (920,228),(949,139),(987,201),(1025,164),(1046,122),
         (554,504),(610,451),(655,365),(675,505),(891,425),(896,369),
         (930,465),(956,394),(999,422),(1036,371),(1092,439)]
ROCKS = [(551,259),(953,344),(998,268)]
# Same local center points/widths as region_design.gd. The old triangles
# sometimes painted on top of dirt; reconstruing the road center prevents
# leftover pine silhouettes from appearing to constrict the passage.
ROAD = [(340,305),(560,306),(715,302),(994,312),(1216,302)]
BANKS = [
    (657,0,755), (690,61,786), (728,131,817), (688,197,782),
    (705,245,798), (720,285,816), (755,327,851), (747,381,838),
    (705,434,797), (713,499,807), (753,576,854),
]

def coherent(x, y, octaves):
    # Interpolated, deterministic pigment field: no tonal square grid.
    u,v = x//octaves,y//octaves
    a,b = (x%octaves)/octaves,(y%octaves)/octaves
    a,b = a*a*(3-2*a), b*b*(3-2*b)
    def h(xx,yy):
        return (((xx*7919) ^ (yy*7411) ^ (xx*yy*6907)) % 59 - 29) / 29
    return (h(u,v)*(1-a)+h(u+1,v)*a)*(1-b)+(h(u,v+1)*(1-a)+h(u+1,v+1)*a)*b

def road_d(x, y):
    for (sx,sy),(ex,ey) in zip(ROAD,ROAD[1:]):
        if sx<=x<=ex:
            center = sy+(ey-sy)*(x-sx)/(ex-sx)
            main = abs(y-center)-31
            break
    else:
        main = 999
    if y>=306:
        main = min(main,abs(x-500)-15)
    if y<=306:
        main = min(main,abs(x-900)-15)
    return main

def bank_span(y):
    for (west, sy, east),(w_next, ey, e_next) in zip(BANKS,BANKS[1:]):
        if sy<=y<=ey:
            t = (y-sy)/(ey-sy)
            return west+(w_next-west)*t,east+(e_next-east)*t
    raise ValueError(y)

def palette(c, d):
    return tuple(max(0, min(255, channel + d)) for channel in c)

def props(path):
    img = Image.open(path).convert("RGBA")
    w,h = img.size
    for ident, box, size in [
        ("oak", (0,0,w//2,h//2), (86,84)), ("alder", (w//2,0,w,h//2), (53,72)),
        ("stone", (0,h//2,w//2,h), (30,21)),
    ]:
        crop = img.crop(box)
        crop.putalpha(crop.getchannel("A").point(lambda value: 255 if value>=110 else 0))
        crop = crop.crop(crop.getbbox()).resize(size, Image.Resampling.LANCZOS)
        crop.putalpha(crop.getchannel("A").point(lambda value: 255 if value>=100 else 0))
        padded = Image.new("RGBA",(size[0]+6,size[1]))
        padded.paste(crop,(3,0))
        crop = padded.quantize(colors=100, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
        crop.save(OUTPUT / (ident + ".png"), optimize=True)

def terrain():
    base = Image.open(ROOT / "regions" / "forest.png").convert("RGB")
    l, t, r, b = RECT
    tile = base.crop(RECT)
    rnd = Random(761101)
    old = base.load()
    pixels = tile.load()
    material = Image.new("L", tile.size)
    tag = material.load()
    for y in range(t,b):
        west,east = bank_span(y)
        for x in range(l,r):
            red,green,blue = c = old[x,y]
            i,j = x-l,y-t
            is_bridge = 668<=x<884 and 273<=y<341
            is_water = west+0.7<x<east-0.7
            d = road_d(x,y)
            tree_floor = any(abs(x-a)<=21 and foot-51<y<foot+16 for a,foot in TREES)
            if is_bridge:
                tag[i,j]=4
                if red>100 and green>=70 and red>green*1.14:
                    slat = (x-673)//9
                    p = (x-673)%9
                    c = palette((145,109,76), (slat*11%21)-10 + (11 if p==0 else -7 if p==6 else 0))
                    if 277<=y<284 or 326<=y<334:
                        c = palette((109,81,56), 14 if y in [278,327] else 0)
                else:
                    c = (min(255,red+1),min(255,green+1),max(0,blue-4))
            elif is_water:
                tag[i,j]=2
                bank = min(x-west,east-x)
                # Clear similarly contrasting water/ground edge while
                # blending shallow and central water palettes organically.
                depth = min(1,max(0,(bank+coherent(x,y,15)*4)/22))
                shade = 8*coherent(x,y,34) - 10*depth
                c = palette((74,108,112),round(shade))
                if bank<2.5:
                    c = (82,114,110)
            elif d < 2:
                # Keep bridge-adjacent scene props and ruin stone intact.
                if tree_floor or red>green*1.10 and green>92:
                    tag[i,j]=3
                    shadow = 4*coherent(x,y,21)+9*coherent(x,y,51)
                    c = palette((154,137,105),round(shadow)-round(max(0,6+d)))
            elif tree_floor or green>red+6 and green>blue+7:
                tag[i,j]=1
                level = round(9*coherent(x,y,63)+6*coherent(x,y,29)+2*coherent(x,y,11))
                c = palette((73,88,58),level)
            pixels[i,j]=c
    for _ in range(8900):
        x,y = rnd.randrange(tile.width-6), rnd.randrange(tile.height-3)
        k=tag[x,y]
        if k not in (1,2,3,4):
            continue
        length=rnd.randint(1,6)
        c = palette(pixels[x,y], rnd.choice((-9,-6,4,7,9)))
        for i in range(length):
            if tag[x+i,y]==k:
                pixels[x+i,y]=c
        if k==1 and rnd.randrange(7)==0:
            c=rnd.choice(((94,108,67),(108,120,75),(54,69,47),(90,99,59)))
            for i,j in ((0,0),(1,-1),(2,-1),(3,-2),(3,0)):
                if y+j>=0 and tag[x+i,y+j]==1:
                    pixels[x+i,y+j]=c
    # Short stepped blade clusters and gravel edges, not pixel confetti.
    for _ in range(900):
        x,y=rnd.randrange(5,tile.width-5),rnd.randrange(5,tile.height-4)
        k=tag[x,y]
        if k==1 and 3 in (tag[x-5,y],tag[x+5,y],tag[x,y+3],tag[x,y-3]):
            for dx,dy in ((0,0),(1,0),(1,-1),(2,-2)):
                if tag[x+dx,y+dy]==1:
                    pixels[x+dx,y+dy]=rnd.choice(((102,112,66),(110,116,70),(95,101,62)))
        elif k==3:
            if tag[x+2,y+1]==3:
                pixels[x+1,y+1]=(179,158,119)
                pixels[x+2,y+1]=(121,110,83)
    # A ragged fade eases the unmodified art outside the test rectangle.
    # Do not fade areas formerly occupied by the trees we now mount separately.
    tile = tile.quantize(colors=53, dither=Image.Dither.NONE)
    alpha = Image.new("L", tile.size)
    mask = alpha.load()
    for y in range(tile.height):
        for x in range(tile.width):
            span=min(x,y,tile.width-1-x,tile.height-1-y)
            opacity = max(0, min(255, round(span*255/24)))
            if any(abs(x+l-a)<=20 and a>0 and d-47<y+t<d+12 for a,d in TREES):
                opacity=min(255, round(span*255/8))
            mask[x,y]=opacity
    indices = Image.new("P",tile.size)
    indices.putpalette(tile.getpalette()[:159] * 3 + [0,0,0] * 97)
    indices.putdata([color + level*53 if level<3 else 159
                     for color, level in zip(tile.get_flattened_data(),
                         (0 if a>=236 else 1 if a>=135 else 2 if a>=31 else 3 for a in alpha.get_flattened_data()))])
    indices.save(OUTPUT / "bridge_floor.png",optimize=True,transparency=bytes([255]*53+[186]*53+[78]*53+[0]*97))
    water = Image.new("RGBA", tile.size)
    wp = water.load()
    for y in range(tile.height):
        for x in range(tile.width):
            if tag[x,y]==2:
                wp[x,y]=(239,242,227,mask[x,y])
    water.save(OUTPUT / "flow_mask.png", optimize=True)

if __name__ == "__main__":
    cli = ArgumentParser()
    cli.add_argument("--source-atlas", type=Path)
    args = cli.parse_args()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    terrain()
    if args.source_atlas is not None:
        props(args.source_atlas)
