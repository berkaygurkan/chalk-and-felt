class_name PoolSim
extends RefCounted
## Bilardo fiziği — 2B üstten bakış; kayma → yuvarlanma, üst/alt vuruş, sağ/sol falso,
## top-top (çarpışma anına geri sararak) ve top-bant çarpışmaları, cepler.
## Grafikten bağımsız, sabit adımlı: ileride online'da iki tarafta aynı vuruş aynı sonucu verir.
## Koordinatlar: metre, masa ortası (0,0); x sağa, y aşağı (ekran), z masanın içine.

const G := 9.81
const MU_SLIDE := 0.2        # kayma sürtünmesi (top-çuha)
const SPIN_DECEL := 28.0     # falso (dikey eksen dönüşü) sönümü, rad/s²
const E_BALL := 0.95         # top-top esneklik
const RAIL_FRICTION := 0.3   # bandın falsoyu açıya çevirme gücü
const DT := 1.0 / 400.0
# Masa profiline bağlı değerler (TableSpec): örnek değişkeni. Adlar eski sabitlerle aynı kaldı.
var spec: Dictionary = {}
var R := 0.028575            # top yarıçapı
var HX := 1.27               # oyun alanı yarı uzunluk
var HY := 0.635
var N := 16
var CORNER_CUT := 0.078      # köşe cebinde bandın bittiği yer (köşeden uzaklık)
var SIDE_HALF := 0.059       # orta cep ağzının yarısı
var MU_ROLL := 0.0105        # yuvarlanma direnci
var E_RAIL := 0.75           # bant esneklik
const MAX_SPEED := 9.5
const SHOT_MAX := 6.75       # normal vuruşta güç çubuğunun tepesi (m/s)
const BREAK_MAX := 9.0       # açılışta güç çubuğunun tepesi — gerçek amatör açılışı ~8–9 m/s

enum { EV_BALL, EV_RAIL, EV_POCKET }

var pos: Array[Vector2] = []
var vel: Array[Vector2] = []
var spin: Array[Vector3] = []
var on_table: Array[bool] = []
var rot: Array[Basis] = []          # yalnız görüntü için (top dönüşü)
var track_rot := false
var events: Array = []              # [tür, a, b, hız]
var moving := false

var seg_a := PackedVector2Array()
var seg_b := PackedVector2Array()
var pockets: Array[Vector3] = []    # x, y, yakalama yarıçapı
var pocket_aim: Array[Vector2] = [] # bot için nişan noktası (cep ağzı)
var mouths: Array[PackedVector2Array] = []  # çizim için cep ağzı çokgenleri
var _mov := PackedByteArray()
var _steps := 0
## Bant çarpışması ön süzgeci: cep k'nın ZONE yakınındaki top yalnız _seg_lists[k]'yı, diğerleri _seg_lists[6]'yı dener.
## Listeler artan sıradadır ve yalnız o toptan R'den uzak kalacağı kesin segmentleri dışarıda bırakır → sonuç süzgeçsizle bit bit aynı.
const ZONE := 0.3
var _seg_lists: Array[PackedInt32Array] = []


func _init(sp: Dictionary = {}, build := true) -> void:
	spec = sp if not sp.is_empty() else TableSpec.POOL9
	R = spec["R"]
	HX = spec["HX"]
	HY = spec["HY"]
	N = spec["N"]
	CORNER_CUT = spec["corner_cut"]
	SIDE_HALF = spec["side_half"]
	MU_ROLL = spec["mu_roll"]
	E_RAIL = spec["e_rail"]
	for i in N:
		pos.append(Vector2.ZERO)
		vel.append(Vector2.ZERO)
		spin.append(Vector3.ZERO)
		on_table.append(true)
		rot.append(Basis())
	_mov.resize(N)
	if build:
		_build_table()
		_build_seg_lists()


