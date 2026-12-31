extends SceneTree
## 多人真的走网络打一局（just versus-lan [真人数] [人数] [种子]）：本机起一个房主和几个客户端，都是无头的进程、走真的 WebSocket
## （VersusSession 的那一套，和游戏里一样），座位不够的用人机补，真人按 RunBot 自己操作（versus_common.gd 的 Hand）。会占本机的端口，不在 just test 里。
## 三段，后两段同时跑：
## - 连接：一个进程里两头都是真的 WebSocket：接近 64 KB 的消息、一口气发很多、关之前的最后一条、端口被占、没人在听；
## - 整局：打到出名次，打印每回合的概要；
## - 掉线：第 KILL_CLIENT 回合杀掉一个客户端再起来，要回到原来的座位；第 KILL_HOST 回合杀掉房主再重开，客户端要自己连回来，接着打到第 STOP_AT 回合。
## 两局的对局记录都读回来重演核对（掉线的那一局接过房主重开，拿停下时的 current.json）。
## 核对：每回合开战后各端手里的、房主确认过的状态和房主给他的 view_for 一样（全部项，配对和战斗的阵容都在里面），整局的最后再逐项比一次，预演都对得上。
## 页面上看的（VersusClient.view）另有自己先做了、还没等到回复的几步：开战前最后一刻点的，到房主那里已经开战了，回一个 late 再改回来，
## 这之间自己的那份 state 本来就和房主的不一样。所以这几步都回了之后再比一次 state（settled），那时一定要一样。
## 每个进程用自己的设置和存档目录（user://lan_<进程号>/ 下面），不碰玩家的，跑完删掉。钟比真的快 SPEED 倍（心跳、掉线的判定跟着快）。
## 子进程的用法（自己起的）：… -- host 目录 真人数 人数 种子 第一个端口 重开 | client 目录 第几个 端口（0 是从广播里找）

const Common := preload("res://cli/common.gd")
const Versus := preload("res://cli/versus_common.gd")
const TestFiles := preload("res://tests/test_files.gd")

const SPEED := 25.0
const KILL_CLIENT := 2
const KILL_HOST := 4
const STOP_AT := 6
## 开战之后第几秒核对：换阶段时压着的都放出来了，还没有一场打完
const CHECK_AT := 1.2
## 整个跑多久还没完就算卡住了（秒，真实时间）
const LIMIT := 240.0
## 两局各从哪个端口起试，隔开免得抢
const PORTS := {"game": 46010, "drop": 46030}

var failures: Array[String] = []
var started := Time.get_ticks_msec()
var children := {}

# 子进程的
var role := ""
var dir := ""
var args: PackedStringArray
var session: VersusSession
var hand: Versus.Hand
var finder: VersusFinder
var checks := {}
## 客户端的：第几回合 → 先做的几步都回了之后，自己的 state 的校验值；房主的：第几回合 → 每个人的
var settled := {}
var asked := false
var printed := 0
var last_ticks := 0
var wrote := 0
var ended_at := -1.0
var found_by := ""
var speed := SPEED


func _initialize() -> void:
	args = OS.get_cmdline_user_args()
	Engine.max_fps = 250
	if args.size() and args[0] in ["host", "client"]:
		role = args[0]
		dir = args[1]
		_child.call_deferred()
	else:
		_run.call_deferred()


func _real() -> float:
	return (Time.get_ticks_msec() - started) / 1000.0


func _fail(text: String) -> void:
	failures.append(text)
	printerr("  没过：" + text)


# ==================== 总的 ====================

func _run() -> void:
	var humans := clampi(int(args[0]), 2, 8) if args.size() > 0 else 4
	var players := int(args[1]) if args.size() > 1 else 8
	var seed_value := int(args[2]) if args.size() > 2 else 1
	TestFiles.reset("lan")
	print("== 连接 ==")
	await _test_sockets()
	print("== 整局：%d 个真人（1 个房主、%d 个客户端），%d 人场；掉线：3 个真人，6 人场 ==" % [humans, humans - 1, players])
	var done := []
	_whole_game(humans, players, seed_value, done)
	_drop_game(seed_value, done)
	while done.size() < 2 and _real() < LIMIT:
		await create_timer(0.1).timeout
	if done.size() < 2:
		_fail("%d 秒了还没打完（%s 完了）" % [LIMIT, done])
	for key in children:
		if OS.is_process_running(children[key]):
			OS.kill(children[key])
	TestFiles.remove("lan")
	print("用时 %.0f 秒；%s" % [_real(), "全部通过" if failures.is_empty() else "失败 %d 项" % failures.size()])
	quit(1 if failures else 7)  # 走完了的退出码是 7：脚本自己出错时 Godot 的退出码也是 0


