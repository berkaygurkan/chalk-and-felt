import bpy, math, os
from mathutils import Vector
D = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(D))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "art", "3d", "table_snooker.glb"))
sc = bpy.context.scene
for e in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
    try: sc.render.engine = e; break
    except TypeError: pass
try: sc.eevee.taa_render_samples = 24
except Exception: pass
sc.view_settings.view_transform = 'Standard'
sc.render.resolution_x, sc.render.resolution_y = 1600, 900
w = bpy.data.worlds.new("w"); w.use_nodes = True; sc.world = w
bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (0.5, 0.52, 0.55, 1); bg.inputs[1].default_value = 0.5
def light(name, kind, loc, energy, rot=None, size=None):
    l = bpy.data.lights.new(name, kind); l.energy = energy
    if size: l.size = size
    o = bpy.data.objects.new(name, l); sc.collection.objects.link(o); o.location = loc
    if rot: o.rotation_euler = rot
light("sun", 'SUN', (0, 0, 5), 1.0, (math.radians(25), math.radians(15), 0))
light("area", 'AREA', (0, 0, 2.5), 60, size=3)
def cam(name, loc, target, ortho=None, lens=50):
    c = bpy.data.cameras.new(name)
    if ortho: c.type = 'ORTHO'; c.ortho_scale = ortho
    else: c.lens = lens
    o = bpy.data.objects.new(name, c); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o
c1 = cam("top", (0, 0, 5), (0, 0, 0), ortho=4.2); c1.rotation_euler = (0, 0, 0)
sc.camera = c1; sc.render.filepath = os.path.join(D, "_preview_snooker_top.png"); bpy.ops.render.render(write_still=True)
# yakin: tepeden ortho, kose cebi (blender y = +0.911 ... sim y=-z ama simetrik)
c2 = cam("corner", (1.75, 0.86, 5), (1.75, 0.86, 0), ortho=0.5); c2.rotation_euler = (0, 0, 0)
sc.camera = c2; sc.render.filepath = os.path.join(D, "_preview_snooker_corner.png"); bpy.ops.render.render(write_still=True)
c3 = cam("mid", (0, 0.88, 5), (0, 0.88, 0), ortho=0.4); c3.rotation_euler = (0, 0, 0)
c4 = cam("obl", (1.55, 0.40, 0.30), (1.78, 0.90, 0.03), lens=60); sc.camera = c4; sc.render.filepath = os.path.join(D, "_preview_snooker_oblique.png"); bpy.ops.render.render(write_still=True)
sc.camera = c3; sc.render.filepath = os.path.join(D, "_preview_snooker_mid.png"); bpy.ops.render.render(write_still=True)
