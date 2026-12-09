class_name View3D
extends Node3D
## 3B sunum katmanı: masa modeli, gerçek küre toplar, lamba ışıkları, isteka, cebe düşüş.
## Fizik (PoolSim) 2B kalır; burada yalnız görüntülenir. Eşleme: sim (x, y) → dünya (x, R, y); sim y aşağı = dünya +Z.

var R := 0.028575
var HX := 1.27
var HY := 0.635
var spec: Dictionary = TableSpec.POOL9
var table_node: Node3D = null
var marks: MeshInstance3D = null   # snooker: baulk çizgisi, D, noktalar (çuhaya boyalı gibi)
var shade: MeshInstance3D = null   # bant dibi + cep ağzı gölgesi (kenarlar ve cepler belli olsun)
var lamp_xs: Array = [-0.8, 0.0, 0.8]

var cam: Camera3D
var balls: Array[MeshInstance3D] = []
var drop_tw: Array = []
var blur_on: Array[bool] = []   # topa hareket bulanıklığı uygulanıyor mu
const CueStyles := preload("res://scripts/cue_styles.gd")
var cue: Node3D
var cue_style := CueStyles.DEFAULT
var _cue_parts: Array[MeshInstance3D] = []
var _cue_original: Array = []
var _cue_finish_cache := {}
var _cue_weave: Texture2D
var cue_len := 1.47
var hud_frac := 46.0 / 540.0      # ekranın üstündeki arayüz şeridi (kamera masayı altına ortalar)
var _m := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))   # sim ekseni → dünya ekseni
var blobs: Array[MeshInstance3D] = []   # topların altındaki yumuşak temas gölgesi
var fx_shader: Shader
# yakınlaştırma: zoom 1 = tüm masa; odak dünya (x, z) — kamera tam tepeden bakar
const ZOOM_MAX := 3.0
var base_d := 1.0
var base_shift := 0.0
var base_vis := Vector2.ONE       # zoom 1'de görünen alan (dünya metresi)
var zoom := 1.0
var zoom_t := 1.0
var center := Vector2.ZERO
var center_t := Vector2.ZERO
var shake := 0.0
var shake_amp := 0.0
var lamps: Array[SpotLight3D] = []
var fill_light: DirectionalLight3D = null
var lamp_base := 1.0
var flash := 0.0
# Cep file torbası: düşen toplar kaybolmaz, torbada birikir (yalnız görüntü; sim değişmez)
const BAG_FLOOR := -0.115       # torba iç dibi (table.glb ile aynı — art_src/3d/build_table3d.py)
const BAG_SLOTS := 9
var bag: Array = []             # cep başına yuva dizisi: top no ya da -1
var in_bag: Array[int] = []     # top → cep (-1 = torbada değil)
var ball_kind: Array[int] = []
var env: Environment = null
var pad_k := 1.0                  # şeffaf kenar: pencere iç alanın bu katı; kamera iç alanı (eski pencere) aynı boyda gösterir


func setup(_digits_tex: Texture2D) -> void:
	_apply_scale()
	get_viewport().size_changed.connect(_apply_scale)
	_make_env()
	_make_camera()
	_make_cue()
	get_viewport().positional_shadow_atlas_size = 4096
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)


## Pikselleşme: 3B görüntü pencere genişliği 1440'tan küçükse üst örnekle (bilinear), en çok 2x
func _apply_scale() -> void:
	var vp := get_viewport()
	var w := maxf(float(DisplayServer.window_get_size().x), 1.0)   # gerçek pencere (canvas_items'ta visible_rect hep 960)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(1440.0 / w, 1.0, 2.0)


func _make_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0d0a08")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("3a2c20")
	env.ambient_light_energy = 0.42   # kullanıcı: masanın kenarları karanlık olmasın (gerçekçi loş salon değil, düz aydınlık)
	# metal cep kapakları ve top cilası yansıtacak loş, sıcak bir salon ortamı görsün (arka plan yine düz renk)
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("2a2018")
	sm.sky_horizon_color = Color("6b5440")
	sm.ground_horizon_color = Color("3a2c20")
	sm.ground_bottom_color = Color("100c09")
	sm.sun_angle_max = 1.0
	sm.energy_multiplier = 0.6
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.35
	env.ssao_intensity = 2.2
	env.glow_enabled = false
	env.glow_intensity = 0.25
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	we.environment = env
	add_child(we)


