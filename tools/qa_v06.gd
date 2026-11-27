extends SceneTree
## v0.6 QA: bot-bot beceri matrisi + kural kenar durumları + fizik fuzz (başsız).
## godot --headless --path . --script res://tools/qa_v06.gd -- --mode=match --a=0.25 --b=0.6 --games=30 --seed=1 --out=qa/v06/m_e_m.json
## godot --headless --path . --script res://tools/qa_v06.gd -- --mode=rules
## godot --headless --path . --script res://tools/qa_v06.gd -- --mode=fuzz --n=1500 --seed=5 --out=qa/v06/fuzz.json

var HX := 1.27
var HY := 0.635
var R := 0.028575

var args := {}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var s := str(a).trim_prefix("--")
		var kv := s.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var mode := str(args.get("mode", "match"))
	if mode == "match":
		_match()
	elif mode == "rules":
		_rules()
	elif mode == "fuzz":
		_fuzz()
	elif mode == "jaw":
		_jaw()
	elif mode == "brk":
		_brk()
	quit()


func _save(d: Dictionary) -> void:
	var path := str(args.get("out", ""))
	print(JSON.stringify(d))
	if path != "":
		var f := FileAccess.open("res://" + path, FileAccess.WRITE)
		f.store_string(JSON.stringify(d, "  "))
		f.close()


## Duran masada denetim: üst üste binme, masa dışı, cep ağzında asılı kalma
func _inspect(sim: PoolSim, acc: Dictionary) -> void:
	for i in 16:
		if not sim.on_table[i]:
			continue
		var p: Vector2 = sim.pos[i]
		if is_nan(p.x) or is_nan(p.y):
			acc["nan"] += 1
			continue
		if absf(p.x) > HX - R + 0.002 or absf(p.y) > HY - R + 0.002:
			acc["beyond_cushion"] += 1   # cep ağzı içinde (çene arasında) duran top
		if absf(p.x) > HX + 0.01 or absf(p.y) > HY + 0.01:
			acc["off_table"] += 1
		for k in sim.pockets.size():
			var pk := sim.pockets[k]
			if p.distance_to(Vector2(pk.x, pk.y)) < pk.z + 0.035:
				acc["lip_hang"] += 1
		for j in range(i + 1, 16):
			if sim.on_table[j] and p.distance_to(sim.pos[j]) < 2.0 * R - 0.0005:
				acc["overlap"] += 1


## Tek vuruşu sonuna kadar oynat
func _run_shot(sim: PoolSim, cap: float, acc: Dictionary) -> Dictionary:
	var first := -1
	var rail := false
	var pots: Array[int] = []
	var t := 0.0
	var escapes := 0
	while t < cap:
		sim.step()
		t += PoolSim.DT
		for e in sim.events:
			if e[0] == PoolSim.EV_BALL and first == -1 and (e[1] == 0 or e[2] == 0):
				first = e[2] if e[1] == 0 else e[1]
			elif e[0] == PoolSim.EV_RAIL and first != -1:
				rail = true
			elif e[0] == PoolSim.EV_POCKET:
				pots.append(e[1])
				var pk := sim.pockets[e[2]]
				if (sim.pos[e[1]] as Vector2).distance_to(Vector2(pk.x, pk.y)) > pk.z + 0.005:
					escapes += 1
		sim.events.clear()
		if not sim.moving:
			break
	if t >= cap:
		acc["timeout"] += 1
	acc["escape"] += escapes
	acc["tmax"] = maxf(float(acc["tmax"]), t)
	return {"first": first, "rail": rail, "pots": pots, "t": t}


func _new_acc() -> Dictionary:
	return {"nan": 0, "beyond_cushion": 0, "off_table": 0, "lip_hang": 0, "overlap": 0, "timeout": 0, "escape": 0, "tmax": 0.0}


