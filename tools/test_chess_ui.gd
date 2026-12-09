extends SceneTree
var failed := false

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		push_error(reason)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func capture(which: String) -> void:
	var dir := OS.get_environment("CHESS_SCREENSHOTS")
	if dir != "" and DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
		await process_frame
		root.get_texture().get_image().save_png(dir+"/"+which+".png")

func tap(p: Vector2) -> void:
	for pressed in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await frames(2)

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await frames(5)
	var main: Node = current_scene
	var tile: Array = []
	for b in main.buttons:
		if b[1] == "g_chess":
			tile = b
	verify(not tile.is_empty(),"Satranç must appear in the rendered main menu")
	if tile.is_empty():
		quit(1)
		return
	main._button("g_chess")
	await scene_changed
	await frames(5)
	var chess: Node = current_scene
	verify(chess.scene_file_path == "res://scenes/chess.tscn","Main menu loads chess")
	await capture("chess-menu")
	await tap(Vector2(594,165))
	await tap(Vector2(628,333))
	verify(chess.session.started and chess.session.minutes == 3,"Rendered buttons choose local 3-minute game")
	await tap(Vector2(292,417))
	await tap(Vector2(292,309))
	verify(chess.session.ply == 1 and chess.session.rules.board[36] == 1,"Rendered board issues e2–e4")
	await capture("chess-play")
	await tap(Vector2(880,24))
	verify(chess.leave_prompt,"Accidental exit is guarded")
	await tap(Vector2(565,309))
	await frames(5)
	verify(current_scene.scene_file_path == "res://main.tscn","Return to main scene")
	current_scene._button("g_chess")
	await scene_changed
	await frames(5)
	chess = current_scene
	await tap(Vector2(843,223))
	await tap(Vector2(688,275))
	verify(chess.session.mode == "bot" and chess.session.bot_level == 2,"Hard bot is selectable through the menu")
	await tap(Vector2(292,417))
	await tap(Vector2(292,309))
	var deadline := Time.get_ticks_msec()+2500
	while chess.session.ply < 2 and Time.get_ticks_msec() < deadline:
		await process_frame
	verify(chess.session.ply == 2 and chess.session.rules.turn == 1,"Bot replies in rendered game")
	await capture("chess-bot")
	await tap(Vector2(880,24))
	await tap(Vector2(565,309))
	await frames(5)
	current_scene._button("g_tavla")
	await scene_changed
	verify(current_scene.scene_file_path == "res://scenes/tavla.tscn","Original backgammon entry still works")
	print("CHESS_MENU_AND_PLAY ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
