class_name RunEffects
## 对局里的效果（docs/plans/adventure-logic.md 3.9、target-items.md 第 3 节、events.md）：天赋、特殊事件、效果牌共用的"做什么"。
## 写法的校验和执行登记在同一张表（DOS）里，加一种只动那一项和它在这个文件里的函数。两种：
## - 一次性的：run(state, ctx, e) 做一次，返回发生了什么。ctx（Context）是谁做的、因为哪件事：天赋触发时由 TalentEngine 给
##   （带着那条天赋自己的那一项），事件由 RunState 给。天赋配上"什么时候"用（TalentEngine.problems 查写法），事件直接做（run_problems）。
##   ready(state, e) 是这一项现在做了有没有用（"" 是有，没写就是有）；
## - 对着一张牌做的（带 target）：aim(state, e, at) 是能不能对 at 的牌做（"" 是能），act(state, e, at, source) 做一次、返回发生了什么
##   （source 是效果牌、事件的 id，打标签时是标签的来源）。效果牌、事件用（act_problems 查写法），天赋不能直接用。
##   带 pair 的（熔炼）一次对两张做：aim 一张一张查，act 的 at 是两张的位置（两张同类型、同星级由调用的地方查）。
## 效果直接用 RunState 里面的函数（_gain、_gain_xp、_refill……）改状态，它们不会触发天赋，触发由调用的地方做（RunState._finish）。
## 给场上的牌打标签、按场上的数量算的"给谁"同全队的加成（TeamBonus）。


## 做一次效果时的上下文：谁做的、因为哪件事
class Context:
	## 来源的种类：talent（天赋触发的）、event（事件做的）
	var kind := ""
	## 来源的 id：天赋、事件的 id（打标签的来源、天赋给的待选的牌记的是它）
	var source := ""
	## 第几次天赋：天赋是拿到它的那一次，事件按玩家自己选了几次算（"下一次天赋的品质"、"随机获得另一条天赋"用）
	var stage := 0
	## 因为哪件事（RunState 开头"发生了什么"的一项）：数量按这件事的等级、牌算，给牌可以给这件事的那张；拿到时、事件是 {}
	var event := {}
	## 天赋自己的那一项（RunState.talents 里的：记住的牌 kept、存入的金币 stored）；不是天赋做的是 {}
	var talent := {}

	func _init(from_kind: String, from_id: String, at_stage: int, because := {}, entry := {}) -> void:
		kind = from_kind
		source = from_id
		stage = at_stage
		event = because
		talent = entry


## 做什么：每种一项。check(e)：参数的问题（没有是 []，没写就是不要参数）；一次性的是 run(state, ctx, e)，可以有 ready(state, e)；
## 对着一张牌做的带 target，是 aim(state, e, at) 和 act(state, e, at, source)，一次对两张的再带 pair
## （表里放的是函数，只能写成 static var，当常量用，不要改）
static var DOS := {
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
	"next_quality": {"check": _check_next_quality, "run": _do_next_quality},
	"tag": {"check": _check_tag, "run": _do_tag},
	"each": {"check": _check_each, "run": _do_each},
	"life": {"check": _check_life, "run": _do_life, "ready": _ready_life},
	"pack": {"check": _check_pack, "run": _do_pack},
	# 对着一张牌做（效果牌、事件）
	"copy": {"target": true, "aim": _aim_any, "act": _act_copy},
	"evolve": {"target": true, "aim": _aim_evolve, "act": _act_evolve},
	"reroll": {"target": true, "aim": _aim_reroll, "act": _act_reroll},
	"swap": {"target": true, "check": _check_count, "aim": _aim_swap, "act": _act_swap},
	"tags": {"target": true, "check": _check_tags, "aim": _aim_tags, "act": _act_tags},
	"random_timing": {"target": true, "aim": _aim_random_timing, "act": _act_random_timing},
	"kin": {"target": true, "check": _check_count, "aim": _aim_any, "act": _act_kin},
	"smelt": {"target": true, "pair": true, "check": _check_count, "aim": _aim_smelt, "act": _act_smelt},
}

## 参数没写时的值（效果的和数量的）；说明的占位符也按它填（经 TalentEngine.DEFAULTS，TalentDB.fill）
const DEFAULTS := {"count": 1, "gain": 1, "step": 1, "times": 1, "add": 0}
## 用数量的写法的参数（写成 [最小, 最大] 的是范围）
const AMOUNTS := ["amount", "star"]
## 数量按什么算（amount 写成 {of, …}）：手里的金币、等级、这件事那张牌的星级、存入的金币、场上符合 to 的有几名
const AMOUNT_OF := ["gold", "level", "star", "stored", "field"]
## card 写的不是牌的 id 时：kept 是这条天赋记住的那张，event 是这件事那张牌（买的那张）
const CARD_REFS := ["kept", "event"]


