## Tavla sahnesi: 2B `_draw` ile tahta, pullar, zarlar, menü; kural motoru TavlaRules, bot TavlaBot.
## Test kancaları (kullanıcı argümanları): --shot=<png> --scene=<ad>, --selfplay
extends Node2D

const VIEW := Vector2(960, 540)
const STRIP := 44.0
const GOLD := Color("f2c94c")
const CREAM := Color(1, 0.95, 0.86)
const INK := Color("1a120b")
const BG := Color("120e0b")
const R := 17.0
const PX0 := 36.0
const PW := 66.0
const BARW := 40.0
const TOPY := 70.0
const BOTY := 514.0
const MIDY := 292.0
const TRI_H := 190.0
const FR := Rect2(14, 50, 932, 484)
const FELT := Rect2(28, 66, 904, 452)
const BOX := Rect2(876, 70, 52, 444)
const BARX := 452.0
const DICE_C := Vector2(670, 292)
const WIN_MIN := Vector2i(640, 360)
const LEVELS := ["Kolay", "Orta", "Zor"]
const COMBO_COL := Color(0.3, 0.65, 1.0, 0.45)   # birleşik (iki+ zarlı) hedef

enum { P_NONE, P_OPEN, P_ROLL, P_ROLLING, P_MOVE, P_AUTO, P_NOMOVE, P_BOT, P_OVER, P_MATCH }

var font: Font
var font_b: Font
var glow_tex: GradientTexture2D

var rules: TavlaRules
var view: TavlaRules            # rules kopyası + sıra içi adımlar uygulanmış hal
var bots: Array = [null, null]
var seat_bot := [false, true]
var vs_bot := true
var level := 1                  # menüde seçili
var game_level := 1             # oyun başladığındaki
var target := 5
var game_active := false
var menu_open := true
var phase := P_NONE
var status := ""
var gen := 0                    # eski eşyordamları iptal eder

var partial: Array = []
var opts: Array = []
var chain_cache := {}           # kaynak → {hedef → adım zinciri} (birleşik hamle)
var sel := -1                   # seçili kaynak (göreli); -1 yok
var pressed := false
var press_pos := Vector2.ZERO
var dragging := false
var drag_pos := Vector2.ZERO
var ghost := {}                 # "p12" / "b0" / "o1" → gizlenecek pul sayısı
var anim := {}                  # {seat, p0, p1, t0, dur}

var dvals: Array = []           # gösterilen iki zar
var open_dice: Array = []
var rolling := false
var roll_faces := [1, 1]
var roll_tick := 0.0

var mouse := Vector2(-100, -100)
var buttons: Array = []         # [Rect2, id]

var selfplay := false
var shot_path := ""
var shot_scene := ""
var headless := false
var turn_count := 0

var win_drag := 0               # 1 taşı, 2 boyutlandır
var win_drag_m := Vector2i.ZERO
var win_drag_o := Vector2i.ZERO
var win_drag_w := 960

var snd_tik: AudioStreamPlayer
var snd_roll: AudioStreamPlayer


func _ready() -> void:
	headless = DisplayServer.get_name() == "headless"
	for a in OS.get_cmdline_user_args():
		if a == "--selfplay":
			selfplay = true
		elif a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--scene="):
			shot_scene = a.substr(8)
	font = _sys_font(400)
	font_b = _sys_font(600)
	glow_tex = GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color(1, 1, 0.9, 0.11), Color(0, 0, 0, 0.30)])
	gr.offsets = PackedFloat32Array([0.0, 1.0])
	glow_tex.gradient = gr
	glow_tex.fill = GradientTexture2D.FILL_RADIAL
	glow_tex.fill_from = Vector2(0.5, 0.5)
	glow_tex.fill_to = Vector2(1.0, 0.5)
	glow_tex.width = 256
	glow_tex.height = 128
	snd_tik = AudioStreamPlayer.new()
	snd_tik.stream = _rand_stream("res://sfx/kenney_chip-lay-%d.ogg", "res://sfx/tavla_pul_%d.wav", 1.06)
	snd_tik.volume_db = -6.0
	snd_tik.max_polyphony = 3
	add_child(snd_tik)
	snd_roll = AudioStreamPlayer.new()
	snd_roll.stream = _rand_stream("res://sfx/kenney_dice-throw-%d.ogg", "res://sfx/tavla_zar_%d.wav", 1.04)
	snd_roll.volume_db = -6.0
	add_child(snd_roll)
	rules = TavlaRules.new(1)
	_rebuild_view()
	if selfplay:
		_start_selfplay()
	elif shot_path != "":
		_setup_shot(shot_scene)
		_take_shot()
	_dirty()


