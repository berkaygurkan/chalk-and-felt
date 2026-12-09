extends Node2D
## A felt table with the board as the focal point; clocks and room controls live on the right.
const Session = preload("res://scripts/chess_session.gd")
const CELL := 54
const POS := Vector2(49,66)
const CREAM := Color("f5e6ca")
const GOLD := Color("e5bb6d")
const MUTED := Color("baa98c")
const BG := Color("191611")
const PANEL := Color("272319")
const GREEN := Color("496555")
const PIECES := ["","♟","♞","♝","♜","♛","♚"]

var session: Node
var font := ThemeDB.fallback_font
var piece_font := SystemFont.new()
var buttons: Array = []
var input: LineEdit
var selected := -1
var targets: Array[Vector3i] = []
var promotion: Array[Vector3i] = []
var duration := 5
var difficulty := 1
var painted_ply := -1
var pulse := 0
var leave_prompt := false
var show_status := ""
var drag := false
var drag_pos := Vector2i.ZERO
var original_pos := Vector2i.ZERO

func _ready() -> void:
	piece_font.font_names = PackedStringArray(["Apple Symbols","Segoe UI Symbol","DejaVu Sans","Noto Sans Symbols 2"])
	session = Session.new()
	add_child(session)
	session.changed.connect(_changed)
	input = LineEdit.new()
	input.position = Vector2(540,412)
	input.size = Vector2(198,38)
	input.max_length = 6
	input.placeholder_text = "Ör. CH3K7V"
	input.add_theme_font_size_override("font_size",18)
	input.add_theme_color_override("font_color",CREAM)
	input.add_theme_stylebox_override("normal",_box(Color("1a1711"),Color("65503a")))
	input.add_theme_stylebox_override("focus",_box(Color("1a1711"),GOLD))
	input.text_submitted.connect(func(_v: String) -> void: _button("join"))
	add_child(input)
	_changed()