# ---- 入口 ----

## 做一次一次性的效果 e：返回发生了什么。不检查、不触发天赋（调用的地方做）
static func run(state: RunState, e: Dictionary, ctx: Context) -> Array:
	return DOS[e.do].run.call(state, ctx, e)


## e 现在做了有没有用："" 是有，否则是原因（生命满了时恢复生命是 full）
static func ready(state: RunState, e: Dictionary) -> String:
	var check = DOS[e.do].get("ready")
	return check.call(state, e) if check else ""


## 能不能对 at 的牌做 e（类型、星级由调用的地方先查）："" 是能，否则是原因
static func aim(state: RunState, e: Dictionary, at: Array) -> String:
	return DOS[e.do].aim.call(state, e, at)


## 对 at 的牌做一次 e（source 是效果牌、事件的 id）：返回发生了什么。不检查、不触发天赋（调用的地方做）
static func act(state: RunState, e: Dictionary, at: Array, source: String) -> Array:
	return DOS[e.do].act.call(state, e, at, source)


## 一次性的效果的问题，没有则为空：do 认得、是一次性的（不是对着一张牌做的），参数对。事件直接用；天赋的在 TalentEngine.problems 里
static func run_problems(e: Dictionary) -> Array:
	var action = e.get("do")
	if not DOS.has(action) or DOS[action].get("target", false):
		return ["do %s 不是一次性的效果" % action]
	return DOS[action].check.call(e) if DOS[action].has("check") else []


## 对着一张牌做的效果（效果牌、事件的 do 和参数）的问题，没有则为空：do 认得、是对着一张牌做的那种，参数对
static func act_problems(e: Dictionary) -> Array:
	var action = e.get("do")
	if not DOS.has(action) or not DOS[action].get("target", false):
		return ["do %s 不是对着一张牌做的效果" % action]
	return DOS[action].check.call(e) if DOS[action].has("check") else []


## 数量的写法：整数；[最小, 最大]（均匀随机）；{dice, sides, times}（掷骰子，点数之和乘 times）；
## {of, step, times, add, max}（按 of 算：floor(of / step) × times + add，不超过 max；of 是 field 时可以写 to：场上符合的才数，写法同全队的加成）
static func amount_ok(amount: Variant) -> bool:
	if amount is int:
		return true
	if amount is Array:
		return amount.size() == 2 and amount.all(func(n): return n is int) and amount[0] <= amount[1]
	if not amount is Dictionary:
		return false
	if amount.has("dice"):
		return ["dice", "sides", "times"].all(func(k): return amount.get(k) is int and amount[k] > 0) and amount.size() == 3
	if amount.has("to") and (amount.get("of") != "field" or TeamBonus.filter_errors(amount.to, false)):
		return false
	return amount.get("of") in AMOUNT_OF and amount.keys().all(func(k): return k in ["of", "to"] or k in ["step", "times", "add", "max"] and amount[k] is int)


# ---- 一次性的 ----

## amount 是数量的写法
static func _check_amount(e: Dictionary) -> Array:
	return [] if amount_ok(e.get("amount")) else ["amount 的写法不认得"]


