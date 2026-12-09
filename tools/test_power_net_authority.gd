extends SceneTree
## Deterministic edge test: queued legitimate guest release after the host deadline.
const Game := preload("res://scripts/game.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var g: Game = (preload("res://main.tscn") as PackedScene).instantiate()
	g._use_test_configs()
	root.add_child(g)
	g.power_pref = true
	g.power_seconds_pref = 5
	g.game_id = "pool"
	g.net.mode = "host"
	g.net.peer_power = true
	g.breaker = 1
	g._new_game("net")
	g.set_process(false)
	assert(g.st == Game.St.REMOTE and g.power_turn == 1 and g.rules.current == 1)
	var packet := {"q": g.net_seq, "pe": g.power_epoch, "pt": g.power_turn, "seat": 1, "c": g.sim.pos[0],
		"d": Vector2.RIGHT, "pw": 0.30, "sd": 0.0, "vt": 0.0, "call": -1}
	g.shot_clock.deadline_us = Time.get_ticks_usec() - 500
	g._net_remote_shot(packet)
	assert(g.net_seq == 0 and not g.sim.moving and g.rules.current == 0 and g.power_turn == 2)
	assert(g.mstats.get_scope(0)[1]["fouls"] == 1)
	var h := g._net_hash()
	g._net_remote_shot(packet)
	assert(g._net_hash() == h and g.power_turn == 2 and g.mstats.get_scope(0)[1]["fouls"] == 1)
	g.rules.current = 1
	g._start_turn(GameRules.Zone.KITCHEN)
	var next_deadline := g.shot_clock.deadline_us
	g._net_remote_shot(packet)
	assert(g.net_seq == 0 and g.st == Game.St.REMOTE and g.shot_clock.deadline_us == next_deadline)
	var old_room: int = g.power_epoch
	g._new_game("net")
	assert(g.power_epoch != old_room)
	g._net_remote_shot(packet)
	assert(g.net_seq == 0 and not g.sim.moving)
	print("POWER_AUTHORITY_LATE_AND_STALE_PASS")
	quit()
