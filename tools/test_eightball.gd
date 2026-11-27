extends SceneTree
## 8 top siyah cep seçimi (sade WPA) kural testleri, başsız:
## godot --headless --path . --script res://tools/test_eightball.gd

var ok := 0
var total := 0


func check(name: String, cond: bool, info: String = "") -> void:
	total += 1
	if cond:
		ok += 1
	print(("  ok   " if cond else "  HATA ") + name + ("" if cond else "  -> " + info))


## on: masada kalan toplar; groups: [oyuncu0, oyuncu1] (1 düz, 2 çizgili)
func setup(on: Array, brk: bool = false) -> Array:
	var s := PoolSim.new()
	for i in s.N:
		s.on_table[i] = on.has(i)
	var r := EightBall.new()
	r.reset(0)
	r.groups = [1, 2]
	r.is_break = brk
	if brk:
		r.groups = [0, 0]
	return [s, r]


func shot(first: int, pots: Array, call: int = -2, pocket8: int = -1) -> Dictionary:
	var d := {"first": first, "rail": true, "pots": pots, "pocket8": pocket8}
	if call != -2:
		d["call"] = call
	return d


func _init() -> void:
	var a := setup([0, 8, 9, 10])
	a[1].begin_shot(a[0])
	var res: Dictionary = a[1].judge(a[0], shot(8, [8], 2, 2))
	check("1 doğru cep kazanır", res["winner"] == 0 and not res["foul"], str(res))

	a = setup([0, 8, 9, 10])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(8, [8], 2, 4))
	check("2 yanlış cep kaybeder", res["winner"] == 1 and res["reason"] == "8 yanlış cebe girdi", str(res))

	a = setup([0, 8, 9, 10])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(8, [], 2, -1))
	check("3 8 girmedi: sıra geçer", res["winner"] == -1 and not res["foul"] and not res["cont"] and a[1].current == 1, str(res))

	a = setup([0, 8, 9, 10])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(8, [0], 2, -1))
	check("4 8 masada beyaz düştü: kayıp değil, top elde", res["winner"] == -1 and res["foul"] and res["zone"] == GameRules.Zone.ANY and a[1].current == 1, str(res))

	a = setup([0, 8, 9, 10])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(8, [8, 0], 2, 2))
	check("5 8 + beyaz birlikte: kayıp", res["winner"] == 1, str(res))

	a = setup([0, 1, 2, 8, 9], true)
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(1, [8], 3, 3))
	check("6 açılışta 8: yerine konur, oyun sürer", res["winner"] == -1 and res["respot"] == [8] and not res["foul"], str(res))

	a = setup([0, 1, 2, 8, 9])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(1, [8], 3, 3))
	check("7 grup bitmeden 8: kayıp", res["winner"] == 1, str(res))

	a = setup([0, 8, 9])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(8, [8], -2, 5))
	check("8 çağrısız judge eski davranış (herhangi cep kazanır)", res["winner"] == 0, str(res))

	a = setup([0, 8, 9])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(9, [8], 1, 1))
	check("9 önce rakip topa vurup 8 sokmak: kayıp", res["winner"] == 1 and res["foul"], str(res))

	a = setup([0, 8, 9, 10])
	var tg: Array[int] = a[1].targets(a[0])
	check("10 hedef yalnız 8 iken targets()==[8] (cep seçimi koşulu)", tg.size() == 1 and tg[0] == 8, str(tg))
	a[0].pos[0] = Vector2(-0.5, 0.1)
	a[0].pos[8] = Vector2(0.3, 0.0)
	var k := EightBall.auto_call(a[0], a[0].pos[0])
	check("11 auto_call geçerli cep ve 8'in ilerisindeki cep", k >= 0 and k < a[0].pockets.size() and a[0].pocket_aim[k].x > 0.3, str(k))

	a = setup([0, 8, 9, 10])
	a[1].begin_shot(a[0])
	res = a[1].judge(a[0], shot(8, [8, 9], 2, 2))
	check("12 doğru cep + rakip topu birlikte (faulsüz): kazanır", res["winner"] == 0, str(res))

	print("TEST_EIGHTBALL %d/%d" % [ok, total])
	quit(0 if ok == total else 1)
