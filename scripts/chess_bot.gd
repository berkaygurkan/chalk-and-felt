extends RefCounted
## Standalone CPU opponent. Only the private board copy is touched by the worker.
const Rules = preload("res://scripts/chess_rules.gd")
const WORTH := [0,100,320,330,500,900,0]
const MATE := 100000
const INF := 110000
const NONE := Vector3i(-1,-1,-1)
const DEPTHS := [1,2,4]
const LABELS := ["Kolay","Orta","Zor"]

var position: RefCounted
var level: int
var choice := NONE
var nodes := 0
var limit := 0
var deadline := 0
var stopped := false
var reached := 0
var rng := RandomNumberGenerator.new()

func _init(r: RefCounted, difficulty: int, seed_value := -1) -> void:
	position = Rules.new()
	position.board = r.board.duplicate()
	position.turn = r.turn
	position.castle = r.castle
	position.ep = r.ep
	position.half = r.half
	level = clampi(difficulty,0,2)
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()

func run() -> void:
	var moves: Array[Vector3i] = _ordered(position.legal())
	if moves.is_empty():
		return
	choice = moves[0]
	limit = [2000,6500,19000][level]
	deadline = Time.get_ticks_msec()+[70,145,290][level]
	var prev := NONE
	for depth in range(1,DEPTHS[level]+1):
		if prev != NONE:
			moves.erase(prev)
			moves.push_front(prev)
		var best := -INF
		var iteration := choice
		var ranked: Array = []
		for m in moves:
			var old: Array = position._make(m)
			var score := -_search(depth-1,1,-INF,INF if level == 0 else -best)
			position._undo(old)
			if stopped:
				break
			if score > best:
				best = score
				iteration = m
			if level == 0:
				ranked.append([score,m])
		if stopped:
			break
		choice = iteration
		prev = iteration
		reached = depth
		if level == 0 and best < MATE-100:
			# Deliberately imperfect, but prefer moves reasonably close to its best.
			ranked.sort_custom(func(a: Array,b: Array) -> bool: return a[0] > b[0])
			var options: Array[Vector3i] = [choice,choice]
			for i in range(1,mini(6,ranked.size())):
				if int(ranked[i][0]) >= best-115:
					options.append(ranked[i][1])
			choice = options[rng.randi_range(0,options.size()-1)]
		if absi(best) > MATE-100:
			break

func _search(depth: int, distance: int, lower: int, beta: int) -> int:
	nodes += 1
	if nodes >= limit or (nodes % 16 == 0 and Time.get_ticks_msec() >= deadline):
		stopped = true
		return 0
	var moves: Array[Vector3i] = position.legal()
	if moves.is_empty():
		return -MATE+distance if position.checked(position.turn) else 0
	if position.half >= 150 or position._dead():
		return 0
	if depth <= 0:
		return _evaluate()
	var alpha := lower
	for m in _ordered(moves):
		var old: Array = position._make(m)
		var value := -_search(depth-1,distance+1,-beta,-alpha)
		position._undo(old)
		if stopped:
			return 0
		if value >= beta:
			return value
		alpha = maxi(alpha,value)
	return alpha

func _ordered(moves: Array[Vector3i]) -> Array[Vector3i]:
	moves.sort_custom(func(a: Vector3i,b: Vector3i) -> bool: return _priority(a)>_priority(b))
	return moves

func _priority(m: Vector3i) -> int:
	var mover := absi(position.board[m.x])
	var victim := absi(position.board[m.y])
	if mover == 1 and m.y == position.ep and victim == 0:
		victim = 1
	return (10*WORTH[victim]-WORTH[mover] if victim else 0) + WORTH[m.z]*8

func _evaluate() -> int:
	var value := 0
	var queen: bool = position.board.has(5) or position.board.has(-5)
	for i in 64:
		var piece: int = position.board[i]
		if piece == 0:
			continue
		var side := 1 if piece > 0 else -1
		var p := absi(piece)
		@warning_ignore("integer_division")
		var r: int = i/8
		var x := i%8
		var center := 14-absi(2*x-7)-absi(2*r-7)
		var bonus := 0
		match p:
			1: bonus = 6*(6-r if side == 1 else r-1)+center
			2: bonus = 4*center
			3: bonus = 2*center
			6: bonus = -2*center if queen else 2*center
		value += side*(WORTH[p]+bonus)
	return value*position.turn
