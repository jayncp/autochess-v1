extends "res://tests/run_harness.gd"
## 多人的一局（VersusRun 和它用的 VersusPairing、VersusAuction、VersusView、VersusSave）：数据、配对、时间和阶段、准备、到点的收尾、
## 拍卖、结算、出局和名次、操作的表、座位换人、存读、某个人能看到什么，再打完整的两局（8 人、6 人，全是人机）核对全桌的牌。
## 规则在 docs/design/versus.md 第 2 节。真人的座位编号是 p0、p1……；一场回放多久由 length 定（默认 10 秒）。

const Versus := preload("res://cli/versus_common.gd")
const PacedBot := preload("res://cli/bots/paced_bot.gd")

## 假的回放时长（1 倍速的秒数）；lengths 给了时按双方活下来的人数取：{存活数: 秒}
var length := 10.0
var lengths := {}
## on_op 收到的：[座位, 操作名, 参数, 是不是自动的]
var heard := []


func _init() -> void:
	super._init("[versus] ")


func run() -> Array[String]:
	for test in [_test_data, _test_pairings, _test_pick, _test_seats, _test_phases, _test_freeze, _test_ready, _test_away, _test_rest,
			_test_pace, _test_pace_ready, _test_pace_freeze, _test_pace_people, _test_brain, _test_brain_cut, _test_clock_look, _test_owed, _test_settle, _test_streaks, _test_out, _test_ranks, _test_mirror, _test_results, _test_earned, _test_earned_sell, _test_value, _test_final_info, _test_countdown, _test_auction_bids, _test_auction_time, _test_auction_award,
			_test_auction_draw, _test_auction_bots, _test_ops, _test_people, _test_pause_finish, _test_save, _test_view, _test_view_spectator, _test_full_games]:
		_groups += 1
		length = 10.0
		lengths = {}
		heard = []
		test.call()
	print("多人的逻辑：%d 组" % _groups)
	return failures


# ---- 工具 ----

func _seconds(sim: Dictionary) -> float:
	return lengths.get(sim.p1.size() + sim.p2.size(), length)


## 一局：前 humans 个座位是真人 p0、p1……，别的是人机；已经进了第 1 回合的备战
func _game(humans := 8, players := 8, seed_value := 1) -> VersusRun:
	var run := _raw(humans, players, seed_value)
	run.begin()
	run.advance(0)
	return run


func _raw(humans := 8, players := 8, seed_value := 1) -> VersusRun:
	var people := range(humans).map(func(i): return {"who": "p%d" % i, "name": "玩家%d" % i, "avatar": "tiger"})
	var config := RunConfig.for_versus(seed_value, players)
	# 备战的秒数用测试自己的一套（下面的用例按它写的），数据里的在 _test_data 核对
	config.versus = config.versus.duplicate(true)
	config.versus.build.seconds = [30, 40, 50, 60]
	var run := VersusRun.new(config, _seconds, people)
	run.on_op = func(seat, op, args, _events, auto): heard.append([seat, op, args, auto])
	return run


## 走 t 秒
func _pass(run: VersusRun, t: float) -> Array:
	return run.advance(run._outside + t)


## 走到第 turn 回合的 phase 刚开始（一件一件到点的事地走，人机做完了会提前开战）
func _goto(run: VersusRun, turn: int, phase: String) -> Array:
	var log := []
	while run.phase != VersusRun.OVER and (run.turn < turn or run.phase != phase):
		log = Versus.step(run)
	return log


## 走完现在这个阶段
func _end_phase(run: VersusRun) -> Array:
	var phase := run.phase
	var log := []
	while run.phase == phase:
		log = Versus.step(run)
	return log


## 让第 turn 回合从头开始（不打前面的回合）：每个座位的回合数直接拨过去，生命不动
func _jump(run: VersusRun, turn: int) -> void:
	run.turn = turn - 1
	for seat in run.seats:
		seat.state.turn = turn - 1
	run._begin_round()
	run._take_log()


## 指定这一回合的配对
func _pair(run: VersusRun, pairs: Array, mirror := []) -> void:
	run.history[-1] = {"pairs": pairs, "mirror": mirror}


## 场上换成 n 个老虎（从牌库拿，原来的放回）
func _units(run: VersusRun, seat: int, n: int) -> void:
	var state := run.seats[seat].state
	for i in RunState.LINEUP_SIZE:
		if state.lineup_slots[i]:
			state._lose([RunState.LINEUP, i], CardPool.RETURN)
		if i < n:
			state.pool.take("tiger")
			state.lineup_slots[i] = _item("tiger")


func _lives(run: VersusRun) -> Array:
	return run.seats.map(func(s): return s.life)


func _count(run: VersusRun, label: String) -> void:
	var problem := Versus.count_problem(run)
	_check(problem == "", "%s：全桌的牌不对，%s" % [label, problem])


# ---- 数据 ----

func _test_data() -> void:
	var economy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunConfig.VERSUS_PATHS[0]))
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunConfig.VERSUS_PATHS[1]))
	_same(economy.keys().filter(func(k): return rules.has(k)), [], "两个文件的字段不重名")
	var bots: Array = rules.bots
	_check(bots.size() >= economy.players.max(), "人机的名字要够一桌")
	var names := bots.map(func(b): return String(TranslationServer.translate("bot." + b.id)))
	_check(bots.all(func(b): return CardDB.has(b.avatar)) and names.all(func(n): return n.length() in range(1, 7)), "人机的头像是卡、名字不超过 6 个字 %s" % [names])
	_check(names.all(func(n): return names.count(n) == 1), "人机的名字不重复")
	_check(rules.pace.values().all(func(span): return span.size() == 2 and span[0] > 0 and span[0] <= span[1]), "人机的间隔是 [最短, 最长]")
	_check(rules.recent.keys().all(func(k): return int(k) in range(2, 9)), "recent 的键是活着的人数")
	var chance := 0.0
	for entry in economy.talent_orders:
		chance += entry.chance
		_same(entry.order.size(), economy.talent_turns.size(), "品质的个数同天赋的回合数")
	_check(is_equal_approx(chance, 1), "品质的概率加起来是 1")
	_same(rules.speeds, [[0.0, 1.0], [30.0, 2.0], [60.0, 5.0]], "倍速")
	_same(rules.build, {"seconds": [60.0, 75.0, 90.0, 90.0], "every": 5.0, "talent": 30.0}, "备战的秒数")
	_check(GameVersion.versus_fingerprint().length() == 16 and GameVersion.versus_fingerprint() != GameVersion.fingerprint(), "多人的指纹和冒险的不同")
	_same(GameVersion._hash_files(GameVersion.DATA_FILES), GameVersion.fingerprint(), "冒险的指纹只算原来的九个文件")
	var config := RunConfig.for_versus(1)
	_same([config.talents.size(), config.events, config.adventure], [TalentDB.multi().size(), {}, {}], "多人的设定")
	# 品质的组合：全桌一种，几百个种子里各种都出过
	var seen := {}
	for s in 300:
		var c := RunConfig.for_versus(s)
		c.players = 0
		seen[VersusRun.new(c, _seconds).config.talent_order] = true
	_same(seen.size(), economy.talent_orders.size(), "品质的几种组合都抽得到")


# ---- 配对 ----

func _test_pairings() -> void:
	for pair in [[2, 1], [4, 3], [6, 15], [8, 105], [3, 6], [5, 60], [7, 630]]:
		var found := VersusPairing.all(range(pair[0]))
		var texts := {}
		for option in found:
			texts[str(option)] = true
			var ids: Array = option.pairs.reduce(func(all, p): return all + p, []) + option.mirror.slice(0, 1)
			ids.sort()
			if ids != range(pair[0]) or option.mirror and option.mirror[0] == option.mirror[1]:
				_check(false, "%d 人的配法 %s 不对" % [pair[0], option])
		_same([found.size(), texts.size()], [pair[1], pair[1]], "%d 人的配法有几种、都不一样" % pair[0])


## 连着配几十回合：按人数的窗口里不重复打，打镜像的人轮着来
func _test_pick() -> void:
	var recent: Dictionary = RunConfig.load_versus().recent
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	_same([8, 6, 4].map(func(n): return int(recent[str(n)])), [4, 2, 2], "最近看几个回合")
	# 每个人数从头连排 30 回合；开头几回合最容易排不出来，4、6 人换 20 个种子各排一遍
	for count in [8, 6, 4]:
		var window := int(recent[str(count)])
		for n in 1 if count == 8 else 20:
			var history := []
			for turn in 30:
				history.append(VersusPairing.pick(range(count), history, recent, rng))
				_check(VersusPairing.repeats(history[-1], history.slice(maxi(0, turn - window), turn)) == 0,
					"%d 人第 %d 回合：最近 %d 回合里打过的又配到一起 %s" % [count, turn + 1, window, history[-1]])
	for count in [7, 5, 3]:
		var history := []
		for turn in count * 4:
			history.append(VersusPairing.pick(range(count), history, recent, rng))
			if turn:
				_check(history[-1].mirror[0] != history[-2].mirror[0], "%d 人：连着两回合打镜像" % count)
		var first := {}
		for past in history.slice(0, count):
			first[past.mirror[0]] = true
		_same(first.size(), count, "%d 人：前 %d 回合每人各打一次镜像" % [count, count])
	# 打过某人的镜像不妨碍接着打他本人；反过来，抄谁避开刚打过的真人和镜像
	var past := [{"pairs": [[1, 2]], "mirror": [0, 1]}]
	_same(VersusPairing.repeats({"pairs": [[0, 1]], "mirror": [2, 0]}, past), 0, "打过镜像的再打本人不算")
	_same(VersusPairing.repeats({"pairs": [[0, 1]], "mirror": [2, 1]}, past), 1, "抄刚打过的人算一对")
	_same(VersusPairing.repeats({"pairs": [[1, 2]], "mirror": [0, 1]}, past), 2, "又打同一个人的镜像也算")
	# 从 8 人变成 7 人：看的是 7 人的窗口（3 回合）
	var history := []
	for turn in 4:
		history.append(VersusPairing.pick(range(8), history, recent, rng))
	var seven := VersusPairing.pick(range(7), history, recent, rng)
	_same(VersusPairing.repeats(seven, history.slice(1)), 0, "8 人变 7 人：最近 3 回合的不重复")


