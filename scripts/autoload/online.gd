extends Node
## Juego en línea (autoload `Online`): una sala de 2 personas.
##
## En el navegador: el servidor de salas (`server/`, Cloudflare Worker) da un código de 4 letras
## y pasa los mensajes de WebRTC; el partido va directo entre los navegadores (WebRTC, P2P).
## En escritorio y en las pruebas: WebSocket directo a un puerto local (`host_local`/`join_local`),
## porque WebRTC en escritorio necesita la extensión webrtc-native.
##
## El anfitrión (id 1) corre la física del partido; el invitado manda sus controles y recibe
## fotos del estado (ver `MatchNet`). Todos los mensajes pasan por aquí para que no se pierdan
## al cambiar de escena: `send(kind, data, reliable)` y la señal `message(kind, data)`.

signal status_changed(new_status: Status)
signal room_ready(code: String)
signal peer_joined
signal peer_left
signal failed(reason: String)
signal message(kind: String, data: Variant)

enum Status { OFF, CONNECTING, WAITING, LINKING, CONNECTED, FAILED }

const ICE_SERVERS := [
	{"urls": ["stun:stun.cloudflare.com:3478"]},
	{"urls": ["stun:stun.l.google.com:19302"]},
]
const SIGNAL_PATH := "/signal"
const LOCAL_PORT := 18900
## Si en 25 s no se arma la conexión directa (redes que la bloquean), se avisa.
const LINK_TIMEOUT := 25.0

var status := Status.OFF
var room_code := ""
var hosting := false
## Último mensaje rápido (no confiable) de cada tipo: fotos del estado y controles.
var latest: Dictionary = {}
## Datos que el otro jugador mandó al conectarse (equipo, robot, programa).
var peer_info: Dictionary = {}

var _ws: WebSocketPeer
var _rtc: WebRTCMultiplayerPeer
var _connections: Dictionary = {}
var _link_timer := 0.0


func is_connected_to_peer() -> bool:
	return status == Status.CONNECTED


## El navegador puede usar el modo en línea si la página la sirve el servidor de salas.
func signal_url() -> String:
	var configured := String(ProjectSettings.get_setting("online/signal_url", ""))
	if not configured.is_empty():
		return configured
	if OS.has_feature("web"):
		var location: String = str(JavaScriptBridge.eval("location.protocol + '//' + location.host", true))
		if location.begins_with("https://"):
			return "wss://" + location.trim_prefix("https://") + SIGNAL_PATH
		if location.begins_with("http://"):
			return "ws://" + location.trim_prefix("http://") + SIGNAL_PATH
	return ""


## Prueba automática en el navegador (tests/tools/web_online_test.py): la dirección termina en
## "#autotest-host" o "#autotest-guest-ABCD". Va directo a la sala y crea o se une sola.
func autotest() -> String:
	if not OS.has_feature("web"):
		return ""
	var hash_text := str(JavaScriptBridge.eval("location.hash", true))
	return hash_text.trim_prefix("#autotest-") if hash_text.begins_with("#autotest-") else ""


func online_available() -> bool:
	return ClassDB.can_instantiate("WebRTCPeerConnection") and OS.has_feature("web")


## Crea una sala en el servidor; `room_ready` trae el código para dictárselo al amigo.
func host_online() -> void:
	_reset()
	hosting = true
	_open_signal("?role=host")


func join_online(code: String) -> void:
	_reset()
	hosting = false
	_open_signal("?role=guest&room=" + code.strip_edges().to_upper())


## Sin servidor de salas (escritorio, pruebas): WebSocket directo.
func host_local(port: int = LOCAL_PORT) -> Error:
	_reset()
	hosting = true
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		_fail("local_port")
		return err
	_use_peer(peer)
	room_code = "LOCAL"
	_set_status(Status.WAITING)
	room_ready.emit(room_code)
	return OK


func join_local(address: String = "127.0.0.1", port: int = LOCAL_PORT) -> Error:
	_reset()
	hosting = false
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_client("ws://%s:%d" % [address, port])
	if err != OK:
		_fail("local_connect")
		return err
	_use_peer(peer)
	_set_status(Status.LINKING)
	return OK


func leave() -> void:
	_reset()
	_set_status(Status.OFF)


## Manda un mensaje al otro jugador. `reliable` = llega siempre y en orden (eventos);
## si no, puede perderse y solo vale el último (fotos del estado y controles).
func send(kind: String, data: Variant, reliable: bool = true) -> void:
	if status != Status.CONNECTED:
		return
	if reliable:
		_receive_reliable.rpc(kind, data)
	else:
		_receive_fast.rpc(kind, data)