func _sys_font(weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Arial"])
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	return f


func _dirty() -> void:
	queue_redraw()


# ------------------------------------------------------------------ sesler

## Sesler: önce gerçek kayıt (Kenney "Casino Audio", CC0: sfx/kenney_dice-throw-N.ogg, sfx/kenney_chip-lay-N.ogg),
## yoksa `tools/tavla_sesler.py` sentezi (sfx/tavla_zar_N.wav, sfx/tavla_pul_N.wav). Varyantlar rastgele (tekrarsız), perde hafif oynar.
func _rand_stream(rec: String, synth: String, pitch: float) -> AudioStreamRandomizer:
	var r := AudioStreamRandomizer.new()
	r.random_pitch = pitch
	r.random_volume_offset_db = 1.5
	r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for pat in [rec, synth]:
		for i in 6:
			var p: String = pat % i
			if ResourceLoader.exists(p):
				r.add_stream(-1, load(p))
		if r.streams_count > 0:
			break
	return r


func _play(p: AudioStreamPlayer) -> void:
	if selfplay or headless:
		return
	p.play()


# ------------------------------------------------------------------ yerleşim

func _col_of(a: int) -> int:
	return (12 - a) if a <= 12 else (a - 13)


func _pt_x(a: int) -> float:
	var c := _col_of(a)
	return PX0 + c * PW + (BARW if c >= 6 else 0.0) + PW * 0.5


func _pos_point(a: int, i: int, n: int) -> Vector2:
	var step := 2.0 * R if n <= 5 else 4.0 * 2.0 * R / float(n - 1)
	var x := _pt_x(a)
	if a <= 12:
		return Vector2(x, BOTY - 2.0 - R - i * step)
	return Vector2(x, TOPY + 2.0 + R + i * step)


func _pos_bar(seat: int, i: int, n: int) -> Vector2:
	var step := minf(2.0 * R, 150.0 / maxf(1.0, float(n - 1)))
	if seat == 0:
		return Vector2(BARX, MIDY + 24.0 + R * 0.5 + i * step)
	return Vector2(BARX, MIDY - 24.0 - R * 0.5 - i * step)


func _pos_off(seat: int, i: int) -> Vector2:
	if seat == 0:
		return Vector2(BOX.get_center().x, BOX.end.y - 14.0 - i * 11.0)
	return Vector2(BOX.get_center().x, BOX.position.y + 14.0 + i * 11.0)


func _rel_to_abs(rel: int) -> int:
	return TavlaRules.abs_pt(rules.turn, rel)


func _abs_to_rel(a: int) -> int:
	return a if rules.turn == 0 else 25 - a


func _hit(p: Vector2) -> Dictionary:
	if BOX.grow(4).has_point(p):
		return {"k": "o"}
	var rx := p.x - PX0
	if rx < 0.0 or rx > 12.0 * PW + BARW or p.y < FELT.position.y or p.y > FELT.end.y:
		return {"k": ""}
	if rx >= 6.0 * PW and rx <= 6.0 * PW + BARW:
		return {"k": "b"}
	var c := int(rx / PW) if rx < 6.0 * PW else int((rx - BARW) / PW)
	c = clampi(c, 0, 11)
	var a := (c + 13) if p.y < MIDY else (12 - c)
	return {"k": "p", "a": a}


# ------------------------------------------------------------------ oyun akışı

func _name(s: int) -> String:
	if selfplay:
		return "Bot %s" % ["A", "B"][s]
	if vs_bot:
		return "Sen" if s == 0 else "Bot (%s)" % LEVELS[game_level]
	return "Oyuncu %d" % (s + 1)


func _rebuild_view() -> void:
	view = rules.copy()
	for m in partial:
		view.do_step(rules.turn, int(m[0]), int(m[1]))


func _refresh_opts() -> void:
	if phase == P_MOVE and rules.dice.size() > 0:
		opts = rules.step_options(partial)
	else:
		opts = []
	chain_cache = {}


func _chains(from: int) -> Dictionary:
	if not chain_cache.has(from):
		chain_cache[from] = rules.chains_from(partial, from) if _from_set().has(from) else {}
	return chain_cache[from]


func _w(t: float) -> void:
	if selfplay:
		await get_tree().process_frame
		return
	await get_tree().create_timer(t).timeout
	while menu_open:
		await get_tree().create_timer(0.1).timeout


func _new_match_state(bot_mode: bool) -> void:
	vs_bot = bot_mode
	game_level = level
	rules = TavlaRules.new(randi())
	rules.target = target
	seat_bot = [false, bot_mode]
	bots = [null, TavlaBot.new(game_level, randi())]
	game_active = true
	menu_open = false
	partial = []
	dvals = []
	open_dice = []
	sel = -1
	ghost.clear()
	anim = {}
	turn_count = 0
	_rebuild_view()


func _start_match(bot_mode: bool) -> void:
	gen += 1
	var g := gen
	_new_match_state(bot_mode)
	_opening(g)


func _start_selfplay() -> void:
	gen += 1
	var g := gen
	vs_bot = true
	game_level = 2
	rules = TavlaRules.new(4242)
	rules.target = 5
	seat_bot = [true, true]
	bots = [TavlaBot.new(2, 11), TavlaBot.new(2, 22)]
	game_active = true
	menu_open = false
	partial = []
	_rebuild_view()
	_opening(g)


func _opening(g: int) -> void:
	phase = P_OPEN
	status = "İlk zarlar…"
	_dirty()
	var throws := rules.opening()
	for i in throws.size():
		var t: Array = throws[i]
		rolling = true
		open_dice = [t[0], t[1]]
		_play(snd_roll)
		await _w(0.35)
		if g != gen:
			return
		rolling = false
		if t[0] == t[1]:
			status = "Berabere (%d – %d), tekrar atılıyor" % [t[0], t[1]]
		elif selfplay:
			status = "%d – %d" % [t[0], t[1]]
		elif vs_bot:
			status = "Sen %d — Bot %d, %s" % [t[0], t[1], "sen başlıyorsun" if rules.turn == 0 else "bot başlıyor"]
		else:
			status = "Oyuncu 1: %d — Oyuncu 2: %d, Oyuncu %d başlıyor" % [t[0], t[1], rules.turn + 1]
		_dirty()
		await _w(1.0)
		if g != gen:
			return
	open_dice = []
	_next()


func _next() -> void:
	gen += 1
	var g := gen
	partial = []
	sel = -1
	pressed = false
	dragging = false
	ghost.clear()
	anim = {}
	dvals = []
	open_dice = []
	opts = []
	_rebuild_view()
	turn_count += 1
	if selfplay and turn_count > 1500:
		print("TAVLA_ERR oyun bitmiyor")
		get_tree().quit()
		return
	if rules.winner() >= 0:
		return
	if seat_bot[rules.turn]:
		_bot_turn(g)
	else:
		phase = P_ROLL
		status = "Zar at" if vs_bot else "%s: zar at" % _name(rules.turn)
		_dirty()


func _roll_anim(g: int) -> void:
	rules.roll()
	rolling = true
	_play(snd_roll)
	_dirty()
	await _w(0.35)
	if g != gen:
		return
	rolling = false
	dvals = [rules.dice[0], rules.dice[1]]
	_dirty()


func _move_status() -> String:
	var left: Array = rules._dice_left(partial)
	if left.is_empty():
		return ""
	var pre := "" if vs_bot else "%s · " % _name(rules.turn)
	if rules.dice.size() == 4:
		return "%sOyna: %d ×%d" % [pre, left[0], left.size()]
	var sl := []
	for d in left:
		sl.append(str(d))
	return pre + "Oyna: " + " ve ".join(sl)


func _human_roll() -> void:
	if phase != P_ROLL or menu_open:
		return
	gen += 1
	var g := gen
	phase = P_ROLLING
	await _roll_anim(g)
	if g != gen:
		return
	if rules.max_moves == 0:
		_no_move(g)
		return
	phase = P_MOVE
	sel = -1
	_refresh_opts()
	status = _move_status()
	_dirty()


func _no_move(g: int) -> void:
	phase = P_NOMOVE
	status = "Oynanacak hamle yok"
	_dirty()
	await _w(1.2)
	if g != gen:
		return
	partial = []
	_commit(g)


func _bot_turn(g: int) -> void:
	phase = P_BOT
	status = "Bot düşünüyor…"
	_dirty()
	await _w(0.5)
	if g != gen:
		return
	await _roll_anim(g)
	if g != gen:
		return
	if rules.max_moves == 0:
		_no_move(g)
		return
	var mv: Array = bots[rules.turn].choose(rules)
	status = "%s oynuyor" % _name(rules.turn)
	if not selfplay:
		status = "Bot oynuyor: %s" % _dice_text()
	_dirty()
	for m in mv:
		await _w(0.35)
		if g != gen:
			return
		await _animate_step(m)
		if g != gen:
			return
		partial.append(m)
		_dirty()
	await _w(0.3)
	if g != gen:
		return
	_commit(g)


func _dice_text() -> String:
	if rules.dice.size() == 4:
		return "%d ×4" % rules.dice[0]
	return "%d ve %d" % [rules.dice[0], rules.dice[1]]


## Bot adımı: pul kayarak gider. view'a adımı uygular.
func _animate_step(m: Array) -> void:
	var seat := rules.turn
	var from := int(m[0])
	var to := int(m[1])
	if selfplay:
		view.do_step(seat, from, to)
		return
	var p0: Vector2
	if from == 25:
		var nb: int = view.bar[seat]
		p0 = _pos_bar(seat, nb - 1, nb)
	else:
		var a0 := TavlaRules.abs_pt(seat, from)
		var n0: int = absi(view.pts[a0])
		p0 = _pos_point(a0, n0 - 1, n0)
	view.do_step(seat, from, to)
	var p1: Vector2
	var loc: String
	if to == 0:
		var no: int = view.off[seat]
		p1 = _pos_off(seat, no - 1)
		loc = "o%d" % seat
	else:
		var a1 := TavlaRules.abs_pt(seat, to)
		var n1: int = absi(view.pts[a1])
		p1 = _pos_point(a1, n1 - 1, n1)
		loc = "p%d" % a1
	ghost[loc] = 1
	anim = {"seat": seat, "p0": p0, "p1": p1, "t0": Time.get_ticks_msec(), "dur": 0.3}
	_dirty()
	await _w(0.3)
	ghost.erase(loc)
	anim = {}
	_play(snd_tik)
	_dirty()


func _commit(g: int) -> void:
	var ok := rules.apply_turn(partial)
	if not ok:
		print("TAVLA_ERR gecersiz hamle ", partial)
		if selfplay:
			get_tree().quit()
			return
		status = "Hata: geçersiz hamle"
		partial = []
		_rebuild_view()
		if seat_bot[rules.turn]:
			_next()
		else:
			phase = P_MOVE
			_refresh_opts()
		_dirty()
		return
	partial = []
	sel = -1
	_rebuild_view()
	if rules.winner() >= 0:
		_game_over(g)
	else:
		_next()


func _game_over(g: int) -> void:
	var w := rules.winner()
	var pts := rules.finish_game()
	var marsl := "" if pts == 1 else (" Mars!" if pts == 2 else " Çifte mars!")
	if selfplay:
		print("TAVLA_GAME %d %d" % [w, pts])
	if vs_bot:
		if w == 0:
			status = "Kazandın! +1" if pts == 1 else ("Mars! +2" if pts == 2 else "Çifte mars! +3")
		else:
			status = "Bot kazandı +1" if pts == 1 else ("Bot mars attı! +2" if pts == 2 else "Bot çifte mars attı! +3")
	else:
		status = "%s kazandı +%d%s" % [_name(w), pts, marsl]
	phase = P_OVER
	_dirty()
	await _w(2.0)
	if g != gen:
		return
	_after_score()


func _after_score() -> void:
	if rules.match_winner() >= 0:
		phase = P_MATCH
		if selfplay:
			print("TAVLA_MATCH %d-%d" % [rules.score[0], rules.score[1]])
			get_tree().quit()
			return
		status = ""
		_dirty()
		return
	rules.new_game()
	_next()


func _resign() -> void:
	if not game_active or phase == P_MATCH or phase == P_OVER or phase == P_OPEN:
		return
	gen += 1
	var g := gen
	var seat := rules.turn if not vs_bot else 0
	rules.resign(seat)
	menu_open = false
	phase = P_OVER
	status = "%s pes etti, +1 %s" % [_name(seat), _name(1 - seat)]
	partial = []
	opts = []
	sel = -1
	_rebuild_view()
	_dirty()
	await _w(1.6)
	if g != gen:
		return
	_after_score()


# ------------------------------------------------------------------ insan hamlesi

func _from_set() -> Dictionary:
	var d := {}
	for o in opts:
		d[int(o[0])] = true
	return d


## Tek adımla ve birleşik (aynı pul, ardışık zarlar) gidilebilen hedefler
func _targets_of(from: int) -> Array:
	var out := []
	for o in opts:
		if int(o[0]) == from and not out.has(int(o[1])):
			out.append(int(o[1]))
	for to in _chains(from):
		if not out.has(int(to)):
			out.append(int(to))
	return out


## Hedefe yalnız birleşik hamleyle (2+ zar) gidilebiliyor mu
func _is_combo(from: int, to: int) -> bool:
	return _step_for(from, to).is_empty()


## from → to için adım zinciri: tek adım varsa o, yoksa birleşik zincir
func _chain_for(from: int, to: int) -> Array:
	var st := _step_for(from, to)
	if not st.is_empty():
		return [st]
	var ch: Dictionary = _chains(from)
	return ch.get(to, [])


func _step_for(from: int, to: int) -> Array:
	var best: Array = []
	for o in opts:
		if int(o[0]) == from and int(o[1]) == to:
			if best.is_empty():
				best = o
			else:
				var exact_new: bool = int(o[2]) == from - to
				var exact_old: bool = int(best[2]) == from - to
				if (exact_new and not exact_old) or (exact_new == exact_old and int(o[2]) < int(best[2])):
					best = o
	return best


func _do_chain(ch: Array) -> void:
	if ch.is_empty():
		return
	for i in ch.size() - 1:
		partial.append(ch[i])
	_do_step(ch[ch.size() - 1])


func _do_step(st: Array) -> void:
	partial.append(st)
	sel = -1
	pressed = false
	dragging = false
	ghost.clear()
	_play(snd_tik)
	_rebuild_view()
	if partial.size() >= rules.max_moves:
		phase = P_AUTO
		opts = []
		status = ""
		_dirty()
		_auto_commit()
		return
	_refresh_opts()
	status = _move_status()
	_dirty()


func _auto_commit() -> void:
	var g := gen
	await _w(0.5)
	if g != gen:
		return
	_commit(g)


func _undo() -> void:
	if phase != P_MOVE or partial.is_empty():
		return
	partial.pop_back()
	sel = -1
	_rebuild_view()
	_refresh_opts()
	status = _move_status()
	_dirty()


func _drop_target(p: Vector2) -> int:
	var tg := _targets_of(sel)
	var h := _hit(p)
	if h["k"] == "p" and tg.has(_abs_to_rel(h["a"])):
		return _abs_to_rel(h["a"])
	if h["k"] == "o" and tg.has(0):
		return 0
	var best := -1
	var bd := 70.0
	for to in tg:
		var c: Vector2
		if to == 0:
			c = BOX.get_center()
		else:
			var a := _rel_to_abs(to)
			c = Vector2(_pt_x(a), 160.0 if a >= 13 else 448.0)
		var d := c.distance_to(p)
		if d < bd:
			bd = d
			best = to
	return best


func _src_loc(from: int) -> String:
	if from == 25:
		return "b%d" % rules.turn
	return "p%d" % _rel_to_abs(from)


func _press_at(p: Vector2, dbl: bool) -> void:
	mouse = p
	for b in buttons:
		if (b[0] as Rect2).has_point(p):
			_on_button(b[1])
			_dirty()
			return
	if menu_open or headless_block():
		return
	if p.y < STRIP:
		_begin_win_drag(1)
		return
	if phase == P_ROLL and not seat_bot[rules.turn]:
		if FELT.has_point(p):
			_human_roll()
		return
	if phase != P_MOVE:
		return
	var h := _hit(p)
	var froms := _from_set()
	if sel >= 0 and not dbl:
		var to := -1
		if h["k"] == "p" and _targets_of(sel).has(_abs_to_rel(h["a"])):
			to = _abs_to_rel(h["a"])
		elif h["k"] == "o" and _targets_of(sel).has(0):
			to = 0
		if to >= 0:
			_do_chain(_chain_for(sel, to))
			return
	if h["k"] == "p" or h["k"] == "b":
		var rel := 25 if h["k"] == "b" else _abs_to_rel(h["a"])
		if froms.has(rel):
			if dbl:
				var best: Array = []
				for o in opts:
					if int(o[0]) == rel and (best.is_empty() or int(o[2]) > int(best[2])):
						best = o
				if not best.is_empty():
					_do_step(best)
					return
			if sel >= 0 and sel != rel:
				pass
			sel = rel
			pressed = true
			press_pos = p
			dragging = false
			_dirty()
			return
	sel = -1
	_dirty()


## Sağ tık = otomatik hamle.
## 1) Sıranın kalanı tek biçimde bitebiliyorsa (zorunlu hamle) nereye tıklanırsa tıklansın hepsi oynanır.
## 2) Değilse tıklanan pulun (ya da barın) TEK ADIMLIK yasal hedefi bir taneyse oraya gider
##    (ör. kırıldın, 5-4 attın, yalnız 5 açık → bara sağ tık pulu 5'e sokar).
## 3) O pulun birden çok hedefi varsa hiçbir şey oynanmaz; pul seçilir, hedefler yanar.
func _right_click(p: Vector2) -> void:
	mouse = p
	if menu_open or phase != P_MOVE or seat_bot[rules.turn] or dragging:
		return
	var comps := rules.completions(partial, 2)
	if comps.size() == 1:
		var rest: Array = comps.values()[0]
		if not rest.is_empty():
			_do_chain(rest)
			return
	var h := _hit(p)
	if h["k"] != "p" and h["k"] != "b":
		status = "Birden çok seçenek var: pulu kendin oyna"
		_dirty()
		return
	var rel := 25 if h["k"] == "b" else _abs_to_rel(h["a"])
	if not _from_set().has(rel):
		return
	var singles := []
	for o in opts:
		if int(o[0]) == rel and not singles.has(int(o[1])):
			singles.append(int(o[1]))
	if singles.size() == 1:
		_do_step(_step_for(rel, singles[0]))
		return
	sel = rel
	pressed = false
	status = "Bu pulun birden çok hedefi var: tıkla ya da sürükle"
	_dirty()


func headless_block() -> bool:
	return phase == P_MATCH


func _release_at(p: Vector2) -> void:
	mouse = p
	if win_drag != 0:
		win_drag = 0
		return
	if dragging:
		var to := _drop_target(p)
		var f := sel
		dragging = false
		pressed = false
		ghost.clear()
		if to >= 0:
			_do_chain(_chain_for(f, to))
		else:
			sel = -1
			_dirty()
		return
	pressed = false


func _motion_to(p: Vector2) -> void:
	mouse = p
	if win_drag != 0 and not headless:
		var dm := DisplayServer.mouse_get_position() - win_drag_m
		if win_drag == 1:
			DisplayServer.window_set_position(win_drag_o + dm)
		else:
			var w := float(win_drag_w)
			if absf(dm.x) >= absf(dm.y * 16.0 / 9.0):
				w += dm.x
			else:
				w += dm.y * 16.0 / 9.0
			var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			w = clampf(w, float(WIN_MIN.x), float(scr.size.x))
			DisplayServer.window_set_size(Vector2i(int(round(w)), int(round(w * 9.0 / 16.0))))
		return
	if pressed and sel >= 0 and not dragging and p.distance_to(press_pos) > 6.0:
		dragging = true
		ghost[_src_loc(sel)] = 1
	if dragging:
		drag_pos = p
	_dirty()


func _begin_win_drag(kind: int) -> void:
	if headless:
		return
	win_drag = kind
	win_drag_m = DisplayServer.mouse_get_position()
	win_drag_o = DisplayServer.window_get_position()
	win_drag_w = DisplayServer.window_get_size().x


func _in_grip(p: Vector2) -> bool:
	return p.x >= VIEW.x - 18.0 and p.y >= VIEW.y - 18.0


func _input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ESCAPE:
			if phase == P_MATCH:
				return
			if game_active or menu_open:
				menu_open = not menu_open or not game_active
				_dirty()
		elif ev.keycode == KEY_SPACE and phase == P_ROLL and not menu_open:
			_human_roll()
	elif ev is InputEventMouseMotion:
		_motion_to(ev.position)
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
		_right_click(ev.position)
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			if _in_grip(ev.position):
				_begin_win_drag(2)
				return
			_press_at(ev.position, ev.double_click)
		else:
			_release_at(ev.position)


func _on_button(id: String) -> void:
	match id:
		"menu":
			if phase != P_MATCH:
				menu_open = not menu_open or not game_active
		"min":
			if not headless:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		"close":
			get_tree().quit()
		"undo":
			_undo()
		"roll":
			_human_roll()
		"vsbot":
			_start_match(true)
		"hot":
			_start_match(false)
		"lv0":
			level = 0
		"lv1":
			level = 1
		"lv2":
			level = 2
		"t5":
			target = 5
		"t7":
			target = 7
		"resume":
			menu_open = false
		"resign":
			_resign()
		"back":
			get_tree().change_scene_to_file("res://main.tscn")
		"again":
			_start_match(vs_bot)
		"mainmenu":
			gen += 1
			game_active = false
			phase = P_NONE
			menu_open = true
			status = ""
	_dirty()


func _process(delta: float) -> void:
	var need := false
	if rolling:
		roll_tick -= delta
		if roll_tick <= 0.0:
			roll_tick = 0.06
			roll_faces = [randi_range(1, 6), randi_range(1, 6)]
		need = true
	if not anim.is_empty() or dragging or win_drag != 0:
		need = true
	if need:
		queue_redraw()


# ------------------------------------------------------------------ çizim yardımcıları

func _s(txt: String, x: float, base: float, size: int, col: Color, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(font_b if bold else font, Vector2(x, base), txt, align, w, size, col)


func _btn(r: Rect2, text: String, id: String, lit := false, size := 16, primary := false) -> void:
	var hover := r.has_point(mouse)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(int(minf(r.size.y * 0.5, 10.0)))
	if primary:
		sb.bg_color = Color("e0ae3a") if hover else Color("c9962a")
		sb.border_color = Color("ffe08a")
	elif lit:
		sb.bg_color = Color("6b4a22")
		sb.border_color = GOLD
	else:
		sb.bg_color = Color("4a3420") if hover else Color("35261a")
		sb.border_color = Color("6a5034") if hover else Color("4a3826")
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	draw_style_box(sb, r)
	var tc := INK if primary else (GOLD if lit else CREAM)
	_s(text, r.position.x, r.position.y + r.size.y * 0.5 + size * 0.36, size, tc, true, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	buttons.append([r, id])


func _panel(r: Rect2, radius := 12) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("241911")
	sb.border_color = Color("6b4a22")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 12
	draw_style_box(sb, r)


func _draw_checker(c: Vector2, seat: int, rad := R) -> void:
	draw_circle(c + Vector2(1.5, 3.0), rad, Color(0, 0, 0, 0.38))
	var body := Color("efe6d2") if seat == 0 else Color("3b2418")
	var rim := Color("b9aa86") if seat == 0 else Color("1c0f08")
	var ring := Color("d9ccaa") if seat == 0 else Color("56382a")
	draw_circle(c, rad, rim)
	draw_circle(c, rad - 1.6, body)
	draw_arc(c, rad * 0.62, 0.0, TAU, 28, ring, 1.2, true)
	draw_circle(c + Vector2(-rad * 0.22, -rad * 0.3), rad * 0.52, Color(1, 1, 1, 0.20 if seat == 0 else 0.10))
	draw_arc(c, rad - 0.8, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 1.0, true)


func _draw_die(c: Vector2, v: int, alpha := 1.0, sz := 34.0) -> void:
	var r := Rect2(c - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
	draw_rect(Rect2(r.position + Vector2(1.5, 3.0), r.size), Color(0, 0, 0, 0.35 * alpha), true)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.937, 0.902, 0.824, alpha)
	sb.border_color = Color(0.72, 0.65, 0.5, alpha)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	draw_style_box(sb, r)
	var g := sz * 0.26
	var pips := {
		1: [Vector2(0, 0)],
		2: [Vector2(-1, -1), Vector2(1, 1)],
		3: [Vector2(-1, -1), Vector2(0, 0), Vector2(1, 1)],
		4: [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)],
		5: [Vector2(-1, -1), Vector2(1, -1), Vector2(0, 0), Vector2(-1, 1), Vector2(1, 1)],
		6: [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)],
	}
	for q in pips[clampi(v, 1, 6)]:
		draw_circle(c + q * g, sz * 0.085, Color(0.07, 0.05, 0.04, alpha))


# ------------------------------------------------------------------ çizim

func _draw() -> void:
	buttons.clear()
	draw_rect(Rect2(Vector2.ZERO, VIEW), BG)
	_draw_board()
	_draw_target_marks()
	_draw_pieces()
	_draw_marks_top()
	_draw_dice()
	if menu_open:
		draw_rect(Rect2(0, STRIP, VIEW.x, VIEW.y - STRIP), Color(0.03, 0.02, 0.01, 0.72))
		_draw_menu()
	elif phase == P_MATCH:
		draw_rect(Rect2(0, STRIP, VIEW.x, VIEW.y - STRIP), Color(0.03, 0.02, 0.01, 0.6))
		_draw_match_over()
	_draw_strip()
	if not headless:
		for i in 3:
			var o := 4.0 + i * 4.0
			draw_line(Vector2(VIEW.x - o, VIEW.y - 2), Vector2(VIEW.x - 2, VIEW.y - o), Color(1, 1, 1, 0.22), 1.2)


func _draw_board() -> void:
	draw_rect(FR, Color("4a2412"))
	draw_rect(Rect2(FR.position, Vector2(FR.size.x, 5)), Color("5c3018"))
	draw_rect(Rect2(FR.position.x, FR.end.y - 5, FR.size.x, 5), Color("3c1c0d"))
	draw_rect(FR.grow(-1.5), Color(0.8, 0.55, 0.32, 0.5), false, 1.0)
	draw_rect(FELT.grow(2), Color("24110a"))
	draw_rect(FELT, Color("1f5e3c"))
	draw_texture_rect(glow_tex, FELT, false)
	for a in range(1, 25):
		var x := _pt_x(a)
		var top := a >= 13
		var c := _col_of(a)
		var ivory := (c % 2 == 0) if top else (c % 2 == 1)
		var col := Color("e8dcc0") if ivory else Color("7a2230")
		var hw := PW * 0.5 - 3.0
		var pts: PackedVector2Array
		if top:
			pts = PackedVector2Array([Vector2(x - hw, TOPY), Vector2(x + hw, TOPY), Vector2(x, TOPY + TRI_H)])
		else:
			pts = PackedVector2Array([Vector2(x - hw, BOTY), Vector2(x + hw, BOTY), Vector2(x, BOTY - TRI_H)])
		draw_colored_polygon(pts, col)
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, Color(0, 0, 0, 0.30), 1.0, true)
		_s(str(a), x - 15.0, 61.0 if top else 530.0, 10, Color(1, 0.95, 0.86, 0.42), false, HORIZONTAL_ALIGNMENT_CENTER, 30.0)
	# bar
	var br := Rect2(PX0 + 6.0 * PW, FELT.position.y, BARW, FELT.size.y)
	draw_rect(br, Color("3a1d0e"))
	draw_rect(Rect2(br.position.x, br.position.y, 3, br.size.y), Color("5c3018"))
	draw_rect(Rect2(br.end.x - 3, br.position.y, 3, br.size.y), Color("2a1409"))
	draw_rect(Rect2(br.position.x + 3, br.position.y, 1, br.size.y), Color(1, 0.8, 0.5, 0.15))
	# toplama kutusu
	draw_rect(BOX, Color("3f1f0f"))
	draw_rect(BOX.grow(-5), Color("1a0d06"))
	draw_rect(BOX, Color(0.8, 0.55, 0.32, 0.45), false, 1.0)


