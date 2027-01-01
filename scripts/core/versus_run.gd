class_name VersusRun
extends RefCounted
## 多人的一局（规则见 docs/design/versus.md 第 2 节）：座位、共用的牌库、阶段和它的截止时间、配对、拍卖、结算、名次、存和读。
## 和 AdventureRun 并列；每个座位备战那一半是一个 RunState（牌库指着同一个）。纯逻辑，不依赖场景和网络。
##
## 入口：座位的操作只有 act(座位, 操作名, 参数)，能做的都在 OPS 里（按现在的阶段查，再查参数的样子：请求是别的机器发来的）；
## 座位换人、掉线、暂停这些是另外几个函数，谁能做由外面（房主那层）管。做不了时什么都不改，Outcome 带原因。
## 时间由外面喂：advance(现在的秒数)，到点了自己换阶段；做操作之前先 advance 到现在。advance、begin、finish 返回这中间发生了什么。
## 一场回放多久由外面给：seconds(BattleSim 的结果) → 1 倍速的秒数。
##
## 一个回合：回合开始（按座位号：发钱、商店、天赋；定配对）→ 存一次 → 拍卖（有的回合）→ 备战 → 战斗 → 结算。
##
## 人机（RunBot）走和真人一样的 act，按规则的 pace 隔一会儿做一步（每个座位的 bot_at 是下一步的时刻）：备战时一步一步做，每一步按那一刻的状态
## 现想，做完了点准备，到最后几秒还没做完的一次做完；拍卖时过一会儿才出价，被顶掉了再隔一会儿出。间隔是随机的，但由种子、座位、回合定，
## 同一个种子、真人在同样的时刻做同样的操作，结果一样。
##
## 每做成一个操作调一次 on_op(座位, 操作名, 参数, 发生了什么, 是不是自动的)：OPS 里的、到点替人选的（choose_talent、choose_card，自动）、
## 拍卖分的（auction_award [第几张, 付了多少]，自动）、座位和流程的（take_over、to_bot、leave、rejoin、pause、unpause、finish；没有座位的是 -1）。
## 走到一个回合的几个地方时调一次 on_point(哪里)：round 回合开始的事做完、存过了，battle 阵容锁定、每一场算出来了，settle 结算、名次都定了
## （还没进下一回合；这一局结束时 phase 已经是 OVER）。对局记录（VersusRecord）接这两个。
##
## 重演（by_hand，VersusRecord.replay）：人机自己不动，也不喂时间，操作照记录里的做，skip 直接换到下一个阶段。
##
## 原因（除了 RunState 的那些）：late 这个阶段不能做（过了，或者还没到）；paused 暂停了；out 这个座位出局了；over 这一局结束了；
## unknown 没有这个操作；invalid 参数不对；frozen 最后几秒里准备不能再变；taken 座位有人（在线的真人）；humans 还有在座的真人活着，不能提前结束；pending_talent、pending_cards 还有没选的，不能准备；
## 拍卖的：closed 这张牌定下来了、leading 已经领先着一张、price 价不对（已经变了）、no_gold。
##
## 发生了什么（advance、begin、finish 返回的）：
## - round {turn}：进入一个回合；round_start {seat, events}：这个座位回合开始的事（RunState 的那些）；pairing {pairs, mirror}
## - phase {phase, seconds}：换了阶段，这个阶段多少秒
## - auto {seat, op, args, events}：到点替人选的
## - award {seat, index, card, price, events}：拍卖拿到一张牌
## - settle {seat, result, loss, life, streak, gold, events}：一个座位的结算（life 可以是负数，gold 是赢一场和连胜连败给的）
## - out {seat, rank}：出局；over：这一局结束

## bots 的一种：新策略的人机
const NEW_BOTS := "new"
## 阶段：START 还没开始（新的一局，或者读回来还没接着走）
const START := "start"
const AUCTION := "auction"
const RESULT := "auction_result"
const BUILD := "build"
const BATTLE := "battle"
const OVER := "over"

## 座位能做的操作：哪个阶段，各个参数的样子（_fits；带 ? 的可以不给）
const OPS := {
	"refresh": [BUILD],
	"set_locked": [BUILD, "bool"],
	"buy": [BUILD, "int"],
	"buy_level": [BUILD],
	"sell": [BUILD, "own"],
	"drop": [BUILD, "from", "to", "bool?"],
	"insert": [BUILD, "source", "int"],
	"split": [BUILD, "int"],
	"unequip": [BUILD, "int"],
	"sort_hand": [BUILD],
	"use": [BUILD, "int", "own?"],
	"choose_card": [BUILD, "int", "to?"],
	"discard_talent": [BUILD, "int"],
	"choose_talent": [BUILD, "int"],
	"ready": [BUILD, "bool"],
	"bid": [AUCTION, "int", "int"],
}
## 参数是一个位置 [区域, 下标] 时，区域可以是哪些；own 还可以是角色身上的装备（[区域, 下标, EQUIP]）
const ZONES := {
	"own": [RunState.HAND, RunState.LINEUP],
	"to": [RunState.HAND, RunState.LINEUP],
	"from": [RunState.HAND, RunState.LINEUP, RunState.SHOP],
	"source": [RunState.HAND, RunState.LINEUP, RunState.SHOP, RunState.PENDING],
}


