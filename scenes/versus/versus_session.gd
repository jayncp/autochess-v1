class_name VersusSession
extends Node
## 多人的一次连接，常驻在场景之间（VersusFlow 拿着它）：每帧喂钟、收发。页面只认客户端（client）。两种：
## - 自己当房主（create、resume）：房主（VersusHost）和自己的客户端在一个进程里，走内存里的连接（VersusMemoryHub）；别的设备走 WebSocket
##   连进来（VersusWsHost），同时在局域网里广播（VersusBeacon）；
## - 加入别人的（join）：走 WebSocket（VersusWsClient）。进去过之后断了就自己一直重连（lost、failed），直到连上、被拒绝或者玩家退出。
## 线上的房间（create、resume 给了 server，join 的 where 里有 room）经过中转服务（VersusRelay）：房主是 VersusRelayHost，不监听本机的端口、不广播；
## 成员是 VersusRelayClient，重连时带着上一次的 token。房主和服务断了也自己连回去（lost、failed 同成员的），这时自己和人机照旧打；
## 回不来了发 gave_up。换了网络（用着的本机的地址没了）不等超时，直接重连。
## 钟用真实时间（不用帧的 delta：卡一下的时候也走）；测试把 manual 打开，自己用 advance 走。
## 这台设备停过（手机切到后台）又回来：房主的一局从停下的地方接着走；客户端的钟照走，对不准时重新连一次（VersusClient.stale）。

## 走过一次钟、消息都送到了（VersusFlow 按它换页面）
signal advanced
## 线上的房间建好了（room_invite 有了）
signal opened
## 线上的不用再试了：房间没建成、房主回不去原来的房间、成员重连时进不去了。error 见 NetHint.relay_why
signal gave_up(error: String)

## 重连没连上，隔这么多秒再试
const RETRY := 1.0
## 线上：隔几秒看一次本机的地址
const LOOK := 1.0
## 线上的房主断了这么久还没连回去就不试了：房间码留 60 秒，服务最慢 20 秒才发现他断了，再多一点
const HOLD := 90.0

## 自己当房主时开不开监听、广播；测试、截图关掉（不占端口）
static var online := true
## 从哪个端口起试（just versus-lan 换开，免得和玩家开着的房间抢）
static var first_port := VersusWsHost.PORT
## 测试换掉这台设备现在的地址：fake_look.call() -> [地址]；不给就是真的
static var fake_look := Callable()

var hub: VersusMemoryHub
var host: VersusHost
var client: VersusClient
## 走网络的那一头：房主是 VersusWsHost、VersusRelayHost，加入别人的是 VersusWsClient、VersusRelayClient；没有网络（测试）是 null
var net: VersusLink
var now := 0.0
var manual := false
## 断开了、正在重连（加入别人的，线上的房主）；从什么时候断的；断开之后有几次没连上
var lost := false
var lost_at := 0.0
var failed := 0
## 发过 gave_up 了
var over := false
var _beacon: VersusBeacon
## 广播里这个房间的号
var _room_id := Crypto.new().generate_random_bytes(8).hex_encode()
var _where := {}
var _been_in := false
var _dialing := false
var _retry_at := 0.0
## 线上的：上一次 join 拿到的 token；上次看到的本机的地址、什么时候再看；房主正在试着连回去
var _old := ""
var _addresses := []
var _look_at := 0.0
var _trying := false
var _last := Time.get_ticks_usec()


## 开一个新的房间：几个人、密码（空的是不设）。server 是中转服务（GameSettings.relay_server），空的是局域网
static func create(players: int, password: String, server := {}) -> VersusSession:
	var session := VersusSession.new()
	session._open(VersusHost.new(session._listen(server), GameSettings.player_id, BattleLength.seconds))
	session.host.persist = true
	session.host.password = password
	session._join(password)
	if players != session.host.room().seats.size():
		session.client.entered.connect(func(): session.client.ask("set_players", [players]), CONNECT_ONE_SHOT)
	return session


