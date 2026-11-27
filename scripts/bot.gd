class_name PoolBot
extends RefCounted
## Basit ama düşünen rakip: her (top, cep) çifti için "hayalet top" vuruşunu hesaplar,
## yolu açık olanları sıralar, en iyilerini fizik kopyasında gerçekten dener, sonra
## beceriye göre biraz hata ekleyip vurur. Arka planda (iş parçacığında) çalışır.

var skill := 0.6   # 0 kolay … 1 zor (eski bot; level 0/1 bunu kullanır)
## Zorluk: 0 Kolay, 1 Orta (eski bot, skill 0.25 / 0.9), 2 Zor, 3 Pro (plan_v2: beklenen değer + örnekleme)
var level := 1:
	set(v):
		level = v
		skill = [0.25, 0.9, 1.0, 1.0][clampi(v, 0, 3)]
var parallel := true   # plan_v2 simlerini WorkerThreadPool grubunda koş (sonuç iş sırasından bağımsız → deterministik)
var last_sims := 0     # son plan_v2'nin sim sayısı (test)
const PLACE_POOL_LOW := 24.0   # top eldeyken: skill 0 iken en iyi 24 yerden biri, skill 1 iken en iyisi


static func path_clear(sim: PoolSim, a: Vector2, b: Vector2, ignore: Array) -> bool:
	var ab := b - a
	var l2 := ab.length_squared()
	var R := sim.R
	var lim := (2.0 * R - 0.001) * (2.0 * R - 0.001)
	for j in sim.N:
		if not sim.on_table[j] or ignore.has(j):
			continue
		var t := 0.0 if l2 < 1e-9 else clampf((sim.pos[j] - a).dot(ab) / l2, 0.0, 1.0)
		if (sim.pos[j] - (a + ab * t)).length_squared() < lim:
			return false
	return true


static func candidates(sim: PoolSim, targets: Array[int], cue: Vector2) -> Array:
	var out: Array = []
	var R := sim.R
	for b in targets:
		if not sim.on_table[b]:
			continue
		var bp: Vector2 = sim.pos[b]
		for k in sim.pockets.size():
			var aim: Vector2 = sim.pocket_aim[k]
			var to_p := aim - bp
			var d2 := to_p.length()
			if d2 < 1e-4:
				continue
			var dp := to_p / d2
			if PoolSim.is_side_pocket(k):
				if absf(dp.y) < 0.55:
					continue
			elif dp.dot(Vector2(signf(aim.x), signf(aim.y)).normalized()) < 0.4:
				continue
			var ghost := bp - dp * 2.0 * R
			if absf(ghost.x) > sim.HX - R or absf(ghost.y) > sim.HY - R:
				continue
			var tg := ghost - cue
			var d1 := tg.length()
			if d1 < 1e-4:
				continue
			var dc := tg / d1
			var cosc := dc.dot(dp)
			if cosc < 0.25:
				continue
			if not path_clear(sim, cue, ghost, [0, b]) or not path_clear(sim, bp, aim, [b]):
				continue
			var score := cosc * cosc * cosc / (0.5 + d1 + 1.5 * d2)
			var vo := sqrt(2.0 * sim.MU_ROLL * PoolSim.G * (d2 + 0.3)) * 1.8 + 0.35
			var spd := clampf(vo / maxf(cosc, 0.35) * 1.1 + d1 * 0.35, 0.7, 5.5)
			out.append({"dir": dc, "speed": spd, "side": 0.0, "vert": 0.0, "target": b, "pocket": k, "score": score})
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["score"]) > float(y["score"]))
	return out


## Fizik kopyasında dener: hedef cebe girdi mi, faul var mı; sonraki vuruş için pozisyon puanı
static func verify(sim: PoolSim, c: Dictionary, targets: Array[int]) -> float:
	var s := sim.clone()
	s.shoot(c["dir"], c["speed"], c["side"], c["vert"])
	var first := -1
	var t := 0.0
	var potted: Array[int] = []
	while t < 12.0:
		s.step()
		t += PoolSim.DT
		for e in s.events:
			if e[0] == PoolSim.EV_BALL and first == -1 and (e[1] == 0 or e[2] == 0):
				first = e[2] if e[1] == 0 else e[1]
			elif e[0] == PoolSim.EV_POCKET:
				potted.append(e[1])
		s.events.clear()
		if not s.moving:
			break
	var tgt: int = c["target"]
	if first != tgt or not potted.has(tgt) or potted.has(0):
		return 0.0
	if potted.has(8) and tgt != 8:
		return 0.0
	var nxt: Array[int] = []
	for b in targets:
		if s.on_table[b]:
			nxt.append(b)
	if nxt.is_empty() and s.on_table[8]:
		nxt.append(8)
	var follow := candidates(s, nxt, s.pos[0])
	var pos_score := 0.0
	if not follow.is_empty():
		pos_score = float(follow[0]["score"])
	return 1.0 + float(c["score"]) + 2.0 * pos_score


static func safety(sim: PoolSim, targets: Array[int]) -> Dictionary:
	var cue: Vector2 = sim.pos[0]
	var best := -1
	var bd := INF
	for b in targets:
		var d := cue.distance_to(sim.pos[b])
		if d < bd and path_clear(sim, cue, sim.pos[b], [0, b]):
			bd = d
			best = b
	if best == -1 and not targets.is_empty():
		best = targets[0]
	var dir := Vector2.RIGHT if best == -1 else (sim.pos[best] - cue).normalized()
	return {"dir": dir, "speed": 1.8, "side": 0.0, "vert": 0.0, "target": best, "pocket": -1, "score": 0.0}


