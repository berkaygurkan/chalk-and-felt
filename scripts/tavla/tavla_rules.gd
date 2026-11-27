## Tavla kural motoru (Türk usulü): grafikten bağımsız, deterministik.
## Koordinat: hamleler OYUNCUYA GÖRE (göreli) yazılır: 1..24 hane (24 en uzak), 25 = bar, 0 = toplandı (dışarı).
## Mutlak tahta: pts[1..24], + beyaz (oyuncu 0), − koyu (oyuncu 1). Beyazın göreli hanesi = mutlak, koyununki = 25 − mutlak.
## Hamle = [from, to, die]. Online'da yalnız hamle listesi gönderilir; ev sahibi `apply_turn` ile doğrular.
class_name TavlaRules
extends RefCounted

const START := [[24, 2], [13, 5], [8, 3], [6, 5]]   # göreli: (hane, pul sayısı)

var pts := PackedInt32Array()
var bar := [0, 0]
var off := [0, 0]
var turn := 0
var dice: Array = []          # bu sıranın zarları (çiftse 4 tane)
var cifte_mars := true        # kapalıysa en çok 2 puan
var rng := RandomNumberGenerator.new()

# maç
var target := 5
var score := [0, 0]
var games := 0
var last_winner := -1

# bu sıranın geçerli bitiş konumları (key → hamle listesi) ve en çok oynanabilen hamle sayısı
var finals := {}
var max_moves := 0


func _init(seed_v: int = 0) -> void:
	rng.seed = seed_v
	reset_board()


func reset_board() -> void:
	pts.resize(26)
	pts.fill(0)
	for p in 2:
		for e in START:
			pts[abs_pt(p, e[0])] += e[1] * (1 if p == 0 else -1)
	bar = [0, 0]
	off = [0, 0]
	dice = []
	finals = {}
	max_moves = 0


func copy() -> TavlaRules:
	var c := TavlaRules.new()
	c.pts = pts.duplicate()
	c.bar = bar.duplicate()
	c.off = off.duplicate()
	c.turn = turn
	c.dice = dice.duplicate()
	c.cifte_mars = cifte_mars
	return c


# ------------------------------------------------------------------ yardımcılar

static func abs_pt(p: int, rel: int) -> int:
	return rel if p == 0 else 25 - rel


## p oyuncusunun göreli hanedeki pul sayısı (rel 25 = bar)
func own(p: int, rel: int) -> int:
	if rel == 25:
		return bar[p]
	if rel < 1 or rel > 24:
		return 0
	var v := pts[abs_pt(p, rel)]
	return maxi(v, 0) if p == 0 else maxi(-v, 0)


## p'nin göreli hanesinde RAKİBİN kaç pulu var
func opp(p: int, rel: int) -> int:
	if rel < 1 or rel > 24:
		return 0
	var v := pts[abs_pt(p, rel)]
	return maxi(-v, 0) if p == 0 else maxi(v, 0)


func all_home(p: int) -> bool:
	if bar[p] > 0:
		return false
	for r in range(7, 25):
		if own(p, r) > 0:
			return false
	return true


func pip(p: int) -> int:
	var s: int = bar[p] * 25
	for r in range(1, 25):
		s += own(p, r) * r
	return s


func key() -> String:
	return "%s|%d,%d|%d,%d" % [str(pts), bar[0], bar[1], off[0], off[1]]


# ------------------------------------------------------------------ tek adım

## from hanesinden d zarıyla gidilen göreli hane; oynanamıyorsa -1 (0 = topla)
func target_of(p: int, from: int, d: int) -> int:
	if bar[p] > 0 and from != 25:
		return -1
	if own(p, from) <= 0:
		return -1
	var to := from - d
	if to >= 1:
		return to if opp(p, to) < 2 else -1
	if not all_home(p):
		return -1
	if to == 0:
		return 0
	for r in range(from + 1, 7):   # zar büyük: yukarıda pul olmamalı
		if own(p, r) > 0:
			return -1
	return 0


## Adımı uygular (doğrulamaz). Kırılan olduysa true.
func do_step(p: int, from: int, to: int) -> bool:
	var sg := 1 if p == 0 else -1
	if from == 25:
		bar[p] -= 1
	else:
		pts[abs_pt(p, from)] -= sg
	if to == 0:
		off[p] += 1
		return false
	var a := abs_pt(p, to)
	var hit := false
	if opp(p, to) == 1:
		pts[a] = 0
		bar[1 - p] += 1
		hit = true
	pts[a] += sg
	return hit


## Bu konumda d zarıyla oynanabilecek bütün tek adımlar [from, to, d]
func steps_for(p: int, d: int) -> Array:
	var out := []
	if bar[p] > 0:
		var t := target_of(p, 25, d)
		if t >= 0:
			out.append([25, t, d])
		return out
	for r in range(24, 0, -1):
		if own(p, r) > 0:
			var t := target_of(p, r, d)
			if t >= 0:
				out.append([r, t, d])
	return out