## 一个座位
class Seat:
	var index: int
	## 谁在打：真人的编号；人机是 ""
	var who := ""
	var name := ""
	var avatar := ""
	## 真人连着没有（人机一直是真）
	var online := true
	## 掉线之后，"都准备了就提前开战"等他到什么时候（这一局的钟，_awaited）；不用存：读回来的真人早就掉线了
	var away_until := -INF
	var ready := false
	var state: RunState
	var alive := true
	## 生命，出局时可以是负数（排名用；RunState 的不低于 0）
	var life := 0
	## 生命什么时候变成这个数的：[回合, 那一场在战斗阶段的第几秒结束]（玩家列表的排序、名次用）
	var life_since := [0, 0.0]
	## 连胜是正数，连败是负数
	var streak := 0
	## 打过的每一回合 {turn, foe: 对手的座位, mirror: 打的是不是他的镜像, result}（结算时记；这一局的概况用）
	var results := []
	## 这一局从各处拿到的金币的总数，卖牌、取回存进天赋的本金不算（RunState.take_back）
	var earned := 0
	## 名次，还没定是 0
	var rank := 0
	var out_turn := 0
	## 最近一场的阵容（BattleSim 的格式）
	var lineup := []
	## 人机代打时原来是谁 {who, name, avatar}：他回来、这里还是人机，就还给他（VersusHost）；一开始就是人机、换了别的真人是空的
	var was := {}
	## 人机：这一回合备战的机器人（做完了、不在备战是 null）、下一步什么时候做（没有是 INF）、间隔的随机数（_start_bot 重新播种，不用存）
	var bot: RefCounted
	var bot_at := INF
	var pace := RandomNumberGenerator.new()

	## 到现在几胜、几负、几平（被抄的那一场本来就不在 results 里）
	func tally() -> Dictionary:
		var count := {"win": 0, "loss": 0, "draw": 0}
		for entry in results:
			count[entry.result] += 1
		return count

	func is_bot() -> bool:
		return who == ""

	## 在座的真人（掉线的不算）
	func manned() -> bool:
		return who != "" and online


var config: RunConfig
## 规则（config.versus）
var rules: Dictionary
var pool: CardPool
var seats: Array[Seat] = []
var turn := 0
var phase := START
## 这一局的钟（秒）：暂停时不走
var time := 0.0
## 这个阶段从什么时候开始、什么时候结束
var phase_start := 0.0
var deadline := 0.0
var paused := false
## 备战的最后几秒：每个座位那一刻的公开信息（VersusView.public_info）；没冻结是空的
var frozen: Array = []
## 每回合的配对（VersusPairing 的一种配法），最后一项是这一回合的
var history: Array = []
## 这一回合的拍卖，不在拍卖和看结果时是 null
var auction: VersusAuction
## 战斗阶段的每一场：{a, b: 两个座位, mirror: b 是镜像, lineups: [a 的, b 的], sim, result: a 的结果, losses: [a, b 各扣几点生命],
## ends: 战斗阶段的第几秒演完（到毫秒）}；不在战斗阶段是空的
var fights: Array = []
## 配对、分剩下的牌、到点替人选用的随机数（牌库、每个座位的在它们自己里面）
var rng := RandomNumberGenerator.new()
## 一场的结果 → 回放 1 倍速多少秒
var seconds: Callable
var on_op := Callable()
var on_point := Callable()
## 一个座位用哪个人机：brain.call(这一局, 座位) → 一个人机；没给、返回 null 的是 RunBot。每个备战、每次出价现要一个新的。
## 人机要有 entry、begin(true)、next()、pick_bid（同 RunBot）。另有 pause(间隔的随机数) 的自己管时间：它返回做完上一步（或者刚开始）到下一步
## 隔几秒，不用 pace 的；到最后几秒还没做完的就不做了，不替它一次做完
var brain := Callable()
## 这一局的人机是哪一种：""（RunBot），NEW_BOTS 是新策略（VersusBot，性格由种子和座位定）。开局前定，一局不变，跟着存档、对局记录走；
## 中途换成人机的座位也是它。给了 brain 时听 brain 的
var bots := ""
## 重演：人机的步子也由外面照记录给
var by_hand := false
## 回合开始时要不要写存档文件（VersusSave）
var persist := false
## 最近一次存的（to_dict）：这一回合开始的事做完之后
var snapshot := {}

var _outside := -1.0
var _log: Array = []
var _auto := false
## 正在替没做完的人机一次做完（_freeze）
var _closing := false


