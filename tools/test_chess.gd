extends SceneTree
const R = preload("res://scripts/chess_rules.gd")
const S = preload("res://scripts/chess_session.gd")
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(message)

func perft(r: RefCounted, d: int) -> int:
	if d == 0: return 1
	var n := 0
	for m in r.legal():
		var old: Array = r._make(m)
		n += perft(r,d-1)
		r._undo(old)
	return n

func sq(s: String) -> int:
	return (8-int(s.substr(1,1)))*8 + s.unicode_at(0)-97

func m(from: String,to: String,p := 0) -> Vector3i:
	return Vector3i(sq(from),sq(to),p)

func position(fen: String) -> RefCounted:
	var r := R.new()
	r.board.fill(0)
	var parts := fen.split(" ")
	var i := 0
	for c in parts[0]:
		if c == "/": continue
		if c.is_valid_int(): i += int(c)
		else:
			r.board[i] = ("pnbrqk".find(c.to_lower())+1) * (1 if c == c.to_upper() else -1)
			i += 1
	r.turn = 1 if parts[1] == "w" else -1
	r.castle = 0
	for j in 4:
		if "KQkq"[j] in parts[2]: r.castle |= 1<<j
	r.ep = -1 if parts[3] == "-" else sq(parts[3])
	r.seen.clear()
	r._record()
	return r

func run() -> void:
	var r := R.new()
	for i in 3:
		var n := perft(r,i+1)
		check(n == [20,400,8902][i],"Initial perft %d got %d" % [i+1,n])
	r = position("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq -")
	for i in 2:
		var n := perft(r,i+1)
		check(n == [48,2039][i],"Kiwipete perft %d got %d" % [i+1,n])
	r = position("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - -")
	for i in 3:
		var n := perft(r,i+1)
		check(n == [14,191,2812][i],"Endgame perft %d got %d" % [i+1,n])
	r = R.new()
	for move in [m("f2","f3"),m("e7","e5"),m("g2","g4"),m("d8","h4")]:
		check(r.play(move),"Fool's mate move")
	check(r.winner == -1 and r.result == "Şah mat","Mate adjudication")
	r = position("7k/5K2/4Q3/8/8/8/8/8 w - -")
	check(r.play(m("e6","g6")) and r.result == "Pat" and r.winner == 0,"Stalemate adjudication")
	r = position("4k3/8/8/r4pPK/8/8/8/8 w - f6")
	check(not r.legal(sq("g5")).has(m("g5","f6")),"Pinned en passant rejected")
	r = position("4k3/8/8/5pPK/8/8/8/8 w - f6")
	check(r.play(m("g5","f6")) and r.board[sq("f5")] == 0,"En passant capture removes pawn")
	r = position("4k3/P7/8/8/8/8/8/4K3 w - -")
	check(r.legal(sq("a7")).size() == 4 and not r.play(m("a7","a8")),"Four explicit promotion options")
	check(r.play(m("a7","a8",2)) and r.result == "Yetersiz mat malzemesi","Underpromotion with drawn material")
	r = position("4kr2/8/8/8/8/8/8/R3K2R w KQ -")
	check(not r.legal(sq("e1")).has(m("e1","g1")) and r.play(m("e1","c1")) and r.board[sq("d1")] == 4,"Castle through check rejected, queenside works")
	r = R.new()
	for j in 4:
		for move in [m("g1","f3"),m("g8","f6"),m("f3","g1"),m("f6","g8")]:
			r.play(move)
		if j == 1:
			check(r.can_claim() and r.result == "","Third repetition claim, not auto-draw")
	check(r.result == "Beş tekrar","Fivefold automatic draw")
	var game := S.new()
	root.add_child(game)
	for n in [3,5,10]:
		game.local(n)
		check(game.time_left(1) > n*60000-100 and game.time_left(-1) == n*60000,"Clock options %d" % n)
		check(game.request(m("e2","e4")) and game.ply == 1 and game.rules.turn == -1,"Local legal move %d" % n)
	game.clock[1] = 0
	check(not game.request(m("e7","e5")) and game.rules.winner == 1 and game.ply == 1,"Expired clock rejects move")
	game.queue_free()
	if OS.get_environment("CF_RELAY") != "":
		for n in [3,5,10]:
			await online(n)
	print("CHESS_CHECKS %d FAILURES %d" % [checks,errors])
	quit(0 if errors == 0 else 1)

func until(test: Callable, ms := 4000) -> bool:
	var end := Time.get_ticks_msec()+ms
	while not test.call() and Time.get_ticks_msec() < end:
		await process_frame
	return test.call()

func online(n: int) -> void:
	var h := S.new()
	var g := S.new()
	root.add_child(h)
	root.add_child(g)
	h.connect_room(true,"",n)
	var code_ok := await until(func() -> bool: return h.last_code.begins_with("CH"))
	check(code_ok,"Hosted CH code %d" % n)
	if code_ok:
		g.connect_room(false,h.last_code,5)
		var ready := await until(func() -> bool: return h.started and g.started)
		check(ready and g.minutes == n and g.seat() == -1,"Online duration sync %d" % n)
		if ready:
			g._send({"t":"move","ply":0,"move":[48,32,0]})
			check(h.request(m("e2","e4")),"Host plays %d" % n)
			check(await until(func() -> bool: return g.ply == 1),"First move delivered %d" % n)
			g.request(m("e7","e4"))
			check(await until(func() -> bool: return not g.pending),"Illegal guest packet rejected %d" % n)
			check(h.ply == 1 and g.ply == 1,"Illegal move no board change %d" % n)
			check(g.request(m("e7","e5")),"Guest submits %d" % n)
			check(await until(func() -> bool: return h.ply == 2 and g.ply == 2),"Guest move delivered %d" % n)
			check(h.rules.board == g.rules.board and h.rules.turn == g.rules.turn,"Boards agree %d" % n)
			if n == 3:
				h.clock[0] = 0
				check(await until(func() -> bool: return g.rules.result == "Süre doldu"),"Host clock expiry received")
				check(g.rules.winner == -1,"Host time loss winner")
			elif n == 5:
				g.action("resign")
				check(await until(func() -> bool: return g.rules.result == "Terk") and h.rules.winner == 1,"Guest resign echoed")
			else:
				g.close()
				check(await until(func() -> bool: return h.rules.result == "Rakip bağlantısı kesildi."),"Disconnect ends game, not a timeout")
	h.close()
	g.close()
	h.queue_free()
	g.queue_free()
