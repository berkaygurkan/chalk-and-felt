extends SceneTree
const Game := preload("res://scripts/game.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var g: Game = (preload("res://main.tscn") as PackedScene).instantiate()
	g._use_test_configs()
	root.add_child(g)
	g.set_process(false)
	g._button("profile_open")
	assert(g.profile_open and g.profile_first_edit.visible)
	g.profile_first_edit.text = "Mavi Çınar"
	g.profile_second_edit.text = "Deniz"
	g._button("profile_save")
	assert(not g.profile_open and g.profile_name == "Mavi Çınar")
	assert(g.net.my_name() == "Mavi Çınar")
	g.profile_name = ""
	g.local_second_name = ""
	g._load_player_names()
	assert(g.profile_name == "Mavi Çınar" and g.local_second_name == "Deniz")
	g._new_game("local")
	assert(g.players == ["Mavi Çınar", "Deniz"])
	g._open_menu()
	g._button("profile_open")
	g.profile_first_edit.text = "İptal"
	g._button("profile_cancel")
	g._resume()
	assert(g.players[0] == "Mavi Çınar")
	g._new_game("bot")
	assert(g.players[0] == "Mavi Çınar")
	assert(NetLink.clean_name("  Ada  Çığ  ") == "Ada Çığ")
	assert(NetLink.clean_name("A" + String.chr(0x202e) + "d\ta") == "Ad a")
	assert(NetLink.clean_name("abcdefghijklmnopqr").length() == 14)
	print("PLAYER_NAMES_PASS")
	quit()