## people：每个座位是谁 [{who, name, avatar}, …]，不够的、who 是 "" 又没名字的用人机补（名字是显示用的文字）
func _init(run_config: RunConfig, battle_seconds: Callable, people: Array = []) -> void:
	config = run_config
	rules = config.versus
	seconds = battle_seconds
	rng.seed = hash([config.rng_seed, "versus"])
	if config.talent_order.is_empty():
		config.talent_order = _draw_order()
	pool = CardPool.new(config.full_pool(), hash([config.rng_seed, "pool"]))
	for i in config.players:
		var seat := Seat.new()
		seat.index = i
		seat.life = rules.life
		seat.state = _wire(RunState.new(config, i, pool), i)
		seat.earned = seat.state.gold
		seat.state.max_life = rules.life
		seat.state.life = rules.life
		seats.append(seat)
	for i in config.players:
		var person: Dictionary = people[i] if i < people.size() else {}
		if person.get("who", "") == "" and person.get("name", "") == "":
			person = _bot_person()
		_sit(seats[i], person)


## 开始（新的一局进第 1 回合；读回来的接着从这一回合的拍卖或备战走）
func begin() -> Array:
	if phase == START:
		if turn == 0:
			_begin_round()
		else:
			_open_round()
	return _take_log()


## 外面的钟走到 now（秒）：到点的阶段按各自的时刻换，不管隔多久喂一次，结果都一样
func advance(now: float) -> Array:
	var gap := 0.0 if _outside < 0 else maxf(now - _outside, 0.0)
	_outside = now
	if not paused and not phase in [START, OVER]:
		_run_to(time + gap)
	return _take_log()


## 重演用：不看钟，直接换到下一个阶段（到点收尾的事照做）
func skip() -> void:
	_next_phase()
	_log = []


## 下一件到点的事在这一局的钟的什么时候（换阶段、冻结、不再等刚掉线的人、人机的下一步）；不走的时候是 INF
func next_at() -> float:
	if phase in [START, OVER]:
		return INF
	var bot := _next_bot()
	return minf(minf(_phase_at(), _away_at()), bot.bot_at if bot else INF)


# ---- 查询 ----

func alive() -> Array:
	return seats.filter(func(s): return s.alive)


## 某个人（who）能看到的全部；不坐着活着的座位的人看第 watching 个座位的第一视角（VersusView）
func view_for(who: String, watching := -1) -> Dictionary:
	return VersusView.view_for(self, who, watching)


## 第 t 回合的备战多少秒
func build_seconds(t: int) -> float:
	var steps: Array = rules.build.seconds
	return float(steps[mini((t - 1) / int(rules.build.every), steps.size() - 1)] + (rules.build.talent if t in rules.talent_turns else 0))


## 第 t 回合拍什么 {turn, type, star}，不拍卖是 {}
func auction_at(t: int) -> Dictionary:
	for entry in rules.auctions:
		if entry.turn == t:
			return entry
	return {}


## 连胜（正）、连败（负）这么多场时另给的金币
func streak_gold(streak: int) -> int:
	if streak == 0:
		return 0
	var table: Array = rules.win_streak if streak > 0 else rules.loss_streak
	return table[mini(absi(streak), table.size()) - 1]


## 第 t 回合没赢扣几点生命：输了另加对方活下来的 enemies 个，平局不加
func damage(t: int, enemies := 0) -> int:
	return t * int(rules.damage.turn) + int(rules.damage.base) + enemies * int(rules.damage.unit)


## 一套阵容（BattleSim 的格式）值多少金币：角色和装备的原价（星级）加起来，觉醒的按三张原卡
static func lineup_value(lineup: Array) -> int:
	var total := 0
	for unit in lineup:
		for id in unit.slice(0, 2):
			if id != "":
				total += CardDB.card(id).star * (RunState.AWAKENED_COPIES if CardDB.is_awakened(id) else 1)
	return total


## 名次表：按名次，还没定的（没打完）在前面，按生命
func standings() -> Array:
	var list := seats.duplicate()
	list.sort_custom(func(a, b): return [a.rank, -a.life, a.index] < [b.rank, -b.life, b.index])
	return list


# ---- 座位的操作 ----

## 能不能做（阶段、座位、参数的样子；操作自己的条件由操作自己查）
func can_act(i: int, op: String, args: Array = []) -> String:
	if phase == OVER:
		return "over"
	if not OPS.has(op):
		return "unknown"
	if i < 0 or i >= seats.size():
		return "invalid"
	if not seats[i].alive:
		return "out"
	if paused:
		return "paused"
	if phase != OPS[op][0]:
		return "late"
	return "" if args_ok(OPS[op].slice(1), args) else "invalid"


func act(i: int, op: String, args: Array = []) -> RunState.Outcome:
	var why := can_act(i, op, args)
	if why:
		return RunState.Outcome.new(why)
	match op:
		"ready":
			return _set_ready(seats[i], args[0])
		"bid":
			return _bid(seats[i], args[0], args[1])
	return seats[i].state.callv(op, args.duplicate(true))  # 做成之后 RunState 自己调 _player_op


