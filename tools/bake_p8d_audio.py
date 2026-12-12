#!/usr/bin/env python3
"""Original P8D soundtrack, field-bed synthesis, and one-shots. No samples.

Build recipe (authoring only): Python 3 plus FFmpeg with libvorbis.
Vorbis stream serials are encoder-assigned; the authored PCM is deterministic.
"""
from array import array
from math import sin, tau, exp, pi
from pathlib import Path
import random
import subprocess
import sys

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "godot_game" / "assets" / "p8d_audio"


def osc(t, hz):
    return sin(tau * hz * t)


def event(t, start, duration, attack=0.023):
    u = t - start
    if not 0 <= u <= duration:
        return 0
    return min(1, u / attack) * min(1, (duration-u)/0.1) * exp(-2.4*u/duration)


def encode(name, samples):
    pcm = array("h", [round(max(-1, min(1, val)) * 32767) for val in samples])
    if sys.byteorder != "little":
        pcm.byteswap()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "3",
                    str(OUT / f"{name}.ogg")], input=pcm.tobytes(), check=True)


def bed(kind):
    rng = random.Random(f"carlos-p8d-bed:{kind}")
    length = 8
    low = mid = 0
    for i in range(RATE * length):
        t = i / RATE
        noise = rng.uniform(-1, 1)
        low = 0.990 * low + 0.010 * noise
        mid = 0.78 * mid + 0.22 * noise
        ripple = 0.73 + 0.17*osc(t, 2/length) + 0.08*osc(t, 5/length)
        if kind == "bridge":
            sample = ripple * (0.50*mid + 1.1*low + 0.020*osc(t, 44))
        elif kind == "cave":
            sample = (0.95*low + 0.012*osc(t, 54))*ripple
            for when, pitch in [(1.3,805), (4.7,610), (6.31,721)]:
                sample += 0.093*event(t,when,0.53)*(osc(t-when,pitch)+0.33*osc(t-when,0.707*pitch))
        else:
            sample = (1.42*low + 0.09*mid)*ripple
            phrases = {
                "village": [(1.45,1270),(1.59,1525),(5.26,1140),(5.50,1460)],
                "forest": [(1.02,1730),(1.31,1975),(5.19,1530),(5.34,1200)],
                "night": [(0.70,2460),(0.94,2410),(1.18,2460),(5.15,2360),(5.40,2480)],
                "hollow": [(3.82,890)],
            }[kind]
            for when, pitch in phrases:
                u = t-when
                sample += 0.047*event(t,when,0.22)*osc(u,pitch + 540*u)
        # Short seam taper for irregular textures; no sharp end when repeated.
        yield sample * min(1,t/0.065,(length-t)/0.065)


SCORES = {
    "village": (2, [62, 65, 69, 67, 65, 60, 62], [50, 53, 48, 50]),
    "forest": (2.4, [57, 64, 65, 60, 57, 55, 57], [45, 48, 43, 45]),
    "hollow": (2.0, [53, 60, 55, 51, 53], [41, 39, 41]),
    "cave": (2.6, [50, 55, 53, 48], [38, 36, 38]),
    "boss": (1.8, [50, 53, 50, 48, 51, 46, 50, 48, 50], [38, 41, 36, 38]),
}


def score(kind):
    pace, melody, harmony = SCORES[kind]
    length = 10
    notes = [(0.45 + i*pace*0.48, note, pace*1.18, 0.27) for i,note in enumerate(melody)]
    notes += [(0.15 + i*pace, note, pace*1.88, 0.23) for i,note in enumerate(harmony)]
    if kind == "boss":
        notes += [(a, 31, 0.89, 0.18) for a in [0.2,1.10,2.9,3.35,5.15,6.05,7.83,8.3]]
    hz_notes = [(a, 440.0*2**((n-69)/12), d, v) for a,n,d,v in notes]
    for i in range(RATE*length):
        t = i/RATE
        sample = 0
        for start, hz, duration, gain in hz_notes:
            u = t - start
            e = event(t,start,duration, 0.071 if kind != "boss" else 0.040)
            if e > 0:
                sample += gain*e*(0.73*osc(u,hz)+0.23*osc(u,2.004*hz)+0.14*osc(u,3.002*hz))
        yield sample * min(1,t/0.12,(length-t)/0.48)


def one_shot(kind):
    length = 0.28 if kind in ("wolf", "slime") else 0.14
    rng = random.Random(f"carlos-p8d-shot:{kind}")
    mid = 0.0
    for i in range(round(RATE*length)):
        t = i/RATE
        noise = rng.uniform(-1,1)
        mid = 0.72*mid + 0.28*noise
        if kind == "wolf":
            sample = 0.36*mid + 0.40*osc(t,91+107*t)*osc(t,13)
        elif kind == "slime":
            sample = 0.15*mid + 0.36*osc(t,325-425*t)*(0.63+0.37*osc(t,12.4))
        elif kind == "wood":
            sample = 0.28*mid + 0.32*osc(t,132) + 0.13*osc(t,458)
        elif kind == "stone":
            sample = 0.32*noise + 0.31*osc(t,630)*exp(-43*t) + 0.20*osc(t,271)
        elif kind == "path":
            sample = 0.36*mid + 0.18*noise + 0.24*osc(t,112)*exp(-67*t)
        else:
            sample = 0.35*mid + 0.13*noise*(0.5 + osc(t,40)) + 0.17*osc(t,83)*exp(-55*t)
        yield sample*event(t,0,length,0.008)


def main():
    OUT.mkdir(parents=True,exist_ok=True)
    for kind in ["village", "forest", "bridge", "hollow", "cave", "night"]:
        encode("bed_"+kind, bed(kind))
    for kind in SCORES:
        encode("score_"+kind, score(kind))
    for kind in ["grass", "path", "wood", "stone", "wolf", "slime"]:
        encode("cue_"+kind, one_shot(kind))


if __name__ == "__main__":
    main()
