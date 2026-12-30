extends "res://tests/tools/versus_lan.gd"
## 多人经过真的中转服务打一局（just versus-relay [真人数] [人数] [种子]）：本机起 game-bridge（可执行文件由环境变量 GAME_BRIDGE 给），自己发体验码，
## 无头的房主和客户端各一个进程，做法同 versus_lan.gd。两局同时打，各用一个服务：一局直连，一局 --delay 150（每一帧晚 150 毫秒转发）。每局：
## - 握手：check、码不对、没有这个房间；
## - 第 KILL_CLIENT 回合杀掉一个客户端再起来，回到原来的座位；第 MOVE_CLIENT 回合另一个客户端换网络（老的连接还开着、不再收发），带着 old 回来；
##   第 MOVE_HOST 回合房主换网络，resume 回来，房间码不变，客户端自己跟回来；这时只有客户端没准备（_hold），备战的截止时间不能变：
##   大家一起掉线不算"都准备了"（versus.json 的 away）；
## - 打到出名次，每回合开战后各端的状态、最后的状态、对局记录都和 versus_lan.gd 一样核对。
## 体验码同时的条数正好是真人数：老的连接没有让出名额的话就回不来。
## 钟快几倍（FAST）：6 秒没有声音算断了也跟着快，进房间的来回（带延迟时 300 毫秒）要放得下，所以客户端没进房间时慢下来（ENTERING）。
## 房主换网络的那个备战各端都慢下来，房主断着时再慢一点（AWAY）：away 是这一局的 10 秒，重连是真实的时间，要放得下。
## 子进程的用法：host 目录 真人数 人数 种子 端口 体验码 快几倍 | client 目录 第几个 端口 体验码 快几倍 房间码

const MOVE_CLIENT := 3
const MOVE_HOST := 4
const GAMES := {"direct": [46190, 0], "delay": [46191, 150]}
const FAST := {"direct": 25.0, "delay": 20.0}
const ENTERING := 8.0
const AWAY := 4.0

var _codes := {}
var _servers := {}
## 子进程的：换网络之前的连接（留着不收发）；命令做过几个；这一回合开头一下发了多少
var _held := []
var _moves := 0
var _sent := 0
var _burst := {}
var _drops := 0
var _was_lost := false
## 房主的：换网络那一刻和大家都回来那一刻，备战的截止时间、还剩几秒 {ready: 房主和人机都准备了, deadline, left, back_deadline, back_left}
var _cut := {}


func _script() -> String:
	return "res://tests/tools/versus_relay.gd"


func _title(game: String) -> String:
	return {"direct": "直连", "delay": "晚 150 毫秒"}[game]


func _run() -> void:
	var humans := clampi(int(args[0]), 3, 8) if args.size() > 0 else 4
	var players := int(args[1]) if args.size() > 1 else 6
	var seed_value := int(args[2]) if args.size() > 2 else 1
	TestFiles.reset("lan")
	var done := []
	print("== 两局同时：%d 个真人（1 个房主、%d 个客户端），%d 人场 ==" % [humans, humans - 1, players])
	for game in GAMES:
		_play(game, humans, players, seed_value, done)
	while done.size() < GAMES.size() and _real() < LIMIT:
		await create_timer(0.1).timeout
	if done.size() < GAMES.size():
		_fail("%d 秒了还没打完（%s 完了）" % [LIMIT, done])
	for key in children:
		if OS.is_process_running(children[key]):
			OS.kill(children[key])
	for game in _servers:
		OS.kill(_servers[game])
	TestFiles.remove("lan")
	print("用时 %.0f 秒；%s" % [_real(), "全部通过" if failures.is_empty() else "失败 %d 项" % failures.size()])
	quit(1 if failures else 7)


func _play(game: String, humans: int, players: int, seed_value: int, done: Array) -> void:
	if await _serve(game, humans) and await _handshakes(game) and await _begin(game, humans, players, seed_value) \
			and await _kill_one(game) and await _move_client(game) and await _move_host(game, humans):
		if await _until(game, "host", "打完", func(s): return s.phase == VersusRun.OVER and s.final):
			await _finals(game, humans)
	done.append(_title(game))


# ==================== 服务 ====================

func _serve(game: String, humans: int) -> bool:
	var data := ProjectSettings.globalize_path(TestFiles.path(game.path_join("relay"), "lan"))
	DirAccess.make_dir_recursive_absolute(data)
	var exe := OS.get_environment("GAME_BRIDGE")
	var out := []
	OS.execute(exe, ["code", "add", "--days", "1", "--max", str(humans), "--data", data], out, true)
	_codes[game] = VersusRelay.find_code("".join(out))
	if _codes[game] == "":
		_fail("发不了体验码：%s" % "".join(out))
		return false
	var line := ["serve", "--data", data, "--listen", "127.0.0.1:%d" % GAMES[game][0], "--delay", str(GAMES[game][1])]
	_servers[game] = OS.create_process(exe, line)
	for k in 50:
		await create_timer(0.1).timeout
		if (await _shake(game, {"op": "check"})).open:
			return true
	_fail("%s：服务没起来（端口 %d 被占了？）" % [_title(game), GAMES[game][0]])
	return false


