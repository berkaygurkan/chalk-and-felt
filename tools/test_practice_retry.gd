extends SceneTree
## Execute: godot --headless --path . --script res://tools/test_practice_retry.gd

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)


func _run() -> void:
	var level: Node = load("res://main.tscn").instantiate()
	level.call("_use_test_configs")
	root.add_child(level)
	await process_frame
	var game: Variant = level
	game.set_process(false)
	for kind in ["pool", "snooker"]:
		game.game_id = kind
		game._new_game("practice")
		_expect(not game._practice_can_retry(), kind + ": no checkpoint before first shot")
		game.st = game.St.AIM
		var original: Dictionary = game._net_state({})
		var rotation: Array = game.sim.rot.duplicate()
		var target := Vector2(0.968, 0.251).normalized()
		game._do_shot(target, 3.0, -0.22, 0.19, 0.45)
		_expect(game.st == game.St.ROLLING, kind + ": realistic shot begins")
		game._practice_retry()
		_expect(game.st == game.St.ROLLING, kind + ": moving balls cannot be undone mid-shot")
		# Exercise the scratch/PLACE case after the initial shot settles.
		game.sim.moving = false
		game.sim.pos[0] += Vector2(0.13, 0.07)
		game.sim.rot[0] = Basis(Vector3.UP, 0.2)
		game.sim.on_table[1] = false
		game.sim.on_table[0] = false
		game._end_shot()
		_expect(game.st == game.St.PLACE, kind + ": scratch leads to a placement state")
		game._button("practice_retry")
		_expect(game.st == game.St.AIM and game.sim.on_table[0] and game.sim.on_table[1], kind + ": restores aiming, cue and object ball")
		_expect(game._net_state({}) == original, kind + ": restores position, velocity, spin and rules")
		_expect(game.sim.rot == rotation, kind + ": restores visual ball rotation")
		_expect(game.aim_dir.is_equal_approx(target), kind + ": restores aim")
		_expect(game.tip.is_equal_approx(Vector2(-0.44, -0.38)), kind + ": restores editable spin")
		_expect(game._practice_can_retry() and game.sim.events.is_empty(), kind + ": checkpoint repeatable, no stale collision events")
		game._new_game("local")
		_expect(not game._practice_can_retry(), kind + ": normal match has no training checkpoint")
	print("TRAINING_RETRY ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
