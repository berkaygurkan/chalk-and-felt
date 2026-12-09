extends SceneTree
const S = preload("res://scripts/chess_session.gd")
const B = preload("res://scripts/chess_bot.gd")
const R = preload("res://scripts/chess_rules.gd")
var n := 0
var fail := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	n += 1
	if not ok:
		fail += 1
		push_error(why)

func wait_for(test: Callable, max_ms := 2000) -> bool:
	var until := Time.get_ticks_msec()+max_ms
	while not test.call() and Time.get_ticks_msec() < until:
		await process_frame
	return test.call()

func run() -> void:
	var r := R.new()
	check(r.play(Vector3i(52,36,0)),"e4 accepted")
	var before := r.board.duplicate()
	var depths: Array[int] = []
	for level in 3:
		var bot := B.new(r,level,42)
		var start := Time.get_ticks_msec()
		bot.run()
		var elapsed := Time.get_ticks_msec()-start
		check(bot.choice in r.legal(),"Level %d plays a legal opening reply" % level)
		check(before == r.board and r.turn == -1,"Analysis does not mutate live position")
		check(elapsed < 900,"Search stays bounded: %d ms" % elapsed)
		depths.append(bot.reached)
		print("BOT_SEARCH level=%d depth=%d nodes=%d ms=%d" % [level,bot.reached,bot.nodes,elapsed])
	check(depths[0] == 1 and depths[1] >= 2 and depths[2] >= 1 and B.DEPTHS == [1,2,4],"Difficulty levels search different depths")
	var mate := R.new()
	mate.board.fill(0)
	mate.board[63] = 6
	mate.board[53] = -6
	mate.board[46] = -5
	mate.turn = -1
	mate.castle = 0
	for i in 3:
		var b := B.new(mate,i,42)
		b.run()
		var copy := R.new()
		copy.board = mate.board.duplicate()
		copy.turn = -1
		copy.castle = 0
		check(copy.play(b.choice) and copy.result == "Şah mat" and copy.winner == -1,"All levels see a mate in one")

	var s := S.new()
	root.add_child(s)
	for level in 3:
		var minutes: int = [3,5,10][level]
		s.vs_bot(minutes,level)
		check(s.mode == "bot" and s.minutes == minutes and s.bot_level == level,"New bot setup")
		check(s.request(Vector3i(52,36,0)),"Human white can play")
		check(not s.request(Vector3i(12,28,0)),"Human cannot move bot pieces")
		check(await wait_for(func() -> bool: return s.ply == 2),"Sole worker reply")
		check(s.rules.turn == 1 and s.net == null,"Bot passes control back without network")
	s.vs_bot(3,2)
	s.request(Vector3i(52,36,0))
	check(await wait_for(func() -> bool: return s.bot_task >= 0),"Worker started")
	s.local(10)
	check(await wait_for(func() -> bool: return s.bot_task < 0),"Abandoned worker cleaned")
	check(s.mode == "local" and s.ply == 0 and s.rules.board == R.new().board,"No stale result in new local match")
	s.vs_bot(3,2)
	s.request(Vector3i(52,36,0))
	s.clock[1] = 0
	check(await wait_for(func() -> bool: return s.rules.winner == 1) and s.ply == 1,"Flag takes priority over bot move")
	s.queue_free()
	await process_frame
	print("CHESS_BOT_CHECKS %d FAILURES %d" % [n,fail])
	quit(0 if fail == 0 else 1)
