"""Draw the harbour print behind the album page, assets/Textures/Herbarium/Estuary.jpg."""
from math import cos, sin, pi, sqrt
from pathlib import Path
import random

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/Textures/Herbarium'
OUT.mkdir(exist_ok=True, parents=True)
rand = random.Random(39018)
u = rand.uniform
gold = (234, 192, 117)
ink = (5, 25, 31)


def mix(a, b, t):
    return tuple(round(v+(w-v)*t) for v, w in zip(a, b))


def noise(size, scale):
    rng = np.random.default_rng(rand.randrange(1000000))
    samples = rng.normal(size=(size[1]//scale, size[0]//scale)).astype('f')
    return np.asarray(Image.fromarray(samples).resize(size, Image.Resampling.BICUBIC))


def grain(image):
    a = np.asarray(image).copy()
    n = 5*noise(image.size, 1)+3*noise(image.size, 3)+4*noise(image.size, 47)
    a[:, :, :3] = np.clip(a[:, :, :3]+n[:, :, None], 0, 255)
    return Image.fromarray(a)


def blade(d, base, tip, width, bend, color, vein, ridges=6):
    # Curved lance with a fold and fine parallel ribs.
    x, y = base
    dx, dy = tip[0]-x, tip[1]-y
    norm = max(1, sqrt(dx*dx+dy*dy))

    def point(k, r):
        t = k/24
        offset = (bend*4*t*(1-t)+width*r*sin(pi*t)**.72)/norm
        return (x+dx*t-dy*offset, y+dy*t+dx*offset)

    def rib(r):
        return [point(k, r) for k in range(25)]
    d.polygon(rib(-1)+rib(1)[::-1], color)
    d.polygon(rib(0)+rib(1)[::-1], mix(color, ink, .32))
    for j in range(-ridges, ridges+1):
        d.line(rib(j/ridges), vein if j in (-ridges, 0) else mix(color, vein, u(.08, .27)), 1)


def coast():
    w, h = size = 2560, 1440
    cx, cy, horizon = 1790, 623, 923
    y, x = np.ogrid[:h, :w]
    r = np.hypot(x-cx, y-cy)
    cloud = sum(noise(size, s)*a for s, a in [(5, .005), (19, .014), (66, .04), (208, .09)])
    sky = np.clip(1-r/1280+cloud, 0, 1)
    a = np.stack([np.interp(sky, [0, .44, .69, .87, 1], channel) for channel in
                  zip(ink, (15, 64, 69), (54, 124, 120), (193, 191, 146), (250, 207, 143))], axis=2)
    a[r<259] = np.array((255, 215, 147))+np.broadcast_to((cy-y)*.11, size[::-1])[r<259, None]
    canvas = Image.fromarray(a.clip(0, 255).astype('uint8'))
    d = ImageDraw.Draw(canvas)
    for radius in [272, 278, 415, 571, 577]:
        d.ellipse((cx-radius, cy-radius, cx+radius, cy+radius), outline=mix((30, 74, 74), gold, .63))
    for i in range(360):
        t = i*pi/180
        l = 555 if i%15==0 else 564 if i%5==0 else 568
        d.line((cx+l*cos(t), cy+l*sin(t), cx+572*cos(t), cy+572*sin(t)), gold)
    for i in range(670):
        px, py = u(810, w), u(12, 850)
        if (px-cx)**2+(py-cy)**2>270**2:
            b = u(.3, 1.9)
            d.ellipse((px-b, py-b, px+b, py+b), mix((30, 74, 74), gold, u(.15, .95)))
    for i in range(43):
        px, py = u(950, w), u(353, 810)
        d.line((px, py, px+u(51, 336), py), (235, 210, 153))
    for level, color in enumerate([(113, 158, 139), (61, 119, 116), (26, 78, 81), (12, 52, 60)]):
        heights = np.zeros(w)
        for n in (5, 16, 32, 100, 276, 1700):
            heights += np.interp(np.arange(w), np.linspace(0, w, n), [u(-1, 1) for _ in range(n)])*427/n**.67
        for i, dy in enumerate(heights):
            drop = max(0, abs(i-cx)-130)*.52
            top = int(729+66*level+dy-drop)
            d.line((i, top, i, horizon), color)
            if rand.random()<.15:
                d.line((i, top, i, top-u(1, 20)), color, 3)
            if i%6==0:
                d.line((i, top+3, i, top+u(6, 70)), mix(color, gold, .14))
    # The greenhouse is open to the sky. Interrupted arcs, corroded segments and vines.
    for radius in (398, 384, 328, 303, 259):
        for i in range(72):
            t = pi+i*pi/72
            if 22<i<33 and radius>335 or 45<i<50 and radius<320 or u(0, 1)<.08:
                continue
            y0 = horizon+30
            box = (cx-radius, y0-radius, cx+radius, y0+radius)
            d.arc(box, 180+i*2.5, 183+i*2.5, ink, 12 if radius>330 else 7)
            d.arc(box, 180+i*2.5, 182.3+i*2.5, gold, 2)
            px, py = cx+radius*cos(t), y0+radius*sin(t)
            if i%4==0:
                d.line((px, py, px-26*cos(t), py-26*sin(t)), ink, 8)
            for _ in range(rand.randrange(6)):
                length = 77*u(0, 1)**3
                q = px+u(-5, 5)
                d.line((q, py+3, q, py+length), (17, 58, 62), 2)
                for k in range(int(length/4)):
                    b = q+u(-3, 3)
                    d.ellipse((b, py+k*4+3, b+4, py+k*4+7), (23, 67, 65))
    for i in range(39):
        px = cx+u(-306, 306)
        top = horizon-u(36, 124)-132*np.exp(-((px-cx)/58)**2)
        d.rectangle((px, top, px+u(8, 48), horizon), ink)
        d.line((px+3, top-u(3, 83), px+3, top+5), ink, 2)
        for j in range(8):
            d.line((px+6, top+6*j, px+9, top+6*j), gold)
    for i in range(1330, 2310, 3):
        top = horizon-16-43*sin(.021*i)**2-46*abs(i-cx)/510
        d.rectangle((i, top-u(0, 14), i+6, horizon), ink)
    for i in range(13):
        px, py = u(1320, 1800), u(213, 472)
        z = u(.29, .94)
        d.polygon([(px+a*z, py+b*z) for a, b in [(-26, -8), (-5, -5), (0, 1), (11, -9), (24, -11), (1, 7)]], ink)
    water = np.asarray(canvas).copy()
    for j in range(horizon, h):
        k = j-horizon
        offset = int((5+k*.12)*sin(k*1.54)+u(-6, 6))
        water[j] = np.roll(water[horizon-1-k], offset, 0)*.53+np.array((6, 40, 47))*.47
    canvas = Image.fromarray(water)
    d = ImageDraw.Draw(canvas)
    for _ in range(3900):
        px, py = u(600, w), u(horizon, h)
        light = abs(px-cx)<u(18, 210)
        d.line((px, py, px+u(3, 97), py), mix(ink, gold if light else (61, 128, 125), u(.03, .94)), rand.choice([1, 1, 2, 3]))
    shade = np.maximum(np.clip((1400-x)/600, 0, 1), np.clip((y-1040)/330, 0, 1))[:, :, None]
    canvas = Image.fromarray((np.array(canvas)*(1-shade)+np.array(ink)*shade).astype('uint8'))
    d = ImageDraw.Draw(canvas)
    for side in (-1, 1):
        edge = 0 if side==1 else w
        for j in range(70):
            px = u(-300, 1450 if side==1 else 844)
            length = u(128, 689)*(1-max(0, px)/1850)
            tx = px+u(-.34, .96)*length
            blade(d, (edge+side*px, h+45), (edge+side*tx, h-length), length*u(.035, .123),
                  u(-.23, .23)*length, mix(ink, (29, 101, 98), u(0, .8)), mix(ink, gold, u(.08, .53)))
        for j in range(13):
            px = u(-94, 1046 if side==1 else 590)
            length = (h*.78 if side==-1 else h*.44)*u(.6, 1.13)*(1-px/1750)
            bend = length*u(.07, .44)
            tint = mix((74, 100, 82), gold, u(.22, 1))
            def stalk(t):
                return edge+side*(px+bend*t*t), h+47-length*t
            d.line([stalk(i/100) for i in range(101)], tint, 2)
            for i in range(105):
                t = .62+i*.0036
                a, b = stalk(t)
                s = length*u(.036, .162)*(1.38-t)
                dx = (bend*2/length+u(-.88, .88))*side*s
                d.line((a, b, a+dx*.46, b-.62*s, a+dx, b-s), tint)
                d.line((a, b, a+dx*.35, b-.49*s), tint, 2)
    grain(canvas).save(OUT/'Estuary.jpg', quality=94, subsampling=0)


if __name__ == '__main__':
    coast()