func _draw_target_marks() -> void:
	if phase != P_MOVE or sel < 0:
		return
	var off_hl := false
	for to in _targets_of(sel):
		if to == 0:
			off_hl = true
			continue
		var a := _rel_to_abs(to)
		var x := _pt_x(a)
		var hw := PW * 0.5 - 3.0
		var top := a >= 13
		var pts: PackedVector2Array
		if top:
			pts = PackedVector2Array([Vector2(x - hw, TOPY), Vector2(x + hw, TOPY), Vector2(x, TOPY + TRI_H)])
		else:
			pts = PackedVector2Array([Vector2(x - hw, BOTY), Vector2(x + hw, BOTY), Vector2(x, BOTY - TRI_H)])
		draw_colored_polygon(pts, COMBO_COL if _is_combo(sel, to) else Color(0.35, 0.95, 0.5, 0.33))
	if off_hl:
		draw_rect(BOX.grow(-5), Color(0.35, 0.95, 0.5, 0.30))
		draw_rect(BOX, Color(0.45, 1.0, 0.55, 0.9), false, 2.0)
		_s("TOPLA", BOX.position.x, BOX.get_center().y + 4.0, 11, Color(0.8, 1, 0.85, 0.9), true, HORIZONTAL_ALIGNMENT_CENTER, BOX.size.x)