func _build_seg_lists() -> void:
	_seg_lists.clear()
	for k in pockets.size():
		var c := Vector2(pockets[k].x, pockets[k].y)
		var l := PackedInt32Array()
		for i in seg_a.size():
			var q := Geometry2D.get_closest_point_to_segment(c, seg_a[i], seg_b[i])
			if q.distance_to(c) < ZONE + R + 0.05:   # 0.05: bir adımdaki bant itmesi payı
				l.append(i)
		_seg_lists.append(l)
	var rest := PackedInt32Array()
	for i in seg_a.size():
		var inside := false
		for k in pockets.size():
			var c := Vector2(pockets[k].x, pockets[k].y)
			if maxf(seg_a[i].distance_to(c), seg_b[i].distance_to(c)) < ZONE - R - 0.05:
				inside = true
		if not inside:
			rest.append(i)
	_seg_lists.append(rest)


func _add_seg(a: Vector2, b: Vector2) -> void:
	seg_a.append(a)
	seg_b.append(b)


func _build_table() -> void:
	if float(spec["jaw_r"]) > 0.0:
		_build_round_table()
		return
	var c := CORNER_CUT
	var s := SIDE_HALF
	var jc: Vector2 = spec["jaw_corner"]
	var js: Vector2 = spec["jaw_side"]
	var co: float = spec["pocket_corner_off"]
	var cr: float = spec["pocket_corner_r"]
	var so: float = spec["pocket_side_off"]
	var sr: float = spec["pocket_side_r"]
	var am: float = spec["aim_corner"]
	# bantlar (burun çizgileri)
	_add_seg(Vector2(-HX + c, -HY), Vector2(-s, -HY))
	_add_seg(Vector2(s, -HY), Vector2(HX - c, -HY))
	_add_seg(Vector2(-HX + c, HY), Vector2(-s, HY))
	_add_seg(Vector2(s, HY), Vector2(HX - c, HY))
	_add_seg(Vector2(-HX, -HY + c), Vector2(-HX, HY - c))
	_add_seg(Vector2(HX, -HY + c), Vector2(HX, HY - c))
	# köşe cepleri: iki çene + arka duvar
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var a1 := Vector2(sx * (HX - c), sy * HY)
			var b1 := a1 + Vector2(sx * jc.x, sy * jc.y)
			var a2 := Vector2(sx * HX, sy * (HY - c))
			var b2 := a2 + Vector2(sx * jc.y, sy * jc.x)
			_add_seg(a1, b1)
			_add_seg(a2, b2)
			_add_seg(b1, b2)
			pockets.append(Vector3(sx * (HX + co), sy * (HY + co), cr))
			pocket_aim.append(Vector2(sx * (HX - am), sy * (HY - am)))
			mouths.append(PackedVector2Array([a1, b1, b2, a2]))
	# orta cepler
	for sy in [-1.0, 1.0]:
		var a := Vector2(-s, sy * HY)
		var b := a + Vector2(js.x, sy * js.y)
		var a2 := Vector2(s, sy * HY)
		var b2 := a2 + Vector2(-js.x, sy * js.y)
		_add_seg(a, b)
		_add_seg(a2, b2)
		_add_seg(b, b2)
		pockets.append(Vector3(0.0, sy * (HY + so), sr))
		pocket_aim.append(Vector2(0.0, sy * HY))
		mouths.append(PackedVector2Array([a, b, b2, a2]))


## Yuvarlak çene (snooker): bant burnu ile çene yüzü arasındaki köşe jaw_r yarıçaplı yayla (3 segment) yuvarlanır.
## p: keskin köşe, u: bant boyunca cebe doğru birim yön, jv: çene vektörü (p → çene ucu). Dönen: [T1, yay..., T2, çene ucu]
func _jaw_pts(p: Vector2, u: Vector2, jv: Vector2, rj: float) -> PackedVector2Array:
	var v := jv.normalized()
	var phi := acos(clampf(u.dot(v), -1.0, 1.0))
	var t := rj * tan(phi * 0.5)
	var t1 := p - u * t
	var t2 := p + v * t
	var n1 := (v - u * u.dot(v)).normalized()      # yayın merkezi bant burnunun dışında (bant tarafında)
	var cen := t1 + n1 * rj
	var a0 := (t1 - cen).angle()
	var da := wrapf((t2 - cen).angle() - a0, -PI, PI)
	var out := PackedVector2Array([t1])
	for k in range(1, 3):
		out.append(cen + Vector2.from_angle(a0 + da * k / 3.0) * rj)
	out.append(t2)
	out.append(p + jv)
	return out


