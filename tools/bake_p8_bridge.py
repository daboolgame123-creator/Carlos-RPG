"""Bake the P8B bridge sample; Pillow required, but no runtime dependency.

Pass optional original transparent 1254x1254 atlas to rebake props.
Source forest art remains untouched. Geometry stays in forest.tscn.
"""
from argparse import ArgumentParser
from pathlib import Path
import re
from random import Random
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1] / "godot_game" / "assets"
OUTPUT = ROOT / "p8_bridge"
RECT = (316, 0, 1408, 576)
REPO = ROOT.parents[1]
# One authoritative foot list. Bake only erases a baked sprite when the
# same pixel coordinate mounts a corresponding Y-sorted replacement.
ART = REPO / "godot_game" / "presentation" / "p8_bridge_art.gd"
FOREST = REPO / "godot_game" / "world" / "regions" / "forest.tscn"

def feet(name, shape):
    block = re.search(r"const " + name + r" := \[(.*?)\]", ART.read_text(), re.S)
    assert block is not None
    refs = [tuple(map(int, p)) for p in re.findall(r"Vector2\((\d+),(\d+)\)", block[1])]
    boxes = set(re.findall(r'position = Vector2\((\d+)\.0, (\d+)\.0\)\nshape = SubResource\("' + shape + r'"\)', FOREST.read_text()))
    assert len(refs) == len(set(refs)) and set(refs) <= {tuple(map(int, p)) for p in boxes}
    return refs
# Same local center points/widths as region_design.gd. The old triangles
# sometimes painted on top of dirt; reconstruing the road center prevents
# leftover pine silhouettes from appearing to constrict the passage.
ROAD = [(0,306),(340,305),(560,306),(715,302),(994,312),(1216,302),(1536,306)]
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
    if 188 <= y <= 310:
        main = min(main, abs(x-1130)-10)
    if 306 <= y <= 445:
        branch = 1249 + (y-306)*0.79 if y < 390 else 1316
        main = min(main, abs(x-branch)-6)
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

def smooth01(t):
    t = max(0, min(1, t))
    return t*t*(3-2*t)

def tinted(c, delta):
    return tuple(max(0,min(255,round(channel+offset))) for channel,offset in zip(c,delta))

def blend(a,b,t):
    return tuple(round(x+(y-x)*t) for x,y in zip(a,b))

def footprint(mask, coords, left, top, right, bottom, value):
    draw = ImageDraw.Draw(mask)
    for x,y in coords:
        draw.rectangle((x-RECT[0]+left,y-RECT[1]+top,x-RECT[0]+right,y-RECT[1]+bottom),fill=value)

def architecture(source):
    original = Image.open(source).convert("RGBA")
    assert original.size == (169, 164), original.size
    # At 1 world pixel per texel, the stone supports align with the
    # existing ruin feet x=459.5 and 540.0. The open middle remains open.
    arch = original.resize((140, 109), Image.Resampling.LANCZOS)
    for y in range(arch.height):
        for x in range(arch.width):
            r,g,b,a = arch.getpixel((x,y))
            # Cool neutral limestone with restrained yellow-green moss;
            # match the daylight values already used on the new rocks.
            r,g,b = tinted((r,g,b),(-4,-2,0))
            arch.putpixel((x,y),(r,g,b,0 if a < 60 else a))
    arch.save(OUTPUT/"ruins_arch.png", optimize=True)

# Exact painter colors for inherited conifer ink only. Do not put opaque
# rectangular grass tiles behind a tree in a partially blended area.
LEGACY_TREE = {(52,73,58),(69,96,74),(94,120,85),(63,81,62),(62,52,48),(165,123,83)}
LEGACY_ROCK = {(78,82,80),(121,123,105),(156,154,126)}
LEGACY_ROAD = {(185,155,112),(165,138,98),(121,108,84),(170,142,103),(189,161,120)}
SPRING = [(1114,133),(1128,116),(1196,116),(1218,132),(1219,161),(1190,173),(1135,174),(1113,157)]

