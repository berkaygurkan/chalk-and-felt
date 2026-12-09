class_name MatchStats
extends RefCounted
## TV tarzı oyuncu istatistikleri: saf veri + hesap (grafik yok). Oyuncu başına FRAME ve MAÇ toplamı ayrı tutulur.
## game.gd çağırır: new_match / new_frame / begin_shot / end_shot / set_scores / end_frame. Ağ protokolüne dokunmaz.
##
## Tanımlar:
##  - pot denemesi: bir top girdi YA DA vuruş anı tahmini hedef top bir cebe doğru gidiyordu (tahmini game.gd yapar)
##  - pot başarılı: top girdi ve faul yok; uzun pot: deneme + beyaz→hedef mesafe >= masa uzunluğunun yarısı
##  - güvenlik: pot denemesi olmayan, faulsüz vuruş; rakibin bir sonraki vuruşu top sokamazsa başarılı
##  - ziyaret: oyuncunun masaya her gelişi; seri = ziyaretin puanı (snooker) / sokulan topu (8 top)

var f: Array = [_blank(), _blank()]       # bu frame
var m: Array = [_blank(), _blank()]       # biten frame'lerin toplamı
var frame_start := 0                      # Time ticks (ms)
var frame_ms := 0                         # frame bitince dolar
var match_ms := 0                         # biten frame'lerin süre toplamı
var merged := false                       # bu frame m'ye eklendi mi
var is_snooker := false

var _last_shooter := -1                   # süren ziyaretin sahibi
var _brk := 0                             # süren ziyaretin serisi
var _pend_safe := -1                      # sonucu rakibin sonraki vuruşuna bakan güvenliğin sahibi
var _p_seat := -1                         # begin_shot ile gelen, end_shot'ı bekleyen vuruş
var _p_attempt := false
var _p_long := false
var last_end_brk := -1                    # son kapanan ziyaretin serisi (game.gd TV kartı okur, -1 yapar)
var last_end_seat := -1


static func _blank() -> Dictionary:
	return {"balls": 0, "pot_ok": 0, "pot_n": 0, "long_ok": 0, "long_n": 0, "safe_ok": 0, "safe_n": 0,
			"fouls": 0, "foul_pts": 0, "visits": 0, "vis_sum": 0, "shots": 0, "t_sum": 0, "pts": 0,
			"best_brk": 0, "n50": 0, "n100": 0}


func new_match() -> void:
	m = [_blank(), _blank()]
	match_ms = 0
	new_frame()


func new_frame() -> void:
	f = [_blank(), _blank()]
	frame_start = Time.get_ticks_msec()
	frame_ms = 0
	merged = false
	_last_shooter = -1
	_brk = 0
	_pend_safe = -1
	_p_seat = -1


## Vuruş anı: elapsed_ms = sıra gelişinden vuruşa; attempt/is_long = tahmini pot denemesi / uzun mu
func begin_shot(seat: int, elapsed_ms: int, attempt: bool, is_long: bool) -> void:
	if seat != _last_shooter:
		_end_visit(_last_shooter)
		f[seat]["visits"] += 1
		_last_shooter = seat
	f[seat]["shots"] += 1
	f[seat]["t_sum"] += maxi(elapsed_ms, 0)
	_p_seat = seat
	_p_attempt = attempt
	_p_long = is_long


## Vuruş sonucu: balls = sokulan (beyaz hariç) top sayısı, long_actual = gerçek ilk topa göre uzunluk (top girdiyse)
func end_shot(seat: int, balls: int, foul: bool, penalty: int, points: int, cont: bool, long_actual: bool) -> void:
	if _p_seat != seat:
		begin_shot(seat, 0, false, false)   # savunma: begin_shot gelmemişse
	var s: Dictionary = f[seat]
	if _pend_safe >= 0:
		if _pend_safe != seat:
			var ps: Dictionary = f[_pend_safe]
			ps["safe_n"] += 1
			if balls == 0:
				ps["safe_ok"] += 1
		_pend_safe = -1
	s["balls"] += balls
	var attempt := _p_attempt or balls > 0
	var is_long := (long_actual if balls > 0 else _p_long)
	if attempt:
		s["pot_n"] += 1
		if is_long:
			s["long_n"] += 1
		if balls > 0 and not foul:
			s["pot_ok"] += 1
			if is_long:
				s["long_ok"] += 1
	elif not foul:
		_pend_safe = seat
	if foul:
		s["fouls"] += 1
		s["foul_pts"] += penalty
	else:
		_brk += points if is_snooker else balls
	_p_seat = -1
	if foul or not cont:
		_end_visit(seat)