# ---- 座位、时间、阶段 ----

func _test_seats() -> void:
	var run := _game()
	_check(run.seats.all(func(s): return is_same(s.state.pool, run.pool)), "所有座位指着同一个牌库")
	_check(run.seats[0].state.rng.seed != run.seats[1].state.rng.seed and run.seats[0].state.talent_pool.rng.seed != run.seats[1].state.talent_pool.rng.seed,
		"座位的种子不一样")
	_count(run, "开局")
	var state := run.seats[0].state
	var id: String = state.shop[0]
	var out_of_pool := 0
	for seat in run.seats:
		out_of_pool += seat.state.shop.count(id)
	_same(state.stock(id), state.total_copies(id) - out_of_pool, "还剩几张：任何人商店里摆着的都不算")
	_same([state.life, state.max_life, run.seats[0].life], [100, 100, 100], "生命")
	# 只有多人带座位号：冒险的种子照旧
	var solo := RunState.new(RunConfig.for_adventure(9))
	_same([solo.rng.seed, solo.pool.rng.seed, solo.talent_pool.rng.seed], [hash([9, "player"]), hash([9, "pool"]), hash([9, "talents"])], "冒险的种子的算法")
	_jump(run, 3)
	var offers := run.seats.map(func(s): return s.state.talent_offer().slots)
	_check(run.seats.all(func(s): return s.state.talent_offer().quality == run.config.talent_order[0]), "全桌这一次的品质一样")
	_check(offers.any(func(o): return o != offers[0]), "候选各抽各的")


func _test_phases() -> void:
	var run := _raw()
	_same([run.phase, run.advance(5), run.act(0, "refresh").reason], [VersusRun.START, [], "late"], "没开始时时间不走、不能操作")
	run.begin()
	run.advance(5)
	_same([run.phase, run.turn, run.deadline - run.time], [VersusRun.BUILD, 1, 30.0], "第 1 回合直接进备战")
	_same(range(1, 21).map(run.build_seconds), [30, 30, 60, 30, 30, 40, 70, 40, 40, 40, 80, 50, 50, 50, 50, 60, 60, 60, 60, 60].map(func(x): return float(x)), "每回合备战的秒数")
	length = 45.0
	_same(_pass(run, 29).map(func(e): return e.type), [], "29 秒还没开战")
	var log := _pass(run, 1)
	_same([run.phase, log[-1]], [VersusRun.BATTLE, {"type": "phase", "phase": "battle", "seconds": 40.5}], "30 秒开战；45 秒的回放在第 37.5 秒演完，再停 3 秒")
	_pass(run, 40.4)
	_same([run.phase, run.fights[0].ends, run.seats[0].life], [VersusRun.BATTLE, 37.5, 100], "演完了停几秒，还没结算")
	log = _pass(run, 0.2)
	_same([run.phase, run.turn, snappedf(run.time - run.phase_start, 0.01)], [VersusRun.BUILD, 2, 0.1], "演完结算，进下一回合")
	_same(_types(log), range(8).map(func(_i): return "settle") + ["round"] + range(8).map(func(_i): return "round_start") + ["pairing", "phase"], "结算和回合开始的事")
	length = 1000.0
	_goto(run, 2, VersusRun.BATTLE)
	_same(run.deadline - run.phase_start, 93.0, "90 秒封顶，再停 3 秒")
	length = 10.0
	_goto(run, 5, VersusRun.AUCTION)
	_same([run.turn, run.deadline - run.phase_start], [5, 20.0], "第 5 回合先拍卖")
	_pass(run, 20)
	_same([run.phase, run.deadline - run.phase_start], [VersusRun.RESULT, 3.0], "结果停 3 秒")
	_pass(run, 3)
	_same([run.phase, run.auction], [VersusRun.BUILD, null], "再进备战")


func _test_freeze() -> void:
	var run := _game()
	run.seats[1].state.gold = 20
	_pass(run, 25)
	var before: Dictionary = run.view_for("p0").seats[1]
	_same([run.view_for("p0").frozen, before.gold], [true, 20], "还剩 5 秒：冻结")
	run.act(1, "refresh")
	_units(run, 1, 2)
	var view := run.view_for("p0")
	_same([view.seats[1].gold, view.seats[1].lineup], [20, []], "冻结后别人的公开信息停住")
	var own := run.view_for("p1")
	_same([own.seats[1].gold, own.state.gold, own.seats[1].lineup.size()], [18, 18, 2], "自己的照常")
	_same(view.stock, own.stock, "牌库还剩几张不冻结")
	_same(view.stock.tiger, run.pool.left("tiger"), "牌库还剩几张是现在的")
	_pass(run, 5)
	view = run.view_for("p0")
	_same([view.frozen, view.seats[1].gold, view.seats[1].lineup.size()], [false, 18, 2], "开战时放出来")


func _test_ready() -> void:
	var run := _game(3)
	run.take_over(3, "x", "新人", "tiger")
	for i in range(3, 8):  # 只看真人的：别的座位都先出局
		run.seats[i].alive = false
		run.seats[i].bot_at = INF
	_same(run.act(0, "ready", [true]).reason, "", "准备")
	_same([run.seats[0].ready, run.act(0, "ready", [true]).reason], [true, "same"], "已经准备了")
	run.act(0, "ready", [false])
	_check(not run.seats[0].ready, "再点取消")
	run.act(0, "ready", [true])
	run.act(0, "buy", [99])
	_check(run.seats[0].ready, "没做成的操作不退出准备")
	run.act(0, "set_locked", [true])
	_check(not run.seats[0].ready, "做别的操作就退出准备")
	run.act(0, "ready", [true])
	run.act(1, "ready", [true])
	_pass(run, 3)
	_same(run.deadline, 30.0, "还差一个人没准备")
	run.leave(2)
	_pass(run, 9.9)
	_same([run.deadline, run.frozen.is_empty()], [30.0, true], "刚掉线的算没准备：不跳")
	_pass(run, 0.2)
	_same([run.deadline, run.frozen.is_empty()], [18.0, false], "掉线满 10 秒就不等他了：都准备了，跳到最后 5 秒并冻结")
	_same(run.act(0, "ready", [false]).reason, "frozen", "最后 5 秒准备不再变")
	_same([run.act(0, "set_locked", [false]).reason, run.seats[0].ready], ["", true], "最后 5 秒还能操作，不退出准备")
	_pass(run, 5)
	_same(run.phase, VersusRun.BATTLE, "5 秒后开战")
	_goto(run, 2, VersusRun.BUILD)
	_check(not run.seats[0].ready, "下一回合重新准备")
	_jump(run, 3)
	_same(run.act(0, "ready", [true]).reason, "pending_talent", "有天赋没选不能准备")
	run.act(0, "choose_talent", [0])
	_same(run.act(0, "ready", [true]).reason, "", "选完才能准备")
	run.act(0, "ready", [false])
	run.pool.take("tiger")
	run.seats[0].state.pending_cards.append({"kind": "pack", "source": "star_1", "cards": ["tiger"]})
	_same(run.act(0, "ready", [true]).reason, "pending_cards", "有待选的牌没选不能准备")
	run.act(0, "choose_card", [0])
	_same(run.act(0, "ready", [true]).reason, "", "选完了可以")
	run = _game()
	_pass(run, 27)
	run.act(0, "ready", [true])
	_same(run.deadline, 30.0, "剩下不到 5 秒时不往后推")


## 刚掉线的人算没准备（versus.json 的 away，10 秒）：回来了照他自己的准备算，过了还没回来就不等他
func _test_away() -> void:
	# 0–2 号是真人，别的人机都做完、准备了
	var start := func() -> VersusRun:
		var run := _game(3)
		for seat in run.seats.slice(3):
			seat.bot = null
			seat.bot_at = INF
			seat.ready = true
		return run
	var run: VersusRun = start.call()
	run.act(0, "ready", [true])
	run.act(1, "ready", [true])
	run.leave(2)
	_pass(run, 3)
	run.rejoin(2)
	_same([run.deadline, run.seats[2].ready], [30.0, false], "回来了还没准备：不跳")
	_pass(run, 12)
	_same([run.deadline, run.frozen.is_empty()], [30.0, true], "回来之后原来的 10 秒不再管用")
	run.act(2, "ready", [true])
	_same([run.deadline, run.frozen.is_empty()], [20.0, false], "他准备了：马上跳，不用再等")
	# 房主的网络断一下：别人一起掉线
	run = start.call()
	run.act(0, "ready", [true])
	run.leave(1)
	run.leave(2)
	_pass(run, 2)
	run.rejoin(1)
	_same([run.deadline, run.frozen.is_empty()], [30.0, true], "所有成员同时掉线：不跳")
	run.act(1, "ready", [true])
	_same(run.deadline, 30.0, "还有一个没回来：接着等他")
	_pass(run, 8)
	_same(run.deadline, 15.0, "他满 10 秒没回来：跳")
	# 断了又断：从最后一次算
	run = start.call()
	run.act(0, "ready", [true])
	run.act(1, "ready", [true])
	run.leave(2)
	_pass(run, 6)
	run.rejoin(2)
	run.leave(2)
	_pass(run, 9)
	_same(run.deadline, 30.0, "又断了一次：重新算 10 秒")
	run.pause()
	_pass(run, 60)
	run.unpause()
	_pass(run, 0.5)
	_same(run.deadline, 30.0, "暂停的时候不算")
	_pass(run, 0.6)
	_same(run.deadline, 21.0, "够了：跳")
	# 换成人机、有人接管，照新坐下的算；上一回合就掉线的不等
	run = start.call()
	run.act(0, "ready", [true])
	run.act(1, "ready", [true])
	run.leave(2)
	run.take_over(2, "x", "新人", "tiger")
	run.act(2, "ready", [true])
	_same(run.deadline, 5.0, "别人接管、准备了：跳")
	_pass(run, 5)
	run.leave(2)
	_goto(run, 2, VersusRun.BUILD)
	_check(run.time - run.phase_start < 1 and run.seats[2].away_until < run.time, "战斗里掉线的，到下一个备战已经过了 10 秒")
	run.act(0, "ready", [true])
	for seat in run.seats.slice(3):
		seat.bot = null
		seat.bot_at = INF
		seat.ready = true
	run.act(1, "ready", [true])
	_check(not run.frozen.is_empty(), "不等他")
	# 隔多久喂一次钟都一样
	for step in [0.3, 14.0]:
		run = start.call()
		run.act(0, "ready", [true])
		run.act(1, "ready", [true])
		run.leave(2)
		while run._outside < 14:
			_pass(run, minf(step, 14 - run._outside))
		_same(run.deadline, 15.0, "每 %s 秒喂一次" % step)