## 准备、取消：有天赋、待选的牌没选完时不行（原因同 RunState.waiting），最后几秒里不再变；都准备了就跳到最后几秒
func _set_ready(seat: Seat, on: bool) -> RunState.Outcome:
	if frozen:
		return RunState.Outcome.new("frozen")
	if on and seat.state.waiting():
		return RunState.Outcome.new(seat.state.waiting())
	if seat.ready == on:
		return RunState.Outcome.new("same")
	seat.ready = on
	var out := _tell(seat.index, "ready", [on], [{"type": "ready", "ready": on}])
	_check_ready()
	return out


func _bid(seat: Seat, i: int, price: int) -> RunState.Outcome:
	var why := auction.can_bid(seat.index, i, price, seat.state.gold, time)
	if why:
		return RunState.Outcome.new(why)
	var beaten := auction.bid(seat.index, i, price, time)
	if beaten >= 0 and seats[beaten].is_bot():
		seats[beaten].bot_at = time + _wait(seats[beaten], rules.pace.rebid)
	if auction.settled(alive().map(func(s): return s.index)):
		auction.close(time)
	deadline = auction.ends()
	return _tell(seat.index, "bid", [i, price], [{"type": "bid", "index": i, "price": price, "beaten": beaten}])


# ---- 座位换人、暂停（谁能做由外面管）----

## 真人坐进人机的、掉线的座位，接着现在的状态打
func take_over(i: int, who: String, name: String, avatar: String) -> RunState.Outcome:
	var why := _can_change(i)
	if why == "" and not seats[i].is_bot() and seats[i].online:
		why = "taken"
	if why == "" and (who == "" or name == ""):
		why = "invalid"
	if why:
		return RunState.Outcome.new(why)
	_sit(seats[i], {"who": who, "name": name, "avatar": avatar})
	return _people_changed(i, "take_over", [who, name, avatar])


## 掉线的座位换成人机：这一个阶段就开始替他打（最后几秒里换的一次做完），记着原来是谁
func to_bot(i: int) -> RunState.Outcome:
	var why := _can_change(i)
	if why == "" and (seats[i].is_bot() or seats[i].online):
		why = "taken"
	if why:
		return RunState.Outcome.new(why)
	var was := {"who": seats[i].who, "name": seats[i].name, "avatar": seats[i].avatar}
	_sit(seats[i], _bot_person().merged({"was": was}))
	_start_bot(seats[i])
	return _people_changed(i, "to_bot", [])


## 掉线、退出房间：座位留着，没人操作
func leave(i: int) -> RunState.Outcome:
	return _set_online(i, "leave", false)


## 掉线的人回来
func rejoin(i: int) -> RunState.Outcome:
	return _set_online(i, "rejoin", true)


func pause() -> RunState.Outcome:
	return _set_paused("pause", true)


func unpause() -> RunState.Outcome:
	return _set_paused("unpause", false)


## 提前结束：没有活着的在座真人时（只剩人机、掉线的真人），剩下的回合直接算完，规则照走，只是钟直接往前拨
func can_finish() -> String:
	if phase == OVER:
		return "over"
	if phase == START:
		return "late"
	return "humans" if alive().any(func(s): return s.manned()) else ""


func finish() -> RunState.Outcome:
	var why := can_finish()
	if why:
		return RunState.Outcome.new(why)
	paused = false
	_tell(-1, "finish", [], [])
	_run_to(INF)
	return RunState.Outcome.new("", _take_log())


func _can_change(i: int) -> String:
	if phase == OVER:
		return "over"
	if i < 0 or i >= seats.size():
		return "invalid"
	return "" if seats[i].alive else "out"


## 出局的座位也记连着没有（名次表、观战的人还在不在由外面管，这里只是状态）
func _set_online(i: int, op: String, on: bool) -> RunState.Outcome:
	if i < 0 or i >= seats.size() or seats[i].is_bot():
		return RunState.Outcome.new("invalid")
	var seat := seats[i]
	if seat.online == on:
		return RunState.Outcome.new("same")
	seat.online = on
	seat.ready = false
	if not on:
		seat.away_until = time + float(rules.away)
	var out := _tell(i, op, [], [{"type": op}])
	_check_ready()
	return out


func _set_paused(op: String, on: bool) -> RunState.Outcome:
	if phase in [START, OVER]:
		return RunState.Outcome.new("late")
	if paused == on:
		return RunState.Outcome.new("same")
	paused = on
	return _tell(-1, op, [], [{"type": op}])


## 坐下的人变了：存档里只改"谁坐哪"那一段
func _people_changed(i: int, op: String, args: Array) -> RunState.Outcome:
	if snapshot:
		snapshot.people = _people()
		if persist:
			VersusSave.write(snapshot)
	return _tell(i, op, args, [{"type": op}])


