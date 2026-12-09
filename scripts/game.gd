extends Node2D
## Bilardo Salonu — tek bilgisayar prototipi: bota karşı / aynı bilgisayarda 2 kişi / serbest antrenman.
## Kontroller: fare = nişan · sol ya da sağ tık basılı tut + geri çek = güç, bırak = vur · güç dolarken öbür tuş / Esc = iptal
## Istakanın üstüne basıp sürükle = ıstakayı beyazın etrafında çevir (Yahoo tarzı)
## Tekerlek = yakınlaş/uzaklaş (imlecin çevresine), orta tık / Z = tüm masa
## Shift + fare ya da ←/→ = ince nişan · sağ üstteki top = falso (W/A/S/D) · T = hep üstte · Esc = menü

var R := 0.028575
var HX := 1.27
var HY := 0.635
const VIEW := Vector2(960, 540)
const HUD_H := 46.0
const SCALE := 358.0
const CENTER := Vector2(480, 294)
const CUSHION_W := 0.042
const WOOD_W := 0.075
const SPIN_C := Vector2(866, 23)
const SPIN_R := 18.0
const BALL_COLORS := [Color("f4f1e6"), Color("f2c200"), Color("1f5fd0"), Color("d8281e"), Color("8e3aa8"),
		Color("f07c12"), Color("0e7a3c"), Color("8a2434"), Color("161616")]
## Snooker topları (küçük boyda ayrışsın: kahve kırmızıdan sarıya kayık, yeşil çuhadan koyu) — tarif §6
const SNK_COLORS := [Color("f4efe2"), Color("f2c40f"), Color("0d5a2a"), Color("7a4a22"), Color("1f4fbf"), Color("ff6f9f"),
		Color("141414"), Color("b5121b")]

enum St { MENU, AIM, PLACE, ROLLING, BOT, OVER, REMOTE, WAIT, CHOICE }   # CHOICE: snooker faulünden sonra seçim (oyna / tekrar oynat / toplar geri)   # REMOTE: çevrimiçi rakip oynuyor; WAIT: misafir ev sahibinin sonucunu bekliyor

var st := St.MENU
var mode := ""               # bot | local | practice
var skill_names := ["Kolay", "Orta", "Zor", "Pro"]
var skill_vals := [0.25, 0.9, 0.9, 0.9]   # Orta = eski Zor; Zor/Pro farkını bot.level yapar
var skill_i := 1
var players := ["Sen", "Bot"]
var profile_name := ""
var local_second_name := ""
var profile_open := false
var profile_first_edit: LineEdit
var profile_second_edit: LineEdit
var profile_config_path := "user://oyuncular.cfg"
var prefs_config_path := "user://ayarlar.cfg"
var records_config_path := "user://rekor.cfg"
var test_config_paths: Array[String] = []
var breaker := 0
var game_id := "pool"          # pool | snooker
var reds_n := 15
var reds_opts := [6, 10, 15]
var match_n := 1                # maç: kazanmak için gereken frame/oyun (1 = tek oyun, 3 = "5'te 3")
var match_wins := [0, 0]
var match_over := true          # true: sonraki _new_game yeni maç başlatır
const MATCH_NAMES := ["Tek", "3'te 2", "5'te 3", "7'de 4"]
var auto_zoom := true           # snooker: sıra insana gelince nişan yakınlaştırması
const PowerShotClock := preload("res://scripts/power_shot_clock.gd")
var power_pref := false             # Güncel menü tercihi; masadaki maçı değiştirmez.
var power_seconds_pref := PowerShotClock.DEFAULT_SECONDS
var power_seconds := 0              # Bu maça sabitlenir. 0 = klasik, antrenman veya çevrimiçi.
var shot_clock := PowerShotClock.new()
var power_last_digit := -1
var power_place_anchor := Vector2.ZERO
var power_retired_tasks: Array[int] = []
var power_bot_wait: Array[bool] = []
var power_epoch := 0
var power_turn := 0
var power_closed_turn := 0
var power_ready := false  # Misafir, ev sahibinin yeni sıra paketini bekler.
var power_waiting_shot := false
var power_guest_end_us := -1  # Yalnız gösterim; ağdaki faul kararını ev sahibi verir.
var guide_lvl := 0              # kılavuz ayarı: 0 Tam, 1 Kısa (yalnız hayalet top), 2 Kapalı (yalnız ıstaka)
const GUIDE_NAMES := ["Tam", "Kısa", "Kapalı"]
var aim_framed := false         # kamera nişan için otomatik çerçevelendi (tekerlekle elle yakınlaşınca kapanır)
var table_id := ""

var sim := PoolSim.new()
var rules: GameRules = EightBall.new()
var bot := PoolBot.new()
var rng := RandomNumberGenerator.new()

var sprites: Array[Sprite2D] = []
var mats: Array[ShaderMaterial] = []
var tweens: Array = []
var overlay: Node2D
var cloth_tex: GradientTexture2D
var shadow_tex: GradientTexture2D
var table_tex: Texture2D
const CueStyles := preload("res://scripts/cue_styles.gd")
var cue_style := CueStyles.DEFAULT
var cue_tex: Texture2D
var digits_tex: Texture2D
var font: Font
var font_b: Font
var view: View3D = null      # 3B sunum (yoksa eski 2B çizim)

var mouse := Vector2.ZERO
var win_drag := 0               # çerçevesiz pencere: 1 = taşı (üst şerit), 2 = boyutlandır (sağ alt köşe)
var win_drag_m := Vector2i.ZERO
var win_drag_p := Vector2i.ZERO
var win_drag_s := Vector2i.ZERO
var win_edge := Vector2i.ZERO
const WIN_MIN := Vector2i(640, 360)
const SEFFAF_K := 1.6           # şeffaf kenar: pencere iç alanın (eski pencere, masa + üst şerit) bu katı; ıstaka bu paya taşar
var seffaf := true              # ayar (menü): masanın çevresi görünmez/tıklanmaz, ıstaka arkadaki uygulamaların üstüne uzanır
var pad_k := 1.0                # şu an uygulanan kat (pencere büyütülmüşse ya da ayar kapalıysa 1)
var region_sig := ""            # son gönderilen pencere bölgesinin imzası (her karede aynıysa yeniden gönderme)
var region_poly := PackedVector2Array()   # pencere pikseli: yalnız burası çizilir ve tıklama alır (Windows SetWindowRgn)
var win_drag_o := Vector2i.ZERO # taşırken pencerenin (dış) ilk konumu
const AIM_NEAR := 0.15          # m: fare beyaz topa bundan yakınken nişan göreli döner (yakında hızlı savrulmasın)
var aim_dir := Vector2.RIGHT
var aim_info := {}
var dragging := false
var drag_btn := 0               # gücü hangi tuş dolduruyor: 1 sol, 2 sağ (Yahoo tarzı)
var cue_grab := false           # ıstaka tutulmuş: sürükleyince beyazın etrafında döner
var drag_start := Vector2.ZERO
var pull_acc := 0.0
var power := 0.0
var tip := Vector2.ZERO         # birim daire: x sağ falso, y aşağı = alt vuruş
var spin_drag := false
var place_zone := 0             # GameRules.Zone: top elde iken yerleştirme bölgesi
var stroke_t := 0.0
var last_power := 0.0

var shot_first := -1
var shot_rail := false
var shot_pots: Array[int] = []
var shot_call := -1                 # 8 top: vuruşun siyah için çağrılan cebi (-1 yok)
var shot_pocket8 := -1              # 8'in girdiği cep
var call_pocket := -1               # bu ziyaretin siyah cebi seçimi (görsel + vuruş); ziyaret boyunca kalır
var call_seat := -1
var shot_dir := Vector2.ZERO        # snooker: itme (değen top) kontrolü için vuruş yönü
var shot_snap := {}                 # vuruş öncesi masa (miss: "toplar geri")
var practice_checkpoint: Dictionary = {}  # çevrimdışı antrenmanda tekrar edilecek konum
var foul_pend := {}                 # snooker faulü sonrası bekleyen seçim: {offender, options, zone, miss, free_ball}
var sim_acc := 0.0

var toast := ""
var toast_t := 0.0
var winner_text := ""
var buttons: Array = []         # [Rect2, id]

var bot_task := -1
var bot_gen := 0                # yeni oyun açılınca artar: eski bot planı yeni oyuna yazılmasın
var bot_out := {}
var bot_phase := 0
var bot_t := 0.0
var bot_from := Vector2.RIGHT
var bot_power := 0.0

var players_audio: Array[AudioStreamPlayer] = []
var snd := {}
var snd_i := 0
var snd_budget := 0
var on_top := false
var menu_from := -1
var menu_game_from := ""  # menüde yeni oyun seçimi sürmekte olan masayı değiştirmez
var autoplay := false           # test: iki taraf da bot (tools/selfplay)
var auto_games := 0
var auto_shots := 0
var stat_shots := [0, 0]
var stat_pots := [0, 0]
# --- TV tarzı istatistik (scripts/match_stats.gd) ---
var mstats := MatchStats.new()
var stats_show := false         # Tab basılı: oyun içi istatistik katmanı
var stats_tab := 0              # bitiş ekranı sekmesi: 0 frame, 1 maç
var stat_turn_t := 0            # sıranın geldiği an (ms), vuruş süresi için
var stat_attempt := false       # vuruş anı tahmini: hedef top bir cebe gidiyor mu
var stat_long := false
var stat_cue0 := Vector2.ZERO   # vuruş anı beyaz konumu ve top konumları (gerçek ilk topa göre mesafe için)
var stat_pos0: Array = []
# --- TV kartları: oyun sırasında bağlama göre kısa istatistik (veri MatchStats'tan) ---
## OLAY → KART TABLOSU (gösterilince kayda "CARD <key> | başlık | satır" yazılır)
## key    tetik (ne zaman bakılır)                       koşul                                         soğuma  öncelik
## brk50  vuruş sonu, seri sürüyor (snooker)             süren seri 50'yi / 100'ü bu vuruşta geçti         —      5
## break  ziyaret bitti (kaçırma/faul)                   seri ≥ 15 puan (snooker) / ≥ 3 top (8 top)         —      5
## mid    vuruş sonu                                     kırmızıların yarısı gitti / 8 topta 7 top girdi   frame'de 1   4
## foul   faul                                           faul yapanın bu frame'deki 2.+ faulü              90 sn   3
## long   uzun pot girdi                                 vuranın uzun pot denemesi ≥ 3                     120 sn  3
## safe   bir güvenliğin sonucu belli oldu               iki tarafın güvenlik denemesi toplamı ≥ 4         150 sn  2
## pot    pot denemesi kaçtı                             toplam pot denemesi ≥ 10, ikisinin de ≥ 3          150 sn  2
## time   sıra sende 40 sn+ (ıstaka çekilmeden) / çevrimiçi rakip 25 sn+ / frame 3 dk+ iken rakip sırası başı;
##        iki tarafın da ≥ 3 vuruşu var                                                                 180 sn  1
## Soğumalı kartlar (foul…time) ayrıca: aynı kart için ≥ CARD_MIN_SHOTS (10) vuruş; önceki herhangi karttan ≥ CARD_QUIET (45 sn) ve ≥ 3 vuruş.
## Seri/frame ortası (öncelik ≥ 4) bu sessizliği beklemez. Bekleme ("time") kartı sıra başına en çok bir kez.
## Kurallar: bir anda tek kart, 4.5 sn görünür; iki kart arası ≥ 6 sn; bekleyen tek kart (eşit/yüksek öncelikli yeni olay
## yerine geçer), 12 sn'de gösterilemezse düşer. Görünür: top hareketi, bot/çevrimiçi rakip sırası, seçim yok; senin sıranda
## yalnız sıranın ilk 5 sn'si ya da "time" kartı ve ıstaka çekilmiyorken (çekince kart hemen söner). Tab katmanı/bitiş açıkken yok.
## Saatler oyun zamanı (card_clock += dt): --fixed-fps ile hızlandırılmış testte de aynı davranır.
const CARD_COOL := {"foul": 90.0, "long": 120.0, "safe": 150.0, "pot": 150.0, "time": 180.0}
const CARD_PRIO := {"brk50": 5, "break": 5, "mid": 4, "foul": 3, "long": 3, "safe": 2, "pot": 2, "time": 1}
const CARD_SHOW := 4.5
const CARD_GAP := 6.0
const CARD_WAIT := 12.0
const CARD_MIN_SHOTS := 10
const CARD_QUIET := 45.0
const CARD_QUIET_SHOTS := 3
var card_prev_t := -1e9          # son kartın gösterildiği an (herhangi)
var card_prev_shot := -1000
var card_shots := 0             # frame'deki vuruş sayısı (kart aralığı için)
var card_last_shot := {}        # key → gösterildiği andaki card_shots
var card_time_turn := false     # bu sırada bekleme kartı çıktı mı
var card := {}                  # gösterilen kart {key, title, line, prio}
var card_t := 0.0               # kalan gösterim süresi
var open_solids: Array[int] = []   # açık masada (grup atanmadan) giren düzler
var open_spots: Array[int] = []    # ... ve çizgililer
var card_pend := {}             # bekleyen kart (+ "q": kuyruğa girdiği an)
var card_clock := 0.0           # oyun zamanı (sn)
var card_turn_t := 0.0          # sıranın başladığı an (card_clock)
var card_frame_t := 0.0         # frame başı (card_clock)
var card_gap_until := 0.0
var card_last := {}             # key → son gösterim anı
var card_mid_done := false
var card_reds0 := -1            # frame başındaki kırmızı sayısı
var clock_sec := -1             # HUD frame saati: saniye değişince yeniden çiz
var settle_t := 0.0             # test (settle sahnesi)
# çevrimiçi (arkadaşla, mode == "net"; ağ katmanı scripts/net.gd)
var net: NetLink
var my_seat := 0                # ev sahibi 0, misafir 1
var net_seq := 0                # bu oyundaki vuruş sayacı (iki tarafta aynı)
var net_queue: Array = []       # misafir: sırası gelince işlenecek ["result"|"shot", veri]
var net_lag := 0.0              # misafir: sonuç geldiği hâlde yerel fizik sürüyor (sn)
var net_panel := false          # menüde "Arkadaşla oyna" paneli
var net_pop := false            # oyun içi küçük menü (çevrimiçide oyun durmaz)
var net_auto := false           # test: kendi sıramı bot oynar (--net-auto)
var net_games := 0              # test: bu kadar oyundan sonra çık (--net-games=N)
var net_done := 0
var net_test_act := ""          # test: "concede:N" | "leave:N" — N. vuruştan sonra kendi sıramda
var net_test_code := ""         # test: masa kodu ile ev sahibi (--net-relay + --net-code)
var net_drift := 0              # test: misafirin yerel sonucu ev sahibininkinden kaç vuruşta farklı çıktı
var remote_aim := Vector2.RIGHT
var remote_power := 0.0
var remote_seen := false
var remote_place := false      # rakip beyazı yerleştiriyor
var ip_edit: LineEdit
var ip_want := false   # bu çizimde IP kutusu görünmeli mi (görünürlük her çizimde kapatılıp açılırsa odak düşer → yazılamıyordu)
var net_friends := false        # Steam arkadaş listesi (davet) açık
var friends: Array = []
var friends_page := 0
var invited := {}               # steam id → true (davet gönderildi)


# ================================================================ kurulum

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("120e0b"))
	rng.randomize()
	DisplayServer.window_set_min_size(WIN_MIN)
	font = _sys_font(400)
	font_b = _sys_font(600)
	_make_cloth()
	_make_sounds()
	_make_digits()
	view = View3D.new()
	add_child(view)
	view.setup(digits_tex)
	_load_prefs()
	_load_player_names()
	if game_id == "snooker":
		rules = Snooker.new(reds_n)
	_set_table(rules.table_id())
	if ResourceLoader.exists("res://art/table.png"):
		table_tex = load("res://art/table.png")
	if ResourceLoader.exists("res://art/cue.png"):
		cue_tex = load("res://art/cue.png")
	overlay = Node2D.new()
	add_child(overlay)
	overlay.draw.connect(_draw_overlay)
	rules.rack(sim, rng)
	_sync_all()
	if OS.get_cmdline_user_args().has("--seffaf"):
		seffaf = true   # test: ayar kaydedilmeden açılır
	elif OS.get_cmdline_user_args().has("--seffafsiz") or DisplayServer.get_name() == "headless":
		seffaf = false  # test: kapalı (ekran görüntüsü karşılaştırması); başsızda pencere yok
	if seffaf:
		_apply_seffaf()
	net = NetLink.new()
	net.name = "Net"
	net.g = self
	add_child(net)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Masa kodu ya da IP" if net.relay_ok() else "Arkadaşının IP adresi"
	ip_edit.text = "" if net.relay_ok() else "127.0.0.1"
	ip_edit.visible = false
	ip_edit.select_all_on_focus = true   # tıklayınca eski IP seçili: yazınca yerine geçer
	ip_edit.add_theme_font_size_override("font_size", 14)
	overlay.add_child(ip_edit)
	_build_player_form()
	_autoshot()
	_net_args()


func _build_player_form() -> void:
	profile_first_edit = _make_name_edit(Vector2(303, 207), "Adın (boş: varsayılan)")
	profile_second_edit = _make_name_edit(Vector2(303, 286), "Oyuncu 2")


func _make_name_edit(at: Vector2, hint: String) -> LineEdit:
	var input := LineEdit.new()
	input.position = at
	input.size = Vector2(354, 36)
	input.placeholder_text = hint
	input.max_length = 14
	input.select_all_on_focus = true
	input.add_theme_font_size_override("font_size", 16)
	input.text_submitted.connect(func(_value: String) -> void: _close_player_form(true))
	input.hide()
	overlay.add_child(input)
	return input


## Test sahnesi root'a eklenmeden çağrılır: gerçek adlar, ayarlar ve rekorlar değişmez.
func _use_test_configs() -> void:
	var prefix := "user://.chalk-test-%d-%d-" % [OS.get_process_id(), get_instance_id()]
	profile_config_path = prefix + "oyuncular.cfg"
	prefs_config_path = prefix + "ayarlar.cfg"
	records_config_path = prefix + "rekor.cfg"
	test_config_paths.assign([profile_config_path, prefs_config_path, records_config_path])


func _load_player_names() -> void:
	var cf := ConfigFile.new()
	if cf.load(profile_config_path) == OK:
		profile_name = NetLink.clean_name(str(cf.get_value("oyuncular", "ad", "")))
		local_second_name = NetLink.clean_name(str(cf.get_value("oyuncular", "ikinci_ad", "")))


func _open_player_form() -> void:
	if st != St.MENU or net.mode != "":
		return
	profile_open = true
	profile_first_edit.text = profile_name
	profile_second_edit.text = local_second_name
	profile_first_edit.show()
	profile_second_edit.show()
	ip_edit.hide()
	profile_first_edit.grab_focus()
	overlay.queue_redraw()


func _close_player_form(save: bool) -> void:
	if not profile_open:
		return
	if save:
		profile_name = NetLink.clean_name(profile_first_edit.text)
		local_second_name = NetLink.clean_name(profile_second_edit.text)
		var cf := ConfigFile.new()
		cf.set_value("oyuncular", "ad", profile_name)
		cf.set_value("oyuncular", "ikinci_ad", local_second_name)
		cf.save(profile_config_path)
		if mode == "bot":
			players[0] = profile_name if profile_name != "" else "Sen"
		elif mode == "local":
			players = _local_player_names()
	profile_open = false
	profile_first_edit.release_focus()
	profile_second_edit.release_focus()
	profile_first_edit.hide()
	profile_second_edit.hide()
	overlay.queue_redraw()


func _local_player_names() -> Array:
	return [profile_name if profile_name != "" else "Oyuncu 1",
		local_second_name if local_second_name != "" else "Oyuncu 2"]


func _draw_player_form(o: Node2D) -> void:
	o.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.03, 0.02, 0.01, 0.74))
	_panel(o, Rect2(271, 105, 418, 322), Color("241911"), 16)
	o.draw_string(font_b, Vector2(303, 150), "Oyuncu adları", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, GOLD)
	o.draw_string(font_b, Vector2(303, 195), "Sen · çevrimdışı ve çevrimiçi", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CREAM)
	o.draw_string(font_b, Vector2(303, 274), "İkinci oyuncu · aynı bilgisayarda", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CREAM)
	o.draw_string(font, Vector2(303, 346), "En fazla 14 karakter. Çevrimiçinde yeni masada görünür.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(CREAM, 0.62))
	_btn(o, Rect2(303, 367, 104, 38), "İptal", "profile_cancel", false, 15)
	_btn(o, Rect2(525, 367, 132, 38), "Kaydet", "profile_save", false, 15, true)


func _sys_font(weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Arial"])
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	return f


## Top numaraları için 16 hücreli rakam atlası (gizli SubViewport'ta bir kez çizilir)
func _make_digits() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(16 * 128, 128)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	for i in range(1, 16):
		var lb := Label.new()
		lb.text = str(i)
		lb.position = Vector2(i * 128, 0)
		lb.size = Vector2(128, 128)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.add_theme_font_override("font", _sys_font(900))
		lb.add_theme_font_size_override("font_size", 108 if i < 10 else 84)
		lb.add_theme_color_override("font_color", Color.BLACK)
		if i == 6 or i == 9:
			lb.text = str(i) + "."   # 6/9 karışmasın
		vp.add_child(lb)
	digits_tex = vp.get_texture()
	_bake_digits.call_deferred(vp)


## Rakam atlası bir kez çizilince mipmap'li dokuya çevrilir: küçük topta rakam kırık/pikselli görünmesin
func _bake_digits(vp: SubViewport) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		return   # başsız: çizim yok
	img.generate_mipmaps()
	digits_tex = ImageTexture.create_from_image(img)
	if view != null:
		view.set_digits(digits_tex)


func _make_shadow() -> void:
	shadow_tex = GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.55))
	g.set_color(1, Color(0, 0, 0, 0.0))
	g.add_point(0.55, Color(0, 0, 0, 0.42))
	shadow_tex.gradient = g
	shadow_tex.fill = GradientTexture2D.FILL_RADIAL
	shadow_tex.fill_from = Vector2(0.5, 0.5)
	shadow_tex.fill_to = Vector2(1.0, 0.5)
	shadow_tex.width = 64
	shadow_tex.height = 64


func _make_cloth() -> void:
	_make_shadow()
	cloth_tex = GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color("2f9a5c"))
	g.set_color(1, Color("1a6a3b"))
	cloth_tex.gradient = g
	cloth_tex.fill = GradientTexture2D.FILL_RADIAL
	cloth_tex.fill_from = Vector2(0.5, 0.5)
	cloth_tex.fill_to = Vector2(1.05, 1.0)
	cloth_tex.width = 256
	cloth_tex.height = 128


## Masa profili değişince: sim, 3B masa ve toplar yeniden
func _set_table(id: String) -> void:
	if id == table_id:
		return
	table_id = id
	sim = PoolSim.new(TableSpec.get_spec(id))
	sim.track_rot = true
	R = sim.R
	HX = sim.HX
	HY = sim.HY
	var cols := []
	var kinds := []
	for i in sim.N:
		cols.append(_ball_col(i))
		if id == "snooker12":
			kinds.append(0 if i == 0 else 4)
		else:
			kinds.append(0 if i == 0 else (3 if i == 8 else (1 if i < 8 else 2)))
	view.set_table(sim, cols, kinds)
	_make_balls()


func _load_prefs() -> void:
	# İsim değişti (Bilardo Salonu → Chalk & Felt, user:// artık %APPDATA%/ChalkAndFelt): eski ayarlar bir kez taşınır
	if test_config_paths.is_empty() and not FileAccess.file_exists(prefs_config_path):
		var old := OS.get_environment("APPDATA").path_join("Godot/app_userdata/Bilardo Salonu/ayarlar.cfg")
		if OS.get_environment("APPDATA") != "" and FileAccess.file_exists(old):
			DirAccess.copy_absolute(old, ProjectSettings.globalize_path(prefs_config_path))
	var cf := ConfigFile.new()
	if cf.load(prefs_config_path) == OK:
		game_id = cf.get_value("oyun", "tur", "pool")
		reds_n = cf.get_value("oyun", "kirmizi", 15)
		auto_zoom = cf.get_value("oyun", "nisan_yakin", true)
		match_n = clampi(int(cf.get_value("oyun", "mac", 1)), 1, 4)
		seffaf = cf.get_value("pencere", "seffaf_kenar", true)
		guide_lvl = clampi(int(cf.get_value("oyun", "kilavuz", 0)), 0, 2)
		cue_style = CueStyles.normalize(cf.get_value("gorunum", "istaka_tipi", CueStyles.DEFAULT))
		power_pref = bool(cf.get_value("oyun", "power_modu", false))
		power_seconds_pref = PowerShotClock.valid_seconds(int(cf.get_value("oyun", "power_saniye", 10)))


func _save_prefs() -> void:
	var cf := ConfigFile.new()
	cf.set_value("oyun", "tur", game_id)
	cf.set_value("oyun", "kirmizi", reds_n)
	cf.set_value("oyun", "nisan_yakin", auto_zoom)
	cf.set_value("oyun", "mac", match_n)
	cf.set_value("pencere", "seffaf_kenar", seffaf)
	cf.set_value("oyun", "kilavuz", guide_lvl)
	cf.set_value("gorunum", "istaka_tipi", cue_style)
	cf.set_value("oyun", "power_modu", power_pref)
	cf.set_value("oyun", "power_saniye", power_seconds_pref)
	cf.save(prefs_config_path)


## Masadaki oyun snooker mı (menüdeki seçim game_id'dir; yeni oyun açılınca masaya geçer)
func _snooker() -> bool:
	return rules is Snooker


func _make_balls() -> void:
	for sp in sprites:
		sp.queue_free()
	sprites.clear()
	mats.clear()
	tweens.clear()
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	var sh: Shader = load("res://shaders/ball.gdshader")
	for i in sim.N:
		var s := Sprite2D.new()
		s.texture = tex
		var m := ShaderMaterial.new()
		m.shader = sh
		var col: Color = _ball_col(i)
		m.set_shader_parameter("base_col", Vector3(col.r, col.g, col.b))
		var kind := 0 if i == 0 else (3 if i == 8 else (1 if i < 8 else 2))
		m.set_shader_parameter("kind", kind)
		m.set_shader_parameter("num", i)
		m.set_shader_parameter("digits", digits_tex)
		s.material = m
		add_child(s)
		sprites.append(s)
		mats.append(m)
		tweens.append(null)


# ================================================================ dönüşümler

func w2s(v: Vector2) -> Vector2:
	if view != null:
		return view.w2s(v)
	return CENTER + v * SCALE


func s2w(p: Vector2) -> Vector2:
	if view != null:
		return view.s2w(p)
	return (p - CENTER) / SCALE


func _rpx() -> float:
	if view != null:
		return view.rpx(Vector2.ZERO)
	return R * SCALE


func _sync_ball(i: int) -> void:
	if view != null:
		sprites[i].visible = false
		view.sync_ball(i, sim)
		return
	var s := sprites[i]
	if sim.on_table[i]:
		if tweens[i] != null:
			(tweens[i] as Tween).kill()
			tweens[i] = null
		s.visible = true
		s.modulate = Color.WHITE
		s.scale = Vector2.ONE * (2.0 * _rpx() / 64.0)
		s.position = w2s(sim.pos[i])
		mats[i].set_shader_parameter("rot", sim.rot[i].inverse())
	elif tweens[i] == null:
		s.visible = false


