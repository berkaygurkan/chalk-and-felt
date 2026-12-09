class_name Snooker
extends GameRules
## Snooker kuralları (MVP, TASARIMCI/ozellikler/snooker.md §3): kırmızı → renk sırası, renklerin yerine konması,
## renk sırası (sarı → siyah), faul puanı rakibe (en az 4, en çok 7), beyaz cebe girerse D içinde elde,
## siyah eşitliğinde yeniden siyah. Renk seçimi otomatik: kırmızıdan sonra beyazın ilk değdiği renk.
## Top numaraları: 0 beyaz, 1 sarı, 2 yeşil, 3 kahve, 4 mavi, 5 pembe, 6 siyah, 7.. kırmızılar.

const BAULK_X := -1.0475           # baulk çizgisi (alt banttan 737 mm)
const D_R := 0.292                 # D yarıçapı
const SPOTS := [Vector2.ZERO, Vector2(-1.0475, 0.292), Vector2(-1.0475, -0.292), Vector2(-1.0475, 0.0),
		Vector2(0.0, 0.0), Vector2(0.892, 0.0), Vector2(1.4605, 0.0)]
const NAMES := ["Beyaz", "Sarı", "Yeşil", "Kahve", "Mavi", "Pembe", "Siyah", "Kırmızı"]
const RED0 := 7
const WANT_RED := 0
const WANT_COLOR := -1             # kırmızıdan sonra: herhangi bir renk
const MAX_SHOTS := 300             # sigorta: bu kadar vuruşta bitmeyen frame skora göre biter

var reds_n := 15
var want := WANT_RED               # 0 kırmızı, -1 herhangi renk, 1..6 sıradaki renk
var scores: Array[int] = [0, 0]
var brk := 0                       # süren seri
var best_brk: Array[int] = [0, 0]
var brk_balls: Array = [[], []]      # oyuncunun süren (ya da son) serisinde sırayla soktuğu toplar (HUD)
var shots := 0
var last_points := 0
var tie_respot := false
# v0.10 tam kurallar: serbest top, miss (+ "3 miss"), faulden sonra seçim, değen top / itme
const TOUCH_EPS := 0.0012          # beyaz ile top arası bu kadar (m) yakınsa "değen top"
var free_ball := false             # sıradaki vuruş serbest top
var miss_count: Array[int] = [0, 0]   # tam görüşte üst üste miss (3 = frame kaybı)
var pre_touch := -1                # vuruş öncesi beyazın değdiği top-on
var pre_touch_dir := Vector2.ZERO
var pre_need_snookers := false     # vuran vuruştan önce snooker'a muhtaçtı (miss verilmez)
var pre_full_view := true          # vuruştan önce en az bir top-on'un iki kenarı da görünüyordu


func _init(reds: int = 15) -> void:
	reds_n = reds


func table_id() -> String:
	return "snooker12"


static func is_red(n: int) -> bool:
	return n >= RED0


static func value_of(n: int) -> int:
	if n <= 0:
		return 0
	return 1 if n >= RED0 else n + 1


static func name_of(n: int) -> String:
	return NAMES[mini(n, RED0)]


func ball_value(n: int) -> int:
	return value_of(n)


func reset(first: int) -> void:
	current = first
	winner = -1
	is_break = true
	want = WANT_RED
	scores = [0, 0]
	brk = 0
	best_brk = [0, 0]
	brk_balls = [[], []]
	shots = 0
	last_points = 0
	tie_respot = false
	free_ball = false
	miss_count = [0, 0]
	pre_touch = -1


func rack(sim: PoolSim, rng: RandomNumberGenerator) -> void:
	for i in sim.N:
		sim.on_table[i] = i <= 6 or i < RED0 + reds_n
		sim.vel[i] = Vector2.ZERO
		sim.spin[i] = Vector3.ZERO
		sim.rot[i] = Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		if not sim.on_table[i]:
			sim.pos[i] = Vector2(0.0, 5.0)
	for c in range(1, 7):
		sim.pos[c] = SPOTS[c]
	sim.pos[0] = Vector2(BAULK_X - 0.12, 0.16)
	var rows := 5 if reds_n > 10 else (4 if reds_n > 6 else 3)
	var gap := 2.0 * sim.R + 0.0002
	var apex := 0.892 + 2.0 * sim.R + 0.001
	var b := RED0
	for row in rows:
		for k in row + 1:
			if b >= RED0 + reds_n:
				break
			var p := Vector2(apex + row * gap * sqrt(3.0) * 0.5, (k - row * 0.5) * gap)
			p += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.00015
			sim.pos[b] = p
			b += 1
	sim.moving = false
	sim.events.clear()