# ------------------------------------------------------------------ zar ve tam sıra

func roll() -> Array:
	return set_dice(rng.randi_range(1, 6), rng.randi_range(1, 6))


## Zarı dışarıdan koy (online: ev sahibinin zarı). Geçerli bitişleri hesaplar.
func set_dice(a: int, b: int) -> Array:
	dice = [a, a, a, a] if a == b else [a, b]
	_compute_finals()
	return dice


## İlk tur: iki taraf birer zar; büyük atan başlar ve yeniden atar (Türk usulü). Döner: [[beyaz, koyu], ...] atışlar
func opening() -> Array:
	var throws := []
	while true:
		var a := rng.randi_range(1, 6)
		var b := rng.randi_range(1, 6)
		throws.append([a, b])
		if a != b:
			turn = 0 if a > b else 1
			break
	return throws


func _compute_finals() -> void:
	finals = {}
	max_moves = 0
	var seqs := []
	if dice.size() == 4:
		_dfs(self.copy(), dice.duplicate(), [], 26, seqs)
	else:
		_dfs(self.copy(), [dice[0], dice[1]], [], 26, seqs)
		_dfs(self.copy(), [dice[1], dice[0]], [], 26, seqs)
	for s in seqs:
		max_moves = maxi(max_moves, (s[0] as Array).size())
	var big: int = dice.max() if dice.size() > 0 else 0
	var big_ok := false
	if max_moves == 1 and dice.size() == 2 and dice[0] != dice[1]:
		for s in seqs:
			if (s[0] as Array).size() == 1 and int(s[0][0][2]) == big:
				big_ok = true
	for s in seqs:
		var mv: Array = s[0]
		if mv.size() != max_moves:
			continue
		if big_ok and int(mv[0][2]) != big:
			continue
		if not finals.has(s[1]):
			finals[s[1]] = mv


## seqs'e [hamleler, bitiş anahtarı] ekler. Çift zarda tekrar sayımı önlemek için kaynak hane azalan sırada.
func _dfs(st: TavlaRules, left: Array, moves: Array, max_from: int, seqs: Array) -> void:
	if left.is_empty():
		seqs.append([moves, st.key()])
		return
	var d: int = left[0]
	var opts := st.steps_for(turn, d)
	var any := false
	for s in opts:
		if left.size() > 1 and dice.size() == 4 and int(s[0]) > max_from:
			continue
		any = true
		var c := st.copy()
		c.do_step(turn, s[0], s[1])
		var m := moves.duplicate()
		m.append(s)
		_dfs(c, left.slice(1), m, int(s[0]) if dice.size() == 4 else 26, seqs)
	if not any:
		seqs.append([moves, st.key()])


# ------------------------------------------------------------------ arayüz desteği

## Sıra içinde (partial = şimdiye dek oynanan adımlar) şimdi yapılabilecek adımlar.
## Bir adım, ardından geçerli bir bitişe ulaşılabiliyorsa geçerlidir.
func step_options(partial: Array) -> Array:
	var st := copy()
	for m in partial:
		st.do_step(turn, m[0], m[1])
	var left := _dice_left(partial)
	if partial.size() >= max_moves:
		return []
	var out := []
	var seen := {}
	for d in left:
		if seen.has(d):
			continue
		seen[d] = true
		for s in st.steps_for(turn, d):
			var c := st.copy()
			c.do_step(turn, s[0], s[1])
			var rest := left.duplicate()
			rest.erase(d)
			if _reaches_final(c, rest, partial.size() + 1):
				out.append(s)
	return out


## Birleşik hamle: aynı pulu birden çok zarla ardışık oynama (6-2 → 8 ileri; çiftte 2x/3x/4x).
## Döner: {hedef → adım zinciri [[from,to,die], ...]}. Her ara adım `step_options`'tan gelir, yani yasal ve
## geçerli bir bitişe götürür; motor yine yalnız tek adımları görür (online/doğrulama değişmez).
## Aynı hedefe birden çok yol varsa: en kısa zincir; eşitse ara noktada kırma YAPMAYAN, o da eşitse büyük zar önce.
func chains_from(partial: Array, from: int) -> Dictionary:
	var res := {}
	var hits := {}
	var frontier := [[from, []]]
	while not frontier.is_empty():
		var nxt := []
		for fr in frontier:
			var pos: int = fr[0]
			var chain: Array = fr[1]
			var pp := partial.duplicate()
			pp.append_array(chain)
			var cand := []
			for o in step_options(pp):
				if int(o[0]) == pos:
					cand.append(o)
			# büyük zar önce (deterministik sıra)
			cand.sort_custom(func(x, y): return int(x[2]) > int(y[2]))
			for o in cand:
				var to := int(o[1])
				var ch := chain.duplicate()
				ch.append(o)
				var mid_hit := _chain_mid_hits(pp, ch, chain.size())
				if res.has(to):
					var old: Array = res[to]
					if old.size() < ch.size():
						continue
					if old.size() == ch.size():
						if not (hits[to] and not mid_hit):
							continue
				res[to] = ch
				hits[to] = mid_hit
				if to != 0:
					nxt.append([to, ch])
		frontier = nxt
	return res