func _match() -> void:
	var sk := [float(args.get("a", "0.6")), float(args.get("b", "0.9"))]
	var games := int(args.get("games", "20"))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(args.get("seed", "1"))
	var bots := [PoolBot.new(), PoolBot.new()]
	bots[0].skill = sk[0]
	bots[1].skill = sk[1]
	var acc := _new_acc()
	var st := {
		"games": games, "skills": sk, "wins": [0, 0], "wins_as_breaker": 0, "unfinished": 0,
		"shots": [], "fouls": {}, "end_reasons": {}, "break_pots": 0, "break_scratch": 0, "break_8": 0, "break_dry": 0,
		"shots_by": [0, 0], "attempts_by": [0, 0], "target_potted_by": [0, 0], "legal_pot_by": [0, 0], "scratch_by": [0, 0],
		"foul_by": [0, 0], "safety_by": [0, 0], "break_and_run": 0, "max_run": 0, "plan_ms": [0, 0], "turn_with_bih": 0,
		"bih_pot_by": [0, 0], "bih_shots_by": [0, 0], "eight_shots": 0, "eight_made": 0, "visits": 0,
	}
	for gi in games:
		var sim := PoolSim.new()
		var rules := EightBall.new()
		sim.rack(rng)
		var breaker := gi % 2
		rules.reset(breaker)
		var bih := false
		var shots := 0
		var run := 0
		var visit_player := -1
		var other_shot := false
		while rules.winner == -1 and shots < 200:
			shots += 1
			var p := rules.current
			var plan: Dictionary
			var was_break := rules.is_break
			if was_break:
				sim.pos[0] = Vector2(-HX * 0.5, rng.randf_range(-0.12, 0.12))
				var d := (Vector2(HX * 0.5, rng.randf_range(-0.004, 0.004)) - sim.pos[0]).normalized()
				plan = {"dir": d, "speed": lerpf(8.6, 8.8, (bots[breaker] as PoolBot).skill) + rng.randf_range(-0.3, 0.3), "side": 0.0, "vert": 0.15, "place": Vector2.INF, "pocket": -1, "target": -1}
			else:
				var tg := rules.targets(sim)
				var t0 := Time.get_ticks_msec()
				plan = (bots[p] as PoolBot).plan(sim, tg, bih, rng.randi())
				st["plan_ms"][p] += Time.get_ticks_msec() - t0
				var pl: Vector2 = plan["place"]
				if pl != Vector2.INF:
					sim.pos[0] = pl
				st["shots_by"][p] += 1
				if p != breaker:
					other_shot = true
				if int(plan["pocket"]) >= 0:
					st["attempts_by"][p] += 1
				else:
					st["safety_by"][p] += 1
				if bih:
					st["bih_shots_by"][p] += 1
				if tg.size() == 1 and tg[0] == 8:
					st["eight_shots"] += 1
			var lb := rules.left_before_shot(sim)
			sim.shoot(plan["dir"], plan["speed"], plan["side"], plan["vert"])
			var r := _run_shot(sim, 40.0, acc)
			var pots: Array[int] = r["pots"]
			var res := rules.evaluate(r["first"], r["rail"], pots, lb)
			if was_break:
				var n_obj := 0
				for b in pots:
					if b != 0:
						n_obj += 1
				st["break_pots"] += n_obj
				if pots.has(0):
					st["break_scratch"] += 1
				if pots.has(8):
					st["break_8"] += 1
				if n_obj == 0:
					st["break_dry"] += 1
			else:
				if pots.has(int(plan["target"])):
					st["target_potted_by"][p] += 1
				if res["cont"] or (res["winner"] == p):
					st["legal_pot_by"][p] += 1
					if bih:
						st["bih_pot_by"][p] += 1
				if pots.has(0):
					st["scratch_by"][p] += 1
				if res["foul"]:
					st["foul_by"][p] += 1
				if int(plan["target"]) == 8 and res["winner"] == p:
					st["eight_made"] += 1
			if res["foul"]:
				var why := str(res["reason"])
				st["fouls"][why] = int(st["fouls"].get(why, 0)) + 1
			# seri (aynı ziyaret içinde cebe sokulan)
			if res["cont"] and not was_break:
				run += 1
				st["max_run"] = maxi(st["max_run"], run)
			elif not res["cont"]:
				run = 0
				st["visits"] += 1
			if res["respot8"]:
				sim.respot(8)
			if not sim.on_table[0]:
				sim.on_table[0] = true
				sim.pos[0] = Vector2(-HX * 0.5, 0)
				while not sim.is_free(sim.pos[0], 0):
					sim.pos[0].y += 0.03
			_inspect(sim, acc)
			bih = res["foul"]
			if res["winner"] != -1:
				var w: int = res["winner"]
				st["wins"][w] += 1
				if w == breaker:
					st["wins_as_breaker"] += 1
				var why2 := str(res["reason"])
				if why2 == "":
					why2 = "8 temiz"
				st["end_reasons"][why2] = int(st["end_reasons"].get(why2, 0)) + 1
				if w == breaker and not other_shot and why2 == "8 temiz":
					st["break_and_run"] += 1
		if rules.winner == -1:
			st["unfinished"] += 1
		st["shots"].append(shots)
	st["phys"] = acc
	_save(st)


