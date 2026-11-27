# Blender 5.x headless: blender -b --python build_table.py -- green|blue [samples]
import bpy, bmesh, math, sys, os, time
import numpy as np

argv = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
variant = argv[0] if argv else "green"
samples = int(argv[1]) if len(argv) > 1 else 64
LIGHT_W = float(argv[2]) if len(argv) > 2 else 2500.0
SRC = r"C:\Users\pc\oyun\bilardo\art_src"; ART = r"C:\Users\pc\oyun\bilardo\art"
PPM = 716.0
CLOTH_HEX = {"green": "1f7a4a", "blue": "1f5f8f"}[variant]
OUT = os.path.join(ART, "table.png" if variant == "green" else "table_blue.png")
RAW = os.path.join(SRC, "_raw_%s.png" % variant)

def srgb2lin(c): return c/12.92 if c <= 0.04045 else ((c+0.055)/1.055)**2.4
def hexc(h, a=1.0):
    return (srgb2lin(int(h[0:2],16)/255), srgb2lin(int(h[2:4],16)/255), srgb2lin(int(h[4:6],16)/255), a)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def setin(node, name, val):
    if name in node.inputs:
        node.inputs[name].default_value = val

def new_mat(name):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m, nt, bsdf

def N(nt, t, **kw):
    n = nt.nodes.new(t)
    for k, v in kw.items(): setattr(n, k, v)
    return n

def gray(nt, socket):
    c = N(nt, "ShaderNodeCombineColor")
    for i in range(3): nt.links.new(socket, c.inputs[i])
    return c.outputs["Color"]

