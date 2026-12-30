class_name VersusRelayClient
extends VersusLink
## 成员那头经过中转服务的连接：握手之后和 VersusWsClient 一样，每帧是一条消息。一个对象只连一次，断了、重连都换一个新的。
## 用法：dial({address, port, code, room}, 上一次的 token)，交给 VersusClient.connect_to，之后每帧 poll()；自己断开（close）之后再接着 poll 到 idle()。

## 进了房间（服务答应了）
var reached: bool:
	get:
		return token != ""
## 这一次 join 拿到的，下次重连时当 old 给
var token := ""
## 没连上、断开了的原因（VersusRelaySocket.error）；没断是 ""
var error := ""

var _socket: VersusRelaySocket


func dial(where: Dictionary, old := "") -> void:
	var hello := {"op": "join", "room": where.room}
	if old:
		hello.old = old
	_socket = VersusRelaySocket.new(where, hello)


func poll() -> void:
	if _socket.done:
		return
	var got := _socket.step()
	if token == "" and _socket.open:
		token = _socket.answer.token
		if opened.is_valid():
			opened.call(HOST)
	for what in got:
		if what is PackedByteArray:
			_got(HOST, what)
	if _socket.done:
		error = _socket.error
		if error and closed.is_valid():
			closed.call(HOST)


func idle() -> bool:
	return _socket.done


func close(_conn: int) -> void:
	_socket.close()


func _send(_conn: int, bytes: PackedByteArray) -> void:
	_socket.put(bytes)
