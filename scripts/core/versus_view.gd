class_name VersusView
## 多人里"某个人能看到什么"（docs/plans/multiplayer.md 2.4、3.1）：别人的公开信息、冻结、观战看到的，只在这里定。
## 只凭 view_for 的结果就能从空白的页面恢复（重连、中途进来观战都是发一次它）。里面都是数、文字、数组、字典，可以直接编码。
## 不在里面的：别人的手牌和商店、随机数和种子、牌库的原样（只给每种还剩几张）、以后的天赋品质、盖着的天赋、谁的编号。

## 座位的状态里玩家自己也不该看到的
const HIDDEN := ["rng", "talent_pool", "talent_order", "next_event", "next_talent"]

## 公开信息（public_info）的几项：会冻结，发的时候最多每秒一次
const PUBLIC := ["life", "level", "gold", "hand", "streak", "talents", "lineup"]


## who 是谁（真人的编号）：坐着活着的座位就是自己的视角；别的（观战的、出局的）看第 watching 个座位的第一视角，不冻结，
## 没给、出局了是第一个活着的。返回：
## - turn、phase、elapsed（这个阶段过了几秒）、total（一共几秒）、paused、frozen（最后几秒，别人的公开信息停住了）
## - me：自己的座位（观战是 -1）；seat：看的是哪个座位；state：那个座位的状态（private_state）；
##   results：那个座位打过的每一回合 [{turn, foe, mirror, result}]（别人的不给）
## - seats：每个座位 {name, avatar, bot, online, ready, alive, rank, out_turn, life, level, gold, hand, streak, talents, lineup}；
##   这一局结束时（phase 是 over）每个座位另有名次表要的 earned、value、tally（final_info）；order：玩家列表从上到下的座位号
## - stock：每种牌牌库里还剩几张（不冻结）
## - pairing：这一回合的配对 {pairs, mirror}（还没开始是 {}）
## - auction：拍卖的牌 [{card, leader, price, random（结束时随机分到的）, ends（拍卖的第几秒）}]（看结果时 leader 是拿到的人）；不在拍卖是 []
## - fights：战斗阶段每一场 {a, b, mirror, lineups, result（a 的）, losses, ends（阶段的第几秒）}；别的阶段是 []。
##   seats 里的 life 是现在的：已经结束的那几场扣过了，没结束的由看的人到 ends 时自己扣
##
## common 是所有人都一样的那部分（common_of），不给就现算；同一刻给好几个人看时算一次、传给每个人。返回的字典、seats 这个数组是自己的一份，
## 里面的东西几个人共用，不能改
static func view_for(run: VersusRun, who: String, watching := -1, common := {}) -> Dictionary:
	var me := -1
	for seat in run.seats:
		if who != "" and seat.who == who and seat.alive:
			me = seat.index
	var shown := me if me >= 0 else watching
	if shown < 0 or shown >= run.seats.size() or not run.seats[shown].alive:
		shown = run.alive()[0].index if run.alive() else 0
	if common.is_empty():
		common = common_of(run)
	var rows: Array = common.frozen.duplicate() if me >= 0 and common.frozen else common.seats.duplicate()
	if me >= 0:
		rows[me] = common.seats[me]
	# 键写成字典里的文字：用 view.me = … 加的键是 StringName，发出去的路径里会混进两种
	return common.shared.merged({"me": me, "seat": shown, "state": private_state(run.seats[shown].state),
		"results": run.seats[shown].results.duplicate(true), "seats": rows})


## 所有人都一样的那部分（现在这一刻的）：shared 是 view_for 里直接照搬的几项，seats 是每个座位现在的样子，
## frozen 是最后几秒里别人看到的样子（没冻结是空的）
static func common_of(run: VersusRun) -> Dictionary:
	return {
		"shared": {
			"turn": run.turn,
			"phase": run.phase,
			"elapsed": run.time - run.phase_start,
			"total": run.deadline - run.phase_start,
			"paused": run.paused,
			"frozen": not run.frozen.is_empty(),
			"order": order(run),
			"stock": _stock(run.pool),
			"pairing": run.history[-1].duplicate(true) if run.history else {},
			"auction": _auction(run),
			"fights": run.fights.map(func(f): return {"a": f.a, "b": f.b, "mirror": f.mirror, "lineups": f.lineups.duplicate(true),
				"result": f.result, "losses": f.losses.duplicate(), "ends": f.ends}),
		},
		"seats": run.seats.map(func(s): return _seat_info(s, public_info(run, s)).merged(final_info(s) if run.phase == VersusRun.OVER else {})),
		"frozen": run.seats.map(func(s): return _seat_info(s, run.frozen[s.index].duplicate(true))) if run.frozen else [],
	}