func _script() -> String:
	return "res://tests/tools/versus_lan.gd"


func _spawn(game: String, who: String, more: Array) -> void:
	var folder := TestFiles.path(game.path_join(who), "lan")
	DirAccess.make_dir_recursive_absolute(folder)
	var line := ["--headless", "--no-header", "--path", ProjectSettings.globalize_path("res://"), "--script", _script(), "--",
		"host" if who == "host" else "client", folder] + more.map(str)
	children[game + who] = OS.create_process(OS.get_executable_path(), line)


## 突然杀掉（来不及说再见）
func _kill(game: String, who: String) -> void:
	OS.kill(children[game + who])
	children.erase(game + who)
	DirAccess.remove_absolute(TestFiles.path(game.path_join(who).path_join("status"), "lan"))


## 一个子进程现在的样子（它隔一会儿写一次），还没有是 {}
func _status(game: String, who: String, file := "status") -> Dictionary:
	var path := TestFiles.path(game.path_join(who).path_join(file), "lan")
	var data = bytes_to_var(FileAccess.get_file_as_bytes(path)) if FileAccess.file_exists(path) else null
	return data if data is Dictionary else {}


func _until(game: String, who: String, what: String, ok: Callable) -> bool:
	while _real() < LIMIT:
		var status := _status(game, who)
		if status and ok.call(status):
			return true
		if not OS.is_process_running(children[game + who]):
			_fail("%s：%s 的进程自己没了，在等：%s" % [game, who, what])
			return false
		await create_timer(0.05).timeout
	_fail("%s：%s 没等到：%s，现在是 %s" % [game, who, what, _status(game, who)])
	return false


func _start(game: String, humans: int, players: int, seed_value: int) -> bool:
	_spawn(game, "host", [humans, players, seed_value, PORTS[game], 0])
	if not await _until(game, "host", "开始监听", func(s): return s.port > 0):
		return false
	var port: int = _status(game, "host").port
	for k in range(1, humans):
		# 整局的第一个客户端从广播里找房间，别的直接填地址
		_spawn(game, "p%d" % k, [k, 0 if game == "game" and k == 1 else port])
	return true


func _whole_game(humans: int, players: int, seed_value: int, done: Array) -> void:
	if await _start("game", humans, players, seed_value) and await _until("game", "host", "打完", func(s): return s.phase == VersusRun.OVER and s.final):
		var host := _status("game", "host")
		for k in range(1, humans):
			var who := "p%d" % k
			if not await _until("game", who, "打完", func(s): return s.phase == VersusRun.OVER and s.final):
				continue
			var mine := _status("game", who)
			var expected: Dictionary = _status("game", "host", "final").get(mine.who, {"没有": 1})
			var got: Dictionary = _status("game", who, "final").view
			if VersusWire.check(got) != VersusWire.check(expected):
				_fail("整局：%s 最后的状态和房主的不一样：%s" % [who, str(VersusWire.diff(got, expected)).left(300)])
			_compare("game", who, host.turn)
		print("整局：%d 回合，各端最后的状态和房主的%s；%s；最大的一条消息 %d 字节（压之前），缓冲区两个方向各 %d 字节" % [host.turn,
			"一致" if failures.is_empty() else "不一致", _status("game", "p1").found, host.largest, VersusSocket.BUFFER])
		_check_record("game", 0)
	done.append("整局")