func reds_left(sim: PoolSim) -> int:
	var c := 0
	for i in range(RED0, sim.N):
		if sim.on_table[i]:
			c += 1
	return c


func targets(sim: PoolSim) -> Array[int]:
	var out: Array[int] = []
	if free_ball:
		# serbest top: herhangi bir top seçilebilir (top-on'lar da geçerli)
		for i in range(1, sim.N):
			if sim.on_table[i] and (want <= 0 or not (i >= 1 and i < want)):
				out.append(i)
		return out
	if want == WANT_RED:
		for i in range(RED0, sim.N):
			if sim.on_table[i]:
				out.append(i)
	elif want == WANT_COLOR:
		for i in range(1, 7):
			if sim.on_table[i]:
				out.append(i)
	elif sim.on_table[want]:
		out.append(want)
	return out


## Masadaki kalan en yüksek puan (HUD ve bot pes kararı)
func remaining_points(sim: PoolSim) -> int:
	var reds := reds_left(sim)
	var extra := 7 if want == WANT_COLOR else 0
	if reds > 0:
		return reds * 8 + 27 + extra
	var s := extra
	var from := 1 if want <= 0 else want
	for c in range(from, 7):
		if sim.on_table[c]:
			s += c + 1
	return s


func break_zone() -> int:
	return Zone.D


func power_break() -> bool:
	return false


func default_place(_sim: PoolSim) -> Vector2:
	return Vector2(BAULK_X - 0.12, 0.16)


func in_zone(sim: PoolSim, p: Vector2, zone: int) -> bool:
	if zone == Zone.D:
		return p.x <= BAULK_X + 1e-6 and p.distance_to(Vector2(BAULK_X, 0.0)) <= D_R + 1e-6
	return super.in_zone(sim, p, zone)


func clamp_place(sim: PoolSim, p: Vector2, zone: int) -> Vector2:
	if zone != Zone.D:
		return super.clamp_place(sim, p, zone)
	var c := Vector2(BAULK_X, 0.0)
	var q := Vector2(minf(p.x, BAULK_X), p.y)
	if q.distance_to(c) > D_R:
		q = c + (q - c).normalized() * D_R
	return q


func begin_shot(sim: PoolSim) -> void:
	# vuruş öncesi durum: değen top, snooker gerekiyor mu, top-on tam görünüyor mu (miss ve "3 miss" için)
	pre_touch = -1
	pre_touch_dir = Vector2.ZERO
	var tg := targets(sim)
	var cue: Vector2 = sim.pos[0]
	for b in tg:
		if sim.on_table[b] and cue.distance_to(sim.pos[b]) < 2.0 * sim.R + TOUCH_EPS:
			pre_touch = b
			pre_touch_dir = (sim.pos[b] - cue).normalized()
			break
	pre_need_snookers = scores[1 - current] - scores[current] > remaining_points(sim)
	var view_set: Array[int] = tg
	if free_ball:
		view_set = []
		for i in range(1, sim.N):
			if sim.on_table[i]:
				view_set.append(i)
	pre_full_view = not snookered(sim, view_set, [])


