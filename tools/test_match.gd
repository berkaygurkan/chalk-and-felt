extends SceneTree
## Bot bota karşı tam maçlar (kurallar + fizik + bot), başsız:
## godot --headless --path . --script res://tools/test_match.gd
## Snooker: ... test_match.gd -- --snooker 6 [--frames 20] [--skill 0.6,0.6]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--snooker"):
		var i := args.find("--snooker")
		var reds := int(args[i + 1]) if args.size() > i + 1 else 6
		var frames := 20
		if args.has("--frames"):
			frames = int(args[args.find("--frames") + 1])
		var sk := [0.6, 0.6]
		if args.has("--skill"):
			var p := (args[args.find("--skill") + 1] as String).split(",")
			sk = [float(p[0]), float(p[1])]
		_snooker(reds, frames, sk)
		quit()
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var games := 20
	var shots_sum := 0
	var stuck := 0
	var fouls := 0
	var wins := [0, 0]
	var early8 := 0
	var bots := [PoolBot.new(), PoolBot.new()]
	bots[0].skill = 0.6
	bots[1].skill = 0.9
	for gi in games:
		var sim := PoolSim.new()
		var rules := EightBall.new()
		sim.rack(rng)
		rules.reset(gi % 2)
		var bih := false
		var shots := 0
		while rules.winner == -1 and shots < 150:
			shots += 1
			var plan: Dictionary
			if rules.is_break:
				sim.pos[0] = Vector2(-1.27 * 0.5, rng.randf_range(-0.1, 0.1))
				plan = {"dir": (Vector2(1.27 * 0.5, 0) - sim.pos[0]).normalized(), "speed": 6.2, "side": 0.0, "vert": -0.05, "place": Vector2.INF}
			else:
				plan = (bots[rules.current] as PoolBot).plan(sim, rules.targets(sim), bih, rng.randi())
				var pl: Vector2 = plan["place"]
				if pl != Vector2.INF:
					sim.pos[0] = pl
			var lb := rules.left_before_shot(sim)
			sim.shoot(plan["dir"], plan["speed"], plan["side"], plan["vert"])
			var first := -1
			var rail := false
			var pots: Array[int] = []
			var t := 0.0
			while t < 40.0:
				sim.step()
				t += PoolSim.DT
				for e in sim.events:
					if e[0] == PoolSim.EV_BALL and first == -1 and (e[1] == 0 or e[2] == 0):
						first = e[2] if e[1] == 0 else e[1]
					elif e[0] == PoolSim.EV_RAIL and first != -1:
						rail = true
					elif e[0] == PoolSim.EV_POCKET:
						pots.append(e[1])
				sim.events.clear()
				if not sim.moving:
					break
			var res := rules.evaluate(first, rail, pots, lb)
			if res["respot8"]:
				sim.respot(8)
			if not sim.on_table[0]:
				sim.on_table[0] = true
				sim.pos[0] = Vector2(-1.27 * 0.5, 0)
				while not sim.is_free(sim.pos[0], 0):
					sim.pos[0].y += 0.03
			if res["foul"]:
				fouls += 1
			bih = res["foul"]
			if res["winner"] != -1 and str(res["reason"]) != "":
				early8 += 1
		if rules.winner == -1:
			stuck += 1
		else:
			wins[rules.winner] += 1
		shots_sum += shots
	print("MAÇ x", games, ": ort vuruş=", shots_sum / float(games), " bitmeyen=", stuck, " faul/maç=", fouls / float(games),
		" galibiyet Orta/Zor=", wins, " 8 erken/faul biten=", early8)
	quit()


func _snooker(reds: int, frames: int, sk: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var bots := [PoolBot.new(), PoolBot.new()]
	bots[0].skill = sk[0]
	bots[1].skill = sk[1]
	var shots_sum := 0
	var stuck := 0
	var capped := 0
	var conceded := 0
	var fouls := 0
	var safeties := 0
	var pots := 0
	var pot_tries := 0
	var hb_sum := 0
	var wins := [0, 0]
	var plan_max := 0
	var plan_sum := 0
	var t_all := Time.get_ticks_msec()
	for fi in frames:
		var sim := PoolSim.new(TableSpec.SNOOKER12)
		var rules := Snooker.new(reds)
		rules.rack(sim, rng)
		rules.reset(fi % 2)
		var zone: int = rules.break_zone()
		var shots := 0
		var fframe := 0
		while rules.winner == -1 and shots < 400:
			if rules.should_concede(sim, rules.current):
				rules.winner = 1 - rules.current
				conceded += 1
				break
			shots += 1
			var t0 := Time.get_ticks_msec()
			var plan: Dictionary = (bots[rules.current] as PoolBot).plan(sim, rules.targets(sim), zone != GameRules.Zone.NONE, rng.randi(), {"want": rules.want})
			var dt := Time.get_ticks_msec() - t0
			plan_max = maxi(plan_max, dt)
			plan_sum += dt
			var pl: Vector2 = plan["place"]
			if pl != Vector2.INF:
				sim.pos[0] = pl
			if plan.get("safety", false):
				safeties += 1
			else:
				pot_tries += 1
			rules.begin_shot(sim)
			sim.shoot(plan["dir"], plan["speed"], plan["side"], plan["vert"])
			var first := -1
			var pts: Array[int] = []
			var t := 0.0
			while t < 60.0:
				sim.step()
				t += PoolSim.DT
				for e in sim.events:
					if e[0] == PoolSim.EV_BALL and first == -1 and (e[1] == 0 or e[2] == 0):
						first = e[2] if e[1] == 0 else e[1]
					elif e[0] == PoolSim.EV_POCKET:
						pts.append(e[1])
				sim.events.clear()
				if not sim.moving:
					break
			var res := rules.judge(sim, {"first": first, "rail": false, "pots": pts})
			rules.apply(sim, res)
			if res["foul"]:
				fouls += 1
				fframe += 1
			elif int(res["points"]) > 0:
				pots += 1
			zone = res["zone"]
			if res["reason"] == "Vuruş sınırı":
				capped += 1
		if rules.winner == -1:
			stuck += 1
		else:
			wins[rules.winner] += 1
		shots_sum += shots
		hb_sum += maxi(rules.best_brk[0], rules.best_brk[1])
		print("  frame %d: %d-%d vuruş=%d faul=%d en yüksek seri=%d/%d kazanan=%d" % [fi, rules.scores[0], rules.scores[1], shots, fframe,
				rules.best_brk[0], rules.best_brk[1], rules.winner])
	var n := float(frames)
	print("SNOOKER %d kırmızı x%d (beceri %s): ort vuruş=%.1f bitmeyen=%d sınıra takılan=%d pes=%d faul oranı=%.1f%% güvenlik=%.0f%% sokma isabeti=%.0f%% ort en yüksek seri=%.1f galibiyet=%s plan ort/maks=%d/%d ms toplam %d sn" % [
			reds, frames, str(sk), shots_sum / n, stuck, capped, conceded, 100.0 * fouls / maxf(shots_sum, 1), 100.0 * safeties / maxf(shots_sum, 1),
			100.0 * pots / maxf(pot_tries, 1), hb_sum / n, str(wins), plan_sum / maxi(shots_sum, 1), plan_max, (Time.get_ticks_msec() - t_all) / 1000])
