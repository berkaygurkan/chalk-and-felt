class_name NetLink
extends Node
## Chalk & Felt — arkadaşla online (2 kişi, sıra tabanlı, ev sahibi otoriter).
## Taşıma: Steam açıksa GodotSteam lobisi + SteamMultiplayerPeer (relay, davet, +connect_lobby); değilse ENet (IP).
## (Fluff Frenzy net.gd v85'ten uyarlandı.)
##
## Akış: fizik deterministik → vuran taraf yalnız vuruşu gönderir {dir, speed, side, vert, cue}; iki taraf aynı sonucu
## kendisi hesaplar. Vuruş bitince ev sahibi son konumları + kural durumunu gönderir (s_result), misafir bunlarla düzeltir.
## Nişan alırken 10 Hz "izleme" paketi (ıstaka yönü, güç, top elde iken beyazın yeri).
## Oyun tarafı game.gd "çevrimiçi" bölümünde (_net_*).

const PORT_DEFAULT := 24566
var PORT := int(OS.get_environment("CF_PORT")) if OS.get_environment("CF_PORT") != "" else PORT_DEFAULT   # testler ayrı port (CF_PORT) kullanır: kullanıcının açık oyununa bağlanmasın
const VERSION := 3              # v0.10: faul seçimi (choice), snooker tam kurallar; iki tarafın oyun/protokol sürümü aynı olmalı
const DEV_APP_ID := 480         # Spacewar — gerçek App ID gelene kadar
const STEAM_APP_ID := 0         # Steamworks App ID gelince buraya
const WATCH_HZ := 10.0
## Masa kodu aracı sunucusu (relay/ klasörü, Cloudflare Worker). Boşsa "kodla" seçenekleri kapalı. Testte CF_RELAY ya da --net-relay= ile değişir.
const RELAY_URL := "wss://chalk-felt-relay.chalk-felt-relay.workers.dev"
var relay_url := OS.get_environment("CF_RELAY") if OS.get_environment("CF_RELAY") != "" else RELAY_URL
var relay: RelayPeer = null
var shown_code := ""
var watch_at := 0              # izleme paketi gerçek saate bağlı (hızlandırılmış testler sunucuyu boğmasın)

var g                           # game.gd
var mode := ""                  # "" | host | client
var status := ""
var peer_id := 0                # karşı taraf (ev sahibinde misafirin kimliği, misafirde 1)
var peer_name := ""
var peer_power := false  # Tek arkadaş bağlantısına ait özellik el sıkışması.
var steam = null
var steam_ok := false
var steam_app := 0
var lobby_id := 0
var pending_join := 0
var invite_lobby := 0           # oyun açıkken gelen davet
var invite_from := ""
var watch_acc := 0.0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	_steam_setup()


# ------------------------------------------------------------------ Steam
## Başsız (testler) ya da CF_NOSTEAM=1 → Steam açılmaz. CF_STEAM=1 başsızda bile zorlar.
func _steam_setup() -> void:
	if OS.has_environment("CF_NOSTEAM"):
		return
	if DisplayServer.get_name() == "headless" and not OS.has_environment("CF_STEAM"):
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=") or a == "--selfplay" or a.begins_with("--net-"):
			return   # testler (ekran görüntüsü, bot-bot, ENet testi) Steam'e dokunmaz
	if not Engine.has_singleton("Steam") or not ClassDB.class_exists("SteamMultiplayerPeer"):
		return
	steam = Engine.get_singleton("Steam")
	steam_app = STEAM_APP_ID if STEAM_APP_ID != 0 else DEV_APP_ID
	var r: Dictionary = steam.steamInitEx(steam_app, true)
	steam_ok = int(r.get("status", 1)) == 0
	if not steam_ok:
		return
	steam.lobby_created.connect(_on_lobby_created)
	steam.lobby_joined.connect(_on_lobby_joined)
	steam.join_requested.connect(_on_join_requested)
	if steam.has_signal("lobby_invite"):
		steam.lobby_invite.connect(_on_lobby_invite)
	var args := OS.get_cmdline_args()
	var i := args.find("+connect_lobby")
	if i >= 0 and i + 1 < args.size():
		pending_join = int(args[i + 1])