## Ana giriş: top eldeyse önce beyazın yerini seçer
func plan(sim: PoolSim, targets: Array[int], ball_in_hand: bool, seed_v: int, ctx: Dictionary = {}) -> Dictionary:
	if level >= 2:
		return plan_v2(sim, targets, ball_in_hand, seed_v, ctx)
	if ctx.has("want"):
		return plan_snooker(sim, targets, ball_in_hand, seed_v, ctx)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var work := sim.clone()
	var place := Vector2.INF
	if ball_in_hand:
		var spots: Array = []   # [puan, konum]; düşük becerili bot en iyi yeri değil, iyiler arasından rastgele birini seçer
		for ix in 13:
			for iy in 7:
				var p := Vector2(-work.HX + 0.12 + ix * (2.0 * work.HX - 0.24) / 12.0,
						-work.HY + 0.1 + iy * (2.0 * work.HY - 0.2) / 6.0)
				if not work.is_free(p, 0):
					continue
				var cs := candidates(work, targets, p)
				var sc := 0.0 if cs.is_empty() else float(cs[0]["score"])
				spots.append([sc, p])
		if not spots.is_empty():
			spots.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
			var k := clampi(int(lerpf(PLACE_POOL_LOW, 1.0, skill)), 1, spots.size())
			place = spots[rng.randi_range(0, k - 1)][1]
		if place == Vector2.INF:
			place = Vector2(-work.HX * 0.5, 0.0)
			while not work.is_free(place, 0):
				place.y += 0.03
		work.pos[0] = place
		work.on_table[0] = true
	var cands := candidates(work, targets, work.pos[0])
	var best := {}
	var best_v := 0.0
	var tries := 2 + int(skill * 5.0)
	for i in mini(tries, cands.size()):
		# hız × üst/alt vuruş varyantları (beyazı cebe kaçırmamak ve pozisyon almak için)
		for mult in [1.0, 1.4, 0.8]:
			for vert in [0.0, -0.3, 0.3]:
				var c: Dictionary = cands[i].duplicate()
				c["speed"] = clampf(float(c["speed"]) * mult * (1.12 if vert < 0.0 else 1.0), 0.6, 6.0)
				c["vert"] = vert
				var v := verify(work, c, targets)
				if v > best_v:
					best_v = v
					best = c
	if best.is_empty():
		best = cands[0].duplicate() if not cands.is_empty() else safety(work, targets)
	# beceriye göre insanca hata
	var err_deg := lerpf(2.9, 0.55, pow(skill, 0.5))
	best["dir"] = (best["dir"] as Vector2).rotated(deg_to_rad(err_deg) * rng.randfn() * 0.6)
	best["speed"] = float(best["speed"]) * (1.0 + rng.randfn() * lerpf(0.08, 0.04, skill))
	best["place"] = place
	return best


# ================================================================ snooker
# ctx: {want: Snooker.want, zone: GameRules.Zone (top elde ise), break: bool}

## Vuruştan sonra (hedef girdiyse) sıradaki hedef toplar
static func _sn_next(s: PoolSim, want: int) -> Array[int]:
	var out: Array[int] = []
	if want == Snooker.WANT_RED:
		for c in range(1, 7):
			if s.on_table[c]:
				out.append(c)
	elif want == Snooker.WANT_COLOR:
		for i in range(Snooker.RED0, s.N):
			if s.on_table[i]:
				out.append(i)
		if out.is_empty() and s.on_table[1]:
			out.append(1)
	elif want < 6 and s.on_table[want + 1]:
		out.append(want + 1)
	return out


## Rakibin (hiçbir şey girmezse) vuracağı toplar
static func _sn_opp_targets(s: PoolSim, want: int) -> Array[int]:
	var out: Array[int] = []
	if want <= 0:
		for i in range(Snooker.RED0, s.N):
			if s.on_table[i]:
				out.append(i)
		if out.is_empty():
			for c in range(1, 7):
				if s.on_table[c]:
					out.append(c)
					break
	elif s.on_table[want]:
		out.append(want)
	return out


## Fizik kopyasında vur: {first, pots, sim}
static func _sn_run(sim: PoolSim, c: Dictionary) -> Dictionary:
	var s := sim.clone()
	s.shoot(c["dir"], c["speed"], c["side"], c["vert"])
	var first := -1
	var t := 0.0
	var potted: Array[int] = []
	while t < 14.0:
		s.step()
		t += PoolSim.DT
		for e in s.events:
			if e[0] == PoolSim.EV_BALL and first == -1 and (e[1] == 0 or e[2] == 0):
				first = e[2] if e[1] == 0 else e[1]
			elif e[0] == PoolSim.EV_POCKET:
				potted.append(e[1])
		s.events.clear()
		if not s.moving:
			break
	return {"first": first, "pots": potted, "sim": s}


## Snooker yasallığı: ilk değen hedeflerden biri, giren her top yasal, beyaz girmedi
static func _sn_legal(r: Dictionary, targets: Array[int], want: int) -> bool:
	var first: int = r["first"]
	if first == -1 or not targets.has(first):
		return false
	for b in r["pots"]:
		if b == 0:
			return false
		if want == Snooker.WANT_RED:
			if not Snooker.is_red(b):
				return false
		elif b != first:
			return false
	return true


static func _sn_best_follow(s: PoolSim, nxt: Array[int]) -> float:
	var best := 0.0
	for f in candidates(s, nxt, s.pos[0]):
		best = maxf(best, float(f["score"]) * (1.0 + 0.12 * Snooker.value_of(f["target"])))
	return best


