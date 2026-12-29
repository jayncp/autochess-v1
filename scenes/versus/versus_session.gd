class_name VersusSession
extends Node
## 多人的一次连接，常驻在场景之间（VersusFlow 拿着它）：每帧喂钟。
## 现在只有"自己当房主"这一种：房主（VersusHost）和自己的客户端在一个进程里，走内存里的连接（VersusMemoryHub），页面只认客户端。
## 钟用真实时间（不用帧的 delta：卡一下的时候也走）；测试把 manual 打开，自己用 advance 走。

## 走过一次钟、消息都送到了（VersusFlow 按它换页面）
signal advanced

var hub := VersusMemoryHub.new()
var host: VersusHost
var client: VersusClient
var now := 0.0
var manual := false
var _last := 0


## 开一个新的房间：几个人、密码（空的是不设）
static func create(players: int, password: String) -> VersusSession:
	var session := VersusSession.new()
	session._open(VersusHost.new(session.hub.host, GameSettings.player_id, BattleLength.seconds))
	session.host.persist = true
	session.host.password = password
	session._join(password)
	if players != session.host.room().seats.size():
		session.client.entered.connect(func(): session.client.ask("set_players", [players]), CONNECT_ONE_SHOT)
	return session


## 继续上次的房间（读存档）；不能接着打时是 null
static func resume() -> VersusSession:
	var session := VersusSession.new()
	var host_ := VersusHost.resume(session.hub.host, GameSettings.player_id, BattleLength.seconds)
	if host_ == null:
		session.free()
		return null
	session._open(host_)
	session._join("")
	return session


func _open(host_: VersusHost) -> void:
	name = "VersusSession"
	process_mode = PROCESS_MODE_ALWAYS
	host = host_
	_last = Time.get_ticks_usec()


func _join(password: String) -> void:
	client = VersusClient.new(GameSettings.player_id, GameSettings.player_name, GameSettings.player_avatar)
	client.password = password
	client.connect_to(hub.join())


func _process(_delta: float) -> void:
	var ticks := Time.get_ticks_usec()
	var passed := (ticks - _last) / 1e6
	_last = ticks
	if not manual:
		advance(passed)


## 走 seconds 秒：客户端的心跳、消息送到、房主的一局往前走、房主发的再送到
func advance(seconds: float) -> void:
	now += seconds
	client.advance(now)
	hub.deliver(now)
	host.advance(now)
	hub.deliver(now)
	advanced.emit()


## 是不是房主（房间管理只有房主有）
func hosting() -> bool:
	return host != null


## 退出：房主是关房间（存档留着，以后能继续）
func leave() -> void:
	client.leave()
	hub.deliver(now)
	if host and host.stage != VersusHost.CLOSED:
		host.close()
		hub.deliver(now)
