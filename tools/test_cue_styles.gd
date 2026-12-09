extends SceneTree
## Isolated XDG_DATA_HOME recommended. Real imported cue resources, real selection actions and save/reload.
const Game := preload("res://scripts/game.gd")
const Styles := preload("res://scripts/cue_styles.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CUE_TEST_FAIL ", msg)


func _run() -> void:
	var g: Game = (preload("res://main.tscn") as PackedScene).instantiate()
	g._use_test_configs()
	root.add_child(g)
	g.set_process(false)
	g.game_id = "pool"
	g._new_game("practice")
	g._button("cue_style:maple")
	var initial := g._net_hash()
	var shaft := g.view.cue.find_child("Shaft", true, false) as MeshInstance3D
	var butt := g.view.cue.find_child("Butt", true, false) as MeshInstance3D
	var inlay := g.view.cue.find_child("Inlay", true, false) as MeshInstance3D
	var chalk := g.view.cue.find_child("Chalk", true, false) as MeshInstance3D
	if not shaft or not butt or not inlay or not chalk:
		check(false, "official cue mesh nodes missing")
		quit(1)
		return
	var mesh := shaft.mesh
	var original := shaft.get_active_material(0)
	var original_chalk := chalk.get_active_material(0)
	var color_samples: Array = []
	var eye := g.view.cue.transform
	for id: String in ["carbon", "pearl"]:
		g._button("cue_style:" + id)
		check(g.cue_style == id and g.view.cue_style == id, "choice updates scene: " + id)
		var sm := shaft.material_override as StandardMaterial3D
		var bm := butt.material_override as StandardMaterial3D
		check(sm != null and bm != null and sm != bm, "separate shaft and butt finishes: " + id)
		if sm and bm:
			color_samples.append(sm.albedo_color)
			check(sm.albedo_color == Styles.PALETTES[id]["shaft"] and bm.albedo_color == Styles.PALETTES[id]["butt"], "matching visual palette "+id)
			check((sm.albedo_texture != null) == (id == "carbon"), "carbon weave only on carbon")
		check(inlay.material_override != null and chalk.get_active_material(0) == original_chalk, "trim changes but chalk unchanged")
		check(shaft.mesh == mesh and g.view.cue.transform == eye, "geometry + transform unchanged")
		check(g._net_hash() == initial and not g.sim.moving, "physics state unchanged")
		var cf := ConfigFile.new()
		check(cf.load(g.prefs_config_path) == OK and cf.get_value("gorunum","istaka_tipi","") == id, "persisted " + id)
		var reread := Game.new()
		reread.prefs_config_path = g.prefs_config_path
		reread._load_prefs()
		check(reread.cue_style == id, "new session loads " + id)
		reread.free()
	check(color_samples.size() == 2 and color_samples[0] != color_samples[1], "visually different shafts")
	g._button("cue_style:unknown")
	check(g.cue_style == "pearl", "invalid button ignored")
	g.rules.current = 1
	g.my_seat = 0
	g.mode = "net"
	check(g._shown_cue() == Styles.DEFAULT, "no change to peer visual identity or messages")
	g.rules.current = 0
	check(g._shown_cue() == "pearl", "own online cue uses preference")
	g.mode = "local"
	g.rules.current = 1
	check(g._shown_cue() == "pearl", "local two player shares a device cue")
	g.mode = "practice"
	g.st = Game.St.AIM
	var e := InputEventKey.new()
	e.keycode = KEY_C
	g._on_key(e)
	check(g.cue_style == "maple" and g.view.cue_style == "maple", "C cycles in aim")
	check(shaft.material_override == null and shaft.get_active_material(0) == original, "restoring original GLB material is lossless")
	g.st = Game.St.ROLLING
	g._on_key(e)
	check(g.cue_style == "maple", "C cannot affect an already running shot")
	var cf := ConfigFile.new()
	cf.set_value("gorunum","istaka_tipi","unrecognised")
	cf.save(g.prefs_config_path)
	g._load_prefs()
	check(g.cue_style == Styles.DEFAULT and Styles.normalize(42) == Styles.DEFAULT, "invalid preference safely falls back")
	var p := Styles.profile("pearl")
	check(p[0][0] == 0.0 and p[-1][1] == 1.0, "2D skin profile preserves cue length")
	for i in range(1,p.size()):
		check(p[i][0] == p[i-1][1], "2D skin has continuous spans")
	print("CUE_CHECKS ", checks, " FAILURES ", failures)
	quit(1 if failures else 0)
