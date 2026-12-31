extends "res://tests/run_harness.gd"
## 多人的消息、房主和客户端（VersusLink、VersusMemoryHub、VersusWire、VersusHost、VersusClient）：一个进程里一个房主和几个客户端，走内存里的连接，
## 消息都编成字节再解开。最要紧的一条：每一步之后每个客户端手里的 view() 等于房主现在给他的 view_for（_in_sync）。
## 规则在 docs/design/versus.md 2.8、2.9、3.2。客户端按人机的打法出操作（Player），编号是 device-secret-0、1……，0 是房主。

const Versus := preload("res://cli/versus_common.gd")
const SECONDS := 12.0
## 种子：大一点，收到的字节里搜得出来
const SEED := 1311768467463790321
## 一局打到这个回合为止没完就算有问题
const LONGEST := 60


## 一个客户端和它的机器人、它收到过的东西
class Player:
	var client: VersusClient
	var conn := 0
	## 连上过的全部连接收到的字节
	var got: Array[PackedByteArray] = []
	## [操作, 原因, 发生了什么]，不是空的原因也在里面
	var replies := []
	var notices := []
	var left := []
	var hand: Versus.Hand
	## 房主最近给过他的 view_for：[时刻, view]（_in_sync 看压着没发的）
	var past := []


	func who() -> String:
		return client.who


## 一个房主、几个客户端、一只钟
class Table:
	var hub := VersusMemoryHub.new()
	var host: VersusHost
	var players: Array[Player] = []
	var now := 100.0
	## 出操作的间隔
	var pace := 0.7
	## 每做成一步调一次：on_act.call(第几个客户端, 操作, 参数)
	var on_act := Callable()


	func _init(resumed := false) -> void:
		host = VersusHost.resume(hub.host, id(0), seconds) if resumed else VersusHost.new(hub.host, id(0), seconds)
		if not resumed:
			host.seed_value = SEED
		var mine: WeakRef = weakref(self)
		hub.on_bytes = func(conn, to_host, bytes):
			for p in mine.get_ref().players:
				if p.conn == conn and not to_host:
					p.got.append(bytes)
		host.advance(now)

	static func id(i: int) -> String:
		return "device-secret-%d" % i

	static func seconds(_sim: Dictionary) -> float:
		return SECONDS

	func add(i: int, password := "") -> Player:
		var p := Player.new()
		p.client = VersusClient.new(id(i), "玩家%d" % i, "tiger")
		p.client.password = password
		players.append(p)
		wire(p)
		connect_(p)
		return p

	static func wire(p: Player) -> void:
		var ref: WeakRef = weakref(p)
		p.client.replied.connect(func(_seq, op, why, events): ref.get_ref().replies.append([op, why, events]))
		p.client.noticed.connect(func(n): ref.get_ref().notices.append(n))
		p.client.left.connect(func(why): ref.get_ref().left.append(why))

	func connect_(p: Player) -> void:
		var link := hub.join()
		p.conn = VersusMemoryHub.conn_of(link)
		p.client.advance(now)
		p.client.connect_to(link)
		tick(0)

	## 换一个什么都不记得的客户端重连（路上的旧消息全丢掉）
	func restart(p: Player) -> void:
		hub.cut(p.conn)
		p.client = VersusClient.new(p.client.who, p.client.name, p.client.avatar)
		p.hand = null
		p.past = []
		wire(p)
		connect_(p)

	func tick(dt: float) -> void:
		now += dt
		hub.now = now
		host.advance(now)
		for p in players:
			p.client.advance(now)
		hub.deliver(now)

	## 拔网线：两边马上知道
	func cut(p: Player) -> void:
		hub.cut(p.conn)
		tick(0)

	func pass_(t: float) -> void:
		while t > 0:
			tick(minf(t, 1.0))
			t -= 1.0

	func ask(p: Player, op: String, args := []) -> String:
		var from := p.replies.size()
		p.client.ask(op, args)
		hub.deliver(now)
		return p.replies[from][1] if p.replies.size() > from else "没回"

	## 做一步，等到结果（没有延迟时）；返回原因
	func act(p: Player, op: String, args := []) -> String:
		var from := p.replies.size()
		var out := p.client.act(op, args)
		if out.reason in ["", VersusClient.WAIT]:
			if on_act.is_valid():
				on_act.call(players.find(p), op, args)
			hub.deliver(now)
			return p.replies[from][1] if p.replies.size() > from else "没回"
		return out.reason

	## 都坐下、补满人机、准备、开始
	func start() -> void:
		for i in host.room().seats.size():
			if host.room().seats[i].is_empty():
				ask(players[0], "add_bot", [i])
		for p in players:
			ask(p, "ready", [true])
		ask(players[0], "start")

	## 每个客户端按人机的打法做到点的一步，每做一步调一次 after；返回做了几步
	func play(after := Callable()) -> int:
		var steps := 0
		for p in players:
			if _play_one(p):
				steps += 1
				if after.is_valid():
					after.call()
		return steps

	func _play_one(p: Player) -> bool:
		if p.hand == null:
			var ref: WeakRef = weakref(self)
			var player: WeakRef = weakref(p)
			p.hand = Versus.Hand.new(p.client, func(op, args):
				var why: String = ref.get_ref().act(player.get_ref(), op, args)
				return "" if why == "没回" else why)
		p.hand.pace = pace
		return p.hand.step(now)

	## 一次走多久：备战、拍卖细一点，战斗粗一点
	func step() -> float:
		return 0.35 if host.run.phase in [VersusRun.BUILD, VersusRun.AUCTION] else 1.5


func _init() -> void:
	super._init("[versus-net] ")


func run() -> Array[String]:
	var old_save := VersusSave.path
	VersusSave.path = TestFiles.path("versus_net.json")
	for test in tests():
		_groups += 1
		test.call()
	VersusSave.clear()
	VersusSave.path = old_save
	print("多人的消息：%d 组" % _groups)
	return failures


func tests() -> Array:
	return [_test_wire, _test_older, _test_address, _test_broadcast, _test_link, _test_pack, _test_gaps, _test_same_device, _test_hello, _test_room, _test_room_in_game, _test_beat, _test_predict, _test_predict_random, _test_late, _test_gap,
		_test_secrets, _test_freeze_secrets, _test_freeze_at_once, _test_stale_asks, _test_reconnect, _test_delay, _test_resume, _test_stand_in, _test_to_room, _test_full_eight, _test_full_one]


# ---- 工具 ----

func _table(humans: int, players := 8) -> Table:
	var table := Table.new()
	for i in humans:
		table.add(i)
	if players == 6:
		table.ask(table.players[0], "set_players", [6])
	table.start()
	_same(table.host.stage, VersusHost.GAME, "%d 个客户端开始了" % humans)
	return table


## 每个客户端手里的等于房主现在给他的。exact 为假时，别人的公开信息、牌库还剩几张可以是一秒之内的（最多每秒发一次）
func _in_sync(table: Table, label: String, exact := false) -> void:
	if table.host.run == null or table.host.stage != VersusHost.GAME:
		return
	var common := VersusView.common_of(table.host.run)  # 大家都一样的那部分算一次
	for p in table.players:
		if not p.client.inside:
			continue
		var expected := VersusView.view_for(table.host.run, p.who(), table.host._find(p.who()).watching, common)
		p.past.append([table.now, expected])
		while p.past.size() > 1 and p.past[1][0] <= table.now - VersusHost.PUBLIC_GAP:
			p.past.pop_front()
		var problem := _difference(p.client.view(), expected, [] if exact else p.past)
		if problem:
			failures.append(_prefix + "%s：第 %d 回合 %s，%s 手里的和房主的不一样 %s" % [label, expected.turn, expected.phase, p.who(), problem])


## 等压着没发的都发出去，再逐项比
func _settled(table: Table, label: String) -> void:
	table.tick(1.1)
	_in_sync(table, label, true)


## 差在哪，"" 是一样
func _difference(got: Dictionary, expected: Dictionary, past: Array) -> String:
	if got.is_empty():
		return "没有状态"
	if absf(got.elapsed - expected.elapsed) > 0.001:
		return "时间 %s，应为 %s" % [got.elapsed, expected.elapsed]
	var a := got.duplicate()
	var b := expected.duplicate()
	if past:
		a.seats = a.seats.duplicate()
		for i in a.seats.size():
			var theirs: Dictionary = b.seats[i]
			if i != b.seat and a.seats[i] != theirs:
				# 压着的那几项整个换成房主的，前提是这一份在一秒之内给过
				var held: Array = VersusView.PUBLIC.map(func(k): return a.seats[i][k])
				if past.any(func(old): return VersusView.PUBLIC.map(func(k): return old[1].seats[i][k]) == held):
					a.seats[i] = a.seats[i].duplicate()
					for k in VersusView.PUBLIC:
						a.seats[i][k] = theirs[k]
		if past.any(func(old): return old[1].stock == a.stock):
			a.stock = b.stock
	a.elapsed = 0.0
	b.elapsed = 0.0
	if a == b or VersusWire.check(a) == VersusWire.check(b):
		return ""
	return str(VersusWire.diff(a, b)).left(400)


# ---- 协议、连接 ----