func _server_of(game: String, code: String) -> Dictionary:
	return {"address": "127.0.0.1", "port": GAMES[game][0], "code": code}


func _shake(game: String, op: Dictionary, code := "") -> VersusRelaySocket:
	var socket := VersusRelaySocket.new(_server_of(game, code if code else _codes[game]), op)
	while not socket.open and not socket.done:
		socket.step()
		await create_timer(0.005).timeout
	return socket


func _handshakes(game: String) -> bool:
	_expect((await _shake(game, {"op": "check"}, "K7M2-QD4X-8WPN")).error, "bad_code", "码不对")
	_expect((await _shake(game, {"op": "join", "room": "ZZZZZZ"})).error, "bad_room", "没有这个房间")
	return true


# ==================== 一局 ====================

func _client(game: String, k: int) -> void:
	_spawn(game, "p%d" % k, [k, GAMES[game][0], _codes[game], FAST[game], _status(game, "host").room])


func _begin(game: String, humans: int, players: int, seed_value: int) -> bool:
	_spawn(game, "host", [humans, players, seed_value, GAMES[game][0], _codes[game], FAST[game]])
	if not await _until(game, "host", "房间建好", func(s): return s.room != ""):
		return false
	for k in range(1, humans):
		_client(game, k)
	return true


func _kill_one(game: String) -> bool:
	if not await _until(game, "p1", "第 %d 回合" % KILL_CLIENT, _in_build(KILL_CLIENT)):
		return false
	var seat: int = _status(game, "p1").me
	_kill(game, "p1")
	if not await _until(game, "host", "看到 p1 掉线", func(s): return not s.online[seat]):
		return false
	_client(game, 1)
	if not await _until(game, "p1", "回来", func(s): return s.inside and s.me >= 0):
		return false
	_expect(_status(game, "p1").me, seat, "%s：客户端重开后的座位" % _title(game))
	print("%s：杀掉一个客户端再起来，回到原来的座位" % _title(game))
	return true


func _move(game: String, who: String) -> void:
	JsonIO.write(TestFiles.path(game.path_join(who).path_join("move"), "lan"), PackedByteArray([1]))


func _move_client(game: String) -> bool:
	if not await _until(game, "p2", "第 %d 回合" % MOVE_CLIENT, _in_build(MOVE_CLIENT)):
		return false
	var before := _status(game, "p2")
	_move(game, "p2")
	if not await _until(game, "p2", "换了网络之后回来", func(s): return s.moves == 1 and s.inside and s.token != before.token):
		return false
	var now := _status(game, "p2")
	_expect([now.me, now.old], [before.me, before.token], "%s：客户端换网络后的座位、带的 old" % _title(game))
	print("%s：一个客户端换网络，老的连接还开着，带着 old 回到原来的座位，%d 毫秒" % [_title(game), now.back])
	return true


func _move_host(game: String, humans: int) -> bool:
	if not await _until(game, "host", "第 %d 回合" % MOVE_HOST, _in_build(MOVE_HOST)):
		return false
	var others := range(1, humans).map(func(k): return "p%d" % k)
	var before := {}
	for who in others:
		before[who] = _status(game, who)
	var room: String = _status(game, "host").room
	_move(game, "host")
	if not await _until(game, "host", "resume 回来", func(s): return s.moves == 1 and not s.lost):
		return false
	for who in others:
		if not await _until(game, who, "自己连回来", func(s): return s.inside and s.token != before[who].token):
			return false
		_expect(_status(game, who).me, before[who].me, "%s：房主 resume 之后 %s 的座位" % [_title(game), who])
	_expect(_status(game, "host").room, room, "%s：resume 之后的房间码" % _title(game))
	if not await _until(game, "host", "看到大家都回来了", func(s): return s.cut.has("back_left")):
		return false
	var cut: Dictionary = _status(game, "host").cut
	_expect(cut.ready, true, "%s：房主换网络时，房主和人机都准备了" % _title(game))
	_expect(cut.back_deadline, cut.deadline, "%s：房主换网络，备战的截止时间（断之前还剩 %.1f 秒，大家回来时还剩 %.1f 秒）" % [_title(game), cut.left, cut.back_left])
	print("%s：房主换网络，resume 回来，房间码不变，%d 毫秒；客户端都自己回到原来的座位；备战断之前还剩 %.1f 秒，大家回来时还剩 %.1f 秒，没有被砍短" % [
		_title(game), _status(game, "host").back, cut.left, cut.back_left])
	return true