func _sync_all() -> void:
	for i in sim.N:
		_sync_ball(i)
	queue_redraw()
	overlay.queue_redraw()


# ================================================================ oyun akışı

## start: çevrimiçi misafir — ev sahibinin gönderdiği başlangıç (masa durumu, kurallar, adlar); boşsa masa burada dizilir
func _new_game(m: String, start: Dictionary = {}) -> void:
	bot_gen += 1
	if bot_task != -1:
		WorkerThreadPool.wait_for_task_completion(bot_task)
		bot_task = -1
	bot_out = {}
	if m == "net":
		if start.is_empty():
			if match_over or mode != m:
				power_seconds = PowerShotClock.valid_seconds(power_seconds_pref) if power_pref and net.peer_power else 0
			power_epoch = maxi(power_epoch + 1, Time.get_ticks_usec()) if power_seconds > 0 else 0
		else:
			var incoming_seconds: int = int(start.get("power", 0))
			power_seconds = incoming_seconds if incoming_seconds in PowerShotClock.OPTIONS else 0
			power_epoch = int(start.get("pe", 0)) if power_seconds > 0 else 0
		power_turn = 0
		power_closed_turn = 0
		power_ready = false
		power_waiting_shot = false
		power_guest_end_us = -1
	elif m not in ["bot", "local"]:
		power_seconds = 0
	elif match_over or mode != m:
		power_seconds = PowerShotClock.valid_seconds(power_seconds_pref) if power_pref else 0
	mode = m
	net_pop = false
	net_panel = false
	net_friends = false
	if match_over or m == "practice":
		match_wins = [0, 0]
		match_over = false
		mstats.new_match()
	mstats.new_frame()   # istatistik: yeni frame
	_card_reset()
	open_solids.clear()
	open_spots.clear()
	if m == "bot":
		players = [profile_name if profile_name != "" else "Sen", "Bot (%s)" % skill_names[skill_i]]
		bot.skill = skill_vals[skill_i]
		bot.set("level", skill_i)   # 0-3 (PoolBot.level; bot.gd güncellenene dek set ile)
	elif m == "local":
		players = _local_player_names()
	elif m == "net":
		my_seat = 0 if net.mode == "host" else 1
		net_seq = 0
		net_queue.clear()
		net_lag = 0.0
		remote_seen = false
		bot.skill = 0.6   # yalnız --net-auto testinde
		if start.is_empty():
			players = [net.my_name(), net.peer_name if net.peer_name != "" else "Arkadaş"]
		else:
			players = [NetLink.clean_name(str(start["players"][0])), NetLink.clean_name(str(start["players"][1]))]
			game_id = start["game"]
			reds_n = int(start["reds"])
			match_n = int(start.get("mn", 1))
			var mw: Array = start.get("mw", [0, 0])
			match_wins = [int(mw[0]), int(mw[1])]
	else:
		players = ["Antrenman", ""]
	_set_table("snooker12" if game_id == "snooker" else "pool9")
	for i in sim.N:
		if tweens[i] != null:
			(tweens[i] as Tween).kill()
			tweens[i] = null
	rules = Snooker.new(reds_n) if game_id == "snooker" else EightBall.new()
	mstats.is_snooker = game_id == "snooker"
	rules.rack(sim, rng)
	rules.reset(breaker if m != "practice" else 0)
	if m != "practice" and start.is_empty():
		breaker = 1 - breaker
	if not start.is_empty():
		_net_set_state(start)
	elif m == "net":
		var info := {"game": game_id, "reds": reds_n, "players": players, "mn": match_n, "mw": match_wins}
		if _net_power():
			info.merge({"power": power_seconds, "pe": power_epoch})
		net.send_start(_net_state(info))
		print("NET_START host game=%s reds=%d breaker=%d" % [game_id, reds_n, rules.current])
	tip = Vector2.ZERO
	winner_text = ""
	stat_shots = [0, 0]
	stat_pots = [0, 0]
	practice_checkpoint.clear()
	_sync_all()
	if view != null:
		view.reset_zoom()
	if m != "practice":
		_show_toast("Açılış vuruşu: " + _cur_name())
	_start_turn(rules.break_zone(), true)


func _cur_name() -> String:
	return players[rules.current]


func _human_turn() -> bool:
	if autoplay:
		return false
	if mode == "net":
		return rules.current == my_seat and not net_auto
	return mode != "bot" or rules.current == 0


## zone: GameRules.Zone — NONE ise beyaz olduğu yerden oynanır, değilse top elde (bölge içine yerleştirilir)
func _start_turn(zone: int, is_break: bool = false) -> void:
	shot_clock.reset(power_seconds)
	power_last_digit = -1
	if _net_power():
		power_waiting_shot = false
		power_ready = false
		power_guest_end_us = -1
		if my_seat == 0:
			power_turn += 1
	if is_break or rules.current != call_seat:
		call_pocket = -1   # siyah cebi seçimi ziyaret boyunca kalır, sıra değişince sıfırlanır
	call_seat = rules.current
	dragging = false
	power = 0.0
	place_zone = zone
	aim_framed = false
	cue_grab = false
	stat_turn_t = Time.get_ticks_msec()   # istatistik: sıra bu oyuncuya geldi
	_card_turn_start()
	var ball_in_hand := zone != GameRules.Zone.NONE
	if _snooker() and mode != "practice" and mode != "net" and not autoplay and rules.should_concede(sim, rules.current) and not _human_turn():
		_concede(rules.current)
		return
	if (mode == "bot" or mode == "net") and _human_turn() and not is_break:
		snd_budget = maxi(snd_budget, 1)
		_play("turn", 0.45, 1.0)   # kenarda oynarken: sıra sende
		if DisplayServer.get_name() != "headless" and not get_window().has_focus():
			DisplayServer.window_request_attention()   # pencere arkadaysa görev çubuğunda yanıp söner
	if mode == "net" and rules.current != my_seat:
		st = St.REMOTE   # rakip oynuyor: ıstakası izleme paketleriyle gelir, vuruşu net.gd'den
		remote_seen = false
		remote_place = false
		remote_power = 0.0
		power_place_anchor = sim.pos[0]
		_arm_power_turn()
		overlay.queue_redraw()
		return
	if mode == "net" and net_auto and _snooker() and rules.should_concede(sim, rules.current):
		_net_concede()
		return
	if not _human_turn():
		if autoplay and _snooker() and rules.should_concede(sim, rules.current):
			_concede(rules.current)
			return
		power_place_anchor = sim.pos[0]
		_bot_begin(ball_in_hand, is_break)
		_arm_power_turn()
		return
	if ball_in_hand:
		st = St.PLACE
		if not sim.is_free(sim.pos[0], 0) or not rules.in_zone(sim, sim.pos[0], zone):
			sim.pos[0] = _free_spot(rules.default_place(sim))
		power_place_anchor = sim.pos[0]   # Fareyle taşınan konum tıklanana kadar kesin değildir.
		_sync_ball(0)
	else:
		st = St.AIM
		_aim_at_nearest()
	_update_aim()
	if view != null:
		if _snooker() and auto_zoom and st == St.AIM:
			_aim_zoom()
		else:
			view.focus_on(sim.pos[0])   # yakınken sıra gelince beyaz topa kay
	power_place_anchor = sim.pos[0]
	_arm_power_turn()
	overlay.queue_redraw()


## Snooker nişan yakınlaştırması (tarif §4): en çok 1.35x; beyaz, hedef top ve topun gideceği cep birlikte görünür
func _aim_zoom() -> void:
	view.fit_points(_aim_points(), 0.12, 1.35)
	aim_framed = true


## Nişanda görünmesi gerekenler: beyaz, hayalet top, hedef top ve hedef topun gideceği cep (cep yoksa bant noktası)
func _aim_points() -> Array:
	var pts: Array = [sim.pos[0]]
	if aim_info.is_empty():
		return pts
	pts.append(aim_info["ghost"])
	var hit: int = aim_info["hit"]
	if hit >= 1:
		pts.append(sim.pos[hit])
		pts.append(_target_pocket(sim.pos[hit], aim_info["obj_dir"]))
	return pts


## Hedef top od yönünde giderse: o yöndeki cep (±~8°) ya da bandın değdiği nokta
func _target_pocket(bp: Vector2, od: Vector2) -> Vector2:
	var best := Vector2.INF
	var bd := INF
	for pa in sim.pocket_aim:
		var v: Vector2 = pa - bp
		var d := v.length()
		if d > 1e-4 and v.dot(od) / d > 0.99 and d < bd:
			bd = d
			best = pa
	if best != Vector2.INF:
		return best
	return bp + od * _rail_dist(bp, od)


# ---------------------------------------------------------------- istatistik toplama (MatchStats)
## Vuruş anı: ilk çarpılacak top (sim.aim_trace) ve çıkış yönü bir cebe (±1 cep yarıçapı) gidiyorsa "pot denemesi".
## Konum vuruş anındaki konumdan hesaplanır, çevrimiçinde iki tarafta aynı çıkar.
func _stat_predict(dir: Vector2) -> void:
	stat_attempt = false
	stat_long = false
	stat_cue0 = sim.pos[0]
	stat_pos0 = sim.pos.duplicate()
	if mode == "practice" or mode == "":
		return
	var tr := sim.aim_trace(sim.pos[0], dir)
	var hit: int = tr["hit"]
	if hit >= 1:
		var bp := sim.pos[hit]
		var od: Vector2 = tr["obj_dir"]
		for pk in sim.pockets:
			var v := Vector2(pk.x, pk.y) - bp
			if v.dot(od) > 0.0 and absf(v.cross(od)) <= pk.z:
				stat_attempt = true
				break
		stat_long = stat_cue0.distance_to(bp) >= sim.HX
	mstats.begin_shot(rules.current, Time.get_ticks_msec() - stat_turn_t, stat_attempt, stat_long)


## Kural sonucu: _after_result'tan (yerel ve çevrimiçi misafir). shooter = vuran koltuk
func _stat_result(res: Dictionary, shooter: int) -> void:
	if res.get("clock_foul", false):
		mstats.time_foul(shooter, int(res.get("penalty", 0)))
		if _snooker():
			var sn := rules as Snooker
			mstats.set_scores(sn.scores[0], sn.scores[1])
		return   # Süre faulü: hayalî vuruş, pot denemesi veya güvenlik kaydetme.
	var balls := 0
	for b in shot_pots:
		if b != 0:
			balls += 1
	var long_actual := false
	if balls > 0 and shot_first >= 1 and shot_first < stat_pos0.size():
		long_actual = stat_cue0.distance_to(stat_pos0[shot_first]) >= sim.HX
	var before := mstats.get_scope(0)
	mstats.end_shot(shooter, balls, bool(res["foul"]), int(res.get("penalty", 0)), int(res.get("points", 0)), bool(res["cont"]), long_actual)
	if _snooker():
		var sn := rules as Snooker
		mstats.set_scores(sn.scores[0], sn.scores[1])
	_card_after_shot(res, shooter, before)


# ---------------------------------------------------------------- TV kartları (tablo: dosya başı, CARD_*)
func _card_reset() -> void:
	card = {}
	card_t = 0.0
	card_pend = {}
	card_frame_t = card_clock
	card_turn_t = card_clock
	card_gap_until = card_clock + 8.0   # açılışta hemen kart yok
	card_last = {}
	card_last_shot = {}
	card_prev_t = -1e9
	card_prev_shot = -1000
	card_shots = 0
	card_mid_done = false
	card_reds0 = -1


func _card_names() -> Array:
	var a: String = str(players[0]).split(" ")[0]
	var b: String = str(players[1]).split(" ")[0]
	if a == b:
		return [str(players[0]), str(players[1])]
	return [a, b]


func _card_turn_start() -> void:
	card_turn_t = card_clock
	card_time_turn = false
	if _snooker() and card_reds0 < 0:
		card_reds0 = 0
		for i in range(Snooker.RED0, sim.N):
			if sim.on_table[i]:
				card_reds0 += 1
	if not _human_turn() and card_clock - card_frame_t > 180.0:
		_card_push("time")


static func _pc(ok: int, n: int) -> String:
	return "%%%d" % roundi(MatchStats.pct(ok, n))


## Kart metni o anki MatchStats'tan: seat = ilgili oyuncu, v = olay değeri (seri)
func _card_build(key: String, seat: int = 0, v: int = 0) -> Dictionary:
	var sc := mstats.get_scope(0)
	var n := _card_names()
	var a: Dictionary = sc[0]
	var b: Dictionary = sc[1]
	var me: Dictionary = sc[clampi(seat, 0, 1)]
	var sn := _snooker()
	var t := ""
	var l := ""
	match key:
		"brk50":
			t = "%d+ SERİ — %s" % [100 if v >= 100 else 50, n[seat]]
			l = "%d puan ve sürüyor" % v
		"break":
			var other: int = sc[1 - seat]["best_brk"]
			t = "SERİ — %s" % n[seat]
			var unit := "puan" if sn else "top"
			if v > other and v >= int(me["best_brk"]):
				l = "%d %s · %s en yükseği" % [v, unit, "frame'in" if sn else "oyunun"]
			else:
				var bs := 0 if a["best_brk"] >= b["best_brk"] else 1
				l = "%d %s · en yüksek: %s %d" % [v, unit, n[bs], sc[bs]["best_brk"]]
		"mid":
			t = ("FRAME ÖZETİ · " if sn else "OYUN ÖZETİ · ") + MatchStats.mmss(mstats.scope_ms(0))
			if sn:
				l = "Puan %d–%d · Pot %s–%s · Seri %d–%d" % [a["pts"], b["pts"], _pc(a["pot_ok"], a["pot_n"]), _pc(b["pot_ok"], b["pot_n"]), a["best_brk"], b["best_brk"]]
			else:
				l = "Top %d–%d · Pot %s–%s · Seri %d–%d" % [a["balls"], b["balls"], _pc(a["pot_ok"], a["pot_n"]), _pc(b["pot_ok"], b["pot_n"]), a["best_brk"], b["best_brk"]]
		"foul":
			t = "FAUL — %s" % n[seat]
			l = ("Bu frame %d faul · rakibe %d puan" % [me["fouls"], me["foul_pts"]]) if sn else "Bu oyunda %d faul" % me["fouls"]
		"long":
			t = "UZUN POT — %s" % n[seat]
			l = "%d/%d başarılı (%s)" % [me["long_ok"], me["long_n"], _pc(me["long_ok"], me["long_n"])]
		"safe":
			t = "GÜVENLİK BAŞARISI"
			l = "%s %s (%d/%d)  ·  %s %s (%d/%d)" % [n[0], _pc(a["safe_ok"], a["safe_n"]), a["safe_ok"], a["safe_n"], n[1], _pc(b["safe_ok"], b["safe_n"]), b["safe_ok"], b["safe_n"]]
		"pot":
			t = "POT BAŞARISI"
			l = "%s %s  ·  %s %s" % [n[0], _pc(a["pot_ok"], a["pot_n"]), n[1], _pc(b["pot_ok"], b["pot_n"])]
		"time":
			t = "ORT. VURUŞ SÜRESİ"
			l = "%s %.1f sn  ·  %s %.1f sn" % [n[0], MatchStats.avg_time(a), n[1], MatchStats.avg_time(b)]
	# orta yuvaya sığmazsa sondaki " · " parçalarını at
	var avail := _card_slot().size.x - 20.0
	var parts: PackedStringArray = l.split("·")
	if parts.size() > 1:
		var ps: Array[String] = []
		for q in parts:
			ps.append(q.strip_edges())
		while ps.size() > 1 and font_b.get_string_size(" · ".join(ps), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > avail:
			ps.pop_back()
		l = " · ".join(ps)
	return {"key": key, "title": t, "line": l, "prio": CARD_PRIO[key]}


## Olayı kuyruğa koy (soğuma, öncelik). "time" koşulu (iki tarafın ≥ 3 vuruşu) burada.
func _card_push(key: String, seat: int = 0, v: int = 0) -> void:
	if mode == "practice" or mode == "" or st == St.MENU:
		return
	if CARD_COOL.has(key):
		if card_clock - float(card_last.get(key, -1e9)) < float(CARD_COOL[key]):
			return
		if card_shots - int(card_last_shot.get(key, -1000)) < CARD_MIN_SHOTS or card_clock - card_prev_t < CARD_QUIET or card_shots - card_prev_shot < CARD_QUIET_SHOTS:
			return
	if (not card.is_empty() and card["key"] == key) or (not card_pend.is_empty() and card_pend["key"] == key and key == "time"):
		return
	if not card_pend.is_empty() and int(card_pend["prio"]) > int(CARD_PRIO[key]):
		return
	if key == "time":
		var sc := mstats.get_scope(0)
		if int(sc[0]["shots"]) < 3 or int(sc[1]["shots"]) < 3:
			return
	card_pend = _card_build(key, seat, v)
	card_pend["q"] = card_clock


## Vuruş sonucu: tablodaki olaylar, düşük öncelikten yükseğe (yüksek olan bekleyenin yerine geçer)
func _card_after_shot(res: Dictionary, shooter: int, before: Array) -> void:
	card_shots += 1
	var sc := mstats.get_scope(0)
	var foul := bool(res["foul"])
	var s0: Dictionary = before[shooter]
	var s1: Dictionary = sc[shooter]
	var ended := mstats.last_end_brk
	var ended_seat := mstats.last_end_seat
	mstats.last_end_brk = -1
	if s1["pot_n"] > s0["pot_n"] and s1["pot_ok"] == s0["pot_ok"]:
		var tot_n: int = sc[0]["pot_n"] + sc[1]["pot_n"]
		if tot_n >= 10 and sc[0]["pot_n"] >= 3 and sc[1]["pot_n"] >= 3:
			_card_push("pot")
	var safe0: int = before[0]["safe_n"] + before[1]["safe_n"]
	var safe1: int = sc[0]["safe_n"] + sc[1]["safe_n"]
	if safe1 > safe0 and safe1 >= 4:
		_card_push("safe")
	if s1["long_ok"] > s0["long_ok"] and s1["long_n"] >= 3:
		_card_push("long", shooter)
	if foul and s1["fouls"] >= 2:
		_card_push("foul", shooter)
	if not card_mid_done:
		var half := false
		if _snooker():
			var reds := 0
			for i in range(Snooker.RED0, sim.N):
				if sim.on_table[i]:
					reds += 1
			half = card_reds0 >= 2 and reds <= card_reds0 / 2
		else:
			half = int(sc[0]["balls"]) + int(sc[1]["balls"]) >= 7
		if half and rules.winner < 0:
			card_mid_done = true
			_card_push("mid")
	if ended >= 0 and ended_seat >= 0 and ended >= (15 if _snooker() else 3):
		_card_push("break", ended_seat, ended)
	if _snooker() and not foul and bool(res["cont"]):
		var live := int(s1.get("live_brk", 0))
		var prev := live - int(res.get("points", 0))
		for th in [100, 50]:
			if prev < th and live >= th:
				_card_push("brk50", shooter, live)
				break


func _card_can_show(key: String) -> bool:
	if st == St.MENU or st == St.OVER or st == St.CHOICE or stats_show or mode == "practice" or mode == "":
		return false
	if (st == St.AIM or st == St.PLACE) and _human_turn():
		return not dragging and (key == "time" or card_clock - card_turn_t < 5.0)
	return true


func _card_tick(dt: float) -> void:
	card_clock += dt
	if st == St.MENU or mode == "practice" or mode == "":
		return
	var s := mstats.scope_ms(0) / 1000
	if s != clock_sec:
		clock_sec = s
		overlay.queue_redraw()   # HUD frame saati
	if st == St.OVER:
		return
	var idle := card_clock - card_turn_t
	if not card_time_turn and ((st == St.AIM or st == St.PLACE) and _human_turn() and not dragging and idle > 40.0 or st == St.REMOTE and idle > 25.0):
		card_time_turn = true
		_card_push("time")
	if card_t > 0.0:
		if not _card_can_show(card["key"]):
			card_t = minf(card_t, 0.15)   # nişana başladı: hemen sön
		card_t -= dt
		overlay.queue_redraw()
		if card_t <= 0.0:
			card = {}
			card_gap_until = card_clock + CARD_GAP
	elif not card_pend.is_empty():
		if card_clock - float(card_pend["q"]) > CARD_WAIT:
			card_pend = {}
		elif card_clock >= card_gap_until and _card_can_show(card_pend["key"]):
			card = card_pend
			card_pend = {}
			card_t = CARD_SHOW
			card_last[card["key"]] = card_clock
			card_last_shot[card["key"]] = card_shots
			card_prev_t = card_clock
			card_prev_shot = card_shots
			print("CARD %s | %s | %s  (t=%.1f)" % [card["key"], card["title"], card["line"], card_clock - card_frame_t])
			overlay.queue_redraw()


## Üst HUD şeridinin orta yuvasında "TV kartı": maun zemin, altın şerit; başlık 11 px altın, değer 13 px krem
func _card_slot() -> Rect2:
	# oyuncu panelleri arası boşluk: 8 top 368–552, snooker 344–576 (4 px pay)
	return Rect2(348, 3, 224, 40) if _snooker() else Rect2(372, 3, 176, 40)


func _card_visible() -> bool:
	return not card.is_empty() and card_t > 0.0 and st != St.OVER and mode != "practice" and mode != ""


func _draw_card(o: Node2D) -> void:
	if not _card_visible():
		return
	var age := CARD_SHOW - card_t
	var al := clampf(minf(age / 0.3, card_t / 0.4), 0.0, 1.0)
	var title: String = card["title"]
	var line: String = card["line"]
	var slot := _card_slot()
	var tw := font_b.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var lw := font_b.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var w := clampf(maxf(tw, lw) + 22.0, 110.0, slot.size.x)
	var r := Rect2(slot.get_center().x - w * 0.5, slot.position.y, w, slot.size.y)
	_panel(o, r, Color(0.10, 0.06, 0.035, 0.96 * al), 6)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(6)
	sb.border_color = Color(GOLD, 0.35 * al)
	sb.set_border_width_all(1)
	o.draw_style_box(sb, r)
	o.draw_rect(Rect2(r.position + Vector2(0, 5), Vector2(3, r.size.y - 10)), Color(GOLD, 0.95 * al))
	o.draw_string(font_b, r.position + Vector2(11, 15), title, HORIZONTAL_ALIGNMENT_LEFT, w - 14.0, 11, Color(GOLD, al))
	o.draw_string(font_b, r.position + Vector2(11, 33), line, HORIZONTAL_ALIGNMENT_LEFT, w - 14.0, 13, Color(CREAM, al))


## Küçük saat simgesi (HUD frame süresi)
func _draw_clock(o: Node2D, c: Vector2, col: Color) -> void:
	o.draw_arc(c, 4.6, 0, TAU, 20, col, 1.2, true)
	o.draw_line(c, c + Vector2(0, -3.0), col, 1.2, true)
	o.draw_line(c, c + Vector2(2.4, 0), col, 1.2, true)


func _concede(p: int) -> void:
	var w := 1 - p
	rules.winner = w
	var why := "%s pes etti" % players[p].split(" ")[0]
	if mode == "net" and net.mode == "host":
		net.send_over(_net_state({"w": w, "why": why}))
	_finish(w, why)


func _free_spot(p: Vector2) -> Vector2:
	var q := rules.clamp_place(sim, p, place_zone)
	var k := 0
	while not sim.is_free(q, 0) and k < 200:
		k += 1
		q = rules.clamp_place(sim, p + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.4, 0.4)), place_zone)
	return q


func _aim_at_nearest() -> void:
	var tg := rules.targets(sim) if mode != "practice" else _all_balls()
	var bd := INF
	for b in tg:
		var d := sim.pos[0].distance_to(sim.pos[b])
		if d < bd:
			bd = d
			aim_dir = (sim.pos[b] - sim.pos[0]).normalized()


func _all_balls() -> Array[int]:
	var out: Array[int] = []
	for i in range(1, sim.N):
		if sim.on_table[i]:
			out.append(i)
	return out


func _shot_max() -> float:
	return PoolSim.BREAK_MAX if rules.power_break() else PoolSim.SHOT_MAX


func _pw_to_speed(pw: float) -> float:
	return 0.25 + (_shot_max() - 0.25) * pow(pw, 1.45)


func _speed_to_pw(spd: float) -> float:
	return pow(clampf((spd - 0.25) / (_shot_max() - 0.25), 0.0, 1.0), 1.0 / 1.45)


## 8 top: şu anki oyuncunun tek hedefi siyah mi (cep seçimi gerekir; açılış ve antrenmanda değil)
func _eight_only() -> bool:
	if _snooker() or mode == "practice" or mode == "" or rules.is_break:
		return false
	var tg := rules.targets(sim)
	return tg.size() == 1 and tg[0] == 8


## Tıklanan noktaya (cep yarıçapı x1.6) en yakın cebi siyah çağrısı yap; bulduysa true
func _pick_call(p: Vector2) -> bool:
	var w := s2w(p)
	var best := -1
	var bd := 1e9
	for k in sim.pockets.size():
		var pk := sim.pockets[k]
		var d := Vector2(pk.x, pk.y).distance_to(w)
		if d <= pk.z * 1.6 and d < bd:
			bd = d
			best = k
	if best < 0:
		return false
	call_pocket = best
	return true


## Siyah için seçili cep: altın halka (nişan sırasında seçilmemişse tüm ceplerde soluk halka)
func _draw_call(o: Node2D) -> void:
	if _snooker() or mode == "practice" or mode == "" or st == St.OVER:
		return
	var rr := _rpx() * 2.4
	if st == St.AIM and _human_turn() and call_pocket < 0 and _eight_only():
		for k in sim.pockets.size():
			var pk := sim.pockets[k]
			o.draw_arc(w2s(Vector2(pk.x, pk.y)), rr, 0, TAU, 32, Color(GOLD, 0.45), 2.0, true)
	if call_pocket >= 0 and call_pocket < sim.pockets.size() and sim.on_table[8]:
		var q := sim.pockets[call_pocket]
		var c := w2s(Vector2(q.x, q.y))
		o.draw_arc(c, rr, 0, TAU, 40, GOLD, 3.5, true)
		o.draw_arc(c, rr + 5.0, 0, TAU, 40, Color(GOLD, 0.4), 1.5, true)


func _shoot(dir: Vector2, pw: float, t: Vector2) -> void:
	if _power_can_run():
		var now := Time.get_ticks_usec()
		if _power_tick(now):
			return   # Girdi, sıradaki çizim karesinden önce gelse bile geç vuruş sayılmaz.
		shot_clock.pause(now)
	t.y = minf(t.y, _draw_limit(dir))   # banda yapışık beyaz: ıstaka bandın üstünden gelir, alt falso verilemez
	var speed := _pw_to_speed(pw)
	shot_call = -1
	if _eight_only():
		if call_pocket < 0:
			call_pocket = EightBall.auto_call(sim, sim.pos[0])   # bot çağrı vermediyse yaklaşık geometri
		shot_call = call_pocket
	if mode == "net":
		var d := {"q": net_seq, "d": dir, "v": speed, "sd": t.x * 0.5, "vt": -t.y * 0.5, "pw": pw, "c": sim.pos[0], "call": shot_call}
		if _net_power():
			d.merge({"pe": power_epoch, "pt": power_turn, "seat": my_seat})
			if my_seat == 1:
				if not power_ready or power_waiting_shot:
					return
				power_waiting_shot = true
				st = St.WAIT
				net.send_shot(d)  # Ev sahibi kabul edene kadar yerel simülasyon yok.
				overlay.queue_redraw()
				return
		net.send_shot(d)
	_do_shot(dir, speed, t.x * 0.5, -t.y * 0.5, pw)


