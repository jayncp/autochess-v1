extends "res://tests/run_harness.gd"
## 多人的线上联机（docs/design/versus.md 3.7）：VersusRelay 的几个写法、经过中转服务的连接（VersusRelaySocket、VersusRelayHost、VersusRelayClient）、
## VersusSession 的断了重连，走内存里的假中转（fake_relay.gd），不占端口。真的服务在 just versus-relay 里测。

const FakeRelay := preload("res://tests/fake_relay.gd")
const WHERE := "203.0.113.5:46100"

var relay: FakeRelay
var _addresses := ["192.168.1.9"]


func _init() -> void:
	super._init("[versus-relay] ")


func run() -> Array[String]:
	var old_save := VersusSave.path
	var old_records := VersusRecord.dir
	VersusSave.path = TestFiles.path("versus_relay.json")
	VersusRecord.dir = TestFiles.path("records/versus_relay")
	VersusSession.fake_look = func() -> Array: return _addresses
	GameSettings.ensure_player()
	for test in [_test_codes, _test_invite, _test_settings, _test_answers, _test_frames, _test_session, _test_old, _test_final, _test_resume,
			_test_room_gone, _test_moved, _test_leave]:
		_groups += 1
		relay = FakeRelay.new()
		relay.install()
		_addresses = ["192.168.1.9"]
		test.call()
	FakeRelay.remove()
	VersusSession.fake_look = Callable()
	VersusSave.clear()
	VersusSave.path = old_save
	VersusRecord.dir = old_records
	print("多人的线上联机：%d 组" % _groups)
	return failures


# ---- 写法 ----

func _test_codes() -> void:
	for text in ["K7M2-QD4X-8WPN", "k7m2qd4x8wpn", " K7M2 qd4x-8WPN\n", "K7M2－QD4X－8WPN"]:
		_same(VersusRelay.code_of(text), "K7M2-QD4X-8WPN", "体验码 %s" % text)
	for text in ["", "K7M2-QD4X-8WP", "K7M2-QD4X-8WPN2", "K7M2-QD4X-8WP0", "K7M2-QD4X-8WPL"]:
		_same(VersusRelay.code_of(text), "", "不是体验码 %s" % text)
	_same(VersusRelay.room_of(" k7m-2qd "), "K7M2QD", "房间码")
	_same([VersusRelay.room_of("K7M2Q"), VersusRelay.room_of("K7M2QO")], ["", ""], "不是房间码")
	_same(VersusRelay.find_code("你的体验码：k7m2-qd4x-8wpn，30 天"), "K7M2-QD4X-8WPN", "一段话里的体验码")
	_same(VersusRelay.find_code("gb://203.0.113.5:46100/K7M2QD"), "", "加入信息里没有体验码")


func _test_invite() -> void:
	var v4 := {"address": "203.0.113.5", "port": 46100, "room": "K7M2QD"}
	var v6 := {"address": "2001:db8::5", "port": 5000, "room": "K7M2QD"}
	_same([VersusRelay.invite(v4), VersusRelay.invite(v6)], ["gb://203.0.113.5:46100/K7M2QD", "gb://[2001:db8::5]:5000/K7M2QD"], "写出来")
	for text in ["gb://203.0.113.5:46100/K7M2QD", "魔法队列的线上房间，复制这一条，在加入房间里点粘贴：gb://203.0.113.5:46100/K7M2QD",
			"看这个gb://203.0.113.5:46100/k7m2qd，快来！\n", "gb://1.2.3:99/K7M2QD gb://203.0.113.5:46100/K7M2QD"]:
		_same(VersusRelay.find_invite(text), v4, "加入信息：" + text)
	_same(VersusRelay.find_invite("前面 gb://[2001:db8::5]:5000/K7M2QD 后面"), v6, "IPv6")
	_same(VersusRelay.find_invite("gb://play.example.com:46100/K7M2QD").get("address"), "play.example.com", "名字")
	for text in ["", "K7M2QD", "http://203.0.113.5:46100/K7M2QD", "gb://203.0.113.5/K7M2QD", "gb://203.0.113.5:99999/K7M2QD", "gb://203.0.113.5:46100/K7M2",
			"gb://203.0.113.5:46100/K7M2Q0", "gb://[zz]:1/K7M2QD"]:
		_same(VersusRelay.find_invite(text), {}, "没有加入信息：" + text)


