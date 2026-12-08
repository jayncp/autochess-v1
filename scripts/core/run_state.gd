class_name RunState
extends RefCounted
## 对局状态（docs/plans/run-state.md）：一局里"备战"那一半的状态和规则：金币、经验、等级、牌库、商店、手牌、队列、待选的队列、生命。
## 纯逻辑，不依赖场景；界面只读它、向它发操作，不直接改里面的数组。规则见 docs/design/economy.md。
##
## 操作（refresh、buy、buy_level、sell、drop……）先检查能不能做：不能做什么都不改，返回的 Outcome 带原因；
## 能做就改状态，Outcome 带"发生了什么"的列表。查询（can_*、*_cost、interest……）不改状态；
## 界面显示的数、能不能的判断、实际扣的钱问的是同一个函数，改数的条目（3.7）只在 stat、weight 里算。
## 摆阵的每种拖放都是 drop(从哪, 到哪)（docs/plans/run-state.md 3.3 的表）；以后卡包、天赋、事件给牌、收牌、
## 换牌走 gain、lose、replace 这三个入口（3.8），买、卖也走它们里面的同一套。手里的牌变多之后都检查三张合成。
##
## 一张牌：手牌和队列里的一项是字典 {card, equip}（没带装备时 equip 是 ""；单独的装备牌是 {card: 装备 id, equip: ""}）。
## 搬动时整个字典搬（以后的永久加成是另一个键）。觉醒的牌存的就是 xxx_awakened 这个 id。
## 效果牌（ItemDB：卡包、快速升级、清仓；docs/plans/adventure-logic.md 3.6）也是手牌里的一项 {card: 效果牌 id, equip: ""}：
## 只能待在手牌里挪顺序，不能上场、不能当装备、不参与合成、不能卖，整理手牌时排在最后；use 用掉它。
## 位置写成 [区域, 下标]，区域是 HAND、LINEUP、SHOP。放进手牌时下标是放好之后的位置，超出范围就放在末尾。
##
## 待选的队列 pending（3.5）：等玩家决定的事，排在前面的先处理。三种：
## - pack：打开了的卡包摆出来的几张，choose 选一张；
## - pick：天赋给的"从几张里选 1 张"，choose 选一张（拿 gain 张）；
## - talent：天赋，3 个位置，每个位置上面一张明的、下面盖着的；discard 删掉最上面那张，choose 选最上面那张。
## 摆出来的牌、天赋算已经从牌库、天赋池拿出，没选的放回。队列不空时商店用不了（刷新、买、锁定），摆阵、卖、升级照常。
## 生命（life、max_life）的上限和每次扣多少由流程（AdventureRun）给，打完一场之后的事在 after_battle 里。
##
## 天赋（3.9，定义和效果的写法见 TalentDB）：每个玩家一个天赋池；流程在天赋的回合调 offer_talents 摆出 6 张。
## 选了的记在 talents，效果有一个入口：每个操作做完之后，天赋看这个操作"发生了什么"（_react），该触发的做掉，
## 做出来的事也接着看。一直生效的（改数、金币的下限、不能做的操作）选的时候加上。
##
## 原因（Outcome.reason）：
## - no_gold：金币不够（花完会低于金币的下限）
## - blocked：这个操作现在不能做（在 blocked 里）
## - max_level：已经满级（快速升级：超过了能用的等级）
## - empty：这个位置没有牌；待选的队列是空的（或者队首不是天赋，不能删）
## - unknown：效果牌或认不出的牌（只能在手牌里挪顺序），或者不是卡牌的 id
## - pending：待选的队列里有没选完的，商店用不了
## - no_cards：卡包的条件在牌库里一张都抽不出（牌不消耗）；天赋池里没有这一次能出的
## - no_units：场上没有角色（清仓）
## - last：天赋只剩 1 张，不能删
## - same：已经是这样了（放回原处）
## - locked_slot：卡位没解锁
## - no_slot：没有空卡位（双击上场时 first_empty_slot() 是 -1）
## - no_target：装备要放在角色身上
## - no_equip：没有装备可以拆
## - wrong_type：原地换时角色只能换成角色、装备换成装备
## - invalid：不能这样放（比如放到商店）
##
## 发生了什么（Outcome.events，每件事一个字典，type 是种类；card 是卡牌 id（认不出的牌是 ""），位置是 [区域, 下标]）：
## - round {turn}：进入一个回合
## - interest {gold}：利息（按上一回合结束时的金币）
## - income {gold}：每回合的金币
## - xp {amount}：每回合的经验
## - level_up {level, source, cost}：升到几级；source 是 xp（经验够了自动升）、buy（买的，cost 是花了多少）、item（快速升级）
## - free_refreshes {count}：得到几次免费刷新
## - refresh {source, cost, shop}：商店换了一批；source 是 auto（进入回合）、manual（花钱）、free（用了免费次数）、
##   talent（天赋刷的）
## - lock {locked}：锁定、解锁商店
## - buy {slot, card, cost}：买了商店第 slot 格
## - sell {card, from, price}：卖了一张牌
## - gain {card, to}：得到一张牌（买来的、给的），放在 to
## - lose {card, from, to}：失去一张牌，to 是去向（CardPool.RETURN 回牌库、CardPool.REMOVE 这一局移除）
## - unequip {card, from, to}：装备离开角色，变成手牌里的一张
## - move {card, from, to}：自己的牌换了位置（上场、替换、移动、互换、回手牌、调整顺序；替换、互换是两条）
## - equip {card, from, at}：装备放到 at 的角色身上（从手牌或商店）
## - replace {at, old, card}：原地换了一张牌（位置和装备不变）
## - awaken {card, at, from}：三张合成了觉醒的 card，落在 at；from 是另外两张合成前的位置（空出来了）
## - sort：整理了手牌
## - use {card, from, cards}：用掉手牌 from 的效果牌 card；卡包是打开，cards 是摆出来的几张（进了待选的队列），
##   别的效果牌没有 cards，之后是它做的事（升级、卖出）
## - choose {kind, index, card, item | talent}：选了队首那一项的第 index 个。卡包（pack）：item 是哪个卡包，card 是选中的牌，
##   之后是它的 gain，其余放回牌库；天赋给的（pick）：talent 是哪条天赋，之后是 gain（几张）；
##   天赋（talent）：talent 是选中的天赋，之后是它的 talent 和拿到时的效果，其余放回天赋池
## - offer {kind, …}：往待选的队列加了一项。天赋 {kind: talent, stage, quality, slots}（slots 每个位置 [明的, 盖着的]，
##   界面只能给玩家看明的）；天赋给的 {kind: pick, talent, cards}
## - discard {index, talent, next}：删掉第 index 个位置最上面的天赋（这一局移除），next 是露出来的那张（没有是 ""）
## - talent {talent, from}：拿到一条天赋（from 是给它的那条天赋，自己选的是 ""）
## - trigger {talent, effect}：一条天赋的第 effect 条效果触发了（拿到时立刻做的不记），之后是它做的事
## - gold {gold}：天赋给的（或拿走的）金币
## - take {slot, card}：天赋从商店拿走第 slot 格（不花钱），之后是 gain
## - talent_quality {stage, quality}：第 stage 次天赋的品质改了
## - result {result}：打完一场，win、draw、loss
## - fortune {gold}：财富的金币
## - life {change, life}：生命变了多少、变成几点