func _draw_pieces() -> void:
	for a in range(1, 25):
		var val: int = view.pts[a]
		if val == 0:
			continue
		var seat := 0 if val > 0 else 1
		var nf: int = absi(val)
		var shown := nf - int(ghost.get("p%d" % a, 0))
		for i in shown:
			var c := _pos_point(a, i, nf)
			_draw_checker(c, seat)
			if i == shown - 1 and nf > 5 and shown > 0:
				_s(str(shown), c.x - 14.0, c.y + 5.0, 14, INK if seat == 0 else CREAM, true, HORIZONTAL_ALIGNMENT_CENTER, 28.0)
	for s in 2:
		var nb: int = view.bar[s]
		var sh := nb - int(ghost.get("b%d" % s, 0))
		for i in sh:
			_draw_checker(_pos_bar(s, i, nb), s)
		if nb > 5:
			var c2 := _pos_bar(s, maxi(sh - 1, 0), nb)
			_s(str(sh), c2.x - 14.0, c2.y + 5.0, 14, INK if s == 0 else CREAM, true, HORIZONTAL_ALIGNMENT_CENTER, 28.0)
		var no: int = view.off[s]
		var shn := no - int(ghost.get("o%d" % s, 0))
		for i in shn:
			var c3 := _pos_off(s, i)
			var r := Rect2(c3 - Vector2(19, 4.5), Vector2(38, 9))
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("efe6d2") if s == 0 else Color("3b2418")
			sb.border_color = Color("b9aa86") if s == 0 else Color("1c0f08")
			sb.set_border_width_all(1)
			sb.set_corner_radius_all(4)
			draw_style_box(sb, r)
			draw_line(c3 + Vector2(-15, -2), c3 + Vector2(12, -2), Color(1, 1, 1, 0.25 if s == 0 else 0.1), 1.0)


