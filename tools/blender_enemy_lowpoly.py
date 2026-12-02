# Prepares a 9k-triangle enemy body (one baked mesh, see audit/enemy_simplify PIPELINE.md) for the game.
#   /opt/bpy/bin/python tools/blender_enemy_lowpoly.py -- <Name> <low_9000.glb> <old_weights.json> <out_dir>
# <old_weights.json> is the Name_weights.json of the full-detail rig (git history before the 9k switch).
# Writes into <out_dir>: <Name>_low.json (mesh arrays for tools/build_enemy_low_meshes.gd),
# <Name>_albedo.png / <Name>_normal.png (the baked textures) and <Name>_weights.json (new weights, same format).
#
# Skin weights: nearest vertex of the old rig. Home bone of a face: the joint chain its weights favour, so
# dismemberment cuts the body at the same joints as before. The mesh is split along those cuts (vertices are
# duplicated on a cut and keep the same weights/normals) and every cut gets a wound cap (surface 1).
import sys, json, os, math, bpy, bmesh
from mathutils import Vector
from mathutils.kdtree import KDTree

name, low_glb, old_weights, out_dir = sys.argv[sys.argv.index('--') + 1:][:4]
os.makedirs(out_dir, exist_ok=True)
HORDE = name == 'Horde'
# The Horde 15k model sits 0.29 m higher than the rig mesh (game space); lookups and output use this shift
HORDE_SHIFT = (-0.0046, -0.2937, -0.0155)
SMALL_ISLAND = 40  # faces; smaller same-home islands are merged into the neighbour they touch most

W = json.load(open(old_weights))
bones, P, BO, WT = W['bones'], W['positions'], W['bones_of'], W['weights']
kd = KDTree(len(P) // 3)
for i in range(len(P) // 3):
    kd.insert(Vector((P[3 * i], -P[3 * i + 2], P[3 * i + 1])), i)
kd.balance()

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=low_glb)
body = [o for o in bpy.data.objects if o.type == 'MESH'][0]
me = body.data


def home_of_bone(b):
    if HORDE:
        return b[:2] if b[0] == 'T' and b[1].isdigit() else 'Body'
    if b == 'Head':
        return 'Head'
    if b[:2] in ('L_', 'R_'):
        part = b[2:]
        for key, chain in (('UpperArm', 'UpperArm'), ('Forearm', 'Forearm'), ('Hand', 'Forearm'), ('Thigh', 'Thigh'),
                           ('Shin', 'Shin'), ('Foot', 'Shin'), ('Toe', 'Shin')):
            if part == key:
                return b[:2] + chain
    return 'Chest'


HOMES = ['Body'] + ['T%d' % i for i in range(8)] if HORDE else ['Chest', 'Head'] + [s + c for s in ('L_', 'R_') for c in ('UpperArm', 'Forearm', 'Thigh', 'Shin')]
rows = []  # per vertex: [(bone name, weight)]
vhome = []
look = Vector((HORDE_SHIFT[0], -HORDE_SHIFT[2], HORDE_SHIFT[1])) if HORDE else Vector()
for v in me.vertices:
    acc = {}
    for _, idx, dist in kd.find_n(v.co + look, 1 if not HORDE else 4):
        # Horde: its overlapping leg and body shells make one neighbour unreliable, so blend four
        for k in range(4):
            if WT[4 * idx + k] > 0:
                acc[bones[BO[4 * idx + k]]] = acc.get(bones[BO[4 * idx + k]], 0.0) + WT[4 * idx + k] / (dist + 0.01)
    row = list(acc.items())
    if not row:
        row = [('Hips', 1.0)]
    rows.append(row)
    share = {}
    for b, w in row:
        share[home_of_bone(b)] = share.get(home_of_bone(b), 0.0) + w
    vhome.append(max(share, key=share.get))

bm = bmesh.new()
bm.from_mesh(me)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])  # the Horde glb has flipped faces; harmless on the closed human shells
bm.normal_update()
bm.faces.ensure_lookup_table()
label = []
for f in bm.faces:
    count = {}
    for v in f.verts:
        count[vhome[v.index]] = count.get(vhome[v.index], 0) + 1
    label.append(max(count, key=count.get))

# Titan/Colossus carry almost no Head weights: cut their head out by position above the neck joint
if not HORDE and sum(1 for l in label if l == 'Head') < 300:
    import re
    text = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'models', 'objects', 'characters', 'enemy', 'game', name + '_rig.tscn')).read()
    names, parents, local = {}, {}, {}
    for index, key, value in re.findall(r"bones/(\d+)/(name|parent|rest) = (.*)", text):
        index = int(index)
        if key == 'name': names[index] = value.strip('"')
        elif key == 'parent': parents[index] = int(value)
        else: local[index] = Vector([float(x) for x in value[value.index('(') + 1:value.rindex(')')].split(',')][9:12])
    heads = {}
    for index in sorted(names):
        heads[names[index]] = local[index] + (heads[names[parents[index]]] if parents[index] >= 0 else Vector())
    neck, head = heads['Neck'], heads['Head']
    for f in bm.faces:
        c = f.calc_center_median()
        g = Vector((c.x, c.z, -c.y))  # glTF space, y up
        if g.y > neck.y and abs(g.x - head.x) < 0.2 and abs(g.z - head.z) < 0.22:
            label[f.index] = 'Head'