func _make_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 26.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.near = 0.5
	cam.far = 20.0
	add_child(cam)
	_fit_camera()


## Masa profili değişince: model, toplar, ışıklar, kamera yeniden. colors/kinds: top başına renk ve shader türü
func set_table(sim: PoolSim, colors: Array, kinds: Array) -> void:
	spec = sim.spec
	R = sim.R
	HX = sim.HX
	HY = sim.HY
	for b in balls:
		b.queue_free()
	for b in blobs:
		b.queue_free()
	for t in drop_tw:
		if t != null:
			(t as Tween).kill()
	balls.clear()
	blobs.clear()
	drop_tw.clear()
	blur_on.clear()
	in_bag.clear()
	ball_kind.clear()
	for l in lamps:
		l.queue_free()
	lamps.clear()
	if table_node != null:
		table_node.queue_free()
		table_node = null
	if marks != null:
		marks.queue_free()
		marks = null
	if shade != null:
		shade.queue_free()
		shade = null
	_make_lights()
	_make_table(sim)
	_make_balls(colors, kinds)
	zoom = 1.0
	zoom_t = 1.0
	_fit_camera()


## Masayı (rayla birlikte) arayüz şeridinin altına sığdır
func _fit_camera() -> void:
	var mg: Vector2 = spec["cam_margin"]
	var frame_z := HY + mg.y   # köşe plakaları tam görünür, dış ahşap pervaz kırpılır (küçük pencerede toplar büyüsün)
	var frame_x := HX + mg.x
	var vis_h := (2.0 * frame_z) / (1.0 - hud_frac - 0.015)
	var aspect := 960.0 / 540.0
	vis_h = maxf(vis_h, 2.0 * frame_x / aspect * 1.02)
	base_d = (vis_h * pad_k * 0.5) / tan(deg_to_rad(cam.fov * 0.5))
	base_shift = vis_h * (hud_frac * 0.5)
	base_vis = Vector2(vis_h * aspect, vis_h)
	center = Vector2(0.0, -base_shift)
	center_t = center
	cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)   # tam tepeden, ekran üstü = dünya -Z
	_apply_camera()


func _apply_camera() -> void:
	var off := Vector3.ZERO
	if shake > 0.0:
		off = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * shake_amp * (shake / 0.14)
	cam.position = Vector3(center.x, base_d / zoom, center.y) + off


## Odak, görünen alan zoom 1 çerçevesinin dışına taşmasın
func _clamp_center(c: Vector2, z: float) -> Vector2:
	var hx := base_vis.x * 0.5 * (1.0 - 1.0 / z)
	var hz := base_vis.y * 0.5 * (1.0 - 1.0 / z)
	return Vector2(clampf(c.x, -hx, hx), clampf(c.y, -base_shift - hz, -base_shift + hz))


## Fare tekerleği: imlecin altındaki nokta yerinde kalacak şekilde yakınlaş/uzaklaş
func zoom_at(screen_p: Vector2, steps: float) -> void:
	var p := s2w_target(screen_p)
	var nz := clampf(zoom_t * pow(1.25, steps), 1.0, ZOOM_MAX)
	if is_equal_approx(nz, zoom_t):
		return
	var c := p - (p - center_t) * (zoom_t / nz)
	zoom_t = nz
	center_t = _clamp_center(c, nz)


## Hedef kameraya göre ekran → dünya (animasyon sürerken art arda tekerlekte kaymasın)
func s2w_target(p: Vector2) -> Vector2:
	var keep := [zoom, center]
	zoom = zoom_t
	center = center_t
	_apply_camera()
	var w := s2w(p)
	zoom = keep[0]
	center = keep[1]
	_apply_camera()
	return w


## Yakınken odağı yumuşakça bir noktaya (ör. beyaz top) kaydır
func focus_on(w: Vector2) -> void:
	if zoom_t > 1.01:
		center_t = _clamp_center(w, zoom_t)


## Hedef kamerada arayüz şeridinin altında kalan görünür dünya dikdörtgeni (x, z)
func usable_rect() -> Rect2:
	var w := base_vis.x / zoom_t
	var h := base_vis.y / zoom_t
	var top := center_t.y - h * 0.5 + h * hud_frac
	return Rect2(center_t.x - w * 0.5, top, w, center_t.y + h * 0.5 - top)