## Beyazın arkasındaki banda uzaklığına göre izin verilen en alt falso noktası (tip.y; + aşağı = alt falso, 1 = sınırsız).
## Bant burnu ~36 mm, top merkezi 28.5 mm: yapışıkken ıstaka ancak merkezin biraz üstüne değer; ~4 top yarıçapı açıkta serbest.
func _draw_limit(dir: Vector2) -> float:
	if not sim.on_table[0] or dir == Vector2.ZERO:
		return 1.0
	var g := _rail_dist(sim.pos[0], -dir.normalized())
	return lerpf(-0.25, 1.0, clampf(g / (4.0 * R), 0.0, 1.0))


func _do_shot(dir: Vector2, speed: float, side: float, vert: float, pw: float) -> void:
	if mode == "practice":
		practice_checkpoint = {
			"table": _net_state({}), "rotation": sim.rot.duplicate(),
			"aim": dir, "tip": Vector2(side, -vert) * 2.0,
		}
	shot_dir = dir
	shot_snap = _net_sim_state()
	rules.begin_shot(sim)
	stat_shots[rules.current] += 1
	_stat_predict(dir)
	net_seq += 1
	shot_first = -1
	shot_rail = false
	shot_pots.clear()
	shot_pocket8 = -1
	sim.shoot(dir, speed, side, vert)
	tip = Vector2.ZERO   # falso yalnız o vuruş için
	if view != null and _snooker() and auto_zoom:
		view.reset_zoom()   # topların gidişi izlensin
	aim_framed = false
	_play("cue", clampf(pw * 1.3, 0.15, 1.0), 1.0 + rng.randf_range(-0.05, 0.05))
	if view != null:
		view.shot_fx(sim.pos[0], pw)
	last_power = pw
	stroke_t = 0.18
	dragging = false
	power = 0.0
	sim_acc = 0.0
	st = St.ROLLING
	overlay.queue_redraw()


## R masayı yeniden dizer; U aynı konuma dönüp farklı bir vuruşu denetir.
## Çevrimiçi paketler ve fizik kuralları bu özellikten etkilenmez.
func _practice_can_retry() -> bool:
	return mode == "practice" and st in [St.AIM, St.PLACE] and not practice_checkpoint.is_empty()


func _practice_retry() -> void:
	if not _practice_can_retry():
		return
	_end_drag()
	spin_drag = false
	sim.rot.assign(practice_checkpoint["rotation"])
	_net_set_state(practice_checkpoint["table"])
	sim.events.clear()
	sim_acc = 0.0
	stroke_t = 0.0
	_start_turn(GameRules.Zone.NONE)
	aim_dir = practice_checkpoint["aim"]
	tip = practice_checkpoint["tip"]
	_update_aim()
	if view != null and _snooker() and auto_zoom:
		_aim_zoom()
	_show_toast("Aynı konum hazır — vuruşu tekrar dene")


func _net_power() -> bool:
	return mode == "net" and power_seconds > 0 and power_epoch > 0


func _power_can_run() -> bool:
	if power_seconds <= 0 or sim.moving or autoplay:
		return false
	if _net_power():
		return my_seat == 0 and st in [St.AIM, St.PLACE, St.BOT, St.REMOTE]
	return mode in ["bot", "local"] and st in [St.AIM, St.PLACE, St.BOT]


func _arm_power_turn() -> void:
	if not _power_can_run():
		return
	shot_clock.resume(Time.get_ticks_usec())
	if _net_power():
		net.send_result({"power_turn": true, "pe": power_epoch, "pt": power_turn,
			"q": net_seq, "rem": power_seconds * PowerShotClock.USEC})


func _power_display() -> bool:
	if _net_power() and my_seat == 1:
		return power_ready and st in [St.AIM, St.PLACE, St.BOT, St.REMOTE]
	return _power_can_run()


func _power_display_seconds(now: int) -> int:
	if _net_power() and my_seat == 1:
		return ceili(float(maxi(0, power_guest_end_us - now)) / float(PowerShotClock.USEC))
	return shot_clock.seconds_left(now)


## true: bu çağrıda eski oyuncunun süresi doldu. Tek bir olay olarak normal faul akışına girer.
func _power_tick(now: int) -> bool:
	if not _power_can_run():
		return false
	var digit := shot_clock.seconds_left(now)
	if digit != power_last_digit:
		power_last_digit = digit
		overlay.queue_redraw()
	if not shot_clock.expired(now):
		return false
	shot_clock.pause(now)
	var shooter := rules.current
	var on_break := rules.is_break
	var unplaced := st == St.PLACE or (st in [St.BOT, St.REMOTE] and place_zone != GameRules.Zone.NONE)
	if st == St.BOT:
		bot_gen += 1  # Geç kalan plan, sıradaki vuruşa yazılamaz.
		if bot_task >= 0:
			power_retired_tasks.append(bot_task)
			bot_task = -1
		bot_out = {}
		power_bot_wait.clear()
	if unplaced:
		sim.pos[0] = power_place_anchor
	_end_drag()
	cue_grab = false
	spin_drag = false
	tip = Vector2.ZERO
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	shot_first = -1
	shot_rail = false
	shot_dir = Vector2.ZERO
	shot_call = -1
	shot_pocket8 = -1
	shot_pots.clear()
	shot_snap = {}
	rules.begin_shot(sim)
	var raw := _net_sim_state() if _net_power() else {}
	var res := rules.judge(sim, {"clock_foul": true, "first": -1, "rail": false, "pots": []})
	res["clock_foul"] = true
	if not _snooker():
		res["reason"] = "Vuruş süresi doldu"
		if on_break:
			# Herhangi bir top hareket etmedi: rakip açılışı yapar; istaka açılış gücünde kalır.
			rules.is_break = true
			res["zone"] = rules.break_zone()
	elif unplaced and int(res.get("zone", GameRules.Zone.NONE)) == GameRules.Zone.NONE:
		res["zone"] = place_zone   # D'de yerleştirme henüz tamamlanmadı.
	rules.apply(sim, res)
	if _net_power():
		net.send_result(_net_state({"q": net_seq, "res": res, "raw": raw,
			"shooter": shooter, "pe": power_epoch, "pt": power_turn}))
		print("NET_POWER_TIMEOUT q=%d turn=%d shooter=%d hash=%d" % [net_seq, power_turn, shooter, _net_hash()])
	_after_result(res, shooter)
	return true


func _process(dt: float) -> void:
	snd_budget = 5
	for i in range(power_retired_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(power_retired_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(power_retired_tasks[i])
			power_retired_tasks.remove_at(i)
	var now_power := Time.get_ticks_usec()
	_power_tick(now_power)
	if _net_power() and my_seat == 1 and _power_display():
		var digit := _power_display_seconds(now_power)
		if digit != power_last_digit:
			power_last_digit = digit
			overlay.queue_redraw()
	if pad_k > 1.0:
		_update_region()
	if toast_t > 0.0:
		toast_t -= dt
		overlay.queue_redraw()
	if stroke_t > 0.0:
		stroke_t -= dt
		overlay.queue_redraw()
	if view != null and view.is_animating():
		overlay.queue_redraw()   # yakınlaşma/titreşim: ekrana izdüşen çizimler kamerayla gitsin
	_card_tick(dt)   # TV kartları + HUD frame saati
	match st:
		St.ROLLING:
			sim_acc += minf(dt, 0.05)
			while sim_acc >= PoolSim.DT:
				sim_acc -= PoolSim.DT
				sim.step()
				_handle_events()
				if not sim.moving:
					break
			for i in sim.N:
				if sim.on_table[i]:
					_sync_ball(i)
			queue_redraw()
			overlay.queue_redraw()
			if not sim.moving:
				_end_shot()
		St.AIM:
			# nişan değişip hedef topun cebi çerçeveden çıkarsa kamera gerektiği kadar uzaklaşır
			if aim_framed and view != null and _human_turn() and not aim_info.is_empty():
				for p in _aim_points():
					view.ensure_visible(p, 0.1)
		St.BOT:
			_bot_process(dt)
		St.REMOTE:
			if remote_seen:
				# rakibin ıstakası 10 Hz gelir; arası yumuşatılır
				var k := minf(1.0, dt * 12.0)
				aim_dir = aim_dir.slerp(remote_aim, k).normalized()
				power = lerpf(power, remote_power, k)
				_update_aim()
				overlay.queue_redraw()
	if mode == "net" and my_seat == 1:
		_net_pump(dt)
	if net_test_act != "" and mode == "net" and st == St.BOT and net_seq >= int(net_test_act.get_slice(":", 1)):
		var act := net_test_act.get_slice(":", 0)   # test (--net-act=concede:N | leave:N)
		net_test_act = ""
		print("NET_ACT ", act)
		if act == "concede":
			_net_concede()
		else:
			_net_to_menu("test")


func _handle_events() -> void:
	for e in sim.events:
		var t: int = e[0]
		if t == PoolSim.EV_BALL:
			var a: int = e[1]
			var b: int = e[2]
			if shot_first == -1 and (a == 0 or b == 0):
				shot_first = b if a == 0 else a
			_play("clack", clampf(float(e[3]) / 2.2, 0.03, 1.0), rng.randf_range(0.92, 1.1))
		elif t == PoolSim.EV_RAIL:
			if shot_first != -1:
				shot_rail = true
			_play("rail", clampf(float(e[3]) / 3.0, 0.03, 0.9), rng.randf_range(0.9, 1.1))
		elif t == PoolSim.EV_POCKET:
			var i: int = e[1]
			shot_pots.append(i)
			if i == 8:
				shot_pocket8 = int(e[2])
			_pocket_anim(i, e[2])
			_play("pocket", 0.9, rng.randf_range(0.95, 1.05))
	sim.events.clear()


func _pocket_anim(i: int, k: int) -> void:
	if view != null:
		view.pocket_anim(i, k, sim.pockets[k])
		return
	var s := sprites[i]
	var pk := sim.pockets[k]
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "position", w2s(Vector2(pk.x, pk.y)), 0.16)
	tw.tween_property(s, "scale", s.scale * 0.55, 0.2)
	tw.tween_property(s, "modulate", Color(0.4, 0.4, 0.4, 0.0), 0.22)
	tw.chain().tween_callback(func() -> void:
		s.visible = false
		tweens[i] = null)
	tweens[i] = tw


func _end_shot() -> void:
	if mode == "practice":
		if not sim.on_table[0]:
			rules.apply(sim, {"respot": []})
			_show_toast("Beyaz düştü — yerleştir")
			_start_turn(rules.break_zone(), true)
		else:
			if _all_balls().is_empty():
				_show_toast("Masa temiz! R ile yeniden diz")
			_start_turn(GameRules.Zone.NONE)
		return
	if mode == "net" and my_seat == 1:
		st = St.WAIT   # misafir: kural sonucu ve son konumlar ev sahibinden gelir (_net_pump)
		net_lag = 0.0
		return
	var shooter := rules.current
	for b in shot_pots:
		if b != 0:
			stat_pots[shooter] += 1
	var raw := _net_sim_state() if mode == "net" else {}
	var res := rules.judge(sim, {"first": shot_first, "rail": shot_rail, "pots": shot_pots, "dir": shot_dir, "call": shot_call, "pocket8": shot_pocket8})
	rules.apply(sim, res)
	if mode == "net":
		var d := _net_state({"q": net_seq, "res": res, "raw": raw, "shooter": shooter})
		if _net_power():
			d.merge({"pe": power_epoch, "pt": power_turn, "pots": shot_pots.duplicate()})
		net.send_result(d)
		print("NET_RESULT q=%d hash=%d %s" % [net_seq, _net_hash(), _state_str()])
	_after_result(res, shooter)


## Kural sonucu masaya işlendikten sonra: bildirimler, bitiş ya da sıradaki oyuncu (çevrimiçi misafir de buradan geçer)
func _after_result(res: Dictionary, shooter: int) -> void:
	if mode != "practice":
		_stat_result(res, shooter)   # istatistik toplama
	for b in res["respot"]:
		_sync_ball(b)
	if not _snooker() and (res["respot"] as Array).has(8):
		_show_toast("8 açılışta düştü — yerine kondu")
	var open_msg := ""
	if not _snooker() and mode != "practice" and (rules as EightBall).groups[0] == 0 and (rules as EightBall).groups[1] == 0:
		var added := false
		for b in shot_pots:
			if b == 0 or b == 8:
				continue
			added = true
			if EightBall.group_of(b) == 1:
				open_solids.append(b)
			else:
				open_spots.append(b)
		if added:
			print("OPEN_POTS solids=%s spots=%s" % [str(open_solids), str(open_spots)])
			var kinds: Array[String] = []
			if not open_solids.is_empty():
				kinds.append("%d düz" % open_solids.size())
			if not open_spots.is_empty():
				kinds.append("%d çizgili" % open_spots.size())
			open_msg = "Açılışta giren: %s — masa açık" % ", ".join(kinds)
	elif not _snooker():
		open_solids.clear()
		open_spots.clear()
	var w: int = res["winner"]
	if autoplay:
		auto_shots += 1
		print("SHOT %d p=%d first=%d pots=%s foul=%s cont=%s %s" % [auto_shots, shooter,
				shot_first, str(shot_pots), str(res["foul"]), str(res["cont"]), _state_str()])
	if w >= 0:
		_finish(w, res["reason"])
		return
	var zone: int = res["zone"]
	if _snooker() and res["foul"] and not (res.get("options", []) as Array).is_empty():
		var t := "Faul — %d puan %s · %s" % [res["penalty"], players[rules.current].split(" ")[0], res["reason"]]
		if res.get("miss", false):
			t += " · MISS"
		if str(res.get("warn", "")) != "":
			t += " · " + str(res["warn"])
		_show_toast(t)
		_sync_all()
		_foul_decision(res, zone)
		return
	if _snooker():
		if res["foul"]:
			_show_toast("Faul — %d puan %s · %s" % [res["penalty"], players[rules.current].split(" ")[0], res["reason"]])
		elif str(res["reason"]) != "":
			_show_toast(res["reason"])
		elif not res["cont"]:
			_show_toast("Sıra: " + _cur_name())
	elif res["foul"]:
		_show_toast("Faul: %s — %s top elde" % [res["reason"], _cur_name()])
	elif int(res["assigned"]) != 0:
		_show_toast("%s: %s" % [players[0], EightBall.group_name((rules as EightBall).groups[0])])
	elif open_msg != "" and res["cont"]:
		_show_toast(open_msg)
	elif not res["cont"]:
		_show_toast("Sıra: " + _cur_name())
	_sync_all()
	_start_turn(zone, bool(res.get("clock_foul", false)) and rules.is_break)


## Snooker faulü: sıra kendisine geçen oyuncu seçer — kendisi oynar / rakibe tekrar oynatır / (miss) toplar geri, rakip yeniden.
func _foul_decision(res: Dictionary, zone: int) -> void:
	foul_pend = {"offender": int(res["offender"]), "options": (res["options"] as Array).duplicate(), "zone": zone,
			"miss": bool(res.get("miss", false)), "free_ball": bool(res.get("free_ball", false))}
	var decider := rules.current
	var human := false
	if mode == "net":
		if decider != my_seat:
			st = St.WAIT   # karar rakipte: ev sahibi sonucu yollar / misafir komutu gelir
			overlay.queue_redraw()
			return
		human = not net_auto
	elif mode == "local":
		human = not autoplay
	elif mode == "bot":
		human = _human_turn() and not autoplay
	if human:
		st = St.CHOICE
		snd_budget = maxi(snd_budget, 1)
		_play("turn", 0.45, 1.0)
		overlay.queue_redraw()
		return
	var opt := bot.after_foul_choice(sim, rules.targets(sim), foul_pend["options"])
	_choose(opt)


## Seçimi uygula (misafir ise ev sahibine yollar)
func _choose(opt: String) -> void:
	if foul_pend.is_empty():
		return
	if mode == "net" and my_seat == 1:
		st = St.WAIT
		if net.connected():
			if _net_power():
				net.c_cmd.rpc_id(1, "pchoice:%d:%d:%s" % [power_epoch, power_turn, opt])
			else:
				net.c_cmd.rpc_id(1, "choice:" + opt)
		overlay.queue_redraw()
		return
	_apply_choice(opt)


## Otoriter taraf (çevrimdışı ya da ev sahibi): kural durumunu ve masayı değiştir, çevrimiçinde sonucu yolla
func _apply_choice(opt: String) -> void:
	if foul_pend.is_empty() or not (foul_pend["options"] as Array).has(opt):
		opt = "play"
	var off: int = foul_pend["offender"]
	var zone: int = foul_pend["zone"]
	(rules as Snooker).choose(opt, off)
	if opt == "replace" and not shot_snap.is_empty():
		_net_set_sim(shot_snap)
		zone = GameRules.Zone.NONE
	if mode == "net" and my_seat == 0:
		var d := _net_state({"q": net_seq, "choice": opt, "zone": zone, "shooter": off})
		if _net_power():
			d.merge({"pe": power_epoch, "pt": power_turn})
		net.send_result(d)
		print("NET_CHOICE q=%d %s hash=%d" % [net_seq, opt, _net_hash()])
	_after_choice(opt, zone)


func _after_choice(opt: String, zone: int) -> void:
	var off: int = foul_pend.get("offender", 1 - rules.current)
	var fb: bool = foul_pend.get("free_ball", false)
	foul_pend = {}
	if autoplay:
		print("CHOICE %s off=%d %s" % [opt, off, _state_str()])
	match opt:
		"again":
			_show_toast("%s tekrar oynayacak" % players[off].split(" ")[0])
		"replace":
			_show_toast("Toplar yerine — %s yeniden oynayacak" % players[off].split(" ")[0])
		_:
			if fb and (rules as Snooker).free_ball:
				_show_toast("Serbest top — istediğin topu top-on gibi oynayabilirsin")
	_sync_all()
	_start_turn(zone)


func _net_set_sim(d: Dictionary) -> void:
	sim.pos.assign(d["pos"])
	sim.vel.assign(d["vel"])
	sim.spin.assign(d["spin"])
	sim.on_table.assign(d["on"])
	sim.moving = false


func _draw_choice(o: Node2D) -> void:
	var opts: Array = foul_pend.get("options", [])
	var off: int = foul_pend.get("offender", 0)
	var oname: String = players[off].split(" ")[0]
	var h := 96.0 + opts.size() * 44.0 + (22.0 if foul_pend.get("free_ball", false) else 0.0)
	var r := Rect2(300, 150, 360, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.098, 0.067, 0.96)
	sb.set_corner_radius_all(14)
	sb.border_color = Color("6b4a22")
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 14
	o.draw_style_box(sb, r)
	var title := "Faul + Miss" if foul_pend.get("miss", false) else "Faul"
	o.draw_string(font_b, Vector2(r.position.x, r.position.y + 34), title, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22, GOLD)
	var y := r.position.y + 56
	if foul_pend.get("free_ball", false):
		o.draw_string(font, Vector2(r.position.x, y + 4), "Serbest top hakkın var (ben oynarım)", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(CREAM, 0.8))
		y += 22.0
	var names := {"play": "Ben oynarım", "again": "%s tekrar oynasın" % oname, "replace": "Toplar yerine, %s yeniden" % oname}
	for i in opts.size():
		var id: String = opts[i]
		_btn(o, Rect2(r.position.x + 30, y + 8, r.size.x - 60, 36), names.get(id, id), "ch_" + id, false, 15, i == 0)
		y += 44.0


func _state_str() -> String:
	if _snooker():
		var sn := rules as Snooker
		return "score=%d-%d want=%d brk=%d" % [sn.scores[0], sn.scores[1], sn.want, sn.brk]
	return "groups=" + str((rules as EightBall).groups)


func _finish(w: int, why: String) -> void:
	if mode != "practice":
		if _snooker():
			mstats.set_scores((rules as Snooker).scores[0], (rules as Snooker).scores[1])
		mstats.end_frame()   # istatistik: frame'i kapat, maç toplamına ekle
		if autoplay:
			print("STATS ", mstats.line(0))
	if autoplay:
		auto_games += 1
		print("GAME_OVER winner=%d reason=%s shots=%d %s" % [w, why, auto_shots, _state_str()])
		auto_shots = 0
		if auto_games >= 3:
			print("SELFPLAY_DONE")
			get_tree().quit()
		else:
			_new_game("bot")
		return
	st = St.OVER
	net_pop = false
	var match_done := false
	if mode != "practice":
		match_wins[w] += 1
		if match_wins[w] >= match_n:
			match_over = true
			match_done = match_n > 1
			_record_result(w)
		stats_tab = 1 if match_done else 0   # maç bittiyse varsayılan sekme "Maç"
	if mode == "net":
		print("NET_OVER seat=%d winner=%d why=%s shots=%d hash=%d drift=%d mw=%d-%d %s" % [my_seat, w, why, net_seq, _net_hash(), net_drift,
				match_wins[0], match_wins[1], _state_str()])
		if net_games > 0:
			_net_test_next.call_deferred()
	if match_done:
		var me := my_seat if mode == "net" else 0
		winner_text = "Maçı kazandın!" if mode != "local" and w == me else "Maçı " + players[w].split(" ")[0] + " kazandı"
	elif mode == "net":
		winner_text = "Kazandın!" if w == my_seat else players[w] + " kazandı"
	elif mode == "bot":
		winner_text = "Kazandın!" if w == 0 else "Bot kazandı"
	else:
		winner_text = players[w] + " kazandı!"
	if _snooker():
		var sn := rules as Snooker
		winner_text += "\n%d – %d" % [sn.scores[0], sn.scores[1]]
		if why != "":
			winner_text += "  (" + why + ")"
	elif why != "":
		winner_text += "\n(" + why + ")"
	if view != null:
		view.reset_zoom()
	_sync_all()


## Rakibe karşı maç rekoru (user://rekor.cfg). Bot: zorluğa göre; arkadaş: adına göre (Steam adı / oyuncu adı). Aynı PC 2 kişi tutulmaz.
func _record_key() -> String:
	if mode == "bot":
		if power_seconds > 0:
			return "Power %s %d sn Bot %s" % ["Snooker" if _snooker() else "8 Top", power_seconds, skill_names[skill_i]]
		return "Bot " + skill_names[skill_i]
	if mode == "net":
		return players[1 - my_seat]
	return ""


func _record_get() -> Array:
	var k := _record_key()
	if k == "":
		return []
	var cf := ConfigFile.new()
	cf.load(records_config_path)
	return cf.get_value("rakip", k.replace("/", "_"), [0, 0])


func _record_result(w: int) -> void:
	var k := _record_key()
	if k == "" or autoplay or net_games > 0:
		return
	var cf := ConfigFile.new()
	cf.load(records_config_path)
	var r: Array = cf.get_value("rakip", k.replace("/", "_"), [0, 0])
	var me := my_seat if mode == "net" else 0
	r[0 if w == me else 1] += 1
	cf.set_value("rakip", k.replace("/", "_"), r)
	cf.save(records_config_path)


func _show_toast(t: String) -> void:
	toast = t
	toast_t = 2.6
	overlay.queue_redraw()


# ================================================================ bot

func _bot_begin(ball_in_hand: bool, is_break: bool) -> void:
	st = St.BOT
	bot_phase = 0
	bot_t = 0.0
	bot_out = {}
	bot_from = aim_dir
	power_bot_wait.clear()
	if power_seconds > 0 and not power_retired_tasks.is_empty():
		# Çok yavaş kalan önceki plan varken yeni paralel planları üst üste yığma.
		power_bot_wait.assign([ball_in_hand, is_break])
		return
	if is_break and not _snooker():
		var p := Vector2(-HX * 0.5, rng.randf_range(-0.12, 0.12))
		sim.pos[0] = p
		_sync_ball(0)
		var d := (Vector2(HX * 0.5, rng.randf_range(-0.004, 0.004)) - p).normalized()
		bot_out = {"dir": d, "speed": lerpf(8.6, 8.8, bot.skill) + rng.randf_range(-0.3, 0.3), "side": 0.0, "vert": 0.15, "place": Vector2.INF}
		bot_task = -1
		return
	var snap := sim.clone()
	var tg := rules.targets(sim)
	var sd := rng.randi()
	var gen := bot_gen
	var ctx := {"want": (rules as Snooker).want} if _snooker() else {}
	var planner := bot
	if power_seconds > 0:
		planner = PoolBot.new()
		planner.skill = bot.skill
		planner.level = bot.level
		planner.parallel = bot.parallel
	bot_task = WorkerThreadPool.add_task(func() -> void:
		var res := planner.plan(snap, tg, ball_in_hand, sd, ctx)
		if gen == bot_gen:
			bot_out = res)


func _bot_process(dt: float) -> void:
	if not power_bot_wait.is_empty():
		if not power_retired_tasks.is_empty():
			return
		_bot_begin(power_bot_wait[0], power_bot_wait[1])
	bot_t += dt
	overlay.queue_redraw()
	if bot_phase == 0:
		if bot_task != -1:
			if not WorkerThreadPool.is_task_completed(bot_task):
				return
			WorkerThreadPool.wait_for_task_completion(bot_task)
			bot_task = -1
		if bot_t < 0.7 or bot_out.is_empty():
			return
		var pl: Vector2 = bot_out.get("place", Vector2.INF)
		if pl != Vector2.INF:
			sim.pos[0] = pl
			_sync_ball(0)
			queue_redraw()
		bot_from = aim_dir
		bot_phase = 1
		bot_t = 0.0
		if _eight_only():
			call_pocket = int(bot_out.get("call", -1))
			if call_pocket < 0:
				call_pocket = EightBall.auto_call(sim, sim.pos[0])
	elif bot_phase == 1:
		var k := clampf(bot_t / 0.6, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		var target: Vector2 = bot_out["dir"]
		aim_dir = bot_from.slerp(target, k).normalized()
		_update_aim()
		if bot_t >= 0.75:
			bot_phase = 2
			bot_t = 0.0
			var spd: float = bot_out["speed"]
			bot_power = _speed_to_pw(spd)
	elif bot_phase == 2:
		power = bot_power * clampf(bot_t / 0.45, 0.0, 1.0)
		if bot_t >= 0.6:
			var t := Vector2(float(bot_out["side"]) * 2.0, -float(bot_out["vert"]) * 2.0)
			_shoot(bot_out["dir"], bot_power, t)


# ================================================================ giriş

func _input(e: InputEvent) -> void:
	if profile_open and e is InputEventKey:
		var key := e as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			_close_player_form(false)
			get_viewport().set_input_as_handled()
		return  # LineEdit işlesin; W/A/S/D, Tab istatistiği ve masa kısayolları çalışmasın.
	if e is InputEventKey and (e as InputEventKey).keycode == KEY_TAB:
		# Tab basılı tutulunca istatistik katmanı (bırakınca kapanır)
		if not (e as InputEventKey).echo and not ip_edit.has_focus():
			stats_show = (e as InputEventKey).pressed
			overlay.queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion:
		mouse = get_global_mouse_position()
		if win_drag != 0:
			_win_drag_move()
			return
		if not dragging:
			var ed := _edge_at(mouse)
			if ed == Vector2i.ZERO and (cue_grab or _on_cue(mouse)):
				Input.set_default_cursor_shape(Input.CURSOR_DRAG if cue_grab else Input.CURSOR_POINTING_HAND)
			else:
				_edge_cursor(ed)
		_on_motion(e as InputEventMouseMotion)
		overlay.queue_redraw()
	elif e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		mouse = get_global_mouse_position()
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if mb.double_click and _in_hud(mouse) and _edge_at(mouse) == Vector2i.ZERO and _hud_empty(mouse):
					var mx := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED
					if seffaf and not mx:
						_set_pad(1.0)   # büyütülmüş pencerede şeffaf pay yok
					DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mx else DisplayServer.WINDOW_MODE_MAXIMIZED)
					if seffaf and mx:
						_set_pad(SEFFAF_K)
					return
				if _win_drag_begin():
					return
				_on_click()
			else:
				if win_drag != 0:
					win_drag = 0
					return
				_on_release()
		elif (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and mb.pressed:
			if view != null and not dragging and st != St.MENU and not _in_hud(mouse):
				var f := mb.factor if mb.factor > 0.0 else 1.0
				view.zoom_at(mouse, f if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -f)
				aim_framed = false
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			if view != null:
				view.reset_zoom()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			# Yahoo tarzı: sağ tuş basılı tut + geri çek = güç, bırak = vur. Sol tuşla güç dolarken sağ tık = iptal.
			if mb.pressed:
				if mouse.distance_to(SPIN_C) < SPIN_R + 4:
					tip = Vector2.ZERO
				elif dragging:
					_end_drag()
				elif st == St.AIM and _human_turn() and not net_pop and not _in_hud(mouse):
					cue_grab = false
					_begin_pull(2)
			elif dragging and drag_btn == 2:
				_release_pull()
		overlay.queue_redraw()
	elif e is InputEventKey and e.pressed:
		_on_key(e as InputEventKey)
		overlay.queue_redraw()


func _on_motion(e: InputEventMouseMotion) -> void:
	if spin_drag:
		_set_tip()
		return
	if not _human_turn() or net_pop:
		return
	if st == St.PLACE:
		sim.pos[0] = rules.clamp_place(sim, s2w(mouse), place_zone)
		_sync_ball(0)
		queue_redraw()
	elif st == St.AIM:
		if cue_grab:
			# ıstakayı tutup çevir: ıstaka fareden beyaza bakar (Shift: ince)
			if Input.is_key_pressed(KEY_SHIFT):
				aim_dir = aim_dir.rotated(e.relative.x * 0.0008)
			else:
				var dv := sim.pos[0] - s2w(mouse)
				if dv.length() > 0.02:
					aim_dir = dv.normalized()
			_update_aim()
		elif dragging:
			pull_acc -= e.relative.dot(aim_dir)   # fare kilitli: pencere kenarı engel değil
			power = clampf(pull_acc / 280.0, 0.0, 1.0)   # tam güç için 280 px geri çekiş (eskiden 170: çok hızlı doluyordu)
		elif Input.is_key_pressed(KEY_SHIFT):
			aim_dir = aim_dir.rotated(e.relative.x * 0.0008)
			_update_aim()
		else:
			# Fare hedefi gösterir; uzaktayken açı fareyi birebir izler (uzak = doğal olarak ince ayar).
			# Beyaz topa çok yakınken mutlak izleme savrulur: o zaman fare hareketi AIM_NEAR yarıçapındaymış gibi göreli döndürür.
			# Yakında açı farkının yalnız bir kısmı uygulanır (k küçük) → yavaş döner; uzaklaştıkça k → 1, fare birebir izlenir.
			# Geçiş sürekli olduğu için 15 cm sınırında sıçrama olmaz.
			var d := s2w(mouse) - sim.pos[0]
			if d.length() > 0.01:
				var k := smoothstep(0.0, 1.0, d.length() / AIM_NEAR) * 0.85 + 0.15
				if d.length() >= AIM_NEAR:
					k = 1.0
				# İnce kesim: nişandaki küçük değişiklik hedef topun yönünü çok oynatır (1 px ≈ onlarca derece) →
				# fare kendiliğinden hassaslaşır (Shift gibi); kesim kalınlaştıkça normale döner.
				if int(aim_info.get("hit", -1)) >= 1:
					var cut: float = aim_info["cut"]
					if cut < 0.35:
						k *= lerpf(0.2, 1.0, cut / 0.35)
				aim_dir = aim_dir.slerp(d.normalized(), k).normalized()
				_update_aim()


func _on_click() -> void:
	if ip_edit.has_focus() and not ip_edit.get_global_rect().has_point(mouse):
		ip_edit.release_focus()
	for b in buttons:
		if (b[0] as Rect2).has_point(mouse):
			_button(b[1])
			return
	if st == St.MENU or st == St.OVER or net_pop or not _human_turn():
		return
	if _power_tick(Time.get_ticks_usec()):
		return
	if mouse.distance_to(SPIN_C) < SPIN_R + 4:
		spin_drag = true
		_set_tip()
		return
	if st == St.PLACE:
		if sim.is_free(sim.pos[0], 0) and rules.in_zone(sim, sim.pos[0], place_zone):
			st = St.AIM
			_aim_at_nearest()
			_update_aim()
			if view != null and _snooker() and auto_zoom:
				_aim_zoom()
	elif st == St.AIM and not dragging and _eight_only() and _pick_call(mouse):
		overlay.queue_redraw()
	elif st == St.AIM:
		if dragging:
			_end_drag()   # sağ tuşla güç dolarken sol tık = iptal
		elif _on_cue(mouse):
			cue_grab = true
			Input.set_default_cursor_shape(Input.CURSOR_DRAG)
		else:
			_begin_pull(1)


func _begin_pull(btn: int) -> void:
	dragging = true
	drag_btn = btn
	drag_start = mouse
	power = 0.0
	pull_acc = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _release_pull() -> void:
	var pw := power
	_end_drag()
	if pw > 0.02 and _eight_only() and call_pocket < 0 and _human_turn():
		_show_toast("Önce siyah için cebi seç")
		overlay.queue_redraw()
		return
	if pw > 0.02:
		_shoot(aim_dir, pw, tip)


## Fare ekranda ıstakanın üstünde mi (nişan sırasında, güç dolmuyorken)
func _on_cue(p: Vector2) -> bool:
	if st != St.AIM or dragging or not _human_turn() or _in_hud(p):
		return false
	var c := w2s(sim.pos[0])
	var a := w2s(sim.pos[0] - aim_dir * (R + 0.01))
	var b := w2s(sim.pos[0] - aim_dir * (R + 1.2))
	if c.distance_to(p) < _rpx() * 1.6:
		return false   # topun kendisi: ıstaka değil
	if view != null:
		# ekranda çizilen gerçek ıstaka (6° eğik: uca doğru düz çizgiden kayar) + rahat tutma payı
		var ol := view.cue_outline()
		if ol.size() > 2:
			if Geometry2D.is_point_in_polygon(p, ol):
				return true
			for i in ol.size():
				var q := Geometry2D.get_closest_point_to_segment(p, ol[i], ol[(i + 1) % ol.size()])
				if p.distance_to(q) < 10.0:
					return true
			return false
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < 10.0


func _on_release() -> void:
	spin_drag = false
	if cue_grab:
		cue_grab = false
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _on_cue(mouse) else Input.CURSOR_ARROW)
		return
	if st == St.AIM and dragging and drag_btn == 1:
		_release_pull()


func _on_key(k: InputEventKey) -> void:
	if ip_edit.has_focus() and k.keycode != KEY_ESCAPE:
		if k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
			_net_button("net_join_ip")
		return
	match k.keycode:
		KEY_ESCAPE:
			if dragging:
				_end_drag()
			elif mode == "net" and st != St.MENU and st != St.OVER:
				net_pop = not net_pop
			elif st == St.MENU and net_panel and net_friends:
				net_friends = false
			elif st == St.MENU and net_panel:
				_net_button("net_back")
			elif st == St.MENU:
				_resume()
			else:
				_open_menu()
		KEY_C:
			if st in [St.AIM, St.PLACE] and _human_turn() and not dragging and not net_pop:
				_select_cue(CueStyles.next_id(cue_style))
				_show_toast("Istaka: " + str(CueStyles.LABELS[cue_style]))
		KEY_T:
			_toggle_top()
		KEY_Z:
			if view != null:
				view.reset_zoom()
		KEY_Y:
			auto_zoom = not auto_zoom
			_save_prefs()
			_show_toast("Nişan yakınlaştırması: " + ("açık" if auto_zoom else "kapalı"))
		KEY_R:
			if mode == "practice" and st != St.MENU:
				_new_game("practice")
		KEY_U:
			_practice_retry()
		KEY_LEFT, KEY_RIGHT:
			if st == St.AIM and _human_turn():
				var a := 0.0004 if k.shift_pressed else 0.002
				aim_dir = aim_dir.rotated(-a if k.keycode == KEY_LEFT else a)
				_update_aim()
		KEY_W, KEY_S, KEY_A, KEY_D:
			var dv := {KEY_W: Vector2.UP, KEY_S: Vector2.DOWN, KEY_A: Vector2.LEFT, KEY_D: Vector2.RIGHT}
			tip = (tip + (dv[k.keycode] as Vector2) * 0.2).limit_length(1.0)


func _exit_tree() -> void:
	bot_gen += 1
	if bot_task >= 0:
		WorkerThreadPool.wait_for_task_completion(bot_task)
		bot_task = -1
	for task in power_retired_tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	power_retired_tasks.clear()
	for path in test_config_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and net != null and net.mode != "":
		net.leave()
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			_end_drag()


func _end_drag() -> void:
	if dragging and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().warp_mouse(get_viewport().canvas_transform * drag_start)
	dragging = false
	drag_btn = 0
	power = 0.0


func _set_tip() -> void:
	tip = ((mouse - SPIN_C) / (SPIN_R * 0.8)).limit_length(1.0)


func _toggle_top() -> void:
	on_top = not on_top
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, on_top)
	_show_toast("Hep üstte: " + ("açık" if on_top else "kapalı"))


