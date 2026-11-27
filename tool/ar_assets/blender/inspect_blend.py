import bpy, sys
print("=== FILE", bpy.data.filepath)
sc = bpy.context.scene
print("frames", sc.frame_start, sc.frame_end, "fps", sc.render.fps)
for o in bpy.data.objects:
    info = [o.name, o.type, tuple(round(v,3) for v in o.dimensions), tuple(round(v,3) for v in o.location)]
    if o.type == 'MESH':
        me = o.data
        info += ["verts", len(me.vertices), "polys", len(me.polygons), "mats", [m.name if m else None for m in me.materials], "uv", [u.name for u in me.uv_layers], "mods", [m.type for m in o.modifiers], "parent", o.parent.name if o.parent else None]
    if o.type == 'ARMATURE':
        info += ["bones", len(o.data.bones), "action", o.animation_data.action.name if o.animation_data and o.animation_data.action else None]
    print("OBJ", info)
print("images", [(i.name, i.size[:]) for i in bpy.data.images])
print("actions", [(a.name, tuple(round(x) for x in a.frame_range)) for a in bpy.data.actions])
