# usage: blender -b --disable-autoexec file.blend --python export_meshes.py -- <which: crown|glasses|butterfly> <outdir>
# Writes the model as the app's own tiny binary (see MeshData.kt). Model space: x right, y UP, z toward the viewer.
import bpy, sys, struct, math
from mathutils import Vector
which, outdir = sys.argv[sys.argv.index('--')+1:][:2]
sc = bpy.context.scene

def evaluated(obj_name, frame=None):
    if frame is not None: sc.frame_set(frame)
    dg = bpy.context.evaluated_depsgraph_get()
    o = bpy.data.objects[obj_name]; eo = o.evaluated_get(dg)
    me = eo.to_mesh(); me.calc_loop_triangles()
    return eo, me

def collect(eo, me, mat_names, uv_name):
    """-> list of (vertex index, corner normal, uv) per triangle corner, plus world positions per source vertex"""
    mw = eo.matrix_world; nm = mw.to_3x3().inverted().transposed()
    uv = me.uv_layers[uv_name] if uv_name else None
    corners = []
    for tri in me.loop_triangles:
        mname = me.materials[tri.material_index].name if me.materials and tri.material_index < len(me.materials) and me.materials[tri.material_index] else None
        if mat_names is not None and mname not in mat_names: continue
        for li in tri.loops:
            vi = me.loops[li].vertex_index
            n = (nm @ Vector(me.corner_normals[li].vector)).normalized()
            u = tuple(uv.data[li].uv) if uv else (0.0, 0.0)
            corners.append((vi, n, u))
    world = [mw @ v.co for v in me.vertices]
    return corners, world

def write(path, pos, nrm, uvs, idx, morph=None):
    n = len(pos)
    assert n < 65535, n
    flags = (1 if uvs else 0) | (2 if morph else 0)
    lo = [min(p[i] for p in pos) for i in range(3)]; hi = [max(p[i] for p in pos) for i in range(3)]
    b = bytearray(b'SMSH')
    b += struct.pack('<IIII', 1, n, len(idx), flags)
    b += struct.pack('<6f', *lo, *hi)
    for p in pos: b += struct.pack('<3f', *p)
    for v in nrm: b += struct.pack('<3f', *v)
    if uvs:
        for u in uvs: b += struct.pack('<2f', *u)
    if morph:
        for p in morph: b += struct.pack('<3f', *p)
    for i in idx: b += struct.pack('<H', i)
    open(path, 'wb').write(bytes(b))
    print("WROTE", path, "verts", n, "tris", len(idx)//3, "bbox", [round(v,3) for v in lo], [round(v,3) for v in hi], "bytes", len(b))

def build(corners, world, axis, scale, origin, extra_world=None):
    """expand to unique (vertex, normal, uv) vertices; axis maps blender -> model"""
    keymap = {}; pos = []; nrm = []; uvs = []; idx = []; morph = []
    for vi, n, u in corners:
        key = (vi, round(n.x,4), round(n.y,4), round(n.z,4), round(u[0],5), round(u[1],5))
        if key not in keymap:
            keymap[key] = len(pos)
            p = axis(world[vi]); pos.append(((p[0]-origin[0])*scale, (p[1]-origin[1])*scale, (p[2]-origin[2])*scale))
            q = axis(n); nrm.append((q[0], q[1], q[2])); uvs.append(u)
            if extra_world is not None:
                e = axis(extra_world[vi]); morph.append(((e[0]-origin[0])*scale, (e[1]-origin[1])*scale, (e[2]-origin[2])*scale))
        idx.append(keymap[key])
    return pos, nrm, uvs, idx, (morph if extra_world is not None else None)

front_axis = lambda v: (v[0], v[2], -v[1])   # blender (x right, y away, z up) -> model (x right, y up, z toward viewer = blender -y)
iden_axis = lambda v: (v[0], v[1], v[2])

if which == 'crown':
    eo, me = evaluated('CrownJeweled')
    corners, world = collect(eo, me, None, 'UVMap')
    pts = [front_axis(w) for w in world]
    lo = [min(p[i] for p in pts) for i in range(3)]; hi = [max(p[i] for p in pts) for i in range(3)]
    scale = 1.0 / (hi[0] - lo[0]); origin = ((lo[0]+hi[0])/2, lo[1], (lo[2]+hi[2])/2)      # ring width 1, base at y=0, centred
    pos, nrm, uvs, idx, _ = build(corners, world, front_axis, scale, origin)
    write(f"{outdir}/crown.bin", pos, nrm, uvs, idx)
elif which == 'glasses':
    eo, me = evaluated('glasses3.001')
    print("MATERIALS", [m.name for m in me.materials], "UV", [u.name for u in me.uv_layers])
    frame_c, world = collect(eo, me, {'black', 'Gold'}, me.uv_layers[0].name)
    lens_c, _ = collect(eo, me, {'Glass'}, me.uv_layers[0].name)
    pts = [front_axis(w) for w in world]
    lo = [min(p[i] for p in pts) for i in range(3)]; hi = [max(p[i] for p in pts) for i in range(3)]
    scale = 1.0 / (hi[0] - lo[0]); origin = ((lo[0]+hi[0])/2, (lo[1]+hi[1])/2, hi[2])    # width 1, centred, lens plane at z=0, arms toward -z
    for name, c in (('glasses_frame', frame_c), ('glasses_lens', lens_c)):
        pos, nrm, uvs, idx, _ = build(c, world, front_axis, scale, origin)
        write(f"{outdir}/{name}.bin", pos, nrm, None, idx)
elif which == 'butterfly':
    # find the two wing extremes of the 'Flying' action
    zs = []
    for f in range(0, 11):
        eo, me = evaluated('Butterfly', f)
        ws = [eo.matrix_world @ v.co for v in me.vertices]
        zs.append((max(w.z for w in ws), f))
        eo.to_mesh_clear()
    up_f = max(zs)[1]; dn_f = min(zs)[1]
    print("WING FRAMES up", up_f, "down", dn_f, [round(z,2) for z,_ in zs])
    # base pose = wings OPEN and flat (the larger span), morph target = wings raised; the model is sized by the open span
    eo, me = evaluated('Butterfly', dn_f); corners, world_dn = collect(eo, me, None, 'UVMap')
    eo2, me2 = evaluated('Butterfly', up_f); _, world_up = collect(eo2, me2, None, 'UVMap')
    pts = [iden_axis(w) for w in world_dn]
    lo = [min(p[i] for p in pts) for i in range(3)]; hi = [max(p[i] for p in pts) for i in range(3)]
    scale = 1.0 / (hi[0] - lo[0]); origin = ((lo[0]+hi[0])/2, (lo[1]+hi[1])/2, (lo[2]+hi[2])/2)
    pos, nrm, uvs, idx, morph = build(corners, world_dn, iden_axis, scale, origin, extra_world=world_up)
    write(f"{outdir}/butterfly.bin", pos, nrm, uvs, idx, morph)
    mz = [m[2] for m in morph]; print("MORPH z range", round(min(mz),3), round(max(mz),3), "open z range", round(min(p[2] for p in pos),3), round(max(p[2] for p in pos),3))