## Top-on'ların HİÇBİRİNİN iki kenarı da düz çizgiyle vurulamıyorsa true ("snooker'lı"). ignore: engel sayılmayacak toplar.
func snookered(sim: PoolSim, balls: Array[int], ignore: Array) -> bool:
	if not sim.on_table[0]:
		return false
	var cue: Vector2 = sim.pos[0]
	var any := false
	for b in balls:
		if not sim.on_table[b]:
			continue
		any = true
		var d: Vector2 = sim.pos[b] - cue
		if d.length() < 1e-4:
			return false
		var perp := Vector2(-d.y, d.x).normalized() * (2.0 * sim.R - 0.0015)
		var ig: Array = [0, b]
		ig.append_array(ignore)
		if PoolBot.path_clear(sim, cue, sim.pos[b] + perp, ig) and PoolBot.path_clear(sim, cue, sim.pos[b] - perp, ig):
			return false
	return any


## b bu vuruşta "top-on" mu (serbest top hariç)
func _is_on(b: int) -> bool:
	if want == WANT_RED:
		return is_red(b)
	if want == WANT_COLOR:
		return b >= 1 and b <= 6
	return b == want


func judge(sim: PoolSim, shot: Dictionary) -> Dictionary:
	var p := current
	var o := 1 - p
	var first: int = shot["first"]
	var pots: Array = shot["pots"]
	var r := {"foul": false, "reason": "", "cont": false, "winner": -1, "respot": [], "zone": Zone.NONE,
			"penalty": 0, "points": 0, "nominated": -1, "frame_over": false,
			"miss": false, "options": [], "free_ball": false, "free_nom": -1, "warn": "", "offender": -1}
	shots += 1
	is_break = false
	var fb := free_ball   # bu vuruş serbest top vuruşu mu
	free_ball = false
	var objs: Array[int] = []
	for b in pots:
		if b != 0:
			objs.append(b)
	var reasons: Array[String] = []
	var first_fail := false   # ilk temas kuralı bozuldu (miss adayı)
	var pen := 4
	var nominated := -1
	# serbest top: top-on olmayan ilk değilen top "seçilen" (kırmızı aşamasında kırmızı, renk sırasında sıradaki renk sayılır)
	var fb_nom := -1
	if fb and first != -1 and not _is_on(first) and want != WANT_COLOR:
		fb_nom = first
	r["free_nom"] = fb_nom
	var touch := pre_touch
	var sdir: Vector2 = shot.get("dir", Vector2.ZERO)
	var push := touch >= 0 and sdir != Vector2.ZERO and sdir.dot(pre_touch_dir) > 0.05
	if pots.has(0):
		reasons.append("Beyaz cebe girdi")
	if push:
		reasons.append("İtme: değen topa doğru vuruldu")
		pen = maxi(pen, value_of(touch))
	var no_hit_ok := touch >= 0 and not push   # değen top: uzağa oynayıp hiçbir topa değmemek faul değil
	if want == WANT_RED:
		if first == -1:
			if not no_hit_ok:
				reasons.append("Hiçbir topa değmedi")
				first_fail = true
		elif not is_red(first) and fb_nom == -1:
			reasons.append("Önce kırmızıya vurmalıydın")
			pen = maxi(pen, value_of(first))
			first_fail = true
		for b in objs:
			if not is_red(b) and b != fb_nom:
				reasons.append("%s cebe girdi" % name_of(b))
				pen = maxi(pen, value_of(b))
	elif want == WANT_COLOR:
		if first == -1:
			if not no_hit_ok:
				reasons.append("Hiçbir topa değmedi")
				first_fail = true
		elif is_red(first):
			reasons.append("Renge vurmalıydın")
			first_fail = true
		else:
			nominated = first
			pen = maxi(pen, value_of(first))
		for b in objs:
			if b != nominated:
				reasons.append("%s cebe girdi" % name_of(b))
				pen = maxi(pen, value_of(b))
	else:
		pen = maxi(pen, value_of(want))
		if first == -1:
			if not no_hit_ok:
				reasons.append("Hiçbir topa değmedi")
				first_fail = true
		elif first != want and fb_nom == -1:
			reasons.append("Önce %s topa vurmalıydın" % name_of(want).to_lower())
			pen = maxi(pen, value_of(first))
			first_fail = true
		for b in objs:
			if b != want and b != fb_nom:
				reasons.append("%s cebe girdi" % name_of(b))
				pen = maxi(pen, value_of(b))
	if shot.get("clock_foul", false):
		# Süre doldu: vuruş yapılmadı. Değen top kurtarmaz; miss / üç miss uygulanmaz.
		reasons.assign(["Vuruş süresi doldu"])
		first_fail = false
		pen = maxi(4, value_of(want))   # renk sırasında 5, 6 veya 7 puan olabilir
	pen = mini(pen, 7)
	var foul := not reasons.is_empty()
	r["nominated"] = nominated
	var reds := 0
	for i in range(RED0, sim.N):
		if sim.on_table[i]:
			reds += 1
	var was_black := want == 6
	var want0 := want
	var pts := 0
	if not foul:
		if want == WANT_RED:
			for b in objs:
				if is_red(b) or b == fb_nom:
					pts += 1
		elif want == WANT_COLOR:
			if objs.has(nominated):
				pts = value_of(nominated)
		elif objs.has(want) or (fb_nom >= 0 and objs.has(fb_nom)):
			pts = value_of(want)
		# serbest topun arkasında rakibi snooker'da bırakmak faul (yalnız pembe+siyah kaldıysa değil)
		if fb_nom >= 0 and pts == 0 and not _only_pink_black(sim):
			var tg := targets(sim)
			if snookered(sim, tg, []) and not snookered(sim, tg, [fb_nom]):
				foul = true
				reasons.append("Serbest topun arkasında snooker bıraktı")
				pen = clampi(value_of(want) if want > 0 else 4, 4, 7)
	r["foul"] = foul
	# renkler yerine: kırmızı aşamasında (ve son kırmızıdan sonraki serbest renkte) her zaman, renk sırasında yalnız faulde;
	# serbest top olarak sokulan renk her zaman yerine konur
	var respot: Array[int] = []
	for b in objs:
		if b >= 1 and b <= 6 and (want <= 0 or foul or b == fb_nom):
			respot.append(b)
	respot.sort_custom(func(a: int, b: int) -> bool: return a > b)   # yüksek değerli önce yerine konur
	r["respot"] = respot
	if foul:
		r["reason"] = reasons[0]
		r["penalty"] = pen
		r["offender"] = p
		scores[o] += pen
		_end_break(p)
		current = o
		if want == WANT_RED or want == WANT_COLOR:
			want = WANT_RED if reds > 0 else 1
		r["zone"] = Zone.D if pots.has(0) else Zone.NONE
		# miss: top-on'a vurmadı ve snooker gerekmiyordu → rakip topları geri koydurup yeniden oynatabilir
		var miss := first_fail and not pre_need_snookers
		r["miss"] = miss
		if miss and pre_full_view:
			miss_count[p] += 1
		else:
			miss_count[p] = 0
		if was_black:
			_frame_end(r)
		elif miss and miss_count[p] >= 3:
			winner = o
			r["winner"] = o
			r["frame_over"] = true
			r["reason"] = "Üç kez miss — frame rakibin"
		else:
			if miss and miss_count[p] == 2:
				r["warn"] = "Bir miss daha frame'i kaybettirir"
			var opts: Array[String] = ["play", "again"]
			if miss:
				opts.append("replace")
			r["options"] = opts
			# serbest top: yeni oyuncu (beyaz elde değilse) bütün top-on'lara snooker'lıysa
			if not pots.has(0) and snookered(sim, targets(sim), []):
				free_ball = true
				r["free_ball"] = true
	else:
		miss_count[p] = 0
		r["points"] = pts
		last_points = pts
		scores[p] += pts
		if pts > 0:
			if brk == 0:
				brk_balls[p] = []   # yeni seri: önceki serinin topları silinir
			if want == WANT_RED:
				for b in objs:
					brk_balls[p].append(b if is_red(b) else RED0)
			elif want == WANT_COLOR:
				brk_balls[p].append(nominated)
			else:
				brk_balls[p].append(want)
			brk += pts
			r["cont"] = true
		if want == WANT_RED:
			want = WANT_COLOR if pts > 0 else (WANT_RED if reds > 0 else 1)
		elif want == WANT_COLOR:
			want = WANT_RED if reds > 0 else 1
		elif objs.has(want0):
			want += 1   # serbest top sokulduysa (top-on masada) top-on aynı kalır
		if not r["cont"]:
			_end_break(p)
			current = o
		if was_black and objs.has(6):
			_frame_end(r)
	if winner == -1 and shots >= MAX_SHOTS:
		winner = 0 if scores[0] > scores[1] else (1 if scores[1] > scores[0] else 1 - current)
		r["winner"] = winner
		r["frame_over"] = true
		r["reason"] = "Vuruş sınırı"
	return r


