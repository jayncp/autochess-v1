class_name VersusSession
extends Node
## 多人的一次连接，常驻在场景之间（VersusFlow 拿着它）：每帧喂钟、收发。页面只认客户端（client）。两种：
## - 自己当房主（create、resume）：房主（VersusHost）和自己的客户端在一个进程里，走内存里的连接（VersusMemoryHub）；别的设备走 WebSocket
##   连进来（VersusWsHost），同时在局域网里广播（VersusBeacon）；
## - 加入别人的（join）：走 WebSocket（VersusWsClient）。进去过之后断了就自己一直重连（lost、failed），直到连上、被拒绝或者玩家退出。
## 钟用真实时间（不用帧的 delta：卡一下的时候也走）；测试把 manual 打开，自己用 advance 走。
## 这台设备停过（手机切到后台）又回来：房主的一局从停下的地方接着走；客户端的钟照走，对不准时重新连一次（VersusClient.stale）。

## 走过一次钟、消息都送到了（VersusFlow 按它换页面）
signal advanced

## 重连没连上，隔这么多秒再试
const RETRY := 1.0

## 自己当房主时开不开监听、广播；测试、截图关掉（不占端口）
static var online := true
## 从哪个端口起试（just versus-lan 换开，免得和玩家开着的房间抢）
static var first_port := VersusWsHost.PORT

var hub: VersusMemoryHub
var host: VersusHost
var client: VersusClient
## 走网络的那一头：房主是 VersusWsHost，加入别人的是 VersusWsClient；没有网络（测试）是 null
var net: VersusLink
var now := 0.0
var manual := false
## 加入别人的：断开了、正在重连；从什么时候断的；断开之后有几次没连上
var lost := false
var lost_at := 0.0
var failed := 0
var _beacon: VersusBeacon
## 广播里这个房间的号
var _room_id := Crypto.new().generate_random_bytes(8).hex_encode()
var _where := {}
var _been_in := false
var _dialing := false
var _retry_at := 0.0
var _last := Time.get_ticks_usec()


## 开一个新的房间：几个人、密码（空的是不设）
static func create(players: int, password: String) -> VersusSession:
	var session := VersusSession.new()
	session._open(VersusHost.new(session._listen(), GameSettings.player_id, BattleLength.seconds))
	session.host.persist = true
	session.host.password = password
	session._join(password)
	if players != session.host.room().seats.size():
		session.client.entered.connect(func(): session.client.ask("set_players", [players]), CONNECT_ONE_SHOT)
	return session


## 继续上次的房间（读存档）；不能接着打时是 null
static func resume() -> VersusSession:
	var session := VersusSession.new()
	var host_ := VersusHost.resume(session._listen(), GameSettings.player_id, BattleLength.seconds)
	if host_ == null:
		session.free()
		return null
	session._open(host_)
	session._join("")
	return session


## 加入别人的房间。where 是 {address, port}（VersusLan.parse）。进去了 client.entered，进不去 client.left（原因是 LOST 时看 reached）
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


## 房主那一头：内存里的，开着网络时再加上 WebSocket 的
func _listen() -> VersusLink:
	hub = VersusMemoryHub.new()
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
		if net and net.port:
			_beacon.advance(now, room_info)
	elif net:
		net.poll()
		_redial()
	advanced.emit()


## 是不是房主（房间管理只有房主有）
func hosting() -> bool:
	return host != null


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
	if host == null or net == null or net.port == 0:
		return []
	return _beacon.addresses.map(func(address): return VersusLan.join(address, net.port))


## 广播出去的（VersusLan.encode）。人数只数连着的真人，人机的座位别人能顶掉
func room_info() -> Dictionary:
	var room := host.room()
	var people: Array = room.seats.filter(func(s): return s and not s.bot and s.online)
	return {"id": _room_id, "name": UiLabel.translate("ui.versus.room_of") % client.name, "owner": client.name, "avatar": client.avatar,
		"people": people.size(), "seats": room.seats.size(), "password": room.password,
		"turn": host.run.turn if host.run else 0, "port": net.port if net else 0, "versions": VersusWire.versions()}


# ---- 加入别人的：断了重连 ----

## 这一次连接握过手（没有的话是地址不对、房间没开着）
func reached() -> bool:
	return net != null and net.reached


func _dial() -> void:
	net = VersusWsClient.new()
	net.dial(_where.address, _where.port)
	_dialing = true
	client.connect_to(net)
	_dialing = false


func _redial() -> void:
	if client.stale:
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
	if lost:
		failed += 1
		_retry_at = now + RETRY
	else:
		_on_lost()


func _on_lost() -> void:
	lost = true
	lost_at = now
	failed = 0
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
