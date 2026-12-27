extends SceneTree
## 两个进程的 WebSocket 连通测试（just versus-ws [端口]）：一个进程监听、当房主（VersusHost），另一个连上（VersusClient）。
## 过一遍：握手、补满人机开始、做几步、互发接近 64 KB 的消息、房主退出、断开。只查通不通，正式的 WebSocket 连接在第 5 期做
## （docs/plans/multiplayer.md 第 4 节），这里的两个连接是最小的写法。
## 用法：… --script res://tests/tools/versus_ws.gd -- host|client 端口

const LIMIT := 8.0
## 接近上限的一条消息里填多少字节
const BIG := 65000


## 走完了的退出码：脚本自己出错时 Godot 的退出码也是 0，所以不能用 0（justfile 的 versus-ws 核对它）
const DONE := 7


## 两个方向的缓冲区默认各 65535 字节，比最大的一条消息（64 KB）还小一点，所以都开大
class Peer extends WebSocketPeer:
	## 什么时候真的关（毫秒，-1 是不关）：对面一收到关闭就不再交出还没读的消息，所以最后发的一条（退出、被踢）发完等一会儿再关
	var close_at := -1

	func _init() -> void:
		inbound_buffer_size = VersusLink.MAX_BYTES * 4
		outbound_buffer_size = VersusLink.MAX_BYTES * 4

	func close_soon() -> void:
		close_at = Time.get_ticks_msec() + 200

	func step() -> void:
		poll()
		if close_at >= 0 and Time.get_ticks_msec() >= close_at:
			close_at = -1
			close()


class HostLink extends VersusLink:
	var server := TCPServer.new()
	## 连接 → {peer, open: 握完手了, closing: 自己关的}
	var conns := {}
	var next := 1

	func poll() -> void:
		while server.is_connection_available():
			var peer := Peer.new()
			peer.accept_stream(server.take_connection())
			conns[next] = {"peer": peer, "open": false, "closing": false}
			next += 1
		for conn in conns.keys():
			var c: Dictionary = conns[conn]
			c.peer.step()
			var ready: int = c.peer.get_ready_state()
			if ready == WebSocketPeer.STATE_OPEN and not c.open:
				c.open = true
				opened.call(conn)
			while not c.closing and c.peer.get_available_packet_count():
				_got(conn, c.peer.get_packet())
			if ready == WebSocketPeer.STATE_CLOSED:
				conns.erase(conn)
				if c.open and not c.closing:
					closed.call(conn)

	func _send(conn: int, bytes: PackedByteArray) -> void:
		if conns.has(conn) and conns[conn].peer.send(bytes) != OK:
			push_error("发不出去：连接 %d，%d 字节" % [conn, bytes.size()])

	func close(conn: int) -> void:
		if conns.has(conn):
			conns[conn].closing = true
			conns[conn].peer.close_soon()


class ClientLink extends VersusLink:
	var peer := Peer.new()
	var open := false
	var closing := false

	func poll() -> void:
		peer.step()
		var ready := peer.get_ready_state()
		if ready == WebSocketPeer.STATE_OPEN and not open and not closing:
			open = true
			opened.call(HOST)
		while not closing and peer.get_available_packet_count():
			_got(HOST, peer.get_packet())
		if ready == WebSocketPeer.STATE_CLOSED and not closing:
			closing = true
			if closed.is_valid():
				closed.call(HOST)

	func _send(_conn: int, bytes: PackedByteArray) -> void:
		if peer.send(bytes) != OK:
			push_error("发不出去：%d 字节" % bytes.size())

	func close(_conn: int) -> void:
		closing = true
		peer.close_soon()


var url := ""
var host: VersusHost
var host_link: HostLink
var client: VersusClient
var client_link: ClientLink
var big_back := 0
var replies := []
## 客户端走到第几步、连了几次
var stage := 0
var tries := 0
var ended_at := INF
var started := Time.get_ticks_msec()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var port := int(args[1])
	url = "ws://127.0.0.1:%d" % port
	VersusLink.trace = true
	if args[0] == "host":
		host_link = HostLink.new()
		var error := host_link.server.listen(port, "127.0.0.1")
		if error != OK:
			printerr("监听不了端口 %d：%s" % [port, error_string(error)])
			quit(1)
			return
		host = VersusHost.new(host_link, "device", func(_sim): return 5.0)
		# 房主不认识 big，在它前面接一下，原样发回去
		var pass_on := host_link.received
		host_link.received = func(conn, m):
			if m.type == "big":
				host_link.send(conn, m)
			else:
				pass_on.call(conn, m)
	else:
		client = VersusClient.new("device", "电脑", "tiger")
		client.replied.connect(func(_seq, op, why, _events): replies.append([op, why]))


func _process(_delta: float) -> bool:
	var now := (Time.get_ticks_msec() - started) / 1000.0
	if now > LIMIT:
		printerr("超时：%s" % ("房主，房间 %s" % host.stage if host_link else "客户端走到第 %d 步" % stage))
		quit(1)
		return true
	if host:
		host_link.poll()
		host.advance(now)
		if host.stage == VersusHost.CLOSED and host_link.conns.is_empty():
			print("房主：房间关了，连接都断开了")
			quit(DONE)
			return true
	elif client:
		return _client_step(now)
	return false


func _client_step(now: float) -> bool:
	client.advance(now)
	if client_link:
		client_link.poll()
	match stage:
		0:  # 房主可能还没开始监听：没连上就再连
			if client.inside:
				for i in range(1, 8):
					client.ask("add_bot", [i])
				client.ask("ready", [true])
				client.ask("start")
				stage = 1
			elif client_link == null or client_link.closing:
				tries += 1
				client_link = ClientLink.new()
				client_link.peer.connect_to_url(url)
				client.connect_to(client_link)
		1:
			if client.state:
				print("客户端：进来了（连了 %d 次），开始了，商店 %s" % [tries, client.state.shop])
				client.act("buy", [0])
				client.act("refresh")
				client.act("set_locked", [true])
				stage = 2
		2:
			if not client.waiting():
				print("客户端：请求的结果 %s，来回 %.3f 秒" % [replies, client.round_trip])
				if replies.any(func(r): return r[1] != "") or client.mismatches:
					quit(1)
					return true
				var pass_on := client_link.received
				client_link.received = func(conn, m):
					if m.type == "big":
						big_back = m.data.size()
					else:
						pass_on.call(conn, m)
				var data := PackedByteArray()
				data.resize(BIG)
				client_link.send(VersusLink.HOST, {"type": "big", "data": data})
				stage = 3
		3:
			if big_back == BIG:
				print("客户端：接近 64 KB 的一条来回都到了")
				client.leave()
				stage = 4
		4:
			if client_link.peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
				print("客户端：断开了")
				quit(DONE)
				return true
	return false