static func clean_name(raw: String) -> String:
	var result := ""
	for i in mini(raw.length(), 128):
		var c := raw.unicode_at(i)
		if c == 9 or c == 10 or c == 13 or c == 160:
			result += " "
		elif c >= 32 and not (c >= 127 and c <= 159) and c not in [0x061c, 0x200e, 0x200f] and not (c >= 0x2028 and c <= 0x202e) and not (c >= 0x2066 and c <= 0x2069):
			result += String.chr(c)
	return " ".join(result.split(" ", false)).substr(0, 14).strip_edges()


func my_name() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			var override := clean_name(a.substr(7))
			if not override.is_empty():
				return override
	if g != null and not g.profile_name.is_empty():
		return g.profile_name
	if steam_ok:
		var steam_name := clean_name(str(steam.getPersonaName()))
		if not steam_name.is_empty():
			return steam_name
	var platform_name := clean_name(OS.get_environment("USERNAME"))
	return platform_name if not platform_name.is_empty() else "Oyuncu"


func host_steam() -> bool:
	if not steam_ok:
		return false
	steam.createLobby(1, 2)          # LOBBY_TYPE_FRIENDS_ONLY, 2 kişi
	status = "Steam lobisi açılıyor…"
	mode = "opening"
	return true


func _on_lobby_created(result: int, id: int) -> void:
	if result != 1:
		status = "Steam lobi açamadı (kod %d). Tekrar dene." % result
		mode = ""
		g._net_changed()
		return
	lobby_id = id
	steam.setLobbyJoinable(id, true)
	steam.setLobbyData(id, "game", "chalk_and_felt")
	steam.setLobbyData(id, "host", my_name())
	steam.setRichPresence("connect", "+connect_lobby %d" % id)   # arkadaş listesinde sağ tık → "Oyuna katıl"
	var p = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = p.host_with_lobby(id)
	if err != OK:
		status = "Steam ağı açılamadı (%d)." % err
		_leave_lobby()
		mode = ""
		g._net_changed()
		return
	multiplayer.multiplayer_peer = p
	mode = "host"
	status = "Lobi açık. Arkadaşını davet et."
	g._net_changed()


func join_steam(id: int) -> void:
	if not steam_ok or id == 0:
		return
	status = "Arkadaşının masasına bağlanılıyor…"
	mode = "opening"
	steam.joinLobby(id)
	g._net_changed()


func _on_lobby_joined(lobby: int, _perm: int, _locked: bool, response: int) -> void:
	if response != 1:
		status = "Masaya girilemedi (dolu ya da kapanmış olabilir)."
		mode = ""
		g._net_changed()
		return
	lobby_id = lobby
	if steam.getLobbyOwner(lobby) == steam.getSteamID():
		return          # kendi lobimiz: _on_lobby_created hallediyor
	var p = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = p.connect_to_lobby(lobby)
	if err != OK:
		status = "Steam ağı açılamadı (%d)." % err
		_leave_lobby()
		mode = ""
		g._net_changed()
		return
	multiplayer.multiplayer_peer = p
	mode = "client"
	status = "%s ile bağlanılıyor…" % str(steam.getLobbyData(lobby, "host"))
	g._net_changed()


## Steam'de davet kabul edildi ya da arkadaş listesinden "Oyuna katıl"
func _on_join_requested(lobby: int, _friend: int) -> void:
	pending_join = lobby


## Oyun açıkken Steam'den gelen masa daveti: menüde "X seni davet etti — Katıl" çıkar
func _on_lobby_invite(inviter, lobby, _game = 0) -> void:
	invite_lobby = int(lobby)
	invite_from = str(steam.getFriendPersonaName(int(inviter))).substr(0, 18)
	g._net_invited()


func can_invite() -> bool:
	return steam_ok and lobby_id != 0 and mode == "host"


## Steam katmanının davet penceresi (oyun Steam'den başlatılmadıysa çoğu zaman açılmaz → asıl yol invite_user)
func invite_overlay() -> void:
	if can_invite():
		steam.activateGameOverlayInviteDialog(lobby_id)


## Doğrudan davet: Steam sohbetine "oyuna davet" mesajı gider (katman gerekmez)
func invite_user(fid: int) -> bool:
	if not can_invite():
		return false
	return bool(steam.inviteUserToLobby(lobby_id, fid))


