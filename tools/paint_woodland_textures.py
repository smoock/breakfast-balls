"""Paint the original leaf sprays and seamless trunk surfaces used by the Blender trees.

Run with Python 3, Pillow and NumPy. The resulting game textures are checked in.
"""

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw


OUTPUT = Path(__file__).resolve().parents[1] / "game/assets/models/woodland"
SIZE = 512


def shifted(rgb, amount):
    return tuple(max(0, min(255, round(c + amount))) for c in rgb)


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


class Spray:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.image = Image.new("RGBA", (SIZE * 2, SIZE * 2), (55, 79, 49, 0))
        self.draw = ImageDraw.Draw(self.image)

    def points(self, points):
        return [(round((.14 + .72*x) * SIZE * 2), round((.14 + .72*y) * SIZE * 2)) for x, y in points]

    def line(self, points, color, width):
        self.draw.line(self.points(points), fill=color, width=max(1, round(width * .72 * SIZE * 2)))

    def oak_leaf(self, base, angle, length, tint):
        # Two planes of a lobed oak blade turn around a pale midrib.
        dx, dy = math.cos(angle) * length, math.sin(angle) * length
        tip = (base[0] + dx, base[1] + dy)
        width = self.rng.uniform(.19, .31)
        widths = [.05, .44, .31, .75, .53, 1, .68, .84, .44, .43, 0]
        for side in (-1, 1):
            edge = []
            for index, w in enumerate(widths):
                t = index / (len(widths) - 1)
                edge.append((base[0] + dx*t - dy*w*width*side, base[1] + dy*t + dx*w*width*side))
            self.draw.polygon(self.points([base] + edge + [tip]), fill=shifted(tint, side*5))
        self.line([base, lerp(base, tip, .86)], shifted(tint, 16), .0018)

    def save(self, name):
        bounds = self.image.getchannel("A").getbbox()
        padded = (bounds[0]-3, bounds[1]-3, bounds[2]+3, bounds[3]+3)
        self.image.crop(padded).resize((SIZE, SIZE), Image.Resampling.LANCZOS).save(OUTPUT / name, optimize=True)


def oak_spray():
    spray = Spray(51)
    rng = spray.rng
    stem = [(0.50, .99), (.48, .72), (.51, .46), (.49, .22), (.51, .07)]
    spray.line(stem, (94, 86, 55), .011)
    for count in range(3):
        # The first pass is the cool shaded interior. Newer growth catches more light.
        for row in range(6):
            t = .055 + .143*row + rng.uniform(-.024, .024)
            for side in (-1, 1):
                reach = (.35 + .065*math.sin(t*math.pi) - .25*t*t) * rng.uniform(.82, 1.05)
                start = (.50 + rng.uniform(-.025, .025), .95 - t*.83)
                end = (.50 + side*reach, start[1] - rng.uniform(.18, .30)*(1-.3*t))
                spray.line([start, lerp(start, end, .5), end], (95, 92, 57), .0055)
                for twig in range(4):
                    fork = lerp(start, end, .22 + twig*.23)
                    opp = -1 if twig % 2 else 1
                    fork_end = (fork[0] + side*rng.uniform(.022, .074), fork[1] + opp*rng.uniform(.08, .15))
                    spray.line([fork, fork_end], (98, 100, 63), .0036)
                    for leaf in range(5):
                        p = lerp(fork, fork_end, .18 + leaf*.18)
                        bearing = math.atan2(fork_end[1]-fork[1], fork_end[0]-fork[0])
                        bearing += (1 if leaf % 2 else -1) * rng.uniform(.27, 1.23)
                        light = rng.uniform(-17, 18) + (count-1)*9
                        tint = shifted((78 + 9*t, 110 + 10*t, 59 + 2*t), light)
                        spray.oak_leaf(p, bearing, rng.uniform(.063, .115), tint)
        for i in range(25):
            p = lerp(stem[0], stem[-1], i/24)
            a = -math.pi/2 + (1 if i % 2 else -1)*rng.uniform(.15, 1.19)
            spray.oak_leaf(p, a, rng.uniform(.055, .12), shifted((77, 108, 59), rng.uniform(-10, 17)))
    spray.save("OakSpray.png")