func _button(id: String) -> void:
	if id.begins_with("cue_style:"):
		var pick := id.trim_prefix("cue_style:")
		if pick in CueStyles.IDS:
			_select_cue(pick)
		return
	if id.begins_with("net_") or (mode == "net" and id in ["menu", "again"]):
		_net_button(id)
		overlay.queue_redraw()
		return
	match id:
		"profile_open":
			_open_player_form()
		"profile_cancel":
			_close_player_form(false)
		"profile_save":
			_close_player_form(true)
		"menu":
			_open_menu()
		"practice_retry":
			_practice_retry()
		"resume":
			_resume()
		"pin":
			_toggle_top()
		"bot":
			match_over = true
			_new_game("bot")
		"local":
			match_over = true
			_new_game("local")
		"practice":
			match_over = true
			_new_game("practice")
		"m1", "m2", "m3", "m4":
			match_n = int(id.substr(1))
			_save_prefs()
		"again":
			_new_game(mode)
		"ch_play", "ch_again", "ch_replace":
			if st == St.CHOICE:
				_choose(id.substr(3))
		"stab0", "stab1":
			stats_tab = int(id.substr(4))
		"win_min":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		"win_close":
			if net.mode != "":
				net.leave()   # rakip hemen "ayrıldı" görsün (zaman aşımını beklemesin)
			get_tree().quit()
		"s0", "s1", "s2", "s3":
			skill_i = int(id.substr(1))
		"g_pool", "g_snooker":
			game_id = id.substr(2)
			_save_prefs()
		"power_off", "power_on", "power_5", "power_10", "power_15":
			power_pref = id != "power_off"
			if id in ["power_5", "power_10", "power_15"]:
				power_seconds_pref = int(id.substr(6))
			_save_prefs()
		"g_tavla":
			if net.mode == "":
				_go_tavla()
				return
		"seffaf":
			seffaf = not seffaf
			_save_prefs()
			_apply_seffaf()
		"guide":
			guide_lvl = (guide_lvl + 1) % 3
			_save_prefs()
		"r6", "r10", "r15":
			reds_n = int(id.substr(1))
			_save_prefs()
	overlay.queue_redraw()


func _open_menu() -> void:
	if st == St.MENU:
		return
	var now := Time.get_ticks_usec()
	_power_tick(now)
	shot_clock.pause(now)
	menu_from = st if st != St.OVER else -1
	menu_game_from = game_id
	dragging = false
	cue_grab = false
	power = 0.0
	st = St.MENU


func _resume() -> void:
	if menu_from >= 0 and mode != "":
		if not menu_game_from.is_empty():
			game_id = menu_game_from
		st = menu_from as St
		menu_from = -1
		menu_game_from = ""
		if _power_can_run():
			shot_clock.resume(Time.get_ticks_usec())


func _update_aim() -> void:
	aim_info = sim.aim_trace(sim.pos[0], aim_dir)


# ================================================================ ses (kodla üretilir, dosya yok)

func _make_sounds() -> void:
	var nr := RandomNumberGenerator.new()
	nr.seed = 11
	snd["clack"] = _synth(0.09, func(t: float) -> float:
		return (sin(TAU * 3150.0 * t) * 0.5 + sin(TAU * 4650.0 * t + 1.0) * 0.3 + sin(TAU * 2050.0 * t) * 0.3) * exp(-t * 85.0) \
			+ nr.randf_range(-1, 1) * exp(-t * 700.0) * 0.45)
	snd["rail"] = _synth(0.16, func(t: float) -> float:
		return (sin(TAU * 118.0 * t) * 0.8 + sin(TAU * 236.0 * t) * 0.3) * exp(-t * 32.0) + nr.randf_range(-1, 1) * exp(-t * 120.0) * 0.2)
	snd["cue"] = _synth(0.08, func(t: float) -> float:
		return sin(TAU * 1750.0 * t) * exp(-t * 150.0) * 0.4 + sin(TAU * 880.0 * t) * exp(-t * 80.0) * 0.45 \
			+ nr.randf_range(-1, 1) * exp(-t * 900.0) * 0.5)
	snd["pocket"] = _synth(0.42, func(t: float) -> float:
		var s := 0.0
		for c in [[0.0, 1500.0], [0.04, 1250.0], [0.075, 1050.0]]:
			var tt: float = t - float(c[0])
			if tt >= 0.0:
				s += sin(TAU * float(c[1]) * tt) * exp(-tt * 140.0) * 0.35
		var t2 := t - 0.1
		if t2 >= 0.0:
			s += sin(TAU * 92.0 * t2) * exp(-t2 * 18.0) * 0.85 + sin(TAU * 170.0 * t2) * exp(-t2 * 35.0) * 0.35
		return s)
	# gerçek kayıtlar (CC0, CREDITS.md) varsa sentezin yerine geçer; her tür birkaç varyasyon
	var real := {"clack": ["ball_collide_ball_%d", 6], "rail": ["ball_collide_wall_%d", 3],
			"cue": ["ball_shoot_%d", 4], "pocket": ["ball_dropped_in_hole", 0], "turn": ["player_turn", 0]}
	for key in real:
		var pat: String = real[key][0]
		var n: int = real[key][1]
		var arr: Array = []
		for k in (range(1, n + 1) if n > 0 else [0]):
			var path := "res://sfx/%s.wav" % (pat % k if n > 0 else pat)
			if ResourceLoader.exists(path):
				arr.append(load(path))
		if not arr.is_empty():
			snd[key] = arr
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players_audio.append(p)


func _synth(dur: float, f: Callable) -> AudioStreamWAV:
	var rate := 44100
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v: float = f.call(float(i) / rate)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func _play(sname: String, vol: float, pitch: float) -> void:
	if snd_budget <= 0 or vol < 0.02:
		return
	snd_budget -= 1
	var p := players_audio[snd_i]
	snd_i = (snd_i + 1) % players_audio.size()
	if not snd.has(sname):
		return
	var s: Variant = snd[sname]
	if s is Array:
		s = (s as Array).pick_random()
		vol *= 0.6   # kayıtlar tam seviyeye normalize edilmiş
	p.stream = s
	if _snooker() and (sname == "clack" or sname == "rail" or sname == "pocket"):
		pitch *= 1.05   # küçük top: biraz tiz, biraz kısık
		vol *= 0.85
	p.volume_db = linear_to_db(vol) - 3.0
	p.pitch_scale = pitch
	p.play()


# ================================================================ çizim: masa

func _draw() -> void:
	if view != null:
		return
	if table_tex != null:
		draw_texture_rect(table_tex, Rect2(Vector2.ZERO, VIEW), false)
	else:
		_draw_table_fallback()
	# top gölgeleri (lamba sol üstte → gölge sağ alta)
	var rp := _rpx()
	for i in sim.N:
		if sim.on_table[i]:
			var b := w2s(sim.pos[i])
			var c := b + Vector2(rp * 0.35, rp * 0.5)
			draw_texture_rect(shadow_tex, Rect2(c - Vector2(rp * 1.45, rp * 1.35), Vector2(rp * 2.9, rp * 2.7)), false, Color(1, 1, 1, 0.75))
			draw_texture_rect(shadow_tex, Rect2(b + Vector2(rp * 0.1, rp * 0.15) - Vector2(rp, rp) * 1.02, Vector2(rp, rp) * 2.04), false)


func _draw_table_fallback() -> void:
	var nose := Rect2(w2s(Vector2(-HX, -HY)), Vector2(2.0 * HX, 2.0 * HY) * SCALE)
	var cush := nose.grow(CUSHION_W * SCALE)
	var outer := cush.grow(WOOD_W * SCALE)
	var wood := StyleBoxFlat.new()
	wood.bg_color = Color("6b3d1c")
	wood.set_corner_radius_all(18)
	wood.border_color = Color("2b170a")
	wood.set_border_width_all(2)
	wood.shadow_color = Color(0, 0, 0, 0.55)
	wood.shadow_size = 10
	wood.shadow_offset = Vector2(0, 4)
	draw_style_box(wood, outer)
	var grain := StyleBoxFlat.new()
	grain.bg_color = Color(0, 0, 0, 0)
	grain.set_corner_radius_all(14)
	grain.border_color = Color(1.0, 0.8, 0.55, 0.12)
	grain.set_border_width_all(2)
	draw_style_box(grain, outer.grow(-5))
	draw_rect(cush.grow(2), Color("3a1f0d"))
	draw_rect(cush, Color("166438"))
	draw_texture_rect(cloth_tex, nose, false)
	# cep ağızları ve delikler
	for m in sim.mouths:
		var pts := PackedVector2Array()
		for q in m:
			pts.append(w2s(q))
		draw_colored_polygon(pts, Color("1c6b3c"))
	for pk in sim.pockets:
		var c := w2s(Vector2(pk.x, pk.y))
		var r := pk.z * SCALE * 0.88
		draw_circle(c, r + 3.0, Color("2a1a0e"))
		draw_circle(c, r, Color("070605"))
		draw_arc(c, r * 0.8, PI, TAU * 1.2, 16, Color(1, 1, 1, 0.04), 2.0, true)
	# elmaslar (nişan noktaları)
	var dw := CUSHION_W + WOOD_W * 0.5
	for i in range(1, 8):
		if i == 4:
			continue
		var x := -HX + i * HX / 4.0
		_diamond(w2s(Vector2(x, -HY - dw)))
		_diamond(w2s(Vector2(x, HY + dw)))
	for i in range(1, 4):
		var y := -HY + i * HY / 2.0
		_diamond(w2s(Vector2(-HX - dw, y)))
		_diamond(w2s(Vector2(HX + dw, y)))
	# başlangıç çizgisi ve noktalar
	draw_dashed_line(w2s(Vector2(-HX * 0.5, -HY)), w2s(Vector2(-HX * 0.5, HY)), Color(1, 1, 1, 0.07), 1.0, 6.0)
	draw_circle(w2s(Vector2(HX * 0.5, 0)), 2.0, Color(1, 1, 1, 0.18))
	draw_circle(w2s(Vector2(-HX * 0.5, 0)), 2.0, Color(1, 1, 1, 0.18))


func _diamond(c: Vector2) -> void:
	var s := 3.2
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.7, 0), c + Vector2(0, s), c + Vector2(-s * 0.7, 0)]),
			Color("efe4c8"))


# ================================================================ çizim: üst katman

const GOLD := Color("f2c94c")
const CREAM := Color(1.0, 0.95, 0.86)
const INK := Color("1a120b")


func _draw_overlay() -> void:
	buttons.clear()
	if view != null:
		view.hide_cue()
	var o := overlay
	var human := _human_turn()
	var in_game := st != St.MENU
	if in_game and ((st == St.AIM and human) or (st == St.BOT and bot_phase >= 1) or (st == St.REMOTE and remote_seen and not remote_place)):
		if st == St.AIM and human:
			_draw_guide(o)   # kılavuz yalnız kendi sırada; rakibin (bot/online) yalnız ıstakası görünür
		var pull := power if (dragging or st == St.BOT or st == St.REMOTE) else 0.0
		_draw_cue(o, w2s(sim.pos[0]), aim_dir, _rpx() + 3.0 + pull * 70.0, 1.0)
	if in_game and st != St.ROLLING and not dragging:
		_draw_hover_tag(o)
	if stroke_t > 0.0 and st == St.ROLLING:
		var k := stroke_t / 0.18
		_draw_cue(o, w2s(sim.pos[0]) - aim_dir * (1.0 - k) * 30.0 * last_power, aim_dir, _rpx() + 3.0, k)
	if in_game and _snooker() and st == St.AIM and human and mode != "practice":
		_draw_on_rings(o)
	if in_game:
		_draw_call(o)
	if st == St.PLACE and human:
		var ok := sim.is_free(sim.pos[0], 0) and rules.in_zone(sim, sim.pos[0], place_zone)
		if place_zone == GameRules.Zone.KITCHEN:
			var a := w2s(Vector2(-HX, -HY))
			o.draw_rect(Rect2(a, w2s(Vector2(-HX * 0.5, HY)) - a), Color(1, 1, 1, 0.07))
			o.draw_line(w2s(Vector2(-HX * 0.5, -HY)), w2s(Vector2(-HX * 0.5, HY)), Color(1, 1, 1, 0.3), 1.5, true)
		elif place_zone == GameRules.Zone.D:
			var dp := PackedVector2Array()
			for k in 33:
				var t := PI * 0.5 + PI * k / 32.0
				dp.append(w2s(Vector2(Snooker.BAULK_X, 0.0) + Vector2.from_angle(t) * Snooker.D_R))
			o.draw_colored_polygon(dp, Color(1, 1, 1, 0.10))
			dp.append(dp[0])
			o.draw_polyline(dp, Color(1, 1, 1, 0.35), 1.5, true)
		var pc := w2s(sim.pos[0])
		var ring := Color(0.45, 1, 0.55, 0.9) if ok else Color(1, 0.35, 0.3, 0.9)
		o.draw_arc(pc, _rpx() + 5.0, 0, TAU, 40, ring, 2.0, true)
		for k in 4:
			var d := Vector2.RIGHT.rotated(k * PI * 0.5)
			o.draw_line(pc + d * (_rpx() + 8.0), pc + d * (_rpx() + 13.0), ring, 2.0, true)
	if in_game:
		_draw_hud(o)
		_draw_power(o)
	if in_game and st != St.OVER:
		_draw_card(o)
	if toast_t > 0.0 and in_game and st != St.OVER:
		_draw_toast(o)
	if stats_show and in_game and st != St.OVER and mode != "practice" and mode != "":
		_draw_stats(o, 0, true)   # Tab: yarı saydam istatistik katmanı
	ip_want = false
	if st == St.MENU:
		if profile_open:
			_draw_player_form(o)
		elif net_panel and net_friends:
			_draw_net_friends(o)
		elif net_panel:
			_draw_net_panel(o)
		else:
			_draw_menu(o)
		if not profile_open and net.mode == "" and not net_friends:
			_btn(o, Rect2(789, 66, 150, 32), "Oyuncu adları", "profile_open", false, 14)
	elif st == St.OVER:
		_draw_over(o)
	elif st == St.CHOICE:
		_draw_choice(o)
	elif net_pop:
		_draw_net_pop(o)
	_draw_win_controls(o)
	if ip_edit.visible != ip_want:
		ip_edit.visible = ip_want


func _ball_col(n: int) -> Color:
	if table_id == "snooker12":
		return SNK_COLORS[mini(n, 7)]
	return BALL_COLORS[n if n <= 8 else n - 8]


## Snooker: "ball on" toplarda ince halka (küçük toplar hangisine vurulacağı okunsun)
func _draw_on_rings(o: Node2D) -> void:
	var rp := _rpx()
	for b in rules.targets(sim):
		o.draw_arc(w2s(sim.pos[b]), rp + 2.0, 0, TAU, 24, Color(1, 0.92, 0.6, 0.3), 1.0, true)


func _draw_guide(o: Node2D) -> void:
	if aim_info.is_empty() or guide_lvl == 2:   # Kapalı: yalnız ıstaka
		return
	var c := w2s(sim.pos[0])
	var gp := w2s(aim_info["ghost"])
	var rp := _rpx()
	var d := (gp - c)
	if d.length() > rp * 2.0:
		o.draw_dashed_line(c + d.normalized() * rp * 1.4, gp - d.normalized() * rp, Color(1, 1, 1, 0.6), 2.0, 8.0, true, true)
	# hayalet top: yarı saydam dolu + kenar
	o.draw_circle(gp, rp, Color(1, 1, 1, 0.16))
	o.draw_arc(gp, rp, 0, TAU, 40, Color(1, 1, 1, 0.75), 1.5, true)
	var hit: int = aim_info["hit"]
	if hit >= 1:
		var cut: float = aim_info["cut"]
		var ob := w2s(sim.pos[hit])
		var legal := mode == "practice" or rules.targets(sim).has(hit)
		# hedef topun yolu: ince kesikli çizgi, banda / ilk topa kadar (kullanıcı: kalın ok gereksiz)
		var col := Color(1, 1, 1, 0.75 + 0.2 * cut) if legal else Color(1, 0.35, 0.3, 0.85)
		if guide_lvl == 1:   # Kısa: hayalet top + kural dışı uyarısı; topların gideceği yol yok
			if not legal:
				o.draw_arc(ob, rp + 3.0, 0, TAU, 32, Color(1, 0.3, 0.25, 0.9), 2.0, true)
			return
		var od: Vector2 = aim_info["obj_dir"]
		# v0.9c: kısa şerit (kullanıcı: deliğe kadar gösterince çok kolay oluyor) → en çok ~4 top boyu
		var pd := minf(_path_dist(sim.pos[hit], od, hit), R * 8.0)
		var end := sim.pos[hit] + od * pd
		# Çizgi HEP gerçek yönde (v0.8.3c: eskiden 8°'ye kadar sapan atışta ucu cebin ortasına yapışıyordu → "gösterdi ama girmedi").
		# Yol bir cep ağzının yakınından geçiyorsa çizgi o cebin hizasında biter (yön değişmez).
		for pa in sim.pocket_aim:
			var v: Vector2 = pa - sim.pos[hit]
			var along := v.dot(od)
			if along > 0.0 and along <= pd and absf(v.cross(od)) < 0.03:
				end = sim.pos[hit] + od * along
				break
		var tip := w2s(end)
		if tip.distance_to(ob) > rp * 1.5:
			o.draw_dashed_line(ob + (tip - ob).normalized() * rp, tip, Color(0, 0, 0, 0.3), 3.0, 6.0, true, true)
			o.draw_dashed_line(ob + (tip - ob).normalized() * rp, tip, col, 1.6, 6.0, true, true)
		if not legal:
			o.draw_arc(ob, rp + 3.0, 0, TAU, 32, Color(1, 0.3, 0.25, 0.9), 2.0, true)
		if false:   # v0.9c: kullanıcı: topun yanında ikinci numara etiketi istemiyor
			_num_tag(o, ob, hit, rp)   # hedeflenen topun numarası her zaman okunur
		var cd: Vector2 = aim_info["cue_dir"]
		if cd != Vector2.ZERO:
			o.draw_dashed_line(gp, gp + cd * (18.0 + 50.0 * (1.0 - cut)), Color(1, 1, 1, 0.4), 1.5, 4.0, true, true)