func _test_settings() -> void:
	GameSettings.load()
	var mine := [GameSettings.player_id, GameSettings.player_name, GameSettings.player_avatar]
	_same([GameSettings.relay_state(), GameSettings.relay_server(), GameSettings.relay_port, GameSettings.create_mode, GameSettings.join_mode],
		["none", {}, 46100, "lan", "lan"], "没设置过")
	var later := int(Time.get_unix_time_from_system()) + 3 * 86400 - 60
	GameSettings.create_mode = "online"
	GameSettings.join_mode = "online"
	GameSettings.set_relay(FakeRelay.SERVER, later)
	GameSettings.load()
	_same([GameSettings.relay_server(), GameSettings.relay_state(), GameSettings.relay_days(), GameSettings.create_mode, GameSettings.join_mode],
		[FakeRelay.SERVER, "ok", 3, "online", "online"], "存进设置再读出来")
	GameSettings.heard_relay(FakeRelay.SERVER.merged({"address": "别的"}, true), "expired")
	_same(GameSettings.relay_expires, later, "别的服务器说的不算")
	GameSettings.heard_relay(FakeRelay.SERVER, "bad_room")
	_same(GameSettings.relay_expires, later, "别的错误不改")
	GameSettings.heard_relay(FakeRelay.SERVER, "expired")
	_same(GameSettings.relay_state(), "expired", "过期了")
	GameSettings.heard_relay(FakeRelay.SERVER, "", later)
	_same(GameSettings.relay_state(), "ok", "延长了")
	GameSettings.move_relay("203.0.113.5", 46100)
	_same(GameSettings.relay_expires, later, "同一台服务器不动")
	GameSettings.move_relay("198.51.100.7", 5000)
	_same([GameSettings.relay_server(), GameSettings.relay_state(), GameSettings.relay_days()],
		[{"address": "198.51.100.7", "port": 5000, "code": FakeRelay.OK_CODE}, "ok", 0], "换服务器：体验码留着，哪天到期不知道")
	TestFiles.write(GameSettings.path, "[online]\naddress=\"a b\"\nport=99999\ncode=\"abc\"\nexpires=-1\ncreate_mode=\"x\"\njoin_mode=3\n")
	GameSettings.load()
	_same([GameSettings.relay_address, GameSettings.relay_port, GameSettings.relay_code, GameSettings.relay_expires, GameSettings.create_mode, GameSettings.join_mode],
		["", 46100, "", 0, "lan", "lan"], "不合法的当没有")
	GameSettings.player_id = mine[0]
	GameSettings.player_name = mine[1]
	GameSettings.player_avatar = mine[2]
	GameSettings.save()


# ---- 连接 ----

func _try(op: Dictionary, server := FakeRelay.SERVER) -> VersusRelaySocket:
	var socket := VersusRelaySocket.new(server, op)
	for k in 3:
		socket.step()
	return socket