## Noktaları (kenar payıyla) arayüz altına sığdır: en çok zmax kadar yakın
func fit_points(pts: Array, margin: float, zmax: float) -> void:
	var box := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		box = box.expand(p)
	box = box.grow(margin)
	var z := minf(base_vis.x / box.size.x, base_vis.y * (1.0 - hud_frac) / maxf(box.size.y, 1e-3))
	z = clampf(minf(z, zmax), 1.0, ZOOM_MAX)
	zoom_t = z
	if z <= 1.0001:
		center_t = Vector2(0.0, -base_shift)
		return
	var c := box.get_center()
	center_t = _clamp_center(Vector2(c.x, c.y - base_vis.y / z * hud_frac * 0.5), z)


## Nokta görünür alanın dışındaysa yalnız uzaklaşarak (mevcut görünüşü de kapsayacak şekilde) içine al.
## Hep uzaklaştığı için nişan alırken kamera ileri geri salınmaz.
func ensure_visible(p: Vector2, margin: float) -> void:
	var u := usable_rect()
	if u.grow(-margin).has_point(p):
		return
	fit_points([u.position, u.end, p], margin, zoom_t)


func reset_zoom() -> void:
	zoom_t = 1.0
	center_t = Vector2(0.0, -base_shift)


func is_animating() -> bool:
	return absf(zoom - zoom_t) > 0.0 or center != center_t or shake > 0.0 or flash > 0.0


func _process(dt: float) -> void:
	if not is_animating():
		return
	var k := 1.0 - exp(-dt * 14.0)
	zoom = lerpf(zoom, zoom_t, k)
	center = center.lerp(center_t, k)
	if absf(zoom - zoom_t) < 0.0005 * zoom_t:
		zoom = zoom_t
	if center.distance_to(center_t) < 0.0004:
		center = center_t
	shake = maxf(shake - dt, 0.0)
	if flash >= 0.0:
		flash = maxf(flash - dt, 0.0)
		for l in lamps:
			l.light_energy = lamp_base * (1.0 + 0.12 * (flash / 0.25))
	_apply_camera()


func _make_lights() -> void:
	# bilardo lambası: masanın üstünde üç gölgeli ampul + çok hafif dolgu
	lamp_base = 1.35
	lamp_xs = [-0.8, 0.0, 0.8] if HX < 1.5 else [-1.25, -0.42, 0.42, 1.25]
	for x in lamp_xs:
		var s := SpotLight3D.new()
		s.position = Vector3(x, 1.05, 0.0)
		s.rotation_degrees = Vector3(-84, 0, 0)
		s.spot_angle = 72.0 if HX < 1.5 else 76.0
		s.spot_angle_attenuation = 0.7     # koni kenarında hafif düşüş (eskiden 2.4: kenarlar kararıyordu)
		s.spot_range = 2.6 if HX < 1.5 else 2.9
		s.light_energy = lamp_base
		s.light_color = Color("ffe4bd")
		s.light_size = 0.09                # küçük kaynak → okunur, hafif yumuşak gölge
		s.shadow_enabled = true
		s.shadow_bias = 0.01
		s.shadow_normal_bias = 0.6
		s.shadow_blur = 1.0
		# toplarda TEK parlama noktası: diğer lambaların parlaması küçük boyda topta "··" gibi kir görünüyordu (QA v081)
		s.light_specular = 1.0 if (x == 0.0 or (lamp_xs.size() == 4 and x > 0.0 and x < 1.0)) else 0.0
		add_child(s)
		lamps.append(s)
	if fill_light != null:
		return
	var fill := DirectionalLight3D.new()
	fill_light = fill
	fill.rotation_degrees = Vector3(-62, 30, 0)
	fill.light_energy = 0.22
	fill.light_color = Color("cfd8ff")
	add_child(fill)


func _make_table(sim: PoolSim) -> void:
	var path: String = spec["glb"]
	if ResourceLoader.exists(path):
		var sc: PackedScene = load(path)
		table_node = sc.instantiate()
		add_child(table_node)
		_age_chrome(table_node)
	else:
		table_node = Node3D.new()
		add_child(table_node)
		_make_table_fallback(sim)
	if spec["id"] == "snooker12":
		_make_marks()
	_make_shade(sim)