func _test_wire() -> void:
	var a := {"x": 1, "list": [{"k": 1}, {"k": 2}], "deep": {"p": [1, 2], "q": {}}, "stock": {"tiger": 3, "naga": 4}}
	var b := {"x": 1, "list": [{"k": 1}, {"k": 5}], "deep": {"p": [1, 2, 3], "q": {"n": 1}}, "stock": {"tiger": 2, "naga": 4}}
	var changes := VersusWire.diff(a, b)
	_same(changes, [[["list", 1, "k"], 5], [["deep", "p"], [1, 2, 3]], [["deep", "q"], {"n": 1}], [["stock", "tiger"], 2]], "只写变了的")
	var c := a.duplicate(true)
	VersusWire.apply(c, changes)
	_same(c, b, "合起来一样")
	_same(VersusWire.diff(b, b.duplicate(true)), [], "没变是空的")
	_same(VersusWire.diff({"q": {"n": 1}, "l": [{"a": 1}]}, {"q": {}, "l": []}), [[["q"], {}], [["l"], []]], "少了键、长短变了整个换")
	_same(VersusWire.check({"a": 1, "b": {"c": 2.0, "d": [1]}}), VersusWire.check({"b": {"d": [1.0], "c": 2}, "a": 1}), "校验值和键的先后、整数还是小数无关")
	_check(VersusWire.check({"a": 1}) != VersusWire.check({"a": 2}), "内容变了校验值就变")
	_same(VersusWire.differences(VersusWire.versions()), [], "版本一样")


## 版本差在哪、哪一边旧
func _test_older() -> void:
	var older := func(host: Dictionary, client: Dictionary) -> String:
		return VersusWire.older(host.keys().map(func(k): return {"what": k, "host": host[k], "client": client.get(k)}))
	_same([older.call({"game": "0.4.0"}, {"game": "0.3.2"}), older.call({"game": "0.4.0-alpha"}, {"game": "0.4.0"}), older.call({"game": "0.10.0"}, {"game": "0.9.9"}),
		older.call({"protocol": 4}, {"protocol": 5}), older.call({"battle": 9}, {"battle": 8}), older.call({"data": "a"}, {"data": "b"}),
		older.call({"game": "0.4.0", "protocol": 4}, {"game": "0.5.0", "protocol": 3}), older.call({"game": "0.4.0"}, {})],
		["client", "host", "client", "host", "client", "", "host", ""], "哪一边旧")


## 手动填的地址怎么解、这台设备的地址列哪些、广播发到哪
func _test_address() -> void:
	var at := func(address: String, port := 46010) -> Dictionary: return {"address": address, "port": port}
	for pair in [["192.168.1.23", at.call("192.168.1.23")], [" 192.168.1.23:46011 ", at.call("192.168.1.23", 46011)], ["192。168。1。23：7", at.call("192.168.1.23", 7)],
			["my-mac.local", at.call("my-mac.local")], ["mac.tail1.ts.net:46012", at.call("mac.tail1.ts.net", 46012)], ["fd7a:115c::1", at.call("fd7a:115c::1")],
			["[fd7a:115c::1]", at.call("fd7a:115c::1")], ["[fd7a:115c::1]:46011", at.call("fd7a:115c::1", 46011)],
			["", {}], ["192.168.1", {}], ["192.168.1.999", {}], ["192.168.1.23:", {}], ["192.168.1.23:0", {}], ["192.168.1.23:70000", {}], ["192.168.1.23:4x", {}],
			["a b", {}], ["房主", {}], ["http://a/b", {}], ["[fd7a::1", {}], ["[abc]:1", {}], ["1:2:3", {}]]:
		_same(VersusLan.parse(pair[0]), pair[1], "地址 %s" % pair[0])
	for where in [at.call("10.0.0.2"), at.call("fd7a::1", 46011)]:
		_same(VersusLan.parse(VersusLan.join(where.address, where.port)), where, "写出去再解回来")
	var mine := VersusLan.addresses([{"addresses": ["127.0.0.1", "0:0:0:0:0:0:0:1", "fe80:0:0:0:0:0:0:1"]}, {"addresses": ["fe80:0:0:0:1:2:3:4", "240e:0:0:0:1:2:3:4", "192.168.1.94"]},
		{"addresses": ["100.101.2.3", "fd7a:115c:0:0:0:0:0:1"]}, {"addresses": ["198.18.0.0", "169.254.12.7"]}, {"addresses": ["192.168.1.94"]}])
	_same(mine, ["192.168.1.94", "100.101.2.3", "240e:0:0:0:1:2:3:4", "fd7a:115c:0:0:0:0:0:1"], "回环、链路本地、代理的虚拟网卡不列，IPv4 在前")
	_same(VersusLan.targets(mine), ["255.255.255.255", "192.168.1.255", "100.101.2.255"], "广播发到哪")


## 广播：编、解，乱七八糟的不认，列表的过期和换地址，内容里没有编号
func _test_broadcast() -> void:
	GameSettings.player_id = Table.id(0)
	GameSettings.player_name = "小满"
	GameSettings.player_avatar = "tiger"
	var session := VersusSession.create(8, "12")
	session.manual = true
	session.advance(0.1)
	var info := session.room_info()
	info.port = 46011
	_same([info.name, info.owner, info.people, info.seats, info.password, info.turn], ["小满的房间", "小满", 1, 8, true, 0], "广播的内容")
	var bytes := VersusLan.encode(info)
	_check(not bytes.get_string_from_utf8().contains(Table.id(0)) and bytes.size() < 600, "没有编号，%d 字节" % bytes.size())
	_same(VersusWire.differences(VersusLan.decode(bytes).versions), [], "解开之后版本照样对得上")
	for bad in ["", "x", "{", "[]", "{}", JSON.stringify(info), JSON.stringify(info.merged({"magic": "别的游戏"})), JSON.stringify(info.merged({"magic": VersusLan.MAGIC, "port": 0}, true)),
			JSON.stringify(info.merged({"magic": VersusLan.MAGIC, "people": "1"}, true)), JSON.stringify(info.merged({"magic": VersusLan.MAGIC, "name": "长".repeat(2000)}, true))]:
		_same(VersusLan.decode(bad.to_utf8_buffer()), {}, "不认：%s" % bad.left(40))
	var finder := VersusFinder.new()
	finder.hear(bytes, "192.168.1.2", 10.0)
	finder.hear(bytes, "10.0.0.2", 10.1)
	_same(finder.rooms.map(func(r): return [r.address, r.port, r.differs]), [["192.168.1.2", 46011, []]], "同一个房间从两个地址收到只列一条")
	finder.hear(bytes, "10.0.0.2", 12.5)
	_same(finder.rooms[0].address, "10.0.0.2", "原来的地址没有声音了就换")
	var other := info.duplicate(true)
	other.id = "other"
	other.versions.game = "0.1.0"
	finder.hear(VersusLan.encode(other), "192.168.1.3", 14.0)
	_same(finder.rooms.map(func(r): return VersusWire.older(r.differs)), ["", "host"], "版本对不上的也列着")
	finder._tried = INF  # 不真的占端口
	finder.advance(12.4 + VersusLan.EXPIRE)
	_same(finder.rooms.size(), 2, "还没过期")
	finder.advance(12.5 + VersusLan.EXPIRE)
	_same(finder.rooms.map(func(r): return r.id), ["other"], "几秒没有声音的去掉")
	session.free()
	GameSettings.load()


## 设备停过（手机切到后台）：客户端停得短、阶段没变就接着打；停着的时候阶段变了，要重新连；房主停的那一段不算，各端对回来
func _test_gaps() -> void:
	var table := _table(2)
	var one := table.players[1]
	table.pass_(3)
	# 客户端停 4 秒：房主照走，消息在路上攒着
	var sleep := func(seconds: float):
		table.hub.delays[one.conn] = 0.0
		for k in int(seconds / 0.5):
			table.now += 0.5
			table.host.advance(table.now)
			table.players[0].client.advance(table.now)
		one.client.advance(table.now)
		table.hub.deliver(table.now)
	sleep.call(4.0)
	_check(one.client.inside and not one.client.stale, "停得短，阶段没变：接着打")
	table.tick(0.3)
	_in_sync(table, "停过之后")
	table.host.run.deadline = table.host.run.time + 2.0
	sleep.call(4.0)
	_check(one.client.stale, "停着的时候阶段变了：钟不准，要重新连")
	table.connect_(one)
	_check(one.client.inside and not one.client.stale, "重新连上了")
	_in_sync(table, "重新连上", true)
	# 房主停了一会儿，它自己的钟不走，客户端的走到前面去了
	one.client.advance(one.client._now + 1.5)
	_check(absf(one.client.seconds() - table.host.run.view_for(one.who(), -1).elapsed) > 1.0, "钟差开了")
	table.host.resync()
	table.host.advance(table.now)
	table.hub.deliver(table.now)
	_check(absf(one.client.seconds() - table.host.run.view_for(one.who(), -1).elapsed) < 0.2, "房主回来发一次整份的，对回来了")


## 房主那台设备上又开了一个游戏来连：不让进，房主自己的界面不受影响
func _test_same_device() -> void:
	var table := Table.new()
	var owner := table.add(0)
	var again := VersusClient.new(owner.who(), "又一个", "tiger")
	again.advance(table.now)
	again.connect_to(table.hub.join())
	table.tick(0)
	_same([again.inside, again.reason, owner.client.inside], [false, "invalid", true], "同一台设备")


