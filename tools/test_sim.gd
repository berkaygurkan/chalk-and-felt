extends SceneTree
## Başsız fizik testi:  godot --headless --path . --script res://tools/test_sim.gd

var R := 0.028575
var HX := 1.27
var HY := 0.635


func lone(ball_pos: Dictionary) -> PoolSim:
	var s := PoolSim.new()
	for i in 16:
		s.on_table[i] = ball_pos.has(i)
		if ball_pos.has(i):
			s.pos[i] = ball_pos[i]
	return s


## Topun eksenden kaçıklığı (mm) taranır; iki yana ve iki hızda (0.8, 2.0 m/s) hepsi girdiği en büyük kaçıklık
func _tolerance(snk: bool, side: bool) -> int:
	var sp: Dictionary = TableSpec.SNOOKER12 if snk else TableSpec.POOL9
	var b := PoolSim.new(sp)
	var best := -1
	for mm in 41:
		var all_in := true
		for sgn in [-1.0, 1.0]:
			for v in [0.8, 2.0]:
				var s := PoolSim.new(sp)
				for i in s.N:
					s.on_table[i] = i == 0
				var d := Vector2(0, 1) if side else Vector2(1, 1).normalized()
				var start := Vector2(0.0, b.HY - 0.45) if side else Vector2(b.HX - 0.5, b.HY - 0.5)
				s.pos[0] = start + Vector2(-d.y, d.x) * (mm / 1000.0) * sgn
				s.shoot(d, v, 0, 0)
				if run(s) != [0]:
					all_in = false
		if not all_in:
			break
		best = mm
	return best


func lone_sn(ball_pos: Dictionary) -> PoolSim:
	var s := PoolSim.new(TableSpec.SNOOKER12)
	for i in s.N:
		s.on_table[i] = ball_pos.has(i)
		if ball_pos.has(i):
			s.pos[i] = ball_pos[i]
	return s


func run(s: PoolSim) -> Array[int]:
	var potted: Array[int] = []
	var t := 0.0
	while t < 20.0:
		s.step()
		t += PoolSim.DT
		for e in s.events:
			if e[0] == PoolSim.EV_POCKET:
				potted.append(e[1])
		s.events.clear()
		if not s.moving:
			break
	return potted