## Çuha üstünde yumuşak gölge: bant dibi boyunca ince koyu şerit + cep ağızlarında koyu hale (oyun alanının sınırları okunsun)
func _make_shade(sim: PoolSim) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2.0 * HX, 2.0 * HY)
	q.orientation = PlaneMesh.FACE_Y
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec2 half_size;
uniform vec3 pk[6];        // cep merkezi (x, z) + yakalama yarıçapı
uniform float rail_w = 0.03;
varying vec2 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float e = min(half_size.x - abs(wp.x), half_size.y - abs(wp.y));
	float a = (1.0 - smoothstep(0.0, rail_w, e));
	a = a * a * 0.42;
	for (int i = 0; i < 6; i++) {
		float r = length(wp - pk[i].xy);
		float rr = pk[i].z;
		a = max(a, (1.0 - smoothstep(rr * 0.8, rr * 2.3, r)) * 0.55);
	}
	ALBEDO = vec3(0.0, 0.02, 0.01);
	ALPHA = a;
}"""
	m.shader = sh
	m.set_shader_parameter("half_size", Vector2(HX, HY))
	var arr := PackedVector3Array()
	for p in sim.pockets:
		arr.append(p)
	m.set_shader_parameter("pk", arr)
	shade = MeshInstance3D.new()
	shade.mesh = q
	shade.material_override = m
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.position = Vector3(0, 0.0005, 0)
	add_child(shade)


## Snooker çuha çizgileri: baulk çizgisi, D yarım dairesi, 6 nokta (ince, yarı saydam — çuhaya boyalı gibi)
func _make_marks() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(2.0 * HX, 2.0 * HY)
	q.orientation = PlaneMesh.FACE_Y
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float baulk;
uniform float d_r;
uniform vec2 spots[6];
varying vec2 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	float px = fwidth(wp.x);
	float w = 0.0009;
	float a = 1.0 - smoothstep(w, w + px * 1.2, abs(wp.x - baulk));
	float dd = abs(length(wp - vec2(baulk, 0.0)) - d_r);
	if (wp.x <= baulk) a = max(a, 1.0 - smoothstep(w, w + px * 1.2, dd));
	a *= 0.24;
	float dot_a = 0.0;
	for (int i = 0; i < 6; i++) {
		float r = length(wp - spots[i]);
		dot_a = max(dot_a, 1.0 - smoothstep(0.0032, 0.0032 + px * 1.2, r));
	}
	ALBEDO = dot_a > 0.01 ? vec3(0.04, 0.05, 0.04) : vec3(0.95, 0.95, 0.9);
	ALPHA = max(a, dot_a * 0.55);
}"""
	m.shader = sh
	m.set_shader_parameter("baulk", Snooker.BAULK_X)
	m.set_shader_parameter("d_r", Snooker.D_R)
	var sp := PackedVector2Array()
	for k in range(1, 7):
		sp.append(Snooker.SPOTS[k])
	m.set_shader_parameter("spots", sp)
	marks = MeshInstance3D.new()
	marks.mesh = q
	marks.material_override = m
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks.position = Vector3(0, 0.0007, 0)
	add_child(marks)