func _test_link() -> void:
	var hub := VersusMemoryHub.new()
	var log := []
	hub.host.opened = func(conn): log.append(["host opened", conn])
	hub.host.closed = func(conn): log.append(["host closed", conn])
	hub.host.received = func(conn, m): log.append(["host got", conn, m])
	var end := hub.join()
	var other := hub.join()
	end.opened = func(conn): log.append(["opened", conn])
	end.closed = func(conn): log.append(["closed", conn])
	end.received = func(conn, m): log.append(["got", conn, m])
	hub.deliver(0)
	_same(log, [["host opened", 1], ["opened", 0], ["host opened", 2]], "连上了")
	log.clear()
	var sent := {"type": "x", "list": [1, 2.5]}
	end.send(VersusLink.HOST, sent)
	sent.list.append(3)
	hub.host.send(1, {"type": "y"})
	_same(log, [], "没送之前收不到")
	hub.deliver(0)
	_same(log, [["host got", 1, {"type": "x", "list": [1, 2.5]}], ["got", 0, {"type": "y"}]], "编成字节再解开：发的人之后改了也不影响")
	log.clear()
	hub.delay = 0.2
	end.send(VersusLink.HOST, {"type": "slow"})
	hub.delays[1] = INF
	hub.host.send(1, {"type": "never"})
	other.send(VersusLink.HOST, {"type": "z"})
	hub.deliver(0.1)
	_same(log, [], "还没到")
	hub.deliver(0.2)
	_same(log.map(func(l): return l[2].type), ["slow", "z"], "到了，按先后")
	_same(hub.waiting(), 1, "一直不到的还在路上")
	hub.drop_unread(1)
	_same(hub.waiting(), 0, "丢掉还没收的")
	hub.delays.clear()
	log.clear()
	hub.host.send(1, {"type": "bye"})
	hub.host.close(1)
	hub.host.send(1, {"type": "after"})
	end.send(VersusLink.HOST, {"type": "ignored"})
	hub.deliver(1)
	_same(log.map(func(l): return l[0]), ["got", "closed"], "关掉之前发的照样到，之后的不收不发，自己关的不告诉自己")
	hub.host.closed = func(conn): log.append(["host closed", conn])
	hub.cut(2)
	_same(log[-1], ["host closed", 2], "突然断开")
	var bytes := PackedByteArray()
	bytes.resize(VersusLink.MAX_BYTES)
	_check(VersusLink.fits(bytes), "64 KB 可以")
	bytes.append(0)
	_check(not VersusLink.fits(bytes), "超过 64 KB 不行")


## 编出来正好 size 个字节的一条消息
func _sized(size: int) -> Dictionary:
	var message := {"type": "x", "data": PackedByteArray()}
	message.data.resize(size - var_to_bytes(message).size())
	for i in message.data.size():
		message.data[i] = i % 7
	return message


## 大的消息压缩
func _test_pack() -> void:
	var packed := func(size: int) -> PackedByteArray: return VersusLink.pack(var_to_bytes(_sized(size)))
	for size in [100, VersusLink.PACK_OVER, VersusLink.PACK_OVER + 4, 20000, VersusLink.MAX_BYTES]:
		var bytes: PackedByteArray = packed.call(size)
		_same([bytes[0] == VersusLink.PACKED, bytes.size() < size], [size > VersusLink.PACK_OVER, size > VersusLink.PACK_OVER], "%d 字节压不压" % size)
		_check(VersusLink.unpack(bytes) == _sized(size), "%d 字节收得回来" % size)
	_check(VersusLink.unpack(var_to_bytes(_sized(5000))) == _sized(5000), "大的没压也收")
	# 解出来太大的：写着多大的、写小了骗人的
	var huge := PackedByteArray([VersusLink.PACKED, 0, 0, 0, 0])
	var zeros := PackedByteArray()
	zeros.resize(8 * 1024 * 1024)
	huge.append_array(zeros.compress(FileAccess.COMPRESSION_ZSTD))
	_check(huge.size() < VersusLink.MAX_BYTES, "压过的本身不大")
	for size in [zeros.size(), VersusLink.MAX_BYTES + 1, VersusLink.MAX_BYTES, 10, 0, 0xffffffff]:
		huge.encode_u32(1, size)
		_same(VersusLink.unpack(huge), {}, "解出来太大的，写着 %d" % size)
	# 坏的
	var good: PackedByteArray = packed.call(5000)
	var torn := good.slice(0, good.size() / 2)
	var wrong := good.duplicate()
	wrong.encode_u32(1, 5004)
	for bytes in [PackedByteArray(), PackedByteArray([VersusLink.PACKED]), good.slice(0, 5), torn, wrong, PackedByteArray([VersusLink.PACKED, 9, 0, 0, 0, 1, 2, 3, 4]),
			VersusLink.pack(var_to_bytes(range(2000))), var_to_bytes(range(3)), var_to_bytes({"type": 3})]:
		_same(VersusLink.unpack(bytes), {}, "坏的 %d 字节" % bytes.size())
	# 走一遍内存里的连接：坏的不理，后面的照收；进房间的几条不压，别的版本也看得懂
	var hub := VersusMemoryHub.new()
	var got := []
	hub.host.received = func(_c, m): got.append(m)
	var end := hub.join()
	end.send(VersusLink.HOST, _sized(20000))
	end._send(VersusLink.HOST, torn)
	end.send(VersusLink.HOST, _sized(100))
	hub.deliver(0)
	_check(got == [_sized(20000), _sized(100)], "内存里的连接")
	var table := Table.new()
	var first := []
	table.hub.on_bytes = func(_c, _to_host, bytes): first.append(bytes)
	table.host.password = "12"
	table.add(1, "3")
	_same(first.map(func(b): return [VersusLink.unpack(b).type, b[0] == VersusLink.PACKED]), [["beat", false], ["hello", false], ["refused", false]], "进房间的几条不压")


# ---- 房间 ----

func _rows(table: Table) -> Array:
	return table.host.room().seats.map(func(s): return "" if s.is_empty() else "bot" if s.bot else s.name)


## 进房间：版本、密码、自动坐下的三种情况、观战位满了
func _test_hello() -> void:
	var table := Table.new()
	table.host.password = "1234"
	var owner := table.add(0, "1234")
	_same([owner.client.inside, _rows(table)[0], table.host.room().owner], [true, "玩家0", owner.client.no], "房主进来坐第一个空位")
	var wrong := table.add(1, "12")
	_same([wrong.client.inside, wrong.client.reason, wrong.left], [false, "password", ["password"]], "密码不对")
	wrong.client.password = "1234"
	table.connect_(wrong)
	_same([wrong.client.inside, _rows(table)[1]], [true, "玩家1"], "改对了进得来，坐第二个空位")
	# 版本：每一样都核对，说明差在哪（消息直接写，编一个旧版本的客户端）
	for key in ["game", "data", "battle", "protocol"]:
		var link := table.hub.join()
		var got := []
		link.received = func(_c, m): got.append(m)
		table.hub.deliver(table.now)
		var theirs := VersusWire.versions().merged({key: "旧的"}, true)
		link.send(VersusLink.HOST, {"type": "hello", "who": "x", "name": "x", "avatar": "tiger", "password": "1234", "versions": theirs})
		table.hub.deliver(table.now)
		_same(got, [{"type": "refused", "reason": "version", "differs": [{"what": key, "host": VersusWire.versions()[key], "client": "旧的"}]}], "%s 不一样进不来" % key)
	# 坏的消息：不理或者说不对，不出错
	var bad := table.hub.join()
	var answers := []
	bad.received = func(_c, m): answers.append(m)
	table.hub.deliver(table.now)
	for m in [{"type": "act", "seq": 1, "op": "refresh", "args": []}, {"type": "nothing"}, {"type": "beat"}, {"type": "hello"}]:
		bad.send(VersusLink.HOST, m)
	table.hub.deliver(table.now)
	_same(answers.map(func(m): return [m.type, m.reason]), [["refused", "invalid"]], "没握手的请求不理，握手的字段不对进不来")
	for i in range(2, 7):
		table.add(i, "1234")
	table.ask(owner, "add_bot", [7])
	_same(_rows(table)[7], "bot", "加人机")
	table.add(7, "1234")
	_same(_rows(table)[7], "玩家7", "没有空位：顶掉一个人机")
	for i in range(8, 14):
		table.add(i, "1234")
	_same([table.host.watchers().size(), table.players[-1].client.inside], [6, true], "都是真人：进观战位")
	_same(table.add(14, "1234").client.reason, "full", "观战位最多 6 个")
	# 同一个编号又连上来：换成新的
	var twin := table.add(1, "1234")
	_same([twin.client.inside, wrong.client.reason, _rows(table)[1]], [true, "replaced", "玩家1"], "同一个人又连上来：旧的断开，座位还是他的")