## 握手的每种答复
func _test_answers() -> void:
	var socket := _try({"op": "check"})
	_same([socket.open, socket.done, socket.answer.expires], [true, true, relay.codes.K7M2QD4X8WPN.expires], "check")
	_same(relay.hellos[0], {"v": 1.0, "code": FakeRelay.OK_CODE, "app": "magicqueue", "op": "check"}, "握手发的")
	socket = _try({"op": "create", "most": 14})
	_same([socket.open, socket.done, socket.answer.peer, socket.answer.room.length()], [true, false, 0, 6], "create")
	var room: String = socket.answer.room
	var joined := _try({"op": "join", "room": room.to_lower()})
	_same([joined.open, joined.answer.peer, socket.step()], [true, 1, [{"ev": "join", "peer": 1}]], "join")
	_same(_try({"op": "check"}, FakeRelay.SERVER.merged({"code": "K7M2-QD4X-8WPP"}, true)).error, "bad_code", "没有这个码")
	_same(_try({"op": "join", "room": "ZZZZZZ"}).error, "bad_room", "没有这个房间")
	_same(_try({"op": "resume", "room": room, "token": "x"}).error, "bad_room", "token 不对")
	relay.codes.K7M2QD4X8WPN.max = 2
	_same(_try({"op": "join", "room": room}).error, "code_full", "这个码的人数满了")
	relay.codes.K7M2QD4X8WPN.max = 0
	relay.rooms[room].most = 1
	_same(_try({"op": "join", "room": room}).error, "full", "房间满了")
	for error in ["busy", "bad_request", "no_host"]:
		relay.answer_with = error
		_same(_try({"op": "check"}).error, error, "答 " + error)
	relay.answer_with = ""
	relay.codes.K7M2QD4X8WPN.expires = 1
	_same(_try({"op": "check"}).error, "expired", "过期了")
	relay.install()
	relay.down = true
	_same(_try({"op": "check"}).error, VersusRelay.UNREACHABLE, "连不上")
	relay.down = false
	# 对面不是中转服务：答的看不懂
	for said in ["hi", {"ok": 1}, {"ok": true}, {"ok": true, "expires": 5}, PackedByteArray([1, 2])]:
		socket = VersusRelaySocket.new(FakeRelay.SERVER, {"op": "create", "most": 1})
		socket._pipe.push(said)
		socket.step()
		_same([socket.open, socket.error], [false, "bad_request"], "看不懂的答复 %s" % [said])
	# 关闭码
	for code in VersusRelay.CLOSED:
		socket = _try({"op": "create", "most": 1})
		relay.cut(socket._pipe, code)
		socket.step()
		_same([socket.done, socket.error], [true, VersusRelay.CLOSED[code]], "关闭码 %d" % code)
	socket = _try({"op": "create", "most": 1})
	relay.cut(socket._pipe)
	socket.step()
	_same(socket.error, VersusRelay.LOST, "没有关闭码")
	for error in ["bad_request", "bad_code", "expired", "code_full", "bad_room", "no_host", "full", "busy", "unreachable", "lost", "room_closed", "replaced", "code_removed", "too_slow"]:
		_check(not NetHint.relay_why(error).begins_with("ui.") and NetHint.relay_why(error) != "", "%s 有一句提示" % error)


class Log:
	var lines := []

	func _init(link: VersusLink) -> void:
		var mine: WeakRef = weakref(self)
		link.opened = func(conn): mine.get_ref().lines.append(["opened", conn])
		link.closed = func(conn): mine.get_ref().lines.append(["closed", conn])
		link.received = func(conn, m): mine.get_ref().lines.append([m.type, conn])

	func take() -> Array:
		var out := lines
		lines = []
		return out