## Faulden sonra yeni oyuncunun seçimi: "play" (ben oynarım), "again" (sen tekrar oyna), "replace" (miss: toplar geri, tekrar oyna).
## "replace"te topların eski yerine konması oyunun işi (vuruş öncesi konum anlık görüntüsü).
func choose(opt: String, offender: int) -> void:
	match opt:
		"play":
			miss_count[offender] = 0
		"again":
			current = offender
			free_ball = false
			miss_count[offender] = 0
		"replace":
			current = offender
			free_ball = false


func _only_pink_black(sim: PoolSim) -> bool:
	for i in sim.N:
		if i != 0 and i != 5 and i != 6 and sim.on_table[i]:
			return false
	return true


func _end_break(p: int) -> void:
	best_brk[p] = maxi(best_brk[p], brk)
	brk = 0


## Siyah girdi (ya da siyahta faul): skor farklıysa frame biter, eşitse siyah yeniden konur, beyaz D'de elde, kura
func _frame_end(r: Dictionary) -> void:
	_end_break(current)
	_end_break(1 - current)
	if scores[0] != scores[1]:
		winner = 0 if scores[0] > scores[1] else 1
		r["winner"] = winner
		r["frame_over"] = true
		r["cont"] = false
		return
	tie_respot = true
	want = 6
	var rs: Array = r["respot"]
	if not rs.has(6):
		rs.append(6)
	r["zone"] = Zone.D
	r["cont"] = false
	r["reason"] = "Eşitlik — siyah yeniden"
	current = (scores[0] + shots) % 2   # deterministik kura


