# usage: blender -b --disable-autoexec file.blend --python render_views.py -- <outdir> <MATERIAL|TEXTURE> <objname> [frame]
import bpy, sys
from mathutils import Vector
outdir, color_type, name = sys.argv[sys.argv.index('--')+1:][:3]
rest = sys.argv[sys.argv.index('--')+1:][3:]
sc = bpy.context.scene
if rest: sc.frame_set(int(rest[0]))
sc.render.engine = 'BLENDER_WORKBENCH'; sc.render.resolution_x = sc.render.resolution_y = 320
sc.display.shading.light = 'STUDIO'; sc.display.shading.color_type = color_type; sc.display.shading.show_cavity = False
sc.view_settings.view_transform = 'Standard'; sc.world.color = (0.82, 0.84, 0.88)
cam_data = bpy.data.cameras.new('cam'); cam_data.type = 'ORTHO'
cam = bpy.data.objects.new('cam', cam_data); sc.collection.objects.link(cam); sc.camera = cam
for o in bpy.data.objects:
    if o.type == 'MESH': o.hide_render = (o.name != name)
dg = bpy.context.evaluated_depsgraph_get(); o = bpy.data.objects[name]; eo = o.evaluated_get(dg)
pts = [o.matrix_world @ Vector(c) for c in eo.bound_box]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))); hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
c = (lo + hi) / 2; size = max((hi - lo).x, (hi - lo).y, (hi - lo).z)
print("BBOX", name, [round(v,3) for v in lo], [round(v,3) for v in hi])
views = {"from_-Y(front)": (0,-1,0), "from_+Y(back)": (0,1,0), "from_+Z(top)": (0,0,1), "from_-Z(bottom)": (0,0,-1), "from_+X(right)": (1,0,0)}
for label, d in views.items():
    d = Vector(d); cam.location = c + d * 30
    up = 'Y' if abs(d.z) < 0.5 else 'Y'
    cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y' if abs(d.z) < 0.5 else 'Y').to_euler()
    cam_data.ortho_scale = size * 1.3
    sc.render.filepath = f"{outdir}/{label}.png"; bpy.ops.render.render(write_still=True)