# merge tiny islands of one home into the neighbour they touch most
for _ in range(3):
    seen = set()
    for start in range(len(label)):
        if start in seen:
            continue
        comp, stack = [], [start]
        seen.add(start)
        while stack:
            fi = stack.pop()
            comp.append(fi)
            for e in bm.faces[fi].edges:
                for nf in e.link_faces:
                    if nf.index not in seen and label[nf.index] == label[start]:
                        seen.add(nf.index)
                        stack.append(nf.index)
        if len(comp) < SMALL_ISLAND:
            touch = {}
            for fi in comp:
                for e in bm.faces[fi].edges:
                    for nf in e.link_faces:
                        if label[nf.index] != label[start]:
                            touch[label[nf.index]] = touch.get(label[nf.index], 0) + 1
            if touch:
                target = max(touch, key=touch.get)
                for fi in comp:
                    label[fi] = target

# ---- skin surface: vertices keyed by (vertex, uv, home) so a cut duplicates its rim
uv_layer = bm.loops.layers.uv.active
vertex_key, positions, normals, uvs, home_ids, skin_rows, skin_vertex = {}, [], [], [], [], [], []
indices = []
for f in bm.faces:
    h = HOMES.index(label[f.index])
    tri = []
    for loop in f.loops:
        uv = loop[uv_layer].uv
        key = (loop.vert.index, round(uv.x, 5), round(uv.y, 5), h)
        if key not in vertex_key:
            vertex_key[key] = len(positions)
            c = loop.vert.co
            positions.append([c.x + (HORDE_SHIFT[0] if HORDE else 0), c.z + (HORDE_SHIFT[1] if HORDE else 0), -c.y + (HORDE_SHIFT[2] if HORDE else 0)])
            n = loop.vert.normal
            normals.append([n.x, n.z, -n.y])
            uvs.append([uv.x, 1.0 - uv.y])
            home_ids.append(h)
            skin_rows.append(rows[loop.vert.index])
            skin_vertex.append(loop.vert.index)
        tri.append(vertex_key[key])
    indices += [tri[0], tri[2], tri[1]]  # glTF conversion mirrors z, which flips the winding

# ---- caps: every edge between two homes closes with a fan over the rim of the side that owns the home
cap_pos, cap_nrm, cap_uv, cap_home, cap_rows, cap_idx = [], [], [], [], [], []
rim = {}  # home -> list of directed edges (a, b) in the face winding
for f in bm.faces:
    for loop in f.loops:
        e = loop.edge
        for other in e.link_faces:
            if other is not f and label[other.index] != label[f.index]:
                rim.setdefault(label[f.index], []).append((loop.vert.index, loop.link_loop_next.vert.index))
for home, edges in rim.items():
    # components of the rim (edges joined at shared vertices); each gets one fan around its centre
    parent = {}

    def find(x):
        while parent.setdefault(x, x) != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x
    for a, b in edges:
        parent[find(a)] = find(b)
    groups = {}
    for a, b in edges:
        groups.setdefault(find(a), []).append((a, b))
    mass_ids = [i for i in range(len(me.vertices)) if vhome[i] == home]
    mass = sum((me.vertices[i].co for i in mass_ids), Vector()) / max(1, len(mass_ids))
    for comp in groups.values():
        if len(comp) < 3:
            continue
        verts = sorted({v for e in comp for v in e})
        center = sum((me.vertices[i].co for i in verts), Vector()) / len(verts)
        radius = max((me.vertices[i].co - center).length for i in verts) or 1.0
        axis = Vector()
        for a, b in comp:
            axis += (me.vertices[a].co - center).cross(me.vertices[b].co - center)
        if axis.length < 1e-9:
            continue
        axis.normalize()
        flip = axis.dot(center - mass) < 0  # the cap faces away from the mass of its piece
        if flip:
            axis = -axis
        side = Vector((1, 0, 0)).cross(axis)
        if side.length < 1e-3:
            side = Vector((0, 1, 0)).cross(axis)
        side.normalize()
        up = axis.cross(side)
        merged = {}
        for i in verts:
            for b_name, w in rows[i]:
                merged[b_name] = merged.get(b_name, 0.0) + w / len(verts)

        def add(p, row, uvv):
            cap_pos.append([p.x + (HORDE_SHIFT[0] if HORDE else 0), p.z + (HORDE_SHIFT[1] if HORDE else 0), -p.y + (HORDE_SHIFT[2] if HORDE else 0)])
            cap_nrm.append([axis.x, axis.z, -axis.y])
            cap_uv.append(uvv)
            cap_home.append(HOMES.index(home))
            cap_rows.append(row)
            return len(cap_pos) - 1
        center_idx = add(center, list(merged.items()), [0.5, 0.5])
        ring = {}
        for i in verts:
            d = me.vertices[i].co - center
            ring[i] = add(me.vertices[i].co, rows[i], [0.5 + 0.5 * d.dot(side) / radius, 0.5 + 0.5 * d.dot(up) / radius])
        for a, b in comp:
            # edges follow the piece's face winding, which the fan closes with the opposite one;
            # the glTF z mirror flips it once more
            cap_idx += [center_idx, ring[a], ring[b]] if not flip else [center_idx, ring[b], ring[a]]


