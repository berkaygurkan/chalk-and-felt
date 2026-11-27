import bpy, bmesh, sys, os, math
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import tex3d
OUT = r"C:\Users\pc\oyun\bilardo\art\3d\cue.glb"
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

def mat(name, base, metal=0, rough=0.5, tex=None, coat=0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = base; b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough
    if coat: b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = 0.05
    if tex:
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = tex; nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    return m

maple = tex3d.wood_texture("cue_maple", "#c9a46a", "#f0dcae", N=512, rings=10, seed=5)
rose = tex3d.wood_texture("cue_rosewood", "#1c0b06", "#4a2412", N=512, rings=12, seed=9)
M = dict(
    tip=mat("TipLeather", (0.32, 0.20, 0.12, 1), rough=0.8),
    chalk=mat("BlueChalk", (0.10, 0.28, 0.80, 1), rough=0.95),
    ferrule=mat("FerruleWhite", (0.93, 0.92, 0.88, 1), rough=0.35, coat=0.5),
    maple=mat("Maple", (1, 1, 1, 1), rough=0.3, tex=maple, coat=1.0),
    rose=mat("Rosewood", (1, 1, 1, 1), rough=0.3, tex=rose, coat=1.0),
    wrap=mat("LinenWrap", (0.035, 0.035, 0.04, 1), rough=0.95),
    steel=mat("SteelCollar", (0.75, 0.76, 0.78, 1), metal=1, rough=0.25),
    brass=mat("Brass", (0.80, 0.62, 0.25, 1), metal=1, rough=0.3),
    pearl=mat("Pearl", (0.93, 0.91, 0.85, 1), rough=0.15, coat=0.6),
    rubber=mat("Rubber", (0.02, 0.02, 0.02, 1), rough=0.9),
)

def lathe(name, prof, material, uvscale=0.5, seg=48):
    """prof: list of (x, r) along the cue axis. Closed shape revolved about X."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, r, 0)) for x, r in prof]
    es = [bm.edges.new((vs[i], vs[(i+1) % len(vs)])) for i in range(len(vs))]
    bmesh.ops.spin(bm, geom=vs+es, angle=2*math.pi, steps=seg, axis=(1, 0, 0), cent=(0, 0, 0))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); me.materials.append(material)
    uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            q = me.vertices[me.loops[li].vertex_index].co
            a = math.atan2(q.z, q.y)/(2*math.pi)
            uv.data[li].uv = (q.x/uvscale, a % 1.0)
    for p in me.polygons: p.use_smooth = True
    return o

def tube(name, x0, x1, r0, r1, material, **kw):
    # solid tube with caps; r0 at x0, r1 at x1 (outer surface only, capped by axis points)
    prof = [(x0, 0.0), (x0, r0), (x1, r1), (x1, 0.0)]
    return lathe(name, prof, material, **kw)

def radius(x):  # overall taper of the cue body
    if x < 0.034: return 0.0065
    if x < 0.80: return 0.0065 + (0.0108-0.0065)*((x-0.034)/(0.80-0.034))**1.3
    return 0.0108 + (0.0150-0.0108)*((x-0.80)/(1.47-0.80))

# tip: leather dome, blue chalk cap on the face
tip = lathe("Tip", [(0.0004, 0.0), (0.0012, 0.0035), (0.0026, 0.0055), (0.0052, 0.0064), (0.0105, 0.0065), (0.0105, 0.0)], M["tip"])
chalk = lathe("Chalk", [(0.0, 0.0), (0.0008, 0.0035), (0.0022, 0.0055), (0.0034, 0.0060), (0.0034, 0.0)], M["chalk"])
ferrule = tube("Ferrule", 0.0105, 0.0345, 0.0065, 0.0066, M['ferrule'])
shaft = lathe("Shaft", [(0.0345, 0.0), (0.0345, 0.0066)] + [(0.0345+i*(0.735-0.0345)/24, radius(0.0345+i*(0.735-0.0345)/24)) for i in range(1, 25)] + [(0.735, 0.0)], M['maple'], uvscale=0.4)
collar = tube("JointCollar", 0.735, 0.7455, 0.0116, 0.0116, M['steel'])
butt_prof = [(0.7455, 0.0)] + [(0.7455+i*(1.44-0.7455)/30, radius(0.7455+i*(1.44-0.7455)/30)) for i in range(0, 31)] + [(1.44, 0.0)]
butt = lathe("Butt", butt_prof, M['rose'], uvscale=0.4)
wrap = lathe("Wrap", [(0.86, 0.0), (0.86, radius(0.86)+0.0006), (1.10, radius(1.10)+0.0006), (1.10, 0.0)], M['wrap'], uvscale=0.05)
ring1 = tube("BrassRing", 0.855, 0.862, 0.0, 0.0, M['brass'])
bpy.data.objects.remove(ring1, do_unlink=True)
ring_a = lathe("RingA", [(0.855, 0.0), (0.855, radius(0.855)+0.0009), (0.861, radius(0.861)+0.0009), (0.861, 0.0)], M['brass'])
ring_b = lathe("RingB", [(1.100, 0.0), (1.100, radius(1.100)+0.0009), (1.106, radius(1.106)+0.0009), (1.106, 0.0)], M['brass'])
ring_c = lathe("RingC", [(1.425, 0.0), (1.425, radius(1.425)+0.0009), (1.440, radius(1.440)+0.0009), (1.440, 0.0)], M['brass'])
bump = lathe("Bumper", [(1.44, 0.0), (1.44, 0.0150), (1.462, 0.0148), (1.4700, 0.0120), (1.4700, 0.0)], M['rubber'])

# pearl inlay points on the butt (4 sides): long diamonds + small ones
def inlay(x, half_len, half_w, ang):
    bm = bmesh.new()
    def P(xx, dth):
        r = radius(xx)+0.0012; th = ang+dth
        return bm.verts.new((xx, r*math.cos(th), r*math.sin(th)))
    a = P(x-half_len, 0); b = P(x, half_w/0.0140); c = P(x+half_len, 0); d = P(x, -half_w/0.0140)
    e = P(x, 0)
    for tri in ((a, b, e), (b, c, e), (c, d, e), (d, a, e)): bm.faces.new(tri)
    me = bpy.data.meshes.new("inl"); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("inl", me); sc.collection.objects.link(o); me.materials.append(M['pearl'])
    for p in me.polygons: p.use_smooth = False
    return o
inl = []
for k in range(4):
    ang = k*math.pi/2
    inl.append(inlay(1.28, 0.055, 0.0075, ang)); inl.append(inlay(1.215, 0.022, 0.0045, ang+math.pi/4))
    inl.append(inlay(1.355, 0.022, 0.0045, ang+math.pi/4))
    inl.append(inlay(1.215, 0.022, 0.0045, ang)); inl.append(inlay(1.355, 0.022, 0.0045, ang))
for o in inl:
    for q in bpy.context.selected_objects: q.select_set(False)
for q in bpy.context.selected_objects: q.select_set(False)
for o in inl: o.select_set(True)
bpy.context.view_layer.objects.active = inl[0]; bpy.ops.object.join()
bpy.context.view_layer.objects.active.name = "Inlay"; bpy.context.view_layer.objects.active.data.name = "Inlay"

for o in bpy.data.objects: o.select_set(True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "cue.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_apply=True)
print("EXPORTED", OUT)