## Cep kapakları: eskimiş, koyu nikel (ışıkta gri halka gibi parlamasın)
func _age_chrome(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for k in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(k) as BaseMaterial3D
			if m == null:
				continue
			var nm := m.resource_name.to_lower()
			if nm.contains("chrome"):
				var d := m.duplicate() as BaseMaterial3D
				d.albedo_color = Color(0.30, 0.28, 0.26)
				d.roughness = 0.5
				mi.set_surface_override_material(k, d)
			elif nm.contains("pocketnet") or nm.contains("leatherliner") or nm.contains("clothjaw"):
				# v0.8.3c (kullanıcı: cepler/köşeler belli olmuyor): cep içi koyu (file deseni "yüzey" gibi parlamasın), çene yüzü çuhadan koyu
				var d := m.duplicate() as BaseMaterial3D
				var f := 0.3 if nm.contains("pocketnet") else (0.55 if nm.contains("leather") else 0.78)
				d.albedo_color = d.albedo_color * Color(f, f, f, 1.0)
				mi.set_surface_override_material(k, d)
	for c in n.get_children():
		_age_chrome(c)


## Model yokken basit yedek masa (geometri sim ile aynı)
func _make_table_fallback(sim: PoolSim) -> void:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color("1f7a4a")
	cloth.roughness = 0.95
	var cush := StandardMaterial3D.new()
	cush.albedo_color = Color("17643a")
	cush.roughness = 0.9
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("4a2412")
	wood.roughness = 0.35
	wood.clearcoat_enabled = true
	_box(Vector3(0, -0.02, 0), Vector3(2 * HX + 0.1, 0.04, 2 * HY + 0.1), cloth)
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			var len := HX - sim.CORNER_CUT - sim.SIDE_HALF
			_box(Vector3(sx * (sim.SIDE_HALF + len * 0.5), 0.018, sz * (HY + 0.025)), Vector3(len, 0.036, 0.05), cush)
		_box(Vector3(0, 0.025, sz * (HY + 0.105)), Vector3(2 * HX + 0.34, 0.05, 0.12), wood)
	for sx in [-1.0, 1.0]:
		_box(Vector3(sx * (HX + 0.025), 0.018, 0), Vector3(0.05, 0.036, 2 * (HY - sim.CORNER_CUT)), cush)
		_box(Vector3(sx * (HX + 0.105), 0.025, 0), Vector3(0.12, 0.05, 2 * HY + 0.1), wood)
	var hole := StandardMaterial3D.new()
	hole.albedo_color = Color("050403")
	for pk in sim.pockets:
		var m := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = pk.z
		cy.bottom_radius = pk.z
		cy.height = 0.06
		m.mesh = cy
		m.material_override = hole
		m.position = Vector3(pk.x, 0.03, pk.y)
		table_node.add_child(m)


func _box(p: Vector3, s: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = s
	m.mesh = b
	m.material_override = mat
	m.position = p
	table_node.add_child(m)


func _make_balls(colors: Array, kinds: Array) -> void:
	var sh: Shader = load("res://shaders/ball3d.gdshader")
	var mesh := SphereMesh.new()
	mesh.radius = R
	mesh.height = 2.0 * R
	mesh.radial_segments = 48
	mesh.rings = 24
	var blob_mesh := QuadMesh.new()
	blob_mesh.size = Vector2(R * 3.4, R * 3.4)
	blob_mesh.orientation = PlaneMesh.FACE_Y
	var blob_mat := ShaderMaterial.new()
	blob_mat.shader = _blob_shader()
	bag.clear()
	for k in 6:
		var row: Array[int] = []
		row.resize(BAG_SLOTS)
		row.fill(-1)
		bag.append(row)
	for i in colors.size():
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var m := ShaderMaterial.new()
		m.shader = sh
		var c: Color = colors[i]
		m.set_shader_parameter("base_col", c)
		m.set_shader_parameter("kind", kinds[i])
		mi.material_override = m
		add_child(mi)
		balls.append(mi)
		drop_tw.append(null)
		blur_on.append(false)
		in_bag.append(-1)
		ball_kind.append(int(kinds[i]))
		var bl := MeshInstance3D.new()
		bl.mesh = blob_mesh
		bl.material_override = blob_mat
		bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bl)
		blobs.append(bl)


func _make_cue() -> void:
	if ResourceLoader.exists("res://art/3d/cue.glb"):
		var sc: PackedScene = load("res://art/3d/cue.glb")
		cue = sc.instantiate()
	else:
		cue = Node3D.new()
		var m := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.0065
		cy.bottom_radius = 0.015
		cy.height = cue_len
		m.mesh = cy
		m.name = "Shaft"
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("d9b981")
		mat.roughness = 0.4
		m.material_override = mat
		m.rotation_degrees = Vector3(0, 0, -90)   # silindir +Y → +X
		m.position = Vector3(cue_len * 0.5, 0, 0)
		cue.add_child(m)
	cue.visible = false
	add_child(cue)
	for child in cue.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if CueStyles.PARTS.has(String(part.name)):
			_cue_parts.append(part)
			_cue_original.append(part.material_override)


## Malzemeler yalnız bu istaka örneğinde değiştirilir; özgün GLB ve diğer oyuncu objeleri korunur.
func set_cue_style(value: String) -> void:
	var next := CueStyles.normalize(value)
	if next == cue_style:
		return
	cue_style = next
	for i in _cue_parts.size():
		var part := _cue_parts[i]
		if next == CueStyles.DEFAULT:
			part.material_override = _cue_original[i]
		else:
			var slot: String = CueStyles.PARTS[String(part.name)]
			var key := next + ":" + slot
			if not _cue_finish_cache.has(key):
				_cue_finish_cache[key] = _cue_finish(next, slot)
			part.material_override = _cue_finish_cache[key]


func _cue_finish(id: String, slot: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = CueStyles.PALETTES[id][slot]
	mat.roughness = 0.36 if id == "carbon" else 0.25
	if slot in ["ring", "joint", "inlay"]:
		mat.metallic = 0.64
		mat.roughness = 0.24
	elif slot == "wrap":
		mat.roughness = 0.85
	if id == "carbon" and slot in ["shaft", "butt", "wrap"]:
		if _cue_weave == null:
			var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
			for y in 32:
				for x in 32:
					var v := 0.86 if ((x / 2 + y / 2) % 4 < 2) else 1.0
					img.set_pixel(x, y, Color(v, v, v))
			img.generate_mipmaps()
			_cue_weave = ImageTexture.create_from_image(img)
		mat.albedo_texture = _cue_weave
		mat.uv1_scale = Vector3(7, 2, 1)
	return mat


# ---------------------------------------------------------------- eşzamanlama

func sync_ball(i: int, sim: PoolSim) -> void:
	var b := balls[i]
	if sim.on_table[i]:
		if drop_tw[i] != null:
			(drop_tw[i] as Tween).kill()
			drop_tw[i] = null
		_leave_bag(i)
		b.visible = true
		var rw := _m * sim.rot[i] * _m.transposed()
		b.transform = Transform3D(rw, Vector3(sim.pos[i].x, R, sim.pos[i].y))
		_place_blob(i, b.position)
		# hareket bulanıklığı: bu karedeki dönüş (açısal hız × kare süresi), topun yerel ekseninde
		var ww: Vector3 = _m * sim.spin[i]
		var wl := ww.length()
		var ang := minf(0.5 * wl * clampf(get_process_delta_time(), 1.0 / 240.0, 1.0 / 20.0), 2.4)   # 180° obtüratör (film gibi): karedeki dönüşün yarısı
		var m := b.material_override as ShaderMaterial
		if ang >= 0.08:
			m.set_shader_parameter("blur_axis", (rw.transposed() * (ww / wl)).normalized())
			m.set_shader_parameter("blur_ang", ang)
			blur_on[i] = true
		elif blur_on[i]:
			m.set_shader_parameter("blur_ang", 0.0)
			blur_on[i] = false
	elif drop_tw[i] == null and in_bag[i] < 0:
		b.visible = false
		blobs[i].visible = false


func _leave_bag(i: int) -> void:
	var k := in_bag[i]
	if k < 0:
		return
	var row: Array = bag[k]
	var s := row.find(i)
	if s >= 0:
		row[s] = -1
	in_bag[i] = -1


## Torbadaki yuvanın dünya konumu. Katman 0: 3 top üçgen, katman 1: 60° dönük 3 top, sonrası üstüne hafif sapmayla.
## Torba kameradan bakınca deliğin ortasında görünsün diye derinlikle dışa kayar (glb'deki torba ile aynı formül).
func _bag_slot(k: int, s: int, pk: Vector3) -> Vector3:
	var layer := mini(s / 3, 2)
	var ang := float(s % 3) * TAU / 3.0 + (PI / 3.0 if layer == 1 else 0.0) + float(k) * 0.7
	var rr := 2.0 * R / sqrt(3.0)
	if layer == 2:
		rr *= 0.5
		ang += 0.4
	var h := BAG_FLOOR + R + 0.004 + float(layer) * 1.64 * R
	var c := Vector2(pk.x, pk.y)
	var cam := Vector2(0.0, -base_shift)
	var t := clampf((-h - 0.035) / (-BAG_FLOOR - 0.035), 0.0, 1.0)   # glb torbasıyla aynı: kayma ağızdan (0.035) dibe doğrusal
	var cxy := c + (c - cam) * t * (-BAG_FLOOR) / base_d
	return Vector3(cxy.x + cos(ang) * rr, h, cxy.y + sin(ang) * rr)


func _take_slot(i: int, k: int) -> int:
	_leave_bag(i)
	var row: Array = bag[k]
	var s := row.find(-1)
	if s < 0:
		s = BAG_SLOTS - 1
	row[s] = i
	in_bag[i] = k
	return s


## Testler için: topu animasyonsuz torbaya koy
func put_in_bag(i: int, k: int, pk: Vector3) -> void:
	var s := _take_slot(i, k)
	var b := balls[i]
	b.visible = true
	blobs[i].visible = false
	b.transform = Transform3D(Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)), _bag_slot(k, s, pk))