static func verify_snooker(sim: PoolSim, c: Dictionary, targets: Array[int], want: int) -> float:
	var r := _sn_run(sim, c)
	var tgt: int = c["target"]
	if r["first"] != tgt or not (r["pots"] as Array).has(tgt) or not _sn_legal(r, targets, want):
		return 0.0
	var s: PoolSim = r["sim"]
	var pos_score := _sn_best_follow(s, _sn_next(s, want))
	return (1.0 + 0.1 * Snooker.value_of(tgt)) * (1.0 + float(c["score"])) + 2.0 * pos_score


## Güvenlik: hedef topa farklı kalınlık ve hızlarda değ; yasal olanlar arasında rakibe en zor masayı bırakanı seç
func safety_snooker(sim: PoolSim, targets: Array[int], want: int, rng: RandomNumberGenerator) -> Dictionary:
	var cue: Vector2 = sim.pos[0]
	var R := sim.R
	var order := targets.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool: return cue.distance_squared_to(sim.pos[a]) < cue.distance_squared_to(sim.pos[b]))
	var n_t := 2 + int(skill * 1.5)
	var picks: Array[int] = []
	for b in order:
		if picks.size() >= n_t:
			break
		picks.append(b)
	if order.size() > n_t:   # uzaktaki bir topu da dene (açılış: üçgenin kenarı)
		picks.append(order[rng.randi_range(n_t, order.size() - 1)])
	var fulls := [-0.8, -0.45, 0.45, 0.8] if skill < 0.5 else [-0.85, -0.6, -0.3, 0.3, 0.6, 0.85]
	var speeds := [1.3, 2.5]
	var tries: Array = []   # [top, kalınlık, hız]
	for b in picks:
		for f in fulls:
			for spd in speeds:
				tries.append([b, f, spd])
	# hesap bütçesi (Zor ≤ ~1.5 sn): fazlaysa eşit aralıklı alt küme
	var budget := int(14.0 + 20.0 * skill)
	if tries.size() > budget:
		var sub: Array = []
		for k in budget:
			sub.append(tries[int(float(k) * tries.size() / budget)])
		tries = sub
	var best := {}
	var best_v := -INF
	for tr in tries:
		var b: int = tr[0]
		var to: Vector2 = sim.pos[b] - cue
		var dl := to.length()
		if dl < 1e-4:
			continue
		var perp := Vector2(-to.y, to.x) / dl
		var aim: Vector2 = sim.pos[b] + perp * float(tr[1]) * 2.0 * R
		var dir := (aim - cue).normalized()
		var c := {"dir": dir, "speed": float(tr[2]) * (1.0 + 0.25 * dl), "side": 0.0, "vert": 0.0, "target": b, "pocket": -1, "score": 0.0}
		var r := _sn_run(sim, c)
		if not _sn_legal(r, targets, want):
			continue
		var s: PoolSim = r["sim"]
		var v := 0.0
		if not (r["pots"] as Array).is_empty():
			v = 1.0   # güvenlik oynarken top da girdiyse daha iyi
		var opp := _sn_opp_targets(s, want)
		var oc := candidates(s, opp, s.pos[0])
		var ob := 0.0 if oc.is_empty() else float(oc[0]["score"])
		var near := INF
		var hidden := true
		for t in opp:
			near = minf(near, s.pos[0].distance_to(s.pos[t]))
			if path_clear(s, s.pos[0], s.pos[t], [0, t]):
				hidden = false
		v += -4.0 * ob + 0.25 * minf(near, 1.6) + (0.6 if hidden else 0.0)
		if v > best_v:
			best_v = v
			best = c
	if best.is_empty():
		return safety(sim, targets)
	return best


## Snooker faulünden sonra botun seçimi: kolay sokuş varsa "play"; yoksa miss'te "replace" (toplar geri, rakip yeniden),
## değilse "again" (rakip bu zor konumdan oynasın). opts: rules.judge sonucu "options".
func after_foul_choice(sim: PoolSim, targets: Array[int], opts: Array) -> String:
	if level >= 2:
		return _after_foul_v2(sim, targets, opts)
	var cs := candidates(sim, targets, sim.pos[0]) if sim.on_table[0] else []
	var best := 0.0 if cs.is_empty() else float(cs[0]["score"])
	var pot_min := lerpf(0.13, 0.06, skill)
	if best >= pot_min * 1.5:
		return "play"
	if opts.has("replace"):
		return "replace"
	if best < pot_min * 0.5 and opts.has("again"):
		return "again"
	return "play"


