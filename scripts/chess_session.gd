extends Node
## Host owns both clocks and validates every move; the relay only carries packets.
signal changed
const Bot = preload("res://scripts/chess_bot.gd")
const Rules = preload("res://scripts/chess_rules.gd")
const DEFAULT_RELAY := "wss://chalk-felt-relay.chalk-felt-relay.workers.dev"
const PREF := "CH"
const PROTOCOL := "chalk-chess/1"
const OPTIONS := [3, 5, 10]
var rules := Rules.new()
var net: RelayPeer
var mode := "" # "", "local", "bot", "host", "guest"
var notice := ""
var started := false
var minutes := 5
var ply := 0
var clock := [0,0]
var sampled := 0
var pulse := 0
var greeting := false
var hello_at := 0
var pending := false
var last_code := ""
var bot_level := 1
var bot_task := -1
var bot_job: RefCounted
var generation := 0
var job_generation := -1
var job_ply := -1
var bot_ready_at := 0

func now() -> int:
	return Time.get_ticks_msec()

func seat() -> int:
	return -1 if mode == "guest" else 1

func _slot(side: int) -> int:
	return 0 if side == 1 else 1

func time_left(side: int) -> int:
	var n: int = clock[_slot(side)]
	return maxi(0, n - (now()-sampled if started and rules.result == "" and rules.turn == side else 0))

func local_turn() -> bool:
	return started and not pending and rules.result == "" and (mode == "local" or seat() == rules.turn)

func _fresh(m: int) -> void:
	rules = Rules.new()
	minutes = m
	ply = 0
	clock = [m*60000,m*60000]
	sampled = now()
	started = true
	pending = false
	notice = ""
	changed.emit()

func local(m: int) -> void:
	close()
	mode = "local"
	_fresh(m if m in OPTIONS else 5)

func vs_bot(m: int, difficulty: int) -> void:
	close()
	mode = "bot"
	bot_level = clampi(difficulty,0,2)
	_fresh(m if m in OPTIONS else 5)

func _bot_turn() -> bool:
	return mode == "bot" and started and rules.result == "" and rules.turn == -1

func _poll_bot() -> void:
	if bot_task >= 0 and WorkerThreadPool.is_task_completed(bot_task):
		WorkerThreadPool.wait_for_task_completion(bot_task)
		bot_task = -1
		if _bot_turn() and job_generation == generation and job_ply == ply:
			_accept(bot_job.choice,-1)
		bot_job = null
	if bot_task < 0 and _bot_turn() and now() >= bot_ready_at:
		bot_job = Bot.new(rules,bot_level)
		job_generation = generation
		job_ply = ply
		bot_task = WorkerThreadPool.add_task(bot_job.run,false,"Chess opponent")

func _exit_tree() -> void:
	if bot_task >= 0:
		WorkerThreadPool.wait_for_task_completion(bot_task)
		bot_task = -1

func connect_room(as_host: bool, code: String, m: int) -> void:
	close()
	code = code.strip_edges().to_upper()
	if not as_host and (code.length() != 6 or not code.begins_with(PREF) or not RelayPeer.looks_like_code(code)):
		notice = "CH ile başlayan 6 karakterli kodu yaz."
		changed.emit()
		return
	mode = "host" if as_host else "guest"
	minutes = m if m in OPTIONS else 5
	net = RelayPeer.new()
	net.generated_prefix = PREF
	var url := OS.get_environment("CF_RELAY")
	if net.start(DEFAULT_RELAY if url.is_empty() else url, PREF+RelayPeer.new_code() if as_host else code, as_host) != OK:
		close()
		notice = "Masa sunucusuna bağlanılamadı."
	else:
		notice = "Masa sunucusuna bağlanılıyor…"
	changed.emit()

func close() -> void:
	generation += 1
	if net != null:
		net.close()
		net = null
	mode = ""
	started = false
	pending = false
	greeting = false
	hello_at = 0
	last_code = ""
	notice = ""
	rules = Rules.new()
	changed.emit()

func _send(d: Dictionary) -> void:
	if net != null and net.other_ok:
		d["protocol"] = PROTOCOL
		net.put_packet(JSON.stringify(d).to_utf8_buffer())

func _sync(kind: String, extra: Dictionary = {}) -> void:
	var d := {"t":kind, "ply":ply, "w":time_left(1), "b":time_left(-1),
		"result":rules.result,"winner":rules.winner}
	d.merge(extra,true)
	_send(d)

func request(m: Vector3i) -> bool:
	if not local_turn():
		return false
	if mode == "guest":
		pending = true
		_send({"t":"move","ply":ply,"move":[m.x,m.y,m.z]})
		changed.emit()
		return true
	return _accept(m,rules.turn)