func _draw_marks_top() -> void:
	if phase == P_MOVE:
		# seçilebilir pullar hafifçe parlar, seçili pul altın halka, hedefte iniş işareti
		var froms := _from_set()
		for rel in froms:
			var c := _top_piece_pos(rel)
			if c.x < 0.0:
				continue
			if rel == sel:
				draw_arc(c, R + 1.5, 0.0, TAU, 36, GOLD, 3.0, true)
			else:
				draw_circle(c, R + 3.0, Color(1, 0.9, 0.4, 0.17))
				draw_arc(c, R + 1.5, 0.0, TAU, 36, Color(1, 0.9, 0.4, 0.55), 1.5, true)
		if sel >= 0:
			for to in _targets_of(sel):
				if to == 0:
					continue
				var a := _rel_to_abs(to)
				var own: int = absi(view.pts[a]) if (view.pts[a] > 0) == (rules.turn == 0) and view.pts[a] != 0 else 0
				var hitp: bool = view.pts[a] != 0 and ((view.pts[a] > 0) != (rules.turn == 0))
				var idx := 0 if hitp else own
				var c2 := _pos_point(a, idx, maxi(own + 1, 1))
				var colr := Color(1.0, 0.45, 0.35, 0.85) if hitp else (Color(0.55, 0.85, 1.0, 0.95) if _is_combo(sel, to) else Color(0.5, 1.0, 0.6, 0.9))
				draw_arc(c2, R - 3.0, 0.0, TAU, 28, colr, 2.5, true)
				draw_circle(c2, 4.0, colr)
	if dragging and sel >= 0:
		_draw_checker(drag_pos + Vector2(0, -4), rules.turn)
	if not anim.is_empty():
		var t := clampf(float(Time.get_ticks_msec() - int(anim["t0"])) / 1000.0 / float(anim["dur"]), 0.0, 1.0)
		var e := t * t * (3.0 - 2.0 * t)
		var p: Vector2 = (anim["p0"] as Vector2).lerp(anim["p1"] as Vector2, e)
		p.y -= sin(t * PI) * 12.0
		_draw_checker(p, int(anim["seat"]))