func plan_snooker(sim: PoolSim, targets: Array[int], ball_in_hand: bool, seed_v: int, ctx: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var want: int = ctx["want"]
	var work := sim.clone()
	var place := Vector2.INF
	if ball_in_hand:
		# D içinde 9 nokta
		var spots: Array = []
		var cen := Vector2(Snooker.BAULK_X, 0.0)
		var pts: Array[Vector2] = [cen + Vector2(-0.03, 0.0)]
		for rr in [0.14, 0.27]:
			for a in [100.0, 145.0, 215.0, 260.0]:
				pts.append(cen + Vector2.from_angle(deg_to_rad(a)) * rr)
		for p in pts:
			if not work.is_free(p, 0):
				continue
			var cs := candidates(work, targets, p)
			var sc := 0.0 if cs.is_empty() else float(cs[0]["score"])
			spots.append([sc, p])
		if not spots.is_empty():
			spots.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
			var k := clampi(int(lerpf(4.0, 1.0, skill)), 1, spots.size())
			place = spots[rng.randi_range(0, k - 1)][1]
			if float(spots[0][0]) <= 0.0:   # sokacak top yok (ör. açılış): baulk çizgisinde, sarı ile kahve arası
				place = cen + Vector2(-0.01, 0.17 if rng.randf() < 0.5 else -0.17)
				if not work.is_free(place, 0):
					place = spots[0][1]
		if place == Vector2.INF:
			place = cen + Vector2(-0.1, 0.0)
			while not work.is_free(place, 0):
				place.y += 0.03
		work.pos[0] = place
		work.on_table[0] = true
	var cands := candidates(work, targets, work.pos[0])
	for c in cands:
		c["score"] = float(c["score"]) * (1.0 + 0.15 * Snooker.value_of(c["target"]))
	cands.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["score"]) > float(y["score"]))
	var best := {}
	var best_v := 0.0
	var tries := 2 + int(skill * 3.0)
	for i in mini(tries, cands.size()):
		for mult in [1.0, 1.35, 0.8]:
			for vert in [0.0, -0.3, 0.3]:
				var c: Dictionary = cands[i].duplicate()
				c["speed"] = clampf(float(c["speed"]) * mult * (1.12 if vert < 0.0 else 1.0), 0.6, 6.0)
				c["vert"] = vert
				var v := verify_snooker(work, c, targets, want)
				if v > best_v:
					best_v = v
					best = c
	var pot_min := lerpf(0.13, 0.06, skill)   # bundan zor vuruşlarda güvenlik oyna
	var is_safety := false
	if best.is_empty() or float(best["score"]) < pot_min:
		best = safety_snooker(work, targets, want, rng)
		is_safety = true
	var err_deg := lerpf(2.9, 0.55, pow(skill, 0.5)) * 0.6
	if is_safety:
		err_deg *= 0.6   # ince değiş: açı hatası daha az önemli ama yine de var
	best["dir"] = (best["dir"] as Vector2).rotated(deg_to_rad(err_deg) * rng.randfn() * 0.6)
	best["speed"] = float(best["speed"]) * (1.0 + rng.randfn() * lerpf(0.08, 0.04, skill))
	best["place"] = place
	best["safety"] = is_safety
	return best


# ================================================================ v2 (Zor / Pro)
# Beklenen değer: EV = p·[V + w_pos·Sonraki] − (1−p)·w_risk·RakipFırsatı − faul_payı·Ceza.
# p: nişan sapması {−2,−1,0,+1,+2}·σ ızgarasında (ağırlık .06 .24 .40 .24 .06) fizik kopyası; rastgelelik yok.
# Sonraki / RakipFırsatı: masadaki adayların en büyük p_est·V'si (geometrik tahmin, sim yok).

const V2_OFFS := [-2.0, -1.0, 1.0, 2.0]   # nominal (0) ayrıca
const V2_OFFW := [0.06, 0.24, 0.24, 0.06]
const V2_W0 := 0.40
const V2_LOSS := 30.0     # 8 top: oyunu kaybettiren vuruş (8 yanlış/erken cebe)
const V2_CEZA8 := 3.0     # 8 top faul: rakibe top elde (iyi rakip çoğu kez masayı bitirir)


func _prm() -> Dictionary:
	if level >= 3:
		return {"n": 8, "side": true, "m": 6, "steps": 2, "w_pos": 1.0, "w_risk": 1.0, "budget": 150,
				"sig8": 0.06, "sigsn": 0.035, "pow": 0.015, "open": true}
	return {"n": 5, "side": false, "m": 3, "steps": 1, "w_pos": 0.6, "w_risk": 0.6, "budget": 75,
			"sig8": 0.17, "sigsn": 0.09, "pow": 0.03, "open": false}


static func _erf(x: float) -> float:
	var sg := signf(x)
	x = absf(x)
	var t := 1.0 / (1.0 + 0.3275911 * x)
	var y := 1.0 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - 0.284496736) * t + 0.254829592) * t * exp(-x * x)
	return sg * y


## Geometrik sokma olasılığı: σ (rad) nişan hatasıyla hedef topun cebe girme şansı
static func p_est(sim: PoolSim, c: Dictionary, cue: Vector2, sig: float) -> float:
	var b: int = c["target"]
	var k: int = c["pocket"]
	if b < 0 or k < 0:
		return 0.0
	var R := sim.R
	var bp: Vector2 = sim.pos[b]
	var aim: Vector2 = sim.pocket_aim[k]
	var to_p := aim - bp
	var d2 := maxf(to_p.length(), 0.01)
	var dp := to_p / d2
	var ghost := bp - dp * 2.0 * R
	var d1 := maxf(cue.distance_to(ghost), 0.01)
	var cosc := maxf((ghost - cue).normalized().dot(dp), 0.15)
	var jr: float = sim.spec.get("jaw_r", 0.0)
	var half: float
	var ecos: float
	if PoolSim.is_side_pocket(k):
		half = sim.SIDE_HALF - 0.3 * jr
		ecos = absf(dp.y)
	else:
		half = 0.7071 * (sim.CORNER_CUT + 0.121 * jr)
		ecos = dp.dot(Vector2(signf(aim.x), signf(aim.y)).normalized())
	var theta := atan(maxf(half - R, 0.002) * maxf(ecos, 0.1) / d2)
	var s_ob := maxf(sig * d1 / (2.0 * R * cosc), 1e-6)
	return _erf(theta / (1.41421356 * s_ob))


