# Onizleme: oyun kamerasi (perspektif, dikey fov 26, x=0,z=-0.0734,y=3.73 tam asagi) ile kose + orta cep yakin plan. Blender yalniz basiz.
import bpy, math, os
D = r"C:\Users\pc\oyun\bilardo\art_src\3d"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=r"C:\Users\pc\oyun\bilardo\art\3d\table.glb")
sc = bpy.context.scene
for e in ('BLENDER_EEVEE', 'BLENDER_EEVEE_NEXT'):
    try: sc.render.engine = e; break
    except TypeError: pass
try: sc.eevee.taa_render_samples = 32
except Exception: pass
sc.view_settings.view_transform = 'Standard'
W, H = 4800, 2700
sc.render.resolution_x, sc.render.resolution_y = W, H
w = bpy.data.worlds.new("w"); w.use_nodes = True; sc.world = w
bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (0.5, 0.52, 0.55, 1); bg.inputs[1].default_value = 0.6
def light(name, kind, loc, energy, size=None, rot=None):
    l = bpy.data.lights.new(name, kind); l.energy = energy
    if size: l.size = size
    o = bpy.data.objects.new(name, l); sc.collection.objects.link(o); o.location = loc
    if rot: o.rotation_euler = rot
light("area", 'AREA', (0, 0, 2.5), 120, size=3)
light("sun", 'SUN', (0, 0, 5), 1.5, rot=(math.radians(25), math.radians(15), 0))
c = bpy.data.cameras.new("game"); c.sensor_fit = 'VERTICAL'; c.angle = math.radians(26)
o = bpy.data.objects.new("game", c); sc.collection.objects.link(o); o.location = (0, 0.0734, 3.73); o.rotation_euler = (0, 0, 0); sc.camera = o
asp = W / H; hh = 3.73*math.tan(math.radians(13)); hw = hh*asp
def shot(name, gx, gz, half=0.17):
    bx = gx; by = -gz - 0.0734          # blender plan rel. to camera
    nx = 0.5 + 0.5*bx/hw; ny = 0.5 + 0.5*by/hh
    sc.render.use_border = True; sc.render.use_crop_to_border = True
    hwn = half/(2*hw); hhn = half/(2*hh)
    sc.render.border_min_x, sc.render.border_max_x = nx-hwn, nx+hwn
    sc.render.border_min_y, sc.render.border_max_y = ny-hhn, ny+hhn
    sc.render.filepath = os.path.join(D, name); bpy.ops.render.render(write_still=True)
shot("_preview_bag_corner.png", 1.30, 0.665)
shot("_preview_bag_mid.png", 0.0, 0.675)
shot("_preview_bag_corner2.png", -1.30, -0.665)
