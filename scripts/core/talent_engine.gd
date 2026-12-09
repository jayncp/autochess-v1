class_name TalentEngine
## 天赋的引擎（docs/plans/adventure-logic.md 3.9）：效果什么时候触发、做什么。写法的校验（TalentDB 读数据时用）和执行
## 登记在同一张表里。RunState 只存天赋的状态（选了的、天赋池、品质的顺序），从几个入口调这里：
## 每个操作做完（react）、拿到一条天赋（take）、重算一直生效的（rebuild）、摆天赋时能出哪些（offerable）。
##
## 一条效果是 {when, do, 参数}（写法见 data/README.md）：
## - 加一种"什么时候"：在 WHENS 加一项，写明它听哪种事、怎么判断；
## - 加一种"做什么"：在 DOS 加一项，写明参数的校验和执行。两种的函数都写在这个文件里对应的一节。
## 引擎直接用 RunState 里面的函数（_gain、_gain_xp、_refill……）改状态，它们不会触发天赋，触发只在 react 里。
## 全队的加成（team，docs/plans/card-tags.md 第 5 节）不存在牌上：rebuild 只记下有哪几条，问牌的标签时按场上的阵容现算（team_tags）；
## "给谁"、条件各是一张登记表（UNIT_FILTERS、NEEDS），加一种只动那一处。

## 什么时候：每种一项。
## - event：听"发生了什么"里的哪种事（RunState 文件开头的列表）；hit(state, entry, j, e, ev)：这件事算不算，没写就是种类对上就算；
## - take(state, e)：拿到时立刻做不做；quiet：触发时不记 trigger；
## - passive：一直生效的，只能配 passive 的 do，在 rebuild 里现算；needs：必须写的参数
## （两张表里放的是函数，只能写成 static var，当常量用，不要改）
static var WHENS := {
	"now": {"take": _take_now, "quiet": true},
	"always": {"passive": true},
	"round_start": {"event": "round", "hit": _hit_round_start},
	"reach_level": {"event": "level_up", "hit": _hit_reach_level, "take": _take_reached, "needs": ["level"]},
	"level_up": {"event": "level_up"},
	"refresh": {"event": "refresh", "hit": _hit_refresh},
	"buy": {"event": "buy"},
	"awaken": {"event": "awaken"},
}

## 做什么：每种一项。check(e)：参数的问题（没有是 []，没写就是不要参数）；
## 一直生效的（passive）是 apply(state, entry, e)：重算时把自己算进状态；别的是 run(state, entry, e, ev)：做一次，返回发生了什么
static var DOS := {
	"modifier": {"passive": true, "check": _check_modifier, "apply": _apply_modifier},
	"gold_floor": {"passive": true, "check": _check_gold_floor, "apply": _apply_gold_floor},
	"block": {"passive": true, "check": _check_block, "apply": _apply_block},
	"gold": {"check": _check_amount, "run": _do_gold},
	"xp": {"check": _check_amount, "run": _do_xp},
	"free_refreshes": {"check": _check_amount, "run": _do_free_refreshes},
	"card": {"check": _check_card, "run": _do_card},
	"pick": {"check": _check_pick, "run": _do_pick},
	"shop": {"check": _check_shop, "run": _do_shop},
	"shop_card": {"run": _do_shop_card},
	"sell_all": {"run": _do_sell_all},
	"deposit": {"run": _do_deposit},
	"random_talent": {"check": _check_random_talent, "run": _do_random_talent},
	"next_quality": {"check": _check_amount, "run": _do_next_quality},
	"team": {"passive": true, "check": _check_team, "apply": _apply_team},
	"tag": {"check": _check_tag, "run": _do_tag},
}

## 全队的加成、给场上的牌打标签"给谁"（to、per 的写法，几个一起写是都要满足）：每种 {check(值) → 认不认得, keep(场上的一项, 值) → 算不算}。
## to 还可以写 nth：符合的里面开战时的第几位（最后算）；什么都不写是场上全体
static var UNIT_FILTERS := {
	"race": {"check": _is_race, "keep": _keep_race},
	"bare": {"check": _is_true, "keep": _keep_bare},
	"awakened": {"check": _is_true, "keep": _keep_awakened},
	"star": {"check": _is_star, "keep": _keep_star},
}
## 全队的加成的条件（need，写一种，kind 是哪种）：每种 {params：要写的参数，check(need) → 参数认不认得，count(场上的项, need) → 和 at_least 比的数}。
## at_least 写一个数或几档（从小到大，不写是 1）：满足了几档就是第几档，tag 里写成几个数的按档取
static var NEEDS := {
	"race": {"params": ["race"], "check": _need_race_ok, "count": _count_race},
	"races": {"params": [], "check": _need_ok, "count": _count_races},
	"same_race": {"params": [], "check": _need_ok, "count": _count_same_race},
}

