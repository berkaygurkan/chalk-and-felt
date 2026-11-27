import bpy, numpy as np, sys, json, os
bpy.ops.wm.read_factory_settings(use_empty=True)
def G(v): return (v.x, v.z, -v.y)   # blender -> godot axes
def load(path):
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=path)
    return {o.name.split('.')[0]: o for o in set(bpy.data.objects) - before if o.type == 'MESH'}
def pts(o):
    M = o.matrix_world
    return np.array([G(M @ v.co) for v in o.data.vertices])
def tris(o):
    me = o.data; me.calc_loop_triangles(); return len(me.loop_triangles)
_av = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
PROFILE = _av[_av.index("--profile")+1] if "--profile" in _av else "pool9"
if PROFILE != "pool9":
    ROOT = "C:/Users/pc/oyun/bilardo"
    P = json.load(open(os.path.join(ROOT, "data", "tables.json"), encoding="utf-8"))[PROFILE]
    t = load(os.path.join(ROOT, "art", "3d", "table_snooker.glb")); ok = True
    total = 0
    for n, o in sorted(t.items()):
        p = pts(o); total += tris(o); print("TABLE", n, "tris", tris(o), "min", p.min(0).round(4), "max", p.max(0).round(4))
    t8 = load(os.path.join(ROOT, "art", "3d", "table.glb")); ref = sum(tris(o) for o in t8.values())
    print("TRIS snooker", total, "8-ball", ref, "ratio", round(total/ref, 2), "(<= 2.0)"); ok &= total <= 2*ref
    c = pts(t['Cloth']); cy = c[:, 1].max(); print("cloth top y max", cy.round(5)); ok &= abs(cy) < 1e-3
    zk = P["R"]/0.028575
    cu = pts(t['Cushions']); nose = cu[np.abs(cu[:, 1]-0.034*zk) < 1e-4]
    segs = [(np.array(a_), np.array(b_)) for a_, b_ in P["segments"]]
    def dseg(q, a_, b_):
        ab = b_-a_; u = np.clip(((q-a_) @ ab)/(ab @ ab), 0, 1); return np.hypot(*(q-(a_+np.outer(u, ab))).T)
    q = np.stack([nose[:, 0], -nose[:, 2]], 1)      # godot z = -sim y (blender y); table symmetric
    dmin = np.min([dseg(q, a_, b_) for a_, b_ in segs], axis=0)
    print("nose pts", len(nose), "max dist to JSON segments (mm)", round(dmin.max()*1000, 3)); ok &= dmin.max() <= 1e-3
    # her bant (zincir) segmenti uc noktasi icin de bir burun noktasi var mi (kapsama)
    pts_json = np.array([p_ for sg in segs for p_ in sg]); miss = []
    for pj in pts_json:
        if any(np.array_equal(pj, pj2) for pj2 in miss): continue
        d = np.hypot(*(q-pj).T).min()
        if d > 1e-3: miss.append(pj)
    print("JSON segment endpoints without nose vertex within 1 mm:", len(miss), "(back-wall corners may be jaw-face only)")
    pk = pts(t['Pockets'])
    for cx, cy_, r in P["pockets"]:
        m = pk[(pk[:, 1] < -0.034) & (np.hypot(pk[:, 0]-cx, pk[:, 2]+cy_) < 0.07)]
        cen = np.array([m[:, 0].mean(), -m[:, 2].mean()]); err = np.hypot(*(cen-np.array([cx, cy_])))
        rad = np.hypot(m[:, 0]-cen[0], m[:, 2]+cen[1]).max()
        print("pocket", (cx, cy_), "centre err mm", round(err*1000, 3), "visible hole r", round(rad, 4), "catch r", r); ok &= err <= 1e-3 and rad > r
    print("VERIFY", PROFILE, "OK" if ok else "FAIL"); sys.exit(0)
t = load(r"C:\Users\pc\oyun\bilardo\art\3d\table.glb")
total = 0
for n, o in sorted(t.items()):
    p = pts(o); total += tris(o)
    print("TABLE", n, "tris", tris(o), "min", p.min(0).round(4), "max", p.max(0).round(4))
