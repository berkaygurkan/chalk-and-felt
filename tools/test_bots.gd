extends SceneTree
## Bot seviyeleri karşılaştırma (bot v2), başsız:
## godot --headless --path . --script res://tools/test_bots.gd -- --levels 3,2 [--games 20] [--seed 7]
## Snooker: ... -- --snooker 6 --levels 3,2 [--frames 10]
## Seviye: 0 Kolay, 1 Orta (eski bot), 2 Zor, 3 Pro. Oyuncu 0 = ilk seviye. 8 top: 8 çağrılan cebe girmezse kayıp.

var st := {}   # oyuncu → istatistik


func _new_stats() -> Dictionary:
	return {"shots": 0, "fouls": 0, "scratch": 0, "tries": 0, "pots": 0, "safety": 0, "pmax": 0, "psum": 0, "wins": 0, "hb": 0}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var lv := [3, 2]
	if args.has("--levels"):
		var p := (args[args.find("--levels") + 1] as String).split(",")
		lv = [int(p[0]), int(p[1])]
	var seed_v := 2026
	if args.has("--seed"):
		seed_v = int(args[args.find("--seed") + 1])
	st = {0: _new_stats(), 1: _new_stats()}
	var bots := [PoolBot.new(), PoolBot.new()]
	bots[0].level = lv[0]
	bots[1].level = lv[1]
	var t0 := Time.get_ticks_msec()
	if args.has("--snooker"):
		var reds := int(args[args.find("--snooker") + 1])
		var frames := 10
		if args.has("--frames"):
			frames = int(args[args.find("--frames") + 1])
		_snooker(bots, reds, frames, seed_v, lv)
	else:
		var games := 20
		if args.has("--games"):
			games = int(args[args.find("--games") + 1])
		_eight(bots, games, seed_v, lv)
	print("toplam %d sn" % ((Time.get_ticks_msec() - t0) / 1000))
	quit()


func _report(title: String, n: int, stuck: int, lv: Array) -> void:
	print("%s: bitmeyen=%d" % [title, stuck])
	for p in 2:
		var s: Dictionary = st[p]
		print("  seviye %d: galibiyet %d/%d (%.0f%%) faul %.1f%% beyaz cebe %.1f%% sokma isabeti %.0f%% (%d/%d) güvenlik %.0f%% plan ort/maks %d/%d ms%s" % [
				lv[p], s["wins"], n, 100.0 * s["wins"] / maxf(n, 1), 100.0 * s["fouls"] / maxf(s["shots"], 1),
				100.0 * s["scratch"] / maxf(s["shots"], 1), 100.0 * s["pots"] / maxf(s["tries"], 1), s["pots"], s["tries"],
				100.0 * s["safety"] / maxf(s["shots"], 1), s["psum"] / maxi(s["shots"], 1), s["pmax"],
				(" ort en yüksek seri %.1f" % (float(s["hb"]) / maxf(n, 1))) if title.begins_with("SNOOKER") else ""])
		if s.has("fr"):
			print("    faul nedenleri (G=güvenlik, S=sokma): ", s["fr"])


