class_name RunState
extends RefCounted
## 对局状态（docs/plans/run-state.md）：一局里"备战"那一半的状态和规则：金币、经验、等级、牌库、商店、手牌、队列。
## 纯逻辑，不依赖场景；界面只读它、向它发操作，不直接改里面的数组。规则见 docs/design/economy.md。
##
## 操作（refresh、buy、buy_level、sell……）先检查能不能做：不能做什么都不改，返回的 Outcome 带原因；
## 能做就改状态，Outcome 带"发生了什么"的列表。查询（can_*、*_cost、interest……）不改状态；
## 界面显示的数、能不能的判断、实际扣的钱问的是同一个函数，改数的条目（3.7）只在 stat、weight 里算。
##
## 一张牌：手牌和队列里的一项是字典 {card, equip}（没带装备时 equip 是 ""；单独的装备牌是 {card: 装备 id, equip: ""}）。
## 搬动时整个字典搬（以后的永久加成是另一个键）。觉醒的牌存的就是 xxx_awakened 这个 id。
## 位置写成 [区域, 下标]，区域是 HAND、LINEUP、SHOP。
##
## 原因（Outcome.reason）：
## - no_gold：金币不够（花完会低于金币的下限）
## - blocked：这个操作现在不能做（在 blocked 里）
## - max_level：已经满级
## - empty：这个位置没有牌
## - unknown：认不出的牌（以后的道具牌），只能挪顺序
## - same：已经是这样了
##
## 发生了什么（Outcome.events，每件事一个字典，type 是种类；card 是卡牌 id，位置是 [区域, 下标]）：
## - round {turn}：进入一个回合
## - interest {gold}：利息（按上一回合结束时的金币）
## - income {gold}：每回合的金币
## - xp {amount}：每回合的经验
## - level_up {level, source, cost}：升到几级；source 是 xp（经验够了自动升）或 buy（买的，cost 是花了多少）
## - free_refreshes {count}：得到几次免费刷新
## - refresh {source, cost, shop}：商店换了一批；source 是 auto（进入回合）、manual（花钱）、free（用了免费次数）
## - lock {locked}：锁定、解锁商店
## - buy {slot, card, cost}：买了商店第 slot 格
## - sell {card, from, price}：卖了一张牌
## - gain {card, to}：得到一张牌（买来的、给的），放在 to
## - lose {card, from, to}：失去一张牌，to 是去向（CardPool.RETURN 回牌库、CardPool.REMOVE 这一局移除）
## - unequip {card, from, to}：装备离开角色，变成手牌里的一张

const VERSION := 1
const MAX_LEVEL := 7
## 队列固定 7 格，按等级解锁前几格
const LINEUP_SIZE := 7
## 一张觉醒的牌按几张原卡算（牌库、卖出）
const AWAKENED_COPIES := 3
const HAND := "hand"
const LINEUP := "lineup"
const SHOP := "shop"
## 改数的条目能改的数（3.7）。花费：取整后不低于 0，几个固定值取小的
const COSTS := ["refresh_cost", "level_cost", "buy_cost"]
## 收入和别的整数：几个固定值取大的。round_free_refreshes 是每回合给几次免费刷新（平时 0）
const GAINS := ["sell_price", "round_gold", "round_xp", "interest", "interest_cap", "slots", "round_free_refreshes"]
## 权重（不取整）：odds_1 … odds_5 是商店一格出各星级的权重
const ODDS := ["odds_1", "odds_2", "odds_3", "odds_4", "odds_5"]
const OPS := ["add", "mul", "set"]


## 一个操作的结果：reason 不为空就是没做（原因见文件开头），events 是发生了什么
class Outcome:
	var reason := ""
	var events: Array = []

	func _init(why := "", happened: Array = []) -> void:
		reason = why
		events = happened

	func ok() -> bool:
		return reason == ""