func _settle() -> bool:
	if not started or rules.result != "":
		return false
	var active := rules.turn
	clock[_slot(active)] = time_left(active)
	sampled = now()
	if clock[_slot(active)] == 0:
		rules.flag(active)
		_sync("end")
		changed.emit()
		return false
	return true

func _accept(m: Vector3i, side: int) -> bool:
	if rules.turn != side or not _settle() or not rules.play(m):
		return false
	ply += 1
	sampled = now()
	if _bot_turn():
		bot_ready_at = sampled+180
	_sync("played",{"move":[m.x,m.y,m.z]})
	changed.emit()
	return true

func action(kind: String) -> void:
	if not started or rules.result != "" or pending:
		return
	if mode == "guest":
		pending = true
		_send({"t":kind,"ply":ply})
		changed.emit()
	else:
		_end_action(kind,rules.turn if mode == "local" else 1)

func _end_action(kind: String, side: int) -> bool:
	if not _settle():
		return false
	if kind == "claim" and side == rules.turn and rules.can_claim():
		rules.result = "Beraberlik talebi"
	elif kind == "resign":
		rules.result = "Terk"
		rules.winner = -side
	else:
		return false
	_sync("end")
	changed.emit()
	return true

static func _number(v: Variant, lo: int, hi: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) >= lo and float(v) <= hi and float(v) == floorf(float(v))

static func _move(v: Variant) -> Vector3i:
	if v is Array and v.size() == 3 and _number(v[0],0,63) and _number(v[1],0,63) and _number(v[2],0,5) and int(v[2]) in [0,2,3,4,5]:
		return Vector3i(int(v[0]),int(v[1]),int(v[2]))
	return Vector3i(-1,-1,-1)

func _packet(p: PackedByteArray) -> void:
	if p.is_empty() or p.size() > 1024:
		return
	var d: Variant = JSON.parse_string(p.get_string_from_utf8())
	if not d is Dictionary or d.get("protocol") != PROTOCOL:
		return
	var kind: Variant = d.get("t")
	if mode == "host":
		if kind == "hello" and not started:
			_fresh(minutes)
			_sync("start",{"minutes":minutes})
			pulse = now()
		elif started and kind in ["move","claim","resign"]:
			if not _number(d.get("ply"),ply,ply):
				_sync("rejected")
			elif kind == "move":
				if not _accept(_move(d.get("move")),-1):
					_sync("rejected")
			elif not _end_action(kind,-1):
				_sync("rejected")
		return
	if mode != "guest":
		return
	if kind == "start":
		if started or not _number(d.get("minutes"),3,10) or int(d["minutes"]) not in OPTIONS or not _number(d.get("ply"),0,0):
			return
		_fresh(int(d["minutes"]))
	if not started or kind not in ["start","played","tick","end","rejected"]:
		return
	var expected := ply+1 if kind == "played" else ply
	if not _number(d.get("ply"),expected,expected) or not _number(d.get("w"),0,minutes*60000) or not _number(d.get("b"),0,minutes*60000):
		return
	if not d.get("result") is String or str(d["result"]).length() > 60 or not _number(d.get("winner"),-1,1):
		return
	if kind == "played":
		if not rules.play(_move(d.get("move"))):
			_disconnect("Hamle eşitlemesi koptu.")
			return
		ply = expected
	if kind in ["played","end","rejected"]:
		pending = false
	clock = [int(d["w"]),int(d["b"])]
	sampled = now()
	rules.result = d["result"]
	rules.winner = int(d["winner"])
	changed.emit()

func _disconnect(why: String) -> void:
	if started:
		if rules.result == "":
			clock = [time_left(1),time_left(-1)]
			rules.result = why
			rules.winner = 0
		pending = false
		if net != null:
			net.close()
			net = null
	else:
		close()
		notice = why
	changed.emit()

func _process(_dt: float) -> void:
	if net != null:
		net.poll()
		if not net.fail.is_empty():
			_disconnect(net.fail)
			return
		if mode == "host" and net.hosted and last_code != net.code:
			last_code = net.code
			notice = "Arkadaşını bekliyorsun."
			changed.emit()
		if net.other_ok and not greeting:
			greeting = true
			hello_at = now()
			if mode == "guest":
				_send({"t":"hello"})
			notice = "Satranç bağlantısı kuruluyor…"
			changed.emit()
		if greeting and not net.other_ok:
			_disconnect("Rakip bağlantısı kesildi.")
			return
		if greeting and not started and now()-hello_at > 10000:
			_disconnect("Rakibinde satranç destekleyen sürüm açık olmalı.")
			return
		var budget := 64
		while net != null and net.get_available_packet_count() > 0 and budget > 0:
			_packet(net.get_packet())
			budget -= 1
	if started and rules.result == "" and mode != "guest":
		if time_left(rules.turn) == 0:
			_settle()
		elif mode == "host" and now()-pulse >= 1000:
			pulse = now()
			_sync("tick")
	_poll_bot()