func apply(sim: PoolSim, res: Dictionary) -> void:
	for b in res["respot"]:
		sim.on_table[b] = false   # yer ararken kendi eski konumu engel olmasın
	for b in res["respot"]:
		respot_ball(sim, b)
	if tie_respot:
		tie_respot = false
		sim.on_table[0] = false   # eşitlikte beyaz D'de elde
	if not sim.on_table[0]:
		sim.on_table[0] = true
		sim.vel[0] = Vector2.ZERO
		sim.spin[0] = Vector3.ZERO
		var q := default_place(sim)
		for k in 40:
			if sim.is_free(q, 0):
				break
			q = Vector2(BAULK_X - 0.05 - 0.2 * fposmod(k * 0.37, 1.0), -0.25 + 0.5 * fposmod(k * 0.61, 1.0))
		sim.pos[0] = q


## Rengi noktasına koy; doluysa boş en yüksek değerli nokta; hepsi doluysa kendi noktasından üst banda doğru ilk boş yer
func respot_pos(sim: PoolSim, b: int) -> Vector2:
	var own: Vector2 = SPOTS[b]
	if sim.is_free(own, b):
		return own
	for c in range(6, 0, -1):
		if sim.is_free(SPOTS[c], b):
			return SPOTS[c]
	var q := own
	while q.x < sim.HX - sim.R:
		q.x += 0.001
		if sim.is_free(q, b):
			return q
	q = own
	while q.x > -sim.HX + sim.R:
		q.x -= 0.001
		if sim.is_free(q, b):
			return q
	return own


func respot_ball(sim: PoolSim, b: int) -> void:
	sim.pos[b] = respot_pos(sim, b)
	sim.on_table[b] = true
	sim.vel[b] = Vector2.ZERO
	sim.spin[b] = Vector3.ZERO


## Bot sigortası: masada yalnız renkler varken fark kalan puan + 7'yi aşıyorsa pes
func should_concede(sim: PoolSim, p: int) -> bool:
	if reds_left(sim) > 0:
		return false
	return scores[1 - p] - scores[p] > remaining_points(sim) + 7