var config: RunConfig
## 回合，从 1 起（0 是还没开局）
var turn := 0
var gold := 0
var xp := 0
var level := 1
## 按玩家存的数：开局时从设定里复制的经济规则（data/economy.json 的字段），规则只读这一份，以后天赋改它
var economy := {}
## 金币的下限：花完不能低于它（平时 0）
var gold_floor := 0
## 改数的条目（3.7）：每条 {stat, op, value}，stat 见 COSTS、GAINS、ODDS，op 是 add（加减）、mul（乘除）、set（变为固定值）
var modifiers: Array = []
## 不能做的操作：refresh、buy、level_up、sell（平时是空的）
var blocked: Array = []
var pool: CardPool
## 商店：角色格在前、装备格在后，每格是卡牌 id 或 ""（买走了、刷不出）
var shop: Array = []
## 这一批刷出来时每格这种牌在牌库里的张数（含商店里的，买了不变；界面的"▮B/C"）
var shop_stock: Array = []
var locked := false
## 免费刷新的次数，手动刷新时先用它
var free_refreshes := 0
## 手牌：有顺序，没有上限，每项一张牌（见文件开头）
var hand: Array = []
## 队列：LINEUP_SIZE 格，每格是 {}（空）或一个角色（可以带装备），中间可以空着
var lineup_slots: Array = []
## 玩家自己的随机数（以后的天赋池、随机金币）；牌库的在 pool 里
var rng := RandomNumberGenerator.new()


func _init(run_config: RunConfig) -> void:
	config = run_config
	economy = config.economy.duplicate(true)
	gold = int(economy.start_gold)
	pool = CardPool.new(config.full_pool(), hash([config.rng_seed, "pool"]))
	rng.seed = hash([config.rng_seed, "player"])
	for i in LINEUP_SIZE:
		lineup_slots.append({})


# ---- 数值（3.7）----

## 一个整数被改过之后是多少：先加减、再乘除、取整一次（四舍五入、半数进一；花费最低是 0），
## 有"变为固定值"的最后盖掉（几个时取对玩家有利的：花费取小的，别的取大的）。和条目的先后无关
func stat(name: String, base: float) -> int:
	var parts := _modified(name, base)
	var value := floori(parts[0] + 0.5 + 1e-9)
	if name in COSTS:
		value = maxi(value, 0)
	if parts[1]:
		value = int(parts[1].min() if name in COSTS else parts[1].max())
	return value


## 一个权重被改过之后是多少：同 stat，但不取整，不低于 0
func weight(name: String, base: float) -> float:
	var parts := _modified(name, base)
	return maxf(parts[1].max() if parts[1] else parts[0], 0.0)


## [加减、乘除之后的数, 固定值的列表]
func _modified(name: String, base: float) -> Array:
	var add := 0.0
	var times := 1.0
	var fixed := []
	for m in modifiers:
		if m.stat != name:
			continue
		match m.op:
			"add":
				add += m.value
			"mul":
				times *= m.value
			"set":
				fixed.append(m.value)
	return [(base + add) * times, fixed]


# ---- 价格和收入的出口（界面显示、能不能、实际扣钱都问这里）----

## 买一张牌的价格（原价是星级）
func buy_cost(id: String) -> int:
	return stat("buy_cost", CardDB.card(id).star)


## 卖一张牌得多少（觉醒的是 3 倍）
func sell_price(id: String) -> int:
	return stat("sell_price", int(economy.sell) * _copies(id))


## 手动刷新一次的价格；有免费次数时是 0
func refresh_cost() -> int:
	return 0 if free_refreshes > 0 else stat("refresh_cost", int(economy.refresh))


## 升一级的价格：升到下一级还差的经验（1 金币 1 点）；满级是 0
func level_cost() -> int:
	return 0 if level >= MAX_LEVEL else stat("level_cost", xp_needed() - xp)


## 升到下一级一共要的经验（满级是 0）
func xp_needed() -> int:
	return 0 if level >= MAX_LEVEL else int(economy.xp[level - 1])


## 进入下一回合时的利息（按现在手里的金币）：每满 interest_step 给 1 个，不超过上限
func interest() -> int:
	return stat("interest", mini(floori(maxi(gold, 0) / float(economy.interest_step)), interest_cap()))


func interest_cap() -> int:
	return stat("interest_cap", int(economy.interest_cap))


## 离下一档利息还差几金币；已经到上限是 0
func interest_gap() -> int:
	var step := int(economy.interest_step)
	var tiers := floori(maxi(gold, 0) / float(step))
	return 0 if tiers >= interest_cap() else (tiers + 1) * step - gold


## 每回合给的金币
func round_gold() -> int:
	return stat("round_gold", int(economy.round_gold))


## 每回合给的经验（满级不再给）
func round_xp() -> int:
	return 0 if level >= MAX_LEVEL else stat("round_xp", int(economy.round_xp))


## 上阵人数：解锁了队列的前几格
func slots() -> int:
	return clampi(stat("slots", int(economy.slots[level - 1])), 0, LINEUP_SIZE)