## 继续上次的房间（读存档）；不能接着打时是 null
static func resume(server := {}) -> VersusSession:
	var session := VersusSession.new()
	if VersusSave.check():
		session.free()
		return null
	var host_ := VersusHost.resume(session._listen(server), GameSettings.player_id, BattleLength.seconds)
	if host_ == null:
		session.free()
		return null
	session._open(host_)
	session._join("")
	return session


## 加入别人的房间。where 是 {address, port}（VersusLan.parse），线上的是 {address, port, code, room}。进去了 client.entered，进不去 client.left（原因是 LOST 时看 reached）
static func join(where: Dictionary, password := "") -> VersusSession:
	var session := VersusSession.new()
	session._where = where
	session._setup()
	session.client.password = password
	session.client.entered.connect(session._on_entered)
	session.client.left.connect(session._on_left)
	session._dial()
	return session


func _setup() -> void:
	name = "VersusSession"
	process_mode = PROCESS_MODE_ALWAYS
	client = VersusClient.new(GameSettings.player_id, GameSettings.player_name, GameSettings.player_avatar)


## 房主那一头：内存里的，开着网络时再加上 WebSocket 的；线上的加上中转的
func _listen(server: Dictionary) -> VersusLink:
	hub = VersusMemoryHub.new()
	if server:
		_where = server
		net = VersusRelayHost.new(hub.host)
		net.create(server, RunConfig.load_versus().players[0] + VersusHost.MAX_WATCHERS)
		return net
	if not online:
		return hub.host
	net = VersusWsHost.new(hub.host)
	if not net.listen(first_port):
		push_warning("端口 %d 起的 %d 个都被占了，别的设备进不来" % [first_port, VersusWsHost.TRIES])
	_beacon = VersusBeacon.new()
	return net


func _open(host_: VersusHost) -> void:
	host = host_
	_setup()


func _join(password: String) -> void:
	client.password = password
	client.connect_to(hub.join())


func _process(_delta: float) -> void:
	var ticks := Time.get_ticks_usec()
	var passed := (ticks - _last) / 1e6
	_last = ticks
	if not manual:
		elapse(passed)


## 真实时间过了 seconds 秒。房主的设备停过一会儿（没有帧）时，停着的那一段不算
func elapse(seconds: float) -> void:
	if host and seconds > VersusClient.GAP:
		host.resync()
		seconds = 0.0
	advance(seconds)


## 走 seconds 秒：客户端的心跳，房主的一局往前走（先走，收到消息时回的"第几秒"才是现在的），消息送到，网络上收到的引出来的再送到
func advance(seconds: float) -> void:
	now += seconds
	client.advance(now)
	if host:
		host.advance(now)
		hub.deliver(now)
		if net:
			net.poll()
		host.advance(now)  # 刚收到的操作引出来的（都领先着拍卖就结束）这一帧就做完，钟不再往前
		hub.deliver(now)
		if online_room():
			_tend_relay()
		elif net and net.port:
			_beacon.advance(now, room_info)
	elif net:
		net.poll()
		_redial()
	advanced.emit()


## 是不是房主（房间管理只有房主有）
func hosting() -> bool:
	return host != null


## 是线上的房间
func online_room() -> bool:
	return net is VersusRelayHost or _where.has("room")


## 线上的房间的 {address, port, room}（VersusRelay.invite）；局域网的、还没建好、已经没了的是 {}
func room_invite() -> Dictionary:
	if over or not online_room():
		return {}
	var code: String = net.room if host else _where.room
	return {"address": _where.address, "port": _where.port, "room": code} if code else {}


## 退出：房主是关房间（存档留着，以后能继续）
func leave() -> void:
	client.leave()
	if host:
		hub.deliver(now)
		if host.stage != VersusHost.CLOSED:
			host.close()
			hub.deliver(now)
	if net:
		if host:
			net.stop()
		Closing.keep(net)
		net = null
		set_process(false)


# ---- 自己当房主 ----

## 别的设备填哪些地址能连进来（"地址:端口"）；没开监听（端口都被占了、测试）是空的
func addresses() -> Array:
	if host == null or _beacon == null or net.port == 0:
		return []
	return _beacon.addresses.map(func(address): return VersusLan.join(address, net.port))


