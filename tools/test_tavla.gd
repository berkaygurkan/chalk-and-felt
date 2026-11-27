## Tavla kural testleri + bot-bot maçları (başsız).
## "$G" --headless --path . --script res://tools/test_tavla.gd [-- --maclar 50]
extends SceneTree

var ok := 0
var fail := 0


func _init() -> void:
	_tests()
	var n := 50
	var ua := OS.get_cmdline_user_args()
	var i := ua.find("--maclar")
	if i >= 0 and i + 1 < ua.size():
		n = int(ua[i + 1])
	print("KURAL TESTLERİ: %d/%d" % [ok, ok + fail])
	if n > 0:
		_matches(n)
	quit(1 if fail > 0 else 0)


func check(name: String, cond: bool) -> void:
	if cond:
		ok += 1
	else:
		fail += 1
		print("  BAŞARISIZ: ", name)


## Boş tahta; w ve b: {göreli hane: sayı} (her biri kendi koordinatında)
func board(w: Dictionary, b: Dictionary, turn := 0) -> TavlaRules:
	var r := TavlaRules.new(1)
	r.pts.fill(0)
	r.off = [15, 15]
	for k in w:
		if k == 25:
			r.bar[0] += w[k]
		else:
			r.pts[TavlaRules.abs_pt(0, k)] += w[k]
		r.off[0] -= w[k]
	for k in b:
		if k == 25:
			r.bar[1] += b[k]
		else:
			r.pts[TavlaRules.abs_pt(1, k)] -= b[k]
		r.off[1] -= b[k]
	r.turn = turn
	return r


func has_step(opts: Array, from: int, to: int) -> bool:
	for s in opts:
		if s[0] == from and s[1] == to:
			return true
	return false


