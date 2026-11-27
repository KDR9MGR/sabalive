# usage: blender -b --disable-autoexec file.blend --python render_previews.py -- <outdir> <MATERIAL|TEXTURE> <name1,name2,...|ALL>
import bpy, sys, math
from mathutils import Vector
argv = sys.argv[sys.argv.index('--')+1:]
outdir, color_type, names = argv[0], argv[1], argv[2]
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.render.resolution_x = sc.render.resolution_y = 320
sc.render.film_transparent = False
sc.display.shading.light = 'STUDIO'
sc.display.shading.color_type = color_type
sc.display.shading.show_cavity = False
sc.view_settings.view_transform = 'Standard'
sc.world.color = (0.82, 0.84, 0.88)
meshes = [o for o in bpy.data.objects if o.type == 'MESH']
want = [o for o in meshes if names == 'ALL' or o.name in names.split(',')]
cam_data = bpy.data.cameras.new('cam'); cam_data.type = 'ORTHO'
cam = bpy.data.objects.new('cam', cam_data); sc.collection.objects.link(cam); sc.camera = cam
for o in meshes: o.hide_render = True
dg = bpy.context.evaluated_depsgraph_get()
for o in want:
    o.hide_render = False
    eo = o.evaluated_get(dg)
    pts = [o.matrix_world @ Vector(c) for c in eo.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (lo + hi) / 2; size = max((hi - lo).x, (hi - lo).y, (hi - lo).z)
    d = Vector((-0.55, -1.0, 0.65)).normalized()
    cam.location = c + d * 30
    cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam_data.ortho_scale = size * 1.35
    sc.render.filepath = f"{outdir}/{o.name}.png"
    bpy.ops.render.render(write_still=True)
    o.hide_render = True
print("rendered", len(want))