func _test_room() -> void:
	var table := Table.new()
	var owner := table.add(0)
	var one := table.add(1)
	var two := table.add(2)
	# 座位和观战位之间换
	_same([table.ask(one, "sit", [0]), table.ask(one, "sit", [1]), table.ask(one, "sit", [9]), table.ask(one, "sit", ["1"])], ["taken", "same", "invalid", "invalid"], "坐不了的")
	_same([table.ask(one, "ready", [true]), table.ask(one, "sit", [5]), _rows(table)[1], _rows(table)[5]], ["", "", "", "玩家1"], "换到空位")
	_check(not one.client.room.seats[5].ready, "换座位准备取消")
	table.ask(owner, "add_bot", [6])
	_same([table.ask(one, "sit", [6]), _rows(table)[6], _rows(table)[5]], ["", "玩家1", ""], "换到人机的位置")
	_same([table.ask(one, "stand"), table.ask(one, "stand"), one.client.room.watchers.map(func(w): return w.name)], ["", "same", ["玩家1"]], "去观战位")
	_same([table.ask(one, "ready", [true]), table.ask(one, "sit", [1])], ["invalid", ""], "观战的不用准备；再坐回来")
	_check(table.players.all(func(p): return p.client.room == table.host.room()), "每个人看到的房间一样")
	_check(not "device-secret" in str(table.host.room()), "房间里没有编号")
	# 只有房主能做的
	for op in [["add_bot", [4]], ["remove_bot", [4]], ["kick", [two.client.no]], ["set_players", [6]], ["set_password", ["x"]], ["start", []]]:
		_same(table.ask(one, op[0], op[1]), "not_owner", "不是房主不能 %s" % op[0])
	_same([table.ask(one, "pause"), table.ask(one, "watch", [0]), table.ask(one, "nothing")], ["late", "late", "unknown"], "对局中才能做的、没有的")
	_same([table.ask(owner, "add_bot", [0]), table.ask(owner, "add_bot", [4]), table.ask(owner, "remove_bot", [4]), table.ask(owner, "remove_bot", [0])], ["taken", "", "", "invalid"], "加人机、去掉人机")
	# 踢人：座位空出来，能再进来
	_same([table.ask(owner, "kick", [two.client.no]), two.client.reason, _rows(table)[2], table.ask(owner, "kick", [owner.client.no])], ["", "kicked", "", "invalid"], "踢人")
	table.connect_(two)
	_same([two.client.inside, _rows(table)[2]], [true, "玩家2"], "被踢的能再进来")
	# 切 6 人场
	table.ask(two, "sit", [7])
	_same(table.ask(owner, "set_players", [6]), "taken", "后两个座位有真人不能切 6 人")
	table.ask(two, "sit", [2])
	table.ask(owner, "add_bot", [7])
	_same([table.ask(owner, "set_players", [6]), _rows(table).size(), table.ask(owner, "set_players", [6]), table.ask(owner, "set_players", [7])], ["", 6, "same", "invalid"], "空的、人机可以")
	_same([table.ask(owner, "set_players", [8]), _rows(table).size(), table.ask(owner, "set_players", [6])], ["", 8, ""], "切回 8 人")
	# 改密码
	table.ask(owner, "set_password", ["abc"])
	_same([one.client.room.password, table.add(3).client.reason], [true, "password"], "改了密码")
	# 开始的条件
	_same(table.ask(owner, "start"), "empty_seat", "没坐满")
	for i in [3, 4, 5]:
		table.ask(owner, "add_bot", [i])
	table.ask(owner, "ready", [true])
	table.ask(one, "ready", [true])
	_same(table.ask(owner, "start"), "not_ready", "还有真人没准备")
	table.ask(two, "ready", [true])
	table.cut(one)
	_same([owner.client.room.seats[1].online, owner.client.room.seats[1].ready, table.ask(owner, "start")], [false, false, "not_ready"], "掉线：座位留着，准备取消")
	table.connect_(one)
	_same([one.client.inside, owner.client.room.seats[1].online], [true, true], "回来还是自己的座位（不用再对密码）")
	table.ask(one, "ready", [true])
	two.client.leave()
	table.tick(0)
	_same([_rows(table)[2], two.left], ["", ["kicked", ""]], "自己退出：座位空出来")
	table.ask(owner, "add_bot", [2])
	_same([table.ask(owner, "start"), table.host.stage, one.client.view().me], ["", VersusHost.GAME, 1], "坐满、都准备了：开始")
	_in_sync(table, "开始了", true)
	_same(table.host.run.seats.map(func(s): return s.name), _rows_names(table), "人机的名字和准备房间里一样")
	# 房主退出就是关房间
	owner.client.leave()
	table.tick(0)
	_same([table.host.stage, one.client.reason], [VersusHost.CLOSED, "room_closed"], "房主退出：别人看到房间关了")
	table.connect_(one)
	_check(not one.client.inside, "关了就进不来")


func _rows_names(table: Table) -> Array:
	return table.host.room().seats.map(func(s): return s.name)


func _test_room_in_game() -> void:
	var table := _table(3)
	var owner := table.players[0]
	var one := table.players[1]
	var two := table.players[2]
	var run := table.host.run
	var nine := table.add(9)
	_same([nine.client.view().me, nine.client.room.watchers.size()], [-1, 1], "对局中新来的进观战位")
	_same([table.ask(nine, "watch", [2]), nine.client.view().seat, table.ask(nine, "watch", [99]), table.ask(one, "watch", [2])], ["", 2, "invalid", "seated"], "观战看谁")
	_in_sync(table, "换了看谁", true)
	# 打过的回合：只有所看的座位的，换人之后是那个人的
	for i in run.seats.size():
		run.seats[i].results = [{"turn": 1, "foe": i ^ 1, "mirror": false, "result": "win" if i % 2 else "loss"}]
	table.host._dirty = true
	table.tick(0.1)
	_same([nine.client.view().results, one.client.view().results], [run.seats[2].results, run.seats[1].results], "只有所看的座位打过的回合")
	table.ask(nine, "watch", [5])
	_same(nine.client.view().results, run.seats[5].results, "观战换人之后是那个人的")
	table.ask(nine, "watch", [2])
	_in_sync(table, "换回来", true)
	_same([nine.client.state.shop, nine.client.act("refresh").reason], [run.seats[2].state.shop, "out"], "看得到他的商店，不能替他操作")
	_same([table.ask(one, "sit", [4]), table.ask(owner, "start"), table.ask(owner, "add_bot", [4])], ["late", "late", "late"], "准备房间的操作不能做了")
	# 接管：要房主同意
	_same([table.ask(nine, "claim", [1]), table.ask(nine, "claim", [5]), table.ask(one, "claim", [5])], ["taken", "", "seated"], "在线的真人的不行，人机的可以申请")
	_same([owner.client.room.asks, owner.notices[-1].what, run.seats[5].is_bot()], [[{"no": nine.client.no, "seat": 5}], "claim", true], "房主看到申请，还没换")
	_same([table.ask(one, "answer", [nine.client.no, true]), table.ask(owner, "answer", [nine.client.no, false]), nine.notices[-1].what, owner.client.room.asks], ["not_owner", "", "claim_refused", []], "房主拒绝")
	table.ask(nine, "claim", [5])
	var state := run.seats[5].state
	_same([table.ask(owner, "answer", [nine.client.no, true]), nine.client.view().me, is_same(run.seats[5].state, state)], ["", 5, true], "同意：接着他现在的状态打")
	_in_sync(table, "接管了", true)
	_same([table.act(nine, "set_locked", [true]), run.seats[5].state.locked], ["", true], "能操作了")
	# 掉线回来回自己的座位；座位给了别人进观战位
	table.cut(one)
	_same([run.seats[1].online, two.client.view().seats[1].online, two.notices[-1]], [false, false, {"what": "leave", "seat": 1}], "掉线")
	table.connect_(one)
	_same([run.seats[1].online, one.client.view().me], [true, 1], "回来按编号回自己的座位")
	_same(table.ask(owner, "to_bot", [1]), "taken", "在线的不能换成人机")
	one.client.leave()
	table.tick(0)
	_same([run.seats[1].online, table.ask(owner, "to_bot", [1]), run.seats[1].is_bot()], [false, "", true], "自己退出同掉线；房主换成人机")
	table.act(owner, "set_locked", [true])
	state = run.seats[1].state
	table.connect_(one)
	_same([one.client.view().me, one.client.room.watchers, is_same(run.seats[1].state, state), run.seats[1].was], [1, [], true, {}], "人机代打的座位：他回来就还给他，接着现在的状态打")
	_in_sync(table, "人机还了座位", true)
	_same(table.act(one, "set_locked", [not state.locked]), "", "能操作了")
	# 代打的座位给了别的真人：进观战位，之后那个人走了也不再是他的
	one.client.leave()
	table.tick(0)
	var late := table.add(4)
	_same([table.ask(owner, "to_bot", [1]), table.ask(owner, "give", [late.client.no, 1])], ["", ""], "人机代打的交给别人")
	table.connect_(one)
	_same([one.client.view().me, one.client.room.watchers.map(func(w): return w.no)], [-1, [one.client.no]], "座位给了别人：进观战位")
	late.client.leave()
	table.tick(0)
	table.players.erase(late)
	table.ask(owner, "to_bot", [1])
	table.restart(one)
	_same(one.client.view().me, -1, "人机现在替的是后来那个人")
	_same([table.ask(owner, "give", [one.client.no, 1]), one.client.view().me], ["", 1], "房主把人机的座位交给他")
	# 代打的时候出局了：进观战位
	one.client.leave()
	table.tick(0)
	table.ask(owner, "to_bot", [1])
	run.seats[1].alive = false
	table.connect_(one)
	_same(one.client.view().me, -1, "代打的出局了：观战")
	run.seats[1].alive = true
	table.restart(one)
	_same(one.client.view().me, 1, "还活着就还给他")
	_same(table.ask(owner, "kick", [two.client.no]), "", "踢人")
	_same([two.client.reason, run.seats[2].online], ["kicked", false], "对局中踢人只是断开")
	table.connect_(two)
	_same(two.client.view().me, 2, "能再进来，还是自己的座位")
	# 暂停
	_same([table.ask(one, "pause"), table.ask(owner, "pause")], ["not_owner", ""], "只有房主能暂停")
	var at := one.client.seconds()
	table.pass_(20)
	_same([one.client.view().paused, one.client.seconds(), one.client.act("refresh").reason, run.act(1, "refresh").reason], [true, at, "paused", "paused"], "暂停：时间停住，不能操作")
	_in_sync(table, "暂停着", true)
	table.ask(owner, "unpause")
	table.pass_(2)
	_check(absf(one.client.seconds() - at - 2) < 0.001, "继续：从停下的地方走 %s" % one.client.seconds())
	_same(table.ask(owner, "finish"), "humans", "还有真人活着不能提前结束")
	# 出局的人就是观战的，不占观战位，可以申请接管
	run.seats[2].alive = false
	table.host._dirty = true
	table.tick(0)
	_same([two.client.view().me, table.host.watchers().size(), table.ask(two, "claim", [6])], [-1, 0, ""], "出局的可以申请接管")
	table.ask(owner, "answer", [two.client.no, true])
	_same(two.client.view().me, 6, "出局的人接着打别的座位")
	table.cut(two)
	table.connect_(two)
	_same(two.client.view().me, 6, "他掉线回来是活着的那个座位")
	# 都走了，房主自己也出局：提前结束
	for p in [one, two, nine]:
		p.client.leave()
	run.seats[0].alive = false
	table.tick(0)
	_same([table.ask(owner, "finish"), run.phase, owner.notices[-1].what], ["", VersusRun.OVER, "over"], "只剩人机和掉线的：提前结束")
	_in_sync(table, "提前结束", true)