## Çevrimiçi Steam arkadaşları: [{id, name, here (bu oyunda/480), st}] — oyunda olanlar önce
func friends_list() -> Array:
	var out := []
	if not steam_ok:
		return out
	for i in int(steam.getFriendCount(4)):          # FRIEND_FLAG_IMMEDIATE
		var fid: int = steam.getFriendByIndex(i, 4)
		var st := int(steam.getFriendPersonaState(fid))
		if st == 0:
			continue          # çevrimdışı
		var gp = steam.getFriendGamePlayed(fid)
		var here: bool = gp is Dictionary and int(gp.get("id", 0)) == steam_app
		out.append({"id": fid, "name": str(steam.getFriendPersonaName(fid)).substr(0, 22), "here": here, "st": st})
	out.sort_custom(func(a, b): return a["name"].naturalnocasecmp_to(b["name"]) < 0 if a["here"] == b["here"] else a["here"])
	return out


func _leave_lobby() -> void:
	if steam_ok and lobby_id != 0:
		steam.leaveLobby(lobby_id)
		steam.clearRichPresence()
	lobby_id = 0


# ------------------------------------------------------------------ ENet (IP) — Steam yoksa ve testlerde
func host_ip() -> bool:
	var p := ENetMultiplayerPeer.new()
	if p.create_server(PORT, 1) != OK:
		status = "Port %d açılamadı (başka bir kopya mı açık?)" % PORT
		return false
	multiplayer.multiplayer_peer = p
	mode = "host"
	status = "Masa açık. Arkadaşın şu adresle katılır: " + ", ".join(local_ips())
	return true


func join_ip(address: String) -> bool:
	var p := ENetMultiplayerPeer.new()
	if p.create_client(address.strip_edges(), PORT) != OK:
		status = "Adres hatalı"
		return false
	multiplayer.multiplayer_peer = p
	mode = "client"
	status = "%s adresine bağlanılıyor…" % address.strip_edges()
	return true


# ------------------------------------------------------------------ Masa kodu (aracı sunucu) — her yerden, port/VPN/Steam gerekmez
func relay_ok() -> bool:
	return relay_url != ""


func host_code(code := "") -> bool:
	return _relay_start(code, true)


func join_code(code: String) -> bool:
	return _relay_start(code, false)


func _relay_start(code: String, as_host: bool) -> bool:
	if not relay_ok():
		status = "Masa kodu sunucusu henüz kurulmadı."
		return false
	relay = RelayPeer.new()
	if relay.start(relay_url, code, as_host) != OK:
		status = "Sunucu adresi hatalı."
		relay = null
		return false
	multiplayer.multiplayer_peer = relay
	mode = "host" if as_host else "client"
	status = "Sunucuya bağlanılıyor…" if as_host else "%s masasına bağlanılıyor…" % relay.code
	return true


## Ev sahibi kodu: sunucu masayı açınca dolu
func room_code() -> String:
	return relay.code if relay != null and relay.host and relay.hosted else ""


func local_ips() -> Array:
	var out := []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			out.append(ip)
	return out if not out.is_empty() else ["127.0.0.1"]


func leave() -> void:
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	_leave_lobby()
	relay = null
	shown_code = ""
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = ""
	peer_id = 0
	peer_name = ""
	peer_power = false


func connected() -> bool:
	return mode in ["host", "client"] and peer_id != 0


# ------------------------------------------------------------------ bağlantı olayları
func _on_peer_connected(id: int) -> void:
	if mode == "host":
		if peer_id != 0:
			return          # masa dolu (ENet'te zaten 1 misafir sınırı var)
		peer_id = id
		peer_power = false
	elif mode == "client" and id == 1:
		peer_id = 1


func _on_peer_disconnected(id: int) -> void:
	if id == peer_id:
		peer_id = 0
		peer_power = false
		g._net_peer_lost.call_deferred()   # sinyal ENet poll içinden gelir: peer orada kapatılmasın


func _on_connected() -> void:
	peer_id = 1
	status = "Bağlandı. Ev sahibinin masası kuruluyor…"
	# Aynı güvenilir kanal: eski Klasik sürümler bilinmeyen komutu yok sayar.
	c_cmd.rpc_id(1, "caps:power1")
	c_hello.rpc_id(1, my_name(), VERSION)
	g._net_changed()


