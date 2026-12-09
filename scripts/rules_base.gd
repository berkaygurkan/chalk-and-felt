class_name GameRules
extends RefCounted
## Oyun kuralları ortak arayüzü — game.gd, bot ve testler yalnız bunu bilir. EightBall ve Snooker bundan türer.
## Akış: reset(first) → rack(sim, rng) → her vuruşta begin_shot(sim) … judge(sim, shot) → apply(sim, res).
## shot = {first: ilk değilen top (-1 yok), rail: ilk temastan sonra banda değen oldu mu, pots: Array[int] (sırasıyla)}
## judge dönüşü (ortak alanlar): foul, reason, cont (sıra devam), winner (-1 sürüyor), respot: Array[int], zone: sonraki oyuncunun
## top-elde bölgesi (Zone.NONE = beyaz olduğu yerden oynanır), penalty (snooker faul puanı).

enum Zone { NONE, ANY, KITCHEN, D }

var current := 0
var winner := -1
var is_break := true


func table_id() -> String:
	return "pool9"


func reset(first: int) -> void:
	current = first
	winner = -1
	is_break = true


func rack(sim: PoolSim, rng: RandomNumberGenerator) -> void:
	sim.rack(rng)


## Şu anki oyuncunun ilk vurabileceği (yasal) toplar
func targets(_sim: PoolSim) -> Array[int]:
	return []


func begin_shot(_sim: PoolSim) -> void:
	pass


func judge(_sim: PoolSim, _shot: Dictionary) -> Dictionary:
	return {"foul": false, "reason": "", "cont": false, "winner": -1, "respot": [], "zone": Zone.NONE, "penalty": 0}


## Vuruştan sonra masayı düzelt: yerine konacak toplar + cebe giren beyaz masaya (bölgenin varsayılan yerine)
func apply(sim: PoolSim, res: Dictionary) -> void:
	for b in res["respot"]:
		sim.respot(b)
	if not sim.on_table[0]:
		sim.on_table[0] = true
		sim.vel[0] = Vector2.ZERO
		sim.spin[0] = Vector3.ZERO
		sim.pos[0] = clamp_place(sim, default_place(sim), Zone.ANY)


## Açılışta top-elde bölgesi
func break_zone() -> int:
	return Zone.KITCHEN


## Açılışta güç çubuğu BREAK_MAX'e çıkar mı (8 top evet, snooker hayır)
func power_break() -> bool:
	return is_break


func default_place(sim: PoolSim) -> Vector2:
	return Vector2(-sim.HX * 0.5, 0.0)


func in_zone(sim: PoolSim, p: Vector2, zone: int) -> bool:
	if absf(p.x) > sim.HX - sim.R or absf(p.y) > sim.HY - sim.R:
		return false
	if zone == Zone.KITCHEN:
		return p.x <= -sim.HX * 0.5 + 1e-6  # Vector2 yuvarlaması: mutfak çizgisi de yasal
	return true


## Fare konumunu bölgeye sıkıştır (yerleştirme sırasında)
func clamp_place(sim: PoolSim, p: Vector2, zone: int) -> Vector2:
	var q := Vector2(clampf(p.x, -sim.HX + sim.R, sim.HX - sim.R), clampf(p.y, -sim.HY + sim.R, sim.HY - sim.R))
	if zone == Zone.KITCHEN:
		q.x = minf(q.x, -sim.HX * 0.5)
	return q


## Bot için: top değeri (0 = ağırlıksız 8 top davranışı) ve vuruş sonrası sonraki hedefler
func ball_value(_n: int) -> int:
	return 0


func should_concede(_sim: PoolSim, _p: int) -> bool:
	return false