func _tests() -> void:
	# başlangıç
	var r := TavlaRules.new(7)
	check("başlangıç 15+15", r.pip(0) == 167 and r.pip(1) == 167)
	# kapı: beyaz 8'de, koyunun 2 pulu beyazın 5'inde (koyu göreli 20)
	r = board({8: 1, 1: 14}, {20: 2, 1: 13})
	check("kapıya gidilmez", r.target_of(0, 8, 3) == -1)
	check("boş haneye gidilir", r.target_of(0, 8, 2) == 6)
	# kırma
	r = board({8: 1, 1: 14}, {20: 1, 1: 14})
	r.set_dice(3, 1)
	var opts := r.step_options([])
	check("kırma adımı var", has_step(opts, 8, 5))
	r.do_step(0, 8, 5)
	check("kırılan bara gider", r.bar[1] == 1 and r.own(0, 5) == 1 and r.opp(0, 5) == 0)
	# kırık pul girişi: önce bar
	r = board({25: 1, 13: 2, 1: 12}, {1: 15})
	r.set_dice(5, 2)
	opts = r.step_options([])
	var only_bar := true
	for s in opts:
		if s[0] != 25:
			only_bar = false
	check("barda pul varken önce o girer", only_bar and opts.size() == 2)
	check("giriş hanesi 25-zar", has_step(opts, 25, 20) and has_step(opts, 25, 23))
	# giriş kapalı: iki giriş hanesi de kapı → hiç oynanmaz
	r = board({25: 1, 13: 14}, {5: 2, 2: 2, 1: 11})   # koyu göreli 5 = beyaz 20, koyu 2 = beyaz 23
	r.set_dice(5, 2)
	check("kapalı girişte sıra yanar", r.max_moves == 0 and r.finals.size() == 1)
	check("boş hamle geçerli", r.apply_turn([]) and r.turn == 1)
	# kırık pul girip ikinci zarla devam
	r = board({25: 1, 13: 14}, {5: 2, 1: 13})
	r.set_dice(5, 2)
	check("tek giriş + devam = 2 hamle", r.max_moves == 2)
	# toplama
	r = board({3: 2, 2: 1, 1: 12}, {1: 15})
	r.set_dice(6, 2)
	check("büyük zarla en uzaktan toplanır", r.target_of(0, 3, 6) == 0)
	check("küçük haneden büyük zarla toplanmaz", r.target_of(0, 2, 6) == -1)
	check("tam zarla toplanır", r.target_of(0, 2, 2) == 0)
	r = board({7: 1, 3: 2, 1: 12}, {1: 15})
	check("dışarıda pul varken toplanmaz", r.target_of(0, 3, 3) == -1)
	r = board({25: 1, 3: 2, 1: 12}, {1: 15})
	check("barda pul varken toplanmaz", r.target_of(0, 3, 3) == -1)
	# toplama sırasında 7'den eve girip aynı sırada toplama
	r = board({7: 1, 3: 14}, {1: 15})
	r.set_dice(4, 3)
	check("eve girip toplama 2 hamle", r.max_moves == 2 and r.is_legal_turn([[7, 3, 4], [3, 0, 3]]))
	# çift zar 4 hamle
	r = TavlaRules.new(3)
	r.turn = 0
	r.set_dice(3, 3)
	check("çift zar 4 hamle", r.max_moves == 4)
	check("çift zar dört adım geçerli", r.is_legal_turn([[13, 10, 3], [13, 10, 3], [8, 5, 3], [8, 5, 3]]))
	check("çift zarda farklı sıra da geçerli", r.is_legal_turn([[8, 5, 3], [13, 10, 3], [8, 5, 3], [13, 10, 3]]))
	check("3 hamle eksik reddedilir", not r.is_legal_turn([[13, 10, 3], [13, 10, 3], [8, 5, 3]]))
	# büyük zar zorunluluğu: beyaz tek pul 10'da; 10-6=4 boş, 10-2=8 boş ama sonra ikinci zar kapı
	# koyu kapıları: beyaz 2 (10-6-2), 6 (10-2-... ), 4? → 10→4 (6) sonra 4→2 kapı; 10→8 (2) sonra 8→2 kapı
	r = board({10: 1, 1: 14}, {23: 2, 1: 13})   # koyu 23 = beyaz 2
	r.set_dice(6, 2)
	check("yalnız bir zar oynanabiliyor", r.max_moves == 1)
	check("büyük zar oynanmak zorunda", r.is_legal_turn([[10, 4, 6]]) and not r.is_legal_turn([[10, 8, 2]]))
	# yalnız küçük zar oynanabiliyorsa o oynanır
	r = board({10: 1, 1: 14}, {23: 2, 21: 2, 1: 11})   # beyaz 4 de kapı → 6 oynanmaz
	r.set_dice(6, 2)
	check("büyük oynanamıyorsa küçük", r.max_moves == 1 and r.is_legal_turn([[10, 8, 2]]))
	# geçersiz hamle reddi
	r = TavlaRules.new(3)
	r.turn = 0
	r.set_dice(6, 5)
	check("geçersiz sıra reddedilir", not r.apply_turn([[24, 18, 6], [24, 18, 5]]))
	check("geçerli sıra uygulanır", r.apply_turn([[24, 18, 6], [18, 13, 5]]) and r.turn == 1)
	# mars
	r = board({}, {1: 15})
	r.off[0] = 15
	check("mars 2 puan", r.winner() == 0 and r.game_points() == 2)
	r = board({}, {1: 14})
	r.off[0] = 15
	check("normal 1 puan", r.game_points() == 1)
	r = board({}, {25: 1, 1: 14})
	r.off[0] = 15
	check("çifte mars (barda) 3 puan", r.game_points() == 3)
	r = board({}, {20: 1, 1: 14})
	r.off[0] = 15
	check("çifte mars (rakip evinde) 3 puan", r.game_points() == 3)
	r.cifte_mars = false
	check("çifte mars kapalı → 2", r.game_points() == 2)
	# maç
	r = TavlaRules.new(1)
	r.target = 5
	r.score = [4, 2]
	r.off[0] = 15
	r.finish_game()
	check("maç 5'te biter", r.match_winner() == 0)
	# açılış: büyük atan başlar
	r = TavlaRules.new(11)
	var th: Array = r.opening()
	var last: Array = th[th.size() - 1]
	check("açılış eşit değil, büyük başlar", last[0] != last[1] and r.turn == (0 if last[0] > last[1] else 1))
	# birleşik hamle (aynı pul iki+ zar)
	r = TavlaRules.new(1)
	r.turn = 0
	r.set_dice(6, 2)
	var ch: Dictionary = r.chains_from([], 24)
	check("6-2: 24'ten 16'ya birleşik", ch.has(16) and (ch[16] as Array).size() == 2)
	check("6-2: birleşik zincir yasal sıra", ch.has(16) and r.is_legal_turn(ch[16]))
	r = board({13: 1, 1: 14}, {18: 2, 14: 2, 2: 11})   # beyazın 7 ve 11'i kapalı
	r.set_dice(6, 2)
	check("iki ara nokta kapalı → birleşik yok", not r.chains_from([], 13).has(5))
	r = board({13: 1, 1: 14}, {18: 2, 2: 13})          # yalnız 7 kapalı
	r.set_dice(6, 2)
	ch = r.chains_from([], 13)
	check("bir ara kapalı → diğer yoldan (önce 2)", ch.has(5) and int(ch[5][0][2]) == 2)
	r = board({24: 1, 1: 14}, {2: 15})
	r.set_dice(3, 3)
	ch = r.chains_from([], 24)
	check("çift 3: 4x birleşik (24→12)", ch.has(12) and (ch[12] as Array).size() == 4 and ch.has(18) and (ch[18] as Array).size() == 2)
	check("kısmi sıradan sonra birleşik", r.chains_from([[24, 21, 3]], 21).has(15))
	# zorunlu sıra (sağ tık): kırık, 5-4, yalnız 5 açık
	r = board({25: 1, 1: 14}, {6: 2, 4: 2, 3: 2, 2: 2, 1: 7})
	r.set_dice(5, 4)
	var comp: Dictionary = r.completions([], 2)
	check("zorunlu sıra tek bitiş", comp.size() == 1 and str(comp.values()[0]) == str([[25, 20, 5], [20, 16, 4]]))
	r = TavlaRules.new(1)
	r.turn = 0
	r.set_dice(6, 2)
	check("serbest sırada birden çok bitiş", r.completions([], 2).size() == 2)
	# determinizm
	check("aynı tohum aynı maç", _play_game(42, 2, 2)[0] == _play_game(42, 2, 2)[0])