func _top_piece_pos(rel: int) -> Vector2:
	if rel == 25:
		var nb: int = view.bar[rules.turn]
		if nb <= 0:
			return Vector2(-1, -1)
		return _pos_bar(rules.turn, nb - 1, nb)
	var a := _rel_to_abs(rel)
	var n: int = absi(view.pts[a])
	if n <= 0:
		return Vector2(-1, -1)
	if int(ghost.get("p%d" % a, 0)) > 0:
		return Vector2(-1, -1)
	return _pos_point(a, n - 1, n)


func _dice_used() -> Array:
	var res := []
	if rules.dice.is_empty():
		for i in dvals.size():
			res.append(false)
		return res
	var left: Array = rules._dice_left(partial)
	if rules.dice.size() == 4:
		var all_used := left.is_empty()
		for i in 2:
			res.append(all_used)
		return res
	var lc := left.duplicate()
	for d in dvals:
		if lc.has(d):
			lc.erase(d)
			res.append(false)
		else:
			res.append(true)
	return res


func _draw_dice() -> void:
	var human_roll: bool = phase == P_ROLL and not seat_bot[rules.turn] and not menu_open
	if human_roll:
		_btn(Rect2(DICE_C.x - 62, DICE_C.y - 19, 124, 38), "Zar at", "roll", false, 17, true)
		return
	var vals: Array = []
	var used: Array = []
	if rolling:
		vals = roll_faces if open_dice.is_empty() else roll_faces
		used = [false, false]
	elif not open_dice.is_empty():
		vals = open_dice
		used = [false, false]
	elif not dvals.is_empty():
		vals = dvals
		used = _dice_used()
	if vals.is_empty():
		return
	var dbl: bool = (not rolling) and open_dice.is_empty() and rules.dice.size() == 4
	for i in 2:
		var c := DICE_C + Vector2(-26 + 52 * i, 0)
		_draw_die(c, int(vals[i]), 0.35 if used[i] else 1.0)
		if not open_dice.is_empty() and not rolling:
			var lb: String = "Sen" if i == 0 else "Bot"
			if not vs_bot:
				lb = "Oyuncu %d" % (i + 1)
			if selfplay:
				lb = "Bot %s" % ["A", "B"][i]
			_s(lb, c.x - 30.0, c.y + 34.0, 11, Color(1, 0.95, 0.86, 0.7), false, HORIZONTAL_ALIGNMENT_CENTER, 60.0)
	if dbl:
		var left_n: int = rules._dice_left(partial).size()
		for k in 4:
			var cc := DICE_C + Vector2(-27 + 18 * k, 31)
			var lit := k < left_n
			draw_circle(cc, 4.5, GOLD if lit else Color(1, 1, 1, 0.14))
			draw_arc(cc, 4.5, 0.0, TAU, 16, Color(0, 0, 0, 0.4), 1.0, true)
	if phase == P_MOVE and not partial.is_empty():
		_btn(Rect2(DICE_C.x - 45, DICE_C.y + 44, 90, 26), "Geri al", "undo", false, 12)


