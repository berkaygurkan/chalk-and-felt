extends SceneTree
## Snooker kural testleri (tarif §8 S2):  godot --headless --path . --script res://tools/test_snooker.gd

var ok := 0
var total := 0


func check(name: String, cond: bool, info: String = "") -> void:
	total += 1
	if cond:
		ok += 1
	print("%s %s %s" % ["OK  " if cond else "FAIL", name, info])


## Yalnız verilen toplar masada
func table(balls: Dictionary) -> PoolSim:
	var s := PoolSim.new(TableSpec.SNOOKER12)
	for i in s.N:
		s.on_table[i] = balls.has(i)
		s.pos[i] = balls.get(i, Vector2(0, 5))
	return s


## Tek vuruş: beyazı hedefe vur, olayları topla
func shot(s: PoolSim, dir: Vector2, speed: float) -> Dictionary:
	s.shoot(dir, speed, 0.0, 0.0)
	var first := -1
	var pots: Array[int] = []
	var t := 0.0
	while t < 30.0:
		s.step()
		t += PoolSim.DT
		for e in s.events:
			if e[0] == PoolSim.EV_BALL and first == -1 and (e[1] == 0 or e[2] == 0):
				first = e[2] if e[1] == 0 else e[1]
			elif e[0] == PoolSim.EV_POCKET:
				pots.append(e[1])
		s.events.clear()
		if not s.moving:
			break
	return {"first": first, "rail": false, "pots": pots}


## Hedef topu köşe cebine (sağ alt) düz sokacak beyaz konumu + yön
func pot_setup(ball_p: Vector2, s: PoolSim) -> Array:
	var aim := Vector2(s.HX - 0.009, s.HY - 0.009)
	var d := (aim - ball_p).normalized()
	return [ball_p - d * 0.35, d]


