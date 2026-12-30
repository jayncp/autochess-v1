class_name VersusRelaySocket
extends RefCounted
## 到中转服务的一条连接：连上、发握手、等答复，之后收发。只连一次，断了换一个新的。房主那头、成员那头、线上服务的面板试一下（check）都用它。
## 用法：new(服务器, 握手的 op 那几项)，每帧 step()，它返回这次收到的（字典是控制，字节是数据）；open 是握手成了（answer 是答复），
## done 是断了，这时 error 是原因（握手的 error、VersusRelay.CLOSED 的、UNREACHABLE、LOST）。
##
## 收不到心跳也要发现断了：Godot 的 WebSocketPeer 收到服务的 ping 自己回了、不告诉外面，所以反过来让它自己发 ping（HEARTBEAT 秒一次），
## 下一次该发的时候还没有收到回的 pong 它就断开，最慢两个间隔。
## 要等握手的答复到了才开（watch）：老版本的服务在握手那一步不回 pong，Godot 又常常一连上就发第一个 ping，先开着的话 HEARTBEAT 秒后必定误断。

const HEARTBEAT := 5.0
## 多久没握完手就不等了（毫秒，真实时间）。自己关的时候等多久同 VersusSocket
const TIMEOUT := 6000

## 测试换掉底下的线（内存里的假中转 tests/fake_relay.gd）：fake_pipe.call() -> Pipe；不给就是真的
static var fake_pipe := Callable()

var answer := {}
var error := ""
var done := false
var open: bool:
	get:
		return not answer.is_empty()

var _server: Dictionary
var _hello: Dictionary
var _pipe: Pipe
var _said := false
var _closing := false
## 发过再见了：等服务来关，不自己关
var _waits_close := false
var _since := Time.get_ticks_msec()


## buffer：两个方向的缓冲区多大
func _init(server: Dictionary, hello: Dictionary, buffer := VersusSocket.BUFFER) -> void:
	_server = server
	_hello = {"v": VersusRelay.VERSION, "code": server.code, "app": VersusRelay.APP}.merged(hello)
	_pipe = fake_pipe.call() if fake_pipe.is_valid() else Pipe.new()
	_pipe.dial("ws://" + VersusLan.join(server.address, server.port), buffer)


## 发一帧：字典是控制，字节是数据。发不出去（缓冲区满了）就当断了：漏一条后面的就合不上
func put(what: Variant) -> void:
	if open and not _closing and not done and not _pipe.put(JSON.stringify(what) if what is Dictionary else what):
		_end(VersusRelay.LOST)


## 自己关：已经发的照样送到，之后接着 step 到 done。goodbye 是关之前发的控制（房主关房间），发了就等服务来关
func close(goodbye := {}) -> void:
	if _closing or done:
		return
	if not open:
		_end("")
		return
	if goodbye:
		put(goodbye)
	_waits_close = not goodbye.is_empty()
	_closing = true
	_since = Time.get_ticks_msec()


func step() -> Array:
	if done:
		return []
	_pipe.poll()
	var waited := Time.get_ticks_msec() - _since
	if _closing:
		while _pipe.take() != null:
			pass
		if _pipe.is_closed() or waited >= VersusSocket.GIVE_UP:
			_end("")
		elif not _waits_close and waited >= VersusSocket.LINGER:
			_pipe.close()  # 关闭帧会插到还没发出去的消息前面，所以等一下
		return []
	if _pipe.is_open() and not _said:
		_said = true
		_pipe.put(JSON.stringify(_hello))
	var got := []
	while not done:
		var what = _pipe.take()
		if what == null:
			break
		if not open:
			_on_answer(what)
		elif what is String:
			var event = JSON.parse_string(what)
			if event is Dictionary:
				got.append(JsonIO.ints(event))
		else:
			got.append(what)
	if not done and _pipe.is_closed():
		_end(VersusRelay.CLOSED.get(_pipe.code(), VersusRelay.LOST if open else VersusRelay.UNREACHABLE))
	elif not done and not open and waited >= TIMEOUT:
		_end(VersusRelay.UNREACHABLE)
	return got


## 握手的答复。看不懂的（连到了别的东西、别的版本的服务）当作 bad_request
func _on_answer(what: Variant) -> void:
	var said = JSON.parse_string(what) if what is String else null
	if said is Dictionary and is_same(said.get("ok"), false) and said.get("error") is String:
		GameSettings.heard_relay(_server, said.error)
		_end(said.error)
		return
	var fits: bool = said is Dictionary and is_same(said.get("ok"), true) and said.get("expires") is float
	if not fits or _hello.op != "check" and not (said.get("room") is String and said.get("token") is String):
		_end("bad_request")
		return
	answer = JsonIO.ints(said)
	_pipe.watch()
	GameSettings.heard_relay(_server, "", answer.expires)


func _end(why: String) -> void:
	error = why
	done = true
	_pipe.close()


## 底下的一根线
class Pipe extends RefCounted:
	var _peer := WebSocketPeer.new()
	var _fresh := true

	func dial(url: String, buffer: int) -> void:
		_peer.inbound_buffer_size = buffer
		_peer.outbound_buffer_size = buffer
		_peer.connect_to_url(url)

	## 开始看心跳
	func watch() -> void:
		_peer.heartbeat_interval = HEARTBEAT

	func poll() -> void:
		_peer.poll()
		if _fresh and is_open():
			_fresh = false
			_peer.set_no_delay(true)

	func is_open() -> bool:
		return _peer.get_ready_state() == WebSocketPeer.STATE_OPEN

	func is_closed() -> bool:
		return _peer.get_ready_state() == WebSocketPeer.STATE_CLOSED

	## 关闭码，没有是 -1
	func code() -> int:
		return _peer.get_close_code()

	## 收到的下一帧：文本是 String，数据是字节，没有是 null
	func take() -> Variant:
		if _peer.get_available_packet_count() == 0:
			return null
		var bytes := _peer.get_packet()
		return bytes.get_string_from_utf8() if _peer.was_string_packet() else bytes

	func put(what: Variant) -> bool:
		return (_peer.send_text(what) if what is String else _peer.send(what)) == OK

	func close() -> void:
		if not is_closed():
			_peer.close()