## 参数没写时的值（效果的和数量的）；说明的占位符也按它填（TalentDB.fill）
const DEFAULTS := {"after": 1, "count": 1, "gain": 1, "step": 1, "times": 1, "add": 0}
## 用数量的写法的参数（写成 [最小, 最大] 的是范围）
const AMOUNTS := ["amount", "star"]
## 数量按什么算（amount 写成 {of, …}）：手里的金币、等级、这件事那张牌的星级、存入的金币
const AMOUNT_OF := ["gold", "level", "star", "stored"]
const OPS := ["add", "mul", "set"]
## 能禁止的操作（RunState.blocked）
const BLOCKS := ["buy", "refresh", "level_up", "sell"]
## card 写的不是牌的 id 时：kept 是这条天赋记住的那张，event 是这件事那张牌（买的那张）
const CARD_REFS := ["kept", "event"]
const FILTER_KEYS := ["type", "star", "races"]

static var _events := []


# ---- 入口 ----

## 天赋对"发生了什么"的反应：从头逐条看，该触发的效果做掉，做出来的事接在后面，也接着看。改的是 events 本身
static func react(state: RunState, events: Array) -> Array:
	var i := 0
	while i < events.size():
		var ev: Dictionary = events[i]
		i += 1
		if not ev.type in listened():
			continue
		for k in state.talents.size():
			var effects: Array = state.config.talents[state.talents[k].id].effects
			for j in effects.size():
				if _triggers(state, state.talents[k], j, effects[j], ev):
					events.append_array(_fire(state, k, j, ev))
	return events


## 天赋听的事（WHENS 里的 event）
static func listened() -> Array:
	if _events.is_empty():
		for when in WHENS.values():
			if when.has("event") and not when.event in _events:
				_events.append(when.event)
	return _events


## 拿到一条天赋（第 stage 次天赋时；from 是给它的那条天赋）：记进 talents，重算一直生效的，拿到时该做的做掉
## （拿到时的、等级已经到了的"升到几级时"）
static func take(state: RunState, id: String, stage: int, from: String) -> Array:
	var effects: Array = state.config.talents[id].effects
	var entry := {"id": id, "turn": state.turn, "stage": stage, "from": from, "counts": [], "fired": [], "kept": "", "stored": 0}
	for e in effects:
		entry.counts.append(0)
		entry.fired.append(0)
	state.talents.append(entry)
	var k := state.talents.size() - 1
	var events: Array = [{"type": "talent", "talent": id, "from": from}]
	rebuild(state)
	events.append_array(state._xp_levels())  # 升级要的经验可能变少了
	for j in effects.size():
		var e: Dictionary = effects[j]
		var now = WHENS[e.when].get("take")
		if now and now.call(state, e):
			events.append_array(_fire(state, k, j, {}))
	return events


## 重算一直生效的效果：改数的条目、金币的下限、这个回合不能做的操作、全队的加成有哪几条，都从选了的天赋和每条的状态现算，不存档。
## 选了天赋、读档、进入回合（限时的到期）时调
static func rebuild(state: RunState) -> void:
	state.modifiers = []
	state.gold_floor = 0
	state.blocked = []
	state.team = []
	for entry in state.talents:
		for e in state.config.talents[entry.id].effects:
			if WHENS[e.when].get("passive", false):
				DOS[e.do].apply.call(state, entry, e)


## 第 stage 次天赋能不能摆出这一条：品质对、这一次能出、条件满足
static func offerable(state: RunState, id: String, stage: int, quality: int) -> bool:
	var def: Dictionary = state.config.talents[id]
	return def.quality == quality and stage in def.stages and _allowed(state, def, stage)


