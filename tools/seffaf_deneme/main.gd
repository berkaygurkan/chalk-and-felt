extends Node3D
func _ready() -> void:
	get_viewport().transparent_bg = true
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, true)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	var cam := Camera3D.new(); cam.position = Vector3(0, 0, 4); add_child(cam)
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(1.6, 1.0, 0.2)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.1, 0.8, 0.2); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m; mi.mesh = bm; add_child(mi)
	var l := Label.new(); l.text = "%s / %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name()]
	l.add_theme_font_size_override("font_size", 20); l.position = Vector2(10, 10); add_child(l)
	print("PROBE ", l.text, " transparent_flag=", DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT))
	var a := "--sure=6"
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--sure="): a = x
	await get_tree().create_timer(float(a.substr(7))).timeout
	get_tree().quit()
