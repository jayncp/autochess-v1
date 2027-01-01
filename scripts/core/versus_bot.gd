class_name VersusBot
extends RunBot
## 多人的人机的新策略（迭代中，docs/plans/bot-heuristic-log.md）。一步一步做：每次 next 看一眼现在的样子，挑这一刻最该做的一件事，
## 时间按真人的账走（BotClock）。牌好不好、怎么站都用纸面的估算（BotSense）比，不试打。
##
## 一回合的先后：选天赋、选牌、用效果牌 → 手牌里有用的上场 → 逛商店（买、升级、刷新，直到不想花了）→ 调装备和站位 → 卖掉没用的 → 准备。
## 时间快不够时（TIDY_TIME）不逛了，直接去调站位。
##
## 牌按原价卖得回来，所以买牌不算花钱，只是占着金币（少吃利息）；真花掉的只有刷新和升级。刷新、升级花完要留下 floor_gold：
## 平时留着吃利息，快死了、到了后期就不留了。

## 性格和打法的参数（以后每个人机由种子抽一组）
const DEFAULTS := {
	"save": 30,  # 平时留多少金币吃利息
	"burst": 14,  # 第几回合起不留了
	"panic": 3.0,  # 照现在这样输，只剩这么几个回合的生命时也不留了
	"levels": [0, 2, 4, 6, 8, 11, 14],  # 第几回合起想升到 2、3…7 级（第一个不用）
	"price": 0.008,  # 占着 1 金币要换来阵容强多少（相对的）
	"bench": 4,  # 手牌里最多留几张凑合成的
	"pair": 0.2,  # 凑到两张时，合成之后的好处先算几成
}
## 剩下的时间不够这么多秒就不逛商店了，留给调站位
const TIDY_TIME := 10.0
## 换装备、调站位要强这么多才动手（相对的）：一步、几步的
const WORTH_MOVE := 0.01
const WORTH_TRADE := 0.025

var clock: BotClock
var traits := {}
var _queue: Array[Callable] = []
## 逛完了
var _shopped := false


func _init(run: VersusRun, seat: int, changes := {}, slow := 1.0) -> void:
	super(run.seats[seat].state)
	traits = DEFAULTS.merged(changes, true)
	clock = BotClock.new(run, seat, slow)


func begin(field := false) -> void:
	super(field)
	_queue = []
	_shopped = false
	clock.charge("start")
	if state.talent_offer():
		clock.charge("read_talents")


func pause(rng: RandomNumberGenerator) -> float:
	return clock.pause(rng)


func next() -> bool:
	return clock.has_time() and _act()


func _act() -> bool:
	if _queue:
		return _queue.pop_front().call()
	if state.waiting():
		return _resolve_one() if state.talent_offer() or state.card_offer().is_empty() else _pick_card()
	for i in state.hand.size():
		if _use_item(i):
			return true
	if _strip() or _field():
		return true
	if not _shopped:
		if clock.left() > TIDY_TIME * clock.slow and (_buy() or _level() or _refresh()):
			return true
		_shopped = true
	return _arrange() or _clear_hand()


# ---- 阵容的估算 ----

## 场上的角色，从前往后：[{at: 第几格, item, team: 全队加成给它的标签, unit: BotSense.unit}]
func _units() -> Array:
	var team := TeamBonus.tags(state)
	var out := []
	for i in state.slots():
		var item: Dictionary = state.lineup_slots[i]
		if item:
			out.append({"at": i, "item": item, "team": team.get(i, []), "unit": _look(item, item.equip, team.get(i, []))})
	return out


## 角色 item 带着装备 equip（一项，没有是 {}）的样子
func _look(item: Dictionary, equip: Dictionary, team := []) -> Dictionary:
	return BotSense.unit(item.card, equip.get("card", ""), item.tags + team, equip.get("tags", []))


static func _worth(units: Array) -> float:
	return BotSense.worth(units.map(func(u): return u.unit))


## 把第 k 个换成 unit 之后值多少
static func _worth_with(units: Array, k: int, unit: Dictionary) -> float:
	var list := units.map(func(u): return u.unit)
	list[k] = unit
	return BotSense.worth(list)


## 一张角色（一项）上场最多让阵容值多少：{value, at: 放到哪一格, drop: 换下来的角色的 id（空位是 ""）}。换下来的人的装备留给它
## （规则上他带着装备一起回手牌，由 _strip 拆下来，再重新给）
func _best_place(units: Array, item: Dictionary) -> Dictionary:
	var empty := state.first_empty_slot()
	if empty >= 0:
		var bare := _look(item, item.equip)
		var list := units.map(func(u): return u.unit)
		var best := 0.0
		for k in [0, list.size() / 2, list.size()]:  # 站位以后还会调，按放得好的算
			var trial := list.duplicate()
			trial.insert(k, bare)
			best = maxf(best, BotSense.worth(trial))
		return {"value": best, "at": empty, "drop": ""}
	var found := {"value": 0.0, "at": -1, "drop": ""}
	for k in units.size():
		var value := _worth_with(units, k, _look(item, item.equip if item.equip else units[k].item.equip, units[k].team))
		if value > found.value:
			found = {"value": value, "at": units[k].at, "drop": units[k].item.card}
	return found