## 一条效果的写法的问题，没有则为空：什么时候、做什么认得，配得上；计数和计时的参数；各自的参数（needs、check）
static func problems(e: Dictionary) -> Array:
	var when = e.get("when")
	if not WHENS.has(when):
		return ["when %s" % when]
	var action = e.get("do")
	if not DOS.has(action) or WHENS[when].get("passive", false) != DOS[action].get("passive", false):
		return ["%s 时不能 %s" % [when, action]]
	var bad := []
	for key in ["after", "every", "limit", "level", "rounds", "count", "gain"]:
		if e.has(key) and (not e[key] is int or e[key] < 1):
			bad.append("%s 要是正整数" % key)
	if e.has("turns") and (not e.turns is Array or e.turns.any(func(t): return not t is int)):
		bad.append("turns 要是几个回合数")
	if e.has("chance") and (not (e.chance is float or e.chance is int) or e.chance <= 0 or e.chance > 1):
		bad.append("chance 要在 0 到 1 之间")
	for key in WHENS[when].get("needs", []):
		if not e.has(key):
			bad.append("%s 要写 %s" % [when, key])
	if DOS[action].has("check"):
		bad.append_array(DOS[action].check.call(e))
	return bad


## 数量的写法：整数；[最小, 最大]（均匀随机）；{dice, sides, times}（掷骰子，点数之和乘 times）；
## {of, step, times, add, max}（按 of 算：floor(of / step) × times + add，不超过 max）
static func amount_ok(amount: Variant) -> bool:
	if amount is int:
		return true
	if amount is Array:
		return amount.size() == 2 and amount.all(func(n): return n is int) and amount[0] <= amount[1]
	if not amount is Dictionary:
		return false
	if amount.has("dice"):
		return ["dice", "sides", "times"].all(func(k): return amount.get(k) is int and amount[k] > 0) and amount.size() == 3
	return amount.get("of") in AMOUNT_OF and amount.keys().all(func(k): return k == "of" or k in ["step", "times", "add", "max"] and amount[k] is int)


# ---- 触发 ----

## 第 j 条效果遇到 ev 要不要触发：时机对得上，没到次数上限；遇到一次记一次（every 按它数），再看概率
static func _triggers(state: RunState, entry: Dictionary, j: int, e: Dictionary, ev: Dictionary) -> bool:
	var when: Dictionary = WHENS[e.when]
	if when.get("event") != ev.type or when.has("hit") and not when.hit.call(state, entry, j, e, ev):
		return false
	if e.has("limit") and entry.fired[j] >= e.limit:
		return false
	entry.counts[j] += 1
	if e.has("every") and entry.counts[j] % e.every != 0:
		return false
	return not e.has("chance") or state.rng.randf() < e.chance


## 第 k 条天赋的第 j 条效果触发一次（ev 是因为哪件事，拿到时是 {}）
static func _fire(state: RunState, k: int, j: int, ev: Dictionary) -> Array:
	var entry: Dictionary = state.talents[k]
	var e: Dictionary = state.config.talents[entry.id].effects[j]
	entry.fired[j] += 1
	var events: Array = [] if WHENS[e.when].get("quiet", false) else [{"type": "trigger", "talent": entry.id, "effect": j}]
	events.append_array(DOS[e.do].run.call(state, entry, e, ev))
	return events


# ---- 什么时候 ----

## now：拿到时就做
static func _take_now(_state: RunState, _e: Dictionary) -> bool:
	return true


## round_start：之后每回合开始时（选的那个回合之后第 after 个回合起）；写了 turns 的只在这几个回合
static func _hit_round_start(_state: RunState, entry: Dictionary, _j: int, e: Dictionary, ev: Dictionary) -> bool:
	return ev.turn >= entry.turn + e.get("after", DEFAULTS.after) and (not e.has("turns") or ev.turn in e.turns)


## reach_level：升到 level 级（或更高）时，只一次
static func _hit_reach_level(_state: RunState, entry: Dictionary, j: int, e: Dictionary, ev: Dictionary) -> bool:
	return ev.level >= e.level and entry.fired[j] == 0


## reach_level：拿到时已经到了就立刻做
static func _take_reached(state: RunState, e: Dictionary) -> bool:
	return state.level >= e.level