## Ok yolu: bant ya da başka topa değene kadar (metre)
func _path_dist(p: Vector2, d: Vector2, self_i: int) -> float:
	var t := _rail_dist(p, d)
	for j in sim.N:
		if j == self_i or j == 0 or not sim.on_table[j]:
			continue
		var w := sim.pos[j] - p
		var along := w.dot(d)
		if along <= 0.0:
			continue
		var perp2 := w.length_squared() - along * along
		var rr := 4.0 * R * R
		if perp2 < rr:
			t = minf(t, along - sqrt(rr - perp2))
	return maxf(t, 0.0)


## Masada p'den d yönünde top merkezinin banda değeceği mesafe (metre)
func _rail_dist(p: Vector2, d: Vector2) -> float:
	var t := 9.0
	if absf(d.x) > 1e-5:
		t = minf(t, ((HX - R) * signf(d.x) - p.x) / d.x)
	if absf(d.y) > 1e-5:
		t = minf(t, ((HY - R) * signf(d.y) - p.y) / d.y)
	return maxf(t, 0.0)


func _select_cue(id: String) -> void:
	var selected := CueStyles.normalize(id)
	if selected == cue_style:
		return
	cue_style = selected
	_save_prefs()
	if view != null:
		view.set_cue_style(_shown_cue())
	overlay.queue_redraw()


## Yerel tercih diğer oyuncuya aktarılmaz; bot ve uzaktaki oyuncu ekranda klasik istakayla kalır.
## Aynı cihazdaki iki kişi tek görünüm tercihini paylaşır.
func _shown_cue() -> String:
	if (mode == "net" and rules.current != my_seat) or (mode == "bot" and rules.current != 0):
		return CueStyles.DEFAULT
	return cue_style


func _draw_cue(o: Node2D, base: Vector2, dir: Vector2, gap: float, alpha: float) -> void:
	var style := _shown_cue()
	if view != null:
		view.set_cue_style(style)
		var rp := _rpx()
		var others: Array = []
		for i in range(1, sim.pos.size()):
			if sim.on_table[i]:
				others.append(sim.pos[i])
		view.show_cue(sim.pos[0], dir, maxf(gap - rp, 0.0) / rp * R, alpha, others)
		return
	var u := -dir
	if cue_tex != null and style == CueStyles.DEFAULT:
		var L := 1.47 * SCALE
		var s := L / float(cue_tex.get_width())
		var h := cue_tex.get_height() * s * 1.3
		for pass_i in 2:
			var off := Vector2(4, 7) if pass_i == 0 else Vector2.ZERO
			o.draw_set_transform(base + off + u * gap, u.angle(), Vector2.ONE)
			var col := Color(0, 0, 0, 0.14 * alpha) if pass_i == 0 else Color(1, 1, 1, alpha)
			o.draw_texture_rect(cue_tex, Rect2(0, -h * 0.5, L, h), false, col)
		o.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var pp := Vector2(-u.y, u.x)
	var L := 1.47 * SCALE if cue_tex != null else 420.0
	var parts := CueStyles.profile(style)
	for pass_i in 2:
		var off := Vector2(6, 10) if pass_i == 0 else Vector2.ZERO
		for p in parts:
			var s0: float = float(p[0]) * L
			var s1: float = float(p[1]) * L
			var w0 := lerpf(1.4, 3.2, s0 / L)
			var w1 := lerpf(1.4, 3.2, s1 / L)
			var a := base + off + u * (gap + s0)
			var b := base + off + u * (gap + s1)
			var col: Color = Color(0, 0, 0, 0.28 * alpha) if pass_i == 0 else (p[2] as Color) * Color(1, 1, 1, alpha)
			o.draw_colored_polygon(PackedVector2Array([a + pp * w0, b + pp * w1, b - pp * w1, a - pp * w0]), col)
	o.draw_line(base + u * (gap + 11) - pp * 0.6, base + u * (gap + 380) - pp * 1.6, Color(1, 1, 1, 0.3 * alpha), 1.0, true)


## İstekanın yanında küçük güç etiketi (çekilirken)
func _draw_power_tag(o: Node2D, pw: float) -> void:
	var t := "%d%%" % int(round(pw * 100.0))
	var p := w2s(sim.pos[0]) - aim_dir * (_rpx() + 30.0 + pw * 70.0) + Vector2(-aim_dir.y, aim_dir.x) * 34.0
	var sz := font_b.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var r := Rect2(p - Vector2(sz.x * 0.5 + 7, 11), Vector2(sz.x + 14, 22))
	_panel(o, r, Color(0.06, 0.04, 0.03, 0.75), 11)
	o.draw_string(font_b, Vector2(r.position.x + 7, r.position.y + 16), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _power_col(pw))


func _power_col(k: float) -> Color:
	return Color("57d27a").lerp(GOLD, clampf(k * 2.0, 0, 1)).lerp(Color("ef5a3c"), clampf(k * 2.0 - 1.0, 0, 1))


func _draw_power(o: Node2D) -> void:
	if not ((st == St.AIM and dragging) or (st == St.BOT and bot_phase == 2)):
		return
	var r := Rect2(24, 170, 11, 250)
	_panel(o, r.grow(4), Color(0.05, 0.035, 0.025, 0.9), 8)
	o.draw_rect(r, Color(1, 1, 1, 0.05))
	var h := r.size.y * power
	if h > 0.5:
		var n := 24
		for i in n:
			var y0 := r.end.y - h * float(i + 1) / n
			o.draw_rect(Rect2(r.position.x, y0, r.size.x, h / n + 0.6), _power_col(float(i) / n * power))
		o.draw_rect(Rect2(r.position.x, r.end.y - h, r.size.x, 2), Color(1, 1, 1, 0.6))
	for k in range(1, 4):
		var y := r.end.y - r.size.y * k * 0.25
		o.draw_line(Vector2(r.position.x - 3, y), Vector2(r.position.x, y), Color(1, 1, 1, 0.35), 1.0)
	o.draw_string(font_b, Vector2(13, 446), "GÜÇ", HORIZONTAL_ALIGNMENT_CENTER, 33, 14, Color(CREAM, 0.85))


func _draw_toast(o: Node2D) -> void:
	var al := clampf(toast_t / 0.4, 0.0, 1.0)
	var foul := toast.begins_with("Faul")
	# ahşap pervaz bandı (y 50–76), ortası x≈300; uzun metin kesilmeden font küçülür
	var fs := 13
	var sz := font_b.get_string_size(toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	while sz.x + 34.0 > 580.0 and fs > 10:
		fs -= 1
		sz = font_b.get_string_size(toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var w := sz.x + 34.0
	var r := Rect2(Vector2(300.0 - w * 0.5, 50.0), Vector2(w, 26.0))
	_panel(o, r, Color(0.06, 0.04, 0.03, 0.9 * al), 13)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(13)
	sb.border_color = Color(1, 0.4, 0.3, 0.7 * al) if foul else Color(GOLD, 0.45 * al)
	sb.set_border_width_all(1)
	o.draw_style_box(sb, r)
	o.draw_circle(r.position + Vector2(13, 13), 4.0, Color(1, 0.35, 0.28, al) if foul else Color(GOLD, al))
	o.draw_string(font_b, Vector2(r.position.x + 24, r.position.y + 18), toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(CREAM, al))


func _draw_hud(o: Node2D) -> void:
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color("1e150e")
	bar.border_color = Color("5a4120")
	bar.border_width_bottom = 2
	o.draw_style_box(bar, Rect2(0, 0, VIEW.x, HUD_H))
	_btn(o, Rect2(8, 9, 62, 28), "Menü", "menu", false, 15)
	_pin_btn(o, Rect2(76, 9, 30, 28))
	if mode == "practice":
		o.draw_string(font_b, Vector2(120, 29), "Serbest antrenman", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CREAM)
		o.draw_string(font, Vector2(286, 29), "R: yeniden diz", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.6))
		if _practice_can_retry():
			_btn(o, Rect2(419, 9, 223, 28), "U · Vuruşu tekrar dene", "practice_retry", false, 14, true)
		elif practice_checkpoint.is_empty():
			o.draw_string(font, Vector2(419, 29), "İlk vuruştan sonra tekrar dene", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.54))
	elif mode != "" and _snooker():
		_player_panel(o, 0, Rect2(116, 4, 228, 38), false)
		_player_panel(o, 1, Rect2(576, 4, 204, 38), true)
		if not _card_visible():
			_snooker_mid(o)
			_match_badges(o, 344.0, 576.0)
	elif mode != "":
		_player_panel(o, 0, Rect2(116, 4, 252, 38), false)
		_player_panel(o, 1, Rect2(552, 4, 228, 38), true)
		var mid := ""
		var col := CREAM
		if st == St.BOT:
			mid = "Rakip düşünüyor…" if bot_phase == 0 else "Rakip nişan alıyor"
			col = Color(CREAM, 0.75)
		elif st == St.PLACE:
			mid = "Beyazı yerleştir"
			col = GOLD
		elif st == St.AIM:
			mid = "Sıra: " + _cur_name()
			col = GOLD
			if _human_turn() and _eight_only():
				mid = "Siyah: cebi seç" if call_pocket < 0 else "Siyah → altın cep"
		elif st == St.REMOTE:
			mid = _cur_name().split(" ")[0] + (" beyazı yerleştiriyor" if remote_place else " nişan alıyor")
			col = Color(CREAM, 0.75)
		elif st == St.ROLLING or st == St.WAIT:
			mid = "…"
		if not _card_visible():
			o.draw_string(font_b, Vector2(369, 22), mid, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, col)
			if not _hud_open_pots(o):
				_hud_time_line(o, 460.0, 38.0, "", Color(CREAM, 0.6), 170.0)
			_match_badges(o, 368.0, 552.0)
	_draw_spin_widget(o)