## 一个座位会冻结的公开信息（出局的人的生命是出局时的，可以是负数）
static func public_info(run: VersusRun, seat: VersusRun.Seat) -> Dictionary:
	return {
		"life": _life(run, seat)[0],
		"level": seat.state.level,
		"gold": seat.state.gold,
		"hand": seat.state.hand.size(),
		"streak": seat.streak,
		"talents": seat.state.talents.map(func(t): return {"id": t.id, "stage": t.stage, "source": t.source.duplicate()}),
		"lineup": seat.state.lineup() if seat.alive else seat.lineup.duplicate(true),
	}


## 名次表上算好的三样：earned 总金币（卖牌、取回存款的本金不算），value 最后的阵容值多少金币（VersusRun.lineup_value），
## tally 几胜几负几平 {win, loss, draw}。对局记录的文件头也是这几样
static func final_info(seat: VersusRun.Seat) -> Dictionary:
	return {"earned": seat.earned, "value": VersusRun.lineup_value(seat.state.lineup() if seat.alive else seat.lineup), "tally": seat.tally()}


## 玩家列表的先后：活着的按生命从高到低，一样的后变成这个数的在前，再按座位号；出局的在后面，按名次
static func order(run: VersusRun) -> Array:
	var key := func(s: VersusRun.Seat) -> Array:
		var life := _life(run, s)
		return [0, -life[0], -life[1][0], -life[1][1], s.index] if s.alive else [1, s.rank, 0, 0, s.index]
	var list := run.seats.duplicate()
	list.sort_custom(func(a, b): return key.call(a) < key.call(b))
	return list.map(func(s): return s.index)


## 一个座位自己看到的状态：存档的那一份去掉 HIDDEN 和牌库，盖着的天赋只留个空的 ""（知道下面还有几张）
static func private_state(state: RunState) -> Dictionary:
	var data := RunStateCodec.to_dict(state, false)
	for key in HIDDEN:
		data.erase(key)
	for offer in data.pending_talents:
		_cover(offer.slots)
	return data


## 座位上"发生了什么"（Outcome.events）里他自己能看到的：盖着的天赋、以后的品质去掉，规则同 private_state
static func private_events(events: Array) -> Array:
	var shown := events.duplicate(true)
	for ev in shown:
		if ev.type == "offer" and ev.kind == "talent":
			_cover(ev.slots)
		elif ev.type == "talent_quality":
			ev.erase("quality")
	return shown


static func _cover(slots: Array) -> void:
	for slot in slots:
		for k in range(1, slot.size()):
			slot[k] = ""


## 公开信息再加上不冻结的几项
static func _seat_info(seat: VersusRun.Seat, info: Dictionary) -> Dictionary:
	return info.merged({"name": seat.name, "avatar": seat.avatar, "bot": seat.is_bot(), "online": seat.online, "ready": seat.ready,
		"alive": seat.alive, "rank": seat.rank, "out_turn": seat.out_turn})


## [现在的生命, 什么时候变成的]：战斗阶段自己那一场结束了就是扣过的（到结算才记进座位）
static func _life(run: VersusRun, seat: VersusRun.Seat) -> Array:
	if run.phase == VersusRun.BATTLE and seat.alive:
		var fight := run.fight_of(seat.index)
		var loss: int = fight.losses[0 if fight.a == seat.index else 1]
		if loss and run.time - run.phase_start >= fight.ends:
			return [seat.life - loss, [run.turn, fight.ends]]
	return [seat.life, seat.life_since]


static func _stock(pool: CardPool) -> Dictionary:
	var left := {}
	for id in pool.counts:
		left[id] = pool.left(id)
	return left


static func _auction(run: VersusRun) -> Array:
	if run.auction == null:
		return []
	return run.auction.cards.map(func(c): return {"card": c.card, "leader": c.leader, "price": c.price, "random": c.random, "ends": c.ends - run.auction.started})