func _test_beat() -> void:
	var table := _table(2)
	var one := table.players[1]
	table.pass_(20)
	_check(one.client.inside and table.players[0].client.inside, "一直没有操作也不断")
	# 消息都不到了，也没有断开的消息
	table.hub.delays[one.conn] = INF
	_same(one.client.act("set_locked", [true]).reason, "", "断网时先做了一步")
	table.pass_(4)
	_check(table.host.run.seats[1].online, "4 秒没收到还算连着")
	table.pass_(4)
	_same([table.host.run.seats[1].online, one.client.reason, one.left.size()], [false, VersusClient.LOST, 1], "6 秒没收到：两边都算断了，座位变成掉线")
	_same(one.replies[-1].slice(0, 2), ["set_locked", VersusClient.LOST], "没回的请求作废")
	table.connect_(one)
	_same([table.host.run.seats[1].online, one.client.state.locked, table.host.run.seats[1].state.locked], [true, false, false], "回来：以房主的为准，没有重发")
	_in_sync(table, "心跳断了回来", true)
	_same(table.act(one, "set_locked", [true]), "", "接着打")
	_in_sync(table, "接着打", true)


# ---- 预演和校验 ----

func _test_predict() -> void:
	var table := _table(2)
	var one := table.players[1]
	var c := one.client
	var host_state := table.host.run.seats[1].state
	host_state.gold = 30
	host_state.gain("tiger")
	table.host._dirty = true
	table.tick(0)
	var check := func(label: String):
		_settled(table, label)
		_same(c.mismatches, 0, "%s：校验值对得上" % label)
	# 用不着牌库和随机数的：没回之前自己这边已经做了
	var kept := c.state
	for step in [["drop", [["hand", 0], ["lineup", 0]]], ["buy", [0]], ["set_locked", [true]], ["buy_level", []], ["sell", [["lineup", 0]]], ["sort_hand", []]]:
		var out := c.act(step[0], step[1])
		if step[0] == "sort_hand":
			_check(out.reason in ["", "same"], "整理手牌")
			continue
		_same([out.reason, out.events.is_empty()], ["", false], "预演 %s：马上有结果" % step[0])
	_check(c.state.gold != host_state.gold and is_same(c.state, kept), "房主还没做，自己先变了")
	_same(c.view().state.gold, c.state.gold, "view 里是先做了的")
	table.hub.deliver(table.now)
	check.call("几步一起回来")
	_check(is_same(c.state, kept), "对得上就不换 RunState（页面上的牌不用重画）")
	# 自己就知道做不了的不发
	var seq := c.last_seq
	_same([c.act("buy", [0]).reason, c.act("split", [0]).reason != "", c.last_seq], ["empty", true, seq], "做不了的不发")
	# 要等房主的：刷新。没回之前，后面的也只发请求
	table.now += 2
	_same([c.act("refresh").reason, c.act("set_locked", [true]).reason], [VersusClient.WAIT, VersusClient.WAIT], "刷新等房主，后面的跟着等")
	table.hub.deliver(table.now)
	_same([one.replies[-2][0], one.replies[-2][1], one.replies[-2][2][0].type, c.state.shop], ["refresh", "", "refresh", host_state.shop], "刷新的结果和发生了什么")
	check.call("刷新之后")
	_same(c.act("set_locked", [false]).reason, "", "回来之后又能预演")
	table.hub.deliver(table.now)
	# 房主说做不了
	_same([table.act(one, "ready", [true]), table.act(one, "ready", [true])], ["", "same"], "准备等房主")
	# 故意改错一处：下一个操作校正回来，开发模式把两边存下来
	var dev := GameSettings.dev_mode
	var dir := VersusClient.mismatch_dir
	GameSettings.dev_mode = true
	VersusClient.mismatch_dir = TestFiles.path("mismatch")
	c.state.gold += 7
	_same(c.act("set_locked", [true]).reason, "", "改错之后照样先做")
	table.hub.deliver(table.now)
	_same([c.mismatches, c.state.gold, one.replies[-1][1]], [1, host_state.gold, ""], "对不上：校正回来")
	_settled(table, "校正之后")
	var files := Array(DirAccess.get_files_at(VersusClient.mismatch_dir))
	_same(files, ["%d_client.json" % c.last_seq, "%d_host.json" % c.last_seq], "两边的状态各存一份")
	_same(JSON.parse_string(FileAccess.get_file_as_string(VersusClient.mismatch_dir.path_join(files[0]))).gold, float(host_state.gold + 7), "看得出差在哪")
	GameSettings.dev_mode = dev
	VersusClient.mismatch_dir = dir
	# 改错之后连着做两步：第二步发出去时还不知道错了，也校正回来
	c.state.hand.append({"card": "tiger", "tags": [], "equip": {}})
	c.act("set_locked", [false])
	c.act("set_locked", [true])
	table.hub.deliver(table.now)
	_settled(table, "连着两步")
	_same([c.state.hand.size(), c.waiting()], [host_state.hand.size(), false], "连着两步都校正回来")
	_same(table.act(one, "set_locked", [false]), "", "之后照常")
	_settled(table, "之后照常")
	# 前一步的校正到了、后一步还在路上：先照房主的来，后一步作废，不再接着预演
	table.hub.delay = 0.2
	c.state.gold += 7
	c.act("set_locked", [true])
	table.tick(0.15)
	c.act("set_locked", [false])
	var before := c.mismatches
	for i in 20:
		if c.mismatches == before:
			table.tick(0.05)
	_same([c.waiting(), c.state.gold, c.view().state.gold, c.state.locked], [true, host_state.gold, host_state.gold, true], "前一步校正了，后一步还没回")
	_same(c.act("sort_hand").reason, VersusClient.WAIT, "后面的先等房主")
	for i in 6:
		table.tick(0.1)
	table.hub.delay = 0.0
	_same([c.waiting(), c.state.locked, host_state.locked], [false, false, false], "后一步也回来了")
	_same(c.view().state, VersusView.private_state(host_state), "都回来之后")


## 让第 i 个座位拿着一条天赋（不做拿到时的效果）
func _with_talent(table: Table, i: int, id: String) -> void:
	var state := table.host.run.seats[i].state
	var effects: Array = state.config.talents[id].effects
	state.talent_pool.take(id)
	state.talents.append({"id": id, "turn": 1, "stage": 1, "source": {}, "counts": effects.map(func(_e): return 0), "fired": effects.map(func(_e): return 0), "kept": "", "stored": 0})
	TalentEngine.rebuild(state)


## 平时能预演的买牌触发了天赋：不带随机的照样预演，带随机的自己改成等房主
func _test_predict_random() -> void:
	var table := _table(2)
	var one := table.players[1]
	var state := table.host.run.seats[1].state
	_with_talent(table, 1, "t061")  # 买牌时再给一张同样的
	state.gold = 50
	_stock_shop(state, ["tiger", "naga", "tiger", "soldier", "tiger"].slice(0, state.shop.size()))
	table.host._dirty = true
	table.tick(0)
	var out := one.client.act("buy", [1])
	_check(out.ok() and "trigger" in _types(out.events), "触发了不带随机的天赋：照样预演 %s" % [out.events])
	table.hub.deliver(table.now)
	_settled(table, "买牌再给一张")
	# 合成觉醒时给一张随机的觉醒牌：买第三张时才触发
	_with_talent(table, 1, "t131")
	state.gain("tiger")
	table.host._dirty = true
	table.tick(2)
	_same(one.client.act("buy", [0]).reason, "", "第二张：没触发，预演")
	table.hub.deliver(table.now)
	var awake := state.hand.size()
	out = one.client.act("buy", [2])
	_same([out.reason, one.client.state.hand.size()], [VersusClient.WAIT, awake], "第三张合成、带随机：自己发现要等房主，先不动")
	table.hub.deliver(table.now)
	_check("awaken" in _types(one.replies[-1][2]) and "trigger" in _types(one.replies[-1][2]), "结果是房主的 %s" % [one.replies[-1]])
	_settled(table, "带随机的天赋")
	_same([one.client.mismatches, one.client.state.hand.map(func(h): return h.card)], [0, state.hand.map(func(h): return h.card)], "手牌一样")


## 请求到的时候阶段过了："晚了"，给整份状态
func _test_late() -> void:
	var table := _table(2)
	var one := table.players[1]
	var run := table.host.run
	table.pass_(run.deadline - run.time - 0.05)
	table.hub.delay = 0.2
	_same([one.client.view().phase, one.client.act("set_locked", [true]).reason, one.client.state.locked], [VersusRun.BUILD, "", true], "最后一刻先做了")
	for i in 5:
		table.tick(0.1)
	_same([run.phase, one.replies[-1].slice(0, 2), one.client.state.locked, one.client.mismatches], [VersusRun.BATTLE, ["set_locked", "late"], false, 0], "到的时候开战了：晚了，照房主的来")
	table.hub.delay = 0.0
	table.pass_(1)
	_same(one.client.view().state, VersusView.private_state(run.seats[1].state), "晚了之后：状态一样")
	_same(one.client.act("refresh").reason, VersusClient.WAIT, "战斗时的操作不预演")
	table.hub.deliver(table.now)
	_same(one.replies[-1].slice(0, 2), ["refresh", "late"], "也是晚了")