## Power: saat faulü ziyareti bitirir ama fiziksel vuruş/pot/güvenlik denemesi değildir.
func time_foul(seat: int, penalty: int) -> void:
	if seat != _last_shooter:
		_end_visit(_last_shooter)
		f[seat]["visits"] += 1
	f[seat]["fouls"] += 1
	f[seat]["foul_pts"] += penalty
	_pend_safe = -1
	_p_seat = -1
	_end_visit(seat)


func set_scores(a: int, b: int) -> void:
	f[0]["pts"] = a
	f[1]["pts"] = b


func _end_visit(seat: int) -> void:
	if seat < 0:
		return
	var s: Dictionary = f[seat]
	s["vis_sum"] += _brk
	last_end_brk = _brk
	last_end_seat = seat
	s["best_brk"] = maxi(s["best_brk"], _brk)
	if is_snooker:
		if _brk >= 50:
			s["n50"] += 1
		if _brk >= 100:
			s["n100"] += 1
	_brk = 0
	_last_shooter = -1


## Frame bitti: süren ziyareti kapat, frame'i maç toplamına ekle (bir kez)
func end_frame() -> void:
	if merged:
		return
	_end_visit(_last_shooter)
	_pend_safe = -1
	frame_ms = Time.get_ticks_msec() - frame_start
	match_ms += frame_ms
	for p in 2:
		for k in f[p]:
			if k == "best_brk":
				m[p][k] = maxi(m[p][k], f[p][k])
			else:
				m[p][k] += f[p][k]
	merged = true


## scope 0 = frame, 1 = maç. Dönen: [oyuncu0, oyuncu1] kopyaları (süren seri en yüksek seriye dahil)
func get_scope(scope: int) -> Array:
	var out: Array = []
	for p in 2:
		var d: Dictionary = (f[p] as Dictionary).duplicate()
		if scope == 1:
			d = (m[p] as Dictionary).duplicate()
			if not merged:
				for k in f[p]:
					if k == "best_brk":
						d[k] = maxi(d[k], f[p][k])
					else:
						d[k] += f[p][k]
		if not merged and _last_shooter == p:
			d["best_brk"] = maxi(d["best_brk"], _brk)
			d["live_brk"] = _brk
		out.append(d)
	return out


func scope_ms(scope: int) -> int:
	var cur := frame_ms if merged else Time.get_ticks_msec() - frame_start
	if scope == 0:
		return cur
	return match_ms + (0 if merged else cur)


static func pct(ok: int, n: int) -> float:
	return 100.0 * ok / n if n > 0 else 0.0


static func avg_time(d: Dictionary) -> float:
	return d["t_sum"] / 1000.0 / d["shots"] if d["shots"] > 0 else 0.0


static func avg_visit(d: Dictionary) -> float:
	return float(d["vis_sum"]) / d["visits"] if d["visits"] > 0 else 0.0


static func mmss(ms: int) -> String:
	var s := ms / 1000
	return "%d:%02d" % [s / 60, s % 60]


## Tek satır özet (test kaydı)
func line(scope: int) -> String:
	var sc := get_scope(scope)
	var parts: Array[String] = []
	for p in 2:
		var d: Dictionary = sc[p]
		parts.append("P%d{pts=%d brk=%d 50+=%d 100+=%d balls=%d pot=%d/%d long=%d/%d safe=%d/%d t=%.1fs fouls=%d fpts=%d visits=%d avgv=%.1f}" % [
				p, d["pts"], d["best_brk"], d["n50"], d["n100"], d["balls"], d["pot_ok"], d["pot_n"], d["long_ok"], d["long_n"],
				d["safe_ok"], d["safe_n"], avg_time(d), d["fouls"], d["foul_pts"], d["visits"], avg_visit(d)])
	return " ".join(parts) + " frame=%s" % mmss(scope_ms(scope))