## 每回合开战后的校验值：都有的回合逐个比；at_least 是至少要有几回合
func _compare(game: String, who: String, at_least: int) -> void:
	var mine := _status(game, who)
	var theirs := _status(game, "host")
	var turns: Array = mine.checks.keys().filter(func(t): return theirs.checks.has(t))
	var wrong := turns.filter(func(t): return theirs.checks[t].get(mine.who) != mine.checks[t])
	if wrong or turns.size() < at_least:
		_fail("%s：%s 每回合开战后的状态和房主的比了 %d 回合（应至少 %d），不一样的 %s" % [game, who, turns.size(), at_least, wrong])
	for turn in wrong:
		var host := _status(game, "host", "turn_%d" % turn)
		var own := _status(game, who, "turn_%d" % turn)
		if host and own:
			print("    第 %d 回合：房主在战斗第 %.1f 秒记的，%s 在第 %.1f 秒；[哪一项, %s 的] %s" % [turn, host.at, who, own.at, who,
				str(VersusWire.diff(host.views.get(mine.who, {}), own.views[mine.who])).left(600)])
	var off: Array = mine.settled.keys().filter(func(t): return theirs.settled.has(t) and theirs.settled[t].get(mine.who) != mine.settled[t])
	if off or mine.settled.size() < at_least:
		_fail("%s：%s 先做的几步都回了之后，自己的状态比了 %d 回合（应至少 %d），和房主不一样的 %s" % [game, who, mine.settled.size(), at_least, off])
	if mine.mismatches:
		_fail("%s：%s 的预演有 %d 次对不上" % [game, who, mine.mismatches])


func _drop_game(seed_value: int, done: Array) -> void:
	if await _start("drop", 3, 6, seed_value + 100) and await _drop_client() and await _drop_host():
		if await _until("drop", "host", "第 %d 回合" % STOP_AT, func(s): return s.turn >= STOP_AT and s.phase == VersusRun.BATTLE and s.checks.has(STOP_AT)):
			await create_timer(0.5).timeout
			for who in ["p1", "p2"]:
				_compare("drop", who, STOP_AT - KILL_HOST)
	for who in ["host", "p1", "p2"]:
		if children.has("drop" + who) and OS.is_process_running(children["drop" + who]):
			_kill("drop", who)
	_check_record("drop", 1)
	done.append("掉线")


## 房主那边的对局记录：打完的那一局是正式文件，中途停的是 current.json；resumes 是房主重开过几次
func _check_record(game: String, resumes: int) -> void:
	var folder := TestFiles.path(game.path_join("host/versus_records"), "lan")
	var files := RecordFiles.files(folder)
	var path: String = folder.path_join(files[0]) if files else RecordFiles.current_path(folder)
	var checked := Versus.check_record(path)
	print("%s：%s" % [_title(game), checked[1]])
	if not checked[0]:
		_fail(checked[1])
		return
	var got := 0
	for round in VersusRecord.read(path).rounds:
		got += round.ops.filter(func(e): return e.op == "resume").size()
	_expect(got, resumes, "%s的对局记录里房主重开的次数" % _title(game))


func _in_build(turn: int) -> Callable:
	return func(s): return s.turn >= turn and s.phase == VersusRun.BUILD and s.stage == VersusHost.GAME


func _drop_client() -> bool:
	if not await _until("drop", "p1", "第 %d 回合" % KILL_CLIENT, _in_build(KILL_CLIENT)):
		return false
	var seat: int = _status("drop", "p1").me
	_kill("drop", "p1")
	if not await _until("drop", "host", "看到 p1 掉线", func(s): return not s.online[seat]):
		return false
	_spawn("drop", "p1", [1, _status("drop", "host").port])
	if not await _until("drop", "p1", "回来", func(s): return s.inside and s.me >= 0):
		return false
	if _status("drop", "p1").me != seat:
		_fail("掉线：客户端重开后坐到了 %d，原来是 %d" % [_status("drop", "p1").me, seat])
	print("掉线：第 %d 回合杀掉一个客户端再起来，回到原来的座位（%d 号）" % [KILL_CLIENT, seat + 1])
	return true