## refresh：花钱的和免费的刷新（进入回合的、天赋刷的不算）
static func _hit_refresh(_state: RunState, _entry: Dictionary, _j: int, _e: Dictionary, ev: Dictionary) -> bool:
	return ev.source in ["manual", "free"]


# ---- 做什么：一直生效的 ----

## 改数的条目（RunState.stat）：{stat, op, value}
static func _check_modifier(e: Dictionary) -> Array:
	if not e.get("stat") in RunState.STATS or not e.get("op") in OPS or not (e.get("value") is int or e.get("value") is float):
		return ["改数要写 stat（RunState.STATS 里的）、op、value"]
	return []


static func _apply_modifier(state: RunState, entry: Dictionary, e: Dictionary) -> void:
	state.modifiers.append({"stat": e.stat, "op": e.op, "value": e.value, "talent": entry.id})


## 金币的下限（透支）：几条取低的
static func _check_gold_floor(e: Dictionary) -> Array:
	return [] if e.get("value") is int and e.value <= 0 else ["gold_floor 的 value 要是不大于 0 的整数"]


static func _apply_gold_floor(state: RunState, _entry: Dictionary, e: Dictionary) -> void:
	state.gold_floor = mini(state.gold_floor, e.value)


## 不能做的操作 ops：写了 rounds 的从选的那个回合起 rounds 个回合（没写是一直）；
## 写了 debt 的只在负债的回合（RunState.debt：回合开始时发完钱、天赋做完，金币还小于 0）
static func _check_block(e: Dictionary) -> Array:
	if not e.get("ops") is Array or e.ops.is_empty() or e.ops.any(func(o): return not o in BLOCKS):
		return ["block 的 ops 只能写 %s" % ", ".join(BLOCKS)]
	return [] if e.get("debt", false) is bool else ["block 的 debt 要是真假"]


static func _apply_block(state: RunState, entry: Dictionary, e: Dictionary) -> void:
	if e.has("rounds") and state.turn >= entry.turn + e.rounds or e.get("debt", false) and not state.debt:
		return
	for op in e.ops:
		if not op in state.blocked:
			state.blocked.append(op)


# ---- 做什么：一次性的 ----

## amount 是数量的写法
static func _check_amount(e: Dictionary) -> Array:
	return [] if amount_ok(e.get("amount")) else ["amount 的写法不认得"]


static func _do_gold(state: RunState, entry: Dictionary, e: Dictionary, ev: Dictionary) -> Array:
	var n := _amount(state, e.amount, entry, ev)
	state.gold += n
	return [{"type": "gold", "gold": n}] if n else []


static func _do_xp(state: RunState, entry: Dictionary, e: Dictionary, ev: Dictionary) -> Array:
	return state._gain_xp(_amount(state, e.amount, entry, ev))


static func _do_free_refreshes(state: RunState, entry: Dictionary, e: Dictionary, ev: Dictionary) -> Array:
	var n := _amount(state, e.amount, entry, ev)
	if n <= 0:
		return []
	state.free_refreshes += n
	return [{"type": "free_refreshes", "count": n}]


## 给牌：card（牌的 id、kept、event）和 filter 写一个
static func _check_card(e: Dictionary) -> Array:
	var bad := []
	var card = e.get("card")
	if card != null and not (card in CARD_REFS or CardDB.has(card) or ItemDB.has(card)):
		bad.append("card %s 不认得" % card)
	if (card == null) == (e.get("filter") == null):
		bad.append("card、filter 要写一个")
	bad.append_array(_filter_problems(e))
	return bad