func _box(base: Color, edge: Color, rad := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = base
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(rad)
	s.content_margin_left = 12
	return s

func _text(s: String, xy: Vector2, sz: int, c := CREAM, w := -1.0, at := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font,xy,s,at,w,sz,c)

func _button_draw(rect: Rect2, label: String, id: String, hot := false, enabled := true) -> void:
	var hover := rect.has_point(get_local_mouse_position()) and enabled
	var fill := Color("6b522d") if hot else (Color("463826") if hover else Color("342b1f"))
	draw_style_box(_box(fill,GOLD if hot or hover else Color("5d4b34")),rect)
	_text(label,rect.position+Vector2(0,rect.size.y*0.5+6),16,CREAM if enabled else Color("82745e"),rect.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	if enabled:
		buttons.append([rect,id])

func _display(i: int) -> int:
	return 63-i if session.mode == "guest" else i

func _cell(i: int) -> Vector2:
	@warning_ignore("integer_division")
	return POS+Vector2(i%8,i/8)*CELL

func _draw_board() -> void:
	draw_style_box(_box(Color("302419"),Color("94704b"),12),Rect2(25,47,474,474))
	var board: PackedInt32Array = session.rules.board
	var last: Vector2i = session.rules.last
	var checked := -1
	if session.started and session.rules.checked(session.rules.turn):
		checked = board.find(session.rules.turn*6)
	for i in 64:
		var sq := _display(i)
		var p := _cell(i)
		@warning_ignore("integer_division")
		var c := Color("c7b088") if (i/8+i%8)%2 == 0 else GREEN
		if sq in [last.x,last.y]:
			c = c.lerp(GOLD,0.46)
		if sq == checked:
			c = c.lerp(Color("ad5442"),0.72)
		draw_rect(Rect2(p,Vector2(CELL,CELL)),c)
		if sq == selected:
			draw_rect(Rect2(p+Vector2(2,2),Vector2(CELL-4,CELL-4)),GOLD,false,3)
		for m in targets:
			if sq == m.y:
				var center := p+Vector2.ONE*CELL*0.5
				if board[sq] == 0:
					draw_circle(center,6,Color("d5c081"))
				else:
					draw_arc(center,23,0,TAU,32,GOLD,3,true)
				break
		if board[sq] != 0:
			_piece(board[sq],p+Vector2(CELL*0.5,CELL*0.5),46)
	for i in 8:
		_text(str(i+1 if session.mode == "guest" else 8-i),Vector2(32,POS.y+CELL*i+33),13,MUTED)
		_text(String.chr(104-i if session.mode == "guest" else 97+i),Vector2(POS.x+CELL*i+22,513),13,MUTED)

func _piece(piece: int, center: Vector2, sz: int) -> void:
	var s: String = PIECES[absi(piece)]
	var w := piece_font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	var pos := center+Vector2(-w/2,(piece_font.get_ascent(sz)-piece_font.get_descent(sz))/2)
	var light := piece > 0
	draw_string_outline(piece_font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,5,Color("20251d") if light else Color("e4cc9d"))
	draw_string(piece_font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,Color("fff0ca") if light else Color("222b27"))

func _clock(side: int, y: float) -> void:
	var active: bool = session.rules.result == "" and session.rules.turn == side
	var ms: int = session.time_left(side)
	var secs := ceili(ms/1000.0)
	var c := GOLD if active else CREAM
	if active and ms < 20000:
		c = Color("f6aa83")
	draw_style_box(_box(Color("383322") if active else BG,GOLD if active else Color("504331")),Rect2(540,y,366,56))
	_text("Beyaz" if side == 1 else "Siyah",Vector2(557,y+34),19,c)
	@warning_ignore("integer_division")
	_text("%02d:%02d" % [secs/60,secs%60],Vector2(684,y+37),29,c,200,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw() -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,960,540),BG)
	_text("CHALK & FELT   /   SATRANÇ",Vector2(25,31),17,GOLD)
	_button_draw(Rect2(835,9,98,32),"← Salon","back")
	_draw_board()
	draw_style_box(_box(PANEL,Color("51412d"),13),Rect2(520,47,406,474))
	if session.started:
		_text("Satranç   /   %d dk" % session.minutes,Vector2(540,89),28)
		var who: String = "Aynı bilgisayar" if session.mode == "local" else (("Bota karşı · " + Session.Bot.LABELS[session.bot_level]) if session.mode == "bot" else ("Sen beyazsın" if session.mode == "host" else "Sen siyahsın"))
		_text(who,Vector2(540,120),16,MUTED)
		_clock(-1,145)
		_clock(1,212)
		var label: String = ("Beyaz oynuyor" if session.rules.turn == 1 else "Siyah oynuyor")
		if session.rules.result != "":
			label = session.rules.result
		elif session.rules.checked(session.rules.turn):
			label += " · Şah!"
		if session.mode == "bot" and session.rules.turn == -1 and session.rules.result == "":
			label = "Bot düşünüyor…"
		if session.pending and session.rules.result == "":
			label = "Hamle onayı bekleniyor…"
		_text(label,Vector2(540,314),19,GOLD,366)
		if session.rules.result != "":
			var final := ""
			if session.rules.winner == 1:
				final = "Beyaz kazandı"
			elif session.rules.winner == -1:
				final = "Siyah kazandı"
			elif session.rules.result in ["Pat","Yetersiz mat malzemesi","Beş tekrar","75 hamle","Beraberlik talebi","Süre doldu · mat mümkün değil"]:
				final = "Berabere"
			else:
				final = "Maç sona erdi"
			_text(final,Vector2(540,352),18,CREAM)
			_button_draw(Rect2(540,431,366,42),"Yeni masa","reset",true)
		elif not promotion.is_empty():
			_text("Piyon hangi taşa dönüşsün?",Vector2(540,357),17)
			for i in promotion.size():
				var r := Rect2(540+i*92,376,82,58)
				_button_draw(r,"","p%d"%i)
				_piece(session.rules.turn*promotion[i].z,r.get_center(),39)
		else:
			_button_draw(Rect2(540,431,155,42),"Pes et…","resign")
			if session.rules.can_claim() and session.local_turn():
				_button_draw(Rect2(704,431,202,42),"Beraberlik talep et","claim",true)
			_text("Oynamak için taşı ve hedef kareyi seç.",Vector2(540,495),15,MUTED,366)
	else:
		_text("Satranç",Vector2(540,96),34)
		_text("Oyuncu başına süre · ek süre yok",Vector2(540,130),16,MUTED)
		if session.mode == "":
			for i in 3:
				var m: int = Session.OPTIONS[i]
				_button_draw(Rect2(540+i*124,147,116,42),"%d dk"%m,"m%d"%m,duration==m)
			for i in 3:
				_button_draw(Rect2(540+i*124,211,116,35),Session.Bot.LABELS[i],"d%d"%i,difficulty==i)
			_button_draw(Rect2(540,255,366,44),"Bota karşı oyna","bot",true)
			_button_draw(Rect2(540,315,179,42),"Aynı Mac/PC, 2 kişi","local")
			_button_draw(Rect2(727,315,179,42),"Çevrimiçi masa kur","host")
			_text("Arkadaşının masa kodu",Vector2(540,397),15,MUTED)
			_button_draw(Rect2(749,412,157,38),"Kodla katıl","join")
		else:
			_text(session.last_code if session.last_code != "" else "Bağlanılıyor…",Vector2(540,227),42,GOLD)
			if session.last_code != "":
				_button_draw(Rect2(540,253,366,41),"Masa kodunu kopyala","copy")
			_button_draw(Rect2(540,431,366,42),"Bağlantıyı iptal et","reset")
		_text(show_status if show_status != "" else session.notice,Vector2(540,386 if session.mode != "" else 480),15,GOLD,366)
	if leave_prompt:
		buttons.clear()
		draw_rect(Rect2(0,0,960,540),Color(0,0,0,0.72))
		draw_style_box(_box(PANEL,GOLD,14),Rect2(283,182,394,176))
		_text("Oyun sona erecek",Vector2(304,225),25,CREAM)
		_text("Devam etmek istiyor musun?",Vector2(304,258),17,MUTED)
		_button_draw(Rect2(304,288,169,44),"Vazgeç","cancel",true)
		_button_draw(Rect2(487,288,169,44),"Onayla","confirm")

var confirm_action := ""

func _changed() -> void:
	if session.ply != painted_ply or not session.started or session.rules.result != "":
		selected = -1
		targets.clear()
		promotion.clear()
		painted_ply = session.ply
	input.visible = not session.started and session.mode == "" and not leave_prompt
	queue_redraw()

func _button(id: String) -> void:
	show_status = ""
	match id:
		"local": session.local(duration)
		"bot": session.vs_bot(duration,difficulty)
		"host": session.connect_room(true,"",duration)
		"join": session.connect_room(false,input.text,duration)
		"copy":
			DisplayServer.clipboard_set(session.last_code)
			show_status = "Masa kodu kopyalandı."
		"back","resign":
			if session.started and session.rules.result == "":
				confirm_action = id
				leave_prompt = true
			elif id == "back":
				_return()
		"confirm":
			leave_prompt = false
			if confirm_action == "back":
				_return()
			else:
				session.action("resign")
		"cancel": leave_prompt = false
		"claim": session.action("claim")
		"reset":
			painted_ply = -1
			session.close()
		_:
			if id.begins_with("m"):
				duration = int(id.substr(1))
			elif id.begins_with("d"):
				difficulty = int(id.substr(1))
			elif id.begins_with("p") and not promotion.is_empty():
				var m := promotion[int(id.substr(1))]
				promotion.clear()
				session.request(m)
	_changed()

func _return() -> void:
	session.close()
	get_tree().change_scene_to_file("res://main.tscn")

func _square(sq: int) -> void:
	if not session.local_turn() or not promotion.is_empty():
		return
	if selected == sq:
		selected = -1
		targets.clear()
	else:
		var moves: Array[Vector3i] = []
		for m in targets:
			if m.y == sq:
				moves.append(m)
		if moves.size() == 1:
			session.request(moves[0])
			selected = -1
			targets.clear()
		elif moves.size() > 1:
			promotion = moves
		elif session.rules.board[sq]*session.rules.turn > 0:
			selected = sq
			targets = session.rules.legal(sq)
		else:
			selected = -1
			targets.clear()
	queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		if leave_prompt:
			_button("cancel")
		elif not promotion.is_empty() or selected >= 0:
			promotion.clear()
			selected = -1
			targets.clear()
			queue_redraw()
		else:
			_button("back")
	if e is InputEventMouseMotion:
		if drag:
			DisplayServer.window_set_position(original_pos+DisplayServer.mouse_get_position()-drag_pos)
		queue_redraw()
	if not e is InputEventMouseButton or e.button_index != MOUSE_BUTTON_LEFT:
		return
	if not e.pressed:
		drag = false
		return
	if input.has_focus():
		input.release_focus()
	for hit in buttons:
		if hit[0].has_point(e.position):
			_button(hit[1])
			return
	if leave_prompt:
		return
	if e.position.y < 42 and DisplayServer.get_name() != "headless":
		drag = true
		original_pos = DisplayServer.window_get_position()
		drag_pos = DisplayServer.mouse_get_position()
	if Rect2(POS,Vector2(8*CELL,8*CELL)).has_point(e.position):
		var v := Vector2i((e.position-POS)/CELL)
		_square(_display(v.y*8+v.x))

func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec()
	if session.started and session.rules.result == "" and t >= pulse:
		pulse = t+100
		queue_redraw()