const VERSION := 2
const MAX_LEVEL := 7
## 队列固定 7 格，按等级解锁前几格
const LINEUP_SIZE := 7
## 一张觉醒的牌按几张原卡算（牌库、卖出）
const AWAKENED_COPIES := 3
const HAND := "hand"
const LINEUP := "lineup"
const SHOP := "shop"
## 改数的条目能改的数（3.7）：
## - 花费（取整后不低于 0，几个固定值取小的）：COSTS；
## - 收入和别的整数（几个固定值取大的）：sell_price、round_gold、round_xp、interest、interest_cap、slots，
##   round_free_refreshes（每回合给几次免费刷新，平时 0）、shop_level（商店按高几级的概率出牌，平时 0）、
##   sell_at_cost（大于 0 时按原价卖出，平时 0）、xp_to_2 … xp_to_7（升到这一级要的经验）；
## - 对手的档 opponent_tier（冒险模式，几个固定值取小的）；
## - 权重（不取整）：ODDS，商店一格出各星级的权重。
const COSTS := ["refresh_cost", "level_cost", "buy_cost"]
const ODDS := ["odds_1", "odds_2", "odds_3", "odds_4", "odds_5"]
## 几个固定值时取小的（对玩家有利）
const LOWER_BETTER := ["refresh_cost", "level_cost", "buy_cost", "opponent_tier"]
## 全部能改的数（天赋的写法检查用）
const STATS := ["refresh_cost", "level_cost", "buy_cost", "sell_price", "round_gold", "round_xp", "interest", "interest_cap",
	"slots", "round_free_refreshes", "shop_level", "sell_at_cost", "xp_to_2", "xp_to_3", "xp_to_4", "xp_to_5", "xp_to_6",
	"xp_to_7", "opponent_tier", "odds_1", "odds_2", "odds_3", "odds_4", "odds_5"]
## 商店按高于满级的概率出牌时，每高一级 5★ 的概率加多少（别的星级按比例少）
const OVER_LEVEL_5STAR := 0.1
## 天赋一次摆几个位置、一共几张（每个位置明的一张、盖着的一张）
const TALENT_SLOTS := 3
const TALENT_OFFER := 6
## 透支（金币的下限小于 0）：进入回合时金币还小于 0，这个回合不能做的
const DEBT_BLOCKS := ["buy", "refresh", "level_up"]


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
## 金币的下限：花完不能低于它（平时 0，透支的天赋让它小于 0）
var gold_floor := 0
## 改数的条目（3.7）：每条 {stat, op, value}，stat 见上面，op 是 add（加减）、mul（乘除）、set（变为固定值）；
## 天赋加的带 talent（哪条天赋）
var modifiers: Array = []
## 这个回合不能做的操作：refresh、buy、level_up、sell（平时是空的）。进入回合时按天赋和透支重算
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
## 生命和上限（由流程给；不是冒险模式时都是 0）
var life := 0
var max_life := 0
## 待选的队列：每项一件等玩家决定的事（见文件开头）：
## 卡包 {kind: "pack", item: 卡包 id, cards: 摆出来的几张}；天赋给的 {kind: "pick", talent, cards, gain: 选中的拿几张}；
## 天赋 {kind: "talent", stage: 第几次, quality, slots: 3 个位置，每个 [最上面的, 下面的]}
var pending: Array = []
## 选了的天赋（按选的先后），每项 {id, turn: 第几回合选的, stage: 第几次天赋, from: 别的天赋给的是那条的 id、自己选的是 "",
## counts: 每条效果遇到了几次（every 用）, fired: 每条效果触发了几次（limit 用）, kept: 记住的牌, stored: 存入的金币}
var talents: Array = []
## 天赋池：还能出现的天赋（每种 1 张，自己的随机数）。摆出来的算拿出，删掉的这一局移除，选了的不再放回
var talent_pool: CardPool
## 三次天赋的品质（1 银、2 金、3 彩）：开局从设定复制，"下一个天赋的品质升 / 降一档"改的是这一份
var talent_order: Array = []
## 玩家自己的随机数（天赋的随机金币、概率）；牌库、天赋池的在它们自己里面
var rng := RandomNumberGenerator.new()


func _init(run_config: RunConfig) -> void:
	config = run_config
	economy = config.economy.duplicate(true)
	gold = int(economy.start_gold)
	pool = CardPool.new(config.full_pool(), hash([config.rng_seed, "pool"]))
	rng.seed = hash([config.rng_seed, "player"])
	var ids := {}
	for id in config.talents:
		ids[id] = 1
	talent_pool = CardPool.new(ids, hash([config.rng_seed, "talents"]))
	talent_order = config.talent_order.duplicate()
	for i in LINEUP_SIZE:
		lineup_slots.append({})


# ---- 数值（3.7）----

## 一个整数被改过之后是多少：先加减、再乘除、取整一次（四舍五入、半数进一；花费最低是 0），
## 有"变为固定值"的最后盖掉（几个时取对玩家有利的：花费、对手的档取小的，别的取大的）。和条目的先后无关
func stat(name: String, base: float) -> int:
	var parts := _modified(name, base)
	var value := floori(parts[0] + 0.5 + 1e-9)
	if name in COSTS:
		value = maxi(value, 0)
	if parts[1]:
		value = int(parts[1].min() if name in LOWER_BETTER else parts[1].max())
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


## 卖一张牌得多少（觉醒的是 3 倍；有"按原价卖出"的天赋时是原价）
func sell_price(id: String) -> int:
	var each: int = CardDB.card(id).star if stat("sell_at_cost", 0) > 0 else int(economy.sell)
	return stat("sell_price", each * _copies(id))


## 原价：星级（觉醒的 3 倍），清仓按它卖
func cost_price(id: String) -> int:
	return CardDB.card(id).star * _copies(id)


## 手动刷新一次的价格；有免费次数时是 0
func refresh_cost() -> int:
	return 0 if free_refreshes > 0 else stat("refresh_cost", int(economy.refresh))