func _place_blob(i: int, p: Vector3) -> void:
	var bl := blobs[i]
	bl.visible = true
	# gölge en yakın lambadan dışa doğru hafif kayar
	var lx := 0.0
	for x in lamp_xs:
		if absf(p.x - float(x)) < absf(p.x - lx):
			lx = x
	var off := Vector2(p.x - lx, p.z + 0.12) * 0.014
	bl.position = Vector3(p.x + off.x, 0.0015, p.z + off.y)


func _blob_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = 1.0 - smoothstep(0.15, 1.0, d);
	ALBEDO = vec3(0.0);
	ALPHA = a * a * 0.6;
}"""
	return sh


func _fx_shader() -> Shader:
	if fx_shader != null:
		return fx_shader
	fx_shader = Shader.new()
	fx_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float t = 0.0;
uniform vec3 col : source_color = vec3(1.0, 0.85, 0.5);
uniform float power = 1.0;
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float r = mix(0.25, 0.95, sqrt(t));
	float ring = exp(-pow((d - r) / 0.08, 2.0));
	ALBEDO = col * ring * (1.0 - t) * power;
}"""
	return fx_shader


## Küçük görsel tepki: zemin üstünde genişleyen ışık halkası
func ring_fx(w: Vector2, size: float, col: Color, dur: float, strength: float) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.orientation = PlaneMesh.FACE_Y
	var m := ShaderMaterial.new()
	m.shader = _fx_shader()
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("power", strength)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(w.x, 0.004, w.y)
	add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("t", v), 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)


