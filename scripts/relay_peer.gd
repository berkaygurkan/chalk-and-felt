class_name RelayPeer
extends MultiplayerPeerExtension
## Masa kodu ile online: iki oyuncu da aracı sunucuya (relay/, Cloudflare Worker) WebSocket ile bağlanır,
## sunucu Godot paketlerini karşı tarafa aktarır. Port açmak, VPN ya da Steam gerekmez.
## Ev sahibi kimliği 1, misafir 2. Ev sahibi baştan "bağlı" sayılır (ENet sunucusu gibi); sunucuya ulaşamazsa `fail` dolar,
## NetLink bunu görüp masayı kapatır. Misafir "ready" gelene kadar CONNECTING; hata → DISCONNECTED (connection_failed).

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # karışan harfler (I, O, 0, 1) yok
const PING_SEC := 20.0
const CONNECT_SEC := 10.0

var ws := WebSocketPeer.new()
var generated_prefix := ""
var base_url := ""
var code := ""
var host := false
var hosted := false             # ev sahibi: sunucu masayı açtı ("hosted")
var other_ok := false           # karşı taraf odada
var fail := ""                  # boş değilse bağlantı bitti; NetLink'in göstereceği sebep
var status := CONNECTION_DISCONNECTED
var inbox: Array[PackedByteArray] = []
var tries := 0
var ping_at := 0.0
var open_at := 0.0
var dbg_state := -1
var t_mode := TRANSFER_MODE_RELIABLE
var t_chan := 0


static func new_code() -> String:
	var s := ""
	for i in 4:
		s += CODE_CHARS[randi() % CODE_CHARS.length()]
	return s


## Masa kodu gibi mi? (IP değil): 4–6 harf/rakam
static func looks_like_code(t: String) -> bool:
	t = t.strip_edges().to_upper()
	if t.length() < 4 or t.length() > 6:
		return false
	for c in t:
		if not (c in CODE_CHARS or c in "IO01"):
			return false
	return true


func start(url: String, room: String, as_host: bool) -> int:
	base_url = url.trim_suffix("/")
	host = as_host
	code = room.strip_edges().to_upper()
	if code == "":
		code = generated_prefix + new_code()
	status = CONNECTION_CONNECTED if host else CONNECTION_CONNECTING
	return _open()


func _open() -> int:
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 256 * 1024
	ws.outbound_buffer_size = 256 * 1024
	open_at = 0.0                # süre ilk _poll'da başlar (yüklü makinede ilk kare saniyeler sürebilir)
	ping_at = Time.get_ticks_msec() / 1000.0 + PING_SEC
	return ws.connect_to_url("%s/r/%s?role=%s" % [base_url, code, "host" if host else "guest"])


func _control(t: String) -> void:
	if t == "pong":
		return
	var d = JSON.parse_string(t)
	if not d is Dictionary:
		return
	match str(d.get("t", "")):
		"hosted":
			hosted = true
		"ready":
			other_ok = true
			status = CONNECTION_CONNECTED
			peer_connected.emit(1)
		"joined":
			if not other_ok:
				other_ok = true
				peer_connected.emit(2)
		"left":
			_other_gone()
		"err":
			var why := str(d.get("why", ""))
			if why == "taken" and host and tries < 5:   # bu kod kullanımda: yeni kodla tekrar dene
				tries += 1
				code = generated_prefix + new_code()
				ws.close()
				_open()
				return
			_end({"nohost": "Bu kodla açık masa yok. Kodu kontrol et.", "full": "Bu masa dolu.",
				"taken": "Masa açılamadı, tekrar dene."}.get(why, "Sunucu bağlantıyı reddetti (%s)." % why))


func _other_gone() -> void:
	if other_ok:
		other_ok = false
		inbox.clear()
		peer_disconnected.emit(2 if host else 1)
	if not host:
		status = CONNECTION_DISCONNECTED


func _end(why: String) -> void:
	if fail == "":
		fail = why
	ws.close()
	_other_gone()
	status = CONNECTION_DISCONNECTED if not host else status


# ------------------------------------------------------------------ MultiplayerPeerExtension
func _poll() -> void:
	if fail != "":
		return
	ws.poll()
	while ws.get_available_packet_count() > 0:
		var pkt := ws.get_packet()
		if ws.was_string_packet():
			_control(pkt.get_string_from_utf8())
			if fail != "":
				return
		elif other_ok:
			inbox.append(pkt)
	var s := ws.get_ready_state()
	if OS.has_environment("CF_RELAY_DEBUG") and s != dbg_state:
		dbg_state = s
		print("RELAY_STATE %d t=%.2f code=%d" % [s, Time.get_ticks_msec() / 1000.0, ws.get_close_code()])
	if open_at == 0.0:
		open_at = Time.get_ticks_msec() / 1000.0
	if s == WebSocketPeer.STATE_CONNECTING and Time.get_ticks_msec() / 1000.0 > open_at + CONNECT_SEC:
		_end("Sunucuya ulaşılamadı. İnternet bağlantını kontrol et.")
	elif s == WebSocketPeer.STATE_CLOSED:
		if ws.get_close_code() == 4000:          # sunucu reddetti; sebep kapanış nedeninde de var
			_control(JSON.stringify({"t": "err", "why": ws.get_close_reason()}))
			if fail == "":
				return                           # "taken": yeni kodla yeniden deniyor
		elif other_ok or hosted:
			_end("Sunucuyla bağlantı koptu.")
		else:
			_end("Sunucuya ulaşılamadı. İnternet bağlantını kontrol et.")
	elif s == WebSocketPeer.STATE_OPEN:
		var now := Time.get_ticks_msec() / 1000.0
		if now >= ping_at:
			ping_at = now + PING_SEC
			ws.send_text("ping")


func _get_available_packet_count() -> int:
	return inbox.size()


func _get_packet_script() -> PackedByteArray:
	return inbox.pop_front() if not inbox.is_empty() else PackedByteArray()


func _put_packet_script(p_buffer: PackedByteArray) -> Error:
	if not other_ok or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return ERR_UNAVAILABLE
	return ws.send(p_buffer, WebSocketPeer.WRITE_MODE_BINARY)


func _get_packet_peer() -> int:
	return 2 if host else 1


func _get_packet_channel() -> int:
	return 0


func _get_packet_mode() -> TransferMode:
	return TRANSFER_MODE_RELIABLE


func _get_max_packet_size() -> int:
	return 60 * 1024


func _set_target_peer(_p_peer: int) -> void:
	pass   # odada yalnız karşı taraf var


func _get_unique_id() -> int:
	return 1 if host else 2


func _is_server() -> bool:
	return host


func _is_server_relay_supported() -> bool:
	return false


func _get_connection_status() -> ConnectionStatus:
	return status


func _close() -> void:
	ws.close()
	other_ok = false
	inbox.clear()
	status = CONNECTION_DISCONNECTED


func _disconnect_peer(_p_peer: int, _p_force: bool) -> void:
	_close()


func _set_transfer_channel(p_channel: int) -> void:
	t_chan = p_channel


func _get_transfer_channel() -> int:
	return t_chan


func _set_transfer_mode(p_mode: TransferMode) -> void:
	t_mode = p_mode


func _get_transfer_mode() -> TransferMode:
	return t_mode


func _set_refuse_new_connections(_p_enable: bool) -> void:
	pass


func _is_refusing_new_connections() -> bool:
	return false
