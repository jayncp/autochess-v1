class_name VersusRelayHost
extends VersusHostLink
## 房主那头经过中转服务的连接：一条连接上是所有成员，每条数据前面 2 个字节是成员的号。join、leave 变成"连上了 / 断开了"，close(连接) 是 kick。
## 和内存里的并成一个见 VersusHostLink；连接的号是 FIRST + 成员的号（一个房间里不重复用）。
## 用法：new(内存里的房主那一头)，create(服务器, 最多几个成员)，之后每帧 poll()。断了（lost）由外面决定什么时候 resume()；关房间 stop()，再 poll 到 idle()。

## 所有成员的都在这一条里：每人一份整份的状态同时在路上也放得下（服务那边给一条连接攒的是 1536 KB）
const BUFFER := 2 * 1024 * 1024

## 房间码；还没建好是 ""
var room := ""
## 建好过，现在和服务断着
var lost := false
## 上一次断开、没连上的原因（VersusRelaySocket.error）
var error := ""

## 发给成员的一共多少字节（just versus-relay 打印）
var sent := 0

var _server := {}
var _token := ""
var _socket: VersusRelaySocket
## 还连着的成员（连接 → true）。踢掉的马上去掉：之后服务再说他走了、还没到的几条数据都不理
var _members := {}
var _stopped := false


func create(server: Dictionary, most: int) -> void:
	_server = server
	_dial({"op": "create", "most": most})


## 断了之后拿原来的房间码回来；老的连接还开着（换了网络）就不要了
func resume() -> void:
	drop()
	_dial({"op": "resume", "room": room, "token": _token})


## 不等超时，现在的连接当作断了
func drop() -> void:
	if _socket and _socket.open:
		_down("")
	_socket = null


func up() -> bool:
	return _socket != null and _socket.open and not _socket.done


func dialing() -> bool:
	return _socket != null and not _socket.open


func stop() -> void:
	_stopped = true
	_members.clear()
	if _socket:
		_socket.close({"op": "close"})


func idle() -> bool:
	return _socket == null or _socket.done


func poll() -> void:
	if _socket == null:
		return
	var fresh := not _socket.open
	var got := _socket.step()
	if _stopped:
		return
	if fresh and _socket.open:
		room = _socket.answer.room
		_token = _socket.answer.token
		lost = false
	for what in got:
		if what is Dictionary:
			_on_event(what)
		elif what.size() >= 2:
			var conn: int = FIRST + (what[0] << 8 | what[1])
			if _members.has(conn):
				_got(conn, what.slice(2))
	if _socket and _socket.done:
		var why := _socket.error
		_socket = null
		_down(why)


func _dial(hello: Dictionary) -> void:
	_socket = VersusRelaySocket.new(_server, hello, BUFFER)


func _on_event(event: Dictionary) -> void:
	if not event.get("peer") is int:
		return
	var conn: int = FIRST + event.peer
	match event.get("ev"):
		"join":
			_members[conn] = true
			opened.call(conn)
		"leave":
			if _members.erase(conn):
				closed.call(conn)


## 和服务断了：成员都不在了（他们各自重新 join，是新的号）
func _down(why: String) -> void:
	error = why
	lost = room != ""
	var gone := _members.keys()
	_members.clear()
	for conn in gone:
		closed.call(conn)


func _close_far(conn: int) -> void:
	if _members.erase(conn) and up():
		_socket.put({"op": "kick", "peer": conn - FIRST})


func _send_far(conn: int, bytes: PackedByteArray) -> void:
	if _members.has(conn) and up():
		sent += bytes.size() + 2
		_socket.put(frame(conn - FIRST, bytes))


## 房主那头的一帧：成员的号（2 个字节，大端），后面是消息
static func frame(peer: int, bytes: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray([peer >> 8, peer & 0xff])
	out.append_array(bytes)
	return out