func _sit(seat: Seat, person: Dictionary) -> void:
	seat.who = person.who
	seat.name = person.name
	seat.avatar = person.avatar
	seat.online = person.get("online", true)
	seat.was = person.get("was", {})
	seat.ready = false
	seat.bot = null
	seat.bot_at = INF


## 全部人机 [{who: "", name, avatar}]：名字在翻译表的 bot.<id>
static func bot_people(versus_rules: Dictionary) -> Array:
	return versus_rules.bots.map(func(b): return {"who": "", "name": String(TranslationServer.translate("bot." + b.id)), "avatar": b.avatar})


## 一个人机的名字和头像：表里第一个没人用的
func _bot_person() -> Dictionary:
	var used := seats.map(func(s): return s.name)
	var people := bot_people(rules)
	var free := people.filter(func(p): return not p.name in used)
	return free[0] if free else people[0]


func _people() -> Array:
	return seats.map(func(s):
		var person := {"who": s.who, "name": s.name, "avatar": s.avatar}
		if s.was:
			person.was = s.was.duplicate()
		return person)


# ---- 阶段 ----

## 走到这一局的钟的 target：路上到点的按各自的时刻一件一件做；同一刻先换阶段（冻结），再是不等刚掉线的人了，再按座位号
func _run_to(target: float) -> void:
	while phase != OVER:
		var at := next_at()
		if at > target:
			time = target
			return
		var waited := _away_at() <= at
		time = maxf(time, at)
		if _phase_at() > at:
			if waited:
				_check_ready()
			else:
				_bot_step(_next_bot())
		elif phase == BUILD and frozen.is_empty():
			_freeze()
		else:
			_next_phase()


## 这个阶段的下一个时刻：备战先是冻结，再是结束
func _phase_at() -> float:
	return deadline - float(rules.freeze) if phase == BUILD and frozen.is_empty() else deadline


func _next_phase() -> void:
	match phase:
		AUCTION:
			_award()
			_enter(RESULT, rules.auction.result)
		RESULT:
			auction = null
			_start_build()
		BUILD:
			_start_battle()
		BATTLE:
			_settle()


func _enter(to: String, length: float) -> void:
	phase = to
	phase_start = time
	deadline = time + length
	for seat in seats:
		seat.bot = null
		seat.bot_at = INF
	_log.append({"type": "phase", "phase": to, "seconds": length})


## 回合开始：按座位号从小到大，各自发钱、换商店、摆天赋（共用的牌库，先后有关系）；定配对；存一次
func _begin_round() -> void:
	turn += 1
	_log.append({"type": "round", "turn": turn})
	for seat in alive():
		var events: Array = seat.state.start_round().events
		if turn in rules.talent_turns:
			events.append_array(seat.state.offer_talents(rules.talent_turns.find(turn) + 1).events)
		_log.append({"type": "round_start", "seat": seat.index, "events": events})
	history.append(VersusPairing.pick(alive().map(func(s): return s.index), history, rules.recent, rng))
	snapshot = to_dict()
	if persist:
		VersusSave.write(snapshot)
	_reached("round")
	_open_round()


## 回合开始的事做完之后（读回来也从这里接着走）
func _open_round() -> void:
	_log.append({"type": "pairing"}.merged(history[-1].duplicate(true)))
	var info := auction_at(turn)
	if info.is_empty():
		_start_build()
		return
	auction = VersusAuction.new(VersusAuction.draw(pool, info.type, info.star, alive().size()), rules.auction, time)
	_enter(AUCTION, rules.auction.seconds)
	_start_bots()


func _start_build() -> void:
	frozen = []
	for seat in seats:
		seat.ready = false
	_enter(BUILD, build_seconds(turn))
	_start_bots()


## 最后几秒：没做完的人机按座位号一次做完、准备，再记下每个人的公开信息
func _freeze() -> void:
	_closing = true
	for seat in alive():
		if seat.bot:
			_finish_bot(seat)
	_closing = false
	frozen = seats.map(func(s): return VersusView.public_info(self, s))


## 刚掉线、还在等他回来的：算没准备（网络闪一下的人马上就回来，房主的网络断一下时所有人一起掉线）
func _awaited(seat: Seat) -> bool:
	return not seat.online and time < seat.away_until


## 备战里下一次有谁等够了、不再等他是什么时候，没有是 INF
func _away_at() -> float:
	var at := INF
	if phase == BUILD and frozen.is_empty():
		for seat in alive():
			if _awaited(seat):
				at = minf(at, seat.away_until)
	return at


## 活着的在座真人和人机都准备了（刚掉线的算没准备，掉线久了的不算；一个都没有时不跳）、剩下的时间多于最后几秒：跳到最后几秒
func _check_ready() -> void:
	if phase != BUILD or frozen or _closing:
		return
	var needed := alive().filter(func(s): return s.is_bot() or s.online or _awaited(s))
	if needed and needed.all(func(s): return s.ready):
		deadline = time + float(rules.freeze)
		_freeze()