## 升一级的价格：升到下一级还差的经验（1 金币 1 点）；满级是 0
func level_cost() -> int:
	return 0 if level >= MAX_LEVEL else stat("level_cost", xp_needed() - xp)


## 升到下一级一共要的经验（满级是 0）
func xp_needed() -> int:
	return xp_to_next(level)


## 从 lv 级升到下一级要的经验（满级是 0；概率表用）
func xp_to_next(lv: int) -> int:
	return 0 if lv >= MAX_LEVEL else stat("xp_to_%d" % (lv + 1), int(economy.xp[lv - 1]))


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


## 利息到了第几档（不超过上限；界面的利息金币亮几枚）
func interest_tier() -> int:
	return mini(floori(maxi(gold, 0) / float(economy.interest_step)), interest_cap())


## 往下一档走了多少（0 到 1；界面上下一枚利息金币从下往上涂多少）；已经到上限是 0
func interest_progress() -> float:
	if interest_tier() >= interest_cap():
		return 0.0
	var step := float(economy.interest_step)
	return (maxi(gold, 0) - interest_tier() * step) / step


## 每回合给的金币
func round_gold() -> int:
	return stat("round_gold", int(economy.round_gold))


## 每回合给的经验（满级不再给）
func round_xp() -> int:
	return 0 if level >= MAX_LEVEL else stat("round_xp", int(economy.round_xp))


## 上阵人数：解锁了队列的前几格
func slots() -> int:
	return slots_at(level)


## lv 级的上阵人数（概率表用）
func slots_at(lv: int) -> int:
	return clampi(stat("slots", int(economy.slots[lv - 1])), 0, LINEUP_SIZE)


## 第 i 个卡位（从 0 数）几级解锁（按现在的上阵人数的算法）；到满级也解锁不了是 0
func unlock_level(i: int) -> int:
	for lv in range(1, MAX_LEVEL + 1):
		if slots_at(lv) > i:
			return lv
	return 0


## 现在的等级商店一格出各星级的权重（1★ … 5★）
func shop_odds() -> Array:
	return odds_at(level)


## lv 级商店一格出各星级的权重。有"按高几级的概率出牌"（shop_level）时用高几级的那一行；
## 高过满级的每一级，5★ 的概率再加 OVER_LEVEL_5STAR（别的星级按比例少）
func odds_at(lv: int) -> Array:
	var shifted := lv + stat("shop_level", 0)
	var row: Array = economy.odds[clampi(shifted, 1, MAX_LEVEL) - 1]
	var odds := []
	for star in 5:
		odds.append(weight(ODDS[star], row[star]))
	if shifted <= MAX_LEVEL:
		return odds
	var total := 0.0
	for w in odds:
		total += w
	var top: float = odds[4] / total if total > 0 else 0.0
	var raised := minf(top + OVER_LEVEL_5STAR * (shifted - MAX_LEVEL), 1.0)
	var rest := (1.0 - raised) / (1.0 - top) / total if top < 1.0 else 0.0
	return odds.slice(0, 4).map(func(w): return w * rest) + [raised]


## lv 级商店一格出各星级的概率（权重放大到加起来是 1；概率表用）
func odds_percent(lv: int) -> Array:
	var odds := odds_at(lv)
	var total := 0.0
	for w in odds:
		total += w
	return odds.map(func(w): return w / total if total > 0 else 0.0)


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


## 这种牌还有几张不在自己手里：牌库里剩的（负数算 0）加商店里摆着的（细看面板的"牌库"）
func stock(id: String) -> int:
	var base := CardDB.base_id(id)
	return pool.left(base) + shop.count(base)


func can_refresh() -> String:
	if pending:
		return "pending"
	if "refresh" in blocked:
		return "blocked"
	return "" if can_afford(refresh_cost()) else "no_gold"


func can_buy(slot: int) -> String:
	if slot < 0 or slot >= shop.size() or shop[slot] == "":
		return "empty"
	if pending:
		return "pending"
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


## 能不能把 from 的牌放到 to（拖动时哪些区域亮）。from 是商店时先看买不买得起
func can_drop(from: Array, to: Array) -> String:
	if from[0] == SHOP:
		var why := can_buy(from[1])
		if why:
			return why
	elif item_at(from).is_empty():
		return "empty"
	var item := item_at(from)
	match to[0]:
		HAND:
			if from[0] == HAND and _hand_slot(to[1], hand.size() - 1) == from[1]:
				return "same"
			return "" if from[0] == HAND or _kind(item) != "" else "unknown"
		LINEUP:
			if _kind(item) == "":
				return "unknown"
			if to[1] < 0:
				return "no_slot"
			if to[1] >= slots():
				return "locked_slot"
			if from == to:
				return "same"
			if _kind(item) == "equipment" and lineup_slots[to[1]].is_empty():
				return "no_target"
			return ""
	return "invalid"


## 第一个空的、解锁了的卡位（双击上场用），没有是 -1
func first_empty_slot() -> int:
	for i in slots():
		if lineup_slots[i].is_empty():
			return i
	return -1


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
## 商店没锁就免费换一批，锁了就不换，然后解锁。之后是天赋的"每回合开始时"。
## 最后定这个回合不能做的操作：天赋禁止的，和透支（这时金币还小于 0：不能买、刷新、升级）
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
	_react(events)
	blocked = DEBT_BLOCKS.duplicate() if gold < 0 else []
	for entry in talents:
		for e in config.talents[entry.id].effects:
			if e.do == "block":
				_block(entry, e)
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
	return _finish(events)


## 锁定、解锁商店：锁定后下一回合不换
func set_locked(on: bool) -> Outcome:
	if pending:
		return Outcome.new("pending")
	if locked == on:
		return Outcome.new("same")
	locked = on
	return Outcome.new("", [{"type": "lock", "locked": on}])


## 买商店第 slot 格，放进手牌末尾（等于 drop([SHOP, slot], [HAND, 末尾])）；买走的格子空着，不补
func buy(slot: int) -> Outcome:
	return drop([SHOP, slot], [HAND, hand.size()])


## 买一整级：花"升到下一级还差的经验"，升级不刷新商店
func buy_level() -> Outcome:
	var why := can_buy_level()
	if why:
		return Outcome.new(why)
	var cost := level_cost()
	gold -= cost
	xp = 0
	level += 1
	return _finish([{"type": "level_up", "level": level, "source": "buy", "cost": cost}])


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
	return _finish(events)