func _drop_host() -> bool:
	if not await _until("drop", "host", "第 %d 回合" % KILL_HOST, _in_build(KILL_HOST)):
		return false
	var seats := ["p1", "p2"].map(func(who): return _status("drop", who).me)
	var turn: int = _status("drop", "host").turn
	var port: int = _status("drop", "host").port
	_kill("drop", "host")
	for who in ["p1", "p2"]:
		if not await _until("drop", who, "发现房主断了、重连过几次", func(s): return s.lost and s.failed >= 1):
			return false
	_spawn("drop", "host", [3, 6, 0, PORTS.drop, 1])
	if not await _until("drop", "host", "重开、接着打", func(s): return s.stage == VersusHost.GAME):
		return false
	var host := _status("drop", "host")
	for who in ["p1", "p2"]:
		if not await _until("drop", who, "自己连回来", func(s): return s.inside and not s.lost and s.stage == VersusHost.GAME):
			return false
	var now := ["p1", "p2"].map(func(who): return _status("drop", who).me)
	if now != seats or host.port != port or host.turn < turn:
		_fail("掉线：房主重开后座位 %s（原来 %s），端口 %d（原来 %d），第 %d 回合（原来 %d）" % [now, seats, host.port, port, host.turn, turn])
	print("掉线：第 %d 回合杀掉房主再重开（还是端口 %d），两个客户端自己连回来，回到原来的座位" % [turn, port])
	return true


# ==================== 连接 ====================

func _test_sockets() -> void:
	var log := []
	var link := VersusWsHost.new(VersusMemoryHub.new().host)
	link.opened = func(conn): log.append(["opened", conn])
	link.closed = func(conn): log.append(["closed", conn])
	link.received = func(conn, m): log.append([m.type, m.get("data", PackedByteArray()).size(), conn])
	if not link.listen(46050):
		_fail("监听不了")
		return
	var second := VersusWsHost.new(VersusMemoryHub.new().host)
	second.listen(46050)
	_expect(second.port, link.port + 1, "端口被占了往后试一个")
	second.stop()
	var got := []
	var ends := [_dial(link.port, got)]  # 现在的客户端（函数里抓的是数组，换了也认得）
	var both := func(ms: int):
		for k in ms / 5:
			link.poll()
			ends[0].poll()
			await create_timer(0.005).timeout
	await both.call(100)
	_expect([log, got], [[["opened", VersusWsHost.FIRST]], ["opened"]], "两边都连上了")
	# 接近上限的一条，和一口气发、对面这时没在收的很多条（合起来比缓冲区大）
	# 内容是乱的：压不小（超过 1 KB 的消息会压），线上走的真的有这么多
	var noise := RandomNumberGenerator.new()
	noise.seed = 7
	var data := PackedByteArray()
	data.resize(VersusLink.MAX_BYTES - 200)
	for k in data.size() / 4:
		data.encode_u32(k * 4, noise.randi())
	_expect(VersusLink.pack(var_to_bytes({"type": "big", "data": data})).size() > VersusLink.MAX_BYTES - 200, true, "乱的内容压不小")
	log.clear()
	got.clear()
	for k in 3:
		ends[0].send(VersusLink.HOST, {"type": "big", "data": data})
		link.send(VersusWsHost.FIRST, {"type": "big%d" % k, "data": data})
	for k in 60:
		link.send(VersusWsHost.FIRST, {"type": "small%d" % k, "data": data.slice(0, 1000)})
	await both.call(300)
	_expect(log.map(func(l): return [l[0], l[1]]), [["big", data.size()], ["big", data.size()], ["big", data.size()]], "客户端发的三条 64 KB，内容一个字节不少")
	_expect(got, range(3).map(func(k): return "big%d" % k) + range(60).map(func(k): return "small%d" % k), "房主一口气发的都到了，按先后")
	# 最后一条发完才关
	got.clear()
	link.send(VersusWsHost.FIRST, {"type": "bye"})
	link.close(VersusWsHost.FIRST)
	link.send(VersusWsHost.FIRST, {"type": "after"})
	await both.call(1000)
	_expect([got, link.idle()], [["bye", "closed"], true], "先收到最后一条，再断开")
	# 突然没了的客户端
	log.clear()
	ends[0] = _dial(link.port, got)
	await both.call(100)
	ends[0]._socket = VersusSocket.new()
	await both.call(200)
	_expect(log, [["opened", VersusWsHost.FIRST + 1], ["closed", VersusWsHost.FIRST + 1]], "客户端突然没了，房主知道")
	# 房主不在了
	var port := link.port
	link.stop()
	got.clear()
	ends[0] = _dial(port, got)
	await both.call(300)
	_expect([got, ends[0].reached], [["closed"], false], "没人在听：连不上")
	if failures.is_empty():
		print("连接：64 KB 的消息、一口气发 63 条、关之前的最后一条、端口被占、突然断开、没人在听，都对")