## 一件装备（一项）给谁最好：{value, at, drop: 换下来的装备的 id}
func _best_host(units: Array, equip: Dictionary) -> Dictionary:
	var found := {"value": 0.0, "at": -1, "drop": ""}
	for k in units.size():
		var value := _worth_with(units, k, _look(units[k].item, equip, units[k].team))
		if value > found.value:
			found = {"value": value, "at": units[k].at, "drop": RunState.equip_id(units[k].item)}
	return found


## 再拿到一张 id 有多好：{gain: 阵容强多少（相对的）, at: 放到场上哪一格（-1 放手牌）, cost: 卖掉换下来的之后占几金币}
func appraise(id: String, price: int) -> Dictionary:
	var units := _units()
	var now := _worth(units)
	var item := RunState.new_item(id)
	if CardDB.card(id).type == "equipment":
		var host := _best_host(units, item)
		if host.at < 0:
			return {"gain": 0.0, "at": -1, "cost": price}
		return {"gain": host.value / now - 1, "at": host.at, "cost": price - (state.sell_price(host.drop) if host.drop else 0)}
	var copies := _plain(id)
	if copies == 2:
		return {"gain": _merged(units, id) / now - 1 + 0.01, "at": -1, "cost": price}
	var place := _best_place(units, item)
	var gain: float = place.value / now - 1
	var out := {"gain": gain, "at": place.at, "cost": price - (state.sell_price(place.drop) if place.drop else 0)}
	if copies == 1 and _bench().size() < traits.bench:  # 凑成一对：上不了场也可以先留着
		var hope: float = (_merged(units, id) / now - 1) * traits.pair
		if hope > maxf(gain, 0):
			return {"gain": hope, "at": -1, "cost": price}
		out.gain += hope
	return out


## 合成觉醒的之后阵容值多少：场上有一张就原地变，没有就按最好的放法
func _merged(units: Array, id: String) -> float:
	var awake := CardDB.awakened_id(id)
	if awake == "":
		return 0.0
	var held := units.filter(func(u): return u.item.card == id)
	if held.is_empty():
		return _best_place(units, RunState.new_item(awake)).value
	var list := []
	for u in units:
		if u == held[0]:
			list.append(BotSense.unit(awake, RunState.equip_id(u.item), u.item.tags + u.team, u.item.equip.get("tags", [])))
		elif not u in held:
			list.append(u.unit)
	return BotSense.worth(list)


## 普通的（没觉醒的）有几张
func _plain(id: String) -> int:
	return (state.hand + state.lineup_slots).filter(func(item): return item.get("card", "") == id).size()


## 手牌里的角色
func _bench() -> Array:
	return state.hand.filter(func(item): return _is(item, "character"))


static func _is(item: Dictionary, type: String) -> bool:
	return CardDB.has(item.get("card", "")) and CardDB.card(item.card).type == type


# ---- 上场 ----

## 手牌里的角色带着装备（刚换下来的）：用不上的卖掉，留着的拆开，装备好给别人
func _strip() -> bool:
	for i in state.hand.size():
		var item: Dictionary = state.hand[i]
		if _is(item, "character") and item.equip:
			if _junk(item) and state.can_sell([RunState.HAND, i]) == "":
				return _do("卖 %s" % CardDB.card_name(item.card), _op("sell", [[RunState.HAND, i]]))
			return _do("拆下装备", _op("split", [i]))
	return false


## 带着成长装备
static func _growing(item: Dictionary) -> bool:
	return item.equip and _grows(item.equip.card)


## 手牌里能让阵容变强的角色、装备放上去：挑好处最大的一张
func _field() -> bool:
	var units := _units()
	var now := _worth(units)
	var best := {}
	for i in state.hand.size():
		var item: Dictionary = state.hand[i]
		var place := {}
		if _is(item, "character"):
			place = _best_place(units, item)
		elif _is(item, "equipment"):
			if _grows(item.card):  # 成长装备纸面上看不出来，照 RunBot 的给法
				var host := grow_host()
				place = {"value": now * 1.5 if host >= 0 else 0.0, "at": host}
			else:
				place = _best_host(units, item)
				if place.at >= 0 and _growing(state.lineup_slots[place.at]):
					continue
		else:
			continue
		if place.at >= 0 and place.value > now * (1 + WORTH_MOVE) and place.value > best.get("value", 0.0):
			best = place.merged({"hand": i})
	return best and _do("上场 %s" % CardDB.card_name(state.hand[best.hand].card), _op("drop", [[RunState.HAND, best.hand], [RunState.LINEUP, best.at]]))


# ---- 花钱 ----