## 别人的公开信息、牌库还剩几张：同一样最多每秒发一次，最后补上最新的；准备、掉线马上发
func _test_gap() -> void:
	var table := _table(3)
	var zero := table.players[0]
	var one := table.players[1]
	table.host.run.seats[1].state.gold = 60
	table.host._dirty = true
	table.pass_(1.2)
	var sent := {"gold": [], "stock": []}
	var from := zero.got.size()
	for i in 24:
		table.tick(0.1)
		_same(table.act(one, "refresh"), "", "一直在刷新")
		for bytes in zero.got.slice(from):
			for change in VersusLink.unpack(bytes).get("changes", []):
				if change[0].slice(0, 2) == ["seats", 1] and change[0][2] == "gold":
					sent.gold.append(table.now)
				elif change[0][0] == "stock" and (sent.stock.is_empty() or sent.stock[-1] != table.now):
					sent.stock.append(table.now)
		from = zero.got.size()
	for key in sent:
		var times: Array = sent[key]
		_check(times.size() in [2, 3] and range(1, times.size()).all(func(i): return times[i] - times[i - 1] > 0.999), "%s 最多每秒一次 %s" % [key, times])
	_settled(table, "停手之后补上最新的")
	table.act(one, "refresh")
	_same(table.act(one, "ready", [true]), "", "准备")
	_check(zero.client.view().seats[1].ready, "准备马上看得到")


# ---- 不该看到的 ----

func _hex(text: String) -> String:
	return text.to_utf8_buffer().hex_encode()


## 一个客户端第 from 条之后收到的字节连起来（十六进制）；压过的解开再连，不然里面有什么都搜不到
func _heard_bytes(p: Player, from := 0) -> String:
	var all := PackedByteArray()
	for bytes in p.got.slice(from):
		all.append_array(var_to_bytes(VersusLink.unpack(bytes)))
	return all.hex_encode()


## 消息里出现过的全部键
func _keys(data: Variant, out: Dictionary) -> void:
	if data is Dictionary:
		for k in data:
			out[str(k)] = true  # 键也可能是 StringName
			_keys(data[k], out)
	elif data is Array:
		for v in data:
			_keys(v, out)


## 一个客户端收到的全部消息：没有不该有的键，座位那一栏只有公开的几项，没有别人的编号、种子
func _check_clean(table: Table, p: Player) -> void:
	var keys := {}
	var rows := {}
	for bytes in p.got:
		var m: Dictionary = VersusLink.unpack(bytes)
		_keys(m, keys)
		_check(m.get("changes", []).all(func(c): return c[0].all(func(k): return k is String or k is int)), "变化的路径里只有文字和下标")
		if m.has("view"):
			for row in m.view.seats:
				rows.merge(row)
		for change in m.get("changes", []):
			if change[0][0] == "seats":
				_check(change[0].size() >= 3, "座位那一栏只改一项一项的 %s" % [change[0]])
				rows[change[0][2]] = true
	for key in ["who", "rng", "seed", "pool", "removed", "talent_pool", "talent_order", "next_event", "next_talent", "history"]:
		_check(not keys.has(key), "%s 收到的消息里有 %s" % [p.who(), key])
	var public := VersusView.PUBLIC + ["name", "avatar", "bot", "online", "ready", "alive", "rank", "out_turn"]
	if table.host.run.phase == VersusRun.OVER:  # 名次表的三样只在结束时发
		public += ["earned", "value", "tally"]
	_same(rows.keys().filter(func(k): return not k in public), [], "座位那一栏只有公开的")
	var heard := _heard_bytes(p)
	_check(not _hex("device-secret") in heard, "%s 收到了编号" % p.who())
	var secret := PackedByteArray()
	secret.resize(8)
	secret.encode_s64(0, table.host.seed_value)
	_check(not secret.hex_encode() in heard and not _hex(str(table.host.seed_value)) in heard, "%s 收到了种子" % p.who())


func _test_secrets() -> void:
	var table := Table.new()
	for i in 3:
		table.add(i)
	table.start()
	var run := table.host.run
	var zero := table.players[0]
	# 第 3 回合：摆出天赋；1 号手牌里有一张带记号的
	_jump(table, 3)
	var state := run.seats[1].state
	state.pool.take("tiger")
	state.hand.append({"card": "tiger", "tags": [{"kind": "strength", "amount": 1, "source": "zz-hand"}], "equip": {}})
	var secrets := {}
	for seat in run.seats:
		for slot in seat.state.pending_talents[0].slots:
			for k in slot.size():
				if k > 0 or seat.index > 0:
					secrets[slot[k]] = true
	for slot in run.seats[0].state.pending_talents[0].slots:
		secrets.erase(slot[0])
	table.host._dirty = true
	table.tick(0)
	for seat in [1, 2]:
		table.act(table.players[seat], "refresh")
		_same(table.act(table.players[seat], "set_locked", [true]), "", "别人也在操作")
	table.pass_(2)
	var heard := _heard_bytes(zero)
	_check(_hex(run.seats[0].state.pending_talents[0].slots[0][0]) in heard, "自己明着的天赋收得到（查法是对的）")
	for seat in run.seats:  # 人机已经选了的是公开的
		for talent in seat.state.talents:
			secrets.erase(talent.id)
	_check(secrets.size() > 10, "查了 %d 条" % secrets.size())
	_same(secrets.keys().filter(func(id): return _hex(id) in heard), [], "盖着的、别人摆着的天赋")
	_check(not _hex("zz-hand") in heard, "别人的手牌")
	_check(_hex("zz-hand") in _heard_bytes(table.players[1]), "他自己收得到")
	for source in run.seats.map(func(s): return s.state.rng) + run.seats.map(func(s): return s.state.talent_pool.rng) + [run.rng, run.pool.rng]:
		for number in [source.seed, source.state]:
			var bytes := PackedByteArray()
			bytes.resize(8)
			bytes.encode_s64(0, number)
			_check(not bytes.hex_encode() in heard and not _hex(str(number)) in heard, "随机数的种子和状态")
	# 改以后的品质的天赋：告诉他发生了，不说变成什么
	var masked := VersusView.private_events([{"type": "talent_quality", "stage": 2, "quality": 3},
		{"type": "offer", "kind": "talent", "stage": 1, "quality": 1, "slots": [["t001", "t002"], ["t003"]]}])
	_same([masked[0], masked[1].slots], [{"type": "talent_quality", "stage": 2}, [["t001", ""], ["t003"]]], "发生了什么里也盖着")
	for p in table.players:
		_check_clean(table, p)


## 最后 5 秒：别人的变化一个字节都不发，开战时一起放出来
func _test_freeze_secrets() -> void:
	var table := _table(3)
	var run := table.host.run
	_jump(table, 3)
	table.pass_(run.deadline - run.time - 4)
	_check(table.players[0].client.view().frozen, "冻结了")
	table.pass_(1.5)
	var one := table.players[1]
	var others := [table.players[0], table.players[2]]
	var from := others.map(func(p): return p.got.size())
	var state := run.seats[1].state
	state.gold = 7777
	state.pool.take("tiger")
	state.lineup_slots[0] = {"card": "tiger", "tags": [{"kind": "strength", "amount": 1, "source": "zz-freeze"}], "equip": {}}
	_same(table.act(one, "choose_talent", [0]), "", "这时选了天赋")
	var talent: String = state.talents[0].id
	state.gold = 7777
	table.act(one, "refresh")
	state.gold = 7777
	table.host._dirty = true
	table.pass_(2)
	_check(table.players[0].client.view().frozen, "还冻结着")
	_in_sync(table, "冻结着")
	var gold := var_to_bytes(7777).hex_encode()
	for k in 2:
		var heard := _heard_bytes(others[k], from[k])
		_check(not _hex("zz-freeze") in heard and not _hex(talent) in heard and not gold in heard, "冻结时收到了别人的变化")
		_check(_hex("stock") in heard, "牌库还剩几张不冻结")
	_check(_hex("zz-freeze") in _heard_bytes(one), "他自己收得到")
	from = others.map(func(p): return p.got.size())
	table.pass_(1)
	_same(run.phase, VersusRun.BATTLE, "开战了")
	for k in 2:
		var heard := _heard_bytes(others[k], from[k])
		_check(_hex("zz-freeze") in heard and _hex(talent) in heard and gold in heard, "开战时一起放出来")
	_in_sync(table, "开战", true)


## 冻结的那一刻别人的公开信息一起给全：不能先说冻结了、过一会儿对手的阵容又变一次
func _test_freeze_at_once() -> void:
	var table := _table(3)
	var run := table.host.run
	var zero := table.players[0]
	_jump(table, 3)
	table.pass_(run.deadline - run.time - float(run.rules.freeze) - 0.3)
	for gold in [61, 62]:
		run.seats[1].state.gold = gold
		table.host._dirty = true
		table.tick(0.1)
	_same([zero.client.view().frozen, zero.client.view().seats[1].gold], [false, 61], "不到一秒的先压着")
	table.tick(0.2)
	_same([zero.client.view().frozen, zero.client.view().seats[1].gold], [true, 62], "冻结的那一刻给全")