func _draw_strip() -> void:
	draw_rect(Rect2(0, 0, VIEW.x, STRIP), Color("2a1b10"))
	draw_rect(Rect2(0, STRIP - 1.5, VIEW.x, 1.5), Color(0.95, 0.78, 0.3, 0.6))
	for s in 2:
		var r := Rect2(10 + s * 206, 5, 198, 34)
		var active := rules != null and rules.turn == s and phase != P_NONE and phase != P_OPEN and phase != P_MATCH and rules.winner() < 0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("3a2916") if active else Color("241911")
		sb.border_color = GOLD if active else Color("4a3826")
		sb.set_border_width_all(2 if active else 1)
		sb.set_corner_radius_all(9)
		draw_style_box(sb, r)
		_draw_checker(r.position + Vector2(17, 17), s, 8.0)
		var nm := _name(s) if game_active or selfplay else ("Sen" if s == 0 else "Bot")
		_s(nm, r.position.x + 32, r.position.y + 15, 13, CREAM, true, HORIZONTAL_ALIGNMENT_LEFT, 108.0)
		_s("%d / %d" % [rules.score[s], rules.target], r.position.x, r.position.y + 21, 16, GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		_s("pip %d · çıkan %d" % [view.pip(s), view.off[s]], r.position.x + 32, r.position.y + 29, 10, Color(1, 0.95, 0.86, 0.55))
	_s(status, 424, 28, 15, CREAM, true, HORIZONTAL_ALIGNMENT_CENTER, 366.0)
	_btn(Rect2(800, 8, 70, 28), "Menü", "menu", menu_open, 13)
	if not headless:
		_btn(Rect2(878, 8, 32, 28), "–", "min", false, 15)
		_btn(Rect2(914, 8, 32, 28), "×", "close", false, 16)


func _draw_menu() -> void:
	var h := 346.0 + (52.0 if game_active else 0.0)
	var pr := Rect2((VIEW.x - 420.0) * 0.5, (VIEW.y - h) * 0.5 + 14.0, 420.0, h)
	_panel(pr, 14)
	_s("Tavla", pr.position.x, pr.position.y + 46, 30, GOLD, true, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)
	var x := pr.position.x + 20.0
	var y := pr.position.y + 66.0
	_btn(Rect2(x, y, 380, 42), "Bota karşı oyna", "vsbot", false, 17, true)
	y += 50.0
	for i in 3:
		_btn(Rect2(x + i * 130.0, y, 120, 34), LEVELS[i], "lv%d" % i, level == i, 14)
	y += 48.0
	_btn(Rect2(x, y, 380, 42), "Aynı PC, 2 kişi", "hot", false, 17)
	y += 56.0
	_s("Maç", x, y + 22.0, 14, Color(1, 0.95, 0.86, 0.75), true)
	_btn(Rect2(x + 90.0, y, 140, 34), "5 puan", "t5", target == 5, 14)
	_btn(Rect2(x + 240.0, y, 140, 34), "7 puan", "t7", target == 7, 14)
	y += 48.0
	if game_active:
		_btn(Rect2(x, y, 185, 40), "Devam et", "resume", false, 16, true)
		if phase != P_OPEN and phase != P_MATCH and phase != P_OVER:
			_btn(Rect2(x + 195.0, y, 185, 40), "Pes et", "resign", false, 16)
		y += 52.0
	_btn(Rect2(x, y, 380, 36), "Bilardoya dön", "back", false, 14)
	y += 54.0
	_s("Pula tıkla ya da sürükle · Çift tık: büyük zar · Boşluk: zar at", pr.position.x, y, 11, Color(1, 0.95, 0.86, 0.6), false, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)


func _draw_match_over() -> void:
	var pr := Rect2((VIEW.x - 340.0) * 0.5, 150.0, 340.0, 230.0)
	_panel(pr, 14)
	var w := rules.match_winner()
	var title := ""
	if vs_bot:
		title = "Maçı kazandın!" if w == 0 else "Maçı bot kazandı"
	else:
		title = "%s kazandı!" % _name(w)
	_s(title, pr.position.x, pr.position.y + 54, 26, GOLD, true, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)
	_s("%d – %d" % [rules.score[0], rules.score[1]], pr.position.x, pr.position.y + 108, 40, CREAM, true, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)
	_s("%d puanlık maç" % rules.target, pr.position.x, pr.position.y + 132, 12, Color(1, 0.95, 0.86, 0.6), false, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)
	_btn(Rect2(pr.position.x + 25, pr.position.y + 156, 140, 42), "Tekrar oyna", "again", false, 15, true)
	_btn(Rect2(pr.position.x + 175, pr.position.y + 156, 140, 42), "Ana menü", "mainmenu", false, 15)


# ------------------------------------------------------------------ test kancaları

func _quick_game() -> void:
	_new_match_state(true)
	game_level = 1
	rules.turn = 0
	phase = P_ROLL


func _setup_shot(sc: String) -> void:
	menu_open = false
	match sc:
		"tavla_menu":
			menu_open = true
			game_active = false
			phase = P_NONE
		"tavla_board":
			_quick_game()
			rules.set_dice(5, 3)
			dvals = [5, 3]
			phase = P_MOVE
			_rebuild_view()
			_refresh_opts()
			sel = 13
			status = _move_status()
		"tavla_combo":
			# birleşik hedef vurgusu: 6-2, 13'teki pul seçili → 7 ve 11 tek adım (yeşil), 5 birleşik (mavi)
			_quick_game()
			rules.turn = 0
			rules.set_dice(6, 2)
			dvals = [6, 2]
			phase = P_MOVE
			_rebuild_view()
			_refresh_opts()
			sel = 13
			status = _move_status()
		"tavla_mid":
			_quick_game()
			var found := false
			for sd in range(1, 600):
				var r := TavlaRules.new(sd)
				r.turn = 0
				var b := TavlaBot.new(2, sd)
				var t := 0
				while t < 80:
					r.roll()
					r.apply_turn(b.choose(r))
					t += 1
					if r.winner() >= 0:
						break
					if t >= 20 and r.turn == 0 and r.bar[0] + r.bar[1] > 0 and r.off[0] + r.off[1] >= 0:
						found = true
						break
				if found:
					rules = r
					break
			rules.target = 5
			rules.score = [1, 2]
			rules.roll()
			dvals = [rules.dice[0], rules.dice[1]]
			phase = P_MOVE if rules.max_moves > 0 else P_NOMOVE
			_rebuild_view()
			_refresh_opts()
			status = _move_status() if phase == P_MOVE else "Oynanacak hamle yok"
		"tavla_bearoff":
			_quick_game()
			rules.pts.fill(0)
			var wh := [0, 2, 2, 2, 1, 1, 1]
			var dk := [0, 3, 3, 2, 2, 1, 1]
			for rel in range(1, 7):
				rules.pts[rel] = wh[rel]
				rules.pts[25 - rel] = -dk[rel]
			rules.off = [6, 3]
			rules.bar = [0, 0]
			rules.score = [2, 1]
			rules.turn = 0
			rules.set_dice(6, 2)
			dvals = [6, 2]
			phase = P_MOVE
			_rebuild_view()
			_refresh_opts()
			sel = 6
			status = _move_status()
		"tavla_over":
			_quick_game()
			rules.pts.fill(0)
			rules.pts[24] = -3
			rules.pts[23] = -2
			rules.pts[22] = -3
			rules.pts[21] = -2
			rules.pts[20] = -1
			rules.pts[19] = -1
			rules.off = [15, 3]
			rules.score = [5, 3]
			rules.last_winner = 0
			phase = P_MATCH
			_rebuild_view()
		_:
			menu_open = true


func _take_shot() -> void:
	for i in 4:
		await get_tree().process_frame
		queue_redraw()
	await get_tree().create_timer(0.9).timeout
	queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_path)
	print("SHOT_OK ", shot_path)
	get_tree().quit()
