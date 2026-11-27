import bpy, bmesh, sys, os, math, json
from mathutils import Vector
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import tex3d
ROOT = os.path.dirname(os.path.dirname(HERE))
_av = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
PROFILE_ID = _av[_av.index("--profile")+1] if "--profile" in _av else "pool9"
PROF = json.load(open(os.path.join(ROOT, "data", "tables.json"), encoding="utf-8"))[PROFILE_ID]
SNK = PROFILE_ID.startswith("snooker")
OUT = os.path.join(ROOT, "art", "3d", "table_snooker.glb" if SNK else "table.glb")
SUF = "_snooker" if SNK else ""
HX, HY, BALL_R = PROF["HX"], PROF["HY"], PROF["R"]
ZK = BALL_R / 0.028575            # bant/cep yuksekligi top boyuna gore olceklenir
if SNK:   # cuha rengi, cuha normal gucu, dis ahsap payi, cuha payi, kose yaricapi
    CLOTH_HEX, CLOTH_NRM, OUT_PAD, CLOTH_PAD, RAIL_R = "#2a8a4a", 0.6, 0.20, 0.18, 0.06
    R_CORNER, R_MID = 0.050, 0.051
else:
    CLOTH_HEX, CLOTH_NRM, OUT_PAD, CLOTH_PAD, RAIL_R = "#1f7a4a", 0.6, 0.16, 0.135, 0.05
    R_CORNER, R_MID = 0.057, 0.053

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

# ---------- materials ----------
def mat(name, base=(1,1,1,1), metal=0, rough=0.5, tex=None, nrm=None, coat=0, coat_r=0.1, nstr=0.6):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = base
    b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough
    if coat:
        b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = coat_r
    if tex:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = tex
        nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    if nrm:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = nrm
        nm = nt.nodes.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value = nstr
        nt.links.new(t.outputs['Color'], nm.inputs['Color']); nt.links.new(nm.outputs['Normal'], b.inputs['Normal'])
    return m

alb, nrm = tex3d.cloth_textures(base=CLOTH_HEX, suffix=SUF, cells=56 if SNK else 48)
wood = tex3d.wood_texture("wood_mahogany"+SUF, "#2a0f06", "#5a2410")
leat = tex3d.leather_texture(suffix=SUF)
M_cloth = mat("Cloth", tex=alb, nrm=nrm, rough=0.95, nstr=CLOTH_NRM)
M_wood = mat("WoodMahogany", tex=wood, rough=0.28, coat=1.0, coat_r=0.04)
M_leather = mat("LeatherLiner", tex=leat, rough=0.8)
net_alb, net_nrm = tex3d.net_texture(suffix=SUF)
M_net = mat("PocketNet", tex=net_alb, nrm=net_nrm, rough=0.9)
M_net.use_backface_culling = False
# vertex colour (baked depth darkening) x texture, exported as COLOR_0
_nt = M_net.node_tree
_bsdf = next(n for n in _nt.nodes if n.type == 'BSDF_PRINCIPLED')
_timg = next(n for n in _nt.nodes if n.type == 'TEX_IMAGE' and n.image == net_alb)
_va = _nt.nodes.new('ShaderNodeVertexColor'); _va.layer_name = "Col"
_mx = _nt.nodes.new('ShaderNodeMix'); _mx.data_type = 'RGBA'; _mx.blend_type = 'MULTIPLY'; _mx.inputs['Factor'].default_value = 1.0
_nt.links.new(_timg.outputs['Color'], _mx.inputs['A']); _nt.links.new(_va.outputs['Color'], _mx.inputs['B'])
_nt.links.new(_mx.outputs['Result'], _bsdf.inputs['Base Color'])
M_jaw = mat("ClothJaw", tex=tex3d.darken(alb, "cloth_albedo_jaw"+SUF, 0.78), nrm=nrm, rough=0.95, nstr=CLOTH_NRM)
M_chrome = mat("ChromeWorn", base=(0.48,0.47,0.46,1), metal=1.0, rough=0.42)
M_cap = mat("LeatherCap", base=(0.075,0.045,0.03,1), rough=0.7)
M_brass = mat("BrassAged", base=(0.50,0.37,0.18,1), metal=1.0, rough=0.5)
M_pearl = mat("MotherOfPearl", base=(0.93,0.91,0.85,1), rough=0.15, coat=0.6, coat_r=0.05)