## Bir oyun oynat; döner [iz anahtarı, kazanan, puan, sıra sayısı]
func _play_game(seed_v: int, s0: int, s1: int) -> Array:
	var r := TavlaRules.new(seed_v)
	var bots := [TavlaBot.new(s0, seed_v * 3 + 1), TavlaBot.new(s1, seed_v * 3 + 2)]
	r.opening()
	var trace := ""
	var turns := 0
	while r.winner() < 0 and turns < 600:
		r.roll()
		var mv: Array = (bots[r.turn] as TavlaBot).choose(r)
		if not r.apply_turn(mv):
			return ["HATA", -1, 0, turns]
		trace += str(mv)
		turns += 1
	var w := r.winner()
	return [trace.md5_text(), w, r.game_points() if w >= 0 else 0, turns]


func _matches(n: int) -> void:
	var t0 := Time.get_ticks_msec()
	var unfinished := 0
	var errors := 0
	var wins := [0, 0]
	var pts := {1: 0, 2: 0, 3: 0}
	var turns_sum := 0
	var games := 0
	for m in n:
		# 5 puanlık maç; koltuk 0 Zor, koltuk 1 sırayla Kolay/Orta/Zor
		var sk1 := m % 3
		var r := TavlaRules.new(1000 + m)
		r.target = 5
		var bots := [TavlaBot.new(2, m * 7 + 1), TavlaBot.new(sk1, m * 7 + 2)]
		var first := true
		var guard := 0
		while r.match_winner() < 0 and guard < 40:
			guard += 1
			if first:
				r.opening()
				first = false
			else:
				r.new_game()
			var turns := 0
			while r.winner() < 0 and turns < 600:
				r.roll()
				var mv: Array = (bots[r.turn] as TavlaBot).choose(r)
				if not r.apply_turn(mv):
					errors += 1
					break
				turns += 1
			if r.winner() < 0:
				unfinished += 1
				break
			turns_sum += turns
			games += 1
			pts[r.game_points()] += 1
			r.finish_game()
		if r.match_winner() < 0:
			unfinished += 1
		else:
			wins[r.match_winner()] += 1
	print("BOT-BOT %d maç (5 puan): bitmeyen=%d hata=%d | Zor kazandı %d, rakip %d | oyun %d, ort. sıra/oyun %.1f | 1p %d, mars %d, çifte mars %d | %.1f sn" % [
		n, unfinished, errors, wins[0], wins[1], games, float(turns_sum) / maxi(games, 1), pts[1], pts[2], pts[3],
		(Time.get_ticks_msec() - t0) / 1000.0])
	if unfinished > 0 or errors > 0:
		fail += 1
