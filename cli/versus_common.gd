## 多人的几个命令（versus_demo、versus_stats、versus_record、versus-lan）和测试共用的（preload 进来用，不是一个命令）：假的战斗时长、全桌的牌一张不多一张不少、读回记录重演核对、
## 替一个客户端出操作（Hand）

## 假的时长：1 倍速下一个事件平均多少秒（战斗场景的测量模式量过人机打的 15 局、约 970 场：各个回合段都在 0.79–0.84，只求大致对）
const SECONDS_PER_EVENT := 0.82


## 一场回放 1 倍速大约多少秒：按事件数算，不碰战斗场景
static func fake_seconds(sim: Dictionary) -> float:
	return sim.events.size() * SECONDS_PER_EVENT


## 走到下一件到点的事（换阶段、冻结、人机的一步）刚过，返回发生了什么；多走一点点是免得小数的误差停在前面
static func step(run: VersusRun) -> Array:
	return run.advance(maxf(run._outside, 0.0) + maxf(run.next_at() - run.time, 0.0) + 1e-6)


## 全桌的牌对不对："" 是对，否则写哪一种多了少了。牌库（可以是负数）+ 这一局移除的 + 拍卖台上还没发的 + 每个座位的商店、手牌、
## 场上（连同装备）、待选的牌 = 开局的总数；觉醒的按 3 张，衍生卡、效果牌不算
static func count_problem(run: VersusRun) -> String:
	var count := run.pool.counts.duplicate()
	for id in run.pool.removed:
		count[id] = count.get(id, 0) + run.pool.removed[id]
	var ids := []
	if run.auction and run.phase == VersusRun.AUCTION:
		ids.append_array(run.auction.cards.map(func(c): return c.card))
	for seat in run.seats:
		ids.append_array(seat.state.shop)
		for item in seat.state.hand + seat.state.lineup_slots:
			ids.append_array([item.get("card", ""), RunState.equip_id(item)])
		for offer in seat.state.pending_cards:
			ids.append_array(offer.cards)
	for id in ids:
		if CardDB.has(id) and not CardDB.is_derived(id):
			var base := CardDB.base_id(id)
			count[base] = count.get(base, 0) + (RunState.AWAKENED_COPIES if CardDB.is_awakened(id) else 1)
	var full := run.config.full_pool()
	for id in count.keys() + full.keys():
		if count.get(id, 0) != full.get(id, 0):
			return "第 %d 回合 %s：%s 一共 %d 张，应为 %d" % [run.turn, run.phase, id, count.get(id, 0), full.get(id, 0)]
	return ""


## 从文件读回一份对局记录、重演核对：[对不对, 说明的一句]
static func check_record(path: String) -> Array:
	var record := VersusRecord.read(path)
	if record.is_empty():
		return [false, "对局记录：读不了 %s" % path]
	var size := FileAccess.get_file_as_bytes(path).size() / 1024.0
	var started := Time.get_ticks_msec()
	var result := VersusRecord.replay(record)
	if not result.ok:
		return [false, "对局记录：%.0f KB，重演%s" % [size, replay_problem(record, result)]]
	return [true, "对局记录：%.0f KB，重演 %d 个回合、%d 场战斗都对上了（%.1f 秒）" % [size, result.rounds, result.fights, (Time.get_ticks_msec() - started) / 1000.0]]


## 名次表上的几样写成一句：等级、天赋几条、总金币、阵容总价值、战绩（info 同 VersusView 的 seats、记录的文件头）
static func final_line(info: Dictionary) -> String:
	return "%d 级  天赋 %s  总金币 %d  阵容值 %d  %d 胜 %d 负 %d 平" % [info.level, "、".join(info.talents) if info.talents else "—", info.earned, info.value,
		info.tally.win, info.tally.loss, info.tally.draw]


## 重演（VersusRecord.replay）哪里对不上
static func replay_problem(record: Dictionary, result: Dictionary) -> String:
	var who := "，%d 号座位（%s）" % [result.seat + 1, record.header.seats[result.seat].name] if result.seat >= 0 else ""
	return "第 %d 回合%s对不上：%s" % [result.turn, who, result.reason]


## 按人机的打法（RunBot）替一个客户端出操作，走的是真人的那条路：先预演、要等房主的等结果。每隔 pace 秒 step 一次做一步
class Hand:
	var client: VersusClient
	var pace := 0.7
	## 怎么做一步：do.call(操作, 参数) -> 原因（"" 是做成了，或者在等房主）；不给就是 client.act
	var do := Callable()
	var _bot: RunBot
	var _turn := 0
	var _next := 0.0

	func _init(client_: VersusClient, do_ := Callable()) -> void:
		client = client_
		do = do_

	## 做到点的一步；没到点、没有可做的、还在等房主时返回假
	func step(now: float) -> bool:
		var v := client.view()
		if not client.inside or v.is_empty() or v.me < 0 or now < _next or client._pending.any(func(req): return req.after.is_empty() or req.stale):
			return false
		_next = now + pace
		if v.phase == VersusRun.AUCTION:
			if v.auction.any(func(a): return a.leader == v.me):
				return false
			var shown: Array = v.auction.map(func(a): return {"card": a.card, "price": 0 if a.leader < 0 else a.price + 1, "open": client.seconds() < a.ends})
			var bid := RunBot.new(client.state).pick_bid(shown)
			if bid:
				_do("bid", bid)
			return not bid.is_empty()
		if v.phase != VersusRun.BUILD:
			return false
		if _bot == null or _turn != v.turn:
			_bot = RunBot.new(client.state)
			_turn = v.turn
			_bot.entry = _do
			_bot.begin(true)
		_bot.state = client.state
		if not _bot.next():
			if v.frozen or v.seats[v.me].ready:
				return false
			_do("ready", [true])
		return true

	func _do(op: String, args: Array) -> RunState.Outcome:
		var why: String = do.call(op, args) if do.is_valid() else client.act(op, args).reason
		return RunState.Outcome.new("" if why == VersusClient.WAIT else why)