# ---------------------------------------------------------------- kurallar

func _ev(rules: EightBall, first: int, rail: bool, pots: Array[int], lb: int) -> Dictionary:
	return rules.evaluate(first, rail, pots, lb)


func _rules() -> void:
	var out: Array = []
	var r := EightBall.new()
	# 1 açılışta yalnız 8 düştü
	r.reset(0)
	var d := _ev(r, 1, true, [8] as Array[int], -1)
	out.append(["açılış: yalnız 8 düştü", d, "WPA: açan devam eder (8 yerine konur)", "cont=%s cur=%d" % [d["cont"], r.current]])
	# 2 açılışta 8 + beyaz
	r.reset(0)
	d = _ev(r, 1, true, [8, 0] as Array[int], -1)
	out.append(["açılış: 8+beyaz", d, "faul + 8 yerine, oyun sürer", "foul=%s winner=%d respot=%s" % [d["foul"], d["winner"], d["respot8"]]])
	# 3 açılış ıska
	r.reset(0)
	d = _ev(r, -1, false, [] as Array[int], -1)
	out.append(["açılış ıska", d, "faul", "foul=%s" % d["foul"]])
	# 4 açılışta düz+çizgili: masa açık kalmalı
	r.reset(0)
	d = _ev(r, 1, true, [3, 11] as Array[int], -1)
	out.append(["açılış: 3 ve 11 düştü", d, "masa açık, açan devam", "groups=%s cont=%s" % [str(r.groups), d["cont"]]])
	# 5 açık masa: çizgiliye vur, düz sok → düz atanır (WPA: açık masada kombinasyon serbest)
	r.reset(0); r.is_break = false
	d = _ev(r, 10, false, [2] as Array[int], -1)
	out.append(["açık masa: 10'a vur, 2 düşsün", d, "geçerli, düz atanır", "groups=%s foul=%s" % [str(r.groups), d["foul"]]])
	# 6 açık masa: 1 ve 9 birlikte
	r.reset(0); r.is_break = false
	d = _ev(r, 1, false, [9, 1] as Array[int], -1)
	out.append(["açık masa: 9 sonra 1 düştü", d, "WPA: oyuncu seçer / çağrılan; burada ilk düşen", "groups=%s" % str(r.groups)])
	# 7 açık masa: önce 8'e vurma
	r.reset(0); r.is_break = false
	d = _ev(r, 8, true, [] as Array[int], -1)
	out.append(["açık masa: önce 8", d, "faul", "foul=%s" % d["foul"]])
	# 8 grup: son top + 8 aynı vuruşta
	r.reset(0); r.is_break = false; r.groups = [1, 2]
	d = _ev(r, 5, false, [5, 8] as Array[int], 1)
	out.append(["son kendi topu + 8 birlikte", d, "kaybeder", "winner=%d reason=%s" % [d["winner"], d["reason"]]])
	# 9 8'i sok + beyaz düşer
	r.reset(0); r.is_break = false; r.groups = [1, 2]
	d = _ev(r, 8, false, [8, 0] as Array[int], 0)
	out.append(["8 + beyaz", d, "kaybeder", "winner=%d reason=%s" % [d["winner"], d["reason"]]])
	# 10 8 temiz
	r.reset(0); r.is_break = false; r.groups = [1, 2]
	d = _ev(r, 8, false, [8] as Array[int], 0)
	out.append(["8 temiz", d, "kazanır", "winner=%d" % d["winner"]])
	# 11 rakip topuna önce vur
	r.reset(0); r.is_break = false; r.groups = [1, 2]
	d = _ev(r, 12, true, [3] as Array[int], 4)
	out.append(["önce rakip topu, kendi topu düştü", d, "faul, sıra geçer", "foul=%s cont=%s cur=%d" % [d["foul"], d["cont"], r.current]])
	# 12 değdi, top düşmedi, banda gitmedi
	r.reset(0); r.is_break = false; r.groups = [1, 2]
	d = _ev(r, 3, false, [] as Array[int], 4)
	out.append(["bant yok", d, "faul", "foul=%s" % d["foul"]])
	# 13 yalnız rakip topu düştü (geçerli vuruş)
	r.reset(0); r.is_break = false; r.groups = [1, 2]
	d = _ev(r, 3, false, [12] as Array[int], 4)
	out.append(["yalnız rakip topu düştü", d, "faul yok, sıra geçer", "foul=%s cur=%d" % [d["foul"], r.current]])
	# 14 açık masada faulle top düştü → grup atanmamalı
	r.reset(0); r.is_break = false
	d = _ev(r, 3, true, [3, 0] as Array[int], -1)
	out.append(["açık masa faul + top", d, "grup atanmaz", "groups=%s" % str(r.groups)])
	# 15 8'de: önce kendi (bitmiş) grubuna değil başka topa vurma
	r.reset(0); r.is_break = false; r.groups = [1, 2]
	d = _ev(r, 9, true, [] as Array[int], 0)
	out.append(["8 sırasında önce 9", d, "faul", "foul=%s reason=%s" % [d["foul"], d["reason"]]])
	# 16 açılış: beyaz düştü ve top düştü
	r.reset(0)
	d = _ev(r, 1, true, [4, 0] as Array[int], -1)
	out.append(["açılış: 4 + beyaz", d, "faul, sıra geçer, masa açık", "foul=%s cur=%d groups=%s" % [d["foul"], r.current, str(r.groups)]])
	# 17 açık masa, faul yok, top + 8 birlikte (8 erken)
	r.reset(0); r.is_break = false
	d = _ev(r, 2, true, [2, 8] as Array[int], -1)
	out.append(["açık masa 2 + 8", d, "kaybeder", "winner=%d" % d["winner"]])
	var lines: Array = []
	for o in out:
		print("KURAL | %s | beklenen: %s | sonuç: %s" % [o[0], o[2], o[3]])
		lines.append({"case": o[0], "expect": o[2], "got": o[3]})
	# respot: 8 noktası doluyken
	var s := PoolSim.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	s.rack(rng)
	s.on_table[8] = false
	s.respot(8)
	var ok := s.is_free(s.pos[8], 8)
	print("KURAL | 8 yeniden koyma (diziliş duruyorken) | serbest yer=", ok, " poz=", s.pos[8])
	lines.append({"case": "respot dolu", "got": "free=%s pos=%s" % [ok, s.pos[8]]})
	_save({"rules": lines})


