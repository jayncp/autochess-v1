class_name VersusWsHost
extends VersusHostLink
## 房主那头的连接：开着监听，别的设备走 WebSocket 连进来（局域网、Tailscale 都是它）；和内存里的并成一个见 VersusHostLink。
## 用法：new(内存里的房主那一头)，listen()，之后每帧 poll()；关房间时 stop()，再接着 poll 到 idle()（最后一条发完才关）。

## 先试 PORT，被占了往后试，一共试 TRIES 个
const PORT := 46010
const TRIES := 10
## 最多同时这么多条（座位和观战位一共 14 个，留些给正在重连的）
const MOST := 32

## 用上的端口，没开成是 0
var port := 0

var _server := TCPServer.new()
## 连接 → VersusSocket
var _sockets := {}
var _next := FIRST


## 开始监听；一个端口都用不了时返回假（只能自己和人机打）
func listen(first := PORT) -> bool:
	for k in TRIES:
		if _server.listen(first + k) == OK:
			port = first + k
			return true
	return false


## 不再接新的连接，开着的都关掉（已经发出去的照样送到）
func stop() -> void:
	_server.stop()
	port = 0
	for socket in _sockets.values():
		socket.close()


func poll() -> void:
	while _server.is_listening() and _server.is_connection_available():
		var stream := _server.take_connection()
		var socket := VersusSocket.new()
		if _sockets.size() < MOST and socket.peer.accept_stream(stream) == OK:
			_sockets[_next] = socket
			_next += 1
	for conn in _sockets.keys():
		_sockets[conn].step(self, conn)
		if _sockets[conn].done:
			_sockets.erase(conn)


## 都关完了
func idle() -> bool:
	return _sockets.is_empty()


func _close_far(conn: int) -> void:
	if _sockets.has(conn):
		_sockets[conn].close()


func _send_far(conn: int, bytes: PackedByteArray) -> void:
	if _sockets.has(conn):
		_sockets[conn].send(bytes)