## 房主那头的 2 个字节，join / leave / kick，和内存里的并在一起
func _test_frames() -> void:
	_same(VersusRelayHost.frame(3, "ok".to_utf8_buffer()), PackedByteArray([0, 3, 0x6f, 0x6b]), "协议里的例子")
	_same(VersusRelayHost.frame(0x1234, PackedByteArray()), PackedByteArray([0x12, 0x34]), "空的、大的号")
	var hub := VersusMemoryHub.new()
	var host := VersusRelayHost.new(hub.host)
	var log := Log.new(host)
	host.create(FakeRelay.SERVER, 14)
	_check(host.dialing() and not host.up(), "还在握手")
	host.poll()
	host.poll()
	_check(host.up() and host.room != "", "建好了")
	var local := hub.join()
	hub.deliver(0)
	_same(log.take(), [["opened", 1]], "内存里的照它自己的号")
	var room: Dictionary = relay.rooms[host.room]
	_same(room.most, 14, "最多几个成员")
	room.next = 700  # 两个字节都用上
	var ends := []
	var logs := []
	for k in 2:
		var client := VersusRelayClient.new()
		logs.append(Log.new(client))
		client.dial(FakeRelay.SERVER.merged({"room": host.room}))
		client.poll()
		client.poll()
		ends.append(client)
	host.poll()
	var a := VersusHostLink.FIRST + 700
	_same([log.take(), logs.map(func(l): return l.take())], [[["opened", a], ["opened", a + 1]], [[["opened", 0]], [["opened", 0]]]], "成员来了")
	ends[1].send(VersusLink.HOST, {"type": "hi"})
	host.send(a, {"type": "one"})
	host.send(a + 1, {"type": "two"})
	host.send(a + 5, {"type": "nobody"})
	host.send(1, {"type": "home"})
	host.poll()
	for client in ends:
		client.poll()
	local.received = func(_c, m): log.lines.append(["local " + m.type, 0])
	hub.deliver(0)
	_same([log.take(), logs.map(func(l): return l.take())], [[["hi", a + 1], ["local home", 0]], [[["one", 0]], [["two", 0]]]], "谁发的、给谁")
	var data := PackedByteArray()
	data.resize(20000)
	host.send(a, {"type": "big", "data": data})
	ends[1].send(VersusLink.HOST, {"type": "big up", "data": data})
	_check(relay.rooms[host.room].members[700].inbox[-1].size() < 1000, "大的消息压过才发")
	host.poll()
	ends[0].poll()
	_same([log.take(), logs[0].take()], [[["big up", a + 1]], [["big", 0]]], "压过的两头都收得回来")
	# 踢人：之前发的照样到；服务再说他走了不算又一次；他还在路上的不理
	ends[0].send(VersusLink.HOST, {"type": "late"})
	host.send(a, {"type": "bye"})
	host.close(a)
	host.poll()
	ends[0].poll()
	ends[0].poll()
	_same([log.take(), logs[0].take(), ends[0].error], [[], [["bye", 0], ["closed", 0]], "kicked"], "踢人")
	# 自己走的
	ends[1].close(VersusLink.HOST)
	ends[1]._socket._since -= VersusSocket.LINGER  # 关之前要等的那一下，不真的等
	ends[1].poll()
	host.poll()
	_same([log.take(), logs[1].take()], [[["closed", a + 1]], []], "成员自己走：房主知道，自己关的不告诉自己")


# ---- 一次连接 ----

func _host(server := FakeRelay.SERVER) -> VersusSession:
	var session := VersusSession.create(8, "", server)
	session.manual = true
	_run([session])
	return session


func _member(host: VersusSession, who := "device-far") -> VersusSession:
	var mine := GameSettings.player_id
	GameSettings.player_id = who
	var session := VersusSession.join(FakeRelay.SERVER.merged({"room": host.net.room}))
	GameSettings.player_id = mine
	session.manual = true
	_run([host, session])
	return session


func _run(sessions: Array, seconds := 0.5) -> void:
	var left := seconds
	while left > 0:
		for session in sessions:
			session.advance(0.1)
		left -= 0.1


func _free(sessions: Array) -> void:
	for session in sessions:
		session.free()


func _test_session() -> void:
	var opened := []
	var host := VersusSession.create(6, "", FakeRelay.SERVER)
	host.opened.connect(func(): opened.append(host.room_invite()))
	host.manual = true
	_same(host.room_invite(), {}, "还没建好")
	_run([host])
	_same(opened, [{"address": "203.0.113.5", "port": 46100, "room": host.net.room}], "建好了")
	_check(host._beacon == null and host.addresses() == [] and host.net is VersusRelayHost, "不监听、不广播")
	_same(relay.rooms[host.net.room].most, 14, "座位和观战位")
	var far := _member(host)
	_same([far.client.inside, far.reached(), far.client.room.seats[1].no == far.client.no, far.room_invite()],
		[true, true, true, host.room_invite()], "成员进来了，坐下，也有加入信息")
	_same(GameSettings.fit_name(far.client.room.seats[0].name), GameSettings.player_name, "收到了房间的样子")
	_free([host, far])