## Fizik kopyasında vur: {first, rail (ilk temastan sonra bant), pots, pk (cep), sim}
static func _run2(sim: PoolSim, c: Dictionary) -> Dictionary:
	var s := sim.clone()
	s.shoot(c["dir"], c["speed"], c["side"], c["vert"])
	var first := -1
	var rail := false
	var pots: Array[int] = []
	var pk: Array[int] = []
	var t := 0.0
	while t < 14.0:
		s.step()
		t += PoolSim.DT
		for e in s.events:
			if e[0] == PoolSim.EV_BALL:
				if first == -1 and (e[1] == 0 or e[2] == 0):
					first = e[2] if e[1] == 0 else e[1]
			elif e[0] == PoolSim.EV_RAIL:
				if first != -1:
					rail = true
			elif e[0] == PoolSim.EV_POCKET:
				pots.append(e[1])
				pk.append(e[2])
		s.events.clear()
		if not s.moving:
			break
	return {"first": first, "rail": rail, "pots": pots, "pk": pk, "sim": s}


## Vuruş listesini koş (paralel); sonuç dizisi vuruş sırasında
func _batch(base: PoolSim, shots: Array) -> Array:
	var res := []
	res.resize(shots.size())
	if shots.is_empty():
		return res
	last_sims += shots.size()
	if parallel and shots.size() > 1:
		var f := func(i: int) -> void:
			res[i] = _run2(base, shots[i])
		var id := WorkerThreadPool.add_group_task(f, shots.size(), -1, true, "bot")
		WorkerThreadPool.wait_for_group_task_completion(id)
	else:
		for i in shots.size():
			res[i] = _run2(base, shots[i])
	return res


# ---------------------------------------------------------------- durum (8 top / snooker)
# st: {sn: bool, T: Array[int], want (snooker), open, on8, g (8 top grubu)}

static func _state(_sim: PoolSim, T: Array[int], ctx: Dictionary) -> Dictionary:
	if ctx.has("want"):
		return {"sn": true, "T": T, "want": int(ctx["want"])}
	var lo := false
	var hi := false
	for b in T:
		if b < 8:
			lo = true
		elif b > 8:
			hi = true
	var on8 := T.size() == 1 and T[0] == 8
	var g := 3 if on8 else (0 if (lo and hi) else (1 if lo else 2))
	return {"sn": false, "T": T, "open": lo and hi, "on8": on8, "g": g}


static func _val(st: Dictionary, b: int) -> float:
	if st["sn"]:
		return float(Snooker.value_of(b))
	return 3.0 if b == 8 else 1.0


## Masadaki en iyi fırsat: max p_est·V
static func _chance(s: PoolSim, T: Array[int], st: Dictionary, sig: float) -> float:
	if T.is_empty():
		return 0.0
	if not s.on_table[0]:
		var mv := 0.0
		for b in T:
			mv = maxf(mv, _val(st, b))
		return 0.6 * mv   # beyaz cepte: kabaca (top elde / D)
	var best := 0.0
	for c in candidates(s, T, s.pos[0]):
		best = maxf(best, p_est(s, c, s.pos[0], sig) * _val(st, c["target"]))
	return best


## Kaçarsa rakibin vuracağı toplar
static func _opp_targets(s: PoolSim, st: Dictionary) -> Array[int]:
	if st["sn"]:
		return _sn_opp_targets(s, st["want"])
	var out: Array[int] = []
	var g: int = st["g"]
	for i in range(1, 16):
		if i == 8 or not s.on_table[i]:
			continue
		if st["open"] or st["on8"] or EightBall.group_of(i) != g:
			out.append(i)
	if out.is_empty() and s.on_table[8]:
		out.append(8)
	return out


## Sonuç sınıflama: {succ, V, foul, ceza, st2 (başarıdan sonraki durum)}
static func _outcome(st: Dictionary, r: Dictionary, c: Dictionary) -> Dictionary:
	var pots: Array = r["pots"]
	var first: int = r["first"]
	var T: Array[int] = st["T"]
	var s: PoolSim = r["sim"]
	var out := {"succ": false, "V": 0.0, "foul": false, "ceza": 0.0, "st2": {}}
	var objs: Array[int] = []
	for b in pots:
		if b != 0:
			objs.append(b)
	if st["sn"]:
		var want: int = st["want"]
		if not _sn_legal(r, T, want):
			var pen := 4
			if int(c["target"]) > 0:
				pen = maxi(pen, Snooker.value_of(c["target"]))
			if first > 0:
				pen = maxi(pen, Snooker.value_of(first))
			for b in objs:
				pen = maxi(pen, Snooker.value_of(b))
			out["foul"] = true
			out["ceza"] = float(mini(pen, 7))
			return out
		if objs.is_empty():
			return out
		var v := 0.0
		for b in objs:
			v += float(Snooker.value_of(b))
		var w2 := want
		if want == Snooker.WANT_RED:
			w2 = Snooker.WANT_COLOR
		elif want == Snooker.WANT_COLOR:
			var reds := false
			for i in range(Snooker.RED0, s.N):
				if s.on_table[i]:
					reds = true
			w2 = Snooker.WANT_RED if reds else 1
		else:
			w2 = want + 1
		out["succ"] = true
		out["V"] = v
		out["st2"] = {"sn": true, "T": _sn_next(s, want), "want": w2}
		return out
	# 8 top
	var foul: bool = pots.has(0) or first == -1 or not T.has(first)
	if not foul and objs.is_empty() and not r["rail"]:
		foul = true
	if objs.has(8):
		var ok8: bool = st["on8"] and not foul and int(c["target"]) == 8 and int((r["pk"] as Array)[pots.find(8)]) == int(c["pocket"])
		if ok8:
			var none: Array[int] = []
			out["succ"] = true
			out["V"] = 3.0
			out["st2"] = {"sn": false, "T": none, "open": false, "on8": false, "g": 3, "won": true}
		else:
			out["foul"] = true
			out["ceza"] = V2_LOSS
		return out
	if foul:
		out["foul"] = true
		out["ceza"] = V2_CEZA8
		return out
	var own: Array[int] = []
	for b in objs:
		if st["open"] or EightBall.group_of(b) == int(st["g"]):
			own.append(b)
	if own.is_empty():
		return out
	var g2: int = EightBall.group_of(own[0]) if st["open"] else int(st["g"])
	var nx: Array[int] = []
	for i in range(1, 16):
		if i != 8 and s.on_table[i] and EightBall.group_of(i) == g2:
			nx.append(i)
	if nx.is_empty() and s.on_table[8]:
		nx.append(8)
	out["succ"] = true
	out["V"] = float(own.size())
	out["st2"] = {"sn": false, "T": nx, "open": false, "on8": nx.size() == 1 and nx[0] == 8, "g": g2}
	return out