## Zincirin ARA adımlarında (son adım hariç) kırma var mı
func _chain_mid_hits(base: Array, ch: Array, _n: int) -> bool:
	if ch.size() < 2:
		return false
	var st := copy()
	for m in base:
		st.do_step(turn, m[0], m[1])
	for i in ch.size() - 1:
		if st.do_step(turn, ch[i][0], ch[i][1]):
			return true
	return false


## partial'dan sonra sıranın kaç farklı biçimde bitebileceği (bitiş anahtarı → kalan adımlar). En çok `limit` anahtar.
func completions(partial: Array, limit := 2) -> Dictionary:
	var out := {}
	_comp_dfs(partial.duplicate(), [], out, limit)
	return out


func _comp_dfs(pp: Array, rest: Array, out: Dictionary, limit: int) -> void:
	if out.size() >= limit:
		return
	if pp.size() >= max_moves:
		var st := copy()
		for m in pp:
			st.do_step(turn, m[0], m[1])
		var k := st.key()
		if not out.has(k):
			out[k] = rest.duplicate()
		return
	for o in step_options(pp):
		var p2 := pp.duplicate()
		p2.append(o)
		var r2 := rest.duplicate()
		r2.append(o)
		_comp_dfs(p2, r2, out, limit)
		if out.size() >= limit:
			return


func _dice_left(partial: Array) -> Array:
	var left := dice.duplicate()
	for m in partial:
		left.erase(int(m[2]))
	return left


func _reaches_final(st: TavlaRules, left: Array, done: int) -> bool:
	if done == max_moves:
		return finals.has(st.key())
	var seen := {}
	for d in left:
		if seen.has(d):
			continue
		seen[d] = true
		for s in st.steps_for(turn, d):
			var c := st.copy()
			c.do_step(turn, s[0], s[1])
			var rest := left.duplicate()
			rest.erase(d)
			if _reaches_final(c, rest, done + 1):
				return true
	return false


## Hamle listesi geçerli bir tam sıra mı (her adım kurala uygun ve bitiş `finals`'ta)
func is_legal_turn(moves: Array) -> bool:
	if moves.size() != max_moves:
		return false
	var st := copy()
	var left := dice.duplicate()
	for m in moves:
		if m.size() < 3 or not left.has(int(m[2])):
			return false
		if st.target_of(turn, int(m[0]), int(m[2])) != int(m[1]):
			return false
		st.do_step(turn, int(m[0]), int(m[1]))
		left.erase(int(m[2]))
	return finals.has(st.key())


## Tam sırayı doğrular ve uygular; sırayı rakibe verir. Geçersizse false (durum değişmez).
func apply_turn(moves: Array) -> bool:
	if not is_legal_turn(moves):
		return false
	for m in moves:
		do_step(turn, int(m[0]), int(m[1]))
	dice = []
	finals = {}
	max_moves = 0
	if winner() < 0:
		turn = 1 - turn
	return true


# ------------------------------------------------------------------ sonuç ve maç

func winner() -> int:
	for p in 2:
		if off[p] >= 15:
			return p
	return -1


## Kazanan için oyun puanı: 1, mars 2, çifte mars 3
func game_points() -> int:
	var w := winner()
	if w < 0:
		return 0
	var l := 1 - w
	if off[l] > 0:
		return 1
	if cifte_mars:
		if bar[l] > 0:
			return 3
		for r in range(19, 25):   # kaybedenin göreli 19..24 = kazananın evi
			if own(l, r) > 0:
				return 3
	return 2


## Oyun bitti: skoru işle. Döner: kazanılan puan
func finish_game() -> int:
	var w := winner()
	var g := game_points()
	score[w] += g
	games += 1
	last_winner = w
	return g


## Pes: rakip 1 puan alır (mars sayılmaz)
func resign(p: int) -> void:
	score[1 - p] += 1
	games += 1
	last_winner = 1 - p


func match_winner() -> int:
	for p in 2:
		if score[p] >= target:
			return p
	return -1


## Yeni oyun: önceki oyunu kazanan başlar (yeniden atar); ilk oyunda `opening()` çağrılır.
func new_game() -> void:
	reset_board()
	if last_winner >= 0:
		turn = last_winner