def pine_spray():
    spray = Spray(251)
    rng = spray.rng
    root, tip = (.52, .985), (.47, .035)
    spray.line([root, (.48, .56), tip], (108, 91, 61), .012)

    def needles(a, b, length, exposure):
        spray.line([a, b], shifted((68, 90, 63), exposure), .003)
        angle = math.atan2(b[1]-a[1], b[0]-a[0])
        for idx in range(13):
            t = idx/12
            p = lerp(a, b, t)
            for side in (-1, 1):
                bearing = angle + side*rng.uniform(.47, 1.20)
                span = length * rng.uniform(.68, 1.17) * (1.0 - .65*t)
                end = (p[0]+span*math.cos(bearing), p[1]+span*math.sin(bearing))
                color = shifted((72 + 13*t, 104 + 15*t, 82 + 8*t), exposure + rng.uniform(-11, 13))
                spray.line([p, end], color, .0036 if idx < 8 else .0027)

    for level in range(13):
        t = level/13
        for side in (-1, 1):
            p = lerp(root, tip, t*.94)
            reach = (.42*(1-t)**.60 + .025) * rng.uniform(.91, 1.03)
            end = (p[0]+side*reach, p[1] - rng.uniform(.13, .22)*(1-.45*t))
            spray.line([p, end], (76, 87, 60), .006)
            for blade in range(10):
                along = .07 + blade*.095
                shoot = lerp(p, end, along)
                for direction in (-1, 1):
                    length = rng.uniform(.055, .13) * (1-.39*along) * (1-.40*t)
                    bearing = math.atan2(end[1]-p[1], end[0]-p[0]) + direction*rng.uniform(.48, 1.18)
                    shoot_tip = (shoot[0]+math.cos(bearing)*length, shoot[1]+math.sin(bearing)*length)
                    needles(shoot, shoot_tip, rng.uniform(.012, .032), -12+16*along+7*t)
    needles((.475, .105), tip, .032, 10)
    spray.save("PineBough.png")


def bark(name, birch=False):
    # Periodic fields keep horizontal bark coordinates seamless around each limb.
    rng = np.random.default_rng(231 if birch else 183)
    w, h = 256, 512
    u, v = np.meshgrid(np.arange(w)/w, np.arange(h)/h)
    tau = math.tau
    warp = .018*np.sin(tau*(2*u+v)) + .016*np.sin(tau*(u-2*v)) + .007*np.cos(tau*(3*u+3*v))
    axis = u + warp
    ridges = np.abs(np.sin(tau*(axis*7 + .11*np.sin(tau*(3*u-v)))))
    fissures = np.minimum(1, ridges*3)
    flakes = np.sin(tau*(21*axis + .22*np.sin(tau*(u+2*v)))) * (.5+.5*np.cos(tau*(16*v+3*u)))
    grain = rng.normal(0, 3.5, (h, w)) + 2.3*np.sin(tau*(77*axis+v))
    if birch:
        streak = np.sin(tau*(34*v+.43*np.sin(tau*(3*u+v)))) + .77*np.cos(tau*(9*u-v))
        value = 7*flakes + 5*fissures - 49*np.clip((streak-1.02)*1.65, 0, 1) + grain
        base = [183, 178, 151]
    else:
        value = 24*fissures + 6*np.sin(tau*(axis*7.0+.1)) + 13*flakes + grain
        base = [81, 70, 58]
    rgb = np.clip(np.array(base) + value[:, :, None], 0, 255).astype("uint8")
    Image.fromarray(rgb).save(OUTPUT / name, optimize=True)


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    pine_spray()
    oak_spray()
    bark("FurrowedBark.png")
    bark("SilverBark.png", birch=True)
