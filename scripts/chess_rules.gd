extends RefCounted
## Board indices a8=0 … h1=63. Positive pieces are White.
const PAWN := 1
const KNIGHT := 2
const BISHOP := 3
const ROOK := 4
const QUEEN := 5
const KING := 6
const ORTH := [Vector2i(0,1), Vector2i(0,-1), Vector2i(1,0), Vector2i(-1,0)]
const DIAG := [Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]
const JUMPS := [Vector2i(1,2), Vector2i(2,1), Vector2i(-1,2), Vector2i(-2,1),
	Vector2i(1,-2), Vector2i(2,-1), Vector2i(-1,-2), Vector2i(-2,-1)]

var board := PackedInt32Array()
var turn := 1
var castle := 15
var ep := -1
var half := 0
var seen := {}
var last := Vector2i(-1,-1)
var result := ""
var winner := 0

func _init() -> void:
	board.resize(64)
	var back := [ROOK, KNIGHT, BISHOP, QUEEN, KING, BISHOP, KNIGHT, ROOK]
	for x in 8:
		board[x] = -back[x]
		board[x+8] = -PAWN
		board[x+48] = PAWN
		board[x+56] = back[x]
	_record()

static func _xy(i: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i(i % 8, i / 8)

static func _index(p: Vector2i) -> int:
	return p.y * 8 + p.x if p.x >= 0 and p.x < 8 and p.y >= 0 and p.y < 8 else -1

func attacked(square: int, side: int) -> bool:
	var p := _xy(square)
	for x in [-1,1]:
		var a := _index(p + Vector2i(x,side))
		if a >= 0 and board[a] == side * PAWN:
			return true
	for d in JUMPS:
		var a := _index(p+d)
		if a >= 0 and board[a] == side * KNIGHT:
			return true
	for d in ORTH + DIAG:
		for n in range(1,8):
			var a := _index(p+d*n)
			if a < 0:
				break
			var t := board[a] * side
			if t == 0:
				continue
			if t == QUEEN or (n == 1 and t == KING) or (t == ROOK and d in ORTH) or (t == BISHOP and d in DIAG):
				return true
			break
	return false

func checked(side: int) -> bool:
	var k := board.find(side*KING)
	return k < 0 or attacked(k,-side)

func _add(out: Array[Vector3i], from: int, to: int) -> void:
	if to < 0 or board[to]*turn > 0 or abs(board[to]) == KING:
		return
	if abs(board[from]) == PAWN and _xy(to).y in [0,7]:
		for p in [QUEEN, ROOK, BISHOP, KNIGHT]:
			out.append(Vector3i(from,to,p))
	else:
		out.append(Vector3i(from,to,0))

func _pseudo(from: int) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	if from < 0 or from >= 64 or board[from]*turn <= 0:
		return out
	var p := _xy(from)
	var t := absi(board[from])
	if t == PAWN:
		var a := _index(p+Vector2i(0,-turn))
		if a >= 0 and board[a] == 0:
			_add(out,from,a)
			if p.y == (6 if turn == 1 else 1) and board[a-8*turn] == 0:
				_add(out,from,a-8*turn)
		for dx in [-1,1]:
			var b := _index(p+Vector2i(dx,-turn))
			if b >= 0 and (board[b]*turn < 0 or (b == ep and board[b+8*turn] == -turn*PAWN)):
				_add(out,from,b)
	elif t == KNIGHT:
		for d in JUMPS:
			_add(out,from,_index(p+d))
	elif t == KING:
		for d in ORTH+DIAG:
			_add(out,from,_index(p+d))
		if from == (60 if turn == 1 else 4) and not checked(turn):
			var mask := 1 if turn == 1 else 4
			if castle & mask and board[from+3] == turn*ROOK and board[from+1] == 0 and board[from+2] == 0 and not attacked(from+1,-turn):
				_add(out,from,from+2)
			if castle & (mask*2) and board[from-4] == turn*ROOK and board[from-1] == 0 and board[from-2] == 0 and board[from-3] == 0 and not attacked(from-1,-turn):
				_add(out,from,from-2)
	else:
		var dirs: Array = ORTH if t == ROOK else (DIAG if t == BISHOP else ORTH+DIAG)
		for d in dirs:
			for n in range(1,8):
				var a := _index(p+d*n)
				if a < 0:
					break
				_add(out,from,a)
				if board[a] != 0:
					break
	return out

func legal(from := -1) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var indices := range(64) if from == -1 else [from]
	for a: int in indices:
		for m in _pseudo(a):
			var snapshot := _make(m)
			if not checked(-turn):
				out.append(m)
			_undo(snapshot)
	return out

func _make(m: Vector3i) -> Array:
	var old := [board.duplicate(), turn, castle, ep, half]
	var piece := absi(board[m.x])
	var capture := board[m.y] != 0
	if piece == PAWN and m.y == ep and not capture:
		board[m.y+8*turn] = 0
		capture = true
	board[m.y] = turn*m.z if m.z else board[m.x]
	board[m.x] = 0
	if piece == KING:
		castle &= 12 if turn == 1 else 3
		if m.y == m.x+2:
			board[m.x+1] = board[m.x+3]
			board[m.x+3] = 0
		elif m.y == m.x-2:
			board[m.x-1] = board[m.x-4]
			board[m.x-4] = 0
	for i in [m.x,m.y]:
		match i:
			63: castle &= 14
			56: castle &= 13
			7: castle &= 11
			0: castle &= 7
	ep = (m.x + m.y) >> 1 if piece == PAWN and absi(m.x-m.y) == 16 else -1
	half = 0 if piece == PAWN or capture else half+1
	turn = -turn
	return old

func _undo(old: Array) -> void:
	board = old[0]
	turn = old[1]
	castle = old[2]
	ep = old[3]
	half = old[4]

func _key() -> String:
	var effective := -1
	if ep >= 0:
		var p := _xy(ep)
		for dx in [-1,1]:
			var i := _index(p+Vector2i(dx,turn))
			if i >= 0 and board[i] == turn*PAWN:
				for m in legal(i):
					if m.y == ep:
						effective = ep
	return "%s/%d/%d/%d" % [str(board),turn,castle,effective]

func _record() -> int:
	var k := _key()
	seen[k] = int(seen.get(k,0))+1
	return seen[k]

func _dead() -> bool:
	var n := 0
	var bishop_square := -1
	var knight := false
	for i in 64:
		match absi(board[i]):
			0, KING: pass
			KNIGHT:
				knight = true
				n += 1
			BISHOP:
				var sq := (_xy(i).x+_xy(i).y)%2
				if bishop_square >= 0 and sq != bishop_square:
					return false
				bishop_square = sq
				n += 1
			_: return false
	return n <= 1 or not knight

func can_claim() -> bool:
	return result == "" and (half >= 100 or int(seen.get(_key(),0)) >= 3)

func play(m: Vector3i) -> bool:
	if result != "" or m.x < 0 or m.y < 0 or m.x >= 64 or m.y >= 64 or not legal(m.x).has(m):
		return false
	_make(m)
	last = Vector2i(m.x,m.y)
	var count := _record()
	if legal().is_empty():
		result = "Şah mat" if checked(turn) else "Pat"
		winner = -turn if result == "Şah mat" else 0
	elif _dead():
		result = "Yetersiz mat malzemesi"
	elif count >= 5:
		result = "Beş tekrar"
	elif half >= 150:
		result = "75 hamle"
	return true

func flag(side: int) -> void:
	if result != "":
		return
	var other := 0
	var total := 0
	var other_piece := 0
	for p in board:
		if p == 0 or absi(p) == KING:
			continue
		total += 1
		if p*side < 0:
			other += 1
			other_piece = absi(p)
	var cannot_mate := other == 0 or _dead() or (total == 1 and other_piece in [BISHOP,KNIGHT])
	winner = 0 if cannot_mate else -side
	result = "Süre doldu" if winner else "Süre doldu · mat mümkün değil"
