#!/usr/bin/env python3
"""Rebuild editable hole plans and the clubhouse routing maps from local extracts.

Optional authoring tool, never invoked on export. See references/course-maps.md.
All distances are metres except the scorecard. +X is right, -Z is down the hole.
Map data © OpenStreetMap contributors, ODbL 1.0.
"""

import argparse
import json
import math
import xml.etree.ElementTree as ET
import zlib
from collections import defaultdict
from functools import cached_property
from pathlib import Path

import numpy as np
import rasterio
from PIL import Image, ImageDraw, ImageFont
from pyproj import Transformer
from rasterio.features import rasterize
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates
from shapely import affinity, ops
from shapely.geometry import LineString, Point, Polygon, box

GAME = Path(__file__).resolve().parents[1] / "game"
DEST = GAME / "courses"
CARDS = json.loads((GAME / "courses.json").read_text())
YARD = 0.9144
# Select actual hole ways, excluding adjacent resort courses in the same extracts.
ROUTES = {
    "magnolia": (854913181, 856563268),
    "st_andrews": (236999244, 294611927),
    "pebble_beach": (671717503, 697848719),
    "torrey_south": (695765684, 695766722),
    "sawgrass": (902255193, 905172968),
    "pinehurst_2": (785968521, 785985302),
}


# Local metres from the yardage target, registered by fitting each rotated
# green outline to the April 12, 2026 Masters final-round hole locations.
# The four par fives use second-shot bearings. See references/courses.md.
AUGUSTA_SUNDAY = [
    (5.57, 1.44), (8.35, -14.39), (-10.93, -1.46), (-8.20, -6.07),
    (-3.82, -16.10), (13.01, -2.21), (7.09, 4.07), (-8.82, -7.60),
    (3.04, 5.14), (-5.37, -7.34), (-7.37, -4.78), (10.67, -6.83),
    (7.29, -1.53), (-2.16, -11.61), (8.66, -5.93), (-9.55, -4.66),
    (9.71, -4.02), (-6.24, 8.02),
]


def tags(element):
    return {t.get("k"): t.get("v") for t in element.findall("tag")}


def pieces(geometry):
    if geometry.is_empty:
        return
    if hasattr(geometry, "geoms"):
        for part in geometry.geoms:
            yield from pieces(part)
    else:
        yield geometry


def surfaces(geometry):
    return [g for g in pieces(geometry) if isinstance(g, Polygon) and g.area > 0.6]


def layer(t):
    kind = t.get("golf")
    if kind in ("bunker", "green", "fairway", "tee"):
        return kind
    if kind == "green;fairway":
        return "fairway"
    if t.get("natural") == "water" or kind in ("lateral_water_hazard", "water_hazard"):
        return "water"
    return None