## 8 top (Pro): açık cebi olan top sayısı (grup g)
static func _open_count(s: PoolSim, g: int) -> int:
	var n := 0
	for b in range(1, 16):
		if b == 8 or not s.on_table[b] or EightBall.group_of(b) != g:
			continue
		var bp: Vector2 = s.pos[b]
		for k in s.pockets.size():
			var aim: Vector2 = s.pocket_aim[k]
			var dp := (aim - bp).normalized()
			if PoolSim.is_side_pocket(k):
				if absf(dp.y) < 0.55:
					continue
			elif dp.dot(Vector2(signf(aim.x), signf(aim.y)).normalized()) < 0.4:
				continue
			if path_clear(s, bp, aim, [b]):
				n += 1
				break
	return n


static func _open_diff(s: PoolSim, g: int) -> int:
	if g != 1 and g != 2:
		return 0
	return _open_count(s, g) - _open_count(s, 3 - g)


## Bir sonucun değeri (örnek başına)
func _value(st: Dictionary, o: Dictionary, r: Dictionary, P: Dictionary, sig: float, base_diff: Dictionary) -> float:
	var s: PoolSim = r["sim"]
	if o["succ"]:
		var st2: Dictionary = o["st2"]
		if st2.get("won", false):
			return float(o["V"])
		var v: float = float(o["V"]) + float(P["w_pos"]) * _chance(s, st2["T"], st2, sig)
		if P["open"] and not st["sn"]:
			var g2: int = st2["g"]
			var before: int = 0 if st["open"] else int(base_diff.get(g2, 0))
			v += 0.3 * float(_open_diff(s, g2) - before)
		return v
	var cost := float(P["w_risk"]) * _chance(s, _opp_targets(s, st), st, sig)
	if o["foul"]:
		cost += float(o["ceza"])
	return -cost


# ---------------------------------------------------------------- güvenlik / kaçış adayları

static func _safety_shots(s: PoolSim, T: Array[int], budget: int, sn: bool) -> Array:
	if budget <= 0 or T.is_empty():
		return []
	var cue: Vector2 = s.pos[0]
	var R := s.R
	var order := T.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool: return cue.distance_squared_to(s.pos[a]) < cue.distance_squared_to(s.pos[b]))
	var direct: Array = []
	var kicks: Array = []
	var n_t := 0
	for b in order:
		if n_t >= 3:
			break
		var to: Vector2 = s.pos[b] - cue
		var dl := to.length()
		if dl < 1e-4:
			continue
		n_t += 1
		var perp := Vector2(-to.y, to.x) / dl
		for f in [-0.85, -0.6, -0.3, 0.0, 0.3, 0.6, 0.85]:
			var aim: Vector2 = s.pos[b] + perp * float(f) * 2.0 * R
			if not path_clear(s, cue, aim - (aim - cue).normalized() * 2.0 * R, [0, b]):
				continue
			for spd in [1.3, 2.5]:
				direct.append({"dir": (aim - cue).normalized(), "speed": float(spd) * (1.0 + 0.25 * dl) * (1.0 if sn else 0.9),
						"side": 0.0, "vert": 0.0, "target": b, "pocket": -1, "score": 0.0, "safety": true})
	# tek bant kaçış: bant noktası, bandın normal hızı e ile azalttığı varsayımıyla (e_eff 0.6 / 0.85)
	var lims := [s.HX - R, s.HY - R]
	n_t = 0
	for b in order:
		if n_t >= 6:
			break
		n_t += 1
		var bp: Vector2 = s.pos[b]
		for mi in 4:
			var ax := 0 if mi < 2 else 1
			var L: float = lims[ax] * (1.0 if mi % 2 == 0 else -1.0)
			var a := absf(L - cue[ax])
			var bb := absf(L - bp[ax])
			if a < 0.01 or bb < 0.01:
				continue
			for e_eff in [0.6, 0.85]:
				var k: float = bb / (e_eff * a)
				var tc: float = (bp[1 - ax] + cue[1 - ax] * k) / (1.0 + k)
				var bank := Vector2(L, tc) if ax == 0 else Vector2(tc, L)
				# bant noktası cep ağzında olmasın
				if absf(bank.x) > s.HX - s.CORNER_CUT - R or absf(bank.y) > s.HY - s.CORNER_CUT - R:
					continue
				if ax == 1 and absf(bank.x) < s.SIDE_HALF + R:
					continue
				if not path_clear(s, cue, bank, [0]) or not path_clear(s, bank, bp, [0, b]):
					continue
				var dl := cue.distance_to(bank) + bank.distance_to(bp)
				for spd in [1.0, 1.6]:
					kicks.append({"dir": (bank - cue).normalized(), "speed": float(spd) * (1.0 + 0.3 * dl), "side": 0.0, "vert": 0.0,
							"target": b, "pocket": -1, "score": 0.0, "safety": true})
	var all := direct + kicks
	if all.is_empty():   # hiçbir yol yok (snooker'lı): 36 yönlü tarama, yasal olanı sim seçer
		for k in 36:
			for spd in [1.8, 3.0]:
				all.append({"dir": Vector2.RIGHT.rotated(TAU * k / 36.0), "speed": spd, "side": 0.0, "vert": 0.0,
						"target": -1, "pocket": -1, "score": 0.0, "safety": true})
	if all.size() > budget:
		var sub: Array = []
		for k in budget:
			sub.append(all[int(float(k) * all.size() / budget)])
		all = sub
	return all