# ---------------------------------------------------------------- fizik fuzz

func _fuzz() -> void:
	var n := int(args.get("n", "1000"))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(args.get("seed", "5"))
	var acc := _new_acc()
	var jaw := {"shots": 0, "potted": 0, "rattle_stop": 0}
	var times: Array[float] = []
	for k in n:
		var s := PoolSim.new()
		var nb := rng.randi_range(2, 16)
		for i in 16:
			s.on_table[i] = i < nb
			if i < nb:
				var q := Vector2.ZERO
				var g := 0
				while g < 500:
					g += 1
					q = Vector2(rng.randf_range(-HX + R, HX - R), rng.randf_range(-HY + R, HY - R))
					if s.is_free(q, i):
						break
				s.pos[i] = q
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var spd := rng.randf_range(0.3, 7.0)
		if k % 3 == 0:
			spd = 7.0   # azami güç: bant/çene delmesi
		s.shoot(dir, spd, rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5))
		var r := _run_shot(s, 60.0, acc)
		times.append(float(r["t"]))
		_inspect(s, acc)
	# cep çenesi hedefli: tek top, cebe çeşitli açı/hızda
	for k in 600:
		var s := PoolSim.new()
		for i in 16:
			s.on_table[i] = i == 0
		var pk := rng.randi_range(0, 5)
		var aim: Vector2 = s.pocket_aim[pk]
		var from := Vector2(rng.randf_range(-HX + 0.2, HX - 0.2), rng.randf_range(-HY + 0.15, HY - 0.15))
		s.pos[0] = from
		var off := rng.randf_range(-0.06, 0.06)
		var d := (aim - from).normalized()
		var tgt := aim + Vector2(-d.y, d.x) * off
		s.shoot((tgt - from).normalized(), rng.randf_range(0.6, 7.0), 0.0, 0.0)
		var r := _run_shot(s, 60.0, acc)
		jaw["shots"] += 1
		if (r["pots"] as Array).has(0):
			jaw["potted"] += 1
		elif absf(s.pos[0].x) > HX - R + 0.002 or absf(s.pos[0].y) > HY - R + 0.002:
			jaw["rattle_stop"] += 1
		_inspect(s, acc)
	times.sort()
	_save({"fuzz_n": n, "phys": acc, "jaw": jaw, "t_med": times[times.size() / 2], "t_p99": times[int(times.size() * 0.99)], "t_max": times[-1]})