## 到点的收尾：天赋（只在还有牌的位置里选）→ 它带出来的和原来就有的待选的牌 → 再有再选
func _test_rest() -> void:
	var run := _game()
	var state := run.seats[0].state
	var picker := ""
	for id in run.config.talents:
		if picker == "" and run.config.talents[id].effects.any(func(e): return e.when == "now" and e.do == "pick"):
			picker = id
	_check(picker != "", "有一条给待选的牌的天赋")
	state.talent_pool.take(picker)
	state.pending_talents.append({"stage": 1, "quality": 1, "slots": [[], [picker], []]})
	state.pool.take("tiger")
	state.pool.take("soldier")
	state.pending_cards.append({"kind": "pack", "source": "star_1", "cards": ["tiger", "soldier"]})
	heard.clear()
	_pass(run, 30)
	_same(heard.map(func(h): return [h[0], h[1], h[3]]), [[0, "choose_talent", true], [0, "choose_card", true], [0, "choose_card", true]],
		"到点：天赋，再是它带出来的牌和原来的牌，都告诉 on_op")
	_same([heard[0][2], state.waiting(), run.phase], [[1], "", VersusRun.BATTLE], "只在有牌的位置里选，选完开战")
	_count(run, "到点收尾")


# ---- 人机的节奏 ----

## 记下每一步：[座位, 操作, 参数, 时刻]
func _watched(humans: int, seed_value := 1) -> Array:
	var run := _raw(humans, 8, seed_value)
	var steps := []
	var ref: WeakRef = weakref(run)
	run.on_op = func(seat, op, args, _events, _auto): steps.append([seat, op, args, snappedf(ref.get_ref().time, 0.001)])
	run.begin()
	run.advance(0)
	return [run, steps]


## 同一个种子两次一样；advance 隔多久喂一次，每一步做什么、在第几秒都一样
func _test_pace() -> void:
	var got := []
	for step in [0.05, 0.7, 40.0]:
		var pair := _watched(4)
		var run: VersusRun = pair[0]
		while run._outside < 280:
			_pass(run, minf(step, 280 - run._outside))
		got.append([pair[1], JSON.stringify(run.to_dict()), run.phase, run.turn, snappedf(run.time, 0.001), JSON.stringify(run.snapshot)])
	_check(got[0][0].size() > 60 and got[0][3] >= 6, "走过了几个回合和一次拍卖：%d 步，第 %d 回合" % [got[0][0].size(), got[0][3]])
	_check(var_to_str(got[0]) == var_to_str(got[1]) and var_to_str(got[0]) == var_to_str(got[2]), "步长不同，人机的每一步、走到哪、状态和回合开头存的都一样")
	var again := _watched(4)
	_pass(again[0], 280)
	_check(var_to_str(again[1]) == var_to_str(got[0][0]), "同一个种子两次一样")
	var other := _watched(4, 2)
	_pass(other[0], 280)
	_check(var_to_str(other[1]) != var_to_str(got[0][0]), "种子不同就不一样")
	# 间隔：第一步 1–3 秒，之后每步 0.5–1.2 秒，最后一步是准备
	var first := _watched(4)
	_pass(first[0], 24)
	for seat in range(4, 8):
		var mine: Array = first[1].filter(func(s): return s[0] == seat)
		var gaps := range(1, mine.size()).map(func(k): return mine[k][3] - mine[k - 1][3])
		_check(mine[0][3] >= 1 and mine[0][3] <= 3 and gaps.all(func(g): return g > 0.498 and g < 1.202), "座位 %d 的间隔 %s" % [seat, mine])
		_same(mine.map(func(s): return s[1]).find("ready"), mine.size() - 1, "座位 %d 做完了才准备" % seat)


func _test_pace_ready() -> void:
	var run := _game(2)
	run.act(0, "ready", [true])
	run.act(1, "ready", [true])
	_same([run.deadline, run.frozen.is_empty()], [30.0, true], "真人都准备了、人机没做完：不跳")
	while run.frozen.is_empty():
		Versus.step(run)
	_check(run.time < 25 and is_equal_approx(run.deadline, run.time + 5) and run.alive().all(func(s): return s.ready), "人机都做完了：跳到最后 5 秒（第 %s 秒）" % run.time)
	run = _game(1)
	_pass(run, 24)
	_check(run.frozen.is_empty() and run.seats.slice(1).all(func(s): return s.ready), "真人没准备就等着")
	run.leave(0)
	_same([_pass(run, 0.9).size(), run.frozen.is_empty()], [0, true], "真人刚掉线：等着")
	run = _game()
	for i in 8:
		run.leave(i)
	_pass(run, 15)
	_same([run.deadline, run.frozen.is_empty()], [30.0, true], "活着的全是掉线的真人：不跳，走满")


## 冻结时没做完的一次做完：公开信息停在做完之后
func _test_pace_freeze() -> void:
	var run := _raw(1)
	run.rules.pace.step = [12, 12]
	run.begin()
	run.advance(0)
	_pass(run, 24.9)
	_check(run.seats.slice(1).any(func(s): return s.bot != null), "有人机还没做完")
	var before := heard.size()
	_pass(run, 0.2)
	_check(run.seats.slice(1).all(func(s): return s.bot == null and s.ready), "冻结时都做完、准备了")
	_check(heard.slice(before).filter(func(h): return h[1] != "ready").size() > 1, "没做完的几步在这一刻一次做完 %s" % [heard.slice(before)])
	_same([run.seats[0].ready, run.deadline], [false, 30.0], "到点照常")
	_same(run.view_for("p0").seats[1].lineup, run.seats[1].state.lineup(), "冻结的是做完之后的样子")
	before = heard.size()
	_pass(run, 4.8)
	_same(heard.size(), before, "最后几秒人机不再动")


func _test_pace_people() -> void:
	var run := _game()
	_pass(run, 5)
	run.leave(3)
	heard.clear()
	run.to_bot(3)
	_same(heard.map(func(h): return h[1]), ["to_bot"], "换成人机的那一刻还没动")
	_pass(run, 3.01)
	_check(heard.size() > 1 and heard.slice(1).all(func(h): return h[0] == 3), "这一回合就开始替他打 %s" % [heard])
	_pass(run, 1)
	run.take_over(3, "x", "新人", "tiger")
	heard.clear()
	_pass(run, 10)
	_same(heard, [], "真人接管了，人机停手")
	# 最后几秒里换的：一次做完；暂停时换的，继续之后再动
	run = _game()
	_pass(run, 26)
	run.leave(3)
	run.pause()
	run.to_bot(3)
	_pass(run, 5)
	_same(run.seats[3].state.lineup(), [], "暂停时不动")
	run.unpause()
	_pass(run, 0.1)
	_check(run.seats[3].state.lineup().size() > 0 and run.seats[3].bot == null, "最后几秒里换成人机：一次做完")
	# 拍卖里换的
	run = _auction()
	run.leave(3)
	run.to_bot(3)
	_same(run.auction.leading(3), -1, "拍卖里换成人机：不马上出价")
	_pass(run, 6.01)
	_check(run.auction.leading(3) >= 0, "过一会儿出价")


## 一个座位用哪个人机（brain）：返回 null 的和没给时一样；自己管时间的按自己的间隔走，别的座位照旧；同一个种子两次一样
func _test_brain() -> void:
	var logs := []
	for brain in [Callable(), func(_r, _i): return null, func(r, i): return PacedBot.new(r, i, 2.0) if i == 0 else null, func(r, i): return PacedBot.new(r, i, 2.0) if i == 0 else null]:
		var run := _raw(0)
		var log := []
		run.on_op = func(seat, op, args, _events, _auto): log.append([seat, op, args, run.time])
		run.brain = brain
		run.begin()
		run.advance(0)
		_goto(run, 3, VersusRun.BATTLE)
		logs.append(log)
		run.on_op = Callable()
		run.brain = Callable()
	_same(logs[1], logs[0], "返回 null 是 RunBot")
	_same(logs[3], logs[2], "同一个种子两次一样")
	var first := func(log, seat): return log.filter(func(e): return e[0] == seat)[0][3]
	_check(first.call(logs[2], 0) >= 3.0 * 2 * 0.6, "自己管时间：第一步按自己的账等")
	_same(first.call(logs[2], 1), first.call(logs[0], 1), "别的座位的间隔不变")


## 自己管时间的到冻结没做完就没做：不替它一次做完，没选的天赋到点随机选
func _test_brain_cut() -> void:
	var run := _raw(1)
	var clocks := {}
	run.brain = func(r, i):
		var bot := PacedBot.new(r, i, 12.0)
		clocks[i] = bot.clock
		return bot
	run.begin()
	run.advance(0)
	_pass(run, 24.9)
	var before := heard.size()
	_pass(run, 0.2)
	_check(heard.slice(before).all(func(h): return h[1] == "ready"), "冻结时只点准备 %s" % [heard.slice(before)])
	_check(run.seats.slice(1).all(func(s): return s.bot == null), "都停了")
	_check(clocks.values().any(func(c): return c.cut), "记下时间不够")
	_jump(run, 3)
	_pass(run, 55.1)
	_check(run.seats.slice(1).any(func(s): return s.state.talent_offer() and not s.ready), "天赋没选完的没准备")
	heard.clear()
	_end_phase(run)
	_check(heard.any(func(h): return h[1] == "choose_talent" and h[3]), "到点随机选")
	run.brain = Callable()


