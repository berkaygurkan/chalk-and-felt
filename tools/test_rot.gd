extends SceneTree
## Dönüş testi: görsel top basis'i = _m*rot*_m^T (düzeltme yok) ve top durunca dönüş sıfır.
## godot --headless --path . --script res://tools/test_rot.gd

## Açı yaklaşığı: ortonormal tabanların en büyük eleman farkı (acos tabanlı açı float gürültüsü verir)
func _ang(a: Basis, b: Basis) -> float:
	var x := a.orthonormalized()
	var y := b.orthonormalized()
	var d := 0.0
	for k in 3:
		d = maxf(d, maxf(absf(x[k].x - y[k].x), maxf(absf(x[k].y - y[k].y), absf(x[k].z - y[k].z))))
	return d


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var sim := PoolSim.new()
	sim.rack(rng)
	var view := View3D.new()
	root.add_child(view)
	view.setup(null)
	var cols: Array = []
	var kinds: Array = []
	for i in sim.pos.size():
		cols.append(Color.WHITE)
		kinds.append(0 if i == 0 else (3 if i == 8 else (1 if i < 8 else 2)))
	view.set_table(sim, cols, kinds)
	var m: Basis = view._m
	var worst := 0.0
	var shots := 0
	for k in 20:
		if not sim.on_table[0]:
			sim.on_table[0] = true
			sim.pos[0] = Vector2(-0.6, 0.0)
		sim.shoot(Vector2.RIGHT.rotated(rng.randf() * TAU), rng.randf_range(1.0, 6.0), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5))
		shots += 1
		var n := 0
		while sim.moving and n < 40000:
			sim.step()
			n += 1
			if n % 40 == 0:
				for i in sim.pos.size():
					view.sync_ball(i, sim)
					if sim.on_table[i]:
						worst = maxf(worst, _ang(view.balls[i].transform.basis, m * sim.rot[i] * m.transposed()))
	# dururken 2 sn
	var drift := 0.0
	var prev: Array = []
	for i in sim.pos.size():
		view.sync_ball(i, sim)
		prev.append(view.balls[i].transform.basis)
	for f in 120:
		for j in 400 / 60:
			if not sim.moving:
				break
			sim.step()
		for i in sim.pos.size():
			view.sync_ball(i, sim)
			if sim.on_table[i]:
				drift = maxf(drift, _ang(view.balls[i].transform.basis, prev[i]))
				prev[i] = view.balls[i].transform.basis
	var ok := worst < 1e-4 and drift == 0.0 and shots == 20
	print("ROT_TEST vurus=%d en_kotu_aci=%.8f durus_kayma=%.8f" % [shots, worst, drift])
	print("ROT_TEST GEÇTİ" if ok else "ROT_TEST KALDI")
	quit(0 if ok else 1)