# ---- 人机 ----

func _start_bots() -> void:
	for seat in alive():
		if seat.is_bot():
			_start_bot(seat)


## 人机在这个阶段开始动：备战过一会儿做第一步，拍卖过一会儿出价。间隔的随机数由种子、座位、回合、阶段定
func _start_bot(seat: Seat) -> void:
	if by_hand:
		return
	seat.pace.seed = hash([config.rng_seed, "bot", seat.index, turn, phase])
	match phase:
		AUCTION:
			if auction.leading(seat.index) < 0:
				seat.bot_at = time + _wait(seat, rules.pace.bid)
		BUILD:
			seat.bot = _new_bot(seat)
			seat.bot.entry = _bot_act.bind(seat.index)
			seat.bot.begin(true)
			seat.bot_at = time + (_pause(seat, rules.pace.start) if frozen.is_empty() else 0.0)


func _new_bot(seat: Seat) -> RefCounted:
	var bot: RefCounted = brain.call(self, seat.index) if brain.is_valid() else null
	if bot:
		return bot
	return VersusBot.new(self, seat.index, VersusBot.draw_traits(config.rng_seed, seat.index)) if bots == NEW_BOTS else RunBot.new(seat.state)


## 备战的人机隔多久做下一步：自己管时间的问它，别的按 pace 的 span
func _pause(seat: Seat, span: Array) -> float:
	return seat.bot.pause(seat.pace) if seat.bot.has_method("pause") else _wait(seat, span)


func _wait(seat: Seat, span: Array) -> float:
	return seat.pace.randf_range(span[0], span[1])


func _bot_act(op: String, args: Array, i: int) -> RunState.Outcome:
	return act(i, op, args)


## 最早要动的人机（一样早的座位号小的），没有是 null
func _next_bot() -> Seat:
	var first: Seat = null
	for seat in seats:
		if seat.bot_at < (first.bot_at if first else INF):
			first = seat
	return first


## 人机到点了：备战做一步，没有可做的了就准备；拍卖出一次价（不想出的以后也不会想：价只涨不跌，被顶掉时另外排）
func _bot_step(seat: Seat) -> void:
	seat.bot_at = INF
	if phase == AUCTION:
		_bot_bid(seat)
	elif frozen or not seat.bot.next():
		_finish_bot(seat)
	else:
		seat.bot_at = time + _pause(seat, rules.pace.step)


## 剩下的一次做完（自己管时间的不做了），准备
func _finish_bot(seat: Seat) -> void:
	while not seat.bot.has_method("pause") and seat.bot.next():
		pass
	seat.bot = null
	seat.bot_at = INF
	act(seat.index, "ready", [true])


func _bot_bid(seat: Seat) -> void:
	var shown := range(auction.cards.size()).map(func(i): return {"card": auction.cards[i].card, "price": auction.next_price(i),
		"open": time < auction.cards[i].ends})
	var bid: Array = _new_bot(seat).pick_bid(shown, hash([config.rng_seed, "taste", seat.index, turn]))
	if bid:
		act(seat.index, "bid", bid)


# ---- 战斗 ----

## 到点：替没选完的人选完，锁定阵容（全队的加成算在牌上，镜像也就带着），算出每一场和它在第几秒演完；最晚的那场演完再停几秒
func _start_battle() -> void:
	for seat in alive():
		_choose_rest(seat)
	for seat in alive():
		seat.lineup = seat.state.lineup()
	frozen = []
	fights = []
	for pair in history[-1].pairs:
		fights.append(_fight(seats[pair[0]], seats[pair[1]], false))
	if history[-1].mirror:
		fights.append(_fight(seats[history[-1].mirror[0]], seats[history[-1].mirror[1]], true))
	_enter(BATTLE, fights.map(func(f): return f.ends).max() + rules.battle.result)
	_reached("battle")


func _fight(a: Seat, b: Seat, mirror: bool) -> Dictionary:
	var sim := BattleSim.simulate(a.lineup, b.lineup)
	var losses := [0, 0]
	if sim.winner == 3:
		losses = [damage(turn), damage(turn)]
	elif sim.winner == 1:
		losses[1] = damage(turn, sim.p1.size())
	else:
		losses[0] = damage(turn, sim.p2.size())
	if mirror:
		losses[1] = 0
	return {"a": a.index, "b": b.index, "mirror": mirror, "lineups": [a.lineup, b.lineup], "sim": sim,
		"result": {1: "win", 2: "loss", 3: "draw"}[sim.winner], "losses": losses,
		"ends": snappedf(VersusClock.phase_at(seconds.call(sim)), 0.001)}


## 到点还没选的随机选：天赋（只在还有牌的位置里）→ 待选的牌 → 再有再选，直到没有
func _choose_rest(seat: Seat) -> void:
	_auto = true
	while seat.state.waiting():
		var talent := seat.state.talent_offer()
		if talent:
			var left := range(talent.slots.size()).filter(func(p): return not talent.slots[p].is_empty())
			seat.state.choose_talent(left[rng.randi_range(0, left.size() - 1)])
		else:
			seat.state.choose_card(rng.randi_range(0, seat.state.card_offer().cards.size() - 1))
	_auto = false