def inside_depth(x, y, outline):
    distance=999.0
    inside=False
    for (ax,ay),(bx,by) in zip(outline,outline[1:]+outline[:1]):
        dx,dy=bx-ax,by-ay
        t=min(1,max(0,((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy)))
        distance=min(distance,((x-ax-dx*t)**2+(y-ay-dy*t)**2)**.5)
        if (ay>y)!=(by>y) and x < ax+(bx-ax)*(y-ay)/(by-ay): inside=not inside
    return distance if inside else -distance

def terrain():
    trees = feet("TREES", "Rect_8x16")
    rocks = feet("ROCKS", "Rect_22x10")
    base = Image.open(ROOT/"regions"/"forest.png").convert("RGB")
    l,t,r,b = RECT
    tile = base.crop(RECT)
    rnd = Random(761102)
    old = base.load()
    pixels = tile.load()
    material = Image.new("L", tile.size)
    tag = material.load()
    replaced = Image.new("L", tile.size)
    footprint(replaced,trees,-28,-58,27,10,1)
    footprint(replaced,rocks,-14,-14,14,7,2)
    force = replaced.load()
    by_water = Image.new("L", tile.size)
    water_strength = by_water.load()
    envelope = Image.new("L",tile.size)
    alpha = envelope.load()
    # All appearances fade in from outside the sample; inside a swept
    # footprint we must remove the full old tree, including its stump.
    for y in range(t,b):
        west,east = bank_span(y)
        for x in range(l,r):
            i,j = x-l,y-t
            rr,gg,bb = c = old[x,y]
            noise = coherent(x,y,17)*0.59 + coherent(x,y,41)*0.41
            far = min((x-l+noise*13)/112, (r-1-x+noise*13)/214, (y-t+noise*9)/62, (b-1-y+noise*9)/62)
            w = smooth01(far)
            # Never touch outermost pixels; limit this to one overlay.
            if min(i,j,r-1-x,b-1-y)<1: w=0
            is_bridge = 665<=x<887 and 272<=y<342
            d = road_d(x,y)+noise*2.2
            bank = min(x-west,east-x)
            object_id=force[i,j]
            erased=(object_id==1 and c in LEGACY_TREE or object_id==2 and c in LEGACY_ROCK)
            if is_bridge:
                if rr>100 and gg>=70 and rr>gg*1.14:
                    tag[i,j] = 4
                    slat=(x-673)//9
                    p=(x-673)%9
                    c=tinted((145,109,76),((slat*11%21)-10+(8 if p==0 else -5 if p==6 else 0),)*3)
                    if y in (278,327): c=(123,95,66)
                else:
                    c=tinted(c,(2,2,-2))
            elif bank>=-3.5:
                # Body of water aligns with the existing polygon;
                # a +/-2px color fringe softens wet gravel at its edge.
                depth = smooth01((bank+noise*3)/27)
                bank_t = smooth01((bank+3.1+noise*1.8)/7)
                water_col = blend((99,126,118),(56,88,99),depth)
                shoal = coherent(x,y,10)*3.1+coherent(x,y,25)*2.1
                water_col=tinted(water_col,(shoal,shoal,shoal))
                shore=blend((85,97,67),(110,107,78),smooth01((bank+4.3)/3.4))
                c=blend(shore,water_col,bank_t)
                tag[i,j]=2 if bank>4 else 5
                water_strength[i,j]=round(255*smooth01((bank-3)/11)*w)
            elif 1112<=x<1221 and 114<=y<175 and bb>gg and gg>rr and (depth:=inside_depth(x,y,SPRING)) >= 0:
                tag[i,j]=2
                col=blend((89,115,109),(58,92,98),smooth01(depth/21))
                v=round(4*coherent(x,y,9)+3*coherent(x,y,21))
                c=tinted(col,(v,v,v))
            elif 446<=x<554 and 405<=y<455 and c in LEGACY_ROCK:
                # Keep the inherited ruin footprint and slate walkway;
                # age only its ground pixels. The arch sprite is separate.
                tag[i,j]=6
                v=round(coherent(x,y,7)*8+coherent(x,y,21)*5)
                # Worn ashlar/tread clusters in cooler limestone.
                row=y//5
                joint=(x+(row%2)*5)%11 in (0,1) or y%5==0
                base_stone=(95,100,87) if joint else (113,117,101)
                c=tinted(blend(c,base_stone,.77),(v,v,v-1))
            elif c in LEGACY_ROAD or (d<3.5 and erased):
                tag[i,j]=3
                v=round(8*coherent(x,y,46)+4*coherent(x,y,14))
                bank_hue=smooth01((d+1.5)/5.0)
                # Keep unknown inherited minor branches at their old shape
                # and target color instead of drawing new shoulders.
                if d>9: bank_hue=0.19
                c=tinted(blend((159,139,106),(119,113,86),bank_hue),(v,v,v-1))
            elif erased or gg>rr+5 and gg>bb+6:
                tag[i,j]=1
                v=round(7*coherent(x,y,72)+5*coherent(x,y,29)+3*coherent(x,y,11))
                c=tinted(blend((73,87,55),(92,102,66),smooth01((d-3)/-10)),(v,v,v-1))
            if erased and min(i,j,r-1-x,b-1-y)>4:
                w=max(w,.98)
            alpha[i,j]=round(w*255)
            pixels[i,j]=c
    # sparse grouped details sampled from the surfaces, not feature blockers.
    for _ in range(8000):
        x,y=rnd.randrange(5,tile.width-8),rnd.randrange(6,tile.height-5)
        k=tag[x,y]
        if k not in (1,2,3,4,5,6): continue
        length = rnd.choice((2,2,3,4,5)) if k!=4 else (2 if rnd.randrange(2) else 1)
        v=rnd.choice((-8,-6,4,7))
        col=tinted(pixels[x,y],(v,v,v-1))
        for off in range(length):
            if tag[x+off,y]==k:
                pixels[x+off,y]=col
        if (k==5 or (k in (1,3,6) and rnd.randrange(13)==0)):
            col = (132,132,101) if k!=3 else (165,150,115)
            if tag[x+1,y+1]==k:
                pixels[x+1,y+1]=col
                pixels[x,y+1]=tinted(col,(-19,-17,-11))
    # Shore sedges rooted 6–10 px inland, only tiny accents.
    for y in (102,119,166,201,224,244,358,373,396,429,469,499):
        w,e=bank_span(y)
        for x,sign in ((round(w)-8,-1),(round(e)+8,1)):
            i,j=x-l,y-t
            if tag[i,j]!=1: continue
            for sx,dy,n in ((0,0,6),(2,-1,6),(-2,0,4),(4,0,3)):
                for h in range(n):
                    xx=i+sign*(sx+h//3)
                    yy=j+dy-h
                    if tag[xx,yy]==1:
                        pixels[xx,yy]=(114,123,71) if h==n-1 else (78,102,65)
    # Lighting is baked, one static ground texture, no tree shadow lights.
    for index,(x,y) in enumerate(trees):
        alder=index%3!=1
        size=.7 if alder else 1.0
        for yy in range(y-9, min(y+26,b-1)):
            for xx in range(x-14, min(x+62,r-1)):
                i,j=xx-l,yy-t
                if tag[i,j] not in (1,3): continue
                dy=yy-y-.16*(xx-x)
                ellipse=((xx-x-15)/((33 if alder else 39)*size))**2+(dy/((11 if alder else 13)*size))**2
                w=.25*smooth01((1.0-ellipse)/.46)
                c=pixels[i,j]
                pixels[i,j]=blend(c,(33,45,37),w)
    # Soft skirt beneath the original two masonry supports.
    for y in range(411,444):
        for x in range(449,568):
            i,j=x-l,y-t
            ellipse=((x-510)/58)**2+((y-419-.08*(x-480))/13)**2
            w=.24*smooth01((1.0-ellipse)/.5)
            pixels[i,j]=blend(pixels[i,j],(42,45,36),w)
    # Composite smooth opacity onto exact inherited colors before palette
    # index packing; leave the old art unchanged at the transparent border.
    for j,y in enumerate(range(t,b)):
        for i,x in enumerate(range(l,r)):
            a=alpha[i,j]/255
            pixels[i,j]=blend(old[x,y],pixels[i,j],a)
    # Keep one sprite and conservative GPU texture cost. Indexed PNG
    # carries the material palette; runtime mipmaps are disabled.
    tile = tile.quantize(colors=128, dither=Image.Dither.NONE)
    palette_data=tile.getpalette()
    result=Image.new("P",tile.size)
    result.putpalette(palette_data+[0,0,0]*(256-len(palette_data)//3))
    result.putdata([p if a>0 else 255 for p,a in zip(tile.get_flattened_data(),envelope.get_flattened_data())])
    result.save(OUTPUT/"bridge_floor.png",optimize=True,transparency=255)
    water = Image.new("RGBA", tile.size)
    water.putalpha(by_water)
    water.save(OUTPUT/"flow_mask.png", optimize=True)

if __name__ == "__main__":
    cli = ArgumentParser()
    cli.add_argument("--source-atlas", type=Path)
    cli.add_argument("--ruins-source", type=Path)
    args = cli.parse_args()
    OUTPUT.mkdir(parents=True, exist_ok=True)
    terrain()
    if args.source_atlas is not None:
        props(args.source_atlas)
    if args.ruins_source is not None:
        architecture(args.ruins_source)