func _init() -> void:
	var R0 := Snooker.RED0
	# 1) kırmızı sok → 1, renk "on"; sonra siyah sok → +7, siyah noktasında yeniden, kırmızı "on"
	var r := Snooker.new(15)
	r.reset(0)
	var bp := Vector2(1.3, 0.5)
	var s := table({R0: bp, R0 + 1: Vector2(-0.5, -0.5), 6: Snooker.SPOTS[6]})
	var su: Array = pot_setup(bp, s)
	s.pos[0] = su[0]
	s.on_table[0] = true
	var res := r.judge(s, shot(s, su[1], 2.0))
	r.apply(s, res)
	check("1a kırmızı → 1 puan", not res["foul"] and r.scores[0] == 1 and res["cont"] and r.want == Snooker.WANT_COLOR, str(res))
	# siyahı düz sokacak yere al
	s.pos[6] = Vector2(1.3, 0.5)
	su = pot_setup(s.pos[6], s)
	s.pos[0] = su[0]
	res = r.judge(s, shot(s, su[1], 2.0))
	r.apply(s, res)
	check("1b siyah → +7, yerine kondu", not res["foul"] and r.scores[0] == 8 and s.on_table[6] and s.pos[6] == Snooker.SPOTS[6] and r.want == Snooker.WANT_RED,
			"skor=%d siyah=%s want=%d" % [r.scores[0], str(s.pos[6]), r.want])
	check("1c seri 8", r.brk == 8)
	# 2) aynı vuruşta 2 kırmızı → 2
	r = Snooker.new(15)
	r.reset(0)
	s = table({0: Vector2(-1.2, 0), R0 + 2: Vector2(0, 0.2)})
	res = r.judge(s, {"first": R0, "rail": false, "pots": [R0, R0 + 1]})
	check("2 iki kırmızı → 2", not res["foul"] and r.scores[0] == 2 and r.want == Snooker.WANT_COLOR)
	# 3) kırmızı on, ilk değen pembe → faul 6, rakibe, sıra rakipte (fiziksel)
	r = Snooker.new(15)
	r.reset(0)
	s = table({0: Vector2(0.3, 0.0), 5: Vector2(0.8, 0.0), R0: Vector2(1.2, 0.3)})
	res = r.judge(s, shot(s, Vector2.RIGHT, 1.5))
	r.apply(s, res)
	check("3 önce pembe → faul 6 rakibe", res["foul"] and res["penalty"] == 6 and r.scores[1] == 6 and r.scores[0] == 0 and r.current == 1, str(res))
	# 4) kırmızı on, beyaz girer → faul 4, beyaz D'de elde, D dışına konamaz (fiziksel)
	r = Snooker.new(15)
	r.reset(0)
	s = table({0: Vector2(1.3, 0.5), R0: Vector2(-0.5, 0.3)})
	su = pot_setup(s.pos[0], s)
	res = r.judge(s, shot(s, su[1], 1.5))
	r.apply(s, res)
	var outside := r.clamp_place(s, Vector2(0.5, 0.6), res["zone"])
	check("4 beyaz cebe → faul 4, D'de elde", res["foul"] and res["penalty"] == 4 and r.scores[1] == 4 and res["zone"] == GameRules.Zone.D
			and r.in_zone(s, s.pos[0], GameRules.Zone.D) and not r.in_zone(s, Vector2(0.5, 0.6), GameRules.Zone.D)
			and r.in_zone(s, outside, GameRules.Zone.D), "beyaz=%s sıkıştırılmış=%s" % [str(s.pos[0]), str(outside)])
	# 5) sarı on (renk sırası), mavi girer → faul 5, mavi yerine konur
	r = Snooker.new(15)
	r.reset(0)
	r.want = 1
	s = table({0: Vector2(0.9, 0.3), 1: Snooker.SPOTS[1], 2: Snooker.SPOTS[2], 3: Snooker.SPOTS[3], 4: Vector2(1.3, 0.5), 5: Snooker.SPOTS[5], 6: Snooker.SPOTS[6]})
	su = pot_setup(s.pos[4], s)
	s.pos[0] = su[0]
	res = r.judge(s, shot(s, su[1], 2.0))
	r.apply(s, res)
	check("5 sarı on, mavi girdi → faul 5, mavi noktasında", res["foul"] and res["penalty"] == 5 and r.scores[1] == 5 and s.on_table[4]
			and s.pos[4] == Snooker.SPOTS[4] and r.want == 1, str(res))
	# 6) siyah noktası doluyken siyah → en yüksek boş nokta (pembe); hepsi doluysa üst banda doğru ilk boş yer
	r = Snooker.new(15)
	s = table({0: Vector2(-0.5, 0.0), R0: Snooker.SPOTS[6]})
	var p6 := r.respot_pos(s, 6)
	check("6a siyah noktası dolu → pembe noktası", p6 == Snooker.SPOTS[5], str(p6))
	var occ := {0: Vector2(-0.5, 0.3)}
	for c in range(1, 7):
		occ[R0 + c] = Snooker.SPOTS[c]
	s = table(occ)
	p6 = r.respot_pos(s, 6)
	check("6b hepsi dolu → kendi noktasından üst banda doğru", p6.y == 0.0 and p6.x > Snooker.SPOTS[6].x and s.is_free(p6, 6)
			and p6.x - Snooker.SPOTS[6].x < 2.0 * s.R + 0.003, str(p6))
	# 7) son siyah eşitlikte girer → siyah yeniden, frame bitmez; sonraki siyahla biter
	r = Snooker.new(15)
	r.reset(0)
	r.want = 6
	r.scores = [40, 47]
	s = table({0: Vector2(0.9, 0.3), 6: Vector2(1.3, 0.5)})
	su = pot_setup(s.pos[6], s)
	s.pos[0] = su[0]
	res = r.judge(s, shot(s, su[1], 2.0))
	r.apply(s, res)
	check("7a eşitlikte siyah → yeniden, frame sürüyor", r.winner == -1 and r.scores == [47, 47] and s.on_table[6] and s.pos[6] == Snooker.SPOTS[6]
			and r.want == 6 and res["zone"] == GameRules.Zone.D, str(res))
	var who := r.current
	s.pos[6] = Vector2(1.3, 0.5)
	su = pot_setup(s.pos[6], s)
	s.pos[0] = su[0]
	res = r.judge(s, shot(s, su[1], 2.0))
	check("7b sonraki siyahla biter", r.winner == who and res["frame_over"], "kazanan=%d vuran=%d" % [r.winner, who])
	# 8) kalan puan formülü
	r = Snooker.new(15)
	r.reset(0)
	s = PoolSim.new(TableSpec.SNOOKER12)
	r.rack(s, RandomNumberGenerator.new())
	check("8a 15 kırmızı başında 147", r.remaining_points(s) == 147, str(r.remaining_points(s)))
	var r6 := Snooker.new(6)
	r6.reset(0)
	var s6 := PoolSim.new(TableSpec.SNOOKER12)
	r6.rack(s6, RandomNumberGenerator.new())
	check("8b 6 kırmızıda 75", r6.remaining_points(s6) == 75, str(r6.remaining_points(s6)))
	for i in range(R0, s.N):
		s.on_table[i] = false
	r.want = Snooker.WANT_COLOR
	check("8c son kırmızıdan hemen sonra 34", r.remaining_points(s) == 34, str(r.remaining_points(s)))
	# 9) kırmızı bitince renk sırası: son kırmızıdan sonra serbest renk, sonra sarı
	r = Snooker.new(15)
	r.reset(0)
	s = table({0: Vector2(-0.5, 0.0), 3: Snooker.SPOTS[3], 1: Snooker.SPOTS[1]})
	r.want = Snooker.WANT_COLOR
	res = r.judge(s, {"first": 3, "rail": false, "pots": [3]})
	r.apply(s, res)
	check("9 son kırmızıdan sonraki kahve → 4, yerine kondu, sıradaki sarı", r.scores[0] == 4 and s.on_table[3] and r.want == 1 and res["cont"])
	# 10) pes etme sigortası
	r = Snooker.new(15)
	r.reset(0)
	r.want = 5
	r.scores = [10, 40]
	s = table({0: Vector2(-0.5, 0.0), 5: Snooker.SPOTS[5], 6: Snooker.SPOTS[6]})
	check("10 fark > kalan+7 → pes", r.should_concede(s, 0) and not r.should_concede(s, 1))
	_rules_v10()
	print("SONUÇ: ", ok, "/", total, " test geçti")