# ---------- helpers ----------
def new_obj(name, bm, material):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o)
    me.materials.append(material); return o

def prism_bm(poly, z0, z1):
    bm = bmesh.new()
    area = sum(poly[i][0]*poly[(i+1)%len(poly)][1]-poly[(i+1)%len(poly)][0]*poly[i][1] for i in range(len(poly)))
    if area < 0: poly = poly[::-1]
    lo = [bm.verts.new((x, y, z0)) for x, y in poly]; hi = [bm.verts.new((x, y, z1)) for x, y in poly]
    bm.faces.new(hi); bm.faces.new(lo[::-1])
    n = len(poly)
    for i in range(n):
        j = (i+1) % n; bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return bm

def rrect(hx, hy, r, seg=8):
    pts = []
    for cx, cy, a0 in ((hx-r, hy-r, 0), (-hx+r, hy-r, 90), (-hx+r, -hy+r, 180), (hx-r, -hy+r, 270)):
        for k in range(seg+1):
            a = math.radians(a0 + 90*k/seg); pts.append((cx + r*math.cos(a), cy + r*math.sin(a)))
    return pts

def circle(c, r, n=48): return [(c[0]+r*math.cos(2*math.pi*i/n), c[1]+r*math.sin(2*math.pi*i/n)) for i in range(n)]

def boolean(obj, cutter, op='DIFFERENCE', delete=True):
    m = obj.modifiers.new('b', 'BOOLEAN'); m.operation = op; m.object = cutter; m.solver = 'EXACT'
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects: o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=m.name)
    if delete: bpy.data.objects.remove(cutter, do_unlink=True)

def join(objs, name):
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = name; o.data.name = name; return o

def box_uv(o, scale):
    me = o.data; uv = me.uv_layers.new(name="UVMap") if not me.uv_layers else me.uv_layers[0]
    for poly in me.polygons:
        n = poly.normal; ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            p = me.vertices[me.loops[li].vertex_index].co
            if ax == 2: u, v = p.x, p.y
            elif ax == 1: u, v = p.x, p.z
            else: u, v = p.y, p.z
            uv.data[li].uv = (u/scale, v/scale)

def smooth(o, ang=35):
    for q in bpy.context.selected_objects: q.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active = o
    try: bpy.ops.object.shade_smooth_by_angle(angle=math.radians(ang))
    except Exception: bpy.ops.object.shade_smooth()

# ---------- pocket layout: data/tables.json (sim ile birebir) ----------
def T(p): return (p[0], p[1])           # sim (x,y) -> blender (x,y): masa simetrik, isaret farki yok
pockets = []
for i, (mo, pk) in enumerate(zip(PROF["mouths"], PROF["pockets"])):
    kind = 'corner' if i < 4 else 'mid'
    pockets.append(dict(c=(pk[0], pk[1]), r=R_CORNER if kind == 'corner' else R_MID, funnel=[T(q) for q in mo], kind=kind))