## 时间的账：看一个人要记时间，拿到的是公开信息；记着的等一次就清掉
func _test_clock_look() -> void:
	var run := _game()
	var clock := BotClock.new(run, 0, 2.0)
	var rng := RandomNumberGenerator.new()
	_same(clock.pause(rng), 0.0, "没做事不用等")
	_same(clock.look(3), VersusView.public_info(run, run.seats[3]), "看到的是公开信息")
	clock.charge("refresh")
	var wait := clock.pause(rng)
	var full := (BotClock.cost("look") + BotClock.cost("refresh")) * 2
	_check(wait >= full * BotClock.SPREAD[0] and wait <= full * BotClock.SPREAD[1], "看一个人、刷新一次要等 %.1f 秒" % wait)
	_same([clock.pause(rng), clock.looked], [0.0, [3]], "等过就清掉，记着看过谁")
	_check(clock.has_time() and is_equal_approx(clock.left(), 25.0), "离冻结 25 秒")
	_pass(run, 23)
	_check(not clock.has_time() and clock.cut, "剩下不够一步了")


# ---- 天赋：欠着的牌 ----

## 牌库不够照样给，记成欠着；全桌的总数按有正负的算照样对，放回来先填平
func _test_owed() -> void:
	var run := _game()
	var fives := CardDB.ids("character").filter(func(id): return CardDB.card(id).star == 5)
	for id in fives:
		while run.pool.counts[id] > 0:
			run.seats[1].state.gain(id)
	_count(run, "5★ 角色都在一个人手里")
	var state := run.seats[0].state
	state.pending_talents.append({"stage": 3, "quality": 1, "slots": [["t079"], [], []]})
	state.talent_pool.take("t079")
	_same(run.act(0, "choose_talent", [0]).reason, "", "选一条给随机 5★ 角色的天赋")
	var id: String = state.hand[-1].card
	_check(id in fives, "牌库里没有照样给 %s" % id)
	_same([run.pool.counts[id], state.stock(id)], [-1, 0], "记成欠着，显示 0")
	_count(run, "欠着一张")
	state.give_back()
	_same([run.pool.counts[id], run.pool.left(id)], [0, 0], "放回来先填平欠的")
	run.seats[1].state.give_back()
	_same(run.pool.counts[id], state.total_copies(id), "再放回来才是正数")
	_count(run, "都放回来")


# ---- 结算 ----

func _test_settle() -> void:
	var run := _game()
	_jump(run, 4)
	_pair(run, [[0, 1], [2, 3], [4, 5], [6, 7]])
	_units(run, 0, 3)
	_units(run, 1, 0)
	_units(run, 2, 1)
	_units(run, 3, 1)
	run.seats[0].state.gold = 9
	run.seats[1].state.gold = 9
	_goto(run, 4, VersusRun.BATTLE)
	var fights := run.fights
	_same(fights.map(func(f): return f.result), ["win", "draw", "draw", "draw"], "有角色的赢空的；一样的、都空的是平局")
	_end_phase(run)
	_same(_lives(run), [100, 91, 94, 94, 94, 94, 94, 94], "输了扣 4 + 2 + 3，平局各扣 4 + 2")
	_same([run.seats[0].state.life, run.seats[1].state.life], [100, 91], "RunState 的生命跟着")
	# 0 赢了：9 + 1 = 10，下一回合利息 1、收入 10；1 输了第一场没有连败的钱：9 没有利息
	_same([run.seats[0].state.gold, run.seats[1].state.gold], [21, 19], "赢一场的金币当场到手，下一回合算利息时已经在了")
	_same([run.damage(20), run.damage(20, 7)], [22, 29], "扣生命的算法")


func _test_streaks() -> void:
	var run := _game()
	_same([-9, -4, -3, -2, -1, 0, 1, 2, 3, 4, 9].map(run.streak_gold), [3, 3, 2, 1, 0, 0, 0, 1, 2, 3, 3], "连胜连败的金币")
	var got := []
	for result in ["win", "win", "win", "draw", "win", "loss", "loss", "win"]:
		_pair(run, [[0, 1], [2, 3], [4, 5], [6, 7]])
		_units(run, 0, 1 if result != "loss" else 0)
		_units(run, 1, {"win": 0, "draw": 1, "loss": 1}[result])
		_goto(run, run.turn, VersusRun.BATTLE)
		var log := _end_phase(run)
		var mine: Dictionary = log.filter(func(e): return e.type == "settle" and e.seat == 0)[0]
		got.append([mine.result, mine.streak, mine.gold])
		for seat in run.seats:
			seat.state.pending_talents = []
	_same(got, [["win", 1, 1], ["win", 2, 2], ["win", 3, 3], ["draw", 0, 0], ["win", 1, 1], ["loss", -1, 0], ["loss", -2, 1], ["win", 1, 1]],
		"连胜连败：平局打断，当场给")


func _set_life(run: VersusRun, lives: Dictionary) -> void:
	for i in lives:
		run.seats[i].life = lives[i]
		run.seats[i].state.life = lives[i]


func _test_out() -> void:
	var run := _game()
	_pair(run, [[0, 1], [2, 3], [4, 5], [6, 7]])
	for i in [0, 2, 4, 6]:
		_units(run, i, 1)
	_set_life(run, {1: 2, 3: 1})
	var state := run.seats[1].state
	# 出局的人手里有的都要回去：带装备的、觉醒的、衍生卡、效果牌、待选的牌、锁着的商店
	for id in ["soldier", "soldier", "soldier", "lionheart", "growth_gear_1", "level_up"]:
		state.gain(id)
	state.pool.take("pixie", 3)
	state.pending_cards.append({"kind": "pick", "source": "t001", "cards": ["pixie_awakened"], "gain": 1})
	state.locked = true
	_goto(run, 1, VersusRun.BATTLE)
	_check(run.seats[1].alive and state.shop.size() > 0, "战斗全部结束才确认出局")
	_end_phase(run)
	_same([run.seats[1].alive, run.seats[1].life, run.seats[1].rank, run.seats[1].out_turn], [false, -2, 7, 1], "出局：生命可以是负数")
	_same([run.seats[3].life, run.seats[3].rank], [-3, 8], "生命低的名次差")
	_same([state.shop, state.hand, state.pending_cards, state.lineup()], [[], [], [], []], "出局的人手里清空")
	_count(run, "有人出局")
	_same(run.alive().size(), 6, "还有 6 人")
	_same([run.act(1, "refresh").reason, run.history[-1].pairs.size()], ["out", 3], "出局的不能操作、不再配对")
	_same(run.view_for("p0").order.slice(6), [1, 3], "玩家列表：出局的在后面，按名次")


## 名次：负的生命、先结束的差、并列后面空出来；同一回合全出局；只剩一个
func _test_ranks() -> void:
	var run := _game(6, 6)
	_pair(run, [[0, 1], [2, 3], [4, 5]])
	_set_life(run, {0: 1, 1: 1, 2: 1, 3: 1, 4: 2, 5: 50})
	for i in [2, 3]:
		_units(run, i, 1)
	lengths = {0: 10.0}
	_units(run, 5, 2)
	_goto(run, 1, VersusRun.BATTLE)
	for f in run.fights:
		f.ends = {0: 20.0, 2: 10.0, 4: 30.0}[f.a]
	var log := _end_phase(run)
	# 0、1 平局 → −2，20 秒；2、3 平局 → −2，10 秒；4 输 → 2 − (1+2+2) = −3；5 活着
	_same(run.seats.map(func(s): return [s.life, s.rank]), [[-2, 2], [-2, 2], [-2, 4], [-2, 4], [-3, 6], [50, 1]], "名次：1、2、2、4、4、6")
	_same([run.phase, log[-1].type], [VersusRun.OVER, "over"], "只剩一个：结束")
	_same([run.act(5, "refresh").reason, _pass(run, 100), run.standings().map(func(s): return s.index)], ["over", [], [5, 0, 1, 2, 3, 4]], "结束之后不再走")
	run = _game(6, 6)
	_set_life(run, {0: 3, 1: 2, 2: 1, 3: 1, 4: 1, 5: 1})
	for i in 6:
		_units(run, i, 0)
	_goto(run, 1, VersusRun.BATTLE)
	_end_phase(run)
	_same([run.phase, run.seats.map(func(s): return s.rank)], [VersusRun.OVER, [1, 2, 3, 3, 3, 3]], "剩下的人同一回合都出局：排在最前面的是第 1 名")
	_count(run, "全部出局")