## 摆阵（3.3 的表）：把 from 的牌放到 to。
## - 手牌的角色 → 卡位：空的上场（带着装备）；有人的替换，原来的人带着装备回到手牌里这张牌原来的位置；
## - 手牌的装备 → 有人的卡位：装备上，原来的装备回到手牌里这张牌原来的位置；
## - 场上的角色 → 另一个卡位：空的移过去，有人的互换（各带各的装备）；
## - 场上的角色 → 手牌：角色和装备拆成两张手牌；手牌 → 手牌：调整顺序；
## - 商店的牌 → 手牌、卡位：先买，再按上面对应的一条（被换下来的放在手牌末尾）；买不起整个操作不发生。
func drop(from: Array, to: Array) -> Outcome:
	var why := can_drop(from, to)
	if why:
		return Outcome.new(why)
	var events := []
	var item: Dictionary
	var back := hand.size()  # 被换下来的牌放回手牌的位置
	match from[0]:
		SHOP:
			var id: String = shop[from[1]]
			var cost := buy_cost(id)
			gold -= cost
			shop[from[1]] = ""
			events.append({"type": "buy", "slot": from[1], "card": id, "cost": cost})
			item = {"card": id, "equip": ""}
		HAND:
			item = hand[from[1]]
			hand.remove_at(from[1])
			back = from[1]
		LINEUP:
			item = lineup_slots[from[1]]
			lineup_slots[from[1]] = {}
	events.append_array(_place(item, from, to, back))
	events.append_array(_merge())
	return _finish(events)


## 手牌里带装备的角色拆开：角色留在原处，装备放在它后面
func split(i: int) -> Outcome:
	var item := item_at([HAND, i])
	if item.is_empty():
		return Outcome.new("empty")
	if _kind(item) != "character" or item.equip == "":
		return Outcome.new("no_equip")
	var equip: String = item.equip
	item.equip = ""
	hand.insert(i + 1, {"card": equip, "equip": ""})
	return Outcome.new("", [{"type": "unequip", "card": equip, "from": [HAND, i], "to": [HAND, i + 1]}])


## 整理手牌：按图鉴的默认顺序（卡牌序号，角色在前、装备在后；带装备的角色按角色算），一样的保持原来的先后；
## 认不出的牌放在最后、保持原来的先后
func sort_hand() -> Outcome:
	var order := range(hand.size())
	var key := func(i: int) -> Array:
		var item: Dictionary = hand[i]
		return [1, 0, i] if _kind(item) == "" else [0, CardDB.card(item.card).no, i]
	order.sort_custom(func(a, b): return key.call(a) < key.call(b))
	if order == range(hand.size()):
		return Outcome.new("same")
	hand.assign(order.map(func(i): return hand[i]))
	return Outcome.new("", [{"type": "sort"}])


## 拿到一张牌（3.8）：从牌库拿出（普通 1 张，觉醒 3 张，不够就欠着），放进手牌末尾，检查合成。一次给几张就调用几次。
## 效果牌也走这里：不在牌库里，直接放进手牌末尾
func gain(id: String) -> Outcome:
	if not ItemDB.has(id) and not CardDB.has(id):
		return Outcome.new("unknown")
	return _finish(_gain(id))


## 拿走一张牌（3.8）：从手牌或场上去掉，按去向（CardPool.RETURN 回牌库、CardPool.REMOVE 这一局移除）处理；
## 带着的装备留在手牌
func lose(at: Array, to := CardPool.RETURN) -> Outcome:
	var item := item_at(at)
	if item.is_empty() or at[0] == SHOP:
		return Outcome.new("empty")
	if _kind(item) == "":
		return Outcome.new("unknown")
	return _finish(_lose(at, to))


## 原地换一张牌（3.8）：位置和装备不变，旧的按去向处理，新的从牌库拿出；觉醒的换完仍是觉醒的
## （旧的还 3 张、新的拿 3 张）；换完检查合成。id 给原卡或觉醒牌都行
func replace(at: Array, id: String, to := CardPool.RETURN) -> Outcome:
	var item := item_at(at)
	if item.is_empty() or at[0] == SHOP:
		return Outcome.new("empty")
	if _kind(item) == "" or not CardDB.has(id):
		return Outcome.new("unknown")
	if CardDB.card(id).type != _kind(item):
		return Outcome.new("wrong_type")
	var old: String = item.card
	var new_id := CardDB.form(id, CardDB.is_awakened(old))
	pool.put(CardDB.base_id(old), _copies(old), to)
	pool.take(CardDB.base_id(new_id), _copies(new_id))
	item.card = new_id
	var events: Array = [{"type": "replace", "at": at, "old": old, "card": new_id}]
	events.append_array(_merge())
	return _finish(events)


## 能不能用手牌第 i 张效果牌：卡包要在牌库里抽得出至少一张；快速升级要没满级、没超过能用的等级、这个回合能升级；
## 清仓要场上有角色
func can_use(i: int) -> String:
	var item := item_at([HAND, i])
	if item.is_empty():
		return "empty"
	if not ItemDB.has(item.card):
		return "unknown"
	var def := ItemDB.item(item.card)
	match def.kind:
		"pack":
			return "" if pool.has_any(CardPool.card_filter(def.filter)) else "no_cards"
		"level":
			if "level_up" in blocked:
				return "blocked"
			return "max_level" if level >= MAX_LEVEL or level > def.max_level else ""
		"clearance":
			return "" if lineup() else "no_units"
	return "unknown"


## 用掉手牌第 i 张效果牌。卡包是打开：按条件从牌库抽几种不同的（按剩余张数和星级的倍数加权，不够有几张出几张），
## 拿出牌库，摆进待选的队列末尾。快速升级：立即升 1 级（经验留着）。清仓：场上的角色和装备都按原价卖出
func use(i: int) -> Outcome:
	var why := can_use(i)
	if why:
		return Outcome.new(why)
	var id: String = hand[i].card
	var def := ItemDB.item(id)
	var used := {"type": "use", "card": id, "from": [HAND, i]}
	var events: Array = [used]
	hand.remove_at(i)
	match def.kind:
		"pack":
			var stars: Array = def.star_weights
			var cards := pool.draw_distinct(def.count, CardPool.card_filter(def.filter), func(c): return float(stars[CardDB.card(c).star - 1]))
			for c in cards:
				pool.take(c)
			pending.append({"kind": "pack", "item": id, "cards": cards})
			used["cards"] = cards.duplicate()
		"level":
			level += 1
			events.append({"type": "level_up", "level": level, "source": "item", "cost": 0})
			events.append_array(_xp_levels())
		"clearance":
			events.append_array(_sell_at_cost([LINEUP]))
	return _finish(events)