## 接管的申请做不成了就去掉：原来的人回来了、那个座位出局了
func _test_stale_asks() -> void:
	var table := _table(2)
	var owner := table.players[0]
	var one := table.players[1]
	var run := table.host.run
	var nine := table.add(9)
	table.cut(one)
	_same([table.ask(nine, "claim", [1]), owner.client.room.asks.size()], ["", 1], "掉线的座位可以申请")
	table.connect_(one)
	_same([owner.client.room.asks, table.ask(owner, "answer", [nine.client.no, true])], [[], "invalid"], "原来的人回来了：申请去掉")
	_same([table.ask(nine, "claim", [5]), owner.client.room.asks.size()], ["", 1], "人机的座位可以申请")
	run.seats[5].alive = false
	table.host._heard_run([{"type": "out", "seat": 5, "rank": 8}])
	table.tick(0)
	_same(owner.client.room.asks, [], "那个座位出局了：申请去掉")


# ---- 重连、延迟、重开 ----

## 让第 turn 回合从头开始（不打前面的）
func _jump(table: Table, turn: int) -> void:
	var run := table.host.run
	run.turn = turn - 1
	for seat in run.seats:
		seat.state.turn = turn - 1
	run._begin_round()
	table.host._heard_run(run._take_log())
	table.tick(0)


func _goto(table: Table, phase: String) -> void:
	while table.host.run.phase != phase:
		table.tick(0.5)


## 每个阶段：换一个什么都不记得的客户端，路上的旧消息全丢掉，只凭新发的恢复
func _test_reconnect() -> void:
	var table := Table.new()
	for i in 2:
		table.add(i)
	var one := table.players[1]
	table.ask(one, "sit", [4])
	table.restart(one)
	_same([one.client.room, one.client.room.seats[4].name, one.client.view()], [table.players[0].client.room, "玩家1", {}], "准备房间")
	table.start()
	var run := table.host.run
	var again := func(label: String):
		_in_sync(table, label + "之前")
		var before := one.client.view()
		table.restart(one)
		var after := one.client.view()
		_in_sync(table, label, true)
		_check(before.state == after.state and before.phase == after.phase and before.auction == after.auction and before.fights == after.fights \
			and before.me == after.me and absf(before.elapsed - after.elapsed) < 0.001, "%s：和没断过的一样" % label)
		for n in 3:
			table.tick(0.3)
			table.play(func(): _in_sync(table, label + "之后接着做"))
			_in_sync(table, label + "之后")
	_jump(table, 5)
	table.pass_(3)
	table.act(one, "bid", [0, run.auction.next_price(0)])
	_same(run.phase, VersusRun.AUCTION, "在拍卖")
	again.call("拍卖")
	_goto(table, VersusRun.RESULT)
	again.call("看结果")
	_goto(table, VersusRun.BUILD)
	table.pass_(5)
	table.act(one, "refresh")
	again.call("备战")
	while run.frozen.is_empty():
		table.tick(0.5)
	table.act(table.players[0], "refresh")
	again.call("冻结")
	_goto(table, VersusRun.BATTLE)
	table.pass_(2)
	again.call("战斗")
	# 打完：别人都只剩 1 点生命、场上清空
	for seat in run.seats.slice(1):
		seat.life = 1
		seat.state.life = 1
	run.seats[0].life = 10000
	run.seats[0].state.life = 10000
	while run.phase != VersusRun.OVER and run.turn < LONGEST:
		table.tick(1.5)
	again.call("结束")


## 每条消息晚 0.2 秒：一局照样打完；路上没有东西时手里的和房主的一样；每三个回合在最后一刻做一步，晚了
func _test_delay() -> void:
	var table := _table(2)
	table.hub.delay = 0.2
	table.pace = 0.3
	var run := table.host.run
	var checked := 0
	var deepest := 0
	while run.phase != VersusRun.OVER and run.turn < LONGEST and failures.size() < 5:
		var build := run.phase == VersusRun.BUILD
		table.tick(0.1)
		table.play()
		for p in table.players:
			deepest = maxi(deepest, p.client._pending.size())
		var one := table.players[1].client
		if build and run.turn % 3 == 1 and one.inside and one.view().phase == VersusRun.BUILD and one.view().me >= 0 \
				and run.deadline - run.time < 0.15 and not one.waiting():
			one.act("set_locked", [not one.state.locked])
		if table.players.all(func(p): return not p.client.waiting() and p.client.inside) and _quiet(table):
			checked += 1
			for p in table.players:
				var expected := run.view_for(p.who(), -1)
				var got := p.client.view()
				if absf(got.elapsed - expected.elapsed) > 0.15:
					failures.append(_prefix + "延迟：时间差了 %s" % (got.elapsed - expected.elapsed))
				got.elapsed = expected.elapsed
				var problem := _difference(got, expected, [])
				if problem:
					failures.append(_prefix + "延迟：第 %d 回合 %s %s" % [run.turn, run.phase, problem])
	_same(run.phase, VersusRun.OVER, "晚 0.2 秒照样打完一局")
	_check(checked > 200, "比过 %d 次" % checked)
	_check(deepest >= 2, "有过几个请求一起在路上：%d" % deepest)
	_check(table.players[1].replies.any(func(r): return r[0] == "set_locked" and r[1] == "late"), "有晚了的请求")
	_same(table.players.map(func(p): return p.client.mismatches), [0, 0], "预演都对得上")
	_check(absf(table.players[1].client.round_trip - 0.4) < 0.11, "一个来回约 0.4 秒：%s" % table.players[1].client.round_trip)


## 路上只有心跳，房主也没有压着没发的
func _quiet(table: Table) -> bool:
	return table.hub._queue.all(func(item): return item.what is PackedByteArray and VersusLink.unpack(item.what).type == "beat") \
		and table.host._people.all(func(p): return p.due == INF)


## 房主存了再开：中途停掉，读存档进准备房间，原来的人回座位，真人的操作按同样的时刻重放，和不停的那一局逐回合一样
func _test_resume() -> void:
	var table := Table.new()
	table.host.persist = true
	for i in 2:
		table.add(i)
	table.start()
	var run := table.host.run
	var done := []
	table.on_act = func(i, op, args): done.append([i, op, args.duplicate(true), run.turn, run.phase, run.time - run.phase_start])
	var stop := 5
	while run.turn < stop or run.phase != VersusRun.BUILD:
		table.tick(table.step())
		table.play()
	table.pass_(2)
	table.play()
	var again := Table.new(true)  # 这时停掉：存档是第 5 回合开头的
	_same([again.host.stage, again.host.room().seats.map(func(s): return s.online)], [VersusHost.RESUME, [false, false, true, true, true, true, true, true]], "先进准备房间，真人都不在")
	var owner := again.add(0)
	var stranger := again.add(5)
	_same([owner.client.room.seats[0].online, owner.client.view(), owner.client.room.watchers.map(func(w): return w.name)], [true, {}, ["玩家5"]], "按编号回座位，别人进观战位")
	_same([again.ask(stranger, "sit", [1]), again.ask(owner, "start"), again.ask(owner, "ready", [true])], ["late", "not_ready", ""], "座位按存档，来了的要准备")
	var one := again.add(1)
	again.ask(one, "ready", [true])
	stranger.client.leave()
	again.players.erase(stranger)
	VersusSave.path = TestFiles.path("versus_net_again.json")  # 两局同时打，存档分开
	_same(again.ask(owner, "start"), "", "接着打")
	var copy := again.host.run
	_same([copy.turn, copy.phase, copy.seats.map(func(s): return s.online)], [stop, VersusRun.AUCTION, [true, true, true, true, true, true, true, true]], "从这一回合的开头接着走")
	_in_sync(again, "重开", true)
	# 不停的那一局再走三个回合，然后重放
	var rounds := {}
	while run.turn < stop + 3 or run.phase != VersusRun.BUILD:
		table.tick(table.step())
		table.play()
		if not rounds.has(run.turn):
			rounds[run.turn] = _saved(run)
	var players := again.players
	for step in done.filter(func(d): return d[3] >= stop):
		while copy.turn < step[3] or copy.phase != step[4]:
			again.tick(minf(copy.next_at() - copy.time + 1e-7, 1.0))
			_compare_round(copy, rounds)
		while step[5] - (copy.time - copy.phase_start) > 1e-9:
			again.tick(minf(step[5] - (copy.time - copy.phase_start), 1.0))
		_same(again.act(players[step[0]], step[1], step[2]), "", "重放 %s" % [step])
		if failures.size() > 5:
			return
	_same([copy.turn, _saved(copy) == _saved(run)], [stop + 3, true], "接着打了三个回合，和不停的一样")
	_settled(again, "重放完")
	# 人没到齐也可以开始：没回来的按掉线算，能换成人机
	table.host.run.persist = false
	again.host.run.persist = false
	var third := Table.new(true)
	owner = third.add(0)
	third.ask(owner, "ready", [true])
	_same([third.ask(owner, "start"), third.host.run.seats[1].online, third.ask(owner, "to_bot", [1])], ["", false, ""], "没回来的按掉线算，房主换成人机")
	VersusSave.clear()
	VersusSave.path = TestFiles.path("versus_net.json")
	_same(VersusHost.resume(VersusMemoryHub.new().host, "x", Table.seconds) != null, true, "另一份存档还在")
	VersusSave.clear()
	_same(VersusHost.resume(VersusMemoryHub.new().host, "x", Table.seconds), null, "没有存档")