class Course:
    def __init__(self, extracts, card):
        self.card = card
        self.name = card["id"]
        root = ET.parse(extracts / (self.name + ".osm"))
        nodes = {n.get("id"): (float(n.get("lon")), float(n.get("lat"))) for n in root.findall("node")}
        lng = np.median([p[0] for p in nodes.values()])
        self.crs = 32601 + int((lng + 180) // 6)
        proj = Transformer.from_crs(4326, self.crs, always_xy=True)
        xy = np.array(proj.transform(*zip(*nodes.values()))).T
        self.nodes = dict(zip(nodes, map(tuple, xy)))
        self.canopy = None
        if self.name != "st_andrews":
            trees = np.loadtxt(extracts / (self.name + "_trees.csv"), delimiter=",", skiprows=1)
            self.canopy = np.column_stack([*proj.transform(trees[:, 0], trees[:, 1]), trees[:, 2]])
        self.raw = defaultdict(list)
        if self.name == "magnolia":
            for node in root.findall("node"):
                t = tags(node)
                if t.get("natural") == "tree" and t.get("name") == "The Tree":
                    self.clubhouse_oak = Point(self.nodes[node.get("id")])
                if t.get("board_type") == "sport" and "direction" in t:
                    bearings = [math.radians(float(angle)) for angle in t["direction"].split(";")]
                    self.raw["boards"].append((Point(self.nodes[node.get("id")]), bearings))
        self.routes = [None] * 18
        lines, coasts = {}, []
        for e in root.findall("way"):
            t = tags(e)
            pts = [self.nodes[n.get("ref")] for n in e.findall("nd")]
            if len(pts) < 2:
                continue
            line = LineString(pts)
            lines[e.get("id")] = line
            key = int(e.get("id"))
            lo, hi = ROUTES[self.name]
            if t.get("golf") == "hole" and (lo <= key <= hi or key == 902987175):
                number = int(t["ref"].split()[0])
                assert self.routes[number - 1] is None
                self.routes[number - 1] = line
            if t.get("natural") == "coastline" and not line.is_closed:
                coasts.append(line)
            if (
                self.name == "st_andrews"
                and t.get("highway")
                and t.get("name")
                in ("Grannie Clark's Wynd", "Old Station Road", "The Links", "Golf Place")
            ):
                self.raw["road"].append(line)
            if self.name == "magnolia" and t.get("golf") == "clubhouse" and line.is_ring:
                self.clubhouse = Polygon(pts)
            if self.name == "magnolia" and t.get("man_made") == "bridge" and line.is_ring:
                self.raw["stone"].append((key, Polygon(pts)))
            if t.get("bridge") and t.get("highway"):
                self.raw["bridges"].append((t.get("name"), line))
            kind = layer(t)
            if kind and line.is_closed:
                self.raw[kind].extend(surfaces(Polygon(pts).buffer(0)))
        assert all(self.routes), self.name
        for rel in root.findall("relation"):
            kind = layer(tags(rel))
            if not kind:
                continue
            rings = defaultdict(list)
            for m in rel.findall("member"):
                line = lines.get(m.get("ref"))
                if line is not None:
                    rings[m.get("role")].append(line)
            # A lake can have multiple islands, notably the 17th at Sawgrass.
            outside = ops.unary_union(list(ops.polygonize(rings["outer"] + rings[""])))
            inside = ops.unary_union(list(ops.polygonize(rings["inner"])))
            self.raw[kind].extend(surfaces(outside.difference(inside)))
        self.ocean = Polygon()
        if coasts:
            coast = max(pieces(ops.linemerge(coasts)), key=lambda l: l.length)
            a, b = coast.coords[0], coast.coords[-1]
            if self.name == "pebble_beach":
                self.ocean = Polygon([*coast.coords, (b[0], b[1] - 5000), (a[0], b[1] - 5000)]).buffer(0)
            if self.name == "torrey_south":
                self.ocean = Polygon([*coast.coords, (b[0] - 5000, b[1]), (b[0] - 5000, a[1])]).buffer(0)
            if self.name == "st_andrews":
                self.ocean = Polygon([*coast.coords, (b[0], b[1] + 5000), (a[0], b[1] + 5000)]).buffer(0)
        self.greens = [min(self.raw["green"], key=Point(l.coords[-1]).distance) for l in self.routes]
        # Exclude the large rectangular practice range at Pinehurst.
        if self.name == "pinehurst_2":
            self.raw["fairway"] = [f for f in self.raw["fairway"] if f.area < 42000]
        self.fairways = ops.unary_union(self.raw["fairway"])
        self.sand = ops.unary_union(self.raw["bunker"])
        self.water = ops.unary_union([self.ocean, *self.raw["water"]])
        if self.name == "magnolia":
            for key, crossing in self.raw["stone"]:
                # The pond polygon stops at the inside edge of Sarazen Bridge.
                # Continue the water beneath the arch, keeping both ends dry.
                if key == 931220941:
                    self.water = self.water.union(crossing.buffer(1.5))

    @cached_property
    def envelope(self):
        return ops.unary_union(self.routes).convex_hull


def overview(course, output):
    """A north-referenced plan of all 18 holes, rotated to fit a 4:3 page."""
    size, scale = (1920, 1440), 3
    image = Image.new("RGB", size, "#efe8cf")
    draw = ImageDraw.Draw(image)
    pts = np.vstack([np.array(l.coords) for l in course.routes])
    pivot = pts.mean(axis=0)

    # Leave room both for the flag labels and an unobstructed compass.
    def rotated(angle):
        c, s = math.cos(angle), math.sin(angle)
        matrix = np.array([[c, s], [s, -c]])
        points = (pts - pivot) @ matrix.T
        span = np.ptp(points, axis=0)
        return (
            min((size - np.array([254, 235])) / span),
            matrix,
            (points.max(axis=0) + points.min(axis=0)) / 2,
        )

    zoom, mat, center = max((rotated(a) for a in np.arange(-1.56, 1.57, 0.01)), key=lambda r: r[0])

    def screen(xy):
        return tuple((np.asarray(xy) - pivot) @ mat.T * zoom - center * zoom + np.array(size) * 0.5)

    def ring(coords, color, edge, width):
        path = [screen(p) for p in coords]
        draw.polygon(path, fill=color)
        if edge:
            draw.line(path, fill=edge, width=width, joint="curve")

    def paint(shape, color, edge=None, width=2, inside="#d6dcb2"):
        for poly in surfaces(shape):
            ring(poly.exterior.coords, color, edge, width)
            for interior in poly.interiors:
                ring(interior.coords, inside, edge, width)

    routes = ops.unary_union(course.routes)
    course_area = routes.buffer(72, quad_segs=6)
    margin = course.envelope.buffer(4000)
    field = course_area.buffer(13).buffer(-20)
    paint(field.buffer(35), "#e1e0bd")
    paint(field, "#c1cd9f", "#b6c394")
    water = course.water.intersection(margin)
    if course.name == "magnolia":
        # Omit isolated ponds on neighbouring properties. The creek still
        # continues off the page to show how the two nines fit together.
        water = ops.unary_union([g for g in surfaces(water) if g.intersects(course_area)])
    for offset in [33, 19, 8]:
        paint(water.buffer(offset).intersection(margin), "#c6dad0" if offset == 33 else "#afd1cb")
    paint(water, "#71aeb2", "#447f82", 3)
    near = 12 if course.name == "pinehurst_2" else 18
    fair = ops.unary_union([f for f in course.raw["fairway"] if f.distance(routes) < near])
    paint(fair.buffer(4), "#abc68c")
    paint(fair, "#699f72", "#448362", 2)
    if course.name == "magnolia":
        # Mowing polygons cross the ponds at 11 and 15. Water also has
        # priority in the playable surface mask and the in-round book.
        paint(water, "#71aeb2", "#447f82", 3)
        paint(course.clubhouse, "#fff4d5", "#856b4e", 2)
        for _, span in course.raw["stone"]:
            if span.intersects(course_area):
                paint(span.buffer(1.3), "#f8e0b6", "#956b46", 1)
    paint(course.sand.intersection(course_area), "#ffe5aa", "#946a3f", 2)
    for tee in course.raw["tee"]:
        if tee.distance(course_area) == 0 and tee.area < 1200:
            paint(tee, "#649567")
    for line, green in zip(course.routes, course.greens):
        path = [screen(p) for p in line.coords]
        draw.line(path, fill="#f4f1b8", width=3)
        paint(green, "#a3cf7e", "#2c714e", 3)
    # Anchor each numbered disk to its green, displacing labels rather than
    # moving features where greens are shared or two holes finish together.
    font = ImageFont.truetype(str(GAME / "assets/fonts/NotoSans-Bold-Latin.ttf"), 44)
    ends = [np.array(screen(l.coords[-1])) for l in course.routes]
    tracks = [LineString([screen(p) for p in l.coords]) for l in course.routes]
    centers = []
    ink = "#064236"

    def disk(p, r, bg, fg, width):
        draw.ellipse((p[0] - r, p[1] - r, p[0] + r, p[1] + r), fill=bg, outline=fg, width=width)

    for i, end in enumerate(ends):
        candidates = []
        for dist in (73, 100, 134, 164):
            for a in np.arange(0, 2 * math.pi, math.pi / 12):
                mark = end + dist * np.array([math.cos(a), math.sin(a)])
                if min(*mark, *(size - mark)) < 52:
                    continue
                if min([np.linalg.norm(mark - other) for other in centers] + [100]) < 95:
                    continue
                point = Point(mark)
                clearance = min(72, min(track.distance(point) for track in tracks))
                candidates.append((clearance - dist * 0.46, mark))
        at = max(candidates, key=lambda p: p[0])[1]
        centers.append(at)
        draw.line((tuple(end), tuple(at)), fill=ink, width=5)
        disk(end, 8, "#ffd145", ink, 3)
    for i, at in enumerate(centers):
        home = i in (0, 17)
        disk(at, 41, "#ffd145" if home else ink, ink if home else "#fff3d0", 4)
        draw.text(
            tuple(at - np.array([0, 2])),
            str(i + 1),
            fill=ink if home else "#fff7da",
            font=font,
            anchor="mm",
        )
    # The compass rotates with the plan.
    n = mat @ [0, 1]
    east = mat @ [1, 0]
    p = max(
        [np.array([x, y]) for x in (105, size[0] - 105) for y in (106, size[1] - 106)],
        key=lambda q: min(np.linalg.norm(q - v) for v in centers),
    )
    draw.polygon(
        [
            tuple(p + n * 47),
            tuple(p - n * 34 - east * 19),
            tuple(p - n * 18),
            tuple(p - n * 34 + east * 19),
        ],
        fill=ink,
    )
    draw.text(tuple(p + n * 71), "N", font=font, fill=ink, anchor="mm")
    image.resize((size[0] // scale, size[1] // scale), Image.Resampling.LANCZOS).save(output)


def profile(x, t):
    at = np.asarray(t).clip(0, 1) * 8
    i = np.minimum(at.astype(int), 7)
    s = at - i
    a, b, c, d = x[np.maximum(0, i - 1)], x[i], x[i + 1], x[np.minimum(8, i + 2)]
    return b + 0.5 * s * ((c - a) + s * ((2 * a - 5 * b + 4 * c - d) + s * (3 * (b - c) + d - a)))


def profile_length(x, yards):
    t = np.linspace(0, 1, 513)
    dx = np.diff(profile(x, t))
    length = yards * YARD
    for _ in range(8):
        length += yards * YARD - np.hypot(dx, length / 512).sum()
    return length


def xy_array(poly, tolerance):
    coords = np.array(poly.simplify(tolerance).exterior.coords[:-1])
    return np.rint(coords * 10).astype(int).ravel().tolist()


def rings(shape, tolerance):
    # Store inner rings separately so the map and ball both respect islands.
    outer, inner = [], []
    for poly in surfaces(shape):
        outer.append(xy_array(poly, tolerance))
        inner.extend(xy_array(Polygon(h), tolerance) for h in poly.interiors if Polygon(h).area > 0.8)
    return outer, inner


class Hole:
    def __init__(self, course, index):
        self.course = course
        self.i = index
        self.meta = course.card["holes"][index]
        self.name = course.name
        way = np.array(course.routes[index].coords)
        self.origin = way[-1]
        axis = way[0] - self.origin
        self.span = np.linalg.norm(axis)
        self.z = axis / self.span
        self.x = np.array([-self.z[1], self.z[0]])
        self.rotation = np.array([self.x, self.z])
        route = (way - self.origin) @ self.rotation.T
        region = LineString(way).buffer(370)
        self.fair = self.local(course.fairways & region)
        self.green = self.local(course.greens[index])
        self.sand = self.local(course.sand & region)
        self.water = self.local(course.water & region)
        # Sample the mapped line of play. On long straight waypoint segments,
        # follow the nearest mown corridor rather than a straight shortcut.
        self.route = np.zeros(9)
        self.width = np.full(9, 14.0)
        self.length = self.span
        for _ in range(3):
            dist = np.linspace(self.length, 0, 9)
            self.route = np.interp(dist, route[::-1, 1], route[::-1, 0])
            # Preserve the golfer's line through crossings and double fairways.
            # Do not swing across to the return half of the routing.
            for j, z in enumerate(dist):
                x = self.route[j]
                cut = self.fair.intersection(LineString([(x - 55, z), (x + 55, z)]))
                choices = [s for s in pieces(cut) if s.length > 6 and s.distance(Point(x, z)) < 29]
                if choices and self.meta[1] != 3 and 0 < j < 8:
                    best = min(
                        choices, key=lambda seg: seg.distance(Point(x, z)) - min(seg.length, 33) * 0.28
                    )
                    self.width[j] = min(best.length * 0.5, 33)
                    if 2 < j < 8 and best.length < 67:
                        self.route[j] = x + np.clip((best.centroid.x - x) * 0.88, -18, 18)
            self.route[1:-1] = np.convolve(self.route, [0.21, 0.58, 0.21], mode="valid")
            self.route[0] = self.route[8] = 0
            if self.meta[1] == 3:
                self.route[:] = 0
            self.route = self.route.round(1)
            self.length = profile_length(self.route, self.meta[2])
        if self.name == "magnolia":
            # These doglegs have very broad shared mowing lines. Follow the
            # landing zones on the illustrated Masters plans, not a shortcut
            # through the pines or the tributary on the inside of Azalea.
            bends = {
                2: [0, 21, 42, 66, 80, 77, 70, 43, 0],
                13: [0, 26, 55, 91, 124, 122, 99, 56, 0],
            }
            if index + 1 in bends:
                self.route = np.array(bends[index + 1], dtype=float)
                self.length = profile_length(self.route, self.meta[2])
        self.bounds = box(-176, -97, 176, self.length + 67)
        self.sand = self.sand.intersection(self.bounds).difference(self.green)
        self.water = self.water.intersection(self.bounds).difference(self.green)
        self.fair = self.fair.intersection(self.bounds)
        points = np.linspace(0, 1, 2049)
        path = profile(self.route, points)
        walked = np.cumsum(np.hypot(np.diff(path), self.length / 2048))
        self.advance = np.interp(
            (self.meta[2] - self.meta[3]) * YARD, np.r_[0, walked], self.length * points
        )
        self.member = self.route
        if self.name == "magnolia":
            # Augusta's Member decks can be well to one side of the longer
            # line. Keep the surveyed lateral position, then solve for the
            # published distance along a route merging into the same fairway.
            estimate = Point(profile(self.route, self.advance / self.length), self.length - self.advance)
            deck = min((self.local(t) for t in course.raw["tee"]), key=estimate.distance)
            if deck.distance(estimate) > 0.5 and deck.distance(estimate) < 30:
                for _ in range(5):
                    t = self.advance / self.length
                    taper = np.clip(1 - (np.arange(9) / 8 - t) / 0.32, 0, 1)
                    dx = (deck.centroid.x - profile(self.route, t)) / profile(taper, t)
                    self.member = (self.route + taper * dx).round(2)
                    steps = np.hypot(np.diff(profile(self.member, points)), self.length / 2048)
                    self.advance = self.length * np.interp(
                        steps.sum() - self.meta[3] * YARD, np.r_[0, steps.cumsum()], points
                    )
        self.tees = [
            Point(0, self.length),
            Point(profile(self.member, self.advance / self.length), self.length - self.advance),
        ]
        # The scorecard tee can be on a different deck from the way's start.
        # Provide a small level pad clear of the neighbouring bunker or pond.
        pads = ops.unary_union([affinity.scale(t.buffer(1), 9.0, 6.0) for t in self.tees])
        self.water = self.water.difference(pads)
        self.sand = self.sand.difference(pads)
        self.pin = Point(0, 0)
        # Keep the standard hole near the mapped flag, with room for a putt.
        if self.green.boundary.distance(self.pin) < 4:
            self.pin = ops.nearest_points(self.green.buffer(-4.2), self.pin)[0]
        self.oak = None
        self.clubhouse = None
        self.boards = []
        self.bridges = []
        if self.name == "magnolia":
            self.pin = Point(AUGUSTA_SUNDAY[index])
            assert self.green.buffer(-1.65).contains(self.pin), self.meta[0]
            if index + 1 in (1, 9, 10, 18):
                self.oak = self.local(course.clubhouse_oak)
                # UTM 17N center and outward normal of the historic 24 x 22 m
                # block on way 871993726. The full polygon includes service wings.
                house = self.local(Point(405284.95, 3707505.60))
                face = self.rotation @ np.array([-0.534016, -0.845474])
                self.clubhouse = [round(house.x, 2), round(house.y, 2), round(math.atan2(*face), 5)]
            # Convert each sign's compass bearing to the local +Z facing of
            # the Blender asset. One tower serves both sides at the 15th.
            for site, bearings in course.raw["boards"]:
                p = self.local(site)
                if course.routes[index].distance(site) > 95 or not self.bounds.contains(p):
                    continue
                face = self.rotation @ np.array([math.sin(bearings[0]), math.cos(bearings[0])])
                yaw = math.atan2(*face)
                self.boards.append([round(p.x, 2), round(p.y, 2), round(yaw, 4), len(bearings)])
            # Hogan and Nelson cross Rae's Creek, the smaller unnamed bridge
            # crosses its tributary, and Sarazen spans the left edge of No. 15.
            spans = {12: [927385548, 929398331], 13: [929398331, 927272789], 15: [931220941]}
            for key in spans.get(index + 1, []):
                footprint = self.local(dict(course.raw["stone"])[key])
                corners = np.array(footprint.minimum_rotated_rectangle.exterior.coords[:4])
                center = corners.mean(axis=0)
                half = max(corners[0] - corners[1], corners[1] - corners[2], key=np.linalg.norm) / 2
                half *= 1 + (2.6 if key == 931220941 else 1.0) / np.linalg.norm(half)
                assert self.water.contains(Point(center))
                assert not any(self.water.contains(Point(center + s * half)) for s in (-1, 1))
                self.bridges.append([*center, *half])
        # The original tee and approach occupy opposite sides of the burn.
        # Use the mapped footbridge with a little extra stonework on each bank.
        for name, line in course.raw["bridges"]:
            if name == "Swilken Bridge" and index in (0, 17):
                a, b = self.local(line).coords[0], self.local(line).coords[-1]
                self.bridges.append([*np.mean([a, b], axis=0), *((np.array(b) - a) * 0.56)])

    def local(self, geometry):
        return affinity.affine_transform(geometry, [*self.x, *self.z, *(-self.rotation @ self.origin)])

    def trees(self):
        # Keep taller crowns when two detected local maxima belong to the same
        # stand. Preserve isolated strategic trees even on mown turf or sand.
        landmarks = {
            ("pebble_beach", 18): [(72.9, 228.2), (74.8, 213.4), (30.4, 8.7)],
            ("sawgrass", 17): [(35.2, 42.1)],
            ("sawgrass", 16): [(-22.4, 50.7), (-7.6, 47.9)],
        }.get((self.name, self.i + 1), [])
        trees = self.course.canopy
        if trees is None:
            return []
        coords = (trees[:, :2] - self.origin) @ self.rotation.T
        mask = (np.abs(coords[:, 0]) < 154) & (coords[:, 1] > -75) & (coords[:, 1] < self.length + 48)
        candidates = np.column_stack([coords[mask], trees[mask, 2]])
        # The tall pines on Augusta's 11th, 13th and especially the chute
        # on 18 come much closer to the drive than a general 18 m buffer.
        tight = self.name == "magnolia" and self.i + 1 in (2, 7, 10, 11, 13, 18)
        clearance = 10 if tight else 18
        tee_clearance = 12 if tight else 14
        # A few scoring towers also register as canopy peaks.
        structures = [
            LineString([(x - i * math.cos(yaw), z + i * math.sin(yaw)) for i in (-6.4, 6.4)])
            for x, z, yaw, _ in self.boards
        ]
        if self.oak is not None:
            structures.append(self.oak.buffer(7))
        if self.clubhouse:
            # Keep the porch clear of duplicate canopy returns beside the oak.
            structures.append(Point(*self.clubhouse[:2]).buffer(16))
        picked = []
        for x, z, h in sorted(candidates, key=lambda r: -r[2]):
            pt = Point(x, z)
            special = any(math.hypot(x - a, z - b) < 1.5 for a, b in landmarks)
            if not special:
                if any(pt.distance(beam) < 3 for beam in structures):
                    continue
                if h < 5 or pt.distance(self.green) < 5 or any(t.distance(pt) < tee_clearance for t in self.tees):
                    continue
                if any(
                    not area.is_empty and pt.distance(area) < 3
                    for area in [self.water, self.sand, self.fair]
                ):
                    continue
                if abs(x - float(profile(self.route, 1 - z / self.length))) < clearance:
                    continue
                if any(math.hypot(x - a, z - b) < 7.5 for a, b, _ in picked):
                    continue
            picked.append((x, z, min(h, 32)))
        return np.rint(np.asarray(picked) * 10).astype(int).ravel().tolist()

    def distant_trees(self):
        # The outer woodland uses cheap silhouettes. Store just one tall
        # crown per cell at whole-metre precision beyond the playing area.
        trees = self.course.canopy
        if trees is None:
            return []
        x, z = ((trees[:, :2] - self.origin) @ self.rotation.T).T
        h = trees[:, 2]
        distance = np.maximum(np.abs(x) - 154, np.maximum(-75 - z, z - self.length - 48))
        visible = (distance >= 0) & (distance < 270) & (h >= 6)
        if self.oak is not None:
            visible &= np.hypot(x - self.oak.x, z - self.oak.y) > 10
        if self.clubhouse:
            visible &= np.hypot(x - self.clubhouse[0], z - self.clubhouse[1]) > 19
        crowns = {}
        for i in np.flatnonzero(visible):
            cell = 9 if distance[i] < 100 else 17
            key = cell, int(x[i] // cell), int(z[i] // cell)
            if key not in crowns or h[i] > crowns[key][2]:
                crowns[key] = x[i], z[i], h[i]
        return np.rint(list(crowns.values())).astype(int).ravel().tolist()

    def export(self):
        # Runtime points are in decimetres relative to green centre so changes
        # to scorecard yardage never scale a bunker, green or water crossing.
        result = {
            "x": self.route.tolist(),
            "w": self.width.round(1).tolist(),
            "advance": round(self.advance, 3),
            "cup": [round(v, 2) for v in self.pin.coords[0]],
        }
        if self.member is not self.route:
            result["member_x"] = self.member.tolist()
        if self.name == "st_andrews" and self.i in (0, 16, 17):
            roads = [self.local(line).buffer(2.1, quad_segs=3) for line in self.course.raw["road"]]
            result["road"], _ = rings(ops.unary_union(roads).intersection(self.bounds), 0.32)
            if self.i == 16:
                result["walls"] = [[-13, -56, 21, -10], [21, -10, 79, 95]]
        result["trees"] = self.trees()
        result["woodland"] = self.distant_trees()
        result["north"] = [round(v, 5) for v in self.rotation[:, 1]]
        # Each shared pair on the Old Course adds to 18.
        if self.name == "st_andrews" and 1 <= self.i <= 15 and self.i != 8:
            partner = self.local(Point(self.course.routes[16 - self.i].coords[-1]))
            assert self.green.buffer(-3).contains(partner)
            result["other_flag"] = np.round(partner.coords[0], 2).tolist()
        if self.name == "magnolia" and self.i == 13:
            # The fixed 8, 22 and 55 yd practice stations use a central cup.
            result["alternate"] = [0, 0]
            assert self.green.contains(Point(0, 8 * YARD))
            for yardage in (22, 55):
                station = Point(0, yardage * YARD)
                assert self.fair.contains(station) and not self.green.contains(station)
        if self.name == "st_andrews" and self.i == 7:
            result["alternate"] = [7, -4]
            assert self.green.buffer(-3).contains(Point(result["alternate"]))
        for key, shape, tolerance in [
            ("cut", self.fair.union(self.green).buffer(5, quad_segs=3), 1.1),
            ("fairway", self.fair, 0.6),
            ("green", self.green, 0.13),
            ("bunker", self.sand, 0.21),
            ("water", self.water, 0.36),
        ]:
            outer, inner = rings(shape, tolerance)
            result[key] = outer
            if inner:
                result[key + "_holes"] = inner
        if self.clubhouse:
            result["clubhouse"] = self.clubhouse
        if self.oak is not None:
            result["oak"] = np.round(self.oak.coords[0], 2).tolist()
        if self.boards:
            result["boards"] = self.boards
        if self.bridges:
            result["bridges"] = np.round(self.bridges, 2).tolist()
        return result


class Elevations:
    """Sample a projected bare-earth terrain model once, at authoring time."""

    STEP = 2.5

    def __init__(self, extracts, course):
        with rasterio.open(extracts / (course.name + ".tif")) as src:
            self.project = Transformer.from_crs(course.crs, src.crs, always_xy=True)
            self.inverse = ~src.transform
            data = src.read(1, masked=True)
            self.heights = gaussian_filter(data.filled(0.0), 1.25)
            self.valid = ~np.ma.getmaskarray(data)

    def surroundings(self, course):
        # A small north-up context map is shared by the book and the scenery.
        # Sampled at 2.5 m across the entire course, it fills the margins of a
        # long hole without increasing the size of its fine collision texture.
        west, south, east, north = course.envelope.bounds
        left, top = math.floor(west) - 550, math.ceil(north) + 550
        cols, rows = math.ceil((east - left + 550) / 10), math.ceil((top - south + 550) / 10)
        self.origin = np.array([left, top])
        self.frame = np.array([10.0 * cols, -10.0 * rows])
        transform = rasterio.Affine(2.5, 0, left, 0, -2.5, top)
        palette = np.array([(0, 0, 0), (255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 255, 255)], np.uint8)
        classes = rasterize(
            [
                (course.fairways, 1),
                (ops.unary_union(course.raw["green"]), 2),
                (course.sand, 3),
                (course.water, 4),
            ],
            out_shape=(rows * 4, cols * 4),
            transform=transform,
        )
        Image.fromarray(palette[classes]).save(DEST / (course.name + "_context.png"), optimize=True)
        # Beyond the playing mesh, retain terrain down to a 10 m sample.
        # Sample cell centres, with the same UV transform as the context map.
        x, y = np.meshgrid(left + 5 + 10 * np.arange(cols), top - 5 - 10 * np.arange(rows))
        a, b = self.inverse * self.project.transform(x, y)
        heights = map_coordinates(self.heights, [b - 0.5, a - 0.5], order=1, mode="nearest")
        if not course.ocean.is_empty:
            ocean = rasterize(
                [course.ocean],
                out_shape=heights.shape,
                transform=rasterio.Affine(10, 0, left, 0, -10, top),
            )
            heights[ocean == 1] = 0.0
        packed = pack_heights(heights)
        self.grid = [cols, rows, len(packed)]
        return packed

    def context(self, hole):
        # Local metres relative to the flag reference -> north-up UV.
        frame = np.vstack([hole.origin - self.origin, hole.x, hole.z]) / self.frame
        return [*self.grid, *frame.round(10).ravel().tolist()]

    def sample(self, hole):
        # The engine samples from x=-175, z=65. Align the grid for exact
        # reconstruction at every second mesh vertex, independent of tee set.
        step = self.STEP
        cols, rows = 141, math.ceil((hole.length + 160) / step) + 1
        xx, zz = np.meshgrid(np.arange(cols) * step - 175, 65 + hole.length - np.arange(rows) * step)
        east, north = hole.origin[:, None, None] + np.einsum("ij,jkl->ikl", hole.rotation.T, [xx, zz])
        a, b = self.inverse * self.project.transform(east, north)
        heights = map_coordinates(self.heights, [b - 0.5, a - 0.5], order=1, mode="nearest")
        ok = map_coordinates(self.valid, [b - 0.5, a - 0.5], order=0, mode="nearest")
        assert np.all(
            ok[(np.abs(xx) < 45) & (zz > 0) & (zz < hole.length)]
            | (heights[(np.abs(xx) < 45) & (zz > 0) & (zz < hole.length)] < 2)
        )
        transform = rasterio.Affine(step, 0, -175 - step / 2, 0, -step, 65 + hole.length + step / 2)

        def mask(shape):
            return rasterize([shape], out_shape=heights.shape, transform=transform).astype(bool)

        # Smooth bare earth lightly for the ball model. Reinforce the shallow
        # depressions that can disappear below the source or sample resolution.
        green = mask(hole.green)
        if not hole.sand.is_empty:
            sand = mask(hole.sand)
            depth = 0.72 if hole.name == "st_andrews" else 0.34
            heights -= gaussian_filter(sand.astype(float), 0.6) * depth
        # Flatten the water where scanning reflections or the tidal foreshore
        # are unreliable. Separate ponds retain their surveyed water levels.
        for lake in surfaces(hole.water):
            wet = mask(lake)
            if not wet.any():
                continue
            level = np.percentile(heights[wet], 20)
            if hole.name == "magnolia" and lake.length > 500:
                # A single fixed water level would cut a deep trench into the
                # uphill reach of the tributary beside 13. Follow the valley.
                channel = gaussian_filter(heights * wet, 3) / np.maximum(gaussian_filter(wet.astype(float), 3), 1e-6)
                heights[wet] = np.minimum(channel[wet], heights[wet]) - 0.15
                continue
            if not hole.course.ocean.is_empty and lake.intersects(hole.local(hole.course.ocean)):
                level = 0.0
            heights[wet] = level
        # Keep putts true on a relief grid coarser than the original LiDAR.
        # Feather noise and steep edge artefacts back into the green surrounds.
        inside = distance_transform_edt(green) * step
        green_blur = gaussian_filter(heights, 0.85)
        heights += np.clip(inside / 6.0, 0.0, 1.0) * (green_blur - heights)
        on_tee = float(heights[26, 70])
        heights -= on_tee
        return pack_heights(heights), rows, round(on_tee, 2)


def pack_heights(heights):
    """Delta code along rows for a lossless centimetre grid."""
    binary = np.rint(heights * 100).astype("<i2")
    binary[:, 1:] = np.diff(binary, axis=1)
    return zlib.compress(binary.tobytes(), 9)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("extracts", type=Path)
    cli.add_argument("--course", choices=ROUTES)
    args = cli.parse_args()
    DEST.mkdir(exist_ok=True)
    for card in CARDS:
        if args.course and args.course != card["id"]:
            continue
        course = Course(args.extracts, card)
        terrain = Elevations(args.extracts, course)
        holes, binary = [], bytearray(terrain.surroundings(course))
        for i in range(18):
            hole = Hole(course, i)
            data = hole.export()
            data["context"] = terrain.context(hole)
            packed, rows, altitude = terrain.sample(hole)
            data["terrain"] = [len(binary), len(packed), rows, altitude]
            binary += packed
            holes.append(json.dumps(data, separators=(",", ":")))
        (DEST / (course.name + ".json")).write_text("[\n" + ",\n".join(holes) + "\n]\n")
        (DEST / (course.name + ".bin")).write_bytes(binary)
        overview(course, DEST / (course.name + ".png"))
        print(course.name, "geometry", sum(map(len, holes)), "heights", len(binary), flush=True)


if __name__ == "__main__":
    main()