static func _do_gold(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var n := _amount(state, e.amount, ctx)
	state.gold += n
	return [{"type": "gold", "gold": n}] if n else []


static func _do_xp(state: RunState, ctx: Context, e: Dictionary) -> Array:
	return state._gain_xp(_amount(state, e.amount, ctx))


static func _do_free_refreshes(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var n := _amount(state, e.amount, ctx)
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
## 一张一张拿（抽下一张时牌库已经少了上一张）；keep 记住给的第一张（记在天赋自己的那一项上）
static func _do_card(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var count: int = e.get("count", DEFAULTS.count)
	var awakened: bool = e.get("awakened", false)
	var events := []
	var given := []
	if e.has("card"):
		var id: String = e.card
		if id == "kept":
			id = ctx.talent.get("kept", "")
		elif id == "event":
			id = CardDB.base_id(ctx.event.get("card", ""))
		for n in count:
			given.append(id)
			events.append_array(state._gain(id))
	else:
		var where: Dictionary = e.filter.duplicate()
		if e.has("star"):
			where["star"] = clampi(_amount(state, e.star, ctx), 1, 5)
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
		ctx.talent["kept"] = CardDB.base_id(given[0])
	return events


## 从几张里选 1 张：要写 filter、count
static func _check_pick(e: Dictionary) -> Array:
	var bad := []
	if e.get("filter") == null or not e.has("count"):
		bad.append("pick 要写 filter、count")
	bad.append_array(_filter_problems(e))
	return bad


## 按条件抽 count 种不同的，放在待选的牌的最上面（拿出牌库，觉醒的 3 张），选中的拿 gain 张
static func _do_pick(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var awakened: bool = e.get("awakened", false)
	var cards := state.pool.draw_distinct(e.count, _card_keep(e.filter, awakened))
	if cards.is_empty():
		return []
	var shown := []
	for c in cards:
		var id: String = CardDB.awakened_id(c) if awakened else c
		state.pool.take(c, state._copies(id))
		shown.append(id)
	state.pending_cards.append({"kind": "pick", "talent": ctx.source, "cards": shown, "gain": e.get("gain", DEFAULTS.gain)})
	return [{"type": "offer", "kind": "pick", "talent": ctx.source, "cards": shown.duplicate()}]


## 刷一次商店，都是 star 星（不算刷新）
static func _check_shop(e: Dictionary) -> Array:
	return [] if e.get("star") in [1, 2, 3, 4, 5] else ["shop 要写 star（1 到 5）"]


static func _do_shop(state: RunState, _ctx: Context, e: Dictionary) -> Array:
	state._refill(e.star)
	return [{"type": "refresh", "source": "talent", "cost": 0, "shop": state.shop.duplicate()}]


## 从商店里随机拿走一张（不花钱，不算买），放进手牌末尾，检查合成
static func _do_shop_card(state: RunState, _ctx: Context, _e: Dictionary) -> Array:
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
static func _do_sell_all(state: RunState, _ctx: Context, _e: Dictionary) -> Array:
	return state._sell_at_cost([RunState.LINEUP, RunState.HAND])


## 存入：手里的金币全部存进这条天赋（天赋自己的那一项的 stored），取回由 amount 的 {of: stored} 算
static func _do_deposit(state: RunState, ctx: Context, _e: Dictionary) -> Array:
	var n := maxi(state.gold, 0)
	ctx.talent["stored"] = ctx.talent.get("stored", 0) + n
	state.gold -= n
	return [{"type": "gold", "gold": -n}] if n else []


## 随机获得另一条天赋的效果：quality 是品质
static func _check_random_talent(e: Dictionary) -> Array:
	return [] if e.get("quality") in [1, 2, 3] else ["random_talent 要写 quality（1、2、3）"]


## 从自己的天赋池里抽这一次能出、这个品质的另一条（不含这一类自己），拿出天赋池，记作这条天赋给的（事件做的记作那个事件给的）
static func _do_random_talent(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var id := state.talent_pool.draw(func(t): return TalentEngine.random_fits(state, t, e.quality, ctx.stage))
	if id == "":
		return []
	state.talent_pool.take(id)
	return TalentEngine.take(state, id, ctx.stage, {"kind": ctx.kind, "id": ctx.source})


## 下一次天赋的品质升降 amount 档（整数：正的升、负的降，品质在 1 到 3 之间）
static func _check_next_quality(e: Dictionary) -> Array:
	return [] if e.get("amount") is int else ["next_quality 的 amount 要是整数"]


static func _do_next_quality(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var next: int = ctx.stage  # 下一次天赋在 talent_order 里的下标
	if next >= state.talent_order.size():
		return []
	state.talent_order[next] = clampi(state.talent_order[next] + e.amount, 1, 3)
	return [{"type": "talent_quality", "stage": next + 1, "quality": state.talent_order[next]}]


## 给场上的牌打一条标签（存在牌上，例："每回合开始时，场上的角色战斗力永久 +1"）：{to, tag}，写法同全队的加成（TeamBonus）
static func _check_tag(e: Dictionary) -> Array:
	return TeamBonus.filter_errors(e.get("to", {}), true) + TeamBonus.tag_errors(e, 1)


## 符合 to 的场上的牌各加一条（同一来源同样的一条加次数）
static func _do_tag(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var tag := TeamBonus.tag_at(e.tag, 1, ctx.source)
	var events := []
	for place in TeamBonus.targets(TeamBonus.field(state), e.get("to", {})):
		events.append(state._add_tag([RunState.LINEUP, place[0]], tag))
	return events


## 对一片牌各做一次（docs/plans/target-items.md 第 4 节）：zone 是 lineup（场上的角色，解锁了的卡位）或 hand（手牌里的角色和单独的装备；
## 效果牌、角色身上装着的不算），act 是"对着一张牌做"的一种（{do, 参数}）。全场进化、手里的牌每回合变
static func _check_each(e: Dictionary) -> Array:
	if not e.get("zone") in [RunState.LINEUP, RunState.HAND]:
		return ["each 的 zone 要是 lineup 或 hand"]
	return act_problems(e.act) if e.get("act") is Dictionary else ["each 要写 act"]


## 按开始时的那几项一项一项做（做完一项可能合成，后面的位置会变，所以按项找它现在的位置；已经合掉的跳过；做不了的跳过）
static func _do_each(state: RunState, ctx: Context, e: Dictionary) -> Array:
	var items := []
	if e.zone == RunState.LINEUP:
		for k in state.slots():
			if state._kind(state.lineup_slots[k]) == "character":
				items.append(state.lineup_slots[k])
	else:
		items = state.hand.filter(func(item): return state._kind(item) in CardDB.TYPES)
	var events := []
	for item in items:
		var at := state.position_of(item)
		if at and aim(state, e.act, at) == "":
			events.append_array(act(state, e.act, at, ctx.source))
	return events


## 生命：amount 恢复（正）或扣掉（负）几点，cap 生命的上限加减几点（可以不写）；先改上限，生命在 0 和上限之间
static func _check_life(e: Dictionary) -> Array:
	if not e.get("amount") is int or not e.get("cap", 0) is int:
		return ["life 要写 amount（整数），可以写 cap（整数）"]
	return []


static func _do_life(state: RunState, _ctx: Context, e: Dictionary) -> Array:
	var cap: int = e.get("cap", 0)
	var before := state.life
	state.max_life = maxi(state.max_life + cap, 1)
	state.life = clampi(state.life + e.amount, 0, state.max_life)
	if state.life == before and cap == 0:
		return []
	var changed := {"type": "life", "change": state.life - before, "life": state.life}
	if cap:
		changed["max_life"] = state.max_life
	return [changed]


## 只恢复、不动上限时，生命满了就没有用
static func _ready_life(state: RunState, e: Dictionary) -> String:
	return "full" if e.amount > 0 and e.get("cap", 0) == 0 and state.life >= state.max_life else ""


## 卡包：从 packs（卡包的 id 或回合表的分组）里随机拿 count 个（每个分别抽；抽到分组再在组里抽一种），放进手牌
static func _check_pack(e: Dictionary) -> Array:
	var packs = e.get("packs")
	var groups := RunConfig.load_pack_groups()
	if not packs is Array or packs.is_empty() or packs.any(func(p): return not (groups.has(p) or p is String and ItemDB.has(p) and ItemDB.item(p).kind == "pack")):
		return ["pack 的 packs 要写几个卡包或分组"]
	return [] if e.get("count", DEFAULTS.count) is int and e.get("count", DEFAULTS.count) > 0 else ["count 要是正整数"]


static func _do_pack(state: RunState, _ctx: Context, e: Dictionary) -> Array:
	var groups: Dictionary = state.config.adventure.get("pack_groups", {})
	var events := []
	for n in e.get("count", DEFAULTS.count):
		var pack: String = e.packs[state.rng.randi_range(0, e.packs.size() - 1)]
		if groups.has(pack):
			pack = groups[pack][state.rng.randi_range(0, groups[pack].size() - 1)]
		events.append_array(state._gain(pack))
	return events


# ---- 对着一张牌做（docs/plans/target-items.md 第 3 节）----

static func _aim_any(_state: RunState, _e: Dictionary, _at: Array) -> String:
	return ""


## count 是正整数（置换摆几张、呼朋引伴给几张）
static func _check_count(e: Dictionary) -> Array:
	return [] if e.get("count") is int and e.count > 0 else ["count 要是正整数"]


## 复制：获得一张它的普通版（不带标签；角色是原卡，装备是同一件），凑齐三张照常合成
static func _act_copy(state: RunState, _e: Dictionary, at: Array, _source: String) -> Array:
	return state._gain(CardDB.base_id(state.item_at(at).card))


## 进化：变成高 1 星的随机一张（同类型；觉醒的还是觉醒的，标签、装备留着）。5★ 不能用
static func _aim_evolve(state: RunState, _e: Dictionary, at: Array) -> String:
	return "" if CardDB.card(state.item_at(at).card).star < 5 else "invalid"


static func _act_evolve(state: RunState, _e: Dictionary, at: Array, _source: String) -> Array:
	var card := CardDB.card(state.item_at(at).card)
	var id := _draw_card(state, {"type": card.type, "star": card.star + 1}, false, -1)
	return state._replace(at, id) if id != "" else []


## 重铸：变成同星级、同类型的另一张随机牌（觉醒的还是觉醒的，标签、装备留着）。这一局的卡池里没有别的同星级的不能用
static func _aim_reroll(state: RunState, _e: Dictionary, at: Array) -> String:
	var card := CardDB.card(state.item_at(at).card)
	var keep := _others(card)
	return "" if state.config.cards.any(func(id): return keep.call(id)) else "invalid"


static func _act_reroll(state: RunState, _e: Dictionary, at: Array, _source: String) -> Array:
	var card := CardDB.card(state.item_at(at).card)
	var id := _draw_card(state, {"type": card.type, "star": card.star}, false, -1, CardDB.base_id(card.id))
	return state._replace(at, id) if id != "" else []


## 同类型、同星级、不是这一张的
static func _others(card: Dictionary) -> Callable:
	var keep := CardPool.card_filter({"type": card.type, "star": card.star})
	var base := CardDB.base_id(card.id)
	return func(id): return keep.call(id) and id != base


## 置换：从牌库抽 count 种同类型、同星级的别的牌（觉醒的摆觉醒版），拿出牌库，放在待选的牌的最上面；它带上置换的标记，选中的原地换掉它
## （效果牌对角色用；事件"变化"角色、装备都行）。已经有一个置换没选完时、牌库里没有别的同星级的时不能用
static func _aim_swap(state: RunState, _e: Dictionary, at: Array) -> String:
	if state.pending_cards.any(func(offer): return offer.kind == "swap"):
		return "pending_cards"
	return "" if state.pool.has_any(_others(CardDB.card(state.item_at(at).card))) else "invalid"


static func _act_swap(state: RunState, e: Dictionary, at: Array, source: String) -> Array:
	var item := state.item_at(at)
	var awakened := CardDB.is_awakened(item.card)
	var cards := state.pool.draw_distinct(e.count, _others(CardDB.card(item.card)))
	if cards.is_empty():
		return []
	var shown := []
	for c in cards:
		var id := CardDB.form(c, awakened)
		state.pool.take(c, state._pooled(id))
		shown.append(id)
	item[RunState.SWAPPING] = true
	state.pending_cards.append({"kind": "swap", "item": source, "cards": shown})
	return [{"type": "offer", "kind": "swap", "item": source, "at": at, "cards": shown.duplicate()}]


## 熔炼（事件，pair）：两张同类型、同星级的牌换成高 1 星的 count 选 1：两张回牌库（角色身上的装备卸掉，角色留着），
## 从牌库抽 count 种同类型、高 1 星的（拿出牌库），放在待选的牌的最上面（{kind: event, event: source}），选中的进手牌。
## 5★、高 1 星的牌库里一张都没有的不能用
static func _aim_smelt(state: RunState, _e: Dictionary, at: Array) -> String:
	var card := CardDB.card(state.item_at(at).card)
	if card.star >= 5:
		return "invalid"
	return "" if state.pool.has_any(CardPool.card_filter({"type": card.type, "star": card.star + 1})) else "invalid"


static func _act_smelt(state: RunState, e: Dictionary, at: Array, source: String) -> Array:
	var card := CardDB.card(state.item_at(at[0]).card)
	# 手牌里的先拿后面的（拿掉一张，后面的下标会变）
	var order := at.duplicate()
	order.sort_custom(func(a, b): return a[0] == RunState.HAND and (b[0] != RunState.HAND or a[1] > b[1]))
	var events := []
	for place in order:
		events.append_array(state._lose(place, CardPool.RETURN))
	var cards := state.pool.draw_distinct(e.count, CardPool.card_filter({"type": card.type, "star": card.star + 1}))
	for c in cards:
		state.pool.take(c)
	state.pending_cards.append({"kind": "event", "event": source, "cards": cards})
	events.append({"type": "offer", "kind": "event", "event": source, "cards": cards.duplicate()})
	return events


## 打标签：tags 是几条标签（CardTags，不写 source：来源是这张效果牌），加在它自己身上（装备的加在装备上）
static func _check_tags(e: Dictionary) -> Array:
	var tags = e.get("tags")
	if not tags is Array or tags.is_empty() or tags.any(func(t): return not t is Dictionary or t.has("source")):
		return ["tags 要写几条标签（不写 source）"]
	var bad := []
	for tag in tags:
		bad.append_array(CardTags.problems(_with_source(tag, "item")))
	return bad


## 每一条都要加得上这张卡自己（CardTags.fits，不看装备：装备给的技能本来就不吃这种加成）：比如基础技能的加成要卡上有基础技能
static func _aim_tags(state: RunState, e: Dictionary, at: Array) -> String:
	var card := CardDB.card(state.item_at(at).card)
	return "" if e.tags.all(func(tag): return CardTags.fits(card, tag)) else "invalid"


static func _act_tags(state: RunState, e: Dictionary, at: Array, source: String) -> Array:
	return e.tags.map(func(tag): return state._add_tag(at, _with_source(tag, source)))


static func _with_source(tag: Dictionary, source: String) -> Dictionary:
	var out := tag.duplicate(true)
	out["source"] = source
	return out


## 见机行事：附加一个随机的、自己没有的时机。"自己有的"按角色自己的卡（两格时机）加上它身上已经带的时机的标签算，不看装备和全队的加成；
## 三个时机都有的不能用
static func _aim_random_timing(state: RunState, _e: Dictionary, at: Array) -> String:
	return "" if _missing_timings(state.item_at(at)) else "invalid"


static func _act_random_timing(state: RunState, _e: Dictionary, at: Array, source: String) -> Array:
	var missing := _missing_timings(state.item_at(at))
	return [state._add_tag(at, {"kind": "timing", "timing": missing[state.rng.randi_range(0, missing.size() - 1)], "source": source})]


static func _missing_timings(item: Dictionary) -> Array:
	var card := CardDB.card(item.card)
	var own := []
	for slot in CardDB.TIMING_SLOTS:
		if card.get(slot) is Array:
			own.append_array(card[slot])
	for tag in item.tags:
		if tag.kind == "timing":
			own.append(tag.timing)
	return CardDB.TIMINGS.filter(func(t): return not t in own)


## 呼朋引伴：获得 count 张和它有共同种族的随机角色，星级按现在等级的商店概率（刷不出来的星级不出）
static func _act_kin(state: RunState, e: Dictionary, at: Array, _source: String) -> Array:
	var races: Array = CardDB.card(state.item_at(at).card).races
	var events := []
	for n in e.count:
		var id := _draw_card(state, {"type": "character", "races": races}, false, 0)
		if id != "":
			events.append_array(state._gain(id))
	return events


# ---- 数量、给牌 ----

## 数量（写法见 amount_ok）
static func _amount(state: RunState, spec: Variant, ctx: Context) -> int:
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
			x = int(ctx.event.get("level", state.level))
		"star":
			x = CardDB.card(ctx.event.card).star if CardDB.has(ctx.event.get("card", "")) else 0
		"stored":
			x = ctx.talent.get("stored", 0)
		"field":
			x = TeamBonus.targets(TeamBonus.field(state), spec.get("to", {})).size()
	var n: int = floori(x / float(spec.get("step", DEFAULTS.step))) * spec.get("times", DEFAULTS.times) + spec.get("add", DEFAULTS.add)
	return mini(n, spec.max) if spec.has("max") else n


## 给牌的条件（filter，CardPool.filter_problems）、按数量算的星级（star）、按商店概率（odds）的问题
static func _filter_problems(e: Dictionary) -> Array:
	var where = e.get("filter", {})
	var bad := CardPool.filter_problems(where)
	if bad:
		return bad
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
## 牌库里没有了照样给（不够就欠着）：在这一局卡池里符合的牌中均匀抽。一张都不符合是 ""。exclude 是不要的那一种
static func _draw_card(state: RunState, where: Dictionary, awakened: bool, odds: int, exclude := "") -> String:
	var keep := _card_keep(where, awakened)
	if odds >= 0:
		var table := state.odds_at(mini(state.level + odds, RunState.MAX_LEVEL))
		var star := state.pool.draw_table(table, func(s): return state.pool.has_any(_card_keep(_with_star(where, s + 1), awakened))) + 1
		if star > 0:
			keep = _card_keep(_with_star(where, star), awakened)
	if exclude != "":
		var wanted := keep
		keep = func(id): return wanted.call(id) and id != exclude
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