## 给牌：指定的（card：id、kept 记住的那张、event 这件事那张牌），或者按条件抽的（filter，star 可以按数量的写法算；
## same 是 count 张同一种，each 是这一局卡池里符合的每种 1 张，odds 是按高几级的商店概率先定星级，awakened 是觉醒的）。
## 一张一张拿（抽下一张时牌库已经少了上一张）；keep 记住给的第一张
static func _do_card(state: RunState, entry: Dictionary, e: Dictionary, ev: Dictionary) -> Array:
	var count: int = e.get("count", DEFAULTS.count)
	var awakened: bool = e.get("awakened", false)
	var events := []
	var given := []
	if e.has("card"):
		var id: String = e.card
		if id == "kept":
			id = entry.kept
		elif id == "event":
			id = CardDB.base_id(ev.get("card", ""))
		for n in count:
			given.append(id)
			events.append_array(state._gain(id))
	else:
		var where: Dictionary = e.filter.duplicate()
		if e.has("star"):
			where["star"] = clampi(_amount(state, e.star, entry, ev), 1, 5)
		var ids: Array = _matching(state, where, awakened) if e.get("each", false) else []
		var same := ""
		for n in (ids.size() if e.get("each", false) else count):
			var id: String = ids[n] if ids else same
			if id == "":
				id = _draw_card(state, where, awakened, e.get("odds", -1))
			if e.get("same", false):
				same = id
			if id == "":
				break
			id = CardDB.awakened_id(id) if awakened else id
			given.append(id)
			events.append_array(state._gain(id))
	if e.get("keep", false) and given and given[0] != "":
		entry.kept = CardDB.base_id(given[0])
	return events


## 从几张里选 1 张：要写 filter、count
static func _check_pick(e: Dictionary) -> Array:
	var bad := []
	if e.get("filter") == null or not e.has("count"):
		bad.append("pick 要写 filter、count")
	bad.append_array(_filter_problems(e))
	return bad


## 按条件抽 count 种不同的，放在待选的牌的最上面（拿出牌库，觉醒的 3 张），选中的拿 gain 张
static func _do_pick(state: RunState, entry: Dictionary, e: Dictionary, _ev: Dictionary) -> Array:
	var awakened: bool = e.get("awakened", false)
	var cards := state.pool.draw_distinct(e.count, _card_keep(e.filter, awakened))
	if cards.is_empty():
		return []
	var shown := []
	for c in cards:
		var id: String = CardDB.awakened_id(c) if awakened else c
		state.pool.take(c, state._copies(id))
		shown.append(id)
	state.pending_cards.append({"kind": "pick", "talent": entry.id, "cards": shown, "gain": e.get("gain", DEFAULTS.gain)})
	return [{"type": "offer", "kind": "pick", "talent": entry.id, "cards": shown.duplicate()}]


## 刷一次商店，都是 star 星（不算刷新）
static func _check_shop(e: Dictionary) -> Array:
	return [] if e.get("star") in [1, 2, 3, 4, 5] else ["shop 要写 star（1 到 5）"]


static func _do_shop(state: RunState, _entry: Dictionary, e: Dictionary, _ev: Dictionary) -> Array:
	state._refill(e.star)
	return [{"type": "refresh", "source": "talent", "cost": 0, "shop": state.shop.duplicate()}]


## 从商店里随机拿走一张（不花钱，不算买），放进手牌末尾，检查合成
static func _do_shop_card(state: RunState, _entry: Dictionary, _e: Dictionary, _ev: Dictionary) -> Array:
	var full := range(state.shop.size()).filter(func(s): return state.shop[s] != "")
	if full.is_empty():
		return []
	var slot: int = full[state.rng.randi_range(0, full.size() - 1)]
	var id: String = state.shop[slot]
	state.shop[slot] = ""
	state.hand.append(RunState.new_item(id))
	var events: Array = [{"type": "take", "slot": slot, "card": id}, {"type": "gain", "card": id, "to": [RunState.HAND, state.hand.size() - 1]}]
	events.append_array(state._merge())
	return events


## 场上和手牌的角色和装备全部按原价卖出
static func _do_sell_all(state: RunState, _entry: Dictionary, _e: Dictionary, _ev: Dictionary) -> Array:
	return state._sell_at_cost([RunState.LINEUP, RunState.HAND])


## 存入：手里的金币全部存进这条天赋（stored），取回由 amount 的 {of: stored} 算
static func _do_deposit(state: RunState, entry: Dictionary, _e: Dictionary, _ev: Dictionary) -> Array:
	var n := maxi(state.gold, 0)
	entry.stored += n
	state.gold -= n
	return [{"type": "gold", "gold": -n}] if n else []


## 随机获得另一条天赋的效果：quality 是品质
static func _check_random_talent(e: Dictionary) -> Array:
	return [] if e.get("quality") in [1, 2, 3] else ["random_talent 要写 quality（1、2、3）"]