func _test_mirror() -> void:
	var run := _game()
	run.seats[7].alive = false
	run.seats[7].state.give_back()
	_jump(run, 2)
	_same([run.history[-1].pairs.size(), run.history[-1].mirror.size()], [3, 2], "7 个人：三对加一个镜像")
	_pair(run, [[1, 2], [3, 4], [5, 6]], [0, 1])
	_units(run, 0, 2)
	_units(run, 1, 0)
	_units(run, 2, 0)
	_goto(run, 2, VersusRun.BATTLE)
	_same([run.fights[3].mirror, run.fights[3].losses, run.fight_of(1).b], [true, [0, 0], 2], "被抄的人自己的那一场是另一场")
	var log := _end_phase(run)
	var settled := log.filter(func(e): return e.type == "settle")
	_same(settled.size(), 7, "每个人只结算一次")
	# 镜像带着被抄的人的天赋加成（锁定阵容时已经算在牌上）
	var copied := run.seats[1].state
	copied.talent_pool.take("t139")
	TalentEngine.take(copied, "t139", 1)
	_pair(run, [[1, 2], [3, 4], [5, 6]], [0, 1])
	_units(run, 0, 1)
	_units(run, 1, 1)
	_goto(run, 3, VersusRun.BATTLE)
	_same([run.fights[3].lineups[1][0][2].map(func(t): return t.source), run.fights[3].result], [["t139"], "loss"], "镜像带着天赋的加成，同样的牌打不过")
	_same(run.fights[3].lineups[1], run.fights[0].lineups[0], "和他自己上场的一样")
	_same([settled[0].result, settled[0].gold, settled[1].result, settled[1].loss], ["win", 1, "draw", 4], "打镜像的照常算输赢，被抄的只算自己的那一场")
	_same(run.seats[0].results[0], {"turn": 2, "foe": 1, "mirror": true, "result": "win"}, "历史：打镜像的记的是被抄的人、mirror")
	_same(run.seats[1].results[0], {"turn": 2, "foe": 2, "mirror": false, "result": "draw"}, "历史：被抄的人记自己的那一场")


## 每个座位打过的回合（results）：人机打完一局，逐回合对得上配对和结算；经过 JSON 存读一样；以前存的没有这一项，读成空的；只给看的那个座位的
func _test_results() -> void:
	var run := VersusRun.new(RunConfig.for_versus(11, 8), Versus.fake_seconds)
	var log := run.begin()
	run.advance(0)
	var expected := range(8).map(func(_i): return [])
	var pairing := {}
	var turn := 0
	var mirrors := 0
	var checked := false
	while run.phase != VersusRun.OVER and run.turn < 60:
		log.append_array(Versus.step(run))
		for e in log:
			match e.type:
				"round":
					turn = e.turn
				"pairing":
					pairing = e
				"settle":
					var foe := -1
					var mirror: bool = pairing.mirror != [] and pairing.mirror[0] == e.seat
					if mirror:
						foe = pairing.mirror[1]
						mirrors += 1
					for pair in pairing.pairs:
						if e.seat in pair and not mirror:
							foe = pair[1] if pair[0] == e.seat else pair[0]
					expected[e.seat].append({"turn": turn, "foe": foe, "mirror": mirror, "result": e.result})
		log = []
		if run.turn == 7 and not checked:
			checked = true
			_same(run.seats.map(func(s): return s.results), expected, "几回合之后的历史")
			_same(run.seats[0].results.size(), 6, "六个回合")
			var data := _json_data(run)
			var copy := VersusRun.from_dict(data, Versus.fake_seconds)
			_same(copy.seats.map(func(s): return s.results), expected, "存读之后历史一样")
			for seat in data.seats:
				seat.erase("results")
			_same(VersusRun.from_dict(data, Versus.fake_seconds).seats.map(func(s): return s.results), range(8).map(func(_i): return []), "以前存的没有历史，读成空的")
			_same([run.view_for("", 3).results, run.view_for("", 5).results], [expected[3], expected[5]], "只给看的那个座位的")
			_check(run.view_for("", 3).seats.all(func(s): return not s.has("results")), "座位那一栏没有历史")
	_same(run.seats.map(func(s): return s.results), expected, "打完一局的历史")
	_check(checked and mirrors > 0, "这一局有镜像")


## 总金币：人机打完一局，和另外按"发生了什么"数出来的一样（开局的、利息、收入、财富、别的金币都有）；第 9 回合存读之后接着累计也一样
func _test_earned() -> void:
	var run := VersusRun.new(RunConfig.for_versus(4, 8), Versus.fake_seconds)
	var got := {"counted": range(8).map(func(_i): return 0), "types": {}}
	var count := func(seat: int, events: Array) -> void:
		for e in events:
			if e.get("gold", 0) > 0:
				got.counted[seat] += e.gold
				got.types[e.type] = true
	run.on_op = func(seat, _op, _args, events, _auto): count.call(seat, events)
	_same(run.seats.map(func(s): return s.earned), range(8).map(func(_i): return 4), "开局的金币算在内")
	var log := run.begin()
	run.advance(0)
	var copy: VersusRun
	while run.phase != VersusRun.OVER and run.turn < 60:
		for e in log:
			if e.type in ["round_start", "settle"]:
				count.call(e.seat, e.events)
		if run.turn == 9 and copy == null:
			_check(run.snapshot.seats.all(func(s): return s.earned > 80), "存档里有总金币")
			copy = VersusRun.from_dict(_json_data(run), Versus.fake_seconds)
		log = Versus.step(run)
	for e in log:
		if e.type == "settle":
			count.call(e.seat, e.events)
	_same(run.seats.map(func(s): return s.earned), got.counted.map(func(n): return n + 4), "每个座位（全是人机）的总金币")
	_check(got.types.has_all(["interest", "income", "fortune", "gold"]), "这一局各种来源都有 %s" % [got.types.keys()])
	copy.begin()
	copy.advance(0)
	while copy.phase != VersusRun.OVER and copy.turn < 60:
		Versus.step(copy)
	_same(copy.seats.map(func(s): return s.earned), run.seats.map(func(s): return s.earned), "存读之后接着累计")
	var data := _json_data(run)
	data.seats[0].erase("earned")
	_same(VersusRun.from_dict(data, Versus.fake_seconds).seats[0].earned, 0, "以前存的没有总金币，从 0 起")


## 卖牌不算、花钱不减；赢一场、连胜、天赋给的算
func _test_earned_sell() -> void:
	var run := _game()
	var seat := run.seats[0]
	seat.state.gold = 50
	seat.earned = 0
	for k in 3:
		_same(run.act(0, "buy", [k]).reason, "", "买一张")
		_same(run.act(0, "sell", [[RunState.HAND, 0]]).reason, "", "卖掉")
	run.act(0, "refresh")
	_same(seat.earned, 0, "买了再卖、刷新：总金币不变")
	seat.state.talent_pool.take("t132")
	seat.state.run_effects([{"do": "gold", "amount": 4}], "t132")
	_same(seat.earned, 4, "天赋给的")
	seat.state.run_effects([{"do": "gold", "amount": -3}], "")
	_same(seat.earned, 4, "拿走的不减")
	# 存进天赋的翻倍取回（最多 40）：只算多出来的；取回的比存的少就一点不算
	var bank: Array = seat.state.config.talents.t042.effects
	for pair in [[15, 30, 15], [30, 40, 10], [50, 40, 0]]:
		seat.state.gold = pair[0]
		seat.earned = 0
		var ctx := RunEffects.Context.new("talent", "t042", 1, {}, {"stored": 0})
		RunEffects.run(seat.state, bank[0], ctx)
		RunEffects.run(seat.state, bank[1], ctx)
		_same([seat.state.gold, seat.earned], [pair[1], pair[2]], "存 %d" % pair[0])
	seat.streak = 2
	_pair(run, [[0, 1], [2, 3], [4, 5], [6, 7]])
	_units(run, 0, 1)
	_units(run, 1, 0)
	_goto(run, 1, VersusRun.BATTLE)
	run.fights[0].sim.wealth[0] = 5
	seat.state.gold = 0
	seat.earned = 0
	_end_phase(run)
	# 财富 5，赢一场 1，三连胜 2；下一回合利息 0、收入 10
	_same(seat.earned, 18, "财富、赢一场、连胜、下一回合的收入")


## 阵容总价值：原价加起来，装备也算，觉醒的按三张
func _test_value() -> void:
	var star := func(id: String) -> int: return CardDB.card(id).star
	_same(VersusRun.lineup_value([]), 0, "空的")
	_same(VersusRun.lineup_value([["tiger", ""], ["minotaur", "iron_sword", [], []]]), star.call("tiger") + star.call("minotaur") + star.call("iron_sword"), "角色和装备")
	_same(VersusRun.lineup_value([[CardDB.awakened_id("minotaur"), "iron_sword"]]), 3 * star.call("minotaur") + star.call("iron_sword"), "觉醒的按三张原卡")


## 名次表的三样：一局结束才发给所有人，对局中没有；战绩含平局，镜像的一场只算打镜像的
func _test_final_info() -> void:
	var run := _game()
	_units(run, 1, 2)
	run.seats[0].results = [{"turn": 1, "foe": 1, "mirror": true, "result": "win"}, {"turn": 2, "foe": 2, "mirror": false, "result": "draw"},
		{"turn": 3, "foe": 2, "mirror": false, "result": "loss"}, {"turn": 4, "foe": 2, "mirror": false, "result": "win"}]
	_check(run.view_for("p0").seats.all(func(s): return not (s.has("earned") or s.has("value") or s.has("tally"))), "对局中不给")
	run.phase = VersusRun.OVER
	var seats: Array = run.view_for("p5").seats
	_same([seats[0].tally, seats[1].tally], [{"win": 2, "loss": 1, "draw": 1}, {"win": 0, "loss": 0, "draw": 0}], "几胜几负几平；被抄的不算")
	_same([seats[1].earned, seats[1].value], [run.seats[1].earned, 2 * CardDB.card("tiger").star], "总金币、活着的按场上的")
	_check(seats.all(func(s): return not s.has("results")), "不发每回合的结果")


## 最后几秒的倒数只看阶段的秒数和各场的 ends
func _test_countdown() -> void:
	var ends := [12.0, 20.5, 3.0]
	_same(VersusClock.RESULT, float(RunConfig.load_versus().battle.result), "几秒从规则里读")
	_same([0.0, 12.5, 20.4, 20.5, 21.4, 21.6, 22.6, 23.5, 25.0].map(func(at): return VersusClock.countdown(at, ends)), [0, 0, 0, 3, 3, 2, 1, 1, 1], "倒数")


func _json_data(run: VersusRun) -> Dictionary:
	return JSON.parse_string(JSON.stringify(run.snapshot))


# ---- 拍卖 ----

## 停在第 5 回合的拍卖，全是真人，每人 10 金币
func _auction(humans := 8, players := 8) -> VersusRun:
	var run := _raw(humans, players)
	_jump(run, 5)
	run.advance(0)
	for seat in run.seats:
		seat.state.gold = 10
	return run