## Açık masada giren toplar: "Giren:" + mini toplar (düzler solda, çizgililer sağda). Çizdiyse true.
func _hud_open_pots(o: Node2D) -> bool:
	if _snooker() or mode == "practice" or mode == "":
		return false
	var eb := rules as EightBall
	if eb.groups[0] != 0 or eb.groups[1] != 0 or (open_solids.is_empty() and open_spots.is_empty()):
		return false
	var n := open_solids.size() + open_spots.size()
	var lw := font.get_string_size("Giren:", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var step := clampf((170.0 - lw - 14.0) / float(n), 11.0, 14.0)
	var gap := 8.0 if (not open_solids.is_empty() and not open_spots.is_empty()) else 0.0
	var total := lw + 6.0 + n * step + gap
	var x := 460.0 - total * 0.5
	o.draw_string(font, Vector2(x, 42.0), "Giren:", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(CREAM, 0.7))
	x += lw + 6.0 + step * 0.5
	for b in open_solids:
		_mini_ball(o, Vector2(x, 37.0), b, 6.0)
		x += step
	x += gap
	for b in open_spots:
		_mini_ball(o, Vector2(x, 37.0), b, 6.0)
		x += step
	return true


## Maçta kazanılan frame/oyun sayısı: oyuncu kutularının iç kenarında küçük rozet (tek oyunluk maçta yok)
func _match_badges(o: Node2D, x0: float, x1: float) -> void:
	if match_n <= 1 or mode == "practice":
		return
	for p in 2:
		var c := Vector2(x0 + 16.0 if p == 0 else x1 - 16.0, 23.0)
		o.draw_circle(c, 11.0, Color("1e150e"))
		o.draw_arc(c, 11.0, 0, TAU, 28, GOLD, 1.5, true)
		o.draw_string(font_b, Vector2(c.x - 11.0, c.y + 5.0), str(match_wins[p]), HORIZONTAL_ALIGNMENT_CENTER, 22, 14, GOLD)


## Snooker orta alanı: sıradaki top (ikonla), seri, kalan puan
func _snooker_mid(o: Node2D) -> void:
	var sn := rules as Snooker
	var cx := 460.0
	var top := ""
	var col := CREAM
	if st == St.BOT:
		top = "Rakip düşünüyor…" if bot_phase == 0 else "Rakip nişan alıyor"
		col = Color(CREAM, 0.75)
	elif st == St.PLACE:
		top = "Beyazı D'ye yerleştir"
		col = GOLD
	elif st == St.REMOTE:
		top = _cur_name().split(" ")[0] + (" beyazı yerleştiriyor" if remote_place else " nişan alıyor")
		col = Color(CREAM, 0.75)
	elif st == St.ROLLING or st == St.WAIT:
		top = "…"
	if top != "":
		o.draw_string(font_b, Vector2(cx - 110, 22), top, HORIZONTAL_ALIGNMENT_CENTER, 220, 14, col)
	else:
		var label := "KIRMIZI" if sn.want == Snooker.WANT_RED else ("RENK" if sn.want == Snooker.WANT_COLOR else Snooker.name_of(sn.want).to_upper())
		var tw := font_b.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var icons := 6 if sn.want == Snooker.WANT_COLOR else 1
		var iw := icons * 11.0
		var x0 := cx - (iw + 6.0 + tw) * 0.5
		for k in icons:
			var n := Snooker.RED0 if sn.want == Snooker.WANT_RED else (k + 1 if sn.want == Snooker.WANT_COLOR else sn.want)
			o.draw_circle(Vector2(x0 + 5.0 + k * 11.0, 17), 4.6, _ball_col(n))
			o.draw_arc(Vector2(x0 + 5.0 + k * 11.0, 17), 4.6, 0, TAU, 16, Color(0, 0, 0, 0.4), 1.0, true)
		o.draw_string(font_b, Vector2(x0 + iw + 6.0, 22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
	var parts: Array[String] = []
	if sn.free_ball and top == "":
		parts.append("SERBEST TOP")
	elif sn.scores[1 - sn.current] - sn.scores[sn.current] > sn.remaining_points(sim) and mode != "practice":
		parts.append("Snooker gerekli")
	if sn.brk > 0:
		parts.append("Seri %d" % sn.brk)
	parts.append("Kalan %d" % sn.remaining_points(sim))
	var sub := "  ·  ".join(parts)
	var maxw := 226.0 if match_n <= 1 else 180.0
	if font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 52.0 > maxw:
		sub = " · ".join(parts).replace("SERBEST TOP", "SERBEST").replace("Snooker gerekli", "Snooker ger.")
	if mode == "practice":
		o.draw_string(font, Vector2(cx - 110, 38), sub, HORIZONTAL_ALIGNMENT_CENTER, 220, 12, GOLD if sn.brk > 0 else Color(CREAM, 0.6))
	else:
		_hud_time_line(o, cx, 38.0, sub, GOLD if sn.brk > 0 else Color(CREAM, 0.6), maxw)


## Orta alt satır: [saat simgesi] frame süresi (dk:sn) · ardından rest. Ortalanır; sığmazsa yazı küçülür.
func _hud_time_line(o: Node2D, cx: float, y: float, rest: String, col: Color, maxw: float) -> void:
	var t := MatchStats.mmss(mstats.scope_ms(0))
	var fs := 12
	var dim := Color(CREAM, 0.6)
	var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var rw := font.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if rest != "" else 0.0
	var gap := 12.0 if rest != "" else 0.0
	var total := 12.0 + tw + gap + rw
	if total > maxw:
		fs = 11
		tw = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		rw = font.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if rest != "" else 0.0
		total = 12.0 + tw + gap + rw
	var x := cx - total * 0.5
	_draw_clock(o, Vector2(x + 4.6, y - 4.2), dim)
	o.draw_string(font, Vector2(x + 12.0, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dim)
	if rest != "":
		o.draw_line(Vector2(x + 12.0 + tw + gap * 0.5, y - 9.0), Vector2(x + 12.0 + tw + gap * 0.5, y + 1.0), Color(CREAM, 0.25), 1.0)
		o.draw_string(font, Vector2(x + 12.0 + tw + gap, y), rest, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Çerçevesiz pencere denetimleri: her ekranda (menü dahil) – ve ×, sağ alt köşe tutamağı
func _draw_win_controls(o: Node2D) -> void:
	_btn(o, Rect2(898, 10, 26, 26), "–", "win_min", false, 15)
	_btn(o, Rect2(928, 10, 26, 26), "×", "win_close", false, 16)
	var g := VIEW - Vector2(3, 3)
	for k in 3:
		var a := 4.0 + k * 4.0
		o.draw_line(g - Vector2(a, 0), g - Vector2(0, a), Color(CREAM, 0.35), 1.0, true)


## Çerçevesiz pencere: üst şeridin boş yerinden tutup taşı, sağ alt köşeden boyutlandır
## Fare hangi pencere kenarında: (-1/0/1, -1/0/1); kenar değilse ZERO
func _edge_at(p: Vector2) -> Vector2i:
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return Vector2i.ZERO
	if not Rect2(Vector2.ZERO, VIEW).has_point(p):
		return Vector2i.ZERO   # şeffaf kenar: iç alanın dışı (ıstaka) kenar tutamağı değil
	var e := 7.0
	var c := 18.0   # köşe bölgesi daha geniş
	var ex := -1 if p.x < e else (1 if p.x > VIEW.x - e else 0)
	var ey := -1 if p.y < e * 0.6 else (1 if p.y > VIEW.y - e else 0)
	if ex != 0 and ey == 0:
		ey = -1 if p.y < c else (1 if p.y > VIEW.y - c else 0)
	elif ey != 0 and ex == 0:
		ex = -1 if p.x < c else (1 if p.x > VIEW.x - c else 0)
	return Vector2i(ex, ey)


func _edge_cursor(ed: Vector2i) -> void:
	var cs := Input.CURSOR_ARROW
	if ed.x != 0 and ed.y != 0:
		cs = Input.CURSOR_FDIAGSIZE if ed.x == ed.y else Input.CURSOR_BDIAGSIZE
	elif ed.x != 0:
		cs = Input.CURSOR_HSIZE
	elif ed.y != 0:
		cs = Input.CURSOR_VSIZE
	Input.set_default_cursor_shape(cs)


## Üst şerit mi (şeffaf kenarda iç alanın üstündeki ıstaka parçası şerit sayılmaz)
func _in_hud(p: Vector2) -> bool:
	return p.y < HUD_H and p.y >= 0.0 and p.x >= 0.0 and p.x <= VIEW.x


func _hud_empty(p: Vector2) -> bool:
	if p.distance_to(SPIN_C) <= SPIN_R + 4:
		return false
	for b in buttons:
		if (b[0] as Rect2).has_point(p):
			return false
	return true


func _win_drag_begin() -> bool:
	if OS.get_cmdline_user_args().has("--selfplay"):
		return false
	var ed := _edge_at(mouse)
	if ed != Vector2i.ZERO:
		win_drag = 2
		win_edge = ed
	elif _in_hud(mouse) and mouse.distance_to(SPIN_C) > SPIN_R + 4:
		for b in buttons:
			if (b[0] as Rect2).has_point(mouse):
				return false
		win_drag = 1
	if win_drag == 0:
		return false
	win_drag_m = DisplayServer.mouse_get_position()
	win_drag_o = DisplayServer.window_get_position()
	var ir := _inner_rect()   # şeffaf kenarda boyut/konum iç alana göre (ayar kapalıyken pencerenin kendisi)
	win_drag_p = Vector2i(ir.position.round())
	win_drag_s = Vector2i(ir.size.round())
	return true


## Taşı ya da boyutlandır. Boyut 16:9 kalır (arayüz bu oranda), en küçük WIN_MIN.
func _win_drag_move() -> void:
	var dm := DisplayServer.mouse_get_position() - win_drag_m
	if win_drag == 1:
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED:
			return
		DisplayServer.window_set_position(win_drag_o + dm)
		return
	var ed := win_edge
	var wx := float(win_drag_s.x + ed.x * dm.x)
	var wy := float(win_drag_s.y + ed.y * dm.y) * 16.0 / 9.0
	var w := wx
	if ed.x == 0:
		w = wy
	elif ed.y != 0 and absf(wy - win_drag_s.x) > absf(wx - win_drag_s.x):
		w = wy
	var scr := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	w = clampf(w, float(WIN_MIN.x), float(scr.size.x))
	var sz := Vector2i(int(round(w)), int(round(w * 9.0 / 16.0)))
	var pos := win_drag_p
	if ed.x == -1:
		pos.x = win_drag_p.x + (win_drag_s.x - sz.x)
	if ed.y == -1:
		pos.y = win_drag_p.y + (win_drag_s.y - sz.y)
	if pad_k > 1.0:
		var o := Vector2i((Vector2(sz) * pad_k).round())
		pos -= (o - sz) / 2
		sz = o
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(pos)


func _draw_spin_widget(o: Node2D) -> void:
	var c := SPIN_C
	var hover := mouse.distance_to(c) < SPIN_R + 4
	o.draw_circle(c + Vector2(1.5, 2.5), SPIN_R, Color(0, 0, 0, 0.45))
	o.draw_circle(c, SPIN_R, Color("efe9da"))
	o.draw_circle(c + Vector2(-5, -6), SPIN_R * 0.45, Color(1, 1, 1, 0.35))
	o.draw_arc(c, SPIN_R, 0, TAU, 40, GOLD if hover else Color("9c8a68"), 1.5, true)
	o.draw_arc(c, SPIN_R * 0.8, 0, TAU, 32, Color(0, 0, 0, 0.1), 1.0, true)
	o.draw_line(c - Vector2(SPIN_R * 0.8, 0), c + Vector2(SPIN_R * 0.8, 0), Color(0, 0, 0, 0.14), 1.0)
	o.draw_line(c - Vector2(0, SPIN_R * 0.8), c + Vector2(0, SPIN_R * 0.8), Color(0, 0, 0, 0.14), 1.0)
	var lim := _draw_limit(aim_dir) if st == St.AIM else 1.0
	if lim < 1.0:
		# banda yapışık: alt kısım kapalı (gölgeli kesit)
		var yl := lim * SPIN_R * 0.8
		var poly := PackedVector2Array()
		var a0 := asin(clampf(yl / SPIN_R, -1.0, 1.0))
		for k in 17:
			var a := lerpf(a0, PI - a0, k / 16.0)
			poly.append(c + Vector2(cos(a), sin(a)) * SPIN_R)
		o.draw_colored_polygon(poly, Color(0.15, 0.1, 0.06, 0.55))
		o.draw_line(c + Vector2(-sqrt(maxf(SPIN_R * SPIN_R - yl * yl, 0.0)), yl), c + Vector2(sqrt(maxf(SPIN_R * SPIN_R - yl * yl, 0.0)), yl), Color(0.5, 0.2, 0.1, 0.8), 1.2)
	var tp := c + Vector2(tip.x, minf(tip.y, lim)) * SPIN_R * 0.8
	o.draw_circle(tp, 5.0, Color("c62f25"))
	o.draw_arc(tp, 5.0, 0, TAU, 16, Color(1, 1, 1, 0.8), 1.2, true)
	if power_seconds > 0:
		var active := _power_display()
		var sec := _power_display_seconds(Time.get_ticks_usec())
		var ink := (Color("ff9274") if sec <= 3 else GOLD) if active else Color(CREAM, 0.5)
		o.draw_string(font_b, Vector2(783, 16), "POWER", HORIZONTAL_ALIGNMENT_CENTER, 60, 11, ink)
		o.draw_string(font_b, Vector2(783, 34), ("%d sn" % sec) if active else "—", HORIZONTAL_ALIGNMENT_CENTER, 60, 16, ink)
	else:
		o.draw_string(font_b, Vector2(SPIN_C.x - SPIN_R - 60, 29), "FALSO", HORIZONTAL_ALIGNMENT_RIGHT, 52, 14,
				Color(CREAM, 0.9 if tip != Vector2.ZERO else 0.6))


func _pin_btn(o: Node2D, r: Rect2) -> void:
	var hover := r.has_point(mouse)
	_panel(o, r, Color("6b4a22") if on_top else (Color("4a3420") if hover else Color("33241a")), 6)
	var c := r.get_center()
	var col := GOLD if on_top else CREAM
	o.draw_circle(c + Vector2(0, -4), 4.5, col)
	o.draw_line(c + Vector2(-5, 0), c + Vector2(5, 0), col, 2.0, true)
	o.draw_line(c + Vector2(0, 0), c + Vector2(0, 8), col, 1.5, true)
	buttons.append([r, "pin"])


## Fare altındaki top (yoksa -1)
func _hover_ball() -> int:
	var w := s2w(mouse)
	for i in range(1, sim.N):
		if sim.on_table[i] and w.distance_to(sim.pos[i]) < R * 1.3:
			return i
	return -1


func _draw_hover_tag(o: Node2D) -> void:
	var i := _hover_ball()
	if false and i > 0:   # v0.9c: üzerine gelince numara etiketi kapalı (iki aynı top görünüyordu)
		_num_tag(o, w2s(sim.pos[i]), i, _rpx())


func _num_tag_at(o: Node2D, c: Vector2, n: int, r: float) -> void:
	_mini_ball(o, c, n, r)
	o.draw_arc(c, r, 0, TAU, 32, Color(1, 1, 1, 0.25), 1.0, true)
	o.draw_circle(c, r * 0.58, Color("f4efe2"))
	o.draw_string(font_b, c + Vector2(-r, r * 0.4), str(n), HORIZONTAL_ALIGNMENT_CENTER, 2.0 * r, int(r * 1.1), INK)


## Topun üst-sağında büyük, okunur numara etiketi (küçük pencerede numaralar nokta gibi kaldığı için)
func _num_tag(o: Node2D, ball_c: Vector2, n: int, rp: float) -> void:
	if _snooker():
		_name_tag(o, ball_c, n, rp)
		return
	var r := 10.0
	var c := ball_c + Vector2(rp + r * 0.55, -rp - r * 0.55)
	if c.y - r < HUD_H + 2:
		c.y = ball_c.y + rp + r * 0.55
	_mini_ball(o, c, n, r)
	o.draw_circle(c, r * 0.58, Color("f4efe2"))
	var t := str(n)
	o.draw_string(font_b, c + Vector2(-r, 4.0), t, HORIZONTAL_ALIGNMENT_CENTER, 2.0 * r, 11 if n < 10 else 10, INK)


## Snooker: topun yanında renkli nokta + "Kahve 4" hapı
func _name_tag(o: Node2D, ball_c: Vector2, n: int, rp: float) -> void:
	var t := "%s %d" % [Snooker.name_of(n), Snooker.value_of(n)]
	var w := font_b.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 26.0
	var p := ball_c + Vector2(rp + 4.0, -rp - 20.0)
	if p.y < HUD_H + 2:
		p.y = ball_c.y + rp + 4.0
	if p.x + w > VIEW.x - 4:
		p.x = ball_c.x - rp - 4.0 - w
	var r := Rect2(p, Vector2(w, 18))
	_panel(o, r, Color(0.06, 0.04, 0.03, 0.85), 9)
	o.draw_circle(p + Vector2(10, 9), 5.0, _ball_col(n))
	o.draw_arc(p + Vector2(10, 9), 5.0, 0, TAU, 16, Color(1, 1, 1, 0.3), 1.0, true)
	o.draw_string(font_b, p + Vector2(19, 13.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CREAM)


func _mini_ball(o: Node2D, c: Vector2, n: int, r: float) -> void:
	var col := _ball_col(n)
	o.draw_circle(c + Vector2(0.8, 1.2), r, Color(0, 0, 0, 0.45))
	if n > 8 and not _snooker():
		# çizgili: fildişi top + ortada yatay kalın renk bandı (masadaki 3B kuşağın tepeden görünüşü)
		o.draw_circle(c, r, Color("f4efe2"))
		var a := asin(0.55)
		var pts := PackedVector2Array()
		for k in 9:
			var t := lerpf(-a, a, k / 8.0)
			pts.append(c + Vector2(cos(t), sin(t)) * r)
		for k in 9:
			var t := lerpf(PI - a, PI + a, k / 8.0)
			pts.append(c + Vector2(cos(t), sin(t)) * r)
		o.draw_colored_polygon(pts, col)
	else:
		o.draw_circle(c, r, col)
	o.draw_circle(c + Vector2(-r * 0.35, -r * 0.35), r * 0.3, Color(1, 1, 1, 0.45))


func _player_panel(o: Node2D, p: int, r: Rect2, right: bool) -> void:
	var active := rules.current == p and st != St.OVER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("4d3517") if active else Color("2e2115")
	sb.set_corner_radius_all(9)
	sb.border_color = GOLD if active else Color("4a3826")
	sb.set_border_width_all(2 if active else 1)
	if active:
		sb.shadow_color = Color(GOLD, 0.25)
		sb.shadow_size = 6
	o.draw_style_box(sb, r)
	var name_x := r.position.x + 12
	o.draw_string(font_b, Vector2(name_x, r.position.y + 25), players[p], HORIZONTAL_ALIGNMENT_LEFT, 120 if _snooker() else 86, 16,
			CREAM if active else Color(CREAM, 0.7))
	if _snooker():
		var sn := rules as Snooker
		var sc := str(sn.scores[p])
		o.draw_string(font_b, Vector2(r.position.x, r.position.y + 28), sc, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 12, 24,
				GOLD if active else Color(CREAM, 0.85))
		# serideki toplar sırayla (kullanıcı isteği): isim ile skor arası; sığmazsa son toplar + "+k"
		var bl: Array = sn.brk_balls[p]
		if not bl.is_empty():
			var x0 := name_x + minf(font_b.get_string_size(players[p], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, 120.0) + 12.0
			var x1 := r.end.x - 12.0 - font_b.get_string_size(sc, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x - 10.0
			var fit := int((x1 - x0) / 11.0)
			if fit >= 2:
				var start := 0
				if bl.size() > fit:
					start = bl.size() - (fit - 2)
					var more := "+%d" % start
					o.draw_string(font, Vector2(x0 - 2.0, r.position.y + 24), more, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(CREAM, 0.6))
					x0 += font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 3.0
				var dim := 1.0 if active else 0.55
				for k in range(start, bl.size()):
					var c := Vector2(x0 + 5.0 + (k - start) * 11.0, r.position.y + 19)
					_mini_ball(o, c, int(bl[k]), 4.6)
					if dim < 1.0:
						o.draw_circle(c, 4.8, Color(0.18, 0.13, 0.08, 1.0 - dim))
		return
	var eb := rules as EightBall
	var g: int = eb.groups[p]
	var bx := r.position.x + 98
	if g == 0:
		o.draw_string(font, Vector2(bx, r.position.y + 25), "açık masa", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.5))
		return
	if eb.remaining(sim, g) == 0:
		_mini_ball(o, Vector2(bx + 10, r.position.y + 19), 8, 8.0)
		o.draw_string(font_b, Vector2(bx + 24, r.position.y + 25), "8'e sıra geldi", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
		return
	for k in 7:
		var n := k + 1 if g == 1 else k + 9
		var c := Vector2(bx + 8 + k * 14.5, r.position.y + 19)
		if sim.on_table[n]:
			_mini_ball(o, c, n, 6.5)
		else:
			o.draw_arc(c, 5.5, 0, TAU, 20, Color(1, 1, 1, 0.16), 1.0, true)


func _panel(o: Node2D, r: Rect2, col: Color, rad: int) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(rad)
	o.draw_style_box(sb, r)


func _btn(o: Node2D, r: Rect2, text: String, id: String, lit: bool, size: int = 16, primary: bool = false) -> void:
	var hover := r.has_point(mouse)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(int(minf(r.size.y * 0.5, 10)))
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
	o.draw_style_box(sb, r)
	var tc := INK if primary else (GOLD if lit else CREAM)
	o.draw_string(font_b, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + size * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER,
			r.size.x, size, tc)
	buttons.append([r, id])


func _draw_menu(o: Node2D) -> void:
	o.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.03, 0.02, 0.01, 0.72))
	# içeriğe göre yükseklik (alt boşluk kalmasın; snooker + "Devam et" iken de 540'a sığmalı)
	var y_end := 100.0 + 60.0 + (32.0 if game_id == "snooker" else 0.0) + 30.0 + (46.0 if menu_from >= 0 else 0.0)
	var r := Rect2(290, 14, 380, y_end + 254.0 + 10.0 - 14.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("241911")
	sb.set_corner_radius_all(16)
	sb.border_color = Color("6b4a22")
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 18
	o.draw_style_box(sb, r)
	o.draw_string(font_b, Vector2(r.position.x, 60), "Chalk & Felt", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, GOLD)
	# Oyun türü ve vuruş saati birbirinden bağımsızdır (Power, yerel masa kuralıdır).
	var y := 74.0
	var snk := game_id == "snooker"
	_game_card(o, Rect2(330, y, 146, 54), "8 Top", "g_pool", not snk)
	_game_card(o, Rect2(484, y, 146, 54), "Snooker", "g_snooker", snk)
	y += 58.0
	_btn(o, Rect2(330, y, 68, 24), "Klasik", "power_off", not power_pref, 13)
	_btn(o, Rect2(402, y, 76, 24), "Power", "power_on", power_pref, 13)
	for i in PowerShotClock.OPTIONS.size():
		var s: int = PowerShotClock.OPTIONS[i]
		_btn(o, Rect2(482 + i * 50, y, 48, 24), "%d sn" % s, "power_%d" % s, power_pref and power_seconds_pref == s, 13)
	y += 28.0
	if snk:
		o.draw_string(font, Vector2(330, y + 18), "Kırmızı:", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.7))
		for i in 3:
			var n: int = reds_opts[i]
			_btn(o, Rect2(400 + i * 78, y, 72, 24), str(n), "r%d" % n, reds_n == n, 14)
		y += 32.0
	# maç uzunluğu (frame/oyun)
	o.draw_string(font, Vector2(330, y + 18), "Maç:", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.7))
	for i in 4:
		_btn(o, Rect2(400 + i * 58, y, 54, 24), MATCH_NAMES[i], "m%d" % (i + 1), match_n == i + 1, 13)
	y += 30.0
	if menu_from >= 0:
		_btn(o, Rect2(330, y, 300, 40), "Devam et", "resume", false, 17, true)
		y += 46.0
	_btn(o, Rect2(330, y, 300, 40), "Bota karşı oyna", "bot", false, 17, menu_from < 0)
	for i in 4:
		_btn(o, Rect2(330 + i * 76, y + 45, 72, 28), skill_names[i], "s%d" % i, skill_i == i, 14)
	_btn(o, Rect2(330, y + 80, 147, 40), "Aynı PC, 2 kişi", "local", false, 15)
	_btn(o, Rect2(483, y + 80, 147, 40), "Arkadaşla Power" if power_pref else "Arkadaşla oyna", "net_open", false, 15)
	_btn(o, Rect2(330, y + 126, 147, 40), "Serbest antrenman", "practice", false, 15)
	_btn(o, Rect2(483, y + 126, 147, 40), "Tavla", "g_tavla", false, 16)
	var hy := y + 186
	o.draw_string(font, Vector2(r.position.x, hy), "Sol ya da sağ tuşu basılı tut, geri çek, bırak: vuruş", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(CREAM, 0.6))
	var hint := ("Power %s: %d sn · süre dolarsa faul" % ["Snooker" if snk else "8 Top", power_seconds_pref]) if power_pref else "Istakayı tutup sürükle: nişanı çevir"
	o.draw_string(font, Vector2(r.position.x, hy + 32), hint, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, GOLD if power_pref else Color(CREAM, 0.6))
	var h2 := "Tekerlek: yakınlaş · Shift: ince nişan · Y: oto yakınlaşma" if snk else "Tekerlek: yakınlaş · Shift: ince nişan · Kenarlar: boyut"
	o.draw_string(font, Vector2(r.position.x, hy + 16), h2, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(CREAM, 0.6))
	_btn(o, Rect2(330, hy + 42, 147, 26), "Kılavuz: " + GUIDE_NAMES[guide_lvl], "guide", guide_lvl == 0, 13)
	_btn(o, Rect2(483, hy + 42, 147, 26), "Şeffaf kenar: " + ("açık" if seffaf else "kapalı"), "seffaf", seffaf, 13)
	_draw_cue_selector(o)


func _draw_cue_selector(o: Node2D) -> void:
	var rack := Rect2(704, 128, 214, 188)
	_panel(o, rack, Color("261b15"), 12)
	o.draw_string(font_b, rack.position + Vector2(14, 25), "Istaka seçimi", HORIZONTAL_ALIGNMENT_LEFT, 188, 18, CREAM)
	for i in CueStyles.IDS.size():
		var id: String = CueStyles.IDS[i]
		var r := Rect2(rack.position + Vector2(10, 36 + i * 37), Vector2(rack.size.x - 20, 32))
		var selected := id == cue_style
		var hover := r.has_point(mouse)
		var face := StyleBoxFlat.new()
		face.bg_color = Color("4d391f") if selected else (Color("3d2d21") if hover else Color("2d2119"))
		face.border_color = GOLD if selected else Color("514130")
		face.set_border_width_all(1)
		face.set_corner_radius_all(6)
		o.draw_style_box(face, r)
		CueStyles.draw_sample(o, Rect2(r.position + Vector2(9, 6), Vector2(79, 20)), id)
		o.draw_string(font_b, r.position + Vector2(97, 21), str(CueStyles.LABELS[id]), HORIZONTAL_ALIGNMENT_LEFT, 79, 14, GOLD if selected else CREAM)
		if selected:
			o.draw_circle(r.position + Vector2(181, 16), 3, GOLD)
		buttons.append([r, "cue_style:" + id])
	o.draw_string(font, rack.position + Vector2(14, 169), "C: nişanda istakayı değiştir", HORIZONTAL_ALIGNMENT_LEFT, 188, 12, Color(CREAM, 0.7))


## Menüde oyun türü kartı: küçük masa çizimi + ad
func _game_card(o: Node2D, r: Rect2, title: String, id: String, lit: bool) -> void:
	var hover := r.has_point(mouse)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(10)
	sb.bg_color = Color("4d3517") if lit else (Color("3a2a1a") if hover else Color("2e2115"))
	sb.border_color = GOLD if lit else Color("4a3826")
	sb.set_border_width_all(2 if lit else 1)
	o.draw_style_box(sb, r)
	var snk := id == "g_snooker"
	var tr := Rect2(r.position + Vector2(10, 12), Vector2(48, 34) if not snk else Vector2(52, 30))
	o.draw_rect(tr.grow(3), Color("4a2412"))
	o.draw_rect(tr, Color("1f7a4a") if not snk else Color("2a8a4a"))
	if snk:
		o.draw_line(Vector2(tr.position.x + tr.size.x * 0.2, tr.position.y), Vector2(tr.position.x + tr.size.x * 0.2, tr.end.y), Color(1, 1, 1, 0.4), 1.0)
		for k in 3:
			for j in k + 1:
				o.draw_circle(Vector2(tr.position.x + 36 + k * 3.4, tr.get_center().y + (j - k * 0.5) * 3.6), 1.6, SNK_COLORS[7])
		o.draw_circle(Vector2(tr.position.x + 46, tr.get_center().y), 1.6, SNK_COLORS[6])
		o.draw_circle(Vector2(tr.position.x + 8, tr.get_center().y), 1.6, Color.WHITE)
	else:
		for k in 3:
			for j in k + 1:
				o.draw_circle(Vector2(tr.position.x + 30 + k * 4.2, tr.get_center().y + (j - k * 0.5) * 4.6), 2.0, BALL_COLORS[(k * 3 + j) % 8 + 1])
		o.draw_circle(Vector2(tr.position.x + 10, tr.get_center().y), 2.0, Color.WHITE)
	o.draw_string(font_b, Vector2(r.position.x + 66, r.position.y + 36), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, GOLD if lit else CREAM)
	buttons.append([r, id])


## Frame/oyun bitti ekranı: TV tarzı istatistik tablosu + butonlar
func _draw_over(o: Node2D) -> void:
	if mode == "practice" or mode == "":
		_draw_over_basic(o)
		return
	o.draw_rect(Rect2(Vector2(0, HUD_H), VIEW), Color(0.03, 0.02, 0.01, 0.6))
	var tabs := match_n > 1
	var pr := _draw_stats(o, stats_tab if tabs else 0, false)
	var by := pr.end.y - 56.0
	var again := "Tekrar oyna"
	if match_n > 1:
		again = ("Sonraki frame" if _snooker() else "Sonraki oyun") if not match_over else "Yeni maç"
	_btn(o, Rect2(330, by, 170, 44), again, "again", false, 17, true)
	if mode == "net":
		_btn(o, Rect2(510, by, 120, 44), "Ayrıl", "net_leave", false, 17)
	else:
		_btn(o, Rect2(510, by, 120, 44), "Menü", "menu", false, 17)


## Satırlar: [etiket, metin0, metin1, değer0, değer1, yön] — yön 1: yüksek iyi, -1: düşük iyi, 0: yansız
func _stat_rows(a: Dictionary, b: Dictionary) -> Array:
	var rows: Array = []
	var snk := _snooker()
	if snk:
		rows.append(["Puan", str(a["pts"]), str(b["pts"]), a["pts"], b["pts"], 1])
		rows.append(["En yüksek seri", str(a["best_brk"]), str(b["best_brk"]), a["best_brk"], b["best_brk"], 1])
		rows.append(["50+ / 100+ seri", "%d / %d" % [a["n50"], a["n100"]], "%d / %d" % [b["n50"], b["n100"]],
				a["n50"] * 100 + a["n100"], b["n50"] * 100 + b["n100"], 1])
		rows.append(["Ziyaret başına puan", "%.1f" % MatchStats.avg_visit(a), "%.1f" % MatchStats.avg_visit(b),
				MatchStats.avg_visit(a), MatchStats.avg_visit(b), 1])
	else:
		rows.append(["Sokulan top", str(a["balls"]), str(b["balls"]), a["balls"], b["balls"], 1])
	rows.append(["Pot başarısı", _pct_txt(a["pot_ok"], a["pot_n"]), _pct_txt(b["pot_ok"], b["pot_n"]),
			MatchStats.pct(a["pot_ok"], a["pot_n"]), MatchStats.pct(b["pot_ok"], b["pot_n"]), 1])
	rows.append(["Uzun pot", _pct_txt(a["long_ok"], a["long_n"]), _pct_txt(b["long_ok"], b["long_n"]),
			MatchStats.pct(a["long_ok"], a["long_n"]), MatchStats.pct(b["long_ok"], b["long_n"]), 1])
	rows.append(["Güvenlik", _pct_txt(a["safe_ok"], a["safe_n"]), _pct_txt(b["safe_ok"], b["safe_n"]),
			MatchStats.pct(a["safe_ok"], a["safe_n"]), MatchStats.pct(b["safe_ok"], b["safe_n"]), 1])
	rows.append(["Ort. vuruş süresi", "%.1f sn" % MatchStats.avg_time(a), "%.1f sn" % MatchStats.avg_time(b),
			MatchStats.avg_time(a), MatchStats.avg_time(b), 0])
	if not snk:
		rows.append(["En uzun seri", str(a["best_brk"]), str(b["best_brk"]), a["best_brk"], b["best_brk"], 1])
	rows.append(["Faul", str(a["fouls"]), str(b["fouls"]), a["fouls"], b["fouls"], -1])
	if snk:
		rows.append(["Verilen faul puanı", str(a["foul_pts"]), str(b["foul_pts"]), a["foul_pts"], b["foul_pts"], -1])
	return rows


func _pct_txt(ok: int, n: int) -> String:
	return "–" if n <= 0 else "%d%%  (%d/%d)" % [roundi(MatchStats.pct(ok, n)), ok, n]


## İki sütunlu TV tarzı istatistik tablosu. live=true: oyun içi (Tab) yarı saydam katman, buton yok. Panel dikdörtgenini döndürür.
func _draw_stats(o: Node2D, scope: int, live: bool) -> Rect2:
	var sc := mstats.get_scope(scope)
	var rows := _stat_rows(sc[0], sc[1])
	var cx := 480.0
	var rh := 22.0
	var head := 112.0
	var foot := 40.0
	var h := head + rows.size() * rh + foot + (0.0 if live else 62.0)
	var pr := Rect2(150, HUD_H + (VIEW.y - HUD_H - h) * 0.42, 660, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.141, 0.098, 0.067, 0.9 if live else 1.0)
	sb.set_corner_radius_all(16)
	sb.border_color = Color("6b4a22") if live else GOLD
	sb.set_border_width_all(2)
	if not live:
		sb.shadow_color = Color(GOLD, 0.18)
		sb.shadow_size = 22
	o.draw_style_box(sb, pr)
	var lw := cx - 112.0 - (pr.position.x + 16.0)        # sol/sağ değer sütunu genişliği
	var lx := pr.position.x + 16.0
	var rx := cx + 112.0
	# başlık
	var lines := winner_text.split("\n")
	if live:
		o.draw_string(font_b, Vector2(pr.position.x, pr.position.y + 26), "İstatistik · Frame", HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 18, GOLD)
	else:
		o.draw_string(font_b, Vector2(pr.position.x, pr.position.y + 30), lines[0], HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 24, GOLD)
		var sub := lines[1] if lines.size() > 1 else ""
		if _snooker() and sub.find("(") >= 0:
			sub = sub.substr(sub.find("(")).trim_prefix("(").trim_suffix(")")
		elif _snooker():
			sub = ""
		else:
			sub = sub.trim_prefix("(").trim_suffix(")")
		if sub != "":
			o.draw_string(font, Vector2(pr.position.x, pr.position.y + 48), sub, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 13, Color(CREAM, 0.7))
		if match_n > 1:
			_btn(o, Rect2(pr.position.x + 14, pr.position.y + 12, 62, 24), "Frame", "stab0", scope == 0, 13)
			_btn(o, Rect2(pr.position.x + 82, pr.position.y + 12, 62, 24), "Maç", "stab1", scope == 1, 13)
	# oyuncu adları + ortada skor
	var ny := pr.position.y + 78.0
	for p in 2:
		var nm: String = players[p] if players[p] != "" else "—"
		o.draw_string(font_b, Vector2(lx if p == 0 else rx, ny), nm, HORIZONTAL_ALIGNMENT_CENTER, lw, 18, CREAM)
	var big := ""
	var cap := ""
	if _snooker() and (scope == 0 or match_n == 1):
		big = "%d – %d" % [sc[0]["pts"], sc[1]["pts"]]
		if match_n > 1:
			cap = "Maç %d – %d" % [match_wins[0], match_wins[1]]
	elif match_n > 1:
		big = "%d – %d" % [match_wins[0], match_wins[1]]
		cap = MATCH_NAMES[match_n - 1]
	if big != "":
		o.draw_string(font_b, Vector2(cx - 90, pr.position.y + 86), big, HORIZONTAL_ALIGNMENT_CENTER, 180, 30, GOLD)
	else:
		o.draw_string(font_b, Vector2(cx - 90, pr.position.y + 82), "VS", HORIZONTAL_ALIGNMENT_CENTER, 180, 20, Color(CREAM, 0.55))
	if cap != "":
		o.draw_string(font, Vector2(cx - 90, pr.position.y + 101), cap, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, Color(CREAM, 0.6))
	o.draw_line(Vector2(pr.position.x + 18, pr.position.y + head - 6), Vector2(pr.end.x - 18, pr.position.y + head - 6), Color("6b4a22"), 1.0)
	# satırlar
	for i in rows.size():
		var r: Array = rows[i]
		var ry := pr.position.y + head + i * rh
		if i % 2 == 0:
			o.draw_rect(Rect2(pr.position.x + 10, ry, pr.size.x - 20, rh), Color(1, 1, 1, 0.04))
		var va: float = r[3]
		var vb: float = r[4]
		var dir: int = r[5]
		var ba := false
		var bb := false
		if dir != 0 and not is_equal_approx(va, vb):
			ba = (va > vb) == (dir > 0)
			bb = not ba
		o.draw_string(font, Vector2(cx - 110, ry + 14), r[0], HORIZONTAL_ALIGNMENT_CENTER, 220, 13, Color(CREAM, 0.8))
		o.draw_string(font_b, Vector2(lx, ry + 16), r[1], HORIZONTAL_ALIGNMENT_CENTER, lw, 16, GOLD if ba else CREAM)
		o.draw_string(font_b, Vector2(rx, ry + 16), r[2], HORIZONTAL_ALIGNMENT_CENTER, lw, 16, GOLD if bb else CREAM)
		# karşılaştırma çubuğu (oranlı, iyi taraf altın)
		var tot := absf(va) + absf(vb)
		var fr := absf(va) / tot if tot > 0.0 else 0.5
		var bx := cx - 100.0
		var by2 := ry + rh - 5.0
		var ca := Color(GOLD, 0.95) if ba else Color(CREAM, 0.5)
		var cb := Color(GOLD, 0.95) if bb else Color(CREAM, 0.5)
		o.draw_rect(Rect2(bx, by2, 200.0 * fr, 3.0), ca)
		o.draw_rect(Rect2(bx + 200.0 * fr, by2, 200.0 * (1.0 - fr), 3.0), cb)
		o.draw_rect(Rect2(cx - 1, by2 - 1, 2, 5), Color(0.14, 0.10, 0.07))   # orta ayraç
	# alt satır: süre (+ rakip rekoru)
	var fy := pr.position.y + head + rows.size() * rh + 20.0
	var ft := ("Frame süresi " if scope == 0 else "Maç süresi ") + MatchStats.mmss(mstats.scope_ms(scope))
	if scope == 0 and match_n > 1:
		ft += "   ·   Maç süresi " + MatchStats.mmss(mstats.scope_ms(1))
	o.draw_string(font, Vector2(pr.position.x, fy), ft, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 13, Color(CREAM, 0.65))
	if not live:
		var rec := _record_get()
		if not rec.is_empty() and (rec[0] + rec[1]) > 0:
			o.draw_string(font_b, Vector2(pr.position.x, fy + 16), "%s ile: %d galibiyet, %d yenilgi" % [_record_key(), rec[0], rec[1]],
					HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 12, Color(GOLD, 0.8))
	return pr


func _draw_over_basic(o: Node2D) -> void:   # eski kutu (yedek; istatistik ekranı _draw_over)
	o.draw_rect(Rect2(Vector2(0, HUD_H), VIEW), Color(0.03, 0.02, 0.01, 0.6))
	var r := Rect2(300, 150, 360, 250)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("241911")
	sb.set_corner_radius_all(16)
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.shadow_color = Color(GOLD, 0.18)
	sb.shadow_size = 22
	o.draw_style_box(sb, r)
	var lines := winner_text.split("\n")
	if _snooker():
		_mini_ball(o, Vector2(480, 186), 6, 14.0)
	else:
		_num_tag_at(o, Vector2(480, 186), 8, 14.0)
	o.draw_string(font_b, Vector2(r.position.x, 240), lines[0], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, GOLD)
	if lines.size() > 1:
		o.draw_string(font, Vector2(r.position.x, 266), lines[1], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, Color(CREAM, 0.75))
	if mode != "practice" and _snooker():
		var sn := rules as Snooker
		var s := "En yüksek seri: %s %d · %s %d   ·   isabet %d%% / %d%%" % [players[0].split(" ")[0], sn.best_brk[0], players[1].split(" ")[0], sn.best_brk[1],
				int(100.0 * stat_pots[0] / maxf(stat_shots[0], 1.0)), int(100.0 * stat_pots[1] / maxf(stat_shots[1], 1.0))]
		o.draw_string(font, Vector2(r.position.x, 296), s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(CREAM, 0.55))
	elif mode != "practice":
		var s := "%s: %d vuruş, %d top   ·   %s: %d vuruş, %d top" % [players[0], stat_shots[0], stat_pots[0], players[1].split(" ")[0], stat_shots[1], stat_pots[1]]
		o.draw_string(font, Vector2(r.position.x, 296), s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Color(CREAM, 0.55))
	# maç durumu + rakibe karşı rekor
	var info: Array[String] = []
	if mode != "practice" and match_n > 1:
		info.append("Maç %d – %d  (%s)" % [match_wins[0], match_wins[1], MATCH_NAMES[match_n - 1]])
	var rec := _record_get()
	if not rec.is_empty() and (rec[0] + rec[1]) > 0:
		info.append("%s ile: %d galibiyet, %d yenilgi" % [_record_key(), rec[0], rec[1]])
	for k in info.size():
		var iy := 320.0 if info.size() == 1 else 312.0 + k * 15.0
		o.draw_string(font_b, Vector2(r.position.x, iy), info[k], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, GOLD if k == 0 else Color(GOLD, 0.8))
	var again := "Tekrar oyna"
	if match_n > 1:
		again = ("Sonraki frame" if _snooker() else "Sonraki oyun") if not match_over else "Yeni maç"
	_btn(o, Rect2(330, 340, 170, 46), again, "again", false, 17, true)
	if mode == "net":
		_btn(o, Rect2(510, 340, 120, 46), "Ayrıl", "net_leave", false, 17)
		return
	_btn(o, Rect2(510, 340, 120, 46), "Menü", "menu", false, 17)


# ================================================================ çevrimiçi (arkadaşla) — ağ katmanı scripts/net.gd
# Ev sahibi (koltuk 0) otoriter: kuralları o işletir. Vuran taraf yalnız vuruşu gönderir, iki taraf aynı fiziği hesaplar;
# vuruş bitince ev sahibi son konumları + kural durumunu yollar (s_result), misafir onları uygular (kayma güvenliği).

## Test: --net-host | --net-join=ADRES, --net-auto (kendi sıramı bot oynar), --net-games=N (N oyundan sonra çık)
func _net_args() -> void:
	var ua := OS.get_cmdline_user_args()
	var join := ""
	for a in ua:
		if a == "--net-auto":
			net_auto = true
		elif a.begins_with("--net-power="):
			power_seconds_pref = PowerShotClock.valid_seconds(int(a.substr(12)))
			power_pref = true
		elif a.begins_with("--net-games="):
			net_games = int(a.substr(12))
		elif a.begins_with("--net-act="):
			net_test_act = a.substr(10)
		elif a.begins_with("--net-join="):
			join = a.substr(11)
		elif a.begins_with("--net-relay="):   # test: masa kodu sunucusu (ör. ws://127.0.0.1:8787); ev sahibi --net-code=KOD ile sabit kod
			net.relay_url = a.substr(12)
		elif a.begins_with("--net-code="):
			net_test_code = a.substr(11)
	var via_relay := false
	for a in ua:
		if a.begins_with("--net-relay="):
			via_relay = true
	if ua.has("--steam-check"):   # test: dışa aktarılmış exe'de eklenti yüklendi mi (Steam'i başlatmaz)
		print("STEAM_EXT singleton=%s peer=%s" % [Engine.has_singleton("Steam"), ClassDB.class_exists("SteamMultiplayerPeer")])
		get_tree().quit()
		return
	if ua.has("--net-host"):
		st = St.MENU
		net_panel = true
		if not (net.host_code(net_test_code) if via_relay else net.host_ip()):
			print("NET_FAIL ", net.status)
			get_tree().quit(1)
		print("NET_HOSTING")
	elif join != "":
		st = St.MENU
		net_panel = true
		if via_relay:
			net.join_code(join)
		else:
			net.join_ip(join)


func _net_button(id: String) -> void:
	if id.begins_with("net_inv:"):
		var f: Dictionary = friends[int(id.substr(8))]
		if net.invite_user(int(f["id"])):
			invited[f["id"]] = true
			net.status = "%s davet edildi — Steam sohbetinden kabul etmeli." % f["name"]
		else:
			net.status = "Davet gönderilemedi (%s)." % f["name"]
		return
	match id:
		"net_invite":
			friends = net.friends_list()
			friends_page = 0
			net_friends = true
		"net_frefresh":
			friends = net.friends_list()
			friends_page = clampi(friends_page, 0, maxi(0, (friends.size() - 1) / 6))
		"net_fclose":
			net_friends = false
		"net_fprev":
			friends_page = maxi(0, friends_page - 1)
		"net_fnext":
			friends_page = mini(friends_page + 1, maxi(0, (friends.size() - 1) / 6))
		"net_overlay":
			net.invite_overlay()
		"net_accept":
			var l := net.invite_lobby
			net.invite_lobby = 0
			if net.mode == "" and l != 0:
				net.join_steam(l)
		"net_open":
			net_panel = true
			if net.mode == "":
				net.status = ""
		"net_back":
			if net.mode != "":
				net.leave()
			net.status = ""
			net_panel = false
		"net_host_steam":
			net.host_steam()
		"net_host_ip":
			net.host_ip()
		"net_host_code":
			net.host_code()
		"net_join_ip":
			if net.mode == "" and ip_edit.text.strip_edges() != "":
				ip_edit.release_focus()
				if net.relay_ok() and RelayPeer.looks_like_code(ip_edit.text):
					net.join_code(ip_edit.text)
				else:
					net.join_ip(ip_edit.text)
		"net_cancel":
			net.leave()
			net.status = ""
			net_friends = false
			invited.clear()
		"net_leave":
			_net_to_menu("Masadan ayrıldın.")
		"net_resume":
			net_pop = false
		"net_concede":
			_net_concede()
		"menu":
			net_pop = not net_pop   # çevrimiçide oyun durmaz: küçük menü
		"again":
			if my_seat == 0:
				_new_game("net")
			elif net.connected():
				net.c_cmd.rpc_id(1, "again")
				_show_toast("Ev sahibine iletildi")


func _net_changed() -> void:
	print("NET_STATUS mode=%s %s" % [net.mode, net.status])
	if net.mode in ["opening", "client"] and mode != "net" and st != St.MENU:
		# Steam daveti kabul edildi: hangi ekrandaysak masaya bağlanma paneline geç (eski oyun bırakılır)
		bot_gen += 1
		_end_drag()
		st = St.MENU
		menu_from = -1
	if net.mode in ["opening", "client"] and mode != "net":
		net_panel = true
	overlay.queue_redraw()


## Oyun açıkken Steam daveti geldi: menüdeysek "Arkadaşla oyna" paneli açılır (Katıl düğmesi), oyundaysak bildirim
func _net_invited() -> void:
	print("NET_INVITE from=%s lobby=%d" % [net.invite_from, net.invite_lobby])
	if net.mode != "":
		return
	if st == St.MENU or st == St.OVER or mode == "practice":
		_end_drag()
		bot_gen += 1
		st = St.MENU
		menu_from = -1
		net_panel = true
		net_friends = false
	else:
		_show_toast("%s seni davet etti — Menü → Arkadaşla oyna" % net.invite_from)
	_play("turn", 0.5, 1.0)
	overlay.queue_redraw()


func _net_can_join() -> bool:
	return net.mode == "" and not autoplay


## Ev sahibi: misafir bağlandı ve sürümü uygun → oyun başlar (tür ve kırmızı sayısı ev sahibinin seçimi)
func _net_guest_ready() -> void:
	print("NET_GUEST ", net.peer_name)
	match_over = true
	_new_game("net")


func _net_peer_lost() -> void:
	if net.mode == "":
		return   # zaten ayrıldık (ENet iki sinyal birden verir)
	print("NET_PEER_LOST seat=%d" % my_seat)
	if net_games > 0:
		if bot_task != -1:
			WorkerThreadPool.wait_for_task_completion(bot_task)
			bot_task = -1
		get_tree().quit()
		return
	if mode == "net" and st != St.MENU:
		_net_to_menu("Rakip masadan ayrıldı.")
	elif net.mode == "host":
		net.status = "Arkadaşın ayrıldı. Yeniden davet edebilirsin."
	else:
		net.leave()
		net.status = "Bağlantı koptu."
	overlay.queue_redraw()


func _net_kicked(why: String) -> void:
	_net_to_menu(why)


func _net_to_menu(msg: String) -> void:
	_end_drag()
	net_friends = false
	bot_gen += 1
	if bot_task != -1:
		WorkerThreadPool.wait_for_task_completion(bot_task)
		bot_task = -1
	net.leave()
	mode = ""
	net_pop = false
	net_queue.clear()
	st = St.MENU
	menu_from = -1
	net_panel = true
	net.status = msg
	print("NET_MENU seat=%d %s" % [my_seat, msg])
	if net_auto:
		get_tree().create_timer(1.5).timeout.connect(get_tree().quit)   # test
	overlay.queue_redraw()


## Pes et: ev sahibi kendisi bitirir, misafir ev sahibine bildirir (sonuç s_over ile gelir)
func _net_concede() -> void:
	net_pop = false
	if st == St.OVER or mode != "net":
		return
	if my_seat == 0:
		_concede(0)
	elif net.connected():
		net.c_cmd.rpc_id(1, "concede")


func _net_guest_cmd(cmd: String) -> void:
	if mode != "net":
		return
	if cmd == "concede" and st != St.OVER:
		_concede(1)
	elif cmd == "again" and st == St.OVER:
		_new_game("net")
	elif st == St.WAIT and not foul_pend.is_empty() and rules.current == 1:
		if _net_power():
			var fields := cmd.split(":")
			if fields.size() == 4 and fields[0] == "pchoice" and int(fields[1]) == power_epoch and int(fields[2]) == power_turn and fields[3] in foul_pend["options"]:
				_apply_choice(fields[3])
		elif cmd.begins_with("choice:"):
			_apply_choice(cmd.substr(7))


## 10 Hz izleme paketi: sıra bendeyken ıstakanın yönü, güç çekişi, falso, top elde iken beyazın yeri
func _net_watch_data() -> Dictionary:
	if mode != "net":
		return {}
	var d := {}
	if _net_power() and my_seat == 0 and _power_can_run():
		d = {"q": net_seq, "pe": power_epoch, "pt": power_turn, "rem": shot_clock.left_us(Time.get_ticks_usec())}
	if rules.current == my_seat:
		if st == St.AIM or (st == St.BOT and bot_phase >= 1):
			d.merge({"q": net_seq, "a": aim_dir, "p": power if (dragging or st == St.BOT) else 0.0, "t": tip, "pl": false, "k": call_pocket}, true)
		elif st == St.PLACE:
			d.merge({"q": net_seq, "a": aim_dir, "p": 0.0, "t": tip, "pl": true, "c": sim.pos[0]}, true)
	if _net_power() and not d.is_empty():
		d["pe"] = power_epoch
		d["pt"] = power_turn
		if my_seat == 1 and not power_ready:
			return {}
	return d


func _net_apply_watch(d: Dictionary) -> void:
	if mode != "net" or int(d.get("q", -1)) != net_seq:
		return
	if _net_power():
		if not _power_packet(d):
			return
		if my_seat == 1 and power_ready and d.has("rem"):
			var next_deadline := Time.get_ticks_usec() + clampi(int(d["rem"]), 0, power_seconds * PowerShotClock.USEC)
			power_guest_end_us = mini(power_guest_end_us, next_deadline)
		if not (d.get("a") is Vector2 and d.get("t") is Vector2 and d.get("pl") is bool and (d.get("p") is float or d.get("p") is int)):
			return
		if not d["a"].is_finite() or not d["t"].is_finite() or not is_finite(float(d["p"])):
			return
		if d["pl"] and not _power_legal_cue(d.get("c")):
			return
	if st != St.REMOTE:
		return
	remote_aim = d["a"]
	remote_power = clampf(float(d["p"]), 0.0, 1.0) if _net_power() else d["p"]
	tip = (d["t"] as Vector2).limit_length(1.0) if _net_power() else d["t"]
	remote_place = d["pl"]
	call_pocket = int(d.get("k", -1))
	if remote_place:
		sim.pos[0] = d["c"]
		_sync_ball(0)
		queue_redraw()
	if not remote_seen:
		aim_dir = remote_aim
		_update_aim()
		remote_seen = true
	overlay.queue_redraw()


## Rakibin vuruşu (ev sahibinde hemen; misafirde sıraya girer, _net_pump işler)
func _power_packet(d: Dictionary) -> bool:
	return d.get("pe") is int and d.get("pt") is int and d["pe"] == power_epoch and d["pt"] == power_turn


func _power_legal_cue(c: Variant) -> bool:
	if not c is Vector2 or not c.is_finite():
		return false
	if place_zone == GameRules.Zone.NONE:
		return c.distance_squared_to(power_place_anchor) < 1e-10
	return rules.in_zone(sim, c, place_zone) and sim.is_free(c, 0)


func _net_power_shot(d: Dictionary) -> void:
	if not _power_packet(d) or int(d.get("q", -1)) != net_seq:
		return
	if my_seat == 0:
		if st != St.REMOTE or rules.current != 1 or _power_tick(Time.get_ticks_usec()):
			return
		if not _power_legal_cue(d.get("c")) or not d.get("d") is Vector2 or not d["d"].is_finite() or absf(d["d"].length_squared() - 1.0) > 0.01:
			return
		for k in ["pw", "sd", "vt"]:
			if not (d.get(k) is float or d.get(k) is int) or not is_finite(float(d[k])):
				return
		var pocket := int(d.get("call", -1))
		if _eight_only() and (pocket < 0 or pocket >= sim.pockets.size()):
			return
		var p := float(d["pw"])
		if p <= 0.02 or p > 1.0 or absf(float(d["sd"])) > 0.5001 or absf(float(d["vt"])) > 0.5001:
			return
		var dir: Vector2 = d["d"]
		var tv := Vector2(float(d["sd"]), -float(d["vt"])) * 2.0
		tv = tv.limit_length(1.0)
		sim.pos[0] = d["c"]
		tv.y = minf(tv.y, _draw_limit(dir))
		var accepted := {"pe": power_epoch, "pt": power_turn, "q": net_seq, "seat": 1,
			"c": sim.pos[0], "d": dir, "v": _pw_to_speed(p), "pw": p, "sd": tv.x * 0.5,
			"vt": -tv.y * 0.5, "call": pocket}
		shot_clock.pause(Time.get_ticks_usec())
		net.send_shot(accepted)
		_net_apply_shot(accepted)
		print("NET_POWER_ACCEPT q=%d turn=%d shooter=1" % [net_seq, power_turn])
	else:
		var who := int(d.get("seat", -1))
		if who != rules.current or not ((who == 0 and st == St.REMOTE) or (who == 1 and st == St.WAIT and power_waiting_shot)):
			return
		power_waiting_shot = false
		# Sunucu onayından önce misafir kendi vuruşunu simüle etmez.
		st = St.REMOTE
		_net_apply_shot(d)


func _net_remote_shot(d: Dictionary) -> void:
	if mode != "net":
		return
	if _net_power():
		_net_power_shot(d)
		return
	if my_seat == 1:
		net_queue.append(["shot", d])
		return
	_net_apply_shot(d)


func _net_apply_shot(d: Dictionary) -> void:
	if st != St.REMOTE or int(d["q"]) != net_seq:
		print("NET_WARN seat=%d vuruş reddedildi q=%d beklenen=%d st=%d" % [my_seat, int(d["q"]), net_seq, st])
		return
	sim.pos[0] = d["c"]
	_sync_ball(0)
	aim_dir = d["d"]
	remote_place = false
	shot_call = int(d.get("call", -1))
	call_pocket = shot_call
	_do_shot(d["d"], d["v"], d["sd"], d["vt"], d["pw"])


func _net_client_start(d: Dictionary) -> void:
	if net.mode != "client":
		return
	_close_player_form(false)
	print("NET_START guest game=%s reds=%d" % [d["game"], int(d["reds"])])
	_end_drag()
	_new_game("net", d)


func _net_client_result(d: Dictionary) -> void:
	if mode != "net":
		return
	if not _net_power():
		net_queue.append(["result", d])
		return
	if int(d.get("pe", -1)) != power_epoch or int(d.get("q", -1)) != net_seq:
		return
	if d.get("power_turn", false):
		var tag := int(d.get("pt", -1))
		if tag != power_turn + 1:
			return
		power_turn = tag
		power_ready = true
		power_guest_end_us = Time.get_ticks_usec() + clampi(int(d.get("rem", 0)), 0, power_seconds * PowerShotClock.USEC)
		overlay.queue_redraw()
		return
	if not _power_packet(d):
		return
	if d.has("choice"):
		if not foul_pend.is_empty() and power_closed_turn == power_turn:
			_net_apply_result(d)
		return
	if power_closed_turn >= power_turn or not d.get("res") is Dictionary:
		return
	power_closed_turn = power_turn
	power_ready = false
	power_waiting_shot = false
	_end_drag()
	cue_grab = false
	spin_drag = false
	if d["res"].get("clock_foul", false):
		shot_pots.clear()
		shot_snap = {}
		print("NET_POWER_TIMEOUT q=%d turn=%d shooter=%d" % [net_seq, power_turn, int(d["shooter"])])
	elif d.has("pots"):
		shot_pots.assign(d["pots"])
	# Yeni saati yerel fizik kuyruğunda bekletme; güvenilir ev sahibi sonucuna geç.
	_net_apply_result(d)


func _net_client_over(d: Dictionary) -> void:
	if mode != "net":
		return
	net_queue.clear()
	sim.moving = false
	sim.events.clear()
	_net_set_state(d)
	_sync_all()
	_finish(int(d["w"]), str(d["why"]))


## Misafir: gelen sonuçlar/vuruşlar sırayla, yerel durum hazır oldukça işlenir
func _net_pump(dt: float) -> void:
	while not net_queue.is_empty():
		var m: Array = net_queue[0]
		var d: Dictionary = m[1]
		if m[0] == "result":
			if st == St.ROLLING:
				net_lag += dt
				if net_lag < (4.0 if net_games == 0 else 120.0):
					return   # yerel fizik bitsin (görüntü), çok gecikirse sonuca atla
			elif st != St.WAIT:
				return
			net_queue.pop_front()
			_net_apply_result(d)
		else:
			if int(d["q"]) < net_seq:
				net_queue.pop_front()
				continue
			if st != St.REMOTE:
				return
			net_queue.pop_front()
			_net_apply_shot(d)


func _net_apply_result(d: Dictionary) -> void:
	if d.has("choice"):
		# ev sahibinin faul sonrası seçim sonucu (kim seçmiş olursa olsun)
		_net_set_state(d)
		print("NET_CHOICE q=%d %s hash=%d" % [int(d["q"]), str(d["choice"]), _net_hash()])
		_after_choice(str(d["choice"]), int(d["zone"]))
		return
	if int(d["q"]) != net_seq:
		print("NET_WARN guest sonuç sırası q=%d yerel=%d" % [int(d["q"]), net_seq])
	if st == St.WAIT and not d.get("res", {}).get("clock_foul", false):
		var raw: Dictionary = d["raw"]
		var mine := _net_sim_state()
		if raw["pos"] != mine["pos"] or raw["on"] != mine["on"]:
			net_drift += 1
			print("NET_DRIFT q=%d" % int(d["q"]))
	elif not d.get("res", {}).get("clock_foul", false):
		print("NET_SKIP q=%d (yerel fizik gecikti, sonuca atlandı)" % int(d["q"]))
	sim.moving = false
	sim.events.clear()
	_net_set_state(d)
	net_lag = 0.0
	print("NET_RESULT q=%d hash=%d %s" % [int(d["q"]), _net_hash(), _state_str()])
	_after_result(d["res"], int(d["shooter"]))


func _net_sim_state() -> Dictionary:
	return {"pos": sim.pos.duplicate(), "vel": sim.vel.duplicate(), "spin": sim.spin.duplicate(), "on": sim.on_table.duplicate()}


## Masa + kurallar + istatistik (+ extra alanlar) — s_start, s_result, s_over hepsi bunu taşır
func _net_state(extra: Dictionary) -> Dictionary:
	var d := _net_sim_state()
	d["rules"] = _rules_state()
	d["stats"] = [stat_shots.duplicate(), stat_pots.duplicate()]
	d.merge(extra, true)
	return d


func _rules_state() -> Dictionary:
	var d := {}
	for p in rules.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v = rules.get(p["name"])
			d[p["name"]] = v.duplicate(true) if v is Array else v
	return d


func _net_set_state(d: Dictionary) -> void:
	sim.pos.assign(d["pos"])
	sim.vel.assign(d["vel"])
	sim.spin.assign(d["spin"])
	sim.on_table.assign(d["on"])
	sim.moving = false
	var rs: Dictionary = d["rules"]
	for k in rs:
		var cur = rules.get(k)
		if cur is Array:
			(cur as Array).assign(rs[k])
		else:
			rules.set(k, rs[k])
	if d.has("stats"):
		stat_shots = (d["stats"][0] as Array).duplicate()
		stat_pots = (d["stats"][1] as Array).duplicate()
	_sync_all()


func _net_hash() -> int:
	return hash(str(sim.pos) + str(sim.on_table) + str(_rules_state()))


## Test (--net-games): oyun bitti → ev sahibi yenisini açar; hepsi bitince iki taraf çıkar
func _net_test_next() -> void:
	net_done += 1
	if net_done >= net_games:
		print("NET_TEST_DONE seat=%d games=%d drift=%d" % [my_seat, net_done, net_drift])
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()
		return
	if my_seat == 0:
		await get_tree().create_timer(0.3).timeout
		if mode == "net" and st == St.OVER:
			_new_game("net")


func _draw_net_panel(o: Node2D) -> void:
	o.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.03, 0.02, 0.01, 0.72))
	var ph := 62.0 + (36.0 if game_id == "snooker" and net.mode in ["", "host"] else 0.0) + (94.0 if net.mode in ["", "host"] else 0.0)
	if net.mode == "":
		ph += (70.0 if net.steam_ok else 24.0) + 86.0 + (50.0 if net.invite_lobby != 0 else 0.0)
	elif net.mode == "host":
		ph += (48.0 if net.can_invite() else 0.0) + 72.0
	else:
		ph += 72.0
	ph += (56.0 if net.status != "" else 8.0) + 50.0
	var r := Rect2(290, 52, 380, ph)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("241911")
	sb.set_corner_radius_all(16)
	sb.border_color = Color("6b4a22")
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 18
	o.draw_style_box(sb, r)
	o.draw_string(font_b, Vector2(r.position.x, 96), "Arkadaşla oyna", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 28, GOLD)
	var y := 114.0
	if net.mode in ["", "host"]:
		var snk := game_id == "snooker"
		_game_card(o, Rect2(330, y, 146, 58), "8 Top", "g_pool", not snk)
		_game_card(o, Rect2(484, y, 146, 58), "Snooker", "g_snooker", snk)
		y += 64.0
		if snk:
			o.draw_string(font, Vector2(330, y + 19), "Kırmızı:", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.7))
			for i in 3:
				var n: int = reds_opts[i]
				_btn(o, Rect2(400 + i * 78, y, 72, 26), str(n), "r%d" % n, reds_n == n, 14)
			y += 36.0
		# maç uzunluğu: ev sahibi seçer (s_start "mn" ile karşıya gider)
		o.draw_string(font, Vector2(330, y + 18), "Maç:", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(CREAM, 0.7))
		for i in 4:
			_btn(o, Rect2(400 + i * 58, y, 54, 24), MATCH_NAMES[i], "m%d" % (i + 1), match_n == i + 1, 13)
		y += 30.0
	if net.mode == "":
		if net.invite_lobby != 0:
			_btn(o, Rect2(330, y, 300, 42), "%s seni davet etti — Katıl" % net.invite_from, "net_accept", false, 16, true)
			y += 50.0
		if net.steam_ok:
			_btn(o, Rect2(330, y, 300, 40), "Masa kur (Steam)", "net_host_steam", false, 17, net.invite_lobby == 0)
			y += 44.0
			o.draw_string(font, Vector2(330, y + 12), "Arkadaşın davetini Steam'den kabul edince oyun başlar", HORIZONTAL_ALIGNMENT_CENTER, 300, 12, Color(CREAM, 0.6))
			y += 26.0
		elif not net.relay_ok():
			o.draw_string(font, Vector2(330, y + 12), "Steam kapalı: aynı ağda IP adresiyle oynanır", HORIZONTAL_ALIGNMENT_CENTER, 300, 12, Color(CREAM, 0.6))
			y += 24.0
		if net.relay_ok():
			# masa kodu: her yerden çalışır (port/VPN gerekmez); IP yedek olarak yanında
			_btn(o, Rect2(330, y, 196, 36), "Masa kur (kodla)", "net_host_code", false, 15, not net.steam_ok)
			_btn(o, Rect2(532, y, 98, 36), "IP ile", "net_host_ip", false, 14)
		else:
			_btn(o, Rect2(330, y, 300, 36), "Masa kur (IP ile)", "net_host_ip", false, 15, not net.steam_ok)
		y += 44.0
		ip_want = true
		ip_edit.position = Vector2(330, y)
		ip_edit.size = Vector2(190, 32)
		_btn(o, Rect2(526, y, 104, 32), "Katıl", "net_join_ip", false, 15)
		y += 42.0
	elif net.mode == "host":
		if net.can_invite():
			_btn(o, Rect2(330, y, 300, 40), "Arkadaşını davet et", "net_invite", false, 17, true)
			y += 48.0
		var rc := net.room_code()
		if rc != "":
			o.draw_string(font, Vector2(330, y + 12), "Masa kodu", HORIZONTAL_ALIGNMENT_CENTER, 300, 12, Color(CREAM, 0.6))
			o.draw_string(font_b, Vector2(330, y + 50), rc, HORIZONTAL_ALIGNMENT_CENTER, 300, 38, GOLD)
			y += 62.0
		o.draw_string(font_b, Vector2(330, y + 16), "Arkadaşın bekleniyor…", HORIZONTAL_ALIGNMENT_CENTER, 300, 15, CREAM)
		y += 30.0
		_btn(o, Rect2(330, y, 300, 34), "Masayı kapat", "net_cancel", false, 15)
		y += 42.0
	else:
		o.draw_string(font_b, Vector2(330, y + 16), "Bağlanılıyor…", HORIZONTAL_ALIGNMENT_CENTER, 300, 15, CREAM)
		y += 30.0
		_btn(o, Rect2(330, y, 300, 34), "Vazgeç", "net_cancel", false, 15)
		y += 42.0
	if net.status != "" and not (net.room_code() != "" and net.status.begins_with("Masa kodu")):   # kod zaten büyük yazılı
		o.draw_multiline_string(font, Vector2(330, y + 14), net.status, HORIZONTAL_ALIGNMENT_CENTER, 300, 13, 3, GOLD)
	_btn(o, Rect2(330, r.end.y - 50, 300, 34), "Geri", "net_back", false, 15)


## Steam arkadaş listesi (oyun içi): "Davet et" → Steam sohbetine davet gider (Steam katmanı gerekmez)
func _draw_net_friends(o: Node2D) -> void:
	o.draw_rect(Rect2(Vector2.ZERO, VIEW), Color(0.03, 0.02, 0.01, 0.72))
	var r := Rect2(270, 52, 420, 470)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("241911")
	sb.set_corner_radius_all(16)
	sb.border_color = Color("6b4a22")
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 18
	o.draw_style_box(sb, r)
	o.draw_string(font_b, Vector2(r.position.x, 90), "Arkadaşını davet et", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, GOLD)
	var y := 104.0
	if friends.is_empty():
		o.draw_multiline_string(font, Vector2(300, 150), "Çevrimiçi Steam arkadaşı bulunamadı. Arkadaşın Steam'de çevrimiçi olmalı; sonra Yenile.",
				HORIZONTAL_ALIGNMENT_CENTER, 360, 14, 3, Color(CREAM, 0.7))
	var pages := maxi(1, (friends.size() + 5) / 6)
	for k in 6:
		var i := friends_page * 6 + k
		if i >= friends.size():
			break
		var f: Dictionary = friends[i]
		var row := Rect2(290, y, 380, 40)
		_panel(o, row, Color("2e2115"), 8)
		o.draw_string(font_b, Vector2(304, y + 18), str(f["name"]), HORIZONTAL_ALIGNMENT_LEFT, 250, 15, CREAM)
		var sub := "Oyunda (Spacewar)" if f["here"] else ("Çevrimiçi" if int(f["st"]) == 1 else "Uzakta / meşgul")
		o.draw_string(font, Vector2(304, y + 33), sub, HORIZONTAL_ALIGNMENT_LEFT, 250, 11, GOLD if f["here"] else Color(CREAM, 0.55))
		var done: bool = invited.has(f["id"])
		_btn(o, Rect2(572, y + 6, 90, 28), "Gönderildi" if done else "Davet et", "net_inv:%d" % i, done, 13, not done and f["here"])
		y += 46.0
	var by := r.end.y - 92.0
	if net.status != "":
		o.draw_multiline_string(font, Vector2(290, by - 18), net.status, HORIZONTAL_ALIGNMENT_CENTER, 380, 12, 2, GOLD)
	if pages > 1:
		_btn(o, Rect2(290, by + 10, 40, 30), "◀", "net_fprev", false, 14)
		o.draw_string(font, Vector2(330, by + 30), "%d / %d" % [friends_page + 1, pages], HORIZONTAL_ALIGNMENT_CENTER, 60, 13, Color(CREAM, 0.7))
		_btn(o, Rect2(390, by + 10, 40, 30), "▶", "net_fnext", false, 14)
	_btn(o, Rect2(450, by + 10, 100, 30), "Yenile", "net_frefresh", false, 14)
	_btn(o, Rect2(560, by + 10, 110, 30), "Steam penceresi", "net_overlay", false, 12)
	_btn(o, Rect2(290, by + 48, 380, 32), "Geri", "net_fclose", false, 15)


func _draw_net_pop(o: Node2D) -> void:
	o.draw_rect(Rect2(Vector2(0, HUD_H), VIEW), Color(0.03, 0.02, 0.01, 0.45))
	var r := Rect2(360, 160, 240, 200)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("241911")
	sb.set_corner_radius_all(14)
	sb.border_color = Color("6b4a22")
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 14
	o.draw_style_box(sb, r)
	o.draw_string(font, Vector2(r.position.x, r.position.y + 28), "Oyun sürüyor", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, Color(CREAM, 0.6))
	_btn(o, Rect2(380, 200, 200, 40), "Devam et", "net_resume", false, 17, true)
	_btn(o, Rect2(380, 248, 200, 40), "Pes et", "net_concede", false, 16)
	_btn(o, Rect2(380, 296, 200, 40), "Masadan ayrıl", "net_leave", false, 16)
	_draw_cue_selector(o)


# ================================================================ test: otomatik ekran görüntüsü
# godot --path . -- --shot=C:/yol/x.png --scene=menu|aim|break|spread

## Test kancası (yalnız --scene=over): makul sahte istatistik
func _fake_stats() -> void:
	var a := MatchStats._blank()
	var b := MatchStats._blank()
	a.merge({"balls": 7, "pot_ok": 19, "pot_n": 26, "long_ok": 4, "long_n": 9, "safe_ok": 5, "safe_n": 8, "fouls": 1, "foul_pts": 4,
			"visits": 14, "vis_sum": 72, "shots": 41, "t_sum": 41 * 11300, "pts": 72, "best_brk": 34, "n50": 0, "n100": 0}, true)
	b.merge({"balls": 5, "pot_ok": 12, "pot_n": 22, "long_ok": 2, "long_n": 8, "safe_ok": 3, "safe_n": 9, "fouls": 3, "foul_pts": 12,
			"visits": 14, "vis_sum": 45, "shots": 38, "t_sum": 38 * 8700, "pts": 45, "best_brk": 18, "n50": 0, "n100": 0}, true)
	if not _snooker():
		a.merge({"best_brk": 4, "pot_ok": 7, "pot_n": 11, "long_ok": 2, "long_n": 4, "visits": 8, "shots": 14, "t_sum": 14 * 10200}, true)
		b.merge({"best_brk": 3, "pot_ok": 5, "pot_n": 12, "long_ok": 1, "long_n": 4, "visits": 8, "shots": 13, "t_sum": 13 * 8700}, true)
	mstats.f = [a, b]
	mstats.merged = true
	mstats.frame_ms = 1471000
	if match_n > 1:
		mstats.m = [a.duplicate(), b.duplicate()]
		for k in a:
			if k != "best_brk":
				mstats.m[0][k] = a[k] * 2
				mstats.m[1][k] = b[k] * 2 + (1 if k == "fouls" else 0)
		mstats.m[0]["n50"] = 1
		mstats.m[0]["best_brk"] = 52
		mstats.match_ms = 3125000


func _autoshot() -> void:
	if OS.get_cmdline_user_args().has("--game=tavla"):
		_go_tavla.call_deferred()   # tavla ayrı sahne (scenes/tavla.tscn); --shot/--selfplay onu okur
		return
	var path := ""
	var scene := "menu"
	for a in OS.get_cmdline_user_args():
		if a == "--snooker" or a == "--game=snooker":
			game_id = "snooker"
		elif a == "--game=pool":
			game_id = "pool"
		elif a.begins_with("--reds="):
			reds_n = int(a.substr(7))
		elif a.begins_with("--match="):
			match_n = clampi(int(a.substr(8)), 1, 4)
		if a.begins_with("--shot="):
			path = a.substr(7)
		elif a.begins_with("--scene="):
			scene = a.substr(8)
	if OS.get_cmdline_user_args().has("--selfplay"):
		autoplay = true
		var ua := OS.get_cmdline_user_args()
		if not (ua.has("--snooker") or ua.has("--game=snooker")):
			game_id = "pool"   # kayıtlı tercih ne olursa olsun: argümansız selfplay 8 top
		for a in ua:
			if a.begins_with("--level="):   # test: bot zorluğu 0-3 (Pro=3); oyun içi iş parçacığı yolunu dener
				skill_i = clampi(int(a.substr(8)), 0, 3)
		_new_game("bot")
		return
	if path != "":
		rng.seed = 20261125   # ekran görüntüleri karşılaştırılabilir olsun
	if path == "":
		return
	match scene:
		"cueover":   # ıstakanın arkasında top: ıstaka kalkıp üstünden geçmeli (yakın çekim)
			_new_game("practice")
			for i in range(1, sim.pos.size()):
				sim.on_table[i] = false
			sim.pos[0] = Vector2(0.0, 0.0)
			sim.on_table[1] = true
			sim.pos[1] = Vector2(-0.09, 0.004)
			sim.on_table[2] = true
			sim.pos[2] = Vector2(-0.30, -0.006)
			sim.on_table[3] = true
			sim.pos[3] = Vector2(0.6, 0.0)
			st = St.AIM
			aim_dir = Vector2.RIGHT
			_update_aim()
			view.zoom_t = 3.0
			view.focus_on(Vector2(-0.15, 0.0))
			view.zoom = view.zoom_t
			view.center = view.center_t
			view._apply_camera()
			_sync_all()
		"netmenu", "nethost":   # "Arkadaşla oyna" paneli (masa kodu düğmeleri) / kod bekleyen ev sahibi; sunucuya bağlanmaz
			if net.relay_url == "":
				net.relay_url = "wss://ornek.invalid"
			ip_edit.placeholder_text = "Masa kodu ya da IP"
			ip_edit.text = ""
			st = St.MENU
			net_panel = true
			if scene == "nethost":
				net.relay = RelayPeer.new()
				net.relay.host = true
				net.relay.hosted = true
				net.relay.code = "KX7P"
				net.mode = "host"
				net.status = "Masa kodu: KX7P — arkadaşın bu kodu yazıp Katıl'a bassın."
				net.shown_code = "KX7P"
		"place":
			_new_game("local")
			st = St.PLACE
			sim.pos[0] = Vector2(-HX * 0.7, 0.2)
			toast_t = 0.0
			_sync_all()
		"over":
			_new_game("bot")
			st = St.OVER
			if match_n > 1:
				match_wins = [2, 1]
			if _snooker():
				(rules as Snooker).scores = [72, 45]
				(rules as Snooker).best_brk = [34, 18]
				stat_shots = [41, 38]
				stat_pots = [19, 12]
				winner_text = "Kazandın!\n72 – 45"
			else:
				winner_text = "Kazandın!\n(8 numarayı köşeye soktun)"
			_fake_stats()
			_sync_all()
		"choice":   # snooker faulü + miss sonrası seçim; beyaz banda yapışık (falso alt yarısı kapalı)
			_new_game("bot")
			rules.current = 0
			(rules as Snooker).free_ball = true
			foul_pend = {"offender": 1, "options": ["play", "again", "replace"], "zone": 0, "miss": true, "free_ball": true}
			st = St.CHOICE
			_sync_all()
		"cushion":   # beyaz alt banda yapışık, nişan banttan uzağa: falsoda alt yarı kapalı
			_new_game("bot")
			rules.current = 0
			sim.pos[0] = Vector2(0.3, HY - R - 0.0005)
			aim_dir = Vector2(0.2, -1.0).normalized()
			tip = Vector2(0.0, 0.6)
			st = St.AIM
			_sync_all()
			_update_aim()
		"card":   # TV kartı (rakip düşünürken) + HUD frame saati; --card=<key> (varsayılan pot)
			_new_game("bot")
			bot_gen += 1
			if bot_task != -1:
				WorkerThreadPool.wait_for_task_completion(bot_task)
				bot_task = -1
			bot_out = {}
			_fake_stats()
			mstats.merged = false
			mstats.frame_start = Time.get_ticks_msec() - 754000   # 12:34
			if _snooker():
				(rules as Snooker).scores = [72, 45]
				(rules as Snooker).brk = 0
			var key := "pot"
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--card="):
					key = a.substr(7)
			rules.current = 1
			st = St.BOT
			bot_phase = 0
			bot_t = 0.0
			toast_t = 0.0
			card = _card_build(key, 0, 34 if key == "break" else 52)
			card_t = 3.0
			_sync_all()
		"stats":   # Tab katmanı (oyun içi)
			_new_game("bot")
			_fake_stats()
			mstats.merged = false
			stats_show = true
			rules.current = 0
			st = St.AIM
			_sync_all()
		"call":   # 8 top: grup bitti, hedef yalnız 8; seçili cepte altın halka (--call=-1: seçimsiz, soluk halkalar)
			_new_game("bot")
			rules.current = 0
			rules.is_break = false
			(rules as EightBall).groups = [1, 2]
			for b in range(1, 16):
				sim.on_table[b] = b == 8 or b == 10 or b == 12
			sim.pos[8] = Vector2(0.35, -0.12)
			sim.pos[10] = Vector2(0.7, 0.3)
			sim.pos[12] = Vector2(-0.3, 0.35)
			sim.pos[0] = Vector2(-0.5, 0.05)
			call_seat = 0
			call_pocket = 3
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--call="):
					call_pocket = int(a.substr(7))
			st = St.AIM
			aim_dir = (sim.pos[8] - sim.pos[0]).normalized()
			toast_t = 0.0
			_update_aim()
			_sync_all()
		"aim":
			_new_game("bot")
			if rules.current != 0:
				rules.current = 0
			sim.pos[0] = Vector2(-HX * 0.5, 0.15) if not _snooker() else Vector2(Snooker.BAULK_X - 0.1, 0.12)
			st = St.AIM
			aim_dir = (Vector2(HX * 0.5, 0.0) - sim.pos[0]).normalized()
			if _snooker():   # HUD'da seri topları görünsün
				(rules as Snooker).brk_balls = [[7, 6, 8, 6, 9, 5, 10, 6, 11, 6, 12, 4], [7, 2]]
				(rules as Snooker).scores = [53, 9]
			elif "--pots" in OS.get_cmdline_user_args():   # test kancası: açılışta top girmiş, masa açık
				for b in [2, 5, 11, 13]:
					sim.on_table[b] = false
				open_solids = [2, 5]
				open_spots = [11, 13]
				print("OPEN_POTS solids=%s spots=%s" % [str(open_solids), str(open_spots)])
			dragging = true
			power = 0.55
			tip = Vector2(0.35, -0.4)
			toast_t = 0.0
			if "--pots" in OS.get_cmdline_user_args() and not _snooker():
				_show_toast("Açılışta giren: 2 düz, 2 çizgili — masa açık")
			_update_aim()
			_sync_all()
		"netmenu", "netpanel":
			st = St.MENU
			net_panel = scene == "netpanel"
		"netfriends", "netinvite":
			# Steam'siz görünüm testi: sahte arkadaş listesi / gelen davet
			st = St.MENU
			net_panel = true
			if scene == "netfriends":
				net_friends = true
				for n in ["Ahmet", "Zeynep K.", "Mert", "Ayşe", "Can", "Deniz", "Ece", "Burak"]:
					friends.append({"id": friends.size() + 1, "name": n, "here": friends.size() < 2, "st": 1 if friends.size() % 3 else 3})
				invited[2] = true
				net.status = "Zeynep K. davet edildi — Steam sohbetinden kabul etmeli."
			else:
				net.invite_lobby = 1
				net.invite_from = "Ahmet"
		"netremote", "netpop":
			# çevrimiçi: rakibin nişanı izleniyor (bağlantı yok, yalnız görünüm)
			_new_game("local")
			mode = "net"
			my_seat = 0
			players = ["Murat", "Arkadaş"]
			rules.current = 1
			sim.pos[0] = Vector2(-HX * 0.5, 0.15) if not _snooker() else Vector2(Snooker.BAULK_X - 0.1, 0.12)
			st = St.REMOTE
			remote_seen = true
			aim_dir = (Vector2(HX * 0.5, 0.0) - sim.pos[0]).normalized()
			remote_aim = aim_dir
			power = 0.5
			remote_power = 0.5
			net_pop = scene == "netpop"
			toast_t = 0.0
			_update_aim()
			_sync_all()
		"snzoom":
			# nişan yakınlaştırması: hedef topun gideceği cep çerçevede mi (kullanıcı ekran görüntüsündeki durum)
			game_id = "snooker"
			_new_game("bot")
			rules.current = 0
			var red := Snooker.RED0
			for i in range(red + 1, sim.N):
				if i < red + 8:
					sim.on_table[i] = false
			sim.pos[0] = Vector2(0.45, -0.72)
			sim.pos[red] = Vector2(1.0, 0.05)
			var pa: Vector2 = sim.pocket_aim[3]
			var od := (pa - sim.pos[red]).normalized()
			aim_dir = (sim.pos[red] - od * 2.0 * R - sim.pos[0]).normalized()
			st = St.AIM
			toast_t = 0.0
			_update_aim()
			_aim_zoom()
			for p in _aim_points():
				view.ensure_visible(p, 0.1)
			view.zoom = view.zoom_t
			view.center = view.center_t
			view._apply_camera()
			_sync_all()
		"cuegrab":
			# ıstakadan tutma + sağ tuşla vuruş senaryosu (giriş fonksiyonları doğrudan çağrılır)
			_new_game("practice")
			sim.pos[0] = Vector2(-0.3, 0.1)
			st = St.AIM
			aim_dir = Vector2.RIGHT
			_update_aim()
			_sync_all()
			await get_tree().process_frame
			var pc := w2s(sim.pos[0] - aim_dir * 0.3)
			var front := w2s(sim.pos[0] + aim_dir * 0.3)
			print("CUEGRAB on_cue(ıstaka)=", _on_cue(pc), " on_cue(ön)=", _on_cue(front))
			mouse = pc
			_on_click()
			var grabbed := cue_grab
			mouse = w2s(sim.pos[0] + Vector2(0.0, 0.3))
			var mv := InputEventMouseMotion.new()
			mv.relative = Vector2(0, 40)
			_on_motion(mv)
			print("CUEGRAB tutuldu=", grabbed, " yeni yön=", aim_dir, " (beklenen ~(0,-1))")
			_on_release()
			print("CUEGRAB bırakınca tutma=", cue_grab, " durum AIM mi=", st == St.AIM)
			mouse = front
			_begin_pull(2)
			var pull := InputEventMouseMotion.new()
			pull.relative = -aim_dir * 140.0
			_on_motion(pull)
			print("CUEGRAB sağ tuş güç=", snappedf(power, 0.01), " (140 px → 0.5)")
			_release_pull()
			print("CUEGRAB vuruş oldu=", st == St.ROLLING)
			st = St.OVER
			winner_text = ""
		"settle":
			# toplar dururken görüntü sıçramamalı: yuvarlanırken / durma anı / 1 sn sonra üç kare + dönüş ölçümü
			_new_game("practice")
			sim.pos[0] = Vector2(-HX * 0.5, 0.05)
			for k in 12:
				await get_tree().process_frame
			_shoot((Vector2(HX * 0.5, 0.0) - sim.pos[0]).normalized(), 0.75, Vector2.ZERO)
			var shots := 0
			var t := 0.0
			var prev := []
			var max_jump := 0.0
			while shots < 3 and t < 25.0:
				await get_tree().process_frame
				t += get_process_delta_time()
				var cur := []
				for i in sim.N:
					cur.append(view.balls[i].global_transform.basis.get_rotation_quaternion())
				if prev.size() == cur.size():
					for i in range(1, sim.N):
						if sim.on_table[i] and sim.vel[i].length() < 0.01:
							max_jump = maxf(max_jump, (prev[i] as Quaternion).angle_to(cur[i]))
				prev = cur
				if (shots == 0 and t > 1.0) or (shots == 1 and st != St.ROLLING) or (shots == 2 and t > settle_t + 1.0):
					get_viewport().get_texture().get_image().save_png(path.get_basename() + "_%d.png" % (shots + 1))
					if shots == 1:
						settle_t = t
					shots += 1
			view.zoom_t = 3.0
			view.focus_on(sim.pos[8])
			for k in 40:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(path.get_basename() + "_4.png")
			print("SETTLE duran topta kare başı en büyük dönüş: ", snappedf(rad_to_deg(max_jump), 0.1), " derece (sıçrama yok: < 15)")
			get_tree().quit()
			return
		"seffafqa":
			await _seffaf_qa()
			get_tree().quit()
			return
		"bags":
			# 6 cebe sırasıyla 1..6 top (cep filesi testi)
			_new_game("practice")
			var n := 1
			for k in 6:
				for j in k + 1:
					if n < sim.N:
						sim.on_table[n] = false
						view.put_in_bag(n, k, sim.pockets[k])
						n += 1
			st = St.OVER
			winner_text = ""
			_sync_all()
		"break", "spread", "zoom":
			_new_game("practice")
			if _snooker():
				sim.pos[0] = Vector2(Snooker.BAULK_X, 0.2)
				sim.shoot((sim.pos[Snooker.RED0 + 14] + Vector2(0, 0.045) - sim.pos[0]).normalized(), 5.5, 0.0, 0.0)
			else:
				sim.pos[0] = Vector2(-HX * 0.5, 0.05)
				sim.shoot((Vector2(HX * 0.5, 0.0) - sim.pos[0]).normalized(), 6.3, 0.0, -0.05)
			sim.simulate(0.3 if scene == "break" else 30.0)
			sim.events.clear()
			if scene != "break":
				if not sim.on_table[0]:
					sim.on_table[0] = true
					sim.pos[0] = Vector2(-HX * 0.5, 0.0)
				mode = "bot"
				players = ["Sen", "Bot (Orta)"]
				if not _snooker():
					(rules as EightBall).groups = [1, 2]
				rules.current = 0
				st = St.AIM
				_aim_at_nearest()
				_update_aim()
				if scene == "zoom":
					view.zoom_t = 2.4
					view.focus_on(sim.pos[0])
					view.zoom = view.zoom_t
					view.center = view.center_t
					view._apply_camera()
			else:
				st = St.OVER   # çizim için donuk dursun
				winner_text = ""
			_sync_all()
	for k in 12:
		await get_tree().process_frame
	if scene == "break" or scene == "bags":
		st = St.ROLLING
		set_process(false)
		overlay.queue_redraw()
		await get_tree().process_frame
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	if pad_k > 1.0:
		_region_preview(img).save_png(path.get_basename() + "_masaustu.png")
	get_tree().quit()


## Test (-Sahne seffafqa): aç/kapa pencere boyu, bölgenin ıstakayı kapsaması, paydaki ıstakadan tutma. "SQA FAIL" satırı olmamalı.
func _seffaf_qa() -> void:
	var bad := 0
	seffaf = false
	_apply_seffaf()
	for k in 3:
		await get_tree().process_frame
	var s0 := DisplayServer.window_get_size()
	var p0 := DisplayServer.window_get_position()
	for cyc in 2:
		seffaf = true
		_apply_seffaf()
		for k in 3:
			await get_tree().process_frame
		var s1 := DisplayServer.window_get_size()
		var ir := _inner_rect()
		var ok1 := absi(s1.x - int(round(s0.x * SEFFAF_K))) <= 1 and ir.position.distance_to(Vector2(p0)) <= 1.5 and ir.size.distance_to(Vector2(s0)) <= 1.5
		print("SQA ", "OK  " if ok1 else "FAIL", " açınca pencere ", s0, " -> ", s1, " iç alan ", ir)
		bad += 0 if ok1 else 1
		seffaf = false
		_apply_seffaf()
		for k in 3:
			await get_tree().process_frame
		var ok2 := DisplayServer.window_get_size() == s0 and DisplayServer.window_get_position() == p0 and region_poly.is_empty()
		print("SQA ", "OK  " if ok2 else "FAIL", " kapatınca pencere ", DisplayServer.window_get_size(), " konum ", DisplayServer.window_get_position(), " (önce ", s0, " ", p0, ")")
		bad += 0 if ok2 else 1
	seffaf = true
	_apply_seffaf()
	_new_game("practice")
	st = St.AIM
	var spots := [Vector2(-HX + 0.1, 0.0), Vector2(HX - 0.1, 0.0), Vector2(0.0, -HY + 0.1), Vector2(0.0, HY - 0.1), Vector2(0.2, 0.1)]
	var out_n := 0
	var cut_n := 0
	for sp in spots:
		for d in 8:
			sim.pos[0] = sp
			aim_dir = Vector2.RIGHT.rotated(TAU * d / 8.0)
			_update_aim()
			_sync_all()
			view.show_cue(sim.pos[0], aim_dir, 0.0, 1.0)
			await get_tree().process_frame
			await get_tree().process_frame
			_update_region(true)
			var f := float(DisplayServer.window_get_size().x) / (VIEW.x * pad_k)
			var off := VIEW * (pad_k - 1.0) * 0.5
			var ol := view.cue_outline()
			var butt := (ol[2] + ol[3]) * 0.5   # sap ucu (tuval)
			var tipc := (ol[0] + ol[5]) * 0.5
			var winr := Rect2(-off, VIEW * pad_k)
			if not winr.has_point(butt):
				cut_n += 1   # ıstaka pencerenin dış sınırını aşıyor: orada kesilir (bilgi)
			# ıstakanın şeffaf paydaki (iç alan dışı, pencere içi) bir noktası
			var q := Vector2.INF
			for t in range(1, 41):   # t=0 sap ucunun tam sınırı: çokgen kenarında belirsiz
				var c := butt.lerp(tipc, t / 40.0)
				if winr.grow(-2.0).has_point(c) and not Rect2(Vector2.ZERO, VIEW).grow(2.0).has_point(c):
					q = c
					break
			if q == Vector2.INF:
				continue
			out_n += 1
			var inside := Geometry2D.is_point_in_polygon(((q + off) * f), region_poly)
			mouse = q
			var grab := _on_cue(mouse)
			var edge := _edge_at(mouse)
			var hud := _in_hud(mouse)
			if not (inside and grab and edge == Vector2i.ZERO and not hud):
				bad += 1
				print("SQA FAIL beyaz ", sp, " yön ", d, " bölgede=", inside, " tutulur=", grab, " kenar=", edge, " şerit=", hud, " nokta=", q)
	print("SQA ", "OK  " if out_n > 10 else "FAIL", " ıstakası şeffaf paya taşan durum: ", out_n, "/40 (hepsinde bölgede + tutulur)")
	print("SQA bilgi: ıstaka ucu pencerenin dış sınırında kesilen durum: ", cut_n, "/40")
	print("SQA SONUÇ: ", "HEPSİ GEÇTİ" if bad == 0 else "%d HATA" % bad)


## Test: pencere bölgesini ve saydamlığı bir "masaüstü" deseninin üstüne bindirir (gerçek ekranda ne görüneceğinin benzetimi)
func _region_preview(img: Image) -> Image:
	_update_region(true)
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var n := region_poly.size()
	for y in h:
		var fy := y + 0.5
		var xs: Array[float] = []
		for i in n:
			var a := region_poly[i]
			var b := region_poly[(i + 1) % n]
			if (a.y <= fy) != (b.y <= fy):
				xs.append(a.x + (fy - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var k := 0
		var inside := false
		for x in w:
			while k < xs.size() and xs[k] <= x + 0.5:
				inside = not inside
				k += 1
			var bg := Color(0.22, 0.42, 0.78) if ((x >> 5) + (y >> 5)) % 2 == 0 else Color(0.85, 0.86, 0.9)
			if inside:
				var c := img.get_pixel(x, y)
				bg = bg.lerp(Color(c.r, c.g, c.b), c.a)
			out.set_pixel(x, y, bg)
	return out


# ================================================================ şeffaf kenar
# Masanın çevresi şeffaf: pencere iç alanın (eski pencere) çevresine SEFFAF_K katına büyür, masa aynı piksel boyda kalır.
# Windows'ta yalnız bölge (iç alan + ıstaka silüeti) çizilir ve tıklama alır (SetWindowRgn); gerisi arkadaki uygulamaya geçer.
# Saydam arka plan (per-pixel) ayrıca açılır: sürücü destekliyorsa iç alandaki masa dışı da görünmez olur.

## Tavla sahnesine geç. Şeffaf kenar tavlada yok: pencere iç alana döner (ayar kaydedilmez; bilardoya dönünce yeniden uygulanır).
func _go_tavla() -> void:
	if bot_task >= 0:
		WorkerThreadPool.wait_for_task_completion(bot_task)
		bot_task = -1
	if seffaf:
		seffaf = false
		_apply_seffaf()
	get_tree().change_scene_to_file("res://scenes/tavla.tscn")


func _apply_seffaf() -> void:
	get_viewport().transparent_bg = seffaf
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, seffaf)
	if view != null:
		view.set_transparent(seffaf)
	var windowed := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED
	_set_pad(SEFFAF_K if seffaf and windowed else 1.0)


## İç alanın ekrandaki yeri (ekran pikseli)
func _inner_rect() -> Rect2:
	var sz := Vector2(DisplayServer.window_get_size())
	var pos := Vector2(DisplayServer.window_get_position())
	var inner := sz / pad_k
	return Rect2(pos + (sz - inner) * 0.5, inner)


## Pencereyi, iç alan aynı yerde ve boyda kalacak şekilde iç alanın k katına getir
func _set_pad(k: float) -> void:
	if not is_equal_approx(k, pad_k):
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
			var r := _inner_rect()
			var sz := Vector2i((r.size * k).round())
			var pos := Vector2i((r.get_center() - Vector2(sz) * 0.5).round())
			DisplayServer.window_set_min_size(Vector2i((Vector2(WIN_MIN) * k).round()))
			DisplayServer.window_set_size(sz)
			DisplayServer.window_set_position(pos)
		pad_k = k
		get_window().content_scale_size = Vector2i((VIEW * k).round())
		get_viewport().canvas_transform = Transform2D(0.0, VIEW * (k - 1.0) * 0.5)
		if view != null:
			view.set_pad(k)
	_update_region(true)
	if overlay != null:
		overlay.queue_redraw()


## Pencere bölgesi: iç alan ∪ ıstaka silüeti. Değişmediyse yeniden gönderilmez.
func _update_region(force: bool = false) -> void:
	if pad_k <= 1.0:
		if force or region_sig != "":
			region_sig = ""
			region_poly = PackedVector2Array()
			DisplayServer.window_set_mouse_passthrough(region_poly)
		return
	var off := VIEW * (pad_k - 1.0) * 0.5
	var box := Rect2(Vector2.ZERO, VIEW)   # yakınken de yalnız iç alan: masa şeffaf paya taşmaz, yalnız ıstaka taşar
	var poly := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)])
	if view != null:
		var cue := view.cue_outline()
		if cue.size() > 2:
			var best := -1.0
			for m in Geometry2D.merge_polygons(poly, cue):
				if Geometry2D.is_polygon_clockwise(m):
					continue   # delik
				var ar := _poly_area(m)
				if ar > best:
					best = ar
					poly = m
	var f := float(DisplayServer.window_get_size().x) / (VIEW.x * pad_k)   # tuval → pencere pikseli
	var px := PackedVector2Array()
	var sig := ""
	for p in poly:
		var q := ((p + off) * f).round()
		px.append(q)
		sig += "%d,%d;" % [int(q.x), int(q.y)]
	if force or sig != region_sig:
		region_sig = sig
		region_poly = px
		DisplayServer.window_set_mouse_passthrough(px)


func _poly_area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) * 0.5
