class_name PoolBot
extends RefCounted
## Basit ama düşünen rakip: her (top, cep) çifti için "hayalet top" vuruşunu hesaplar,
## yolu açık olanları sıralar, en iyilerini fizik kopyasında gerçekten dener, sonra
## beceriye göre biraz hata ekleyip vurur. Arka planda (iş parçacığında) çalışır.

var skill := 0.6   # 0 kolay … 1 zor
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