func _timed_plan(bot: PoolBot, p: int, sim: PoolSim, tg: Array[int], bih: bool, sd: int, ctx: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var plan := bot.plan(sim, tg, bih, sd, ctx)
	var dt := Time.get_ticks_msec() - t0
	st[p]["pmax"] = maxi(st[p]["pmax"], dt)
	st[p]["psum"] += dt
	st[p]["shots"] += 1
	return plan


func _shoot(sim: PoolSim, plan: Dictionary) -> Dictionary:
	sim.shoot(plan["dir"], plan["speed"], plan["side"], plan["vert"])
	var first := -1
	var rail := false
	var pots: Array[int] = []
	var pk: Array[int] = []
	var t := 0.0
	while t < 60.0:
		sim.step()
		t += PoolSim.DT
		for e in sim.events:
			if e[0] == PoolSim.EV_BALL and first == -1 and (e[1] == 0 or e[2] == 0):
				first = e[2] if e[1] == 0 else e[1]
			elif e[0] == PoolSim.EV_RAIL and first != -1:
				rail = true
			elif e[0] == PoolSim.EV_POCKET:
				pots.append(e[1])
				pk.append(e[2])
		sim.events.clear()
		if not sim.moving:
			break
	return {"first": first, "rail": rail, "pots": pots, "pk": pk, "dir": plan["dir"]}


func _eight(bots: Array, games: int, seed_v: int, lv: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var stuck := 0
	var wrong8 := 0
	for gi in games:
		var sim := PoolSim.new()
		var rules := EightBall.new()
		sim.rack(rng)
		rules.reset(gi % 2)
		var bih := false
		var shots := 0
		while rules.winner == -1 and shots < 200:
			shots += 1
			var plan: Dictionary
			var p := rules.current
			var brk := rules.is_break
			if brk:
				sim.pos[0] = Vector2(-1.27 * 0.5, rng.randf_range(-0.1, 0.1))
				plan = {"dir": (Vector2(1.27 * 0.5, 0) - sim.pos[0]).normalized(), "speed": 6.2, "side": 0.0, "vert": -0.05, "place": Vector2.INF}
			else:
				plan = _timed_plan(bots[p], p, sim, rules.targets(sim), bih, rng.randi(), {})
				var pl: Vector2 = plan["place"]
				if pl != Vector2.INF:
					sim.pos[0] = pl
				if plan.get("safety", false) or int(plan.get("pocket", -1)) < 0:
					st[p]["safety"] += 1
				else:
					st[p]["tries"] += 1
			var call := int(plan.get("call", -1))
			if call == -1 and int(plan.get("target", -1)) == 8:
				call = int(plan.get("pocket", -1))
			var lb := rules.left_before_shot(sim)
			var r := _shoot(sim, plan)
			var res := rules.evaluate(r["first"], r["rail"], r["pots"], lb)
			if res["winner"] == p and (r["pots"] as Array).has(8):
				var k8: int = (r["pk"] as Array)[(r["pots"] as Array).find(8)]
				if k8 != call:
					res["winner"] = 1 - p
					rules.winner = 1 - p
					wrong8 += 1
			if res["respot8"]:
				sim.respot(8)
			if not sim.on_table[0]:
				sim.on_table[0] = true
				sim.pos[0] = Vector2(-1.27 * 0.5, 0)
				while not sim.is_free(sim.pos[0], 0):
					sim.pos[0].y += 0.03
			if not brk:
				if res["foul"]:
					st[p]["fouls"] += 1
					var key := "%s%s" % ["G:" if plan.get("safety", false) else "S:", res["reason"]]
					var fr: Dictionary = st[p].get("fr", {})
					fr[key] = int(fr.get(key, 0)) + 1
					st[p]["fr"] = fr
				if (r["pots"] as Array).has(0):
					st[p]["scratch"] += 1
				if not plan.get("safety", false) and int(plan.get("pocket", -1)) >= 0 and (res["cont"] or res["winner"] == p):
					st[p]["pots"] += 1
			bih = res["foul"]
		if rules.winner == -1:
			stuck += 1
		else:
			st[rules.winner]["wins"] += 1
	_report("8 TOP x%d (8 yanlış cebe=%d)" % [games, wrong8], games, stuck, lv)


func _snooker(bots: Array, reds: int, frames: int, seed_v: int, lv: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var stuck := 0
	for fi in frames:
		var sim := PoolSim.new(TableSpec.SNOOKER12)
		var rules := Snooker.new(reds)
		rules.rack(sim, rng)
		rules.reset(fi % 2)
		var zone: int = rules.break_zone()
		var shots := 0
		while rules.winner == -1 and shots < 400:
			var p := rules.current
			if rules.should_concede(sim, p):
				rules.winner = 1 - p
				break
			shots += 1
			var plan := _timed_plan(bots[p], p, sim, rules.targets(sim), zone != GameRules.Zone.NONE, rng.randi(), {"want": rules.want})
			var pl: Vector2 = plan["place"]
			if pl != Vector2.INF:
				sim.pos[0] = pl
			if plan.get("safety", false):
				st[p]["safety"] += 1
			else:
				st[p]["tries"] += 1
			var snap_pos := sim.pos.duplicate()
			var snap_on := sim.on_table.duplicate()
			var snap_want := rules.want
			rules.begin_shot(sim)
			var r := _shoot(sim, plan)
			var res := rules.judge(sim, r)
			rules.apply(sim, res)
			if (r["pots"] as Array).has(0):
				st[p]["scratch"] += 1
			if res["foul"]:
				st[p]["fouls"] += 1
				var key := "%s%s" % ["G:" if plan.get("safety", false) else "S:", res["reason"]]
				var fr: Dictionary = st[p].get("fr", {})
				fr[key] = int(fr.get(key, 0)) + 1
				st[p]["fr"] = fr
				if OS.get_cmdline_user_args().has("--debug"):
					print("    FAUL p%d want=%d hedef=%d ilk=%d ev=%.2f ölçü=%d sebep=%s" % [p, snap_want, int(plan.get("target", -1)), int(r["first"]),
							float(plan.get("ev", 0.0)), int((bots[p] as PoolBot).last_sims), res["reason"]])
			elif int(res["points"]) > 0 and not plan.get("safety", false):
				st[p]["pots"] += 1
			zone = res["zone"]
			var opts: Array = res.get("options", [])
			if res["foul"] and not opts.is_empty() and rules.winner == -1:
				var o := 1 - p
				var ch: String = (bots[o] as PoolBot).after_foul_choice(sim, rules.targets(sim), opts)
				rules.choose(ch, p)
				if ch == "replace":
					sim.pos = snap_pos
					sim.on_table = snap_on
					for i in sim.N:
						sim.vel[i] = Vector2.ZERO
						sim.spin[i] = Vector3.ZERO
					rules.want = snap_want
					zone = GameRules.Zone.NONE
		if rules.winner == -1:
			stuck += 1
		else:
			st[rules.winner]["wins"] += 1
		st[0]["hb"] += rules.best_brk[0]
		st[1]["hb"] += rules.best_brk[1]
		print("  frame %d: %d-%d vuruş=%d en yüksek seri=%d/%d kazanan=%d" % [fi, rules.scores[0], rules.scores[1], shots,
				rules.best_brk[0], rules.best_brk[1], rules.winner])
	_report("SNOOKER %d kırmızı x%d" % [reds, frames], frames, stuck, lv)