## 从自己的天赋池里抽这一次能出、这个品质的另一条（不含这一类自己），拿出天赋池，记作这条天赋给的
static func _do_random_talent(state: RunState, entry: Dictionary, e: Dictionary, _ev: Dictionary) -> Array:
	var id := state.talent_pool.draw(func(t): return _random_fits(state, t, e.quality, entry.stage))
	if id == "":
		return []
	state.talent_pool.take(id)
	return take(state, id, entry.stage, entry.id)


## 下一次天赋的品质升降 amount 档（1 到 3）
static func _do_next_quality(state: RunState, entry: Dictionary, e: Dictionary, _ev: Dictionary) -> Array:
	var next: int = entry.stage  # 下一次天赋在 talent_order 里的下标
	if next >= state.talent_order.size():
		return []
	state.talent_order[next] = clampi(state.talent_order[next] + e.amount, 1, 3)
	return [{"type": "talent_quality", "stage": next + 1, "quality": state.talent_order[next]}]


# ---- 做什么：全队的加成、给场上的牌打标签（docs/plans/card-tags.md 第 5 节）----

## 全队的加成：{to, tag, per, need}。tag 是一条标签（CardTags，不写 source：来源是这条天赋）；to 给谁（不写是场上全体）；
## per 按数量算（场上每有 1 名符合的，tag 的次数加一份，一名都没有就不给）；need 条件（几档时 tag 里的数写成一样多的几个）
static func _check_team(e: Dictionary) -> Array:
	var bad := _filter_errors(e.get("to", {}), true) + _filter_errors(e.get("per", {}), false)
	if e.has("per") and (not e.per is Dictionary or e.per.is_empty()):
		bad.append("per 要写按哪种算")
	var tiers := 1
	if e.has("need"):
		var need = e.need
		var kind = need.get("kind") if need is Dictionary else null
		if not NEEDS.has(kind) or need.keys().any(func(k): return not k in ["kind", "at_least"] + NEEDS[kind].params) \
				or not NEEDS[kind].check.call(need):
			return bad + ["need 的写法不认得：%s" % [need]]
		var steps = need.get("at_least", 1)
		if steps is Array:
			tiers = steps.size()
		if not _ascending(steps if steps is Array else [steps]):
			bad.append("need 的 at_least 要是正整数或从小到大的几个")
	return bad + _tag_errors(e, tiers)


## 给场上的牌打一条标签（存在牌上，例："每回合开始时，场上的角色战斗力永久 +1"）：{to, tag}
static func _check_tag(e: Dictionary) -> Array:
	return _filter_errors(e.get("to", {}), true) + _tag_errors(e, 1)


static func _apply_team(state: RunState, entry: Dictionary, e: Dictionary) -> void:
	state.team.append({"talent": entry.id, "effect": e})


## 符合 to 的场上的牌各加一条（同一来源同样的一条加次数）
static func _do_tag(state: RunState, entry: Dictionary, e: Dictionary, _ev: Dictionary) -> Array:
	var tag := _tag_at(e.tag, 1, entry.id)
	var events := []
	for place in _targets(_field(state), e.get("to", {})):
		CardTags.add(place[1].tags, tag)
		events.append({"type": "tag", "at": [RunState.LINEUP, place[0]], "card": place[1].card, "tag": tag.duplicate()})
	return events


## 全队的加成现在给场上每张牌的标签：{卡位: [标签]}（只算解锁了的卡位上的角色）。按 rebuild 记下的几条，用现在的阵容现算，不存档
static func team_tags(state: RunState) -> Dictionary:
	var out := {}
	if state.team.is_empty():
		return out
	var places := _field(state)
	var items := places.map(func(place): return place[1])
	for rule in state.team:
		var e: Dictionary = rule.effect
		var tier := _tier(items, e.get("need", {}))
		var times: int = _targets(places, e.per).size() if e.has("per") else 1
		if tier == 0 or times == 0:
			continue
		var tag := _tag_at(e.tag, tier, rule.talent)
		if times > 1:
			tag["count"] = times
		for place in _targets(places, e.get("to", {})):
			if not out.has(place[0]):
				out[place[0]] = []
			CardTags.add(out[place[0]], tag)
	return out


## 场上的牌（解锁了的卡位，按开战时的先后）：[[卡位, 那一项], ...]
static func _field(state: RunState) -> Array:
	var places := []
	for k in state.slots():
		if not state.lineup_slots[k].is_empty():
			places.append([k, state.lineup_slots[k]])
	return places