func take_latest(kind: String) -> Variant:
	var value: Variant = latest.get(kind)
	latest.erase(kind)
	return value


@rpc("any_peer", "call_remote", "reliable")
func _receive_reliable(kind: String, data: Variant) -> void:
	if kind == "hello" and data is Dictionary:
		peer_info = data
	message.emit(kind, data)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _receive_fast(kind: String, data: Variant) -> void:
	latest[kind] = data


func _process(delta: float) -> void:
	if _ws:
		_poll_signal()
	if status == Status.LINKING and _rtc:
		_link_timer += delta
		if _link_timer > LINK_TIMEOUT:
			_fail("no_direct_link")


func _open_signal(query: String) -> void:
	var url := signal_url()
	if url.is_empty():
		_fail("no_server")
		return
	if not ClassDB.can_instantiate("WebRTCPeerConnection"):
		_fail("no_webrtc")
		return
	_ws = WebSocketPeer.new()
	if _ws.connect_to_url(url + query) != OK:
		_fail("no_server")
		return
	_set_status(Status.CONNECTING)


func _poll_signal() -> void:
	_ws.poll()
	var state := _ws.get_ready_state()
	while state == WebSocketPeer.STATE_OPEN and _ws.get_available_packet_count() > 0:
		var parsed: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
		if parsed is Dictionary:
			_on_signal(parsed)
	if state == WebSocketPeer.STATE_CLOSED:
		_ws = null
		if status in [Status.CONNECTING, Status.WAITING]:
			_fail("server_closed")


func _on_signal(msg: Dictionary) -> void:
	match String(msg.get("type", "")):
		"room":
			room_code = String(msg["code"])
			_rtc = WebRTCMultiplayerPeer.new()
			_rtc.create_server()
			_use_peer(_rtc)
			_set_status(Status.WAITING)
			room_ready.emit(room_code)
		"joined":
			_rtc = WebRTCMultiplayerPeer.new()
			_rtc.create_client(int(msg["id"]))
			_use_peer(_rtc)
			_set_status(Status.LINKING)
			_add_connection(int(msg["host"]))  # el anfitrión manda la oferta
		"peer":
			_set_status(Status.LINKING)
			var conn := _add_connection(int(msg["id"]))
			conn.create_offer()
		"signal":
			_on_rtc_signal(int(msg["from"]), msg.get("data", {}))
		"left":
			if status != Status.CONNECTED:
				_fail("peer_left")
		"error":
			_fail(String(msg.get("reason", "error")))


func _add_connection(id: int) -> WebRTCPeerConnection:
	var conn := WebRTCPeerConnection.new()
	conn.initialize({"iceServers": ICE_SERVERS})
	conn.session_description_created.connect(func(type: String, sdp: String) -> void:
		conn.set_local_description(type, sdp)
		_send_signal(id, {"sdp": sdp, "kind": type}))
	conn.ice_candidate_created.connect(func(media: String, index: int, candidate: String) -> void:
		_send_signal(id, {"media": media, "index": index, "candidate": candidate}))
	_rtc.add_peer(conn, id)
	_connections[id] = conn
	_link_timer = 0.0
	return conn


func _on_rtc_signal(from: int, data: Variant) -> void:
	if not data is Dictionary or not _connections.has(from):
		return
	var conn: WebRTCPeerConnection = _connections[from]
	var info: Dictionary = data
	if info.has("sdp"):
		conn.set_remote_description(String(info["kind"]), String(info["sdp"]))
	elif info.has("candidate"):
		conn.add_ice_candidate(String(info["media"]), int(info["index"]), String(info["candidate"]))


func _send_signal(to: int, data: Dictionary) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify({"type": "signal", "to": to, "data": data}))


func _use_peer(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _on_peer_connected(_id: int) -> void:
	_set_status(Status.CONNECTED)
	# Ya hay conexión directa: el servidor de salas no hace falta (y libera el código).
	if _ws:
		_ws.close()
	peer_joined.emit()


func _on_peer_disconnected(_id: int) -> void:
	if status == Status.CONNECTED:
		_set_status(Status.FAILED)
		peer_left.emit()


func _fail(reason: String) -> void:
	_set_status(Status.FAILED)
	failed.emit(reason)


func _set_status(value: Status) -> void:
	if status == value:
		return
	status = value
	status_changed.emit(value)


func _reset() -> void:
	if _ws:
		_ws.close()
	_ws = null
	for conn: WebRTCPeerConnection in _connections.values():
		conn.close()
	_connections.clear()
	_rtc = null
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	room_code = ""
	latest.clear()
	peer_info = {}
	_link_timer = 0.0