# ---- 拍卖 ----

## 拍卖结束：没领先的人把剩下的随机分掉；按座位号，领先的付钱，牌进手牌。摆出来时已经从牌库拿走了，所以先放回、再走平常的"拿到一张牌"
func _award() -> void:
	var left := range(auction.cards.size()).filter(func(i): return auction.cards[i].leader < 0)
	for seat in alive():
		var i := auction.leading(seat.index)
		if i < 0:
			if left.is_empty():
				continue
			i = left.pop_at(rng.randi_range(0, left.size() - 1))
			auction.cards[i].leader = seat.index
			auction.cards[i].random = true
		var card: Dictionary = auction.cards[i]
		var events := []
		if card.price > 0:
			events.append_array(seat.state.run_effects([{"do": "gold", "amount": -card.price}], "").events)
		pool.put(card.card)
		events.append_array(seat.state.gain(card.card).events)
		_log.append({"type": "award", "seat": seat.index, "index": i, "card": card.card, "price": card.price, "events": events})
		_auto = true
		_tell(seat.index, "auction_award", [i, card.price], events)
		_auto = false


# ---- 结算 ----

## 战斗全部结束：按座位号各自结算，确认出局、排名次，进下一回合或者结束。被抄的人在镜像那一场里什么都不结算
func _settle() -> void:
	var dead: Array[Seat] = []
	for seat in alive():
		_settle_seat(seat)
		if seat.life <= 0:
			dead.append(seat)
	fights = []
	for seat in dead:
		seat.alive = false
		seat.out_turn = turn
		seat.state.give_back()
	_rank(dead)
	var left := alive()
	if left.size() > 1:
		_reached("settle")
		_begin_round()
		return
	for seat in left:
		seat.rank = 1
	phase = OVER
	phase_start = time
	deadline = time
	_log.append({"type": "over"})
	if persist:
		VersusSave.clear()
	_reached("settle")


## 一个座位：财富和战斗结束时的天赋（RunState.after_battle）→ 扣生命 → 赢一场的金币、连胜连败的金币
func _settle_seat(seat: Seat) -> void:
	var fight: Dictionary = fight_of(seat.index)
	var side := 0 if fight.a == seat.index else 1
	var result: String = fight.result if side == 0 else {"win": "loss", "loss": "win", "draw": "draw"}[fight.result]
	var loss: int = fight.losses[side]
	seat.results.append({"turn": turn, "foe": fight.b if side == 0 else fight.a, "mirror": fight.mirror, "result": result})
	var events := seat.state.after_battle(result, int(fight.sim.wealth[side])).events
	seat.life = seat.state.life - loss  # 出局的可以是负数，RunState 的不低于 0
	events.append_array(seat.state.setback(loss, 0))
	if loss > 0:
		seat.life_since = [turn, fight.ends]
	match result:
		"win":
			seat.streak = maxi(seat.streak, 0) + 1
		"loss":
			seat.streak = mini(seat.streak, 0) - 1
		"draw":
			seat.streak = 0
	var gold := (int(rules.win_gold) if result == "win" else 0) + streak_gold(seat.streak)
	if gold:
		events.append_array(seat.state.run_effects([{"do": "gold", "amount": gold}], "").events)
	_log.append({"type": "settle", "seat": seat.index, "result": result, "loss": loss, "life": seat.life, "streak": seat.streak,
		"gold": gold, "events": events})


## 这一回合出局的排名次：生命低的差，一样的战斗结束得早的差，还一样就并列，后面的名次空出来
func _rank(dead: Array[Seat]) -> void:
	var key := func(s: Seat) -> Array: return [s.life, s.life_since[1]]
	dead.sort_custom(func(a, b): return key.call(b) < key.call(a))
	var first := alive().size() + 1
	for k in dead.size():
		var tied: bool = k > 0 and key.call(dead[k]) == key.call(dead[k - 1])
		dead[k].rank = dead[k - 1].rank if tied else first + k
		_log.append({"type": "out", "seat": dead[k].index, "rank": dead[k].rank})


## 座位自己的那一场（战斗阶段；别人打他的镜像不算）
func fight_of(i: int) -> Dictionary:
	for fight in fights:
		if fight.a == i or fight.b == i and not fight.mirror:
			return fight
	return {}


# ---- 存和读 ----