## Yavaş topun cep boğazında durduğu yerler (mode=jaw)
func _jaw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var acc := _new_acc()
	var n := int(args.get("n", "3000"))
	var stuck := 0
	var deep := 0
	var potted := 0
	var shown := 0
	for k in n:
		var s := PoolSim.new()
		for i in 16:
			s.on_table[i] = i == 0
		var pk := rng.randi_range(0, 5)
		var aim: Vector2 = s.pocket_aim[pk]
		var from := Vector2(rng.randf_range(-HX + 0.2, HX - 0.2), rng.randf_range(-HY + 0.15, HY - 0.15))
		s.pos[0] = from
		var d := (aim - from).normalized()
		var tgt := aim + Vector2(-d.y, d.x) * rng.randf_range(-0.08, 0.08)
		var dist := from.distance_to(aim)
		var v0 := sqrt(2.0 * 0.0105 * PoolSim.G * dist) * 1.0 + rng.randf_range(0.0, 0.5)
		s.shoot((tgt - from).normalized(), v0 * 1.3, 0.0, 0.0)
		_run_shot(s, 60.0, acc)
		if not s.on_table[0]:
			potted += 1
			continue
		var p := s.pos[0]
		if absf(p.x) > HX - R + 0.002 or absf(p.y) > HY - R + 0.002:
			stuck += 1
			if absf(p.x) > HX or absf(p.y) > HY:
				deep += 1
				if shown < 8:
					shown += 1
					var bd := INF
					for q in s.pockets:
						bd = minf(bd, p.distance_to(Vector2(q.x, q.y)) - q.z)
					print("DERIN cep=%d poz=%s yakalamaya=%.3f m" % [pk, p, bd])
	print("JAW n=%d düştü=%d boğazda_duran=%d bant_çizgisi_ötesi=%d" % [n, potted, stuck, deep])


## İnsan benzeri açılış çeşitliliği (mode=brk): konum, nişan kayması, güç
func _brk() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var acc := _new_acc()
	var cfgs := [["bot K 0.25", 0.12, 0.004, 7.1, 7.7], ["bot O 0.6", 0.12, 0.004, 7.4, 8.0], ["bot Z 0.9", 0.12, 0.004, 8.0, 8.6], ["insan tam güç kenardan", 0.45, 0.02, 6.2, 6.75], ["insan orta güç", 0.3, 0.015, 3.5, 5.0]]
	if args.has("lo"):
		cfgs = []
		for lo in str(args["lo"]).split(","):
			cfgs.append(["lo=" + lo, 0.12, 0.004, float(lo), float(lo) + 0.6])
	for cfg in cfgs:
		var n := int(args.get("n", "300"))
		var pots := 0
		var b8 := 0
		var scr := 0
		var dry := 0
		for k in n:
			var s := PoolSim.new()
			s.rack(rng)
			s.pos[0] = Vector2(-HX * 0.5 - rng.randf_range(0.0, 0.2), rng.randf_range(-cfg[1], cfg[1]))
			var d := (Vector2(HX * 0.5, rng.randf_range(-cfg[2], cfg[2])) - s.pos[0]).normalized()
			if args.has("vert"):
				s.shoot(d, rng.randf_range(cfg[3], cfg[4]), float(args.get("side", "0")), float(args["vert"]))
			else:
				s.shoot(d, rng.randf_range(cfg[3], cfg[4]), 0.0, rng.randf_range(-0.2, 0.0))
			var r := _run_shot(s, 60.0, acc)
			var p: Array[int] = r["pots"]
			var c := 0
			for b in p:
				if b != 0:
					c += 1
			pots += c
			if p.has(8):
				b8 += 1
			if p.has(0):
				scr += 1
			if c == 0:
				dry += 1
		print("BREAK %s: off=%d ort top=%.2f boş=%.0f%% 8=%.1f%% beyaz=%.1f%%" % [cfg[0], acc["off_table"] + acc["beyond_cushion"] + acc["escape"], pots / float(n), dry * 100.0 / n, b8 * 100.0 / n, scr * 100.0 / n])
