extends SceneTree
## Determinizm testi (S0 kabulü): sabit tohumlu 20 açılış + 20 rastgele vuruş + 6 bot planı;
## son konumların bayt hash'i. `--save` ile qa/determinism_pool9.txt'ye yazar, yoksa karşılaştırır.
## godot --headless --path . --script res://tools/test_determinism.gd [-- --save]

const FILE := "res://qa/determinism_pool9.txt"


func _bytes(s: PoolSim) -> PackedByteArray:
	var f := PackedFloat32Array()
	for i in s.pos.size():
		f.append(s.pos[i].x)
		f.append(s.pos[i].y)
		f.append(1.0 if s.on_table[i] else 0.0)
	return f.to_byte_array()


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var t0 := Time.get_ticks_msec()
	for k in 20:
		var s := PoolSim.new()
		s.rack(rng)
		s.pos[0] = Vector2(-s.HX * 0.5 if "HX" in s else -1.27 * 0.5, rng.randf_range(-0.1, 0.1))
		s.shoot((Vector2(0.635, rng.randf_range(-0.01, 0.01)) - s.pos[0]).normalized(), rng.randf_range(5.0, 9.0),
				rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
		s.simulate(40.0)
		# ardından 1 rastgele vuruş daha (dağınık masada)
		if not s.on_table[0]:
			s.on_table[0] = true
			s.pos[0] = Vector2(-0.6, 0.0)
		var a := rng.randf() * TAU
		s.shoot(Vector2.RIGHT.rotated(a), rng.randf_range(1.0, 6.0), rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5))
		s.simulate(40.0)
		ctx.update(_bytes(s))
		if k < 6:
			var bot := PoolBot.new()
			bot.skill = [0.25, 0.6, 0.9][k % 3]
			var tg: Array[int] = []
			for i in range(1, 16):
				if s.on_table[i] and i != 8:
					tg.append(i)
			if not tg.is_empty():
				var pl := bot.plan(s, tg, k % 2 == 0, 1000 + k)
				var pb := PackedFloat32Array([(pl["dir"] as Vector2).x, (pl["dir"] as Vector2).y, float(pl["speed"]), float(pl["vert"])])
				ctx.update(pb.to_byte_array())
	var h := ctx.finish().hex_encode()
	print("HASH ", h, "  (", Time.get_ticks_msec() - t0, " ms)")
	if OS.get_cmdline_user_args().has("--save"):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://qa"))
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(h)
		print("kaydedildi")
	elif FileAccess.file_exists(FILE):
		var old := FileAccess.get_file_as_string(FILE).strip_edges()
		print("DETERMINISM ", "AYNI" if old == h else "FARKLI (eski " + old + ")")
	quit()