func _finals(game: String, humans: int) -> void:
	var host := _status(game, "host")
	for k in range(1, humans):
		var who := "p%d" % k
		if not await _until(game, who, "打完", func(s): return s.phase == VersusRun.OVER and s.final):
			continue
		var mine := _status(game, who)
		var expected: Dictionary = _status(game, "host", "final").get(mine.who, {"没有": 1})
		var got: Dictionary = _status(game, who, "final").view
		if VersusWire.check(got) != VersusWire.check(expected):
			_fail("%s：%s 最后的状态和房主的不一样：%s" % [_title(game), who, str(VersusWire.diff(got, expected)).left(300)])
		_compare(game, who, host.turn - (MOVE_HOST if k == 1 else 2))  # 换网络那几回合可能正好错过
	# 安排好的之外一次都不能断：房主换网络一次；p2 自己一次、跟着房主一次；别的跟着房主一次
	var drops := range(humans).map(func(k): return _status(game, "p%d" % k if k else "host").drops)
	_expect(drops, range(humans).map(func(k): return 2 if k == 2 else 1), "%s：房主、各个客户端断过几次" % _title(game))
	print("%s：%d 回合打完；房主给 %d 个成员一共发了 %d KB，一个回合开头最大的一下 %.0f KB" % [_title(game), host.turn, humans - 1, host.sent / 1024, host.burst / 1024.0])
	_check_record(game, 0)


# ==================== 子进程 ====================

func _open_room() -> VersusSession:
	speed = float(args[7])
	var made := VersusSession.create(int(args[3]), "", {"address": "127.0.0.1", "port": int(args[5]), "code": args[6]})
	made.host.seed_value = int(args[4])
	return made


func _enter() -> void:
	speed = float(args[5])
	_take(VersusSession.join({"address": "127.0.0.1", "port": int(args[3]), "code": args[4], "room": args[6]}))


func _take(made: VersusSession) -> void:
	VersusSession.fake_look = func() -> Array: return ["10.0.0.%d" % _moves]
	super(made)


func _process(delta: float) -> bool:
	if session:
		_pace()
	var over := super(delta)
	if session and session.lost != _was_lost:
		_was_lost = session.lost
		_drops += int(_was_lost)
	if session and session.host and session.host.run:
		var turn: int = session.host.run.turn
		if not _burst.has(turn):
			_burst[turn] = session.net.sent - _sent
		_sent = session.net.sent
	if session and _moves == 0 and FileAccess.file_exists(dir.path_join("move")) and (role == "client" or _can_cut()):
		_held = [session.net._socket, Time.get_ticks_msec(), 0]
		_moves = 1
	elif _moves and _held[2] == 0 and session.net._socket != _held[0] and not session.lost and session.client.inside:
		_held[2] = Time.get_ticks_msec() - _held[1]
	if _cut and not _cut.has("back_left"):
		var run := session.host.run
		if run.seats.any(func(s): return not s.online):
			_cut.gone = true
		elif _cut.has("gone"):
			_cut.merge({"back_deadline": run.deadline, "back_left": run.deadline - run.time})
	return over


## 房主换网络的那个备战
func _moving_host() -> bool:
	var view := session.client.view()
	return view.get("turn") == MOVE_HOST and view.phase == VersusRun.BUILD


## 这一帧的钟快几倍；房主换网络之前客户端先不动手（不会准备）
func _pace() -> void:
	var fast := float(args[7 if role == "host" else 5])
	var slow := _moving_host()
	if role == "host":
		speed = AWAY if _cut and not _cut.has("back_left") else ENTERING if slow else fast
		return
	speed = ENTERING if slow or not session.client.inside else fast
	if slow and _drops < (2 if args[2] == "2" else 1):
		hand._next = session.now + 0.1


## 房主等自己和人机都准备了再换网络（快冻结了就不等了，由核对报出来）
func _can_cut() -> bool:
	var run := session.host.run
	if run.phase != VersusRun.BUILD:
		return false
	var ready := run.alive().all(func(s): return s.ready or s.who not in ["", session.client.who])
	var left := run.deadline - run.time
	if not ready and left > run.rules.freeze + 3:
		return false
	_cut = {"ready": ready, "deadline": run.deadline, "left": left}
	return true


## 每个人在不在线也不比：断了又回来的那一回合，两边记的时刻不同，这一项就不一样（断过几次另外核对）
func _still(view: Dictionary) -> Dictionary:
	var out := super(view)
	out.seats = view.seats.map(func(s): return s.merged({"online": true}, true))
	return out


func _host_status() -> Dictionary:
	return {"room": session.net.room, "sent": session.net.sent, "burst": _burst.values().max() if _burst else 0, "cut": _cut}


func _save(file: String, data: Dictionary) -> void:
	if file == "status":
		data.merge({"moves": _moves if _held.is_empty() or _held[2] else 0, "back": _held[2] if _held else 0, "old": session._old, "drops": _drops})
		data.token = session.net.token if role == "client" else ""
	super(file, data)