func _test_auction_bids() -> void:
	var run := _auction()
	var cards := run.auction.cards
	_same([run.phase, cards.size()], [VersusRun.AUCTION, 8], "摆出和活着的人一样多的牌")
	_check(cards.all(func(c): return CardDB.card(c.card).type == "character" and CardDB.card(c.card).star == 3), "第 5 回合是 3★ 角色")
	_count(run, "摆出来时已经不在牌库里")
	_same(run.act(0, "bid", [0, 1]).reason, "price", "没人领先时只能出 0")
	_same(run.act(0, "bid", [0, 0]).reason, "", "第一个点的人免费领先")
	_same(run.act(0, "bid", [0, 1]).reason, "leading", "不能抬自己的价")
	_same(run.act(0, "bid", [1, 0]).reason, "leading", "领先时不能给别的牌出价")
	_same(run.act(1, "bid", [0, 0]).reason, "price", "价已经变了")
	_same(run.act(1, "bid", [0, 2]).reason, "price", "只能高 1")
	var out := run.act(1, "bid", [0, 1])
	_same([out.reason, out.events], ["", [{"type": "bid", "index": 0, "price": 1, "beaten": 0}]], "抢过来，说清楚顶掉了谁")
	_same(run.act(0, "bid", [1, 0]).reason, "", "被顶掉了可以出别的")
	run.seats[2].state.gold = 1
	_same(run.act(2, "bid", [0, 2]).reason, "no_gold", "不能超过自己的金币")
	run.seats[2].state.gold = -5
	_same([run.act(2, "bid", [1, 1]).reason, run.act(2, "bid", [2, 0]).reason], ["no_gold", ""], "金币是负的：能以 0 领先，出不了 1")
	_same([run.act(3, "bid", [8, 0]).reason, run.act(3, "bid", [-1, 0]).reason], ["invalid", "invalid"], "没有这张牌")
	_same(run.act(0, "refresh").reason, "late", "拍卖时不能刷新商店")


func _test_auction_time() -> void:
	var run := _auction()
	run.act(0, "bid", [0, 0])
	_pass(run, 17)
	run.act(1, "bid", [0, 1])
	_same(run.auction.cards[0].ends, 20.0, "正好剩 3 秒：不变")
	_pass(run, 2)
	run.act(0, "bid", [0, 2])
	_same([run.auction.cards[0].ends, run.auction.cards[1].ends, run.deadline], [22.0, 20.0, 22.0], "最后 3 秒里有人出价：只有这张顺延到 3 秒后")
	_pass(run, 1)
	_same(run.act(1, "bid", [1, 0]).reason, "closed", "别的牌到点定下来了")
	var price := 3
	while run.time < 39:
		_same(run.act(price % 2, "bid", [0, price]).reason, "", "第 %s 秒再抬一次" % run.time)
		price += 1
		run.seats[price % 2].state.gold = 100
		_pass(run, minf(2, 39 - run.time) if run.time < 39 else 0.0)
	run.act(price % 2, "bid", [0, price])
	_same([run.deadline, run.phase], [40.0, VersusRun.AUCTION], "最长 40 秒")
	_pass(run, 1)
	_same(run.phase, VersusRun.RESULT, "40 秒结束")


func _test_auction_award() -> void:
	var run := _auction()
	var ids := run.auction.cards.map(func(c): return c.card)
	# 座位 0 手里有两张 ids[0]：拿到第三张要合成
	var state := run.seats[0].state
	state.gain(ids[0])
	state.gain(ids[0])
	state.blocked = ["buy"]
	# 座位 3 有一条"买牌时再给一张"的天赋：拍卖拿到的不算买，不触发
	run.seats[3].state.talent_pool.take("t063")
	TalentEngine.take(run.seats[3].state, "t063", 3)
	run.act(0, "bid", [0, 0])
	run.act(1, "bid", [0, 1])
	run.act(1, "bid", [0, 2])
	run.act(0, "bid", [0, 2])
	run.act(2, "bid", [1, 0])
	run.leave(2)
	heard.clear()
	var hands := run.seats.map(func(s): return s.state.hand.size())
	var log := _pass(run, 20)
	_same(state.hand.map(func(i): return i.card), [CardDB.awakened_id(ids[0])], "领先的拿到那张，照常合成；不受“不能买”限制")
	_same([state.gold, run.seats[1].state.gold], [8, 10], "付自己的出价；没领先的不花钱")
	_check(range(1, 8).all(func(i): return run.seats[i].state.hand.size() == hands[i] + 1), "每人正好拿一张")
	_same(run.seats[2].state.hand[-1].card, ids[1], "掉线的人的出价留着")
	var awards := log.filter(func(e): return e.type == "award")
	var got := awards.map(func(e): return e.index)
	got.sort()
	_same([awards.size(), got], [8, range(8)], "八张都分掉了")
	_check(awards.all(func(e): return not "buy" in _types(e.events) and not "trigger" in _types(e.events)), "不算买，不触发买牌时的天赋")
	_same(heard.map(func(h): return [h[0], h[1], h[3]]), range(8).map(func(i): return [i, "auction_award", true]), "分的牌每个告诉一次 on_op")
	_count(run, "拍卖分完")


## 抽摆出来的牌：先不同种，不够再重复，这个星级没了用低一星的补
func _test_auction_draw() -> void:
	var of := func(counts: Dictionary, count: int) -> Array:
		var pool := CardPool.new(counts, 3)
		var ids := VersusAuction.draw(pool, "character", 3, count)
		for id in counts:
			_same(pool.counts[id], counts[id] - ids.count(id), "摆出来的从牌库拿走：%s" % id)
		return ids
	var threes := CardDB.ids("character").filter(func(id): return CardDB.card(id).star == 3)
	var twos := CardDB.ids("character").filter(func(id): return CardDB.card(id).star == 2)
	var plenty := {}
	for id in threes:
		plenty[id] = 15
	var ids: Array = of.call(plenty, 8)
	_check(ids.all(func(id): return ids.count(id) == 1), "够的时候都不同种 %s" % [ids])
	ids = of.call({threes[0]: 2, threes[1]: 5, twos[0]: 9}, 5)
	_check(ids.count(threes[0]) in [1, 2] and ids.count(threes[1]) >= 3 and ids.count(twos[0]) == 0, "种类不够就重复 %s" % [ids])
	ids = of.call({threes[0]: 1, threes[1]: 1, twos[0]: 1, twos[1]: 9}, 5)
	_same([ids.count(threes[0]), ids.count(threes[1]), ids.count(twos[0]), ids.count(twos[1])], [1, 1, 1, 2], "这个星级没了用低一星的补，也是先不同种")
	# 同一种牌两张：按第几张分得开
	var auction := VersusAuction.new(["tiger", "tiger"], RunConfig.load_versus().auction, 0.0)
	auction.bid(0, 1, 0, 1.0)
	_same([auction.leading(0), auction.next_price(0), auction.next_price(1)], [1, 0, 1], "同一种牌两张，按第几张出价")


