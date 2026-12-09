extends SceneTree
## Real scene + real rule engines; no wall-time delays or network connections.
## godot --headless --path . --script res://tools/test_power_modes.gd
const Clock := preload("res://scripts/power_shot_clock.gd")
const Game := preload("res://scripts/game.gd")
var g: Game
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func verify(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", title)


func start(game: String, seconds: int, m: String = "local", seat: int = 0) -> void:
	g.game_id = game
	g.power_pref = seconds > 0
	g.power_seconds_pref = seconds if seconds > 0 else 10
	g.match_over = true
	g.match_n = 3
	g.breaker = seat
	g._new_game(m)


func _run() -> void:
	var clock := Clock.new()
	verify(Clock.valid_seconds(9) == 10 and Clock.DEFAULT_SECONDS == 10, "valid/default seconds")
	for lim: int in Clock.OPTIONS:
		clock.reset(lim)
		verify(clock.seconds_left(999999999) == lim and not clock.expired(999999999), "unstarted %s"%lim)
		clock.resume(100)
		var deadline: int = 100 + lim * Clock.USEC
		verify(clock.seconds_left(deadline - 1) == 1 and not clock.expired(deadline - 1) and clock.expired(deadline), "exact deadline %s"%lim)
		clock.pause(100 + 800000)
		clock.resume(8000000)
		verify(clock.left_us(8000000) == lim * Clock.USEC - 800000, "fraction retained over pause %s"%lim)
	g = (preload("res://main.tscn") as PackedScene).instantiate()
	g._use_test_configs()
	root.add_child(g)
	g.set_process(false)
	g.rng.seed = 613
	g.seffaf = false
	for kind in ["pool", "snooker"]:
		for sec: int in Clock.OPTIONS:
			start(kind, sec)
			verify(g.power_seconds == sec and g.st == Game.St.PLACE and g._power_can_run(), "%s/%d opening placement timed"%[kind, sec])
			verify(g.shot_clock.seconds_left(Time.get_ticks_usec()) == sec, "fresh budget")
		start(kind, 0)
		verify(g.power_seconds == 0 and not g._power_tick(Time.get_ticks_usec() + 90000000), "classic unaffected "+kind)

	start("pool", 10)
	g.shot_clock.deadline_us = Time.get_ticks_usec() + 2300000
	g._open_menu()
	var paused_budget := g.shot_clock.remaining_us
	verify(g.st == Game.St.MENU and paused_budget > 0 and paused_budget <= 2300000, "menu suspends actual remainder")
	verify(not g._power_tick(Time.get_ticks_usec() + 90000000), "menu never forfeits")
	g.power_seconds_pref = 5
	g._button("g_snooker")
	g._resume()
	verify(g.game_id == "pool" and g.rules is EightBall, "changing selection during pause cannot mutate active game")
	verify(g.power_seconds == 10 and g.st == Game.St.PLACE and g.shot_clock.left_us(Time.get_ticks_usec()) <= paused_budget, "resume does not refill or apply changed prefs")
	# Snooker + 8-ball maintain a single time budget across ball placement and pullback.
	var place_deadline := g.shot_clock.deadline_us
	g.buttons.clear()
	g.mouse = g.w2s(g.sim.pos[0])
	g._on_click()
	verify(g.st == Game.St.AIM and g.shot_clock.deadline_us == place_deadline, "placing never refills the human turn")
	g._start_turn(GameRules.Zone.NONE)
	verify(g.shot_clock.seconds_left(Time.get_ticks_usec()) == 10, "same player next shot gets full clock")
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 1
	g._shoot(Vector2.RIGHT, 0.3, Vector2.ZERO)
	verify(g.rules.current == 1 and g.st == Game.St.PLACE and g.place_zone == GameRules.Zone.KITCHEN, "late opener passes intact break")
	verify(g.rules.is_break and g.rules.power_break() and not g.sim.moving and g.net_seq == 0, "late opener not physically struck")
	var sc := g.mstats.get_scope(0)
	verify(sc[0]["fouls"] == 1 and sc[0]["shots"] == 0 and sc[0]["pot_n"] == 0, "clock foul, no phantom shot or attempt")
	verify(not g._power_tick(Time.get_ticks_usec()), "no double timeout")
	g.rules.is_break = false
	g._start_turn(GameRules.Zone.NONE)
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 1
	verify(g._power_tick(Time.get_ticks_usec()) and g.rules.current == 0 and g.place_zone == GameRules.Zone.ANY, "pool foul gives anywhere in hand")
	g._start_turn(GameRules.Zone.NONE)
	g._shoot(Vector2.RIGHT, 0.12, Vector2.ZERO)
	verify(g.st == Game.St.ROLLING and g.sim.moving and not g._power_tick(Time.get_ticks_usec() + 90000000), "on-time shot processes without rolling timeout")

	start("snooker", 5)
	var orig: Vector2 = g.sim.pos[0]
	g.sim.pos[0] = g.sim.pos[1]  # uncommitted invalid hover
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 1
	verify(g._power_tick(Time.get_ticks_usec()), "snooker timeout")
	var sn := g.rules as Snooker
	verify(sn.scores == [0, 4] and g.st == Game.St.CHOICE and g.rules.current == 1, "snooker 4-point foul and normal choice")
	verify(g.sim.pos[0] == orig and not g.foul_pend["miss"] and not ("replace" in g.foul_pend["options"]), "no phantom miss/stale restore")
	verify(not g._power_tick(Time.get_ticks_usec() + 90000000), "foul choice clock paused")
	g._choose("play")
	verify(g.st == Game.St.PLACE and g.place_zone == GameRules.Zone.D and g._power_can_run(), "unconfirmed placement: opponent retains D")
	sn.want = 4 # Blue on: five penalty points.
	g._start_turn(GameRules.Zone.NONE)
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 1
	g._power_tick(Time.get_ticks_usec())
	verify(sn.scores == [5, 4] and sn.miss_count == [0, 0], "ball-on sets penalty; no three-miss escalation")
	g._choose("again")
	verify(sn.current == 1 and g.st == Game.St.AIM and g.shot_clock.seconds_left(Time.get_ticks_usec()) == 5, "replay offender gets fresh clock")
	for ball in range(1, g.sim.N):
		g.sim.on_table[ball] = ball == 6
	sn.want = 6
	sn.scores = [10, 2]
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 1
	g._power_tick(Time.get_ticks_usec())
	verify(sn.scores == [17, 2] and sn.winner == 0 and g.st == Game.St.OVER, "final black timeout follows normal 7-point frame resolution")

	start("pool", 15, "bot", 1)
	verify(g.st == Game.St.BOT and g._power_can_run(), "bot must also shoot on time")
	verify("Power" in g._record_key(), "power bot records separate")
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 1
	verify(g._power_tick(Time.get_ticks_usec()) and g.rules.current == 0 and g.st == Game.St.PLACE, "bot timeout hands opening to human")
	verify(g._power_can_run() and g.shot_clock.seconds_left(Time.get_ticks_usec()) == 15, "vs bot human gets fresh clock")
	# Expiry while the bot owns a worker must retire it without taking a ghost shot.
	g.skill_i = 0
	start("pool", 5, "bot", 0)
	g.rules.is_break = false
	g.rules.current = 1
	g._start_turn(GameRules.Zone.NONE)
	var prior_task := g.bot_task
	var prior_gen := g.bot_gen
	var prior_sequence := g.net_seq
	verify(prior_task >= 0, "non-break bot starts a worker")
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 1
	verify(g._power_tick(Time.get_ticks_usec()), "slow bot loses the turn")
	verify(g.bot_task == -1 and g.power_retired_tasks.has(prior_task) and g.bot_gen > prior_gen, "stale worker retired and invalidated")
	verify(g.rules.current == 0 and not g.sim.moving and g.net_seq == prior_sequence, "no ghost shot after bot timeout")
	start("pool", 10, "practice")
	verify(g.power_seconds == 0 and not g._power_can_run(), "practice always untimed")
	start("pool", 10)
	var snapshot := g._net_state({"game": "pool", "reds": 15, "players": ["A","B"]})
	g._new_game("net", snapshot)  # no host, no traffic; exercise actual guest initialization
	verify(g.power_seconds == 0 and not g._power_tick(Time.get_ticks_usec() + 90000000), "online remains classic, even with Power selected")
	print("POWER_CHECKS ", checks, " FAILURES ", failures)
	quit(1 if failures else 0)
