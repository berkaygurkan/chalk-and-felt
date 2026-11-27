extends SceneTree
## TableSpec profillerini + sim'in ürettiği bant/çene segmentlerini, cep dairelerini data/tables.json'a yazar.
## Blender betiği (art_src/3d/build_table3d.py --profile snooker12) ve verify3d.py bu dosyayı okur — tek kaynak.
## godot --headless --path . --script res://tools/export_tables.gd


func _v(v: Vector2) -> Array:
	return [snappedf(v.x, 1e-6), snappedf(v.y, 1e-6)]


func _init() -> void:
	var out := {}
	for sp in [TableSpec.POOL9, TableSpec.SNOOKER12]:
		var s := PoolSim.new(sp)
		var d := {}
		for k in sp:
			var v = sp[k]
			d[k] = _v(v) if v is Vector2 else v
		var segs := []
		for i in s.seg_a.size():
			segs.append([_v(s.seg_a[i]), _v(s.seg_b[i])])
		d["segments"] = segs
		var pk := []
		for p in s.pockets:
			pk.append([snappedf(p.x, 1e-6), snappedf(p.y, 1e-6), snappedf(p.z, 1e-6)])
		d["pockets"] = pk
		var mo := []
		for m in s.mouths:
			var a := []
			for q in m:
				a.append(_v(q))
			mo.append(a)
		d["mouths"] = mo
		# ölçüm: köşe ağzı (iki çene arası en dar) ve orta ağız
		d["mouth_corner_mm"] = snappedf(_gap(s, 0) * 1000.0, 0.1)
		d["mouth_side_mm"] = snappedf(_gap(s, 4) * 1000.0, 0.1)
		out[sp["id"]] = d
		print(sp["id"], ": köşe ağzı ", d["mouth_corner_mm"], " mm, orta ağız ", d["mouth_side_mm"], " mm, segment ", segs.size())
	if out["snooker12"].has("id"):
		out["snooker12"]["snooker"] = {"baulk_x": Snooker.BAULK_X, "d_r": Snooker.D_R, "spots": Snooker.SPOTS.map(func(v: Vector2) -> Array: return _v(v)).slice(1)}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data"))
	var f := FileAccess.open("res://data/tables.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	print("yazıldı: data/tables.json")
	quit()


## Cep ağzı genişliği (burunda): iki çenenin burun kısımları (yuvarlak çenede yay) arasındaki en kısa mesafe
func _gap(s: PoolSim, k: int) -> float:
	var m: PackedVector2Array = s.mouths[k]
	var h := m.size() / 2
	var best := INF
	var nose := 3 if h > 2 else 1   # yuvarlak çenede ilk 3 segment (yay), düz çenede ilk nokta
	for i in nose:
		for j in range(m.size() - 1 - nose, m.size() - 1):
			best = minf(best, _seg_dist(m[i], m[i + 1], m[j], m[j + 1]))
	return best


func _seg_dist(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	var best := INF
	for t in 21:
		var p := a.lerp(b, t / 20.0)
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, c, d)))
		var q := c.lerp(d, t / 20.0)
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)))
	return best