func _add_chain(pts: PackedVector2Array) -> void:
	for k in pts.size() - 1:
		_add_seg(pts[k], pts[k + 1])


func _build_round_table() -> void:
	var c := CORNER_CUT
	var s := SIDE_HALF
	var rj: float = spec["jaw_r"]
	var jc: Vector2 = spec["jaw_corner"]
	var js: Vector2 = spec["jaw_side"]
	var co: float = spec["pocket_corner_off"]
	var cr: float = spec["pocket_corner_r"]
	var so: float = spec["pocket_side_off"]
	var sr: float = spec["pocket_side_r"]
	var am: float = spec["aim_corner"]
	# her köşenin çene zinciri; bantlar zincirin ilk noktasına (T1) kadar uzanır
	var corner_a := {}   # (sx,sy) → x boyunca bandın ucu zinciri
	var corner_b := {}   # (sx,sy) → y boyunca bandın ucu zinciri
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var key := Vector2(sx, sy)
			corner_a[key] = _jaw_pts(Vector2(sx * (HX - c), sy * HY), Vector2(sx, 0), Vector2(sx * jc.x, sy * jc.y), rj)
			corner_b[key] = _jaw_pts(Vector2(sx * HX, sy * (HY - c)), Vector2(0, sy), Vector2(sx * jc.y, sy * jc.x), rj)
	var side := {}   # (sx,sy) → orta cebin sx tarafındaki çene zinciri
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			side[Vector2(sx, sy)] = _jaw_pts(Vector2(sx * s, sy * HY), Vector2(-sx, 0), Vector2(-sx * js.x, sy * js.y), rj)
	# bantlar
	for sy in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			var ca: PackedVector2Array = corner_a[Vector2(sx, sy)]
			var sd: PackedVector2Array = side[Vector2(sx, sy)]
			_add_seg(sd[0], ca[0])
	for sx in [-1.0, 1.0]:
		var top: PackedVector2Array = corner_b[Vector2(sx, -1.0)]
		var bot: PackedVector2Array = corner_b[Vector2(sx, 1.0)]
		_add_seg(top[0], bot[0])
	# köşe cepleri
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var ca: PackedVector2Array = corner_a[Vector2(sx, sy)]
			var cb: PackedVector2Array = corner_b[Vector2(sx, sy)]
			_add_chain(ca)
			_add_chain(cb)
			_add_seg(ca[ca.size() - 1], cb[cb.size() - 1])
			pockets.append(Vector3(sx * (HX + co), sy * (HY + co), cr))
			pocket_aim.append(Vector2(sx * (HX - am), sy * (HY - am)))
			var m := PackedVector2Array(ca)
			var rb := cb.duplicate()
			rb.reverse()
			m.append_array(rb)
			mouths.append(m)
	# orta cepler
	for sy in [-1.0, 1.0]:
		var l: PackedVector2Array = side[Vector2(-1.0, sy)]
		var r: PackedVector2Array = side[Vector2(1.0, sy)]
		_add_chain(l)
		_add_chain(r)
		_add_seg(l[l.size() - 1], r[r.size() - 1])
		pockets.append(Vector3(0.0, sy * (HY + so), sr))
		pocket_aim.append(Vector2(0.0, sy * HY))
		var m := PackedVector2Array(l)
		var rr := r.duplicate()
		rr.reverse()
		m.append_array(rr)
		mouths.append(m)


static func is_side_pocket(k: int) -> bool:
	return k >= 4


# ---------------------------------------------------------------- dizme / yerleştirme