## 选队首那一项的第 index 个。卡包、天赋给的：选中的那张走"拿到一张牌"的入口（检查合成；天赋给的拿 gain 张），
## 其余放回牌库。天赋：选第 index 个位置最上面那张，拿到时的效果立刻做，其余放回天赋池
func choose(index: int) -> Outcome:
	if pending.is_empty():
		return Outcome.new("empty")
	var head: Dictionary = pending[0]
	if head.kind == "talent":
		return _choose_talent(index)
	if index < 0 or index >= head.cards.size():
		return Outcome.new("invalid")
	pending.pop_front()
	for c in head.cards:
		pool.put(CardDB.base_id(c), _copies(c))
	var card: String = head.cards[index]
	var chosen := {"type": "choose", "kind": head.kind, "index": index, "card": card}
	if head.kind == "pack":
		chosen["item"] = head.item
	else:
		chosen["talent"] = head.talent
	var events: Array = [chosen]
	for n in head.get("gain", 1):
		events.append_array(_gain(card))
	return _finish(events)


## 天赋的回合（第 stage 次）摆出 6 张：从天赋池里这一次能出、这个品质（talent_order）的天赋里抽 6 种不同的，
## 前 3 张是 3 个位置上明的，后 3 张各盖在下面；不够 6 张时先保证明的。摆进待选的队列末尾
func offer_talents(stage: int) -> Outcome:
	if stage < 1 or stage > talent_order.size():
		return Outcome.new("invalid")
	var quality: int = talent_order[stage - 1]
	var ids := talent_pool.draw_distinct(TALENT_OFFER, func(id): return _offerable(id, stage, quality))
	if ids.is_empty():
		return Outcome.new("no_cards")
	var slots := []
	for p in TALENT_SLOTS:
		slots.append([])
	for k in ids.size():
		talent_pool.take(ids[k])
		slots[k % TALENT_SLOTS].append(ids[k])
	pending.append({"kind": "talent", "stage": stage, "quality": quality, "slots": slots})
	return Outcome.new("", [{"type": "offer", "kind": "talent", "stage": stage, "quality": quality, "slots": slots.duplicate(true)}])


## 能不能删队首天赋第 pos 个位置最上面那张：连盖着的一共只剩 1 张时不能删
func can_discard(pos: int) -> String:
	if pending.is_empty() or pending[0].kind != "talent":
		return "empty"
	var slots: Array = pending[0].slots
	if pos < 0 or pos >= slots.size() or slots[pos].is_empty():
		return "invalid"
	var left := 0
	for slot in slots:
		left += slot.size()
	return "last" if left <= 1 else ""


## 删掉第 pos 个位置最上面的天赋：这一局移除，下面那张露出来
func discard(pos: int) -> Outcome:
	var why := can_discard(pos)
	if why:
		return Outcome.new(why)
	var slot: Array = pending[0].slots[pos]
	var id: String = slot.pop_front()
	talent_pool.put(id, 1, CardPool.REMOVE)
	return Outcome.new("", [{"type": "discard", "index": pos, "talent": id, "next": slot[0] if slot else ""}])


## 选了的天赋一共几颗星（银 1、金 2、彩 3；别的天赋给的不算），对手的补偿用
func talent_stars() -> int:
	var stars := 0
	for entry in talents:
		if entry.from == "":
			stars += int(config.talents[entry.id].quality)
	return stars


## 自己选了几次天赋（别的天赋给的不算）
func talent_picks() -> int:
	return talents.filter(func(entry): return entry.from == "").size()


## 打完一场之后玩家身上发生的事（3.7）：result 是 win、draw、loss；财富的金币入账，扣 life_loss 点生命（不低于 0）。
## 给多少、扣多少由流程定（冒险模式输了扣 1，以后多人按公式）；以后"赢了 / 输了"的天赋也从这里触发
func after_battle(result: String, fortune: int, life_loss: int) -> Outcome:
	var events: Array = [{"type": "result", "result": result}]
	if fortune > 0:
		gold += fortune
		events.append({"type": "fortune", "gold": fortune})
	if life_loss > 0:
		life = maxi(life - life_loss, 0)
		events.append({"type": "life", "change": -life_loss, "life": life})
	return _finish(events)


# ---- 存和读（3.5）----

## 全部状态（含牌库和玩家的随机数、按玩家存的数），可以直接写成 JSON。设定（RunConfig）不在里面，读的时候另给
func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"turn": turn,
		"gold": gold,
		"xp": xp,
		"level": level,
		"economy": economy.duplicate(true),
		"gold_floor": gold_floor,
		"modifiers": modifiers.duplicate(true),
		"blocked": blocked.duplicate(),
		"pool": pool.to_dict(),
		"shop": shop.duplicate(),
		"shop_stock": shop_stock.duplicate(),
		"locked": locked,
		"free_refreshes": free_refreshes,
		"hand": hand.duplicate(true),
		"lineup": lineup_slots.duplicate(true),
		"life": life,
		"max_life": max_life,
		"pending": pending.duplicate(true),
		"talents": talents.duplicate(true),
		"talent_pool": talent_pool.to_dict(),
		"talent_order": talent_order.duplicate(),
		"rng": {"seed": str(rng.seed), "state": str(rng.state)},
	}


## 从 to_dict 的结果恢复（经过 JSON 的也行）；读回来接着操作，结果和没存过的一样。没有天赋那几项的（旧的）按没有天赋读
static func from_dict(data: Dictionary, run_config: RunConfig) -> RunState:
	var state := RunState.new(run_config)
	state.turn = int(data.turn)
	state.gold = int(data.gold)
	state.xp = int(data.xp)
	state.level = int(data.level)
	state.economy = data.economy.duplicate(true)
	state.gold_floor = int(data.gold_floor)
	state.modifiers = data.modifiers.duplicate(true)
	state.blocked = data.blocked.duplicate()
	state.pool = CardPool.from_dict(data.pool)
	state.shop = data.shop.duplicate()
	state.shop_stock = data.shop_stock.map(func(n): return int(n))
	state.locked = data.locked
	state.free_refreshes = int(data.free_refreshes)
	state.hand = data.hand.duplicate(true)
	state.lineup_slots = data.lineup.duplicate(true)
	state.life = int(data.life)
	state.max_life = int(data.max_life)
	state.pending = data.pending.duplicate(true)
	for entry in state.pending:
		for key in ["stage", "quality", "gain"]:
			if entry.has(key):
				entry[key] = int(entry[key])
	for raw in data.get("talents", []):
		var entry: Dictionary = raw.duplicate(true)
		for key in ["turn", "stage", "stored"]:
			entry[key] = int(entry[key])
		for key in ["counts", "fired"]:
			entry[key] = entry[key].map(func(n): return int(n))
		state.talents.append(entry)
	if data.has("talent_pool"):
		state.talent_pool = CardPool.from_dict(data.talent_pool)
	state.talent_order = data.get("talent_order", run_config.talent_order).map(func(q): return int(q))
	state.rng.seed = str(data.rng.seed).to_int()
	state.rng.state = str(data.rng.state).to_int()
	return state


