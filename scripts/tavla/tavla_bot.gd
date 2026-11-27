## Tavla botu: geçerli bütün bitiş konumlarını kural tabanlı puanlar, en iyisini seçer.
## skill 0 Kolay / 1 Orta / 2 Zor. Başlangıç ağırlıkları; bot-bot maçlarla ayarlanır.
class_name TavlaBot
extends RefCounted

var skill := 1
var rng := RandomNumberGenerator.new()


func _init(sk: int = 1, seed_v: int = 0) -> void:
	skill = sk
	rng.seed = seed_v


## rules'ta zar atılmış olmalı. Döner: hamle listesi (oynanacak yoksa boş)
func choose(rules: TavlaRules) -> Array:
	if rules.finals.is_empty():
		return []
	var p := rules.turn
	var cands := []
	for k in rules.finals:
		var mv: Array = rules.finals[k]
		var st := rules.copy()
		for m in mv:
			st.do_step(p, m[0], m[1])
		cands.append([evaluate(st, p), mv])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	match skill:
		0:
			if rng.randf() < 0.15:
				return cands[rng.randi_range(0, cands.size() - 1)][1]
			return cands[rng.randi_range(0, mini(3, cands.size() - 1))][1]
		1:
			var best: float = cands[0][0]
			var near := []
			for c in cands:
				if c[0] >= best - 7.0:
					near.append(c)
			if rng.randf() < 0.55:
				return near[rng.randi_range(0, near.size() - 1)][1]
	return cands[0][1]


## p oyuncusu açısından konum değeri (büyük = iyi)
static func evaluate(st: TavlaRules, p: int) -> float:
	var o := 1 - p
	var my_pip := st.pip(p)
	var op_pip := st.pip(o)
	var v := float(op_pip - my_pip)
	v += st.off[p] * 2.0 - st.off[o] * 2.0
	# temas var mı: benim en uzak pulum rakibin en uzak pulunu geçti mi
	var my_back := 0
	for r in range(25, 0, -1):
		if st.own(p, r) > 0:
			my_back = r
			break
	var op_back_in_my := 25   # rakibin en geride kalan pulu benim göreli koordinatımda (küçük = benim evim)
	if st.bar[o] > 0:
		op_back_in_my = 0
	else:
		for r in range(1, 25):
			if st.opp(p, r) > 0:
				op_back_in_my = r
				break
	var contact := my_back > op_back_in_my
	if not contact:
		return v * 1.0 + st.off[p] * 4.0   # yarış: yalnız pip ve toplama
	# kapılar
	var run := 0
	var best_run := 0
	for r in range(1, 25):
		var n := st.own(p, r)
		if n >= 2:
			run += 1
			best_run = maxi(best_run, run)
			if r <= 6:
				v += 4.0 + (2.0 if r >= 4 else 0.0)
			elif r == 7:
				v += 4.0
			elif r <= 9:
				v += 2.0
			elif r >= 19:
				v += 1.5   # rakip evinde çapa
			if n > 4:
				v -= (n - 4) * 1.0   # yığılma
		else:
			run = 0
	if best_run >= 3:
		v += (best_run - 2) * 4.0
	# rakip barda: benim evim ne kadar kapalı
	if st.bar[o] > 0:
		var closed := 0
		for r in range(1, 7):
			if st.own(p, r) >= 2:
				closed += 1
		v += st.bar[o] * (6.0 + closed * 2.0)
	v -= st.bar[p] * 6.0
	# açık pul riski: 36 zar atışında beklenen kayıp
	v -= _blot_risk(st, p) * 1.2
	return v


static func _blot_risk(st: TavlaRules, p: int) -> float:
	var blots := []
	for r in range(1, 25):
		if st.own(p, r) == 1:
			blots.append(r)
	if blots.is_empty():
		return 0.0
	# rakip pullarının benim göreli koordinatımdaki yerleri (bar = 0); rakip r yönünde büyüyerek ilerler
	var shooters := []
	if st.bar[1 - p] > 0:
		shooters.append(0)
	for r in range(1, 25):
		if st.opp(p, r) > 0:
			shooters.append(r)
	var total := 0.0
	for a in range(1, 7):
		for b in range(1, 7):
			var worst := 0.0
			for bl in blots:
				for s in shooters:
					var dist: int = bl - s
					if dist <= 0:
						continue
					var hit := dist == a or dist == b or dist == a + b
					if a == b and (dist == a * 3 or dist == a * 4):
						hit = true
					if hit:
						# kayıp: pulun yolu baştan (25 − r pip) + benim evime yakın olan daha az değerli
						worst = maxf(worst, float(25 - bl) * 0.5 + 6.0)
			total += worst
	return total / 36.0
