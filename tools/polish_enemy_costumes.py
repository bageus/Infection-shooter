"""Gives the flat-coloured costume meshes of tools/export_enemy_costumes.py their cloth look.

  /opt/bpy/bin/python tools/polish_enemy_costumes.py -- <json_dir>      (edits the JSON files in place)

1. Ambient occlusion baked into the vertex colours (rays against the costume itself), so folds, pockets,
   seams and the gap under the arms read dark instead of one flat colour.
2. Colour fixes by costume: the scientist coat takes the colour of the body shirt, the guard jacket is lifted
   from near-black to a readable navy.
Run it once per export; it is not idempotent (the second run darkens again).
"""
import json
import math
import os
import sys

import bpy  # noqa: F401  (mathutils needs the bpy module loaded)
from mathutils import Vector
from mathutils.bvhtree import BVHTree

RAYS = 24
REACH = 0.12
AO_MIN = 0.5
SHIRT = (0.80, 0.74, 0.68)  # body shirt in linear colour (median of the 9k albedo's torso)
# (costume, colour near this) -> new colour; every vertex colour within 0.04 is replaced
RECOLOR = {
    "scientist": [((0.64, 0.66, 0.58), SHIRT)],
    "guard": [((0.08, 0.12, 0.17), (0.13, 0.19, 0.29)), ((0.05, 0.08, 0.12), (0.09, 0.13, 0.20))],
    "janitor": [((0.21, 0.25, 0.12), (0.27, 0.32, 0.15))],
}


def _dirs():
    out = []
    for i in range(RAYS):
        z = (i + 0.5) / RAYS  # cosine-weighted hemisphere, golden-angle spiral
        r = math.sqrt(1.0 - z * z)
        a = i * 2.399963
        out.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    return out


DIRS = _dirs()


def _frame(n):
    t = Vector((1, 0, 0)) if abs(n.x) < 0.9 else Vector((0, 1, 0))
    t = (t - n * t.dot(n)).normalized()
    return t, n.cross(t)


def _polish(path, costume):
    data = json.load(open(path))
    solid = data["solid"]
    pos = [Vector(p) for p in solid["positions"]]
    tris = [tuple(solid["indices"][i:i + 3]) for i in range(0, len(solid["indices"]), 3)]
    tree = BVHTree.FromPolygons(pos, tris)
    colors = solid["colors"]
    for i, p in enumerate(pos):
        n = Vector(solid["normals"][i]).normalized()
        t, b = _frame(n)
        hits = 0
        for d in DIRS:
            ray = (t * d.x + b * d.y + n * d.z).normalized()
            if tree.ray_cast(p + n * 0.02, ray, REACH)[0] is not None:
                hits += 1
        ao = AO_MIN + (1.0 - AO_MIN) * (1.0 - hits / RAYS) ** 1.5
        r, g, bl, a = colors[i]
        for old, new in RECOLOR.get(costume, []):
            if abs(r - old[0]) < 0.04 and abs(g - old[1]) < 0.04 and abs(bl - old[2]) < 0.04:
                r, g, bl = new
                break
        colors[i] = [r * ao, g * ao, bl * ao, a]
    json.dump(data, open(path, "w"), separators=(",", ":"))
    print("polished", path, len(pos))


def main():
    directory = sys.argv[sys.argv.index("--") + 1]
    for name in sorted(os.listdir(directory)):
        if name.endswith(".json"):
            _polish(os.path.join(directory, name), name[:-5].split("_", 1)[1])


main()