## 现在的等级商店一格出各星级的权重（1★ … 5★）
func shop_odds() -> Array:
	var odds := []
	for star in 5:
		odds.append(weight(ODDS[star], economy.odds[level - 1][star]))
	return odds


## 花 cost 之后不低于金币的下限
func can_afford(cost: int) -> bool:
	return gold - cost >= gold_floor


# ---- 查询 ----

## 自己有几张这种牌（场上加手牌；觉醒的算 3 张，角色带的装备也算）
func owned(id: String) -> int:
	var base := CardDB.base_id(id)
	var count := 0
	for item in hand + lineup_slots:
		if _kind(item) != "" and CardDB.base_id(item.card) == base:
			count += _copies(item.card)
		if item.get("equip", "") == base:
			count += 1
	return count


## 一种牌一共几张（界面的"▮B/C"的 C）
func total_copies(id: String) -> int:
	return config.copies(id)


func can_refresh() -> String:
	if "refresh" in blocked:
		return "blocked"
	return "" if can_afford(refresh_cost()) else "no_gold"


func can_buy(slot: int) -> String:
	if slot < 0 or slot >= shop.size() or shop[slot] == "":
		return "empty"
	if "buy" in blocked:
		return "blocked"
	return "" if can_afford(buy_cost(shop[slot])) else "no_gold"


func can_buy_level() -> String:
	if "level_up" in blocked:
		return "blocked"
	if level >= MAX_LEVEL:
		return "max_level"
	return "" if can_afford(level_cost()) else "no_gold"


func can_sell(at: Array) -> String:
	var item := item_at(at)
	if item.is_empty() or at[0] == SHOP:
		return "empty"
	if _kind(item) == "":
		return "unknown"
	return "blocked" if "sell" in blocked else ""


## 一个位置上的牌（没有是 {}；商店的是 {card, equip: ""}）
func item_at(at: Array) -> Dictionary:
	var list := _zone(at[0])
	var i: int = at[1]
	if i < 0 or i >= list.size():
		return {}
	if at[0] == SHOP:
		return {"card": list[i], "equip": ""} if list[i] != "" else {}
	return list[i]


## 交给战斗：BattleSim 要的 [[角色 id, 装备 id], ...]，只算解锁了的卡位，空格去掉、后面的往前补
func lineup() -> Array:
	var units := []
	for i in slots():
		var unit: Dictionary = lineup_slots[i]
		if not unit.is_empty():
			units.append([unit.card, unit.equip])
	return units


# ---- 操作 ----

## 进入下一个回合。第 1 回合（开局）：商店刷一批。
## 第 2 回合起：先按上一回合结束时的金币给利息，再发每回合的金币和经验（够了自动升级）、免费刷新的次数；
## 商店没锁就免费换一批，锁了就不换，然后解锁
func start_round() -> Outcome:
	var events := []
	turn += 1
	events.append({"type": "round", "turn": turn})
	if turn > 1:
		var bonus := interest()
		if bonus:
			gold += bonus
			events.append({"type": "interest", "gold": bonus})
		var income := round_gold()
		if income:
			gold += income
			events.append({"type": "income", "gold": income})
		events.append_array(_gain_xp(round_xp()))
		var free := stat("round_free_refreshes", 0)
		if free > 0:
			free_refreshes += free
			events.append({"type": "free_refreshes", "count": free})
	if locked:
		locked = false
		events.append({"type": "lock", "locked": false})
	else:
		_refill()
		events.append({"type": "refresh", "source": "auto", "cost": 0, "shop": shop.duplicate()})
	return Outcome.new("", events)


## 手动刷新：有免费次数先用免费的，否则花刷新价格；先把商店里剩下的放回牌库再抽。刷新后不再锁定
func refresh() -> Outcome:
	var why := can_refresh()
	if why:
		return Outcome.new(why)
	var events := []
	var cost := refresh_cost()
	var source := "manual"
	if free_refreshes > 0:
		free_refreshes -= 1
		source = "free"
	gold -= cost
	_refill()
	events.append({"type": "refresh", "source": source, "cost": cost, "shop": shop.duplicate()})
	if locked:
		locked = false
		events.append({"type": "lock", "locked": false})
	return Outcome.new("", events)


## 锁定、解锁商店：锁定后下一回合不换
func set_locked(on: bool) -> Outcome:
	if locked == on:
		return Outcome.new("same")
	locked = on
	return Outcome.new("", [{"type": "lock", "locked": on}])


