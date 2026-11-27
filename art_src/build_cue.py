# blender -b --python build_cue.py   -> art/cue.png (1400x48 RGBA, tip at left)
import bpy, bmesh, math, os, time
import numpy as np

SRC = r"C:\Users\pc\oyun\bilardo\art_src"; ART = r"C:\Users\pc\oyun\bilardo\art"
OUT = os.path.join(ART, "cue.png")
PPM = 950.0           # px per metre -> 1.47 m = 1396 px
W, H = 1400, 48

def srgb2lin(c): return c/12.92 if c <= 0.04045 else ((c+0.055)/1.055)**2.4
def hexc(h, a=1.0): return (srgb2lin(int(h[0:2],16)/255), srgb2lin(int(h[2:4],16)/255), srgb2lin(int(h[4:6],16)/255), a)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def setin(n, k, v):
    if k in n.inputs: n.inputs[k].default_value = v
def new_mat(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"]); return m, nt, b
def N(nt, t, **kw):
    n = nt.nodes.new(t)
    for k, v in kw.items(): setattr(n, k, v)
    return n

def grain_mat(name, c0, c1, rough, coat, scale=(30, 900, 900), strength=0.05):
    m, nt, b = new_mat(name)
    tc = N(nt, "ShaderNodeTexCoord"); mp = N(nt, "ShaderNodeMapping"); mp.inputs["Scale"].default_value = scale
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nz = N(nt, "ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 1.0; nz.inputs["Detail"].default_value = 5
    nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
    rp = N(nt, "ShaderNodeValToRGB"); rp.color_ramp.elements[0].color = hexc(c0); rp.color_ramp.elements[1].color = hexc(c1)
    rp.color_ramp.elements[0].position = 0.3; rp.color_ramp.elements[1].position = 0.75
    nt.links.new(nz.outputs["Fac"], rp.inputs["Fac"]); nt.links.new(rp.outputs["Color"], b.inputs["Base Color"])
    bp = N(nt, "ShaderNodeBump"); bp.inputs["Strength"].default_value = strength; bp.inputs["Distance"].default_value = 0.0002
    nt.links.new(nz.outputs["Fac"], bp.inputs["Height"]); nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough; setin(b, "Coat Weight", coat); setin(b, "Coat Roughness", 0.1)
    return m

def flat_mat(name, hx, rough, metal=0.0, coat=0.0):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = hexc(hx); b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal; setin(b, "Coat Weight", coat)
    return m

def wrap_mat():
    m, nt, b = new_mat("wrap")
    b.inputs["Base Color"].default_value = hexc("1b1311"); b.inputs["Roughness"].default_value = 0.65
    tc = N(nt, "ShaderNodeTexCoord"); mp = N(nt, "ShaderNodeMapping"); mp.inputs["Rotation"].default_value = (0, 0, math.radians(35))
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    wv = N(nt, "ShaderNodeTexWave", wave_type="BANDS", bands_direction="X"); wv.inputs["Scale"].default_value = 700
    wv.inputs["Distortion"].default_value = 0.0
    nt.links.new(mp.outputs["Vector"], wv.inputs["Vector"])
    bp = N(nt, "ShaderNodeBump"); bp.inputs["Strength"].default_value = 0.6; bp.inputs["Distance"].default_value = 0.0004
    nt.links.new(wv.outputs["Fac"], bp.inputs["Height"]); nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    return m

mats = {
    "chalk": flat_mat("chalk", "2f78d8", 0.95),
    "tip": flat_mat("tip", "7a5233", 0.6),
    "ferrule": flat_mat("ferrule", "eae6dc", 0.35, coat=0.1),
    "maple": grain_mat("maple", "c9a46a", "e0c690", 0.38, 0.2),
    "gold": flat_mat("gold", "e0b040", 0.22, metal=1.0),
    "wrap": wrap_mat(),
    "sleeve": grain_mat("sleeve", "1c0e08", "3a1d10", 0.32, 0.3),
    "rubber": flat_mat("rubber", "0b0b0b", 0.55),
    "pearl": flat_mat("pearl", "f4ecd8", 0.2, coat=0.6),
}
order = ["chalk", "tip", "ferrule", "maple", "gold", "ferrule", "maple", "wrap", "gold", "sleeve", "gold", "rubber"]
midx = {n: i for i, n in enumerate(order)}
# unique material slots
slots = list(dict.fromkeys(order)); me_mats = [mats[s] for s in slots]

# profile: (name, [(x, r), ...]) each piece rings from start to end
prof = [
    ("chalk",   [(0.0, 0.0038), (0.0012, 0.0058), (0.0030, 0.0065), (0.0060, 0.0065)]),
    ("tip",     [(0.0060, 0.0065), (0.0120, 0.0065)]),
    ("ferrule", [(0.0120, 0.0065), (0.0400, 0.0066)]),
    ("maple",   [(0.0400, 0.0066), (0.8000, 0.0105)]),
    ("gold",    [(0.8000, 0.0108), (0.8060, 0.0108)]),
    ("ferrule", [(0.8060, 0.0107), (0.8140, 0.0107)]),
    ("maple",   [(0.8140, 0.0108), (0.9500, 0.0122)]),
    ("wrap",    [(0.9500, 0.0126), (1.1700, 0.0138)]),
    ("gold",    [(1.1700, 0.0143), (1.1770, 0.0143)]),
    ("sleeve",  [(1.1770, 0.0141), (1.4400, 0.0149)]),
    ("gold",    [(1.4400, 0.0152), (1.4470, 0.0152)]),
    ("rubber",  [(1.4470, 0.0150), (1.4640, 0.0150), (1.4700, 0.0120)]),
]
SEG = 64
bm = bmesh.new()
for name, pts in prof:
    mi = slots.index(name)
    rings = []
    for x, r in pts:
        rings.append([bm.verts.new((x, r*math.cos(2*math.pi*k/SEG), r*math.sin(2*math.pi*k/SEG))) for k in range(SEG)])
    for a, c in zip(rings[:-1], rings[1:]):
        for k in range(SEG):
            f = bm.faces.new((a[k], a[(k+1) % SEG], c[(k+1) % SEG], c[k])); f.material_index = mi
    if name == "chalk":
        f = bm.faces.new(rings[0][::-1]); f.material_index = mi
    if name == "rubber":
        f = bm.faces.new(rings[-1]); f.material_index = mi
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
me = bpy.data.meshes.new("cue"); bm.to_mesh(me); bm.free()
for m in me_mats: me.materials.append(m)
for p in me.polygons: p.use_smooth = True
ob = bpy.data.objects.new("cue", me); sc.collection.objects.link(ob)

# pearl inlays on the sleeve (top, +Z side)
def inlay(x, L, Wd, rtop):
    b2 = bmesh.new()
    vs = [b2.verts.new(p) for p in ((x-L, 0, rtop), (x, -Wd, rtop), (x+L, 0, rtop), (x, Wd, rtop))]
    b2.faces.new(vs)
    ex = bmesh.ops.extrude_face_region(b2, geom=list(b2.faces))
    bmesh.ops.translate(b2, verts=[v for v in ex["geom"] if isinstance(v, bmesh.types.BMVert)], vec=(0, 0, 0.0005))
    bmesh.ops.recalc_face_normals(b2, faces=b2.faces)
    m2 = bpy.data.meshes.new("inl"); b2.to_mesh(m2); b2.free(); m2.materials.append(mats["pearl"])
    o = bpy.data.objects.new("inlay", m2); sc.collection.objects.link(o)
for x, L, Wd in ((1.235, 0.014, 0.0055), (1.300, 0.020, 0.0075), (1.365, 0.014, 0.0055)):
    inlay(x, L, Wd, 0.0145 + 0.0001)
# small gold dots between
for x in (1.2675, 1.3325):
    b3 = bmesh.new()
    vs = [b3.verts.new((x + 0.0022*math.cos(2*math.pi*i/16), 0.0022*math.sin(2*math.pi*i/16), 0.0147)) for i in range(16)]
    f = b3.faces.new(vs)
    ex = bmesh.ops.extrude_face_region(b3, geom=[f])
    bmesh.ops.translate(b3, verts=[v for v in ex["geom"] if isinstance(v, bmesh.types.BMVert)], vec=(0, 0, 0.0005))
    bmesh.ops.recalc_face_normals(b3, faces=b3.faces)
    m3 = bpy.data.meshes.new("dot"); b3.to_mesh(m3); b3.free(); m3.materials.append(mats["gold"])
    sc.collection.objects.link(bpy.data.objects.new("dot", m3))

# lights
def sun(name, rot_x_deg, rot_z_deg, strength, col=(1, 0.95, 0.88)):
    d = bpy.data.lights.new(name, "SUN"); d.energy = strength; d.color = col; d.angle = math.radians(8)
    o = bpy.data.objects.new(name, d); sc.collection.objects.link(o)
    o.rotation_euler = (math.radians(rot_x_deg), 0, math.radians(rot_z_deg))
sun("key", -38, 0, 2.1)
sun("fill", 55, 0, 0.45, (0.85, 0.9, 1.0))
sun("top", 0, 0, 0.2)

cd = bpy.data.cameras.new("cam"); cd.type = 'ORTHO'; cd.ortho_scale = W/PPM
co = bpy.data.objects.new("cam", cd); sc.collection.objects.link(co); co.location = (-2/PPM + (W/2)/PPM, 0, 3.0)
sc.camera = co

sc.render.engine = 'CYCLES'; cy = sc.cycles; cy.device = 'CPU'; cy.samples = 96; cy.use_denoising = True
cy.max_bounces = 4
sc.render.threads_mode = 'FIXED'; sc.render.threads = 6
sc.render.resolution_x = W; sc.render.resolution_y = H; sc.render.resolution_percentage = 100
sc.render.film_transparent = True; sc.render.filter_size = 1.0
sc.view_settings.view_transform = 'Standard'
sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'; sc.render.image_settings.color_depth = '8'
sc.render.filepath = OUT
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); bg.inputs["Color"].default_value = (0.8, 0.8, 0.85, 1); bg.inputs["Strength"].default_value = 0.08
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "cue.blend"))
t0 = time.time(); bpy.ops.render.render(write_still=True); print("RENDER_SECONDS", round(time.time()-t0, 1))