# ---- 内部 ----

func _zone(zone: String) -> Array:
	match zone:
		HAND:
			return hand
		LINEUP:
			return lineup_slots
	return shop


## 一项是什么：character、equipment，效果牌和认不出的是 ""
func _kind(item: Dictionary) -> String:
	var id = item.get("card")
	return CardDB.card(id).type if id is String and CardDB.has(id) else ""


## 一张牌在牌库里算几张：觉醒的 3 张，别的 1 张
func _copies(id: String) -> int:
	return AWAKENED_COPIES if CardDB.is_awakened(id) else 1


## 商店换一批：先把剩下的放回牌库，再一格一格抽（每格先按等级的概率定星级，没牌的星级去掉、其余按比例放大；
## 再从这个星级、这个类型还剩的牌里按剩余张数抽一张拿出牌库）。都没牌那一格才空着。
## only 大于 0 时只出这个星级（天赋"刷新一次商店，都是 5★"），这个星级没牌的格子空着
func _refill(only := 0) -> void:
	for id in shop:
		if id != "":
			pool.put(id)
	shop = []
	var odds := shop_odds()
	for type in CardDB.TYPES:
		for i in int(economy.shop[type]):
			var star := only if only > 0 else pool.draw_table(odds, func(s): return pool.has_any(CardPool.card_filter({"type": type, "star": s + 1}))) + 1
			var id := pool.draw(CardPool.card_filter({"type": type, "star": star})) if star > 0 else ""
			if id != "":
				pool.take(id)
			shop.append(id)
	shop_stock = shop.map(func(id): return pool.left(id) + shop.count(id) if id != "" else 0)


## 得到经验，够了自动升级（可以连升几级）
func _gain_xp(amount: int) -> Array:
	if amount <= 0:
		return []
	xp += amount
	return [{"type": "xp", "amount": amount}] + _xp_levels()


## 经验够了就自动升级（可以连升几级）；满级时经验清零
func _xp_levels() -> Array:
	var events := []
	while level < MAX_LEVEL and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		events.append({"type": "level_up", "level": level, "source": "xp", "cost": 0})
	if level >= MAX_LEVEL:
		xp = 0
	return events


## 拿到一张牌（gain 的里面，不触发天赋）：效果牌直接放进手牌末尾；卡牌从牌库拿出（觉醒 3 张），放进手牌末尾，检查合成
func _gain(id: String) -> Array:
	if ItemDB.has(id):
		hand.append({"card": id, "equip": ""})
		return [{"type": "gain", "card": id, "to": [HAND, hand.size() - 1]}]
	if not CardDB.has(id):
		return []
	pool.take(CardDB.base_id(id), _copies(id))
	hand.append({"card": id, "equip": ""})
	var events: Array = [{"type": "gain", "card": id, "to": [HAND, hand.size() - 1]}]
	events.append_array(_merge())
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


## 放进手牌时的位置：0 到 last 之间照给的，超出范围放在末尾（last）
func _hand_slot(i: int, last: int) -> int:
	return i if i >= 0 and i <= last else last


## 把已经拿起来的 item（从 from 来）放到 to；被换下来的牌放回手牌的 back
func _place(item: Dictionary, from: Array, to: Array, back: int) -> Array:
	var events := []
	if to[0] == HAND:
		var at := _hand_slot(to[1], hand.size())
		var equip: String = item.get("equip", "") if from[0] == LINEUP else ""
		if equip:
			item.equip = ""
		hand.insert(at, item)
		if from[0] == SHOP:
			events.append({"type": "gain", "card": item.card, "to": [HAND, at]})
		else:
			events.append({"type": "move", "card": item.get("card", ""), "from": from, "to": [HAND, at]})
		if equip:
			hand.insert(at + 1, {"card": equip, "equip": ""})
			events.append({"type": "unequip", "card": equip, "from": from, "to": [HAND, at + 1]})
		return events
	var k: int = to[1]
	var target: Dictionary = lineup_slots[k]
	if from[0] == SHOP:
		events.append({"type": "gain", "card": item.card, "to": to})
	if _kind(item) == "equipment":
		var old: String = target.equip
		target.equip = item.card
		events.append({"type": "equip", "card": item.card, "from": from, "at": to})
		if old:
			hand.insert(back, {"card": old, "equip": ""})
			events.append({"type": "unequip", "card": old, "from": to, "to": [HAND, back]})
		return events
	lineup_slots[k] = item
	if from[0] != SHOP:
		events.append({"type": "move", "card": item.card, "from": from, "to": to})
	if target.is_empty():
		return events
	if from[0] == LINEUP:
		lineup_slots[from[1]] = target
		events.append({"type": "move", "card": target.card, "from": to, "to": from})
	else:
		hand.insert(back, target)
		events.append({"type": "move", "card": target.card, "from": to, "to": [HAND, back]})
	return events


## 三张合成（docs/plans/shop-build-ui.md 5.1）：场上加手牌有三张相同的普通角色（带不带装备都算）就合成一张觉醒的，
## 落在场上最靠前那张的位置，场上没有就在手牌里最靠前那张的位置；保留落点那张的装备，另外两张的装备回手牌末尾；
## 另外两张原来的位置空出来（场上的不往前补，手牌的去掉）。觉醒的牌、装备不合成；不动牌库
func _merge() -> Array:
	var events := []
	var places := _triple()
	while places:
		var landing: Array = places[0]
		var others: Array = places.slice(1)
		var id: String = item_at(landing).card
		var spares := []
		for at in others:
			if item_at(at).equip:
				spares.append([item_at(at).equip, at])
		var from_hand: Array = others.filter(func(at): return at[0] == HAND).map(func(at): return at[1])
		from_hand.sort()
		from_hand.reverse()
		for i in from_hand:
			hand.remove_at(i)
		for at in others:
			if at[0] == LINEUP:
				lineup_slots[at[1]] = {}
		var merged: Dictionary = item_at(landing)  # 手牌里的落点在另外两张前面，去掉它们不影响下标
		merged.card = CardDB.awakened_id(id)
		events.append({"type": "awaken", "card": merged.card, "at": landing, "from": others})
		for spare in spares:
			hand.append({"card": spare[0], "equip": ""})
			events.append({"type": "unequip", "card": spare[0], "from": spare[1], "to": [HAND, hand.size() - 1]})
		places = _triple()
	return events


## 凑够三张的普通角色的位置（场上从前到后、再手牌从前到后，取前三张），没有是 []
func _triple() -> Array:
	var found := {}
	for zone in [LINEUP, HAND]:
		var list := _zone(zone)
		for i in list.size():
			var item: Dictionary = list[i]
			if _kind(item) == "character" and not CardDB.is_awakened(item.card) and CardDB.awakened_id(item.card) != "":
				if not found.has(item.card):
					found[item.card] = []
				found[item.card].append([zone, i])
				if found[item.card].size() == 3:
					return found[item.card]
	return []