func _dial(port: int, got: Array) -> VersusWsClient:
	var client := VersusWsClient.new()
	client.opened = func(_conn): got.append("opened")
	client.closed = func(_conn): got.append("closed")
	client.received = func(_conn, m): got.append(m.type if m.get("data", PackedByteArray()).size() in [0, 1000, VersusLink.MAX_BYTES - 200] else m.type + " 短了")
	client.dial("127.0.0.1", port)
	return client


func _expect(got: Variant, expected: Variant, label: String) -> void:
	if got != expected:
		_fail("%s：%s，应为 %s" % [label, got, expected])


# ==================== 子进程 ====================

func _child() -> void:
	GameSettings.path = dir.path_join("settings.cfg")
	SaveData.path = dir.path_join("save.json")
	RunRecord.dir = dir.path_join("records")
	VersusRecord.dir = dir.path_join("versus_records")
	VersusSave.path = dir.path_join("versus.json")
	VersusClient.mismatch_dir = dir.path_join("mismatch")
	GameSettings.load()  # 重开的进程读回原来的编号
	GameSettings.ensure_player()
	if role == "host":
		GameSettings.set_player("房主", GameSettings.player_avatar)
		_take(_open_room())
	else:
		GameSettings.set_player("客户端%s" % args[2], GameSettings.player_avatar)
		_enter()
	last_ticks = Time.get_ticks_usec()


## 客户端进房间：直接填地址，或者从广播里找
func _enter() -> void:
	if int(args[3]):
		_take(VersusSession.join({"address": "127.0.0.1", "port": int(args[3])}))
	else:
		finder = VersusFinder.new()


func _open_room() -> VersusSession:
	# 从给的端口起试：玩家自己的游戏可能正开着
	VersusSession.first_port = int(args[5])
	if int(args[6]):
		return VersusSession.resume()
	var made := VersusSession.create(int(args[3]), "")
	made.host.seed_value = int(args[4])
	return made


func _take(made: VersusSession) -> void:
	session = made
	session.manual = true
	root.add_child(session)
	hand = Versus.Hand.new(session.client)


func _process(_delta: float) -> bool:
	if role == "" or last_ticks == 0:
		return false
	var ticks := Time.get_ticks_usec()
	var passed := minf((ticks - last_ticks) / 1e6 * speed, 0.5)
	last_ticks = ticks
	if _real() > LIMIT or not DirAccess.dir_exists_absolute(dir):  # 起它的那个进程不在了
		quit(1)
		return true
	if session == null:
		_find()
		return false
	session.advance(passed)
	var client := session.client
	if client.inside and client.room:
		if client.room.stage == VersusHost.GAME:
			asked = false
			hand.step(session.now)
			_check_turn()
			if role == "host":
				_print_turn()
		elif not client.waiting():
			_in_room()
	if Time.get_ticks_msec() - wrote > 40:
		wrote = Time.get_ticks_msec()
		_write()
	return false


## 从广播里找房间；3 秒没有（端口被别的程序占着、网不让广播）就直接填地址
func _find() -> void:
	finder.advance(_real())
	var rooms := finder.rooms.filter(func(r): return r.owner == "房主" and r.differs.is_empty() and r.port < PORTS.drop)
	if rooms:
		found_by = "从广播里找到了房间（%s，%s）" % [rooms[0].name, VersusLan.join(rooms[0].address, rooms[0].port)]
		_take(VersusSession.join({"address": rooms[0].address, "port": rooms[0].port}))
	elif _real() > 3.0:
		found_by = "没收到广播，改填地址"
		_take(VersusSession.join({"address": "127.0.0.1", "port": PORTS.game}))
	if session:
		finder.stop()


