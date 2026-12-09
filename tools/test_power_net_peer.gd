extends SceneTree
## Paired localhost exercise; run one host and one client. No Steam or public relay.
const Game := preload("res://scripts/game.gd")
var g: Game
var expects_host := false
var kind := "pool"
var use_relay := false
var failed := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--test-host":
			expects_host = true
		elif arg == "--test-snooker":
			kind = "snooker"
		elif arg == "--test-relay":
			use_relay = true
	_run.call_deferred()


func check(condition: bool, title: String) -> void:
	if not condition:
		failed = true
		printerr("NET_ASSERT_FAIL ", title)


func _run() -> void:
	g = (preload("res://main.tscn") as PackedScene).instantiate()
	g._use_test_configs()
	root.add_child(g)
	g.seffaf = false
	g.game_id = kind
	g.breaker = 0
	g.profile_name = "Masa Sahibi" if expects_host else "Misafir Çığ"
	g.power_pref = expects_host
	g.power_seconds_pref = 5
	var code := "PWR8" if kind == "pool" else "PWRS"
	if use_relay:
		g.net.relay_url = "ws://127.0.0.1:28675"
		if expects_host:
			check(g.net.host_code(code), "host opens local relay")
			var until := Time.get_ticks_msec() + 8000
			while Time.get_ticks_msec() < until and g.net.room_code() != code:
				await process_frame
			check(g.net.room_code() == code, "relay issued expected room code")
		else:
			check(g.net.join_code(code), "client joins local relay")
	elif expects_host:
		check(g.net.host_ip(), "host listens")
	else:
		check(g.net.join_ip("127.0.0.1"), "client starts local join")
	if expects_host and not failed:
		print("TEST_NET_READY")
	if failed:
		quit(1)
		return
	var deadline := Time.get_ticks_msec() + 50000
	var shot_submitted := false
	var chose := false
	var choice_ms := 0
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not g._net_power():
			continue
		check(g.power_seconds == 5, "host clock option propagated")
		check(g.players == ["Masa Sahibi", "Misafir Çığ"], "chosen names transmitted to both peers")
		if kind == "pool":
			if not expects_host and g.rules.current == 1 and g.power_turn == 2 and g.power_ready and not shot_submitted:
				check(g.st == Game.St.PLACE and g.rules.is_break, "expired opening preserved opponent's kitchen break")
				g.buttons.clear()
				g.mouse = g.w2s(g.sim.pos[0])
				g._on_click()
				check(g.st == Game.St.AIM, "guest commits the cue placement")
				g._shoot(Vector2.RIGHT, 0.26, Vector2.ZERO)
				check(g.st == Game.St.WAIT and g.net_seq == 0 and not g.sim.moving, "guest waits for authority, no local shot yet")
				shot_submitted = true
			if g.net_seq == 1 and g.power_turn >= 3 and not g.sim.moving:
				check(not expects_host or g.power_ready == false, "only guest uses presentation-ready marker")
				check(g.mstats.get_scope(0)[0]["fouls"] == 1, "host timeout counted once")
				print("NET_MATCH_RESULT %s hash=%d q=%d turn=%d host=%s" % [kind, g._net_hash(), g.net_seq, g.power_turn, expects_host])
				await create_timer(0.35).timeout
				quit(1 if failed else 0)
				return
		else:
			var sn := g.rules as Snooker
			if not expects_host and g.st == Game.St.CHOICE and g.power_turn == 1 and not chose:
				check(sn.scores == [0, 4] and sn.miss_count == [0, 0], "first timeout: opponent receives 4, no fabricated miss")
				check(not g._power_display(), "clock is paused for foul choice")
				if choice_ms == 0:
					choice_ms = Time.get_ticks_msec()
				elif Time.get_ticks_msec() - choice_ms > 1100:
					g._choose("play")
					chose = true
			if sn.scores == [4, 4]:
				check(g.power_turn == 2 and g.net_seq == 0 and not g.sim.moving, "two timeouts, zero physical shots")
				check(g.foul_pend.get("zone") == GameRules.Zone.D, "D placement preserved")
				print("NET_MATCH_RESULT %s hash=%d q=%d turn=%d host=%s" % [kind, g._net_hash(), g.net_seq, g.power_turn, expects_host])
				await create_timer(0.35).timeout
				quit(1 if failed else 0)
				return
	printerr("NET_ASSERT_FAIL deadline state=%s turn=%d q=%d" % [g.st, g.power_turn, g.net_seq])
	quit(1)