# ---- 天赋（3.9）----

## 一个操作做完：天赋看一遍发生了什么，再返回
func _finish(events: Array) -> Outcome:
	return Outcome.new("", _react(events))


## 天赋对"发生了什么"的反应：从头逐条看，该触发的效果做掉，做出来的事接在后面，也接着看。改的是 events 本身
func _react(events: Array) -> Array:
	var i := 0
	while i < events.size():
		var ev: Dictionary = events[i]
		i += 1
		if not ev.type in ["round", "level_up", "refresh", "buy", "awaken"]:
			continue
		for k in talents.size():
			var effects: Array = config.talents[talents[k].id].effects
			for j in effects.size():
				if _triggers(talents[k], j, effects[j], ev):
					events.append_array(_fire(k, j, ev))
	return events


## 第 j 条效果遇到 ev 要不要触发：时机对得上，没到次数上限；遇到一次记一次（every 按它数），再看概率
func _triggers(entry: Dictionary, j: int, e: Dictionary, ev: Dictionary) -> bool:
	var hit := false
	match e.when:
		"round_start":
			hit = ev.type == "round" and ev.turn >= entry.turn + e.get("after", 1) and (not e.has("turns") or ev.turn in e.turns)
		"reach_level":
			hit = ev.type == "level_up" and ev.level >= e.level and entry.fired[j] == 0
		"refresh":
			hit = ev.type == "refresh" and ev.source in ["manual", "free"]
		"level_up", "buy", "awaken":
			hit = ev.type == e.when
	if not hit or e.has("limit") and entry.fired[j] >= e.limit:
		return false
	entry.counts[j] += 1
	if e.has("every") and entry.counts[j] % e.every != 0:
		return false
	return not e.has("chance") or rng.randf() < e.chance


## 第 k 条天赋的第 j 条效果触发一次（ev 是因为哪件事，拿到时是 {}）
func _fire(k: int, j: int, ev: Dictionary) -> Array:
	var entry: Dictionary = talents[k]
	var e: Dictionary = config.talents[entry.id].effects[j]
	entry.fired[j] += 1
	var events: Array = [] if e.when == "now" else [{"type": "trigger", "talent": entry.id, "effect": j}]
	events.append_array(_effect(entry, e, ev))
	return events


## 选了队首天赋第 index 个位置最上面那张
func _choose_talent(index: int) -> Outcome:
	var head: Dictionary = pending[0]
	if index < 0 or index >= head.slots.size() or head.slots[index].is_empty():
		return Outcome.new("invalid")
	var id: String = head.slots[index][0]
	pending.pop_front()
	for slot in head.slots:
		for other in slot:
			if other != id:
				talent_pool.put(other)
	var events: Array = [{"type": "choose", "kind": "talent", "index": index, "talent": id}]
	events.append_array(_take_talent(id, head.stage, ""))
	return _finish(events)


## 拿到一条天赋（第 stage 次天赋时；from 是给它的那条天赋）：记进 talents，一直生效的加上，拿到时的做掉，
## 等级已经到了的"升到几级时"也做掉
func _take_talent(id: String, stage: int, from: String) -> Array:
	var effects: Array = config.talents[id].effects
	var entry := {"id": id, "turn": turn, "stage": stage, "from": from, "counts": [], "fired": [], "kept": "", "stored": 0}
	for e in effects:
		entry.counts.append(0)
		entry.fired.append(0)
	talents.append(entry)
	var k := talents.size() - 1
	var events: Array = [{"type": "talent", "talent": id, "from": from}]
	for e in effects:
		if e.when == "always":
			_passive(entry, e)
	events.append_array(_xp_levels())  # 升级要的经验可能变少了
	for j in effects.size():
		var e: Dictionary = effects[j]
		if e.when == "now" or e.when == "reach_level" and level >= e.level:
			events.append_array(_fire(k, j, {}))
	return events


## 一直生效的效果：改数的条目、金币的下限（几个取低的）、不能做的操作
func _passive(entry: Dictionary, e: Dictionary) -> void:
	match e.do:
		"modifier":
			modifiers.append({"stat": e.stat, "op": e.op, "value": e.value, "talent": entry.id})
		"gold_floor":
			gold_floor = mini(gold_floor, e.value)
		"block":
			_block(entry, e)


## 不能做的操作：从选的那个回合起 rounds 个回合（没写是一直）
func _block(entry: Dictionary, e: Dictionary) -> void:
	if e.has("rounds") and turn >= entry.turn + e.rounds:
		return
	for op in e.ops:
		if not op in blocked:
			blocked.append(op)


## 做一条效果（一次性的那些），返回发生了什么
func _effect(entry: Dictionary, e: Dictionary, ev: Dictionary) -> Array:
	match e.do:
		"gold":
			var n := _amount(e.amount, entry, ev)
			gold += n
			return [{"type": "gold", "gold": n}] if n else []
		"xp":
			return _gain_xp(_amount(e.amount, entry, ev))
		"free_refreshes":
			var n := _amount(e.amount, entry, ev)
			if n <= 0:
				return []
			free_refreshes += n
			return [{"type": "free_refreshes", "count": n}]
		"card":
			return _give_cards(entry, e, ev)
		"pick":
			return _offer_pick(entry, e)
		"shop":
			_refill(e.star)
			return [{"type": "refresh", "source": "talent", "cost": 0, "shop": shop.duplicate()}]
		"shop_card":
			return _take_from_shop()
		"sell_all":
			return _sell_at_cost([LINEUP, HAND])
		"deposit":
			var n := maxi(gold, 0)
			entry.stored += n
			gold -= n
			return [{"type": "gold", "gold": -n}] if n else []
		"random_talent":
			var id := talent_pool.draw(func(t): return _random_fits(t, e.quality, entry.stage))
			if id == "":
				return []
			talent_pool.take(id)
			return _take_talent(id, entry.stage, entry.id)
		"next_quality":
			var next: int = entry.stage  # 下一次天赋在 talent_order 里的下标
			if next >= talent_order.size():
				return []
			talent_order[next] = clampi(talent_order[next] + e.amount, 1, 3)
			return [{"type": "talent_quality", "stage": next + 1, "quality": talent_order[next]}]
	return []


