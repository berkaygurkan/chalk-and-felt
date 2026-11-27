class_name EightBall
extends GameRules
## 8 top kuralları (sadeleştirilmiş): açık masa, grup seçimi, fauller, 8 ile bitirme.
## Faul → rakibe "top elde" (beyaz istediği yere).

var groups: Array[int] = [0, 0]   # 0 açık, 1 düz (1-7), 2 çizgili (9-15)
var left_before := -1


static func group_of(n: int) -> int:
	if n == 0:
		return 0
	if n < 8:
		return 1
	if n == 8:
		return 3
	return 2


static func group_name(g: int) -> String:
	match g:
		1:
			return "düz toplar"
		2:
			return "çizgili toplar"
		3:
			return "8 numara"
	return "açık masa"


func reset(first: int) -> void:
	current = first
	groups = [0, 0]
	winner = -1
	is_break = true


func remaining(sim: PoolSim, g: int) -> int:
	var c := 0
	for i in range(1, 16):
		if sim.on_table[i] and group_of(i) == g:
			c += 1
	return c


## Şu anki oyuncunun ilk vurabileceği toplar
func targets(sim: PoolSim) -> Array[int]:
	var out: Array[int] = []
	var g: int = groups[current]
	if g != 0 and remaining(sim, g) == 0:
		if sim.on_table[8]:
			out.append(8)
		return out
	for i in range(1, 16):
		if sim.on_table[i] and i != 8 and (g == 0 or group_of(i) == g):
			out.append(i)
	return out


func left_before_shot(sim: PoolSim) -> int:
	var g: int = groups[current]
	return -1 if g == 0 else remaining(sim, g)


## Vuruş bitince çağrılır. Dönen: foul, reason, cont (sıra devam), winner, respot8, assigned
func evaluate(first_hit: int, rail_after: bool, pocketed: Array[int], left_before: int) -> Dictionary:
	var p := current
	var o := 1 - p
	var r := {"foul": false, "reason": "", "cont": false, "winner": -1, "respot8": false, "assigned": 0}
	var objs: Array[int] = []
	for b in pocketed:
		if b != 0:
			objs.append(b)
	var g: int = groups[p]
	if pocketed.has(0):
		r["foul"] = true
		r["reason"] = "Beyaz top cebe girdi"
	elif first_hit == -1:
		r["foul"] = true
		r["reason"] = "Hiçbir topa değmedi"
	elif not is_break:
		if g == 0 and first_hit == 8:
			r["foul"] = true
			r["reason"] = "Açık masada önce 8'e vurulmaz"
		elif g != 0:
			var want := g if left_before > 0 else 3
			if group_of(first_hit) != want:
				r["foul"] = true
				r["reason"] = "Önce 8'e vurmalıydın" if want == 3 else "Önce kendi topuna vurmalıydın"
		if not r["foul"] and objs.is_empty() and not rail_after:
			r["foul"] = true
			r["reason"] = "Vuruştan sonra hiçbir top banda değmedi"
	if objs.has(8):
		if is_break:
			r["respot8"] = true
			objs.erase(8)
		elif g != 0 and left_before == 0 and not r["foul"]:
			r["winner"] = p
		else:
			r["winner"] = o
			r["reason"] = "8 numara erken düştü" if not r["foul"] else "8 numara faulle düştü"
	if r["winner"] == -1:
		if g == 0 and not r["foul"] and not is_break and objs.size() > 0:
			var ng := group_of(objs[0])
			groups[p] = ng
			groups[o] = 3 - ng
			r["assigned"] = ng
			g = ng
		var made := false
		for b in objs:
			if (g == 0 and b != 8) or group_of(b) == g:
				made = true
		if r["respot8"] and not r["foul"]:
			made = true   # açılışta 8 düştü: yerine konur, açan oynamaya devam eder
		r["cont"] = not r["foul"] and made
		if not r["cont"]:
			current = o
	winner = r["winner"]
	is_break = false
	return r


# ---------------------------------------------------------------- GameRules arayüzü

func begin_shot(sim: PoolSim) -> void:
	left_before = left_before_shot(sim)


func judge(_sim: PoolSim, shot: Dictionary) -> Dictionary:
	var pots: Array[int] = []
	pots.assign(shot["pots"])
	var r := evaluate(int(shot["first"]), bool(shot["rail"]), pots, left_before)
	r["respot"] = [8] if r["respot8"] else []
	r["zone"] = Zone.ANY if r["foul"] else Zone.NONE
	r["penalty"] = 0
	return r