func _init() -> void:
	var ok := 0
	var total := 0
	# 1) düz vuruş köşeye
	var aim := Vector2(HX - 0.012, HY - 0.012)
	var ob := Vector2(0.5, 0.2)
	var d := (aim - ob).normalized()
	var s := lone({0: ob - d * 0.5, 1: ob})
	s.shoot(d, 2.0, 0, 0)
	var p := run(s)
	total += 1; if p.has(1): ok += 1
	print("1 düz köşe: ", p, "  beyaz=", s.pos[0])
	# 2) banda yapışık yuvarlanan top köşeye
	s = lone({0: Vector2(0.4, HY - R - 0.0005)})
	s.vel[0] = Vector2(1.5, 0); s.spin[0] = Vector3(0, -1.5 / R, 0); s.moving = true
	p = run(s)
	total += 1; if p == [0]: ok += 1
	print("2 bant boyu köşe: ", p, " son=", s.pos[0])
	# 3) orta cebe dik
	s = lone({0: Vector2(0.0, 0.0)})
	s.shoot(Vector2(0, 1), 1.5, 0, 0)
	p = run(s)
	total += 1; if p == [0]: ok += 1
	print("3 orta cep dik: ", p)
	# 4) orta cep — bant boyu geçiş (girmemeli ya da girebilir: bilgi)
	s = lone({0: Vector2(-0.5, HY - R - 0.0005)})
	s.vel[0] = Vector2(1.8, 0); s.spin[0] = Vector3(0, -1.8 / R, 0); s.moving = true
	p = run(s)
	print("4 orta cep yanından geçiş (bilgi): ", p, " son=", s.pos[0])
	# 5) alt vuruş (çekme) geri gelmeli, üst vuruş takip etmeli, orta vuruş ~durmalı
	var xs: Array[float] = []
	for v in [-0.4, 0.0, 0.4]:
		s = lone({0: Vector2(-0.5, 0.0), 1: Vector2(0.0, 0.0)})
		s.shoot(Vector2.RIGHT, 1.6, 0, v)
		for k in 480: s.step()
		xs.append(s.pos[0].x)
		print("5 vert=", v, " beyaz x=", snappedf(s.pos[0].x, 0.01))
	total += 1
	if xs[0] < xs[1] - 0.15 and xs[2] > xs[1] + 0.08:
		ok += 1
	# 6) bant falsosu: yukarı dik vuruş, sağ falso → sağa sekmeli
	s = lone({0: Vector2(0.3, 0.3)})
	s.shoot(Vector2(0, -1), 2.0, 0.4, 0)
	for k in 500: s.step()
	var after := s.vel[0]
	print("6 sağ falso bant dönüşü vel=", after)
	total += 1; if after.x > 0.05 and after.y > 0: ok += 1
	# 7) dağılım (break) istatistiği
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pot_sum := 0
	var tmax := 0.0
	var ms_sum := 0
	var scratch := 0
	var out := 0
	for k in 20:
		s = PoolSim.new()
		s.rack(rng)
		s.pos[0] = Vector2(-HX * 0.5, rng.randf_range(-0.1, 0.1))
		var dir := (Vector2(HX * 0.5, 0) - s.pos[0]).normalized()
		s.shoot(dir, 6.3, 0, -0.05)
		var t0 := Time.get_ticks_msec()
		var t := 0.0
		var pots := 0
		while t < 30.0:
			s.step(); t += PoolSim.DT
			for e in s.events:
				if e[0] == PoolSim.EV_POCKET:
					pots += 1
					if e[1] == 0: scratch += 1
			s.events.clear()
			if not s.moving: break
		ms_sum += Time.get_ticks_msec() - t0
		pot_sum += pots
		tmax = maxf(tmax, t)
		for i in 16:
			if s.on_table[i] and (absf(s.pos[i].x) > HX or absf(s.pos[i].y) > HY):
				out += 1
	print("7 break x20: ort cebe giren=", pot_sum / 20.0, " beyaz düşen=", scratch, " en uzun=", snappedf(tmax, 0.1), "s  ort hesap=", ms_sum / 20, "ms  masa dışı=", out)
	# 8) bot isabet oranı (her beceri için 30 vuruş, rastgele dağınık masa)
	for sk in [0.25, 0.6, 0.9]:
		var bot := PoolBot.new()
		bot.skill = sk
		var hits := 0
		var tries := 0
		var ms := 0
		rng.seed = 99
		for k in 30:
			s = PoolSim.new()
			for i in 16:
				s.on_table[i] = i < 8
				if i < 8:
					var q := Vector2.ZERO
					while true:
						q = Vector2(rng.randf_range(-HX + 0.06, HX - 0.06), rng.randf_range(-HY + 0.06, HY - 0.06))
						if s.is_free(q, i): break
					s.pos[i] = q
			var tg: Array[int] = [1, 2, 3, 4, 5, 6, 7]
			var t0 := Time.get_ticks_msec()
			var pl := bot.plan(s, tg, false, k)
			ms += Time.get_ticks_msec() - t0
			s.shoot(pl["dir"], pl["speed"], pl["side"], pl["vert"])
			var got := run(s)
			tries += 1
			for b in got:
				if b != 0: hits += 1; break
		print("8 bot beceri=", sk, " isabet=", hits, "/", tries, " ort düşünme=", ms / tries, "ms")
	# ---------------- snooker (12 ft, 52.5 mm top, yuvarlak çene)
	var sp := TableSpec.SNOOKER12
	var sr: float = sp["R"]
	var shx: float = sp["HX"]
	var shy: float = sp["HY"]
	# 9a) köşe cebine 45°'den ortalı top girer (yavaş → hızlı)
	var good := 0
	for v in [0.6, 1.2, 2.5, 4.5]:
		s = lone_sn({0: Vector2(shx - 0.5, shy - 0.5)})
		s.shoot(Vector2(1, 1).normalized(), v, 0, 0)
		p = run(s)
		if p == [0]: good += 1
	total += 1; if good == 4: ok += 1
	print("9a snooker köşe 45° ortalı: ", good, "/4 girdi")
	# 9b) isabet toleransı: 45° köşe ve dik orta cep için topun eksenden en çok kaç mm kaçıkken (iki yana, 2 hızda) hâlâ girdiği.
	# Snooker köşesi 8 toptan belirgin dar olmalı (8 top tol. × 0.8 altında, 8–25 mm). Geometrik pay: snooker (86−52.5)/2 = 16.8 mm,
	# 8 top (110−57)/2 = 26.4 mm; sıyıran top yuvarlak çeneden içeri döndüğü için ölçülen tolerans ikisinde de ~+7 mm fazla.
	var tol_s := _tolerance(true, false)
	var tol_p := _tolerance(false, false)
	var tol_ss := _tolerance(true, true)
	var tol_ps := _tolerance(false, true)
	total += 1; if tol_s >= 8 and tol_s <= 25 and tol_s < tol_p * 0.8: ok += 1
	print("9b isabet toleransı köşe: snooker ±", tol_s, " mm, 8 top ±", tol_p, " mm   orta: snooker ±", tol_ss, " mm, 8 top ±", tol_ps, " mm")
	total += 1; if tol_ss >= 8 and tol_ss <= tol_ps + 2: ok += 1   # orta cep: snooker ağzı (104) 8 topun boğazından (90) geniş, top küçük
	# 9d) yuvarlak çene segment uçlarında top masadan çıkmaz: 10 000 rastgele çene vuruşu
	var bad := 0
	var potted_n := 0
	var t1 := Time.get_ticks_msec()
	var base := PoolSim.new(sp)
	rng.seed = 5
	for k in 10000 if not OS.get_cmdline_user_args().has("--hizli") else 1500:
		var pk := rng.randi_range(0, 5)
		var aimp: Vector2 = base.pocket_aim[pk]
		var st := Vector2.ZERO
		while true:
			st = aimp + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.08, 0.45)
			if absf(st.x) < shx - sr - 0.002 and absf(st.y) < shy - sr - 0.002: break
		s = lone_sn({0: st})
		var dir := (aimp + Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06)) - st).normalized()
		s.shoot(dir, rng.randf_range(0.4, 8.0), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5))
		var tt := 0.0
		var worst := 1.0
		while tt < 10.0:
			s.step(); tt += PoolSim.DT
			s.events.clear()
			if not s.on_table[0] or not s.moving: break
			if absf(s.pos[0].x) > shx - 0.2 or absf(s.pos[0].y) > shy - 0.2:
				for q in s.seg_a.size():
					var cp := Geometry2D.get_closest_point_to_segment(s.pos[0], s.seg_a[q], s.seg_b[q])
					worst = minf(worst, cp.distance_to(s.pos[0]))
		if not s.on_table[0]:
			potted_n += 1
		elif absf(s.pos[0].x) > shx + 0.2 or absf(s.pos[0].y) > shy + 0.2 or worst < sr - 0.004:
			bad += 1
			if bad <= 3: print("   taşan: başlangıç ", st, " yön ", dir, " son ", s.pos[0], " en derin ", sr - worst)
	total += 1; if bad == 0: ok += 1
	print("9d snooker 10000 çene vuruşu: masadan taşan/çene içinde kalan=", bad, " cebe giren=", potted_n, " (", Time.get_ticks_msec() - t1, " ms)")
	# 9e) snooker açılış (break-off) hesap süresi ve masa dışı
	var srng := RandomNumberGenerator.new()
	srng.seed = 3
	var sms := 0
	var sout := 0
	for k in 5:
		s = PoolSim.new(sp)
		var rl := Snooker.new(15)
		rl.rack(s, srng)
		s.pos[0] = Vector2(Snooker.BAULK_X, 0.2)
		s.shoot((s.pos[Snooker.RED0 + 14] + Vector2(0, 0.045) - s.pos[0]).normalized(), 5.5, 0.0, 0.0)
		var t0 := Time.get_ticks_msec()
		s.simulate(40.0)
		sms += Time.get_ticks_msec() - t0
		for i in s.N:
			if s.on_table[i] and (absf(s.pos[i].x) > shx or absf(s.pos[i].y) > shy):
				sout += 1
	print("9e snooker açılış x5: ort hesap=", sms / 5, "ms masa dışı=", sout)
	print("SONUÇ: ", ok, "/", total, " test geçti")
	quit()