## 准备房间：客户端点准备；房主等真人到齐、补人机、开始
func _in_room() -> void:
	var client := session.client
	var room := client.room
	var mine: int = room.seats.find_custom(func(s): return s and s.no == client.no)
	if mine >= 0 and not room.seats[mine].ready:
		client.ask("ready", [true])
	elif role == "host":
		var here: int = room.seats.filter(func(s): return s and not s.bot and s.online).size()
		if here < int(args[2]):
			return
		var empty: int = room.seats.find({})
		if empty >= 0:
			client.ask("add_bot", [empty])
		elif VersusRoom.can_start(room):
			client.ask("start")


func _title(game: String) -> String:
	return {"game": "整局", "drop": "掉线"}[game]


## 开战之后记一次校验值：客户端记自己手里的，房主记该给每个人的
func _check_turn() -> void:
	var view := session.client.view()
	if role == "client" and checks.has(view.get("turn")) and view.phase == VersusRun.BATTLE and not settled.has(view.turn) and not session.client.waiting():
		settled[view.turn] = VersusWire.check(view.state)
	if view.is_empty() or view.phase != VersusRun.BATTLE or checks.has(view.turn) or view.elapsed < CHECK_AT:
		return
	if role == "client":
		if view.fights.any(func(f): return f.ends <= view.elapsed):
			return  # 断了又回来得晚：已经有一场结束、扣过生命了，和房主记的（一场都没完）不是同一刻
		var mine := _still(session.client._base)
		checks[view.turn] = VersusWire.check(mine)
		_save("turn_%d" % view.turn, {"at": view.elapsed, "views": {session.client.who: mine}})
		return
	checks[view.turn] = {}
	settled[view.turn] = {}
	var views := {}
	for person in session.host._people:
		views[person.who] = _still(session.host.run.view_for(person.who, person.watching))
		checks[view.turn][person.who] = VersusWire.check(views[person.who])
		settled[view.turn][person.who] = VersusWire.check(views[person.who].state)
	_save("turn_%d" % view.turn, {"at": view.elapsed, "views": views})


## 不比时间
func _still(view: Dictionary) -> Dictionary:
	var out := view.duplicate()
	out.erase("elapsed")
	return out


## 房主：一回合打完了打印一行
func _print_turn() -> void:
	var run := session.host.run
	if run.phase == VersusRun.BATTLE or run.turn - 1 <= printed and run.phase != VersusRun.OVER or printed >= run.turn:
		return
	printed = run.turn if run.phase == VersusRun.OVER else run.turn - 1
	var lives := run.seats.map(func(s): return "%s %d%s" % [s.name, s.life, "" if s.alive else "（第 %d 名）" % s.rank])
	print("  [%s] 第 %2d 回合完：%s；最大的一条 %d 字节" % [_title(dir.get_base_dir().get_file()), printed, "，".join(lives), session.net.largest])


func _write() -> void:
	var client := session.client
	var view := client.view()
	var status := {"inside": client.inside, "lost": session.lost, "failed": session.failed, "who": client.who, "stage": client.room.get("stage", ""),
		"turn": view.get("turn", 0), "phase": view.get("phase", ""), "me": view.get("me", -1), "mismatches": client.mismatches, "checks": checks, "settled": settled,
		"found": found_by, "final": false}
	if role == "host":
		status.merge(_host_status())
		status.merge({"largest": session.net.largest,
			"online": client.room.get("seats", []).map(func(s): return s.get("online", false))})
	if status.phase == VersusRun.OVER:
		if ended_at < 0:
			ended_at = session.now
		if session.now - ended_at > 3.0:  # 压着没发的也都到了
			status.final = true
			if role == "client":
				_save("final", {"view": _still(view)})
			else:
				var all := {}
				for person in session.host._people:
					all[person.who] = _still(session.host.run.view_for(person.who, person.watching))
				_save("final", all)
	_save("status", status)


func _host_status() -> Dictionary:
	return {"port": session.net.port}


func _save(file: String, data: Dictionary) -> void:
	JsonIO.write(dir.path_join(file), var_to_bytes(data))