## 断了带着上一次的 token 回来，回到原来的座位
func _test_old() -> void:
	var host := _host()
	var far := _member(host)
	var end: FakeRelay.End = far.net._socket._pipe
	var token := end.token
	relay.cut(end)
	far.advance(0.1)
	_check(far.lost or relay.hellos[-1].has("old"), "发现断了")
	_run([host, far])
	_same([far.lost, far.client.inside, relay.hellos[-1].get("old"), host.host.room().seats[1].no == far.client.no], [false, true, token, true], "带着 old 回来了")
	# 房主几秒没听到他，把他断开了（没有说再见）：和局域网一样自己连回去
	host.net.close(host.host._find("device-far").conn)
	_run([host, far], 2.0)
	_check(far.client.inside and not far.over, "没有说再见的断开：自己连回去")
	# 真的踢人：不回来
	host.host._do_kick(host.host._find(GameSettings.player_id), far.client.no)
	_run([host, far], 3.0)
	_same([far.client.inside, far.client.reason, far.lost], [false, "kicked", false], "被踢了不重连")
	_free([host, far])


## 哪些接着试、哪些不试
func _test_final() -> void:
	for case in [["no_host", false], ["full", false], ["code_full", false], ["bad_room", true], ["busy", true], ["expired", true], ["bad_code", true]]:
		var host := _host()
		var far := _member(host)
		var told := []
		far.gave_up.connect(func(why): told.append(why))
		relay.answer_with = case[0]
		relay.cut(far.net._socket._pipe)
		_run([host, far], 3.0)
		_same([told, far.lost, far.failed >= 1], [[case[0]] if case[1] else [], not case[1], not case[1]], "重连时答 " + case[0])
		relay.answer_with = ""
		_run([host, far], 2.0)
		_same(far.client.inside, not case[1], "之后 " + case[0])
		_free([host, far])
	for code in [4011, 4013, 4014]:
		var host := _host()
		var far := _member(host)
		var told := []
		far.gave_up.connect(func(why): told.append(why))
		relay.cut(far.net._socket._pipe, code)
		_run([host, far], 3.0)
		_same([told, far.client.inside], [[VersusRelay.CLOSED[code]], false], "关闭码 %d 不用再试" % code)
		_free([host, far])
	# 第一次就没进去：不重试，原因在 relay_error
	var lonely := VersusSession.join(FakeRelay.SERVER.merged({"room": "ZZZZZZ"}))
	lonely.manual = true
	_run([lonely], 3.0)
	_same([lonely.relay_error(), lonely.reached(), lonely.lost, relay.hellos[-1].op], ["bad_room", false, false, "join"], "第一次没进去")
	lonely.free()
	relay.answer_with = "code_full"
	var told := []
	var host := VersusSession.create(8, "", FakeRelay.SERVER)
	host.manual = true
	host.gave_up.connect(func(why): told.append(why))
	_run([host], 3.0)
	_same(told, ["code_full"], "建不了房间：说一次")
	host.free()