print("TABLE total tris", total)
c = pts(t['Cloth']); print("cloth top y max", c[:, 1].max().round(5))

cu = pts(t['Cushions'])
sel = cu[(cu[:, 1] > 0.0335) & (np.abs(cu[:, 0]) < 1.0)]; print("long-side nose |z| min", np.abs(sel[:, 2]).min().round(4), "nose y max", cu[:, 1].max().round(4))
sel = cu[(cu[:, 1] > 0.0335) & (np.abs(cu[:, 2]) < 0.56)]; print("short-side nose |x| min", np.abs(sel[:, 0]).min().round(4))
nt = pts(t['PocketNets']); CAM = np.array([0.0, 3.73, -0.0734]); TRI = 0
CORN = [(sx*1.30, sz*0.665, 0.057) for sx in (-1, 1) for sz in (-1, 1)]; MID = [(0.0, sz*0.675, 0.053) for sz in (-1, 1)]
print("PocketNets tris", tris(t['PocketNets']), "global y max", nt[:, 1].max().round(4), "(must be <= -0.035+eps)", "min", nt[:, 1].min().round(4), "(expect -0.115)")
ok = True
for cx, cz, hr in CORN + MID:
    # bu cebe ait noktalar: merkeze 0.2 m icinde (kayma dahil)
    q = nt[np.hypot(nt[:, 0]-cx, nt[:, 2]-cz) < 0.15]
    low = q[q[:, 1] < -0.1149]
    b = low.mean(0)
    # kamera isini: cam -> torba dibi, cuha duzleminde (y=0) deligin merkezine mi dusuyor?
    s = CAM[1] / (CAM[1] - b[1]); hit = CAM + s*(b - CAM)
    err = np.hypot(hit[0]-cx, hit[2]-cz)
    # dip bolgesi ic yaricap (z < -0.080): bag eksenine gore yatay yaricap ortalamasi ~ min >= 0.064
    mid = q[(np.abs(q[:, 1] + 0.082) < 0.0005)]
    rad = np.hypot(mid[:, 0]-mid[:, 0].mean(), mid[:, 2]-mid[:, 2].mean()).mean() if len(mid) else float('nan')
    # tasma: cuha ustune cikan nokta yok; oyun alani icinde (|x|<1.27,|z|<0.635) ve delik daire disinda kalan nokta (cuha altinda gizli) sayisi
    above = int((q[:, 1] > -0.0349).sum())
    inplay = q[(np.abs(q[:, 0]) < 1.27) & (np.abs(q[:, 2]) < 0.635)]
    outside_hole = inplay[np.hypot(inplay[:, 0]-cx, inplay[:, 2]-cz) > hr+0.001]
    print("bag", (cx, cz), "bottom y", b[1].round(4), "sight-ray miss (m)", err.round(5), "r@-0.082 (dip ring, >=0.064)", round(rad, 4), "pts above -0.035:", above, "pts in play-rect outside hole (hidden under cloth):", len(outside_hole), "max excess m", (np.hypot(outside_hole[:, 0]-cx, outside_hole[:, 2]-cz).max()-hr).round(4) if len(outside_hole) else 0)
    ok &= err < 0.002 and above == 0
print("BAG CHECK", "OK" if ok else "FAIL")
r = pts(t['Rails']); print("rails top y", r[:, 1].max().round(4), "min y", r[:, 1].min().round(3))
d = pts(t['Diamonds']); print("diamond centres sample x (long edge, z>0):", sorted(set(np.round(d[d[:, 2] > 0.5][:, 0].round(3)))) [:4], "...")
cq = load(r"C:\Users\pc\oyun\bilardo\art\3d\cue.glb"); tot = 0; allp = []
for n, o in cq.items(): tot += tris(o); allp.append(pts(o))
a = np.vstack(allp); print("CUE tris", tot, "x range", a[:, 0].min().round(5), a[:, 0].max().round(4))
tip = a[a[:, 0] < 0.002]; print("tip face radius", np.hypot(tip[:, 1], tip[:, 2]).max().round(4))
bt = a[a[:, 0] > 1.46]; print("butt radius", np.hypot(bt[:, 1], bt[:, 2]).max().round(4), "(expect 0.015)")