# ---------------------------------------------------------------- top elde

func _place_v2(work: PoolSim, T: Array[int], st: Dictionary, sig: float, rng: RandomNumberGenerator, ctx: Dictionary) -> Vector2:
	var pts: Array[Vector2] = []
	if st["sn"]:
		var cen := Vector2(Snooker.BAULK_X, 0.0)
		pts.append(cen + Vector2(-0.03, 0.0))
		for rr in [0.08, 0.16, 0.23, 0.285]:
			for a in [90.0, 115.0, 140.0, 165.0, 195.0, 220.0, 245.0, 270.0]:
				pts.append(cen + Vector2.from_angle(deg_to_rad(a)) * rr)
	else:
		var kitchen: bool = int(ctx.get("zone", GameRules.Zone.ANY)) == GameRules.Zone.KITCHEN
		for ix in 13:
			for iy in 7:
				var p := Vector2(-work.HX + 0.12 + ix * (2.0 * work.HX - 0.24) / 12.0,
						-work.HY + 0.1 + iy * (2.0 * work.HY - 0.2) / 6.0)
				if kitchen and p.x > -work.HX * 0.5:
					continue
				pts.append(p)
	var best_v := 0.0
	var best := Vector2.INF
	var near_p := Vector2.INF
	var near_d := INF
	for p in pts:
		if not work.is_free(p, 0):
			continue
		var v := 0.0
		for c in candidates(work, T, p):
			v = maxf(v, p_est(work, c, p, sig) * _val(st, c["target"]))
		if v > best_v:
			best_v = v
			best = p
		for b in T:
			var dd := p.distance_to(work.pos[b])
			if dd < near_d:
				near_d = dd
				near_p = p
	if best != Vector2.INF:
		return best
	if st["sn"]:   # sokacak top yok (ör. açılış): baulk çizgisinde, sarı ile kahve arası
		var cen := Vector2(Snooker.BAULK_X, 0.0)
		var q := cen + Vector2(-0.01, 0.17 if rng.randf() < 0.5 else -0.17)
		if work.is_free(q, 0):
			return q
	if near_p != Vector2.INF:
		return near_p
	var place := Vector2(-work.HX * 0.5, 0.0)
	while not work.is_free(place, 0):
		place.y += 0.03
	return place


# ---------------------------------------------------------------- plan