## Vuruş anı: hafif kamera titremesi + beyaz topta küçük halka
func shot_fx(cue_ball: Vector2, pw: float) -> void:
	shake = 0.14
	shake_amp = 0.003 * pw / zoom
	ring_fx(cue_ball, R * 6.0, Color(0.85, 0.92, 1.0), 0.28, 0.3 + 0.5 * pw)


## Cebe düşüş: cep ağzında sıcak halka + lambalarda çok kısa parlama
func pocket_fx(pk: Vector3) -> void:
	ring_fx(Vector2(pk.x, pk.y), 0.26, Color(1.0, 0.75, 0.38), 0.5, 0.7)
	flash = 0.25


## Cebe düşüş: ağza çekil → torbadaki yuvaya düş → küçük sekme, top görünür kalır
func pocket_anim(i: int, k: int, pk: Vector3) -> void:
	var b := balls[i]
	var mouth := Vector3(pk.x, R, pk.y)
	blobs[i].visible = false
	pocket_fx(pk)
	# Kullanıcı: toplar cepte birikmesin — top düşer, filenin içinden masanın altına (dışa) kayıp gözden kaybolur.
	var out := Vector2(signf(pk.x) if absf(pk.x) > 0.5 else 0.0, signf(pk.y)).normalized()
	var c := Vector2(pk.x, pk.y)
	var low := c + out * 0.01
	var away := c + out * 0.12
	var spin_axis := Vector3(out.y, 0.0, -out.x)
	var tw := create_tween()
	tw.tween_property(b, "position", mouth.lerp(b.position, 0.35), 0.07)
	tw.tween_property(b, "position", Vector3(low.x, -0.055, low.y), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(b, "basis", b.basis.rotated(spin_axis, 2.0), 0.18)
	tw.tween_property(b, "position", Vector3(away.x, -0.11, away.y), 0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(b, "basis", b.basis.rotated(spin_axis, 6.0), 0.30)
	tw.tween_callback(func() -> void:
		b.visible = false
		drop_tw[i] = null)
	drop_tw[i] = tw


## İsteka: uç beyaz topun arkasında gap (metre) uzakta, dip hafif yukarıda.
## others: masadaki diğer topların (x, y) konumları — ıstakanın arkasında top varsa oyuncu gibi ıstakayı kaldırır
## (açı, ıstaka gövdesi topun üstünden temiz geçecek kadar; yoksa 6°).
func show_cue(cue_pos: Vector2, dir: Vector2, gap: float, alpha: float, others: Array = []) -> void:
	if alpha <= 0.01:
		cue.visible = false
		return
	cue.visible = true
	var d := Vector3(dir.x, 0, dir.y).normalized()
	var tip := Vector3(cue_pos.x, R, cue_pos.y) - d * (R + gap)
	var back := -d
	var elev := deg_to_rad(6.0)
	var tip2 := Vector2(tip.x, tip.z)
	var b2 := Vector2(back.x, back.z)
	for p in others:
		var rel: Vector2 = (p as Vector2) - tip2
		var s := rel.dot(b2)                      # ıstaka boyunca uzaklık (uçtan geriye)
		if s <= 0.0 or s > 1.5:
			continue
		var h := absf(rel.cross(b2))              # yanal uzaklık
		var clear := R + 0.0065 + s * 0.006 + 0.004   # top yarıçapı + ıstaka yarıçapı (uç 6.5 mm → dip ~15 mm) + pay
		if h >= clear:
			continue
		var need := sqrt(clear * clear - h * h)   # ıstaka ekseninin top merkezinden bu kadar yukarıda olması gerek
		elev = maxf(elev, atan2(need, s))
	elev = minf(elev, deg_to_rad(45.0))
	var axis := (back * cos(elev) + Vector3.UP * sin(elev)).normalized()
	var x := axis
	var z := x.cross(Vector3.UP).normalized()
	var y := z.cross(x)
	cue.transform = Transform3D(Basis(x, y, z), tip)


func hide_cue() -> void:
	cue.visible = false


func set_digits(_tex: Texture2D) -> void:
	pass   # numara kalktı; game.gd çağrısı uyumluluk için


## Şeffaf kenar: arka plan saydam (masa dışı görünmez) ya da düz koyu renk
func set_transparent(on: bool) -> void:
	env.background_mode = Environment.BG_CLEAR_COLOR if on else Environment.BG_COLOR


## Pencere iç alanının (eski pencere) katı değişti: kamera iç alanı aynı boyda göstersin
func set_pad(k: float) -> void:
	pad_k = k
	var keep := [zoom, zoom_t, center, center_t]
	_fit_camera()
	zoom = keep[0]
	zoom_t = keep[1]
	center = keep[2]
	center_t = keep[3]
	_apply_camera()


## Istakanın ekrandaki dış çizgisi (tuval koordinatı, saat yönünde); görünmüyorsa boş
func cue_outline() -> PackedVector2Array:
	if not cue.visible:
		return PackedVector2Array()
	var tr := cue.global_transform
	var x := tr.basis.x.normalized()
	var z := tr.basis.z.normalized()
	var ax := [0.0, 0.80, 1.445]             # cue.glb ölçüleri (art_src/3d/build_cue3d.py radius())
	var rr := [0.0068, 0.0115, 0.0162]
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var c0 := w2s3(tr.origin)
	var c1 := w2s3(tr.origin + x * ax[2])
	var n := (c1 - c0).orthogonal().normalized()
	if n == Vector2.ZERO:
		return PackedVector2Array()
	for i in 3:
		var c3: Vector3 = tr.origin + x * float(ax[i])
		var c := w2s3(c3)
		var w := (w2s3(c3 + z * float(rr[i])) - c).length() + 1.5
		left.append(c + n * w)
		right.append(c - n * w)
	right.reverse()
	return left + right


# ---------------------------------------------------------------- ekran ↔ dünya

func w2s(v: Vector2, h: float = R) -> Vector2:
	var p := cam.unproject_position(Vector3(v.x, h, v.y))
	return get_viewport().get_canvas_transform().affine_inverse() * p


func w2s3(v: Vector3) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * cam.unproject_position(v)


func s2w(p: Vector2, h: float = R) -> Vector2:
	var sp := get_viewport().get_canvas_transform() * p
	var o := cam.project_ray_origin(sp)
	var n := cam.project_ray_normal(sp)
	if absf(n.y) < 1e-6:
		return Vector2.ZERO
	var t := (h - o.y) / n.y
	var w := o + n * t
	return Vector2(w.x, w.z)


func rpx(v: Vector2) -> float:
	return (w2s(v + Vector2(R, 0)) - w2s(v)).length()