def mul_color(nt, a, b_sock=None, b_val=None):
    m = N(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    m.inputs["Factor"].default_value = 1.0
    if isinstance(a, tuple): m.inputs["A"].default_value = a
    else: nt.links.new(a, m.inputs["A"])
    if b_sock is not None: nt.links.new(b_sock, m.inputs["B"])
    else: m.inputs["B"].default_value = b_val
    return m.outputs["Result"]

# ---------- materials ----------
def cloth_mat(name, dark=1.0, gradient=False):
    m, nt, b = new_mat(name)
    geo = N(nt, "ShaderNodeNewGeometry")
    noise = N(nt, "ShaderNodeTexNoise"); noise.inputs["Scale"].default_value = 240; noise.inputs["Detail"].default_value = 2
    nt.links.new(geo.outputs["Position"], noise.inputs["Vector"])
    ramp = N(nt, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3; ramp.color_ramp.elements[0].color = (0.94,0.94,0.94,1)
    ramp.color_ramp.elements[1].position = 0.7; ramp.color_ramp.elements[1].color = (1.04,1.04,1.04,1)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    _t = (1.0, 0.92, 0.80); _h = hexc(CLOTH_HEX); col = mul_color(nt, (min(_h[0]/_t[0],1), min(_h[1]/_t[1],1), min(_h[2]/_t[2],1), 1), b_sock=ramp.outputs["Color"])
    # radial vignette from world position
    sep = N(nt, "ShaderNodeSeparateXYZ"); nt.links.new(geo.outputs["Position"], sep.inputs["Vector"])
    nx = N(nt, "ShaderNodeMath", operation="DIVIDE"); nt.links.new(sep.outputs["X"], nx.inputs[0]); nx.inputs[1].default_value = 1.2
    ny = N(nt, "ShaderNodeMath", operation="DIVIDE"); nt.links.new(sep.outputs["Y"], ny.inputs[0]); ny.inputs[1].default_value = 0.62
    nx2 = N(nt, "ShaderNodeMath", operation="MULTIPLY"); nt.links.new(nx.outputs[0], nx2.inputs[0]); nt.links.new(nx.outputs[0], nx2.inputs[1])
    ny2 = N(nt, "ShaderNodeMath", operation="MULTIPLY"); nt.links.new(ny.outputs[0], ny2.inputs[0]); nt.links.new(ny.outputs[0], ny2.inputs[1])
    r2 = N(nt, "ShaderNodeMath", operation="ADD"); nt.links.new(nx2.outputs[0], r2.inputs[0]); nt.links.new(ny2.outputs[0], r2.inputs[1])
    vig = N(nt, "ShaderNodeMapRange"); vig.inputs["From Min"].default_value = 0.0; vig.inputs["From Max"].default_value = 2.0
    vig.inputs["To Min"].default_value = 1.0; vig.inputs["To Max"].default_value = 0.76
    nt.links.new(r2.outputs[0], vig.inputs["Value"])
    col = mul_color(nt, col, b_sock=gray(nt, vig.outputs["Result"]))
    if gradient:
        tcn = N(nt, "ShaderNodeTexCoord")
        sepo = N(nt, "ShaderNodeSeparateXYZ"); nt.links.new(tcn.outputs["Object"], sepo.inputs["Vector"])
        mr = N(nt, "ShaderNodeMapRange"); mr.inputs["From Min"].default_value = 0.0; mr.inputs["From Max"].default_value = 0.042
        mr.inputs["To Min"].default_value = 1.0; mr.inputs["To Max"].default_value = 0.42
        nt.links.new(sepo.outputs["Y"], mr.inputs["Value"])
        col = mul_color(nt, col, b_sock=gray(nt, mr.outputs["Result"]))
    if gradient:
        ms = N(nt, "ShaderNodeMapRange"); ms.inputs["From Min"].default_value = 0.0; ms.inputs["From Max"].default_value = 0.003
        ms.inputs["To Min"].default_value = 0.6; ms.inputs["To Max"].default_value = 1.0
        nt.links.new(sepo.outputs["Y"], ms.inputs["Value"])
        col = mul_color(nt, col, b_sock=gray(nt, ms.outputs["Result"]))
    col = mul_color(nt, col, b_val=(dark, dark, dark, 1))
    nt.links.new(col, b.inputs["Base Color"])
    bump = N(nt, "ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.25; bump.inputs["Distance"].default_value = 0.0006
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = 0.92
    setin(b, "Sheen Weight", 0.15); setin(b, "Sheen Roughness", 0.5); setin(b, "Specular IOR Level", 0.15)
    return m

def wood_mat():
    m, nt, b = new_mat("wood")
    geo = N(nt, "ShaderNodeNewGeometry")
    mp = N(nt, "ShaderNodeMapping"); mp.inputs["Scale"].default_value = (6, 170, 1)
    nt.links.new(geo.outputs["Position"], mp.inputs["Vector"])
    n1 = N(nt, "ShaderNodeTexNoise"); n1.inputs["Scale"].default_value = 1.0; n1.inputs["Detail"].default_value = 6; n1.inputs["Roughness"].default_value = 0.6
    nt.links.new(mp.outputs["Vector"], n1.inputs["Vector"])
    mp2 = N(nt, "ShaderNodeMapping"); mp2.inputs["Scale"].default_value = (1, 14, 1)
    nt.links.new(geo.outputs["Position"], mp2.inputs["Vector"])
    wv = N(nt, "ShaderNodeTexWave", wave_type="BANDS", bands_direction="Y")
    wv.inputs["Scale"].default_value = 1.0; wv.inputs["Distortion"].default_value = 3.5; wv.inputs["Detail"].default_value = 3
    wv.inputs["Detail Scale"].default_value = 2.0
    nt.links.new(mp2.outputs["Vector"], wv.inputs["Vector"])
    wvs = N(nt, "ShaderNodeMath", operation="MULTIPLY"); wvs.inputs[1].default_value = 0.4; nt.links.new(wv.outputs["Fac"], wvs.inputs[0])
    mx = N(nt, "ShaderNodeMath", operation="ADD"); nt.links.new(wvs.outputs[0], mx.inputs[0]); nt.links.new(n1.outputs["Fac"], mx.inputs[1])
    ramp = N(nt, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.4; ramp.color_ramp.elements[0].color = hexc("2a1109")
    ramp.color_ramp.elements[1].position = 1.0; ramp.color_ramp.elements[1].color = hexc("4a2310")
    nt.links.new(mx.outputs[0], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    bump = N(nt, "ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.08; bump.inputs["Distance"].default_value = 0.0004
    nt.links.new(n1.outputs["Fac"], bump.inputs["Height"]); nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = 0.22
    setin(b, "Coat Weight", 0.8); setin(b, "Coat Roughness", 0.08)
    return m

def simple_mat(name, hexcol, rough, metal=0.0, coat=0.0):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = hexc(hexcol); b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal; setin(b, "Coat Weight", coat); setin(b, "Specular IOR Level", 0.25)
    return m

def pearl_mat():
    m, nt, b = new_mat("pearl")
    b.inputs["Base Color"].default_value = hexc("f2ead8"); b.inputs["Roughness"].default_value = 0.25
    setin(b, "Coat Weight", 0.6); setin(b, "Coat Roughness", 0.05)
    return m

def hole_mat():
    m, nt, b = new_mat("hole")
    tc = N(nt, "ShaderNodeTexCoord")
    sep = N(nt, "ShaderNodeSeparateXYZ"); nt.links.new(tc.outputs["Object"], sep.inputs["Vector"])
    x2 = N(nt, "ShaderNodeMath", operation="MULTIPLY"); nt.links.new(sep.outputs["X"], x2.inputs[0]); nt.links.new(sep.outputs["X"], x2.inputs[1])
    y2 = N(nt, "ShaderNodeMath", operation="MULTIPLY"); nt.links.new(sep.outputs["Y"], y2.inputs[0]); nt.links.new(sep.outputs["Y"], y2.inputs[1])
    s = N(nt, "ShaderNodeMath", operation="ADD"); nt.links.new(x2.outputs[0], s.inputs[0]); nt.links.new(y2.outputs[0], s.inputs[1])
    r = N(nt, "ShaderNodeMath", operation="SQRT"); nt.links.new(s.outputs[0], r.inputs[0])
    ramp = N(nt, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0; ramp.color_ramp.elements[0].color = hexc("050403")
    ramp.color_ramp.elements[1].position = 0.058; ramp.color_ramp.elements[1].color = hexc("0e0a08")
    e = ramp.color_ramp.elements.new(0.03); e.color = hexc("050403")
    nt.links.new(r.outputs[0], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 1.0; setin(b, "Specular IOR Level", 0.0)
    return m

def line_mat():
    m, nt, b = new_mat("line")
    b.inputs["Base Color"].default_value = (1, 1, 1, 1); b.inputs["Roughness"].default_value = 1.0
    b.inputs["Alpha"].default_value = 0.05
    return m

M_wood = wood_mat()
M_cloth = cloth_mat("cloth")
M_cushion = cloth_mat("cushion", 1.0, gradient=True)
M_mouth = cloth_mat("mouth", 0.85)
M_leather = simple_mat("leather", "0d0908", 0.8)
M_jaw = simple_mat("jaw", "070504", 0.6)
M_rubber = simple_mat("rubber", "20150f", 0.5)
M_pearl = pearl_mat()
M_hole = hole_mat()
M_line = line_mat()

# ---------- geometry helpers ----------
def mk_obj(name, bm, mat, loc=(0, 0, 0), rot=0.0, smooth=False):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
    ob.location = loc; ob.rotation_euler[2] = rot
    ob.data.materials.append(mat)
    for p in me.polygons: p.use_smooth = smooth
    return ob

def prism(pts, z0, z1):
    bm = bmesh.new()
    vb = [bm.verts.new((x, y, z0)) for x, y in pts]
    f = bm.faces.new(vb)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    vs = [v for v in r["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=vs, vec=(0, 0, z1 - z0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm

def add_bevel(ob, w, seg=3):
    md = ob.modifiers.new("bev", "BEVEL"); md.width = w; md.segments = seg
    md.limit_method = 'ANGLE'
    for p in ob.data.polygons: p.use_smooth = True

def rrect(hx, hy, rad, seg=14):
    pts = []
    for cx, cy, a0 in ((hx-rad, hy-rad, 0), (-hx+rad, hy-rad, 90), (-hx+rad, -hy+rad, 180), (hx-rad, -hy+rad, 270)):
        for i in range(seg+1):
            a = math.radians(a0 + 90*i/seg)
            pts.append((cx + rad*math.cos(a), cy + rad*math.sin(a)))
    return pts

def disc(r, seg=96):
    return [(r*math.cos(2*math.pi*i/seg), r*math.sin(2*math.pi*i/seg)) for i in range(seg)]

Z_WOOD, Z_CLOTH, Z_CUSH = 0.03, 0.034, 0.042
HX, HY = 1.12, 0.56
CUSH = 0.042

# wood slab
ob = mk_obj("wood", prism(rrect(1.237, 0.677, 0.05), -0.05, Z_WOOD), M_wood)
add_bevel(ob, 0.007, 3)
# cloth bed
mk_obj("cloth", prism([(-HX, -HY), (HX, -HY), (HX, HY), (-HX, HY)], Z_WOOD, Z_CLOTH), M_cloth)

# cushions (local frame: nose y=0, outward +y)
def rail(name, a0n, a1n, a0o, a1o, loc, rot):
    ob = mk_obj(name, prism([(a0n, 0), (a1n, 0), (a1o, CUSH), (a0o, CUSH)], 0.0, Z_CUSH - Z_WOOD),
                M_cushion, loc=(loc[0], loc[1], Z_WOOD), rot=rot)
    add_bevel(ob, 0.0035, 2)
# long rails split at middle pocket: nose 0.064..1.035, outer 0.055..1.063
for ys, rot in ((HY, 0.0), (-HY, math.pi)):
    rail("rail_A%d" % rot, 0.064, 1.035, 0.055, 1.063, (0, ys), rot)
    rail("rail_B%d" % rot, -1.035, -0.064, -1.063, -0.055, (0, ys), rot)
rail("rail_r", -0.475, 0.475, -0.503, 0.503, (HX, 0), -math.pi/2)
rail("rail_l", -0.475, 0.475, -0.503, 0.503, (-HX, 0), math.pi/2)

# mouth cloth polygons, jaws, collars, holes, rims
def strip(p0, p1, w=0.009, z0=0.040, z1=0.047):
    dx, dy = p1[0]-p0[0], p1[1]-p0[1]; L = math.hypot(dx, dy); nx, ny = -dy/L*w/2, dx/L*w/2
    pts = [(p0[0]+nx, p0[1]+ny), (p1[0]+nx, p1[1]+ny), (p1[0]-nx, p1[1]-ny), (p0[0]-nx, p0[1]-ny)]
    return prism(pts, z0, z1)

def torus(name, loc, major, minor, mat):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=96, minor_segments=12, location=loc)
    o = bpy.context.active_object; o.name = name; o.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    return o

def pocket(cx, cy, r_hole, r_collar):
    mk_obj("collar", prism(disc(r_collar), 0.040, 0.044), M_leather, loc=(cx, cy, 0))
    mk_obj("hole", prism(disc(r_hole), 0.044, 0.046), M_hole, loc=(cx, cy, 0))
    torus("cap", (cx, cy, 0.0455), r_hole + 0.0040, 0.0045, M_rubber)

for sx in (-1, 1):
    for sy in (-1, 1):
        A = (sx*1.035, sy*0.56); A1 = (sx*1.063, sy*0.602); P = (sx*1.162, sy*0.602)
        B1 = (sx*1.162, sy*0.503); B = (sx*1.12, sy*0.475); Nn = (sx*1.12, sy*0.56)
        mk_obj("mouth", prism([A, A1, P, B1, B, Nn][::1 if sx*sy > 0 else -1], Z_WOOD, Z_CLOTH + 0.0004), M_mouth)
        pocket(sx*1.15, sy*0.59, 0.058, 0.0665)
for sy in (-1, 1):
    mk_obj("mouth", prism([(-0.064, sy*0.56), (-0.055, sy*0.602), (0.055, sy*0.602), (0.064, sy*0.56)][::1 if sy < 0 else -1], Z_WOOD, Z_CLOTH + 0.0004), M_mouth)
    pocket(0, sy*0.60, 0.053, 0.061)

# diamonds
def diamond(x, y, along_x):
    L, W = 0.0125, 0.0095
    pts = [(-L, 0), (0, -W), (L, 0), (0, W)] if along_x else [(0, -L), (W, 0), (0, L), (-W, 0)]
    o = mk_obj("diamond", prism(pts, Z_WOOD, Z_WOOD + 0.0045), M_pearl, loc=(x, y, 0))
    add_bevel(o, 0.0016, 2)
for i in range(1, 8):
    if i == 4: continue
    x = -1.12 + 0.28*i
    diamond(x, 0.6395, True); diamond(x, -0.6395, True)
for y in (-0.28, 0.0, 0.28):
    diamond(1.1995, y, False); diamond(-1.1995, y, False)

# faint head string + spots
for x in (-0.56, 0.56):
    mk_obj("spot", prism(disc(0.0065, 32), Z_CLOTH+0.0002, Z_CLOTH+0.0004), M_line, loc=(x, 0, 0))

# ---------- light, camera, render ----------
ld = bpy.data.lights.new("lamp", "AREA"); ld.shape = 'RECTANGLE'; ld.size = 1.3; ld.size_y = 0.8
ld.energy = LIGHT_W; TINT = (1.0, 0.92, 0.80); ld.color = TINT
lo = bpy.data.objects.new("lamp", ld); sc.collection.objects.link(lo); lo.location = (0, 0.067, 5.0)
ld2 = bpy.data.lights.new("lamp2", "AREA"); ld2.shape = "RECTANGLE"; ld2.size = 3.4; ld2.size_y = 2.2; ld2.energy = LIGHT_W*0.35; ld2.color = TINT
lo2 = bpy.data.objects.new("lamp2", ld2); sc.collection.objects.link(lo2); lo2.location = (0, 0.067, 6.0)
try: lo2.visible_camera = False
except Exception: pass
try: lo.visible_camera = False
except Exception: pass

# glints: small upper-left lamp (cap highlights) + strip lamps along rails (polish band)
def area(name, loc, sx_, sy_, watt, rot=(0, 0, 0)):
    d = bpy.data.lights.new(name, "AREA"); d.shape = 'RECTANGLE'; d.size = sx_; d.size_y = sy_; d.energy = watt; d.color = TINT
    o = bpy.data.objects.new(name, d); sc.collection.objects.link(o); o.location = loc; o.rotation_euler = rot
    try: o.visible_camera = False
    except Exception: pass
area("glint", (-2.2, 2.2, 3.0), 0.3, 0.3, 25.0, (math.radians(35), math.radians(-35), 0))
STRIP = float(argv[3]) if len(argv) > 3 else 40.0
for ys in (0.64, -0.64): area("stripL%s" % ys, (0, ys + 0.067*0, 2.0), 2.2, 0.07, STRIP)
for xs in (1.2, -1.2): area("stripS%s" % xs, (xs, 0.067, 2.0), 0.07, 1.2, STRIP)
cd = bpy.data.cameras.new("cam"); cd.type = 'ORTHO'; cd.ortho_scale = 1920/PPM; cd.clip_start = 0.1; cd.clip_end = 50
co = bpy.data.objects.new("cam", cd); sc.collection.objects.link(co); co.location = (0, 48/PPM, 8.0)
sc.camera = co

sc.render.engine = 'CYCLES'
cy = sc.cycles; cy.device = 'CPU'; cy.samples = samples; cy.use_denoising = True
try: cy.denoiser = 'OPENIMAGEDENOISE'
except Exception: pass
cy.max_bounces = 4; cy.glossy_bounces = 3
sc.render.threads_mode = 'FIXED'; sc.render.threads = 6
sc.render.resolution_x = 1920; sc.render.resolution_y = 1080; sc.render.resolution_percentage = 100
sc.render.film_transparent = True
sc.render.filter_size = 1.0
sc.view_settings.view_transform = 'Standard'; sc.view_settings.look = 'None'
sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGBA'; sc.render.image_settings.color_depth = '8'
sc.render.filepath = RAW
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.8, 0.7, 0.6, 1); bg.inputs["Strength"].default_value = 0.02

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "table_%s.blend" % variant))
t0 = time.time()
bpy.ops.render.render(write_still=True)
print("RENDER_SECONDS", round(time.time()-t0, 1))

# ---------- post: soft shadow in transparent layer ----------
def load_raw(path):
    im = bpy.data.images.load(path)
    im.colorspace_settings.name = 'Non-Color'
    try: im.alpha_mode = 'STRAIGHT'
    except Exception: pass
    w_, h_ = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h_, w_, 4)[::-1]
    return a

def save_raw(a, path):
    h_, w_ = a.shape[:2]
    im = bpy.data.images.new("o_" + os.path.basename(path), w_, h_, alpha=True)
    im.colorspace_settings.name = 'Non-Color'
    im.alpha_mode = 'STRAIGHT'
    im.pixels.foreach_set(np.ascontiguousarray(a[::-1]).ravel())
    im.filepath_raw = path; im.file_format = 'PNG'
    sc2 = bpy.context.scene
    im.save()

def box(a, r, axis):
    k = 2*r+1
    pad = [(0, 0)]*a.ndim; pad[axis] = (r+1, r)
    p = np.pad(a, pad, mode='constant')
    c = np.cumsum(p, axis=axis, dtype=np.float64)
    sl_hi = [slice(None)]*a.ndim; sl_lo = [slice(None)]*a.ndim
    sl_hi[axis] = slice(k, k + a.shape[axis]); sl_lo[axis] = slice(0, a.shape[axis])
    return ((c[tuple(sl_hi)] - c[tuple(sl_lo)]) / k).astype(np.float32)

img = load_raw(RAW)
alpha = img[..., 3]
sh = np.zeros_like(alpha)
dy = 16
sh[dy:] = alpha[:-dy]
for _ in range(3):
    sh = box(sh, 14, 0); sh = box(sh, 14, 1)
sh = np.clip(sh * 0.62, 0, 1)
oa = alpha + sh * (1 - alpha)
rgb = img[..., :3]
out_rgb = np.where(oa[..., None] > 1e-5, rgb * alpha[..., None] / np.maximum(oa[..., None], 1e-5), 0)
out = np.concatenate([out_rgb, oa[..., None]], axis=-1)
save_raw(out, OUT)
print("WROTE", OUT)

# ---------- debug overlay + small preview (green only) ----------
if variant == "green":
    o = out.copy()
    def px(X, Y): return 960 + PPM*X, 588 + PPM*Y
    red = np.array([1, 0, 0, 1], dtype=np.float32)
    x0, y0 = px(-1.12, -0.56); x1, y1 = px(1.12, 0.56)
    xi0, xi1, yi0, yi1 = int(round(x0)), int(round(x1)), int(round(y0)), int(round(y1))
    o[yi0, xi0:xi1+1] = red; o[yi1, xi0:xi1+1] = red; o[yi0:yi1+1, xi0] = red; o[yi0:yi1+1, xi1] = red
    centers = [(sx*1.15, sy*0.59) for sx in (-1, 1) for sy in (-1, 1)] + [(0, -0.60), (0, 0.60)]
    for X, Y in centers:
        cx, cy_ = px(X, Y); cx = int(round(cx)); cy_ = int(round(cy_))
        o[cy_, cx-8:cx+9] = red; o[cy_-8:cy_+9, cx] = red
    save_raw(o, os.path.join(ART, "_debug_overlay.png"))
    # preview 800x450 on dark bg, opaque
    bgc = np.array([0.0, 0.0, 0.0], dtype=np.float32)
    bgc[:] = [0x12/255, 0x0e/255, 0x0b/255]
    comp = out[..., :3]*out[..., 3:4] + bgc*(1-out[..., 3:4])
    pv = np.concatenate([comp, np.ones_like(comp[..., :1])], axis=-1)
    save_raw(pv, os.path.join(SRC, "_full_opaque.png"))
    im = bpy.data.images.load(os.path.join(SRC, "_full_opaque.png")); im.colorspace_settings.name = 'Non-Color'
    im.scale(800, 450); im.filepath_raw = os.path.join(SRC, "_preview_800.png"); im.file_format = 'PNG'; im.save()
    # nose-line luminance profiles
    lum = out[..., :3].mean(axis=-1)
    print("ROW588 x150..176:", [round(float(v), 3) for v in lum[588, 150:177]])
    print("COL960 y179..205:", [round(float(v), 3) for v in lum[179:206, 960]])
    print("center px", out[588, 960], "mid-cloth px", out[400, 700])