## 换成人机代打之后房主关了房间再重开（用户试出来的）：原来的人回到自己的座位；重开后才换成人机的也一样；观战位满了也进得来；以前的存档没记着的照旧
func _test_stand_in() -> void:
	var table := Table.new()
	table.host.persist = true
	for i in 3:
		table.add(i)
	table.start()
	table.pass_(1)
	table.players[1].client.leave()
	table.tick(0)
	_same(table.ask(table.players[0], "to_bot", [1]), "", "对局中换成人机")
	table.host.close()
	table.hub.deliver(table.now)
	var again := Table.new(true)
	var owner := again.add(0)
	_same([owner.client.room.seats[1].bot, again.ask(owner, "to_bot", [2])], [true, ""], "存档里是人机；重开后再把另一个换成人机")
	for i in VersusHost.MAX_WATCHERS:
		again.add(10 + i)
	for i in [1, 2]:
		var back := again.add(i)
		var row: Dictionary = back.client.room.seats[i]
		_same([back.client.inside, row.bot, row.name, row.no, row.ready], [true, false, "玩家%d" % i, back.client.no, false], "回到自己的座位，要点准备")
	_same(again.ask(owner, "ready", [true]), "", "房主准备")
	_same(again.ask(owner, "start"), "not_ready", "等回来的人准备")
	for p in again.players.slice(-2):
		again.ask(p, "ready", [true])
	_same([again.ask(owner, "start"), again.players[-2].client.view().me, again.players[-1].client.view().me], ["", 1, 2], "接着打")
	_in_sync(again, "代打的人都回来了", true)
	_same(again.act(again.players[-2], "set_locked", [true]), "", "能操作")
	for p in again.players:
		_check_clean(again, p)
	# 没有记着的（以前的存档）：进观战位
	var data: Dictionary = VersusSave._read(VersusSave.path)
	_check(data.run.people.all(func(p): return not p.has("was")), "都回来了就不再记着")
	data.run.people[1] = {"who": "", "name": "星尘", "avatar": "tiger"}
	VersusSave.write(data.run)
	var old := Table.new(true)
	old.add(0)
	_same(old.add(1).client.room.watchers.size(), 1, "以前的存档：进观战位")
	VersusSave.clear()


## 这一回合开头存的（不含谁坐哪）
func _saved(run: VersusRun) -> String:
	var data := run.snapshot.duplicate()
	data.erase("people")
	return JSON.stringify(JsonIO.ints(data), "", true)


func _compare_round(copy: VersusRun, rounds: Dictionary) -> void:
	if rounds.has(copy.turn):  # 一个回合比一次：开头存的那份这一回合里不变
		if rounds[copy.turn] != _saved(copy):
			failures.append(_prefix + "重开之后第 %d 回合开头不一样" % copy.turn)
		rounds.erase(copy.turn)


# ---- 完整的两局 ----

## 打完了回到准备房间：座位照原来的，接管过的人回原位，离开的空出来，人机留着；真人重新准备，新的种子，旧存档清掉；能照常再开一局
func _test_to_room() -> void:
	var table := _table(5)
	var owner := table.players[0]
	var run := table.host.run
	run.persist = true
	table.host.persist = true
	VersusSave.write(run.to_dict())
	_same(table.ask(owner, "to_room"), "late", "还没打完不能回房间")
	# 玩家1 第 3 回合出局，接管 6 号座位，第 5 回合又出局，再接管 7 号，一直活着；观战的玩家9 接管 5 号，留在那里
	var one := table.players[1]
	for pair in [[1, 3, 6], [6, 5, 7]]:
		run.seats[pair[0]].alive = false
		run.seats[pair[0]].out_turn = pair[1]
		table.host._dirty = true
		table.tick(0)
		table.ask(one, "claim", [pair[2]])
		table.ask(owner, "answer", [one.client.no, true])
	_same(one.client.view().me, 7, "接管了两次")
	var nine := table.add(9)
	table.ask(owner, "give", [nine.client.no, 5])
	var watcher := table.add(10)
	table.cut(table.players[2])
	table.players[3].client.leave()
	# 剩下的在座真人都出局，提前结束
	for i in [0, 4, 5, 7]:
		run.seats[i].alive = false
		run.seats[i].out_turn = 6
	table.host._dirty = true
	table.tick(0)
	_same([table.ask(owner, "finish"), run.phase, table.ask(one, "to_room")], ["", VersusRun.OVER, "not_owner"], "打完了；只有房主能回房间")
	VersusSave.write(run.to_dict())
	var seed_before := table.host.seed_value
	one.client._request("act", "ready", [true], {"x": 1})  # 路上还有一个预演过的请求
	_same(table.ask(owner, "to_room"), "", "回到房间")
	table.tick(0)
	_same([table.host.stage, table.host.run, VersusSave.exists()], [VersusHost.PREP, null, false], "回到准备房间，存档清掉")
	_same(_rows(table), ["玩家0", "玩家1", "", "", "玩家4", "玩家9", "bot", "bot"], "座位：接管过的回原位，离开的空出来，观战的人接管的留着")
	var names: Array = table.host.room().seats.filter(func(s): return s and s.bot).map(func(s): return s.name)
	_check(names[0] != names[1] and names.all(func(n): return n != ""), "变回人机的有自己的名字 %s" % [names])
	_check(table.host.seed_value != seed_before, "新的种子")
	_check(table.host.room().seats.all(func(s): return s.is_empty() or s.bot or not s.ready), "真人要重新准备")
	for p in [owner, one, nine, watcher]:
		_same([p.client.view(), p.client.state, p.client.room.stage, p.client.waiting()], [{}, null, VersusHost.PREP, false], "客户端手里没有上一局的")
	_same(table.host.watchers().map(func(p): return p.name), ["玩家10"], "观战的还在观战位")
	# 照常换座位、加减人机，再开一局
	_same([table.ask(one, "sit", [2]), table.ask(owner, "start"), table.ask(owner, "remove_bot", [7]), table.ask(owner, "add_bot", [7])], ["", "empty_seat", "", ""], "照常换座位")
	table.connect_(table.players[2])
	_same(_rows(table)[1], "玩家2", "掉线的回来当新来的，坐第一个空位")
	table.ask(owner, "add_bot", [3])
	_same(table.ask(owner, "start"), "not_ready", "没准备不能开始")
	for p in [owner, one, nine, table.players[2], table.players[4]]:
		table.ask(p, "ready", [true])
	_same([table.ask(owner, "start"), table.host.run.turn, table.host.run.config.rng_seed], ["", 1, table.host.seed_value], "再开一局")
	table.tick(0)
	_in_sync(table, "第二局", true)
	_same([one.client.view().me, one.client.view().seats[2].life, VersusSave.exists()], [2, 100, true], "从头开始，存的是新的一局")


func _test_full_eight() -> void:
	_full_game(8)


func _test_full_one() -> void:
	_full_game(1)


func _full_game(humans: int) -> void:
	var table := _table(humans)
	var run := table.host.run
	var steps := 0
	var fought := 0
	_in_sync(table, "开始", true)
	while run.phase != VersusRun.OVER and run.turn < LONGEST and failures.size() < 5:
		table.tick(table.step())
		_in_sync(table, "走时间")
		steps += table.play(func(): _in_sync(table, "做了一步"))
		if run.phase == VersusRun.BATTLE and fought < run.turn:
			fought = run.turn
			_in_sync(table, "刚开战", true)
			_check_fights(table.players[0])  # 每个客户端手里的 fights 刚核对过都一样，算一个人的就够
	_same(run.phase, VersusRun.OVER, "%d 个客户端打完一局" % humans)
	_in_sync(table, "打完", true)
	_same(table.players.map(func(p): return p.client.mismatches), range(humans).map(func(_i): return 0), "预演都对得上")
	_same(table.players[0].client.view().seats.map(func(s): return s.rank), run.seats.map(func(s): return s.rank), "名次")
	_same(table.players[-1].client.view().seats.map(func(s): return [s.earned, s.value, s.tally]),
		run.seats.map(func(s): return [s.earned, VersusRun.lineup_value(s.state.lineup() if s.alive else s.lineup), s.tally()]), "名次表的几样每个客户端都收到")
	for p in table.players:
		_check_clean(table, p)
	print("  %d 个客户端：%d 回合，%d 步；%s" % [humans, run.turn, steps, _measure(table.players[-1])])


## 客户端拿阵容自己算的结果和房主给的一样
func _check_fights(p: Player) -> void:
	var view := p.client.view()
	for f in view.fights:
		var sim := BattleSim.simulate(f.lineups[0], f.lineups[1])
		if {1: "win", 2: "loss", 3: "draw"}[sim.winner] != f.result:
			failures.append(_prefix + "%s 算的第 %d 回合的一场不一样" % [p.who(), view.turn])


## 一个客户端一局里收了多少
func _measure(p: Player) -> String:
	var kinds := {}
	var total := 0
	for bytes in p.got:
		var kind: String = VersusLink.unpack(bytes).type
		var k: Array = kinds.get_or_add(kind, [0, 0, 0])
		k[0] += 1
		k[1] += bytes.size()
		k[2] = maxi(k[2], bytes.size())
		total += bytes.size()
	# 每回合开战时多出来的：fights（每一场双方的阵容、结果、扣血、结束时刻；客户端自己算、自己演，不发事件日志）
	var fights := []
	for bytes in p.got:
		for change in VersusLink.unpack(bytes).get("changes", []):
			if change[0] == ["fights"] and change[1]:
				fights.append(var_to_bytes(change[1]).size())
	fights.sort()
	return "一个客户端收了 %d 条、%d KB；开战时的几场中位 %.1f KB、最多 %.1f KB；%s" % [p.got.size(), total / 1024, fights[fights.size() / 2] / 1024.0,
		fights[-1] / 1024.0, "，".join(kinds.keys().map(func(k):
		return "%s %d 条 %d KB 最大 %d" % [k, kinds[k][0], kinds[k][1] / 1024, kinds[k][2]]))]