func plan_v2(sim: PoolSim, targets: Array[int], ball_in_hand: bool, seed_v: int, ctx: Dictionary) -> Dictionary:
	var P := _prm()
	last_sims = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := _state(sim, targets, ctx)
	var sn: bool = st["sn"]
	var sig := deg_to_rad(float(P["sigsn"] if sn else P["sig8"]))
	var w_risk: float = P["w_risk"]
	var work := sim.clone()
	var place := Vector2.INF
	if ball_in_hand:
		place = _place_v2(work, targets, st, sig, rng, ctx)
		work.pos[0] = place
		work.on_table[0] = true
		work.vel[0] = Vector2.ZERO
		work.spin[0] = Vector3.ZERO
	var cue: Vector2 = work.pos[0]
	# 8 top Pro: grubun açık cep farkı (vuruş öncesi)
	var base_diff := {}
	if P["open"] and not sn and not st["open"]:
		var g: int = st["g"]
		if g == 1 or g == 2:
			base_diff[g] = _open_diff(work, g)
	# (2) kökler: p_est·V sırası
	var cands := candidates(work, targets, cue)
	for c in cands:
		c["pe"] = p_est(work, c, cue, sig)
		c["score"] = float(c["pe"]) * _val(st, c["target"])
	cands.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["score"]) > float(y["score"]))
	var roots := cands.slice(0, mini(int(P["n"]), cands.size()))
	# (3) varyantlar
	var shots: Array = []
	for c in roots:
		var spd: float = c["speed"]
		for mult in [1.0, 0.8, 1.35]:
			for vert in [0.0, -0.35, 0.35]:
				var v: Dictionary = c.duplicate()
				v["speed"] = clampf(spd * mult * (1.12 if vert < 0.0 else 1.0), 0.5, 6.5)
				v["vert"] = vert
				v["side"] = 0.0
				shots.append(v)
		if P["side"]:
			for sd in [-0.3, 0.3]:
				var v: Dictionary = c.duplicate()
				v["side"] = sd
				shots.append(v)
	var n_pot := shots.size()
	var m_eff := mini(int(P["m"]), n_pot)
	var extra := 3 if int(P["steps"]) >= 2 and n_pot > 0 else 0
	var saf_budget := maxi(int(P["budget"]) - n_pot - 4 * m_eff - extra, 0)
	var safes := _safety_shots(work, targets, saf_budget, sn)
	var res := _batch(work, shots + safes)
	var opp_now := w_risk * _chance(work, _opp_targets(work, st), st, sig)
	# nominal EV
	var nom: Array = []   # [ev, i]
	var outs: Array = []
	for i in n_pot:
		var o := _outcome(st, res[i], shots[i])
		outs.append(o)
		var val := _value(st, o, res[i], P, sig, base_diff)
		var ev := val
		if o["succ"]:
			var pe: float = shots[i]["pe"]
			ev = pe * val - (1.0 - pe) * opp_now
		nom.append([ev, i])
	nom.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1])))
	# (4) en iyi M'ye sapma simleri
	var samp: Array = []
	for j in m_eff:
		var c: Dictionary = shots[int(nom[j][1])]
		for off in V2_OFFS:
			var v: Dictionary = c.duplicate()
			v["dir"] = (c["dir"] as Vector2).rotated(float(off) * sig)
			v["speed"] = float(c["speed"]) * (1.0 + (1.5 if int(off) % 2 == 0 else -1.5) * float(P["pow"]))   # güç hatası da örneklenir
			samp.append(v)
	var res2 := _batch(work, samp)
	var best := {}
	var best_ev := -INF
	var top: Array = []   # [ev, shot, p, succ_r, succ_o]
	for j in m_eff:
		var i: int = nom[j][1]
		var c: Dictionary = shots[i]
		var o0: Dictionary = outs[i]
		var ev: float = V2_W0 * _value(st, o0, res[i], P, sig, base_diff)
		var p := V2_W0 if o0["succ"] else 0.0
		var cen := 0.0
		var succ_r: Dictionary = res[i] if o0["succ"] else {}
		var succ_o: Dictionary = o0 if o0["succ"] else {}
		for q in 4:
			var rr: Dictionary = res2[j * 4 + q]
			var o := _outcome(st, rr, samp[j * 4 + q])
			var w: float = V2_OFFW[q]
			ev += w * _value(st, o, rr, P, sig, base_diff)
			if o["succ"]:
				p += w
				cen += w * float(V2_OFFS[q])
				if succ_r.is_empty():
					succ_r = rr
					succ_o = o
		var sh: Dictionary = c.duplicate()
		if p > 0.0:
			sh["dir"] = (c["dir"] as Vector2).rotated(cen / p * sig)
		sh["p"] = p
		top.append([ev, sh, p, succ_r, succ_o])
	# Pro: 2 adım — en iyi 3 kökte en iyi devamı bir kez sim, Sonraki'sini 0.5 ile ekle
	if int(P["steps"]) >= 2 and not top.is_empty():
		top.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) > float(y[0]))
		var fl: Array = []   # [top idx, base sim, follow shot, st2]
		for j in mini(3, top.size()):
			if float(top[j][2]) <= 0.0:
				continue
			var so: Dictionary = top[j][4]
			var st2: Dictionary = so["st2"]
			if st2.get("won", false):
				continue
			var s1: PoolSim = (top[j][3] as Dictionary)["sim"]
			if not s1.on_table[0]:
				continue
			var fc := candidates(s1, st2["T"], s1.pos[0])
			var bf := {}
			var bv := 0.0
			for f in fc:
				var fv := p_est(s1, f, s1.pos[0], sig) * _val(st2, f["target"])
				if fv > bv:
					bv = fv
					bf = f
			if not bf.is_empty():
				fl.append([j, s1, bf, st2])
		for e in fl:
			var r3 := _run2(e[1], e[2])
			last_sims += 1
			var o3 := _outcome(e[3], r3, e[2])
			if o3["succ"]:
				var st3: Dictionary = o3["st2"]
				var nx := float(o3["V"]) if st3.get("won", false) else _chance(r3["sim"], st3["T"], st3, sig)
				top[e[0]][0] = float(top[e[0]][0]) + 0.5 * float(top[e[0]][2]) * nx
	for t in top:
		if float(t[0]) > best_ev:
			best_ev = float(t[0])
			best = t[1]
	# (5) güvenlik / kaçış
	for k in safes.size():
		var r: Dictionary = res[n_pot + k]
		var o := _outcome(st, r, safes[k])
		var ev := 0.0
		if o["succ"]:
			ev = 0.5 * _value(st, o, r, P, sig, base_diff)
		else:
			var s: PoolSim = r["sim"]
			var opp := _opp_targets(s, st)
			ev = -w_risk * _chance(s, opp, st, sig)
			if o["foul"]:
				ev -= float(o["ceza"])
			if s.on_table[0]:
				var near := INF
				var hidden := true
				for t in opp:
					near = minf(near, s.pos[0].distance_to(s.pos[t]))
					if path_clear(s, s.pos[0], s.pos[t], [0, t]):
						hidden = false
				if opp.is_empty():
					near = 0.0
				ev += 0.15 * minf(near, 1.6) + (0.3 if hidden else 0.0)
		if ev > best_ev:
			best_ev = ev
			best = safes[k]
	if best.is_empty():
		best = safety(work, targets)
		best["safety"] = true
	best = best.duplicate()
	var is_safety: bool = best.get("safety", false) or int(best.get("pocket", -1)) < 0
	# (6) uygulama hatası
	best["dir"] = (best["dir"] as Vector2).rotated(sig * rng.randfn())
	best["speed"] = float(best["speed"]) * (1.0 + rng.randfn() * float(P["pow"]))
	best["place"] = place
	best["safety"] = is_safety
	best["call"] = int(best["pocket"]) if (not sn and int(best.get("target", -1)) == 8 and not is_safety) else -1
	best["ev"] = best_ev
	return best


func _after_foul_v2(sim: PoolSim, targets: Array[int], opts: Array) -> String:
	if not sim.on_table[0]:
		return "play"
	var sig := deg_to_rad(float(_prm()["sigsn"]))
	var best := 0.0
	for c in candidates(sim, targets, sim.pos[0]):
		best = maxf(best, p_est(sim, c, sim.pos[0], sig))
	if best >= 0.5:
		return "play"
	if best <= 0.2:
		if opts.has("replace"):
			return "replace"
		if opts.has("again"):
			return "again"
	return "play"