## 符合 to 的：每种都要满足；写了 nth 的是这些里面的第 nth 位（没有这么多就没有）
static func _targets(places: Array, to: Dictionary) -> Array:
	var found := places.filter(func(place): return to.keys().all(func(key): return key == "nth" or UNIT_FILTERS[key].keep.call(place[1], to[key])))
	if to.has("nth"):
		return [found[to.nth - 1]] if to.nth <= found.size() else []
	return found


## 条件满足了几档（没写条件是 1，不满足是 0）
static func _tier(items: Array, need: Dictionary) -> int:
	if need.is_empty():
		return 1
	var n: int = NEEDS[need.kind].count.call(items, need)
	var steps: Array = need.at_least if need.get("at_least") is Array else [need.get("at_least", 1)]
	return steps.filter(func(step): return n >= step).size()


## 第 tier 档的标签：写成几个数的参数取第 tier 个，来源是 source
static func _tag_at(tag: Dictionary, tier: int, source: String) -> Dictionary:
	var out := {}
	for key in tag:
		out[key] = tag[key][tier - 1] if tag[key] is Array else tag[key]
	out["source"] = source
	return out


## to、per 的问题（per 不能写 nth）
static func _filter_errors(filter: Variant, nth: bool) -> Array:
	if not filter is Dictionary:
		return ["to、per 要写成字典"]
	var bad := []
	for key in filter:
		if key == "nth" and nth:
			if not (filter.nth is int and filter.nth > 0):
				bad.append("nth 要是正整数")
		elif not UNIT_FILTERS.has(key) or not UNIT_FILTERS[key].check.call(filter[key]):
			bad.append("给谁的写法不认得：%s" % key)
	return bad


## tag 的问题：每一档取出来都是认得的标签（写成几个数的参数要正好 tiers 个）；不写 source
static func _tag_errors(e: Dictionary, tiers: int) -> Array:
	var tag = e.get("tag")
	if not tag is Dictionary or tag.has("source") or tag.has("count"):
		return ["tag 要写一条标签（不写 source、count）"]
	if tag.values().any(func(v): return v is Array and v.size() != tiers):
		return ["tag 里写成几个数的要和 need 的档一样多"]
	var bad := []
	for tier in range(1, tiers + 1):
		bad.append_array(CardTags.problems(_tag_at(tag, tier, "talent")))
	return bad


static func _ascending(steps: Array) -> bool:
	for i in steps.size():
		if not steps[i] is int or steps[i] < 1 or i > 0 and steps[i] <= steps[i - 1]:
			return false
	return true


static func _is_race(v: Variant) -> bool:
	return v in CardDB.RACES


static func _is_true(v: Variant) -> bool:
	return v is bool and v


static func _is_star(v: Variant) -> bool:
	return v in [1, 2, 3, 4, 5]


static func _keep_race(item: Dictionary, race: String) -> bool:
	return race in CardDB.card(item.card).races


## 没有装备的
static func _keep_bare(item: Dictionary, _v: bool) -> bool:
	return item.equip.is_empty()


static func _keep_awakened(item: Dictionary, _v: bool) -> bool:
	return CardDB.is_awakened(item.card)


static func _keep_star(item: Dictionary, star: int) -> bool:
	return CardDB.card(item.card).star == star


static func _need_ok(_need: Dictionary) -> bool:
	return true


static func _need_race_ok(need: Dictionary) -> bool:
	return need.get("race") in CardDB.RACES


## 场上有几名这个种族的
static func _count_race(items: Array, need: Dictionary) -> int:
	return items.filter(func(item): return need.race in CardDB.card(item.card).races).size()


## 场上的角色一共有几个不同的种族
static func _count_races(items: Array, _need: Dictionary) -> int:
	var races := {}
	for item in items:
		for race in CardDB.card(item.card).races:
			races[race] = true
	return races.size()


## 场上的角色都有同一个种族：是 1，不是（或场上没有角色）是 0
static func _count_same_race(items: Array, _need: Dictionary) -> int:
	if items.is_empty():
		return 0
	var shared: Array = CardDB.card(items[0].card).races
	for item in items:
		shared = shared.filter(func(race): return race in CardDB.card(item.card).races)
	return 1 if shared else 0


