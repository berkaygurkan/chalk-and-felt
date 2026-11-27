import bpy, math, os
from mathutils import Vector
D = r"C:\Users\pc\oyun\bilardo\art_src\3d"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=r"C:\Users\pc\oyun\bilardo\art\3d\cue.glb")
sc = bpy.context.scene
for e in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
    try: sc.render.engine = e; break
    except TypeError: pass
sc.view_settings.view_transform = 'Standard'
w = bpy.data.worlds.new("w"); w.use_nodes = True; sc.world = w
bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (0.45, 0.47, 0.5, 1); bg.inputs[1].default_value = 0.6
for nm, k, loc, en, sz in (("s", 'SUN', (0, 0, 3), 1.5, None), ("a", 'AREA', (0.7, -0.5, 1.5), 80, 2)):
    l = bpy.data.lights.new(nm, k); l.energy = en
    if sz: l.size = sz
    o = bpy.data.objects.new(nm, l); sc.collection.objects.link(o); o.location = loc
def shot(loc, target, ortho, res, path, lens=50):
    c = bpy.data.cameras.new("c")
    if ortho: c.type = 'ORTHO'; c.ortho_scale = ortho
    else: c.lens = lens
    o = bpy.data.objects.new("c", c); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = o; sc.render.resolution_x, sc.render.resolution_y = res; sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
shot((0.735, 0, 3), (0.735, 0, 0), 1.6, (1600, 300), os.path.join(D, "_preview_cue_full.png"))
shot((0.06, -0.12, 0.05), (0.03, 0, 0), None, (1000, 500), os.path.join(D, "_preview_cue_tip.png"), lens=85)
shot((1.30, -0.25, 0.18), (1.30, 0, 0), None, (1000, 500), os.path.join(D, "_preview_cue_butt.png"), lens=70)