func rack(rng: RandomNumberGenerator) -> void:
	for i in N:
		on_table[i] = true
		vel[i] = Vector2.ZERO
		spin[i] = Vector3.ZERO
		# dizilişte top "çizgisi yukarı" konur (gerçekte de öyle dizilir): yalnız dikey eksende rastgele açı.
		# Yerel z = dikey, yerel y = yatay → çizgili bant tepeden görünür. rng çağrı sayısı aynı (diziliş değişmesin).
		var ya := rng.randf() * TAU
		rng.randf()
		rng.randf()
		rot[i] = Basis(Vector3(0, 0, 1), ya)
	pos[0] = Vector2(-HX * 0.5, 0.0)
	# 15 yuva: tepe=1, ortada 8, arka köşelerde bir düz bir çizgili
	var nums: Array[int] = []
	var rest: Array[int] = [2, 3, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15]
	var solid_corner := rest.filter(func(x: int) -> bool: return x < 8)[rng.randi_range(0, 5)] as int
	var stripe_corner := rest.filter(func(x: int) -> bool: return x > 8)[rng.randi_range(0, 6)] as int
	rest.erase(solid_corner)
	rest.erase(stripe_corner)
	for k in range(rest.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp := rest[k]
		rest[k] = rest[j]
		rest[j] = tmp
	var corners := [solid_corner, stripe_corner]
	if rng.randf() < 0.5:
		corners.reverse()
	var ri := 0
	for slot in 15:
		if slot == 0:
			nums.append(1)
		elif slot == 4:
			nums.append(8)
		elif slot == 10:
			nums.append(corners[0])
		elif slot == 14:
			nums.append(corners[1])
		else:
			nums.append(rest[ri])
			ri += 1
	var gap := 2.0 * R + 0.0002
	var slot_i := 0
	for row in 5:
		for k in row + 1:
			var p := Vector2(HX * 0.5 + row * gap * sqrt(3.0) * 0.5, (k - row * 0.5) * gap)
			p += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.00015
			pos[nums[slot_i]] = p
			slot_i += 1
	moving = false
	events.clear()


func is_free(p: Vector2, ignore: int = -1) -> bool:
	if absf(p.x) > HX - R or absf(p.y) > HY - R:
		return false
	for j in N:
		if j == ignore or not on_table[j]:
			continue
		if pos[j].distance_squared_to(p) < 4.0 * R * R * 1.02:
			return false
	return true


func respot(ball: int) -> void:
	var p := Vector2(HX * 0.5, 0.0)
	while not is_free(p, ball) and p.x < HX - R:
		p.x += 0.01
	if not is_free(p, ball):
		p = Vector2(HX * 0.5, 0.0)
		while not is_free(p, ball) and p.x > -HX:
			p.x -= 0.01
	pos[ball] = p
	on_table[ball] = true
	vel[ball] = Vector2.ZERO
	spin[ball] = Vector3.ZERO


# ---------------------------------------------------------------- vuruş

## dir: yön, speed: m/s, side: sağ falso (+) / sol (−), vert: üst vuruş (+) / alt (−); ikisi de yarıçapın kesri (en çok ±0.5)
func shoot(dir: Vector2, speed: float, side: float, vert: float) -> void:
	var d := dir.normalized()
	speed = clampf(speed, 0.0, MAX_SPEED)
	vel[0] = d * speed
	var roll := 2.5 * speed * vert / R
	spin[0] = Vector3(d.y * roll, -d.x * roll, -2.5 * speed * side / R)
	moving = true
	events.clear()


# ---------------------------------------------------------------- adım

func step() -> void:
	var any := false
	var a_full := MU_SLIDE * G * DT
	var dec := MU_ROLL * G * DT
	_steps += 1
	for i in N:
		_mov[i] = 0
		if not on_table[i]:
			continue
		var v: Vector2 = vel[i]
		var w: Vector3 = spin[i]
		if w.z != 0.0:
			w.z = move_toward(w.z, 0.0, SPIN_DECEL * DT)
		if v.x == 0.0 and v.y == 0.0 and w.x == 0.0 and w.y == 0.0:
			spin[i] = w
			continue
		var u := Vector2(v.x + R * w.y, v.y - R * w.x)   # çuhaya değen noktanın kayma hızı
		var ul := u.length()
		if ul > 3.5 * a_full:
			var uh := u / ul
			v -= uh * a_full
			w.x += 2.5 * a_full * uh.y / R
			w.y -= 2.5 * a_full * uh.x / R
		else:
			v -= u / 3.5    # kayma biter → saf yuvarlanma
			var sp := v.length()
			if sp <= dec:
				v = Vector2.ZERO
			else:
				v -= v / sp * dec
			w.x = v.y / R
			w.y = -v.x / R
		vel[i] = v
		spin[i] = w
		if v.x != 0.0 or v.y != 0.0 or w.x != 0.0 or w.y != 0.0:
			pos[i] += v * DT
			_mov[i] = 1
			any = true
		if track_rot:
			var wl := w.length()
			if wl > 1e-5:
				rot[i] = Basis(w / wl, wl * DT) * rot[i]
				if _steps % 50 == 0:
					rot[i] = rot[i].orthonormalized()
	# top-top: en az biri hareketli çiftler, (i, j) artan sırada — duran top için yalnız hareketlilerle eşleşir (eski tam döngüyle aynı sıra)
	var r2 := 4.0 * R * R
	var mv := PackedInt32Array()
	for i in N:
		if _mov[i] == 1:
			mv.append(i)
	for i in N:
		if not on_table[i]:
			continue
		if _mov[i] == 1:
			for j in range(i + 1, N):
				if not on_table[j]:
					continue
				var d: Vector2 = pos[j] - pos[i]
				if absf(d.x) >= 2.0 * R or absf(d.y) >= 2.0 * R:
					continue
				if d.length_squared() >= r2:
					continue
				_collide(i, j)
				any = true
		else:
			for j in mv:
				if j <= i:
					continue
				var d: Vector2 = pos[j] - pos[i]
				if absf(d.x) >= 2.0 * R or absf(d.y) >= 2.0 * R:
					continue
				if d.length_squared() >= r2:
					continue
				_collide(i, j)
				any = true
	# bant + cep (yalnız kenara yakın toplar)
	var lim_x := HX - R - 0.003
	var lim_y := HY - R - 0.003
	for i in N:
		if not on_table[i] or _mov[i] == 0:
			continue
		var p: Vector2 = pos[i]
		if absf(p.x) < lim_x and absf(p.y) < lim_y:
			continue
		var lst: PackedInt32Array = _seg_lists[_seg_lists.size() - 1]
		for k in pockets.size():
			var pk := pockets[k]
			if (p.x - pk.x) * (p.x - pk.x) + (p.y - pk.y) * (p.y - pk.y) < ZONE * ZONE:
				lst = _seg_lists[k]
				break
		for k in lst:
			_rail(i, k)
		p = pos[i]
		for k in pockets.size():
			var pk := pockets[k]
			if (p.x - pk.x) * (p.x - pk.x) + (p.y - pk.y) * (p.y - pk.y) < pk.z * pk.z:
				_pocket(i, k)
				break
		if on_table[i] and (absf(p.x) > HX + 0.14 or absf(p.y) > HY + 0.14):
			_pocket(i, _nearest_pocket(p))   # güvenlik: masadan kaçan top
	moving = any


func _collide(i: int, j: int) -> void:
	var vi: Vector2 = vel[i]
	var vj: Vector2 = vel[j]
	var d: Vector2 = pos[j] - pos[i]
	var vr := vj - vi
	var vr2 := vr.length_squared()
	var s := 0.0
	if vr2 > 1e-12:
		var dv := d.dot(vr)
		var c := d.length_squared() - 4.0 * R * R
		var disc := dv * dv - vr2 * c
		if disc > 0.0:
			s = clampf((dv + sqrt(disc)) / vr2, 0.0, DT)
	var pi_c: Vector2 = pos[i] - vi * s     # temas anına geri sar
	var pj_c: Vector2 = pos[j] - vj * s
	var nd := pj_c - pi_c
	var nl := nd.length()
	var n := nd / nl if nl > 1e-9 else Vector2.RIGHT
	var vn := (vi - vj).dot(n)
	if vn > 0.0:
		var jimp := 0.5 * (1.0 + E_BALL) * vn
		vi -= n * jimp
		vj += n * jimp
		vel[i] = vi
		vel[j] = vj
		events.append([EV_BALL, i, j, vn])
		pos[i] = pi_c + vi * s
		pos[j] = pj_c + vj * s
	d = pos[j] - pos[i]
	var dl := d.length()
	if dl < 2.0 * R:
		var nn := d / dl if dl > 1e-9 else Vector2.RIGHT
		var push := (2.0 * R - dl) * 0.5 + 1e-7
		pos[i] -= nn * push
		pos[j] += nn * push


func _rail(i: int, k: int) -> void:
	var a := seg_a[k]
	var ab := seg_b[k] - a
	var p: Vector2 = pos[i]
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	var q := a + ab * t
	var dd := p - q
	var l2 := dd.length_squared()
	if l2 >= R * R or l2 < 1e-14:
		return
	var dist := sqrt(l2)
	var n := dd / dist
	var v: Vector2 = vel[i]
	var vn := v.dot(n)
	pos[i] = q + n * R
	if vn >= 0.0:
		return
	var w: Vector3 = spin[i]
	v -= n * vn * (1.0 + E_RAIL)
	# falso → çıkış açısı (bant sürtünmesi temas noktasındaki kaymayı azaltır)
	var tg := Vector2(-n.y, n.x)
	var slip := v.dot(tg) - R * w.z
	v += tg * (-RAIL_FRICTION * slip / 3.5)
	w.z += 2.5 * RAIL_FRICTION * slip / (3.5 * R)
	# yuvarlanma dönüşünün banda dik kısmı kısmen tersine döner
	var vr := Vector2(-R * w.y, R * w.x)
	var vrn := vr.dot(n)
	vr -= n * vrn * 1.6
	w.x = vr.y / R
	w.y = -vr.x / R
	vel[i] = v
	spin[i] = w
	events.append([EV_RAIL, i, k, -vn])


func _pocket(i: int, k: int) -> void:
	on_table[i] = false
	vel[i] = Vector2.ZERO
	spin[i] = Vector3.ZERO
	events.append([EV_POCKET, i, k, 0.0])


func _nearest_pocket(p: Vector2) -> int:
	var best := 0
	var bd := INF
	for k in pockets.size():
		var d := p.distance_squared_to(Vector2(pockets[k].x, pockets[k].y))
		if d < bd:
			bd = d
			best = k
	return best


func simulate(max_time: float) -> void:
	var t := 0.0
	while t < max_time:
		step()
		t += DT
		if not moving:
			break


func clone() -> PoolSim:
	var c := PoolSim.new(spec, false)
	c.seg_a = seg_a
	c.seg_b = seg_b
	c.pockets = pockets
	c.pocket_aim = pocket_aim
	c.mouths = mouths
	c._seg_lists = _seg_lists
	c.pos = pos.duplicate()
	c.vel = vel.duplicate()
	c.spin = spin.duplicate()
	c.on_table = on_table.duplicate()
	c.moving = moving
	return c


# ---------------------------------------------------------------- nişan çizgisi

## Beyaz topun dir yönünde ilk neye değeceği: {ghost, hit (-1 = bant), obj_dir, cue_dir, cut}
func aim_trace(from: Vector2, dir: Vector2) -> Dictionary:
	var d := dir.normalized()
	var best := 10.0
	var hit := -1
	var r2 := 4.0 * R * R
	for j in range(1, N):
		if not on_table[j]:
			continue
		var m := from - pos[j]
		var b := m.dot(d)
		var c := m.length_squared() - r2
		if c > 0.0 and b > 0.0:
			continue
		var disc := b * b - c
		if disc < 0.0:
			continue
		var t := maxf(-b - sqrt(disc), 0.0)
		if t < best:
			best = t
			hit = j
	var lim_x := HX - R
	var lim_y := HY - R
	var tb := 10.0
	if d.x > 1e-9:
		tb = minf(tb, (lim_x - from.x) / d.x)
	elif d.x < -1e-9:
		tb = minf(tb, (-lim_x - from.x) / d.x)
	if d.y > 1e-9:
		tb = minf(tb, (lim_y - from.y) / d.y)
	elif d.y < -1e-9:
		tb = minf(tb, (-lim_y - from.y) / d.y)
	tb = maxf(tb, 0.0)
	if tb < best:
		best = tb
		hit = -1
	var ghost := from + d * best
	var out := {"ghost": ghost, "hit": hit, "obj_dir": Vector2.ZERO, "cue_dir": Vector2.ZERO, "cut": 0.0}
	if hit >= 1:
		var n := (pos[hit] - ghost).normalized()
		out["obj_dir"] = n
		var tang := d - n * d.dot(n)
		out["cue_dir"] = tang.normalized() if tang.length() > 1e-4 else Vector2.ZERO
		out["cut"] = d.dot(n)
	return out