## 数量（写法见 TalentDB.amount_ok）
func _amount(spec: Variant, entry: Dictionary, ev: Dictionary) -> int:
	if spec is int:
		return spec
	if spec is Array:
		return rng.randi_range(spec[0], spec[1])
	if spec.has("dice"):
		var total := 0
		for i in spec.dice:
			total += rng.randi_range(1, spec.sides)
		return total * spec.times
	var x := 0
	match spec.of:
		"gold":
			x = maxi(gold, 0)
		"level":
			x = int(ev.get("level", level))
		"star":
			x = CardDB.card(ev.card).star if CardDB.has(ev.get("card", "")) else 0
		"stored":
			x = entry.stored
	var n: int = floori(x / float(spec.get("step", 1))) * spec.get("times", 1) + spec.get("add", 0)
	return mini(n, spec.max) if spec.has("max") else n


## 给牌：指定的（card：id、kept 记住的那张、event 这件事那张牌），或者按条件抽的（filter，star 可以按数量的写法算；
## same 是 count 张同一种，each 是这一局卡池里符合的每种 1 张，odds 是按高几级的商店概率先定星级，awakened 是觉醒的）。
## 一张一张拿（抽下一张时牌库已经少了上一张）；keep 记住给的第一张
func _give_cards(entry: Dictionary, e: Dictionary, ev: Dictionary) -> Array:
	var count: int = e.get("count", 1)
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
			events.append_array(_gain(id))
	else:
		var where: Dictionary = e.filter.duplicate()
		if e.has("star"):
			where["star"] = clampi(_amount(e.star, entry, ev), 1, 5)
		var ids: Array = _matching(where, awakened) if e.get("each", false) else []
		var same := ""
		for n in (ids.size() if e.get("each", false) else count):
			var id: String = ids[n] if ids else same
			if id == "":
				id = _draw_card(where, awakened, e.get("odds", -1))
			if e.get("same", false):
				same = id
			if id == "":
				break
			id = CardDB.awakened_id(id) if awakened else id
			given.append(id)
			events.append_array(_gain(id))
	if e.get("keep", false) and given and given[0] != "":
		entry.kept = CardDB.base_id(given[0])
	return events


## 这一局卡池里符合条件的牌（原卡 id，按卡牌序号；awakened 只要有觉醒版的）
func _matching(where: Dictionary, awakened: bool) -> Array:
	var keep := _card_keep(where, awakened)
	var ids: Array = config.cards.filter(func(id): return keep.call(id))
	ids.sort_custom(func(a, b): return CardDB.card(a).no < CardDB.card(b).no)
	return ids


func _card_keep(where: Dictionary, awakened: bool) -> Callable:
	var keep := CardPool.card_filter(where)
	return func(id): return keep.call(id) and (not awakened or CardDB.awakened_id(id) != "")


## 按条件抽一张（原卡 id，不拿出）：先按牌库的剩余张数抽；odds 不小于 0 时先按高 odds 级的商店概率定星级。
## 牌库里没有了照样给（不够就欠着）：在这一局卡池里符合的牌中均匀抽。一张都不符合是 ""
func _draw_card(where: Dictionary, awakened: bool, odds: int) -> String:
	var keep := _card_keep(where, awakened)
	if odds >= 0:
		var table := odds_at(mini(level + odds, MAX_LEVEL))
		var star := pool.draw_table(table, func(s): return pool.has_any(_card_keep(_with_star(where, s + 1), awakened))) + 1
		if star > 0:
			keep = _card_keep(_with_star(where, star), awakened)
	var id := pool.draw(keep)
	if id != "":
		return id
	var all: Array = config.cards.filter(func(c): return keep.call(c))
	all.sort()
	return all[rng.randi_range(0, all.size() - 1)] if all else ""


static func _with_star(where: Dictionary, star: int) -> Dictionary:
	var out := where.duplicate()
	out["star"] = star
	return out


## 天赋给的"从几张里选 1 张"：按条件抽 count 种不同的摆进待选的队列（拿出牌库，觉醒的 3 张）
func _offer_pick(entry: Dictionary, e: Dictionary) -> Array:
	var awakened: bool = e.get("awakened", false)
	var cards := pool.draw_distinct(e.count, _card_keep(e.filter, awakened))
	if cards.is_empty():
		return []
	var shown := []
	for c in cards:
		var id: String = CardDB.awakened_id(c) if awakened else c
		pool.take(c, _copies(id))
		shown.append(id)
	pending.append({"kind": "pick", "talent": entry.id, "cards": shown, "gain": e.get("gain", 1)})
	return [{"type": "offer", "kind": "pick", "talent": entry.id, "cards": shown.duplicate()}]


## 从商店里随机拿走一张（不花钱，不算买），放进手牌末尾，检查合成
func _take_from_shop() -> Array:
	var full := range(shop.size()).filter(func(s): return shop[s] != "")
	if full.is_empty():
		return []
	var slot: int = full[rng.randi_range(0, full.size() - 1)]
	var id: String = shop[slot]
	shop[slot] = ""
	hand.append({"card": id, "equip": ""})
	var events: Array = [{"type": "take", "slot": slot, "card": id}, {"type": "gain", "card": id, "to": [HAND, hand.size() - 1]}]
	events.append_array(_merge())
	return events


## 把这几个区域里的角色和装备（含角色带的）都按原价卖出，牌回牌库；效果牌留着。从后往前卖，手牌的下标按卖的时候算
func _sell_at_cost(zones: Array) -> Array:
	var events := []
	for zone in zones:
		var list := _zone(zone)
		for i in range(list.size() - 1, -1, -1):
			var item: Dictionary = list[i]
			if _kind(item) == "":
				continue
			for id in [item.card, item.equip]:
				if id == "":
					continue
				var price := cost_price(id)
				gold += price
				pool.put(CardDB.base_id(id), _copies(id))
				events.append({"type": "sell", "card": id, "from": [zone, i], "price": price})
			if zone == LINEUP:
				lineup_slots[i] = {}
			else:
				hand.remove_at(i)
	return events


## 第 stage 次天赋能不能摆出这一条：品质对、这一次能出、条件满足
func _offerable(id: String, stage: int, quality: int) -> bool:
	var def: Dictionary = config.talents[id]
	return def.quality == quality and stage in def.stages and _allowed(def, stage)


## "随机获得另一个天赋的效果"能抽到哪些：同上，不含这一类自己
func _random_fits(id: String, quality: int, stage: int) -> bool:
	var def: Dictionary = config.talents[id]
	return _offerable(id, stage, quality) and not def.effects.any(func(e): return e.do == "random_talent")


## 出现的条件：next_quality 是下一次天赋的品质要在这几个里（没有下一次就不出现）
func _allowed(def: Dictionary, stage: int) -> bool:
	var need: Array = def.get("requires", {}).get("next_quality", [])
	return need.is_empty() or stage < talent_order.size() and talent_order[stage] in need