func _on_failed() -> void:
	if relay != null and relay.fail != "":
		status = relay.fail
		leave.call_deferred()
		g._net_changed()
		return
	status ="Bağlanılamadı. Adresi ve ev sahibinin beklediğini kontrol et." if lobby_id == 0 else "Arkadaşına Steam üzerinden ulaşılamadı."
	leave.call_deferred()   # sinyal poll içinden gelir
	g._net_changed()


func _on_server_gone() -> void:
	peer_id = 0
	g._net_peer_lost.call_deferred()


# ------------------------------------------------------------------ her kare
func _process(_delta: float) -> void:
	if pending_join != 0 and g != null and g._net_can_join():
		var l := pending_join
		pending_join = 0
		join_steam(l)
	if relay != null and mode == "host" and peer_id == 0:
		if relay.fail != "":          # ev sahibi sunucuya ulaşamadı (misafir yokken)
			var why := relay.fail
			leave()
			status = why
			g._net_changed()
			return
		var c := room_code()
		if c != "" and c != shown_code:      # bir kez yaz: sonraki durum mesajları ("Arkadaşın ayrıldı…") ezilmesin; kod panelde büyük durur
			shown_code = c
			status = "Masa kodu: %s — arkadaşın bu kodu yazıp Katıl'a bassın." % c
			print("NET_CODE ", c)
			g._net_changed()
	if not connected():
		return
	var now := Time.get_ticks_msec()
	if now >= watch_at:
		watch_at = now + int(1000.0 / WATCH_HZ)
		var w: Dictionary = g._net_watch_data()
		if not w.is_empty():
			x_watch.rpc_id(peer_id, w)


func send_shot(d: Dictionary) -> void:
	if not connected():
		return
	if mode == "host":
		s_shot.rpc_id(peer_id, d)
	else:
		c_shot.rpc_id(1, d)


func send_result(d: Dictionary) -> void:
	if mode == "host" and connected():
		s_result.rpc_id(peer_id, d)


func send_start(d: Dictionary) -> void:
	if mode == "host" and connected():
		s_start.rpc_id(peer_id, d)


func send_over(d: Dictionary) -> void:
	if mode == "host" and connected():
		s_over.rpc_id(peer_id, d)


# ------------------------------------------------------------------ RPC'ler (c_ misafirden ev sahibine, s_ ev sahibinden misafire, x_ iki yön)
@rpc("any_peer", "reliable")
func c_hello(pname: String, ver: int) -> void:
	if mode != "host" or multiplayer.get_remote_sender_id() != peer_id:
		return
	peer_name = clean_name(pname)
	if ver != VERSION:
		s_bye.rpc_id(peer_id, "Sürümler farklı: ikiniz de oyunun son sürümünü kullanın.")
		return
	if g.power_pref and not peer_power:
		s_bye.rpc_id(peer_id, "Bu masa Power: iki oyuncunun da Power destekleyen bir sürüm kullanması gerekiyor.")
		status = "Arkadaşının sürümü Power desteklemiyor."
		g._net_changed()
		return
	g._net_guest_ready()


@rpc("any_peer", "reliable")
func c_shot(d: Dictionary) -> void:
	if mode == "host" and multiplayer.get_remote_sender_id() == peer_id:
		g._net_remote_shot(d)


@rpc("any_peer", "reliable")
func c_cmd(cmd: String) -> void:
	if mode == "host" and multiplayer.get_remote_sender_id() == peer_id:
		if cmd == "caps:power1":
			peer_power = true
		else:
			g._net_guest_cmd(cmd)


@rpc("authority", "reliable")
func s_start(d: Dictionary) -> void:
	g._net_client_start(d)


@rpc("authority", "reliable")
func s_shot(d: Dictionary) -> void:
	g._net_remote_shot(d)


@rpc("authority", "reliable")
func s_result(d: Dictionary) -> void:
	g._net_client_result(d)


@rpc("authority", "reliable")
func s_over(d: Dictionary) -> void:
	g._net_client_over(d)


@rpc("authority", "reliable")
func s_bye(why: String) -> void:
	g._net_kicked(why)


@rpc("any_peer", "unreliable_ordered")
func x_watch(d: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() == peer_id:
		g._net_apply_watch(d)