func _test_auction_bots() -> void:
	var run := _raw(1)
	_jump(run, 5)
	run.advance(0)
	_pass(run, 1.99)
	_check(run.auction.cards.all(func(c): return c.leader < 0), "前 2 秒人机不出价")
	var bidders := {}
	run.on_op = func(seat: int, op: String, _args, _events, _auto): if op == "bid": bidders[seat] = true
	_pass(run, 4.02)
	_same(bidders.size(), 7, "6 秒之内场上空着的人机都出过价")
	run.on_op = Callable()
	# 真人抢一张，价抢到卡价：被顶掉的人机去拿别的
	for seat in run.seats:
		seat.state.gold = 10
	var target: int = range(8).filter(func(i): return run.auction.cards[i].leader > 0)[0]
	var beaten: int = run.auction.cards[target].leader
	var star: int = CardDB.card(run.auction.cards[target].card).star
	run.auction.cards[target].price = star - 1
	run.act(0, "bid", [target, star])
	run.leave(0)
	_same([run.auction.leading(0), run.auction.leading(beaten)], [target, -1], "被顶掉的人机不马上出")
	var again := []  # 被顶掉的人机之后出的：[过了多久, 哪一张]
	var since := run.time
	run.on_op = func(seat: int, op: String, args, _events, _auto): if op == "bid" and seat == beaten: again.append([run.time - since, args[0]])
	_pass(run, 0.98)
	_same(again, [], "不到 1 秒还没出")
	var auction := run.auction
	_pass(run, 1.04)
	run.on_op = Callable()
	_check(again.size() == 1 and again[0][0] <= 2.0 and again[0][1] != target, "2 秒之内换一张出 %s" % [again])
	var settled := 0.0
	while run.phase == VersusRun.AUCTION and run.time < 60:
		settled = run.time
		_pass(run, 0.1)
	_same([run.phase, auction.leading(0), range(8).filter(func(i): return auction.leading(i) < 0)], [VersusRun.RESULT, target, []], "人机抢完，每人一张")
	_check(auction.cards.all(func(c): return c.price <= CardDB.card(c.card).star), "人机都没出过卡价")
	_check(settled < 20.0, "都领先着一张就马上结束，不等到点：%s" % settled)
	run = _auction()
	var bot := RunBot.new(run.seats[1].state)
	var card := {"card": run.auction.cards[0].card, "price": 3, "open": true}
	_same([bot.pick_bid([card]), bot.pick_bid([card.merged({"price": 4}, true)])], [[0, 3], []], "人机出到卡价为止")
	_same(bot.pick_bid([card.merged({"open": false}, true)]), [], "定下来的不出")
	# 先抢自己最想要的，不看便宜：由 taste 定，同一个 taste 两次一样；超过卡价换下一张；同一种牌取便宜的；能凑合成的优先
	var threes: Array = CardDB.ids("character").filter(func(id): return CardDB.card(id).star == 3 and bot.state.owned(id) == 0).slice(0, 4)
	var shown := threes.map(func(id): return {"card": id, "price": 1, "open": true})
	bot.state.gold = 10
	var firsts := range(20).map(func(taste): return bot.pick_bid(shown, taste)[0])
	_same(firsts, range(20).map(func(taste): return bot.pick_bid(shown, taste)[0]), "想要哪张是定的")
	_check(range(4).all(func(i): return i in firsts), "人机想要的不一样 %s" % [firsts])
	shown[firsts[0]].price = 3
	_same(bot.pick_bid(shown, 0), [firsts[0], 3], "贵了也先抢最想要的")
	shown[firsts[0]].price = 4
	_check(bot.pick_bid(shown, 0)[0] != firsts[0], "超过卡价换下一张")
	_same(bot.pick_bid([shown[firsts[0]].merged({"price": 2}, true), shown[firsts[0]].merged({"price": 1}, true)], 0), [1, 1], "同一种牌取便宜的")
	var other: int = (firsts[0] + 1) % 4
	bot.state.gain(threes[other])
	shown[firsts[0]].price = 0
	_check(range(20).all(func(taste): return bot.pick_bid(shown, taste)[0] == other), "能凑合成的优先")
	_same(bot.pick_bid([{"card": "lionheart", "price": 0, "open": true}]), [], "没有角色能带的装备用不上")
	# 装备：都带着的时候，比最低星的那件高才用得上；拿到之后换下它、卖掉它，不来回换
	run = _raw(0)
	_jump(run, 6)
	var wearer := run.seats[0].state
	_units(run, 0, wearer.slots())
	var by_star := func(star: int) -> String: return CardDB.ids("equipment").filter(func(id): return CardDB.card(id).star == star and not RunBot._grows(id))[0]
	for k in wearer.slots():
		wearer.lineup_slots[k] = RunState.new_item(["tiger", "soldier", "fairy", "pixie", "dryad", "sludge", "butterfly"][k])  # 各不一样，不会合成
		wearer.lineup_slots[k].equip = RunState.new_item(by_star.call(1 if k == 1 else 2))
	bot = RunBot.new(wearer)
	_same([1, 2, 3].map(func(star): return bot.useful(by_star.call(star))), [false, true, true], "比场上最低星的那件高才出价")
	_same(bot.pick_bid([{"card": by_star.call(3), "price": 3, "open": true}]), [0, 3] if wearer.gold >= 3 else [], "装备也出到卡价")
	wearer.gain(by_star.call(3))
	wearer.gold = 0
	wearer.shop = wearer.shop.map(func(_id): return "")
	var steps := []
	bot.on_step = func(label: String, _out): steps.append(label.split(" ")[0])
	bot.begin(true)
	while bot.next() and steps.size() < 30:
		pass
	_same(steps, ["装上", "卖"], "换上、卖掉换下来的，就这两步")
	_same([RunState.equip_id(wearer.lineup_slots[1]), wearer.hand, bot.useful(by_star.call(3))], [by_star.call(3), [], true], "换在带着最低星装备的角色身上")
	# 冒险的打法不换
	wearer.lineup_slots[1].equip = RunState.new_item(by_star.call(1))
	wearer.gain(by_star.call(3))
	steps = []
	bot.begin()
	while bot.next() and steps.size() < 30:
		pass
	_check(not "装上" in steps and wearer.hand.size() == 1, "冒险的机器人照旧留在手牌里 %s" % [steps])
	# 拍卖拿到的好牌：场上满了时换下最弱的，不当多余的卖掉
	run = _raw(0)
	_jump(run, 6)
	var state := run.seats[0].state
	_units(run, 0, state.slots())
	var strong: String = CardDB.ids("character").filter(func(id): return CardDB.card(id).star == 5)[0]
	state.gain(strong)
	run._start_bot(run.seats[0])
	_end_phase(run)
	_check(state.lineup().any(func(u): return u[0] == strong), "人机把手牌里更强的换上场 %s" % [state.lineup()])


# ---- 操作的表、座位换人 ----

func _test_ops() -> void:
	var run := _game()
	var state := run.seats[0].state
	state.gold = 30
	for op in RunState.PLAYER_OPS.filter(func(o): return o.begins_with("debug") or "event" in o) + ["gain", "after_battle", "give_back", "free", ""]:
		_same(run.act(0, op, ["tiger"]).reason, "unknown", "进不来的操作 %s" % op)
	_same(RunState.PLAYER_OPS.filter(func(o): return not VersusRun.OPS.has(o) and not o.begins_with("debug") and not "event" in o), [], "别的玩家的操作都在表里")
	# 参数的样子不对的不碰状态（请求是别的机器发来的）
	var before := JSON.stringify(run.to_dict())
	for bad in [["buy", []], ["buy", ["0"]], ["buy", [0, 1]], ["buy", [0.0]], ["buy", [null]], ["set_locked", [1]], ["sell", [["shop", 0]]], ["sell", [["pending", 0]]],
			["sell", [["hand"]]], ["sell", [["lineup", 0, "x"]]], ["sell", [[0, "hand"]]], ["drop", [["shop", 0]]], ["drop", [["shop", 0], ["shop", 1]]],
			["drop", [["lineup", 0, "equip"], ["hand", 0]]], ["drop", [["pending", 0], ["hand", 0]]], ["drop", ["shop", "hand"]], ["insert", [["shop", 0], ["lineup", 0]]],
			["use", [0, ["shop", 0]]], ["choose_card", [0, ["shop", 0]]], ["ready", []], ["refresh", [1]]]:
		_same(run.act(0, bad[0], bad[1]).reason, "invalid", "参数不对 %s" % [bad])
	for miss in [["buy", [-1]], ["buy", [99]], ["sell", [["hand", -1]]], ["sell", [["lineup", 99]]], ["drop", [["shop", 99], ["hand", 0]]], ["drop", [["shop", 0], ["lineup", 99]]],
			["drop", [["shop", 0], ["lineup", -1]]], ["insert", [["shop", 0], -5]], ["insert", [["pending", 3], 0]], ["split", [99]], ["unequip", [-1]], ["use", [99]],
			["choose_card", [5]], ["choose_talent", [-1]], ["discard_talent", [9]]]:
		_check(run.act(0, miss[0], miss[1]).reason != "", "超出范围的做不成 %s" % [miss])
	_same([run.act(-1, "refresh").reason, run.act(8, "refresh").reason], ["invalid", "invalid"], "没有这个座位")
	_check(JSON.stringify(run.to_dict()) == before, "做不成的操作什么都不改")
	_same(run.act(0, "bid", [0, 0]).reason, "late", "备战时不能出价")
	heard.clear()
	_same([run.act(0, "buy", [0]).reason, heard], ["", [[0, "buy", [0], false]]], "做成的告诉 on_op")
	_goto(run, 1, VersusRun.BATTLE)
	_same([run.act(0, "refresh").reason, run.act(0, "ready", [true]).reason], ["late", "late"], "战斗时晚了")


func _test_people() -> void:
	var run := _game(2)
	_same(run.seats.map(func(s): return s.is_bot()), [false, false, true, true, true, true, true, true], "空的用人机补")
	var names := run.seats.map(func(s): return s.name)
	_check(names.all(func(n): return n != "" and names.count(n) == 1), "人机的名字不重复 %s" % [names])
	_same([run.take_over(1, "x", "新人", "tiger").reason, run.to_bot(1).reason, run.to_bot(3).reason], ["taken", "taken", "taken"], "在线的真人的座位不能接管")
	_same([run.leave(1).reason, run.leave(1).reason, run.leave(3).reason], ["", "same", "invalid"], "掉线")
	var state := run.seats[1].state
	run.act(1, "buy", [0])
	_same(run.take_over(1, "x", "新人", "soldier").reason, "", "接管掉线的")
	_same([run.seats[1].who, run.seats[1].online, is_same(run.seats[1].state, state), run.snapshot.people[1].who], ["x", true, true, "x"], "接着现在的状态打，存档里的人也改了")
	_same(run.take_over(4, "y", "再来", "soldier").reason, "", "接管人机的")
	run.leave(0)
	_same([run.to_bot(0).reason, run.seats[0].is_bot()], ["", true], "掉线的换成人机")
	run.leave(1)
	_same([run.rejoin(1).reason, run.seats[1].online], ["", true], "掉线的回来")
	run.seats[2].alive = false
	_same(run.take_over(2, "z", "晚了", "tiger").reason, "out", "出局的座位不能接管")
	_check([["take_over", 1], ["to_bot", 0], ["leave", 0], ["rejoin", 1]].all(func(x): return heard.any(func(h): return h[0] == x[1] and h[1] == x[0])), "都告诉 on_op")


func _test_pause_finish() -> void:
	var run := _game(1, 6)
	_pass(run, 10)
	run.pause()
	_same([_pass(run, 100), run.time, run.act(0, "refresh").reason, run.pause().reason], [[], 10.0, "paused", "same"], "暂停：时间停住、不能操作")
	run.unpause()
	_pass(run, 2)
	_same(run.time, 12.0, "继续：停着的不算")
	_same(run.finish().reason, "humans", "还有真人活着不能提前结束")
	_set_life(run, {0: 1})
	run.leave(0)
	var early := VersusRun.from_dict(_json(run.snapshot), _seconds)
	early.begin()
	early.advance(0)
	early.rejoin(0)
	_same(early.finish().reason, "humans", "回来了又不能提前结束")
	early.leave(0)
	_same([early.finish().reason, early.phase], ["", VersusRun.OVER], "活着的只有人机和掉线的真人：可以提前结束")
	_goto(run, 2, VersusRun.BUILD)
	_check(not run.seats[0].alive, "没人操作的场上是空的，输了出局")
	_same(run.view_for("p1").seats[0].life, run.seats[0].life, "出局的人的公开信息里生命可以是负数")
	_check(run.seats[0].life < 0, "出局时的生命是负的")
	var out := run.finish()
	_same([out.reason, run.phase, out.events[-1].type, run.seats.any(func(s): return s.rank == 0)], ["", VersusRun.OVER, "over", false], "只剩人机：直接算完")