# ---- 数量、给牌、能出哪些 ----

## 数量（写法见 amount_ok）
static func _amount(state: RunState, spec: Variant, entry: Dictionary, ev: Dictionary) -> int:
	if spec is int:
		return spec
	if spec is Array:
		return state.rng.randi_range(spec[0], spec[1])
	if spec.has("dice"):
		var total := 0
		for i in spec.dice:
			total += state.rng.randi_range(1, spec.sides)
		return total * spec.times
	var x := 0
	match spec.of:
		"gold":
			x = maxi(state.gold, 0)
		"level":
			x = int(ev.get("level", state.level))
		"star":
			x = CardDB.card(ev.card).star if CardDB.has(ev.get("card", "")) else 0
		"stored":
			x = entry.stored
	var n: int = floori(x / float(spec.get("step", DEFAULTS.step))) * spec.get("times", DEFAULTS.times) + spec.get("add", DEFAULTS.add)
	return mini(n, spec.max) if spec.has("max") else n


static func _filter_problems(e: Dictionary) -> Array:
	var where = e.get("filter", {})
	if not where is Dictionary or where.keys().any(func(k): return not k in FILTER_KEYS):
		return ["filter 只能写 %s" % ", ".join(FILTER_KEYS)]
	if where.has("type") and not where.type in CardDB.TYPES or where.get("races", []).any(func(r): return not r in CardDB.RACES):
		return ["filter 的类型或种族不认得"]
	if e.has("star") and not amount_ok(e.star):
		return ["star 的写法不认得"]
	if e.has("odds") and (not e.odds is int or e.odds < 0 or not where.has("type")):
		return ["odds 要是不小于 0 的整数，filter 要写 type"]
	return []


## 这一局卡池里符合条件的牌（原卡 id，按卡牌序号；awakened 只要有觉醒版的）
static func _matching(state: RunState, where: Dictionary, awakened: bool) -> Array:
	var keep := _card_keep(where, awakened)
	var ids: Array = state.config.cards.filter(func(id): return keep.call(id))
	ids.sort_custom(func(a, b): return CardDB.card(a).no < CardDB.card(b).no)
	return ids


static func _card_keep(where: Dictionary, awakened: bool) -> Callable:
	var keep := CardPool.card_filter(where)
	return func(id): return keep.call(id) and (not awakened or CardDB.awakened_id(id) != "")


## 按条件抽一张（原卡 id，不拿出）：先按牌库的剩余张数抽；odds 不小于 0 时先按高 odds 级的商店概率定星级。
## 牌库里没有了照样给（不够就欠着）：在这一局卡池里符合的牌中均匀抽。一张都不符合是 ""
static func _draw_card(state: RunState, where: Dictionary, awakened: bool, odds: int) -> String:
	var keep := _card_keep(where, awakened)
	if odds >= 0:
		var table := state.odds_at(mini(state.level + odds, RunState.MAX_LEVEL))
		var star := state.pool.draw_table(table, func(s): return state.pool.has_any(_card_keep(_with_star(where, s + 1), awakened))) + 1
		if star > 0:
			keep = _card_keep(_with_star(where, star), awakened)
	var id := state.pool.draw(keep)
	if id != "":
		return id
	var all: Array = state.config.cards.filter(func(c): return keep.call(c))
	all.sort()
	return all[state.rng.randi_range(0, all.size() - 1)] if all else ""


static func _with_star(where: Dictionary, star: int) -> Dictionary:
	var out := where.duplicate()
	out["star"] = star
	return out


## "随机获得另一个天赋的效果"能抽到哪些：同 offerable，不含这一类自己
static func _random_fits(state: RunState, id: String, quality: int, stage: int) -> bool:
	var def: Dictionary = state.config.talents[id]
	return offerable(state, id, stage, quality) and not def.effects.any(func(e): return e.do == "random_talent")


## 出现的条件：next_quality 是下一次天赋的品质要在这几个里（没有下一次就不出现）
static func _allowed(state: RunState, def: Dictionary, stage: int) -> bool:
	var need: Array = def.get("requires", {}).get("next_quality", [])
	return need.is_empty() or stage < state.talent_order.size() and state.talent_order[stage] in need