## v0.10: miss, toplar geri, 3 miss, serbest top, değen top / itme
func _rules_v10() -> void:
	var R0 := Snooker.RED0
	# 11) miss: kırmızı açıkça görünürken pembeye vurdu → faul + miss, seçenekte "replace"
	var r := Snooker.new(15)
	r.reset(0)
	var s := table({0: Vector2(0.0, 0.3), R0: Vector2(0.6, -0.4), 5: Snooker.SPOTS[5], 6: Snooker.SPOTS[6]})
	r.begin_shot(s)
	var res := r.judge(s, {"first": 5, "rail": false, "pots": []})
	check("11a miss → faul 6, seçenekler", res["foul"] and res["miss"] and r.scores[1] == 6 and (res["options"] as Array).has("replace"), str(res))
	r.choose("replace", 0)
	check("11b toplar geri → aynı oyuncu yeniden", r.current == 0 and not r.free_ball)
	# 12) snooker gerekiyorken miss verilmez
	r = Snooker.new(15)
	r.reset(0)
	r.scores = [0, 200]
	r.begin_shot(s)
	res = r.judge(s, {"first": -1, "rail": false, "pots": []})
	check("12 snooker gerekirken miss yok", res["foul"] and not res["miss"] and not (res["options"] as Array).has("replace"), str(res))
	# 13) tam görüşte 3 miss → frame rakibin; 2.'de uyarı
	r = Snooker.new(15)
	r.reset(0)
	var warn := ""
	for k in 3:
		r.begin_shot(s)
		res = r.judge(s, {"first": -1, "rail": false, "pots": []})
		if k == 1:
			warn = res["warn"]
		if k < 2:
			r.choose("replace", 0)
	check("13a ikinci miss uyarısı", warn != "")
	check("13b üçüncü miss frame kaybı", res["frame_over"] and res["winner"] == 1, str(res))
	# 13c araya "ben oynarım" girerse sayaç sıfırlanır
	r = Snooker.new(15)
	r.reset(0)
	for k in 2:
		r.begin_shot(s)
		res = r.judge(s, {"first": -1, "rail": false, "pots": []})
		r.choose("replace", 0)
	r.choose("play", 0)
	check("13c 'ben oynarım' sayacı sıfırlar", r.miss_count[0] == 0)
	# 14) serbest top: faulden sonra mavi bütün kırmızıları kapatıyor → serbest top; mavi sokulursa 1 puan, mavi yerine, renk "on"
	r = Snooker.new(15)
	r.reset(1)
	s = table({0: Vector2(0.0, 0.0), 4: Vector2(0.5, 0.0), R0: Vector2(1.0, 0.0), 6: Snooker.SPOTS[6]})
	r.begin_shot(s)
	res = r.judge(s, {"first": 6, "rail": false, "pots": []})
	check("14a snooker'lı → serbest top", res["foul"] and res["free_ball"] and r.free_ball and r.current == 0, str(res))
	r.begin_shot(s)
	res = r.judge(s, {"first": 4, "rail": false, "pots": [4]})
	check("14b serbest top (mavi) kırmızı sayılır → 1 puan, yerine, renk on",
			not res["foul"] and r.scores[0] == 7 + 1 and (res["respot"] as Array).has(4) and r.want == Snooker.WANT_COLOR and res["cont"], str(res))
	# 15) serbest topun arkasında snooker bırakmak faul
	r = Snooker.new(15)
	r.reset(1)
	r.begin_shot(s)
	r.judge(s, {"first": 6, "rail": false, "pots": []})
	r.begin_shot(s)
	res = r.judge(s, {"first": 4, "rail": false, "pots": []})
	check("15 serbest top arkasında snooker → faul", res["foul"] and str(res["reason"]).begins_with("Serbest"), str(res))
	# 16) renk sırasında serbest top: sarı on, yeşil seçildi ve girdi → 2 puan, yeşil yerine, sarı hâlâ on
	r = Snooker.new(15)
	r.reset(0)
	r.want = 1
	r.free_ball = true
	s = table({0: Vector2(0.0, 0.0), 1: Snooker.SPOTS[1], 2: Snooker.SPOTS[2], 6: Snooker.SPOTS[6]})
	r.begin_shot(s)
	res = r.judge(s, {"first": 2, "rail": false, "pots": [2]})
	check("16 renk sırasında serbest top → sarı değeri, yeşil yerine, sarı on",
			not res["foul"] and r.scores[0] == 2 and (res["respot"] as Array).has(2) and r.want == 1 and res["cont"], str(res))
	# 17) değen top: uzağa oynayıp hiçbir topa değmemek faul değil; değen topa doğru vurmak itme faulü
	r = Snooker.new(15)
	r.reset(0)
	var rp := Vector2(0.5, 0.0)
	s = table({0: rp - Vector2(2.0 * s.R + 0.0004, 0.0), R0: rp, 6: Snooker.SPOTS[6]})
	r.begin_shot(s)
	res = r.judge(s, {"first": -1, "rail": false, "pots": [], "dir": Vector2(-1, 0)})
	check("17a değen top: uzağa, temas yok → faul değil", r.pre_touch == R0 and not res["foul"], str(res))
	r = Snooker.new(15)
	r.reset(0)
	r.begin_shot(s)
	res = r.judge(s, {"first": R0, "rail": false, "pots": [], "dir": Vector2(1, 0)})
	check("17b değen topa doğru → itme faulü", res["foul"] and str(res["reason"]).begins_with("İtme"), str(res))
	quit()