## 广播出去的（VersusLan.encode）。人数只数连着的真人（出局之后接管了别的座位的人有两个座位，算一个），人机的座位别人能顶掉
func room_info() -> Dictionary:
	var room := host.room()
	var people := {}
	for seat in room.seats:
		if seat and not seat.bot and seat.online:
			people[seat.no] = true
	return {"id": _room_id, "name": UiLabel.translate("ui.versus.room_of") % client.name, "owner": client.name, "avatar": client.avatar,
		"people": people.size(), "seats": room.seats.size(), "password": room.password,
		"turn": host.run.turn if host.run else 0, "port": net.port if net else 0, "versions": VersusWire.versions()}


## 线上的房主：建好了没有；断了自己连回去。断着的时候一局照旧走
func _tend_relay() -> void:
	if over:
		return
	var moved := _been_in and _moved()
	if net.up():
		if not _been_in:
			_on_entered()
			opened.emit()
		elif lost:
			_on_entered()
		if not moved:
			return
		net.drop()
		_on_lost()
	elif not _been_in:
		if not net.dialing():
			_give_up(net.error)
		return
	elif not lost:
		_on_lost()
	elif net.dialing():
		if not moved:
			return
	elif _trying:
		_trying = false
		failed += 1
		_retry_at = now + RETRY
	if net.error in VersusRelay.FINAL or now - lost_at >= HOLD:
		_give_up(net.error)
	elif moved or now >= _retry_at:
		_trying = true
		net.resume()


func _give_up(error: String) -> void:
	over = true
	lost = false
	gave_up.emit(error)


## 用着的网络换了：原来的地址有没了的。断着的时候多了地址也算（网回来了）。只多了地址时原来的连接还通着，不动它（IPv6 的临时地址常常多出一个）
func _moved() -> bool:
	if now < _look_at:
		return false
	_look_at = now + LOOK
	var before := _addresses
	_addresses = fake_look.call() if fake_look.is_valid() else VersusLan.addresses(IP.get_local_interfaces())
	return before.any(func(a): return not a in _addresses) or lost and _addresses.any(func(a): return not a in before)


# ---- 加入别人的：断了重连 ----

## 这一次连接握过手（没有的话是地址不对、房间没开着）
func reached() -> bool:
	return net != null and net.reached


## 线上的成员：没连上、断开了的原因
func relay_error() -> String:
	return net.error if net is VersusRelayClient else ""


func _dial() -> void:
	_dialing = true
	if online_room():
		if net and net.token:
			_old = net.token
		net = VersusRelayClient.new()
		net.dial(_where, _old)
	else:
		net = VersusWsClient.new()
		net.dial(_where.address, _where.port)
	client.connect_to(net)
	_dialing = false


func _redial() -> void:
	if over:
		return
	if client.stale or online_room() and _been_in and _moved():
		if not lost:
			_on_lost()
		_dial()
	elif lost and not client.linked() and now >= _retry_at:
		_dial()


func _on_entered() -> void:
	_been_in = true
	lost = false
	failed = 0


func _on_left(reason: String) -> void:
	if reason != VersusClient.LOST or not _been_in or _dialing:
		return
	if relay_error() in VersusRelay.FINAL:
		_give_up(relay_error())
	elif lost:
		failed += 1
		_retry_at = now + RETRY
	else:
		_on_lost()
		if relay_error() == "host_gone":  # 房主刚断：马上去也是 no_host
			_retry_at = now + RETRY


func _on_lost() -> void:
	lost = true
	lost_at = now
	failed = 0
	_trying = false
	_retry_at = now


## 离开房间之后，最后一条消息（退出、房间关了）还在路上：连接挂在场景树的根上接着走，关完了自己删掉
class Closing extends Node:
	var net: VersusLink

	static func keep(net_: VersusLink) -> void:
		var node := Closing.new()
		node.net = net_
		node.process_mode = PROCESS_MODE_ALWAYS
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(node)

	func _process(_delta: float) -> void:
		net.poll()
		if net.idle():
			queue_free()