def dense(row_list, limit=4):
    out = []
    for r in row_list:
        r = sorted(r, key=lambda t: -t[1])[:limit]
        s = sum(w for _, w in r) or 1.0
        out.append([[b, w / s] for b, w in r])
    return out


data = {
    'homes': [] if HORDE else HOMES,
    'skin': {'positions': positions, 'normals': normals, 'uvs': uvs, 'indices': indices, 'homes': home_ids, 'weights': dense(skin_rows)},
    'caps': {'positions': cap_pos, 'normals': cap_nrm, 'uvs': cap_uv, 'indices': cap_idx, 'homes': cap_home, 'weights': dense(cap_rows)},
}
json.dump(data, open(os.path.join(out_dir, name + '_low.json'), 'w'))

# ---- new weights file for the costume builder (unique vertices, same format as the old one)
pos_out, bone_out, w_out = [], [], []
for v in me.vertices:
    pos_out += [v.co.x, v.co.z, -v.co.y]
    r = sorted(rows[v.index], key=lambda t: -t[1])[:4]
    for k in range(4):
        bone_out.append(bones.index(r[k][0]) if k < len(r) else 0)
        w_out.append(r[k][1] if k < len(r) else 0.0)
json.dump({'bones': bones, 'positions': pos_out, 'bones_of': bone_out, 'weights': w_out}, open(os.path.join(out_dir, name + '_weights.json'), 'w'))

# ---- textures from the glb (packed images), PNG; tools/build_enemy_low_meshes.gd stores them as JPEG (Godot cannot read Blender's JPEG).
# The bake leaves the space between its tiny UV islands black; mip-mapping would blend that into the skin
# (dark patches at a distance), so every unused pixel takes the colour of the nearest used one.
import numpy as np
scene = bpy.context.scene
scene.view_settings.view_transform = 'Standard'
scene.render.image_settings.file_format = 'PNG'
images = {i.name.split('.')[0]: i for i in bpy.data.images}
albedo = images['albedo']
w, h = albedo.size
used = np.zeros((h, w), bool)  # pixels covered by a UV triangle (the bake's dark margin is not "used")
uv_data = me.uv_layers.active.data
for poly in me.polygons:
    pts = np.array([[uv_data[l].uv.x * w, uv_data[l].uv.y * h] for l in poly.loop_indices])
    x0, y0 = np.floor(pts.min(axis=0)).astype(int)
    x1, y1 = np.ceil(pts.max(axis=0)).astype(int)
    xs, ys = np.meshgrid(np.arange(max(x0, 0), min(x1 + 1, w)) + 0.5, np.arange(max(y0, 0), min(y1 + 1, h)) + 0.5)
    a, b, c = pts[0], pts[1], pts[2]
    d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(d) < 1e-9:
        continue
    u = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
    v = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
    inside = (u >= 0) & (v >= 0) & (u + v <= 1)
    used[max(y0, 0):max(y0, 0) + inside.shape[0], max(x0, 0):max(x0, 0) + inside.shape[1]] |= inside
# triangles the bake rays missed (pure black) are holes too: they take the colour of their neighbours
used &= np.array(albedo.pixels[:]).reshape(h, w, 4)[:, :, :3].sum(axis=2) > 0.02
for key in ('albedo', 'normal'):
    image = images[key]
    px = np.array(image.pixels[:]).reshape(h, w, 4)
    known = used.copy()
    while not known.all():
        grow = ~known
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            src = np.roll(np.roll(known, dy, axis=0), dx, axis=1)
            take = grow & src
            px[take] = np.roll(np.roll(px, dy, axis=0), dx, axis=1)[take]
            known |= take
            grow = ~known
    image.pixels[:] = px.ravel()
    image.save_render(os.path.join(out_dir, '%s_%s.png' % (name, key)), scene=scene)
from collections import Counter
print('LOWPOLY', name, 'skin verts', len(positions), 'tris', len(indices) // 3, 'cap tris', len(cap_idx) // 3,
      'homes', dict(Counter(label)))