## 买商店第 slot 格，放进手牌末尾；买走的格子空着，不补
func buy(slot: int) -> Outcome:
	var why := can_buy(slot)
	if why:
		return Outcome.new(why)
	var id: String = shop[slot]
	var cost := buy_cost(id)
	gold -= cost
	shop[slot] = ""
	var events: Array = [{"type": "buy", "slot": slot, "card": id, "cost": cost}]
	hand.append({"card": id, "equip": ""})
	events.append({"type": "gain", "card": id, "to": [HAND, hand.size() - 1]})
	return Outcome.new("", events)


## 买一整级：花"升到下一级还差的经验"，升级不刷新商店
func buy_level() -> Outcome:
	var why := can_buy_level()
	if why:
		return Outcome.new(why)
	var cost := level_cost()
	gold -= cost
	xp = 0
	level += 1
	return Outcome.new("", [{"type": "level_up", "level": level, "source": "buy", "cost": cost}])


## 卖一张手牌或场上的牌：得卖出价格，牌回牌库（觉醒的 3 张）；带着的装备留下，变成手牌里的一张
func sell(at: Array) -> Outcome:
	var why := can_sell(at)
	if why:
		return Outcome.new(why)
	var id: String = item_at(at).card
	var price := sell_price(id)
	gold += price
	var events: Array = [{"type": "sell", "card": id, "from": at, "price": price}]
	events.append_array(_lose(at, CardPool.RETURN))
	return Outcome.new("", events)


# ---- 内部 ----

func _zone(zone: String) -> Array:
	match zone:
		HAND:
			return hand
		LINEUP:
			return lineup_slots
	return shop


## 一项是什么：character、equipment，认不出的是 ""
func _kind(item: Dictionary) -> String:
	var id = item.get("card")
	return CardDB.card(id).type if id is String and CardDB.has(id) else ""


## 一张牌在牌库里算几张：觉醒的 3 张，别的 1 张
func _copies(id: String) -> int:
	return AWAKENED_COPIES if CardDB.is_awakened(id) else 1


## 商店换一批：先把剩下的放回牌库，再一格一格抽（每格先按等级的概率定星级，没牌的星级去掉、其余按比例放大；
## 再从这个星级、这个类型还剩的牌里按剩余张数抽一张拿出牌库）。都没牌那一格才空着
func _refill() -> void:
	for id in shop:
		if id != "":
			pool.put(id)
	shop = []
	var odds := shop_odds()
	for type in CardDB.TYPES:
		for i in int(economy.shop[type]):
			var star := pool.draw_table(odds, func(s): return pool.has_any(CardPool.card_filter({"type": type, "star": s + 1}))) + 1
			var id := pool.draw(CardPool.card_filter({"type": type, "star": star})) if star > 0 else ""
			if id != "":
				pool.take(id)
			shop.append(id)
	shop_stock = shop.map(func(id): return pool.left(id) + shop.count(id) if id != "" else 0)


## 得到经验，够了自动升级（可以连升几级）
func _gain_xp(amount: int) -> Array:
	if amount <= 0:
		return []
	var events: Array = [{"type": "xp", "amount": amount}]
	xp += amount
	while level < MAX_LEVEL and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		events.append({"type": "level_up", "level": level, "source": "xp", "cost": 0})
	if level >= MAX_LEVEL:
		xp = 0
	return events


## 把一张牌从手牌或场上拿走，按去向放回牌库或这一局移除（觉醒的 3 张）；带着的装备留在手牌：
## 原来在手牌的放在原处，在场上的放在手牌末尾
func _lose(at: Array, to: String) -> Array:
	var item := item_at(at)
	var events: Array = [{"type": "lose", "card": item.card, "from": at, "to": to}]
	pool.put(CardDB.base_id(item.card), _copies(item.card), to)
	var spare: Dictionary = {"card": item.equip, "equip": ""} if item.get("equip", "") != "" else {}
	if at[0] == LINEUP:
		lineup_slots[at[1]] = {}
		if spare:
			hand.append(spare)
			events.append({"type": "unequip", "card": spare.card, "from": at, "to": [HAND, hand.size() - 1]})
	else:
		hand.remove_at(at[1])
		if spare:
			hand.insert(at[1], spare)
			events.append({"type": "unequip", "card": spare.card, "from": at, "to": [HAND, at[1]]})
	return events