# ---- 存读、看到的 ----

func _test_save() -> void:
	var old := VersusSave.path
	VersusSave.path = TestFiles.path("versus.json")
	VersusSave.clear()
	_same([VersusSave.check(), VersusSave.load_run(_seconds)], ["none", null], "没有存档")
	var run := _raw(2)
	run.persist = true
	run.begin()
	run.advance(0)
	_goto(run, 5, VersusRun.AUCTION)
	_same(VersusSave.check(), "", "回合开始时存了")
	var copy := VersusSave.load_run(_seconds)
	_check(_json(copy.to_dict()) == _json(run.snapshot), "读回来再写一样")
	_check(copy.seats.all(func(s): return is_same(s.state.pool, copy.pool)), "读回来所有座位指着同一个牌库")
	_same(JSON.parse_string(FileAccess.get_file_as_string(VersusSave.path)).run.seats.filter(func(s): return s.state.has("pool")), [], "牌库只写一份")
	_same([copy.phase, copy.seats.map(func(s): return s.online)], [VersusRun.START, [false, false, true, true, true, true, true, true]], "停在回合开头，真人先当作掉线")
	run.leave(1)
	run.take_over(1, "x", "新人", "soldier")
	_same(VersusSave.load_run(_seconds).seats[1].name, "新人", "回合中间换了人：存档里跟着改")
	copy.rejoin(0)
	copy.rejoin(1)
	copy.begin()
	copy.advance(0)
	_same([copy.phase, copy.turn, copy.auction.cards.map(func(c): return c.card)], [VersusRun.AUCTION, 5, run.auction.cards.map(func(c): return c.card)], "接着从拍卖走，摆出来的一样，回合开始的事不再做")
	copy.persist = false
	for turn in [6, 7]:
		_goto(run, turn, VersusRun.BUILD)
		_goto(copy, turn, VersusRun.BUILD)
		var a := run.snapshot.duplicate()
		var b := copy.snapshot.duplicate()
		a.erase("people")
		b.erase("people")
		_check(_json(a) == _json(b), "接着打到第 %d 回合和不存读的一样" % turn)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VersusSave.path))
	for bad in [["newer", {"version": 99}], ["old", {"version": 0.5}], ["newer", {"state_version": 99}], ["old", {"state_version": 1}], ["rules", {"battle_version": 1}]]:
		JsonIO.write(VersusSave.path, JSON.stringify(data.merged(bad[1], true)).to_utf8_buffer())
		DirAccess.remove_absolute(VersusSave.path + ".bak")
		_same(VersusSave.check(), bad[0] if bad[1].get("version") != 0.5 else "broken", "读不了的存档 %s" % [bad])
	data.run.seats[0].state.hand = [{"card": "nobody", "tags": []}]
	JsonIO.write(VersusSave.path, JSON.stringify(data).to_utf8_buffer())
	_same(VersusSave.check(), "old", "有认不得的卡")
	run.persist = true
	for seat in run.seats:
		if seat.index:
			_set_life(run, {seat.index: 1})
	for i in range(1, 8):
		_units(run, i, 0)
	run.paused = false
	while run.phase != VersusRun.OVER:
		_end_phase(run)
	_check(not VersusSave.exists(), "打完了删掉")
	VersusSave.path = old


## 字典、数组里有没有某个值（字符串逐个比）
func _mentions(data: Variant, text: String) -> bool:
	if data is Dictionary:
		return data.keys().any(func(k): return str(k) == text or _mentions(data[k], text))
	if data is Array:
		return data.any(func(v): return _mentions(v, text))
	return data is String and data == text


func _test_view() -> void:
	var run := _game(8, 8, 7)
	_jump(run, 3)
	var state := run.seats[0].state
	run.seats[1].state.gain("panda_hero")
	run.seats[1].state.gold = 33
	_units(run, 1, 2)
	var view := run.view_for("p0")
	_same([view.turn, view.phase, view.elapsed, view.total, view.me, view.seat], [3, "build", 0.0, 60.0, 0, 0], "阶段和时间")
	_same([view.state.gold, view.state.shop, view.state.hand], [state.gold, state.shop, state.hand], "自己的状态")
	var other: Dictionary = view.seats[1]
	_same(other.keys(), ["life", "level", "gold", "hand", "streak", "talents", "lineup", "name", "avatar", "bot", "online", "ready", "alive", "rank", "out_turn"], "公开信息有哪些")
	_same([other.name, other.gold, other.hand, other.lineup.size(), other.life], ["玩家1", 33, 1, 2, 100], "别人的公开信息")
	_check(not _mentions(view.seats, "panda_hero"), "看不到别人手牌里是什么")
	var hidden := []
	for key in ["pool", "rng", "seed", "talent_pool", "talent_order", "who", "p1", "history"]:
		if _mentions(view, key):
			hidden.append(key)
	_same(hidden, [], "不该看到的（牌库、随机数、种子、以后的品质、别人的编号）")
	var slots: Array = view.state.pending_talents[0].slots
	_same([slots.map(func(s): return s[0]), slots.map(func(s): return s.slice(1))], [state.talent_offer().slots.map(func(s): return s[0]), [[""], [""], [""]]], "盖着的天赋只知道有")
	_check(state.talent_offer().slots[0][1] != "", "原来的状态没被改")
	_same(view.pairing, run.history[-1], "这一回合的配对")
	_same(bytes_to_var(var_to_bytes(view)), view, "能直接编码")
	run.act(1, "choose_talent", [0])
	_same(run.view_for("p0").seats[1].talents.map(func(t): return t.id)[0], run.seats[1].state.talents[0].id, "选了的天赋别人马上看到")
	# 战斗：凭它就能重摆；生命在那一场结束的时刻变
	_pair(run, [[0, 1], [2, 3], [4, 5], [6, 7]])
	_units(run, 0, 0)
	for i in range(2, 8):
		_units(run, i, 0)
	lengths = {2: 12.0}
	length = 20.0
	_goto(run, 3, VersusRun.BATTLE)
	view = run.view_for("p0")
	_same([view.fights.size(), view.fights[0].ends, view.fights[1].ends, view.total], [4, 12.0, 20.0, 23.0], "每场什么时候演完，阶段多停 3 秒")
	_same(BattleSim.simulate(view.fights[0].lineups[0], view.fights[0].lineups[1]).winner, 2, "凭阵容能算出同样的结果")
	_same([view.seats[0].life, view.fights[0].losses, view.fights[0].result], [100, [7, 0], "loss"], "还没演完，生命没变")
	_pass(run, 13)
	view = run.view_for("p0")
	_same([view.seats[0].life, view.seats[2].life, view.order[0], view.order[-1]], [93, 100, 1, 0], "演完的那一场扣了，没演完的没扣")
	_pass(run, 10)
	view = run.view_for("p0")
	# 0：93（第 12 秒）；2–7 平局：95（第 20 秒）；1：100
	_same([_lives(run), view.order], [[93, 100, 95, 95, 95, 95, 95, 95], [1, 2, 3, 4, 5, 6, 7, 0]], "玩家列表的先后")
	run.seats[4].life_since = [3, 25.0]
	_same(run.view_for("p0").order, [1, 4, 2, 3, 5, 6, 7, 0], "生命一样的后变成的在前")
	# 拍卖
	run = _auction()
	run.act(3, "bid", [2, 0])
	view = run.view_for("p0")
	_same([view.auction.size(), view.auction[2]], [8, {"card": run.auction.cards[2].card, "leader": 3, "price": 0, "random": false, "ends": 20.0}], "拍卖进行到哪")
	_same(_raw().view_for("p0").pairing, {}, "还没开始也能看")


func _test_view_spectator() -> void:
	var run := _game(3)
	run.seats[1].state.gold = 20
	_pass(run, 26)
	run.act(1, "refresh")
	var view := run.view_for("nobody", 1)
	_same([view.me, view.seat, view.state.shop, view.seats[1].gold], [-1, 1, run.seats[1].state.shop, 18], "观战：那个座位的第一视角，不冻结")
	_same([run.view_for("nobody").seat, run.view_for("", 99).seat, run.view_for("p0", 1).seat], [0, 0, 0], "没给看第一个活着的；坐着的只能看自己")
	run.seats[0].alive = false
	view = run.view_for("p0", 2)
	_same([view.me, view.seat], [-1, 2], "出局的变成观战")
	_same(run.view_for("p0", 0).seat, 1, "看的座位出局了换成活着的")


# ---- 完整的两局 ----

func _test_full_games() -> void:
	for players in [8, 6]:
		var run := VersusRun.new(RunConfig.for_versus(11, players), Versus.fake_seconds)
		run.begin()
		run.advance(0)
		var copy: VersusRun
		while run.phase != VersusRun.OVER and run.turn < 60:
			var turn := run.turn
			if turn == 6 and copy == null:
				copy = VersusRun.from_dict(_json(run.snapshot), Versus.fake_seconds)
				copy.begin()
				copy.advance(0)
			while run.turn == turn and run.phase != VersusRun.OVER:
				if Versus.step(run):
					_count(run, "%d 人" % players)
			while copy and copy.turn == turn and copy.phase != VersusRun.OVER:
				Versus.step(copy)
			if copy and _json(copy.snapshot) != _json(run.snapshot):
				_check(false, "%d 人第 %d 回合之后：存读接着打的不一样" % [players, turn])
				break
		var ranks := run.standings().map(func(s): return s.rank)
		_check(run.phase == VersusRun.OVER and ranks[0] == 1 and not 0 in ranks, "%d 人打得完，名次齐全 %s" % [players, ranks])
		_check(copy.phase == VersusRun.OVER and copy.standings().map(func(s): return [s.index, s.rank, s.life]) == run.standings().map(func(s): return [s.index, s.rank, s.life]),
			"%d 人：存读之后名次一样" % players)