# bant zinciri: segmentler - cep arka duvarlari, uc uca baglanmis cizgiler
def _k(p): return (round(p[0], 5), round(p[1], 5))
_back = set()
for mo in PROF["mouths"]:
    n = len(mo); _back.add(frozenset((_k(mo[n//2-1]), _k(mo[n//2]))))
_segs = [(tuple(a_), tuple(b_)) for a_, b_ in PROF["segments"] if frozenset((_k(a_), _k(b_))) not in _back]
chains = []
while _segs:
    f0 = _segs.pop(); ch = [f0[0], f0[1]]
    grew = True
    while grew:
        grew = False
        for sg in list(_segs):
            if _k(sg[0]) == _k(ch[-1]): ch.append(sg[1])
            elif _k(sg[1]) == _k(ch[-1]): ch.append(sg[0])
            elif _k(sg[1]) == _k(ch[0]): ch.insert(0, sg[0])
            elif _k(sg[0]) == _k(ch[0]): ch.insert(0, sg[1])
            else: continue
            _segs.remove(sg); grew = True
    chains.append(ch)

# ---------- Cloth ----------
CX, CY = HX+CLOTH_PAD, HY+CLOTH_PAD
bm = prism_bm([(-CX,-CY),(CX,-CY),(CX,CY),(-CX,CY)], -0.004, 0.0)
cloth = new_obj("Cloth", bm, M_cloth)
cyl = [new_obj("c", prism_bm(circle(p['c'], p['r']), -0.3, 0.3), M_cloth) for p in pockets]
boolean(cloth, join(cyl, "cc"))
box_uv(cloth, 0.12)

# ---------- Cushions ----------
PROFILE = [(0.008,0),(0.001,0.030*ZK),(0.0,0.034*ZK),(0.003,0.036*ZK),(0.05,0.0445*ZK),(0.05,0)]
def loft(points, hint):
    pts = [Vector(p) for p in points]
    segs = [(pts[i+1]-pts[i]) for i in range(len(pts)-1)]
    k = max(range(len(segs)), key=lambda i: segs[i].length)
    ln = Vector((-segs[k].y, segs[k].x)).normalized()
    if ln.dot(Vector(hint)) < 0: pts = pts[::-1]; segs = [(pts[i+1]-pts[i]) for i in range(len(pts)-1)]
    kmax = max(range(len(segs)), key=lambda i: segs[i].length)
    nrm_ = [Vector((-s.y, s.x)).normalized() for s in segs]
    bm = bmesh.new(); st = []
    for i, p in enumerate(pts):
        dlim = 1e9
        if i == 0: m, s = nrm_[0], 1
        elif i == len(pts)-1: m, s = nrm_[-1], 1
        else:
            m = (nrm_[i-1]+nrm_[i]).normalized(); s = 1/m.dot(nrm_[i-1])
            if segs[i-1].cross(segs[i]) > 0:   # ic bukey: kisa yay segmentlerinde ofset kendini keser -> mesafeyi sinirla
                tn = math.sqrt(max(s*s-1, 1e-9))
                dlim = 0.45*min(segs[i-1].length, segs[i].length)/tn
        st.append([bm.verts.new((p.x+m.x*min(d, dlim)*s, p.y+m.y*min(d, dlim)*s, h)) for d, h in PROFILE])
    n = len(PROFILE)
    for i in range(len(st)-1):
        for k in range(n):
            f = bm.faces.new((st[i][k], st[i][(k+1)%n], st[i+1][(k+1)%n], st[i+1][k]))
            if i != kmax: f.material_index = 1   # cene (jaw/yay) segmentleri koyu; en uzun segment = bant burnu
    bm.faces.new(st[0][::-1]).material_index = 1; bm.faces.new(st[-1]).material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return bm

def cu_obj(bm):
    o = new_obj("cu", bm, M_cloth); o.data.materials.append(M_jaw); return o
cush = []
for ch in chains:
    pp = [Vector(q) for q in ch]; sg = [(pp[i+1]-pp[i]) for i in range(len(pp)-1)]
    k = max(range(len(sg)), key=lambda i: sg[i].length); mid = (pp[k]+pp[k+1])/2
    hint = (math.copysign(1, mid.x), 0) if abs(sg[k].y) > abs(sg[k].x) else (0, math.copysign(1, mid.y))
    cush.append(cu_obj(loft(ch, hint)))
cushions = join(cush, "Cushions"); box_uv(cushions, 0.12); smooth(cushions, 40)

# ---------- Rails ----------
INNER = [(-HX-0.05,-HY-0.05),(HX+0.05,-HY-0.05),(HX+0.05,HY+0.05),(-HX-0.05,HY+0.05)]
OUTER = rrect(HX+OUT_PAD, HY+OUT_PAD, RAIL_R)
bm = prism_bm(OUTER, -0.15, 0.045*ZK)
rails = new_obj("Rails", bm, M_wood)
bev = rails.modifiers.new('bv', 'BEVEL'); bev.width = 0.018 if SNK else 0.014; bev.segments = 4; bev.limit_method = 'ANGLE'; bev.angle_limit = math.radians(30)
bpy.context.view_layer.objects.active = rails; bpy.ops.object.modifier_apply(modifier=bev.name)
boolean(rails, new_obj("o", prism_bm(INNER, -0.3, 0.3), M_wood))
boolean(rails, join([new_obj("c", prism_bm(circle(p['c'], p['r']), -0.3, 0.3), M_wood) for p in pockets], "cc"))
boolean(rails, join([new_obj("f", prism_bm(p['funnel'], -0.004, 0.3), M_wood) for p in pockets], "ff"))
box_uv(rails, 0.4); smooth(rails, 35)

# ---------- Pockets: liners + corner chrome plates ----------
DEPTH = 0.035          # deri astar: z 0.047 -> -DEPTH; altinda file torba
def revolve(prof, p, name, mat_):
    bm = bmesh.new()
    vs = [bm.verts.new((x, 0, z)) for x, z in prof]
    es = [bm.edges.new((vs[i], vs[(i+1)%len(vs)])) for i in range(len(vs))]
    bmesh.ops.spin(bm, geom=vs+es, angle=2*math.pi, steps=48, axis=(0,0,1), cent=(0,0,0))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(p['c'][0], p['c'][1], 0))
    o = new_obj(name, bm, mat_)
    me = o.data; uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            q = me.vertices[me.loops[li].vertex_index].co
            a = math.atan2(q.y-p['c'][1], q.x-p['c'][0])/(2*math.pi)
            uv.data[li].uv = (a % 1.0, (q.z+DEPTH)/0.082)
    return o
def liner(p):
    r = p['r']; ri, ro = r-0.005, r+0.0005
    return revolve([(ri,0.047*ZK),(ro,0.047*ZK),(ro,-DEPTH),(ri,-DEPTH)], p, "liner", M_leather)
def lip(p):   # deri dudak: cuha ile delik arasinda yuvarlak kenar
    rc, a, b, zc = p['r']-0.001, 0.0027, 0.0032, 0.0012
    prof = [(rc+a*math.cos(2*math.pi*k/10), zc+b*math.sin(2*math.pi*k/10)) for k in range(10)]
    return revolve(prof, p, "lip", M_leather)
# ---- file torba (revolve kase, dis kaymali) ----
CAM_BL = (0.0, 0.0734)     # kamera plan konumu (blender x,y; godot z = -y)
CAM_H = 3.73
BAG_BOTTOM = 0.115         # torba ic dibi: yukseklik -0.115
BAG_PROFILE = [(0.035,min(0.052, R_CORNER-0.005)),(0.042,0.0615),(0.052,0.0700),(0.066,0.0736),(0.082,0.0705),
               (0.094,0.0660),(0.104,0.0560),(0.111,0.0400),(0.115,0.0)]   # (derinlik d cuhadan asagi, ic yaricap)
NET_CELL = 0.028
def bag_shift(p, d):
    """d: cuha yuzeyinden derinlik (m). Ust halka (0.035) 0, dip (0.115) tam kayma; halkalar boyunca dogrusal.
    tam kayma = BAG_BOTTOM/CAM_H * (cep_merkezi - kamera_xy)"""
    t = (d - BAG_PROFILE[0][0]) / (BAG_PROFILE[-1][0] - BAG_PROFILE[0][0])
    k = BAG_BOTTOM / CAM_H
    return (t*k*(p['c'][0]-CAM_BL[0]), t*k*(p['c'][1]-CAM_BL[1]))
def net_bag(p, nsec=32):
    bm = bmesh.new(); col = bm.loops.layers.color.new("Col"); uvl = bm.loops.layers.uv.new("UVMap")
    rings = []; s_arc = 0.0
    for ri, (d, r) in enumerate(BAG_PROFILE):
        if ri: s_arc += math.hypot(d-BAG_PROFILE[ri-1][0], r-BAG_PROFILE[ri-1][1])
        sh = bag_shift(p, d)
        if r == 0: rings.append(([bm.verts.new((p['c'][0]+sh[0], p['c'][1]+sh[1], -d))], s_arc, 1)); continue
        n = max(3, round(2*math.pi*r/NET_CELL))
        vs = [bm.verts.new((p['c'][0]+sh[0]+r*math.cos(2*math.pi*i/nsec), p['c'][1]+sh[1]+r*math.sin(2*math.pi*i/nsec), -d)) for i in range(nsec)]
        rings.append((vs, s_arc, n))
    shade = lambda d: 1.0 - 0.40*(d-BAG_PROFILE[0][0])/(BAG_PROFILE[-1][0]-BAG_PROFILE[0][0])
    def setl(f, items):
        for lp, (u, v, d) in zip(f.loops, items):
            lp[uvl].uv = (u, v/NET_CELL); c = shade(d); lp[col] = (c, c, c, 1.0)
    for a in range(len(rings)-1):
        va, sa, na = rings[a]; vb, sb, nb = rings[a+1]; da, db = BAG_PROFILE[a][0], BAG_PROFILE[a+1][0]
        for i in range(nsec):
            j = (i+1) % nsec
            ua0, ua1 = na*i/nsec, na*(i+1)/nsec; ub0, ub1 = nb*i/nsec, nb*(i+1)/nsec
            if len(vb) == 1:
                f = bm.faces.new((va[i], va[j], vb[0])); setl(f, [(ua0,sa,da),(ua1,sa,da),((ua0+ua1)/2,sb,db)])
            else:
                f = bm.faces.new((va[i], va[j], vb[j], vb[i])); setl(f, [(ua0,sa,da),(ua1,sa,da),(ub1,sb,db),(ub0,sb,db)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z for f in bm.faces if f.calc_center_median().z < -0.1) < 0:   # ic yuz yukari baksin
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    return bm
playrect = [(-HX,-HY),(HX,-HY),(HX,HY),(-HX,HY)]
liners = []
for p in pockets:
    o = liner(p)
    boolean(o, new_obj("pr", prism_bm(playrect, 0.0, 0.3), M_leather))
    boolean(o, new_obj("fn", prism_bm(p['funnel'], 0.0, 0.3), M_leather))
    liners += [o, lip(p)]
plates = []
for p in pockets:
    if SNK:   # koyu deri cep kapagi + eskitilmis pirinc halka
        cr = 0.11 if p['kind'] == 'corner' else 0.085
        mt, z0, z1 = M_cap, 0.037*ZK, 0.0475*ZK
        pl = new_obj("plate", prism_bm(circle(p['c'], cr, 64), z0, z1), mt)
        rim = new_obj("rim", prism_bm(circle(p['c'], p['r']+0.008, 48), z1-0.001, z1+0.0012), M_brass)
        boolean(rim, new_obj("h", prism_bm(circle(p['c'], p['r']-0.001, 48), -0.3, 0.3), M_brass))
        boolean(rim, new_obj("f", prism_bm(p['funnel'], -0.3, 0.3), M_brass))
        boolean(rim, new_obj("i", prism_bm(INNER, -0.3, 0.3), M_brass))
        plates.append(rim)
        hr = p['r']-0.001
    else:
        if p['kind'] != 'corner': continue
        mt, z0, z1 = M_chrome, 0.040, 0.0485
        pl = new_obj("plate", prism_bm(circle(p['c'], 0.11, 64), z0, z1), mt)
        hr = p['r']-0.004
    boolean(pl, new_obj("o", prism_bm(OUTER, -0.3, 0.3), mt), 'INTERSECT')
    boolean(pl, new_obj("i", prism_bm(INNER, -0.3, 0.3), mt))
    boolean(pl, new_obj("h", prism_bm(circle(p['c'], hr, 48), -0.3, 0.3), mt))
    boolean(pl, new_obj("f", prism_bm(p['funnel'], -0.3, 0.3), mt))
    plates.append(pl)
pockets_obj = join(liners + plates, "Pockets"); smooth(pockets_obj, 40)
nets = join([new_obj("net", net_bag(p), M_net) for p in pockets], "PocketNets"); smooth(nets, 60)

# ---------- Diamonds ----------
def diamond(cx, cy, along_x=True):
    a, b = 0.0115, 0.0085
    if not along_x: a, b = b, a
    bm = bmesh.new(); z0, z1 = 0.0448, 0.0470
    base = [(cx+a,cy),(cx,cy+b),(cx-a,cy),(cx,cy-b)]
    top = [(cx+a*0.7,cy),(cx,cy+b*0.7),(cx-a*0.7,cy),(cx,cy-b*0.7)]
    lo = [bm.verts.new((x,y,z0)) for x,y in base]; hi = [bm.verts.new((x,y,z1)) for x,y in top]
    bm.faces.new(hi); bm.faces.new(lo[::-1])
    for i in range(4):
        j = (i+1)%4; bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return new_obj("d", bm, M_pearl)
dm = []
for sz in (() if SNK else (-1, 1)):
    for i in range(1, 8):
        if i == 4: continue
        dm.append(diamond(-1.27+i*0.3175, sz*0.74))
for sx in (() if SNK else (-1, 1)):
    for z in (-0.3175, 0, 0.3175): dm.append(diamond(sx*1.375, z, along_x=False))
if dm: diamonds = join(dm, "Diamonds")

# ---------- export ----------
for o in bpy.data.objects: o.select_set(True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "table_snooker.blend" if SNK else "table.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_apply=True,
                          export_image_format='AUTO', export_materials='EXPORT', export_vertex_color='MATERIAL')
print("EXPORTED", OUT)