## 全部状态，可以直接写成 JSON：只在回合开始的事做完之后存（snapshot），所以不记阶段、拍卖和时间
func to_dict() -> Dictionary:
	return {
		"seed": str(config.rng_seed),
		"turn": turn,
		"bots": bots,
		"talent_order": config.talent_order.duplicate(),
		"pool": pool.to_dict(),
		"people": _people(),
		"seats": seats.map(func(s): return {"alive": s.alive, "life": s.life, "life_since": s.life_since.duplicate(), "streak": s.streak,
			"rank": s.rank, "out_turn": s.out_turn, "results": s.results.duplicate(true), "earned": s.earned, "lineup": s.lineup.duplicate(true), "state": RunStateCodec.to_dict(s.state, false)}),
		"history": history.duplicate(true),
		"rng": JsonIO.save_rng(rng),
	}


## 从 to_dict 的结果恢复（经过 JSON 的也行）：停在 START，begin 接着走这一回合。规则现读；真人都先当作掉线，回来了再 rejoin
static func from_dict(data: Dictionary, battle_seconds: Callable) -> VersusRun:
	var run_config := RunConfig.for_versus(str(data.seed).to_int(), data.seats.size())
	run_config.talent_order = JsonIO.ints(data.talent_order)
	var people: Array = data.people.map(func(p): return p.merged({"online": p.who == ""}))
	var run := VersusRun.new(run_config, battle_seconds, people)
	run.turn = int(data.turn)
	run.bots = data.get("bots", "")  # 以前存的没有
	run.pool = CardPool.from_dict(data.pool)
	for i in run.seats.size():
		var saved: Dictionary = JsonIO.ints(data.seats[i])
		var seat := run.seats[i]
		seat.alive = saved.alive
		seat.life = saved.life
		seat.life_since = [saved.life_since[0], float(saved.life_since[1])]
		seat.streak = saved.streak
		seat.rank = saved.rank
		seat.out_turn = saved.out_turn
		seat.results = saved.get("results", [])  # 以前存的没有
		seat.earned = saved.get("earned", 0)  # 同上
		seat.lineup = saved.lineup
		seat.state = run._wire(RunStateCodec.from_dict(data.seats[i].state, run_config, i, run.pool), i)
	run.history = JsonIO.ints(data.history)
	JsonIO.load_rng(run.rng, data.rng)
	run.snapshot = data.duplicate(true)
	return run


## 存档里认不得的 id（同 RunStateCodec.unknown），有就不能接着打
static func unknown(data: Dictionary) -> Array:
	var talents := RunConfig.for_versus(0).talents
	var found := []
	for seat in data.seats:
		found.append_array(RunStateCodec.unknown(seat.state.merged({"pool": data.pool}), talents, {}))
		for unit in seat.lineup:
			found.append_array(unit.slice(0, 2).filter(func(id): return id != "" and not CardDB.has(id)))
	return found


# ---- 内部 ----

func _wire(state: RunState, i: int) -> RunState:
	state.on_op = _player_op.bind(i)
	state.on_gold = _earn.bind(i)
	return state


## 座位的金币变多了（从哪来的都算，RunState.take_back 的不会来）
func _earn(more: int, i: int) -> void:
	seats[i].earned += more


## 座位的 RunState 做成了一个操作：退出准备（最后几秒里不变），告诉 on_op
func _player_op(op: String, args: Array, events: Array, i: int) -> void:
	if frozen.is_empty():
		seats[i].ready = false
	if _auto:
		_log.append({"type": "auto", "seat": i, "op": op, "args": args, "events": events})
	_tell(i, op, args, events)


func _tell(i: int, op: String, args: Array, events: Array) -> RunState.Outcome:
	if on_op.is_valid():
		on_op.call(i, op, args, events, _auto)
	return RunState.Outcome.new("", events)


func _reached(point: String) -> void:
	if on_point.is_valid():
		on_point.call(point)


func _take_log() -> Array:
	var log := _log
	_log = []
	return log


## 按表里的概率抽一种天赋品质的组合，全桌一样
func _draw_order() -> Array:
	var draw := RandomNumberGenerator.new()
	draw.seed = hash([config.rng_seed, "talent_order"])
	var x := draw.randf()
	for entry in rules.talent_orders:
		x -= entry.chance
		if x < 0:
			return entry.order.duplicate()
	return rules.talent_orders[-1].order.duplicate()


## 参数的样子对不对（房主的房间操作 VersusHost.ROOM_OPS 也用；那里另有 text：一段文字）
static func args_ok(kinds: Array, args: Array) -> bool:
	if args.size() > kinds.size():
		return false
	for k in kinds.size():
		var optional: bool = kinds[k].ends_with("?")
		if k >= args.size():
			if not optional:
				return false
		elif not _fits(args[k], kinds[k].trim_suffix("?")) and not (optional and args[k] is Array and args[k].is_empty()):
			return false
	return true


static func _fits(value: Variant, kind: String) -> bool:
	match kind:
		"int":
			return value is int
		"bool":
			return value is bool
		"text":
			return value is String
	if not value is Array or value.size() < 2 or not value[0] is String or not value[0] in ZONES[kind] or not value[1] is int:
		return false
	return value.size() == 2 or kind == "own" and value.size() == 3 and value[2] is String and value[2] == RunState.EQUIP
