class_name VersusWsClient
extends VersusLink
## 客户端那头的连接：WebSocket 连到房主的"地址:端口"。一个对象只连一次，断了、重连都换一个新的。
## 用法：dial(地址, 端口)，交给 VersusClient.connect_to，之后每帧 poll()；自己断开（close）之后再接着 poll 到 idle()。

## 连上过（握完手了）；没连上就断了的是对面没有在听（地址不对、房间没开着），一直没有回音的由 VersusClient 按 LOST 算
var reached: bool:
	get:
		return _socket.open

var _socket := VersusSocket.new()


func dial(address: String, port: int) -> void:
	_socket.peer.connect_to_url("ws://%s:%d" % ["[%s]" % address if ":" in address else address, port])


func poll() -> void:
	if not _socket.done:
		_socket.step(self, HOST)


func idle() -> bool:
	return _socket.done


func close(_conn: int) -> void:
	_socket.close()


func _send(_conn: int, bytes: PackedByteArray) -> void:
	_socket.send(bytes)