## 房主断了 60 秒内回来：房间码不变，断着的时候照旧走，成员自己回来
func _test_resume() -> void:
	var host := _host()
	var far := _member(host)
	for i in range(2, 8):
		host.client.ask("add_bot", [i])
	host.client.ask("ready", [true])
	far.client.ask("ready", [true])
	_run([host, far])
	host.client.ask("start")
	_run([host, far])
	var run := host.host.run
	_same([run != null, far.client.view().get("turn")], [true, 1], "开始了")
	var room: String = host.net.room
	# 别人都准备了，只差成员：断的那一下所有成员都算掉线，备战不能因此被砍短
	for seat in run.seats:
		if seat.index != 1:
			seat.bot = null
			seat.bot_at = INF
			seat.ready = true
	var deadline := run.deadline
	relay.down = true
	relay.cut(host.net._socket._pipe)
	var before := run.time
	_run([host, far], 5.0)
	_check(host.lost and host.failed >= 2 and not host.over and far.lost, "连不上：两边都接着试")
	_check(run.time - before > 4.5 and host.client.inside and not run.seats[1].manned(), "断着的时候房主自己的照旧走，成员算掉线")
	relay.down = false
	_run([host, far], 4.0)
	_same([host.lost, host.net.room, far.lost, far.client.inside, run.seats[1].manned()], [false, room, false, true, true], "都回来了，房间码不变")
	_same([run.deadline, run.frozen.is_empty()], [deadline, true], "备战没有被砍短")
	_same(VersusWire.check(_still(far.client.view())), VersusWire.check(_still(run.view_for("device-far", -1))), "成员手里的和房主的一样")
	_free([host, far])


func _still(view: Dictionary) -> Dictionary:
	var out := view.duplicate()
	out.erase("elapsed")
	return out


func _test_room_gone() -> void:
	var host := _host()
	var told := []
	host.gave_up.connect(func(why): told.append(why))
	relay.down = true
	relay.cut(host.net._socket._pipe)
	_run([host], 3.0)
	relay.drop_rooms()
	relay.down = false
	_run([host], 3.0)
	_same([told, host.lost, host.room_invite(), host.client.inside], [["bad_room"], false, {}, true], "回不去了：说一次，自己的界面还在")
	_run([host], 3.0)
	_same(told.size(), 1, "不再试了")
	host.free()
	# 一直连不上
	host = _host()
	told.clear()
	host.gave_up.connect(func(why): told.append(why))
	relay.down = true
	relay.cut(host.net._socket._pipe)
	_run([host], VersusSession.HOLD - 2)
	_same(told, [], "还在试")
	_run([host], 5.0)
	_same(told, [VersusRelay.UNREACHABLE], "太久了不试了")
	host.free()


## 换了网络：线断了、两边都不知道，不等超时
func _test_moved() -> void:
	relay.codes.K7M2QD4X8WPN.max = 2  # 老的连接占着名额也回得来
	var host := _host()
	var far := _member(host)
	_run([host, far], 1.5)
	var room: String = host.net.room
	var hellos := relay.hellos.size()
	_addresses = ["192.168.1.9", "10.0.0.2"]
	_run([host, far], 2.0)
	_same(relay.hellos.size(), hellos, "只多了一个地址：不动")
	far.net._socket._pipe.dead = true
	_addresses = ["10.0.0.2"]
	_run([far], 1.2)
	_run([host, far], 0.3)
	_same([far.lost, far.client.inside, relay.hellos[hellos].op, relay.hellos[hellos].has("old")], [false, true, "join", true], "成员：马上带着 old 重连")
	_run([host, far], 2.0)
	_check(host.net.up() and not host.lost and host.net.room == room and relay.hellos.any(func(h): return h.op == "resume"), "房主：马上 resume")
	_check(far.client.inside, "成员跟着回来")
	_free([host, far])


## 房主退出：成员知道房间关了，房间马上没了
func _test_leave() -> void:
	var host := _host()
	var far := _member(host)
	var room: String = host.net.room
	var net := host.net
	host.leave()
	_run([far])
	_same([far.client.reason, relay.rooms.has(room)], ["room_closed", false], "房主关了房间")
	net.poll()
	_check(net.idle(), "关完了")
	_free([host, far])
	host = _host()
	far = _member(host)
	far.leave()
	_run([host], 0.2)
	_same(host.host.room().seats[1], {}, "成员退出：座位空出来")
	_free([host, far])
	for node in (Engine.get_main_loop() as SceneTree).root.get_children():
		if node is VersusSession.Closing:
			node.free()
