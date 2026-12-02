# Thins the current Horde rig mesh (tools/dump_rig_mesh.gd JSON) to a triangle ratio in Blender, keeping its own UV atlas
# and texture, and writes <out_dir>/Horde_low.json for tools/build_enemy_low_meshes.gd (cut caps are passed through).
#   /opt/bpy/bin/python tools/blender_horde_decimate.py -- <old_mesh.json> <out_dir> <ratio>
# Weights: blend of the four nearest vertices of the old mesh, as in tools/blender_enemy_lowpoly.py.
import sys, json, os, bpy, bmesh
from mathutils import Vector
from mathutils.kdtree import KDTree

old_path, out_dir, ratio = sys.argv[sys.argv.index('--') + 1:][:3]
ratio = float(ratio)
os.makedirs(out_dir, exist_ok=True)
old = json.load(open(old_path))
skin = old['skin']
P, UV, IDX, ROWS = skin['positions'], skin['uvs'], skin['indices'], skin['weights']
kd = KDTree(len(P))
for i, p in enumerate(P):
    kd.insert(Vector(p), i)
kd.balance()

# weld by position and uv (normals are rebuilt), triangles reversed: Godot fronts are clockwise
unique, verts, uvs, faces = {}, [], [], []
for t in range(0, len(IDX), 3):
    tri = []
    for i in (IDX[t], IDX[t + 2], IDX[t + 1]):
        key = tuple(round(c, 5) for c in P[i]) + tuple(round(c, 5) for c in UV[i])
        if key not in unique:
            unique[key] = len(verts)
            verts.append(P[i])
            uvs.append(UV[i])
        tri.append(unique[key])
    if len(set(tri)) == 3:
        faces.append(tri)
bpy.ops.wm.read_factory_settings(use_empty=True)
me = bpy.data.meshes.new('horde')
me.from_pydata(verts, [], faces)
layer = me.uv_layers.new(name='UVMap')
for poly in me.polygons:
    for loop in poly.loop_indices:
        layer.data[loop].uv = uvs[me.loops[loop].vertex_index]
ob = bpy.data.objects.new('horde', me)
bpy.context.scene.collection.objects.link(ob)
bpy.context.view_layer.objects.active = ob
before = len(me.polygons)
mod = ob.modifiers.new('d', 'DECIMATE')
mod.decimate_type = 'COLLAPSE'
mod.ratio = ratio
mod.delimit = {'UV'}
mod.use_collapse_triangulate = True
bpy.ops.object.modifier_apply(modifier=mod.name)
me = ob.data
me.update()
uv_layer = me.uv_layers.active.data

positions, normals, uv_out, weights, indices, seen = [], [], [], [], [], {}
for poly in me.polygons:
    tri = []
    for loop in poly.loop_indices:
        v = me.vertices[me.loops[loop].vertex_index]
        uv = uv_layer[loop].uv
        key = (v.index, round(uv.x, 5), round(uv.y, 5))
        if key not in seen:
            seen[key] = len(positions)
            positions.append([v.co.x, v.co.y, v.co.z])
            normals.append([v.normal.x, v.normal.y, v.normal.z])
            uv_out.append([uv.x, uv.y])
            acc = {}
            for _, idx, dist in kd.find_n(v.co, 4):
                for bone, w in ROWS[idx]:
                    acc[bone] = acc.get(bone, 0.0) + w / (dist + 0.01)
            row = sorted(acc.items(), key=lambda t: -t[1])[:4]
            total = sum(w for _, w in row) or 1.0
            weights.append([[b, w / total] for b, w in row])
        tri.append(seen[key])
    indices += [tri[0], tri[2], tri[1]]  # back to clockwise
caps = old['caps']
data = {'homes': [],
        'skin': {'positions': positions, 'normals': normals, 'uvs': uv_out, 'indices': indices, 'homes': [0] * len(positions), 'weights': weights},
        'caps': {'positions': caps['positions'], 'normals': caps['normals'], 'uvs': caps['uvs'], 'indices': caps['indices'], 'homes': [0] * len(caps['positions']), 'weights': caps['weights']}}
json.dump(data, open(os.path.join(out_dir, 'Horde_low.json'), 'w'))
print('HORDE', before, '->', len(me.polygons), 'triangles', len(positions), 'vertices')