## 商店里最划算的一张
func _buy() -> bool:
	var best := {}
	for slot in state.shop.size():
		if state.shop[slot] == "" or state.can_buy(slot) != "":
			continue
		var look := appraise(state.shop[slot], state.buy_cost(state.shop[slot]))
		var score: float = look.gain - traits.price * maxf(look.cost, 0.0)
		if score > best.get("score", 0.0):
			best = look.merged({"score": score, "slot": slot})
	if best.is_empty():
		return false
	var to := [RunState.LINEUP, best.at] if best.at >= 0 else [RunState.HAND, state.hand.size()]
	return _do("买 %s" % CardDB.card_name(state.shop[best.slot]), _op("drop", [[RunState.SHOP, best.slot], to]))


## 刷新、升级花完至少留这么多金币
func floor_gold() -> int:
	var loss := state.turn + 6.0  # 输一场大约扣多少
	if state.turn >= traits.burst or state.life <= loss * traits.panic:
		return 0
	return traits.save


func _level() -> bool:
	if state.level >= traits.levels.size() or state.turn < traits.levels[state.level] or state.can_buy_level() != "":
		return false
	return state.gold - state.level_cost() >= mini(floor_gold(), 10) and _do("升级", _op("buy_level"))


func _refresh() -> bool:
	return state.can_refresh() == "" and state.gold - state.refresh_cost() >= floor_gold() and _do("刷新", _op("refresh"))


# ---- 收拾 ----

## 装备换人、两个人换位置：挑好处最大的一样。装备互换要几步，排进 _queue
func _arrange() -> bool:
	var units := _units()
	var now := _worth(units)
	var list := units.map(func(u): return u.unit)
	var best := now * (1 + WORTH_MOVE)
	var pick := []
	for i in units.size():
		for j in range(i + 1, units.size()):
			var trial := list.duplicate()
			trial[i] = list[j]
			trial[j] = list[i]
			var value := BotSense.worth(trial)
			if value > best:
				best = value
				pick = ["swap", i, j]
			var a: Dictionary = units[i].item
			var b: Dictionary = units[j].item
			if a.equip.is_empty() and b.equip.is_empty() or _growing(a) or _growing(b):
				continue
			trial = list.duplicate()
			trial[i] = _look(a, b.equip, units[i].team)
			trial[j] = _look(b, a.equip, units[j].team)
			value = BotSense.worth(trial)
			if value - now * WORTH_TRADE > best - now * WORTH_MOVE:
				best = value
				pick = ["trade", i, j]
	if pick.is_empty():
		return false
	var at: int = units[pick[1]].at
	var to: int = units[pick[2]].at
	if pick[0] == "swap":
		return _do("换位置", _op("drop", [[RunState.LINEUP, at], [RunState.LINEUP, to]]))
	if units[pick[1]].item.equip.is_empty():
		var held := at
		at = to
		to = held
	# 卸下 at 的，装到 to 身上，换下来的那件（在手牌里同一个位置）再给 at
	var swap_back: bool = not state.lineup_slots[to].equip.is_empty()
	var hand := state.hand.size()
	_queue = [func(): return _do("换装备", _op("drop", [[RunState.HAND, hand], [RunState.LINEUP, to]]))]
	if swap_back:
		_queue.append(func(): return _do("换装备", _op("drop", [[RunState.HAND, hand], [RunState.LINEUP, at]])))
	return _do("卸下装备", _op("unequip", [at]))


## 卖掉手牌里用不上的：凑不成对的角色、没人要的装备
func _clear_hand() -> bool:
	for i in range(state.hand.size() - 1, -1, -1):
		var item: Dictionary = state.hand[i]
		if _junk(item) and state.can_sell([RunState.HAND, i]) == "":
			return _do("卖 %s" % CardDB.card_name(item.card), _op("sell", [[RunState.HAND, i]]))
	return false


## 手牌里的这张用不上：能上场的都上过了，所以装备、觉醒的、凑不成对的角色都是
func _junk(item: Dictionary) -> bool:
	if _is(item, "equipment"):
		return not _grows(item.card)
	return _is(item, "character") and (CardDB.is_awakened(item.card) or _plain(item.card) < 2)


# ---- 选 ----

## 待选的牌：选让阵容最强的
func _pick_card() -> bool:
	var cards: Array = state.card_offer().cards
	var best := 0
	var top := -INF
	for k in cards.size():
		var gain: float = appraise(cards[k], 0).gain if CardDB.has(cards[k]) else 0.0
		if gain > top:
			top = gain
			best = k
	return _do("选 %s" % CardDB.card_name(cards[best]), _op("choose_card", [best]))


## 拍卖：不超过卡价、付得起的里面好处最大的
func pick_bid(cards: Array, _taste := 0) -> Array:
	var best := []
	var top := 0.0
	for i in cards.size():
		var c: Dictionary = cards[i]
		if c.open and c.price <= CardDB.card(c.card).star and (c.price == 0 or c.price <= state.gold):
			var score: float = appraise(c.card, c.price).gain - traits.price * c.price
			if score > top:
				top = score
				best = [i, c.price]
	return best


func _op(op: String, args := []) -> RunState.Outcome:
	var out := super(op, args)
	if out.ok():
		clock.charge(op)
	return out
