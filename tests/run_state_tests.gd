extends "res://tests/run_harness.gd"
## 对局状态的测试：牌库和抽取、数值的算法、对局状态的规则和操作、存和读，
## 随机的操作序列查张数守恒、不能做的操作什么都不改、中途存读之后结果一样。
## 由 run_tests.gd 调用，只用正式卡（要有觉醒版）。规则的测试用 run_harness.gd 的小经济规则和小卡池（ECONOMY、CARDS），数好数；
## 和正式数据对得上的只查开局。带随机的都用固定种子，比例的检查给了足够的余量，结果是确定的。

## 随机操作里给牌、换牌用的：卡池里的、觉醒的、卡池外的，和不是卡牌的
const GIVE := ["tiger", "soldier", "tiger_man", "minotaur", "lionheart", "venom_sac", "tiger_awakened", "minotaur_awakened",
	"erlang", "thorns", "nothing"]


func _init(prefix := "[run-state] ") -> void:
	super(prefix)


func run() -> Array[String]:
	_test_pool_filters()
	_test_pool_weights()
	_test_pool_debt()
	_test_pool_table()
	_test_pool_save()
	_test_stats()
	_test_first_round()
	_test_rounds()
	_test_refresh()
	_test_buy()
	_test_level()
	_test_sell()
	_test_drops()
	_test_shop_drops()
	_test_insert()
	_test_drop_split()
	_test_merge()
	_test_tags_follow()
	_test_entries()
	_test_unknown_items()
	_test_event_kinds()
	_test_save()
	_test_random_ops()
	_test_bot()
	_test_page_queries()
	print("对局状态：%d 组" % _groups)
	return failures


## 抽很多次，各种的次数
func _tally(pool: CardPool, times: int, keep := Callable(), weight := Callable()) -> Dictionary:
	var seen := {}
	for i in times:
		var id := pool.draw(keep, weight)
		seen[id] = seen.get(id, 0) + 1
	return seen


## 过滤：类型、一个星级、星级的范围、种族（有一个就算）、排除；过滤完没有返回 ""；抽不拿出
func _test_pool_filters() -> void:
	_groups += 1
	var pool := CardPool.new({"tiger": 2, "soldier": 2, "tiger_man": 2, "minotaur": 2, "erlang": 2, "lionheart": 2}, 1)
	var cases := [
		[{"type": "character"}, ["tiger", "soldier", "tiger_man", "minotaur", "erlang"]],
		[{"type": "equipment"}, ["lionheart"]],
		[{"star": 1}, ["tiger", "soldier", "lionheart"]],
		[{"type": "character", "star": [2, 3]}, ["tiger_man", "minotaur"]],
		[{"races": ["human"]}, ["soldier", "tiger_man", "minotaur", "erlang"]],
		[{"races": ["divine", "beast"], "star": [1, 2]}, ["tiger", "tiger_man"]],
		[{"type": "character", "exclude": ["tiger", "erlang"]}, ["soldier", "tiger_man", "minotaur"]],
	]
	for c in cases:
		var seen := _tally(pool, 300, CardPool.card_filter(c[0]))
		var ids := seen.keys()
		ids.sort()
		var expected: Array = c[1].duplicate()
		expected.sort()
		_same(ids, expected, "牌库按 %s 过滤抽到的" % [c[0]])
	_same(pool.draw(CardPool.card_filter({"type": "equipment", "star": 2})), "", "过滤完没有牌时")
	_check(not pool.has_any(CardPool.card_filter({"star": 4})) and pool.has_any(CardPool.card_filter({"star": 5})), "has_any 按过滤看有没有牌")
	_same(pool.counts.tiger, 2, "抽不拿出牌")


## 按剩余张数加权（跨星级也是）；权重的倍数；抽几种不同的，不够就少出
func _test_pool_weights() -> void:
	_groups += 1
	var pool := CardPool.new({"tiger": 3, "minotaur": 1}, 2)
	var seen := _tally(pool, 4000)
	_check(absf(seen.tiger / 4000.0 - 0.75) < 0.03, "按张数加权：剩 3 张的应占约 3/4，实际 %s" % [seen])
	var boosted := _tally(pool, 4000, Callable(), func(id): return 6.0 if id == "minotaur" else 1.0)
	_check(absf(boosted.minotaur / 4000.0 - 2 / 3.0) < 0.03, "权重的倍数：1 张 ×6 对 3 张应占约 2/3，实际 %s" % [boosted])
	var zero := _tally(pool, 200, Callable(), func(id): return 0.0 if id == "tiger" else 1.0)
	_same(zero.keys(), ["minotaur"], "倍数是 0 的抽不到")
	var big := CardPool.new({"tiger": 5, "soldier": 5, "pixie": 5, "angel": 5, "lionheart": 5}, 3)
	for i in 50:
		var three := big.draw_distinct(3, CardPool.card_filter({"type": "character"}))
		var unique := {}
		for id in three:
			unique[id] = true
		if three.size() != 3 or unique.size() != 3 or "lionheart" in three:
			failures.append(_prefix + "抽 3 种不同的角色：%s" % [three])
			break
	_same(big.draw_distinct(3, CardPool.card_filter({"type": "equipment"})), ["lionheart"], "抽 3 种不同的、只有 1 种时少出")


## 张数可以为负：拿出可以欠着，小于等于 0 抽不到，放回先填平；去向是"这一局移除"时先填平、其余记在移除
func _test_pool_debt() -> void:
	_groups += 1
	var pool := CardPool.new({"tiger": 1, "soldier": 1}, 4)
	pool.take("tiger", 3)
	_same([pool.counts.tiger, pool.left("tiger")], [-2, 0], "拿出 3 张、只有 1 张时欠着，显示 0")
	pool.take("erlang")
	_same(pool.counts.erlang, -1, "指定一张牌库里没有的牌")
	_same(_tally(pool, 100).keys(), ["soldier"], "欠着的牌抽不到")
	pool.put("tiger", 2)
	_same(pool.counts.tiger, 0, "放回先填平")
	_same(_tally(pool, 100).keys(), ["soldier"], "填平到 0 也抽不到")
	pool.put("tiger")
	_same(pool.draw(CardPool.card_filter({"races": ["beast"]})), "tiger", "放回后又能抽到")
	pool.take("tiger", 3)
	pool.put("tiger", 3, CardPool.REMOVE)
	_same([pool.counts.tiger, pool.removed.tiger], [0, 1], "这一局移除：先填平欠着的 2 张，1 张移除")
	pool.put("soldier", 1, CardPool.REMOVE)
	_same([pool.counts.soldier, pool.removed.get("soldier")], [1, 1], "这一局移除：不欠时全部移除")
	_check(not pool.has_any(CardPool.card_filter({"races": ["beast"]})), "移除的牌抽不到")


## 按权重表抽：权重是 0 的、当前抽不出的去掉，其余按原比例；都抽不出返回 -1
func _test_pool_table() -> void:
	_groups += 1
	var pool := CardPool.new({}, 5)
	var seen := {}
	for i in 4000:
		var at := pool.draw_table([0.2, 0.0, 0.2, 0.6], func(k): return k != 3)
		seen[at] = seen.get(at, 0) + 1
	var keys := seen.keys()
	keys.sort()
	_same(keys, [0, 2], "权重表去掉权重是 0 的和抽不出的项")
	_check(absf(seen[0] / 4000.0 - 0.5) < 0.03, "去掉一项后其余按原比例放大，实际 %s" % [seen])
	_same(pool.draw_table([0.5, 0.5], func(_k): return false), -1, "都抽不出时")
	_same(pool.draw_table([0.0, 0.0]), -1, "权重都是 0 时")


## 同一个种子两次结果一样；中途存成字典（再经过 JSON）读回来，接着抽的和没存过的一样
func _test_pool_save() -> void:
	_groups += 1
	var start := {"tiger": 4, "soldier": 3, "minotaur": 2, "erlang": 1}
	var a := CardPool.new(start, 99)
	var b := CardPool.new(start, 99)
	var first := []
	for i in 20:
		first.append(a.draw())
		first.append(b.draw())
	_check(range(0, 40, 2).all(func(k): return first[k] == first[k + 1]), "同一个种子抽的一样")
	a.take("tiger", 6)
	a.put("soldier", 1, CardPool.REMOVE)
	var saved := CardPool.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
	_same(saved.to_dict(), a.to_dict(), "牌库存读往返")
	var next_a := []
	var next_saved := []
	for i in 30:
		next_a.append(a.draw())
		next_saved.append(saved.draw())
		next_a.append(a.draw_table([1, 2, 3]))
		next_saved.append(saved.draw_table([1, 2, 3]))
	_same(next_saved, next_a, "读回来接着抽")


## 数值的算法：先加减、后乘除、取整一次（半数进一）、花费不低于 0、固定值最后盖掉（几个时花费取小的、收入取大的）、和先后无关
func _test_stats() -> void:
	_groups += 1
	var state := _state()
	var entries := [
		{"stat": "level_cost", "op": "add", "value": -8},
		{"stat": "level_cost", "op": "mul", "value": 0.5},
	]
	state.modifiers = entries
	_same(state.stat("level_cost", 30), 11, "升级花费 30，减 8 和减半")
	state.modifiers = [entries[1], entries[0]]
	_same(state.stat("level_cost", 30), 11, "条目的先后不影响结果")
	state.modifiers = [{"stat": "round_gold", "op": "mul", "value": 0.5}]
	_same([state.stat("round_gold", 5), state.stat("round_gold", 7), state.stat("round_gold", 3)], [3, 4, 2], "取整：四舍五入、半数进一")
	state.modifiers = [{"stat": "round_gold", "op": "mul", "value": 0.7}]
	_same(state.stat("round_gold", 5), 4, "3.5 也进一（不被浮点误差算成 3.4999…）")
	state.modifiers = [{"stat": "refresh_cost", "op": "add", "value": -5}]
	_same(state.stat("refresh_cost", 1), 0, "花费最低是 0")
	state.modifiers = [{"stat": "round_gold", "op": "add", "value": -15}]
	_same(state.stat("round_gold", 10), -5, "收入不限下限")
	state.modifiers = [
		{"stat": "buy_cost", "op": "set", "value": 2},
		{"stat": "buy_cost", "op": "add", "value": 10},
		{"stat": "buy_cost", "op": "set", "value": 1},
		{"stat": "round_gold", "op": "set", "value": 2},
		{"stat": "round_gold", "op": "set", "value": 5},
	]
	_same([state.stat("buy_cost", 3), state.stat("round_gold", 1)], [1, 5], "几个固定值：花费取小的，收入取大的，盖掉加减")
	_same(state.stat("refresh_cost", 1), 1, "别的数不受影响")
	state.modifiers = [{"stat": "odds_2", "op": "mul", "value": 2.5}, {"stat": "odds_3", "op": "set", "value": 0.25}]
	_same([state.weight("odds_2", 0.3), state.weight("odds_3", 0.1)], [0.75, 0.25], "权重不取整")


## 开局（正式数据）：初始金币、1 级、经验 0、牌库装满、商店一批 4 个角色格 2 个装备格，都是 1★
func _test_first_round() -> void:
	_groups += 1
	var economy := RunConfig.load_economy()
	var state := RunState.new(RunConfig.new(7))
	var first := state.start_round()
	_same([state.turn, state.gold, state.level, state.xp, state.locked, state.hand, state.lineup()], [1, int(economy.start_gold), 1, 0, false, [], []], "开局的状态")
	_same(_types(first.events), ["round", "refresh"], "开局发生的事")
	_same(state.shop.size(), int(economy.shop.character) + int(economy.shop.equipment), "商店的格子数")
	for i in state.shop.size():
		var c := CardDB.card(state.shop[i])
		var type := "character" if i < int(economy.shop.character) else "equipment"
		if c.type != type or c.star != 1 or CardDB.is_awakened(state.shop[i]):
			failures.append(_prefix + "开局商店第 %d 格应是 1★ %s：%s" % [i, type, state.shop[i]])
	_same(state.pool.counts.size(), CardDB.all().size(), "牌库是全部原卡")
	_same(state.pool.counts.tiger + state.shop.count("tiger"), int(economy.copies.character[0]), "1★ 角色每种的张数")
	_same(state.pool.counts.erlang, int(economy.copies.character[4]), "5★ 角色每种的张数")
	_conserved(state, "开局")


## 连续几回合不花钱：利息按上一回合结束时的金币、到上限为止；每回合的金币和经验；经验够了自动升级；满级不再给经验
func _test_rounds() -> void:
	_groups += 1
	var state := _state()
	var seen := []
	for turn in range(2, 9):
		var events := state.start_round().events
		seen.append([state.turn, state.gold, state.level, state.xp])
		if turn == 2:
			_same(_types(events), ["round", "income", "xp", "level_up", "refresh"], "第 2 回合发生的事（5 金币没有利息）")
		if turn == 5:
			_same(events.slice(0, 4), [{"type": "round", "turn": 5}, {"type": "interest", "gold": 1}, {"type": "income", "gold": 4}, {"type": "xp", "amount": 2}], "第 5 回合：利息在前，再发金币、经验")
	# 金币：5 → 9 → 13 → 18(+1 利息) → 23(+1) → 29(+2，上限) → 35 → 41
	# 经验：每回合 2；升级要 2、4、6、8 → 第 2 回合 2 级，第 4 回合 3 级，第 7 回合 4 级
	_same(seen, [[2, 9, 2, 0], [3, 13, 2, 2], [4, 18, 3, 0], [5, 23, 3, 2], [6, 29, 3, 4], [7, 35, 4, 0], [8, 41, 4, 2]], "几回合的金币、等级、经验")
	state.gold = 25
	_same([state.interest(), state.interest_per_tier()], [2, 1], "利息到上限；一档 1 个")
	state.gold = 14
	_same(state.interest(), 1, "14 金币的利息")
	state.gold = -3
	_same(state.interest(), 0, "金币是负数时没有利息")
	state.gold = 50
	state.modifiers = [{"stat": "interest_cap", "op": "set", "value": 4}, {"stat": "interest", "op": "mul", "value": 2}]
	_same([state.interest(), state.interest_per_tier()], [8, 2], "利息上限提高到 4、利息翻倍（一档 2 个）")
	state.config.economy.interest_step = 5
	state.modifiers = []
	state.gold = 7
	_same(state.interest(), 1, "利息的档改成每 5 金币 1 个（改按玩家存的数）")
	state.level = 6
	state.xp = 11
	var events := state.start_round().events
	_same([state.level, state.xp, state.round_xp(), state.level_cost()], [7, 0, 0, 0], "升到满级")
	_check(events.filter(func(e): return e.type == "level_up") == [{"type": "level_up", "level": 7, "source": "xp", "cost": 0}], "满级的升级记了一条")
	state.start_round()
	_same([state.level, state.xp], [7, 0], "满级不再给经验")
	state.modifiers = [{"stat": "round_free_refreshes", "op": "add", "value": 2}, {"stat": "round_gold", "op": "add", "value": 1}]
	var before := state.gold
	events = state.start_round().events
	_same([state.free_refreshes, state.gold - before - state.interest()], [2, 5], "每回合的免费刷新次数、每回合金币 +1（改数的条目）")
	_check({"type": "free_refreshes", "count": 2} in events, "得到免费刷新记了一条")


## 刷新：概率为 0 的星级不出；一个星级没牌了按其余星级的比例出，全空了格子才空着；先放回再抽；
## 锁定后下回合不换；商店里的牌不在牌库里；同一个种子结果一样；免费次数先用；不能做的操作；钱不够
func _test_refresh() -> void:
	_groups += 1
	var state := _state()
	for i in 30:
		state.free_refreshes = 1
		state.refresh()
		if state.shop.slice(0, 2).any(func(id): return CardDB.card(id).star != 1) or CardDB.card(state.shop[2]).type != "equipment":
			failures.append(_prefix + "1 级只出 1★：%s" % [state.shop])
			break
	# 1 级的 1★ 角色只有 tiger、soldier 各 3 张：两格摆着 2 张，每次都先放回再抽，不会越抽越少
	_conserved(state, "刷新 30 次之后")
	state.level = 2  # 1★、2★ 各半
	# 1★ 角色都被买走了：商店的角色格买空，牌库里一张不剩
	state.shop[0] = ""
	state.shop[1] = ""
	state.pool.take("tiger", state.pool.counts.tiger)
	state.pool.take("soldier", state.pool.counts.soldier)
	for i in 20:
		state.free_refreshes = 1
		state.refresh()
		if not state.shop.slice(0, 2).all(func(id): return id == "" or CardDB.card(id).star == 2):
			failures.append(_prefix + "1★ 角色抽空后应全出 2★：%s" % [state.shop])
			break
	# tiger_man 只有 2 张：两格都出 2★ 时两格都是它；1★ 没牌了不会让格子空着
	_same(state.shop.slice(0, 2), ["tiger_man", "tiger_man"], "1★ 抽空后角色格按其余星级出")
	state.pool.take("tiger_man", 5)
	state.free_refreshes = 1
	state.refresh()
	_same(state.shop.slice(0, 2), ["", ""], "这个等级能出的星级都没牌，格子空着")
	_same(CardDB.card(state.shop[2]).type, "equipment", "装备格照常")

	var a := _state(5)
	var b := _state(5)
	for i in 10:
		a.free_refreshes = 1
		b.free_refreshes = 1
		a.refresh()
		b.refresh()
		if a.shop != b.shop:
			failures.append(_prefix + "同一个种子刷新的结果应一样：%s、%s" % [a.shop, b.shop])
			break

	state = _state(3)
	var shop := state.shop.duplicate()
	_same(state.set_locked(true).events, [{"type": "lock", "locked": true}], "锁定")
	_same(state.set_locked(true).reason, "same", "已经锁定了再锁")
	var events := state.start_round().events
	_same([state.shop, state.locked], [shop, false], "锁定后下回合不换，然后解锁")
	_check({"type": "lock", "locked": false} in events and not "refresh" in _types(events), "锁定的回合记解锁、不记刷新")
	state.start_round()
	_check(state.shop != shop, "解锁后下回合换一批")

	state = _state(4)
	state.gold = 3
	state.free_refreshes = 1
	var out := state.refresh()
	_same([out.events[0].source, out.events[0].cost, state.gold, state.free_refreshes], ["free", 0, 3, 0], "先用免费刷新")
	out = state.refresh()
	_same([out.events[0].source, out.events[0].cost, state.gold], ["manual", 1, 2], "再刷新花钱")
	state.set_locked(true)
	out = state.refresh()
	_same([_types(out.events), state.locked], [["refresh", "lock"], false], "手动刷新后不再锁定")
	state.blocked = ["refresh"]
	shop = state.shop.duplicate()
	_same([state.refresh().reason, state.can_refresh(), state.shop, state.gold], ["blocked", "blocked", shop, 1], "不能刷新的回合")
	state.blocked = []
	state.gold = 0
	_same([state.refresh().reason, state.shop, state.gold], ["no_gold", shop, 0], "钱不够不刷新")
	state.gold_floor = -2
	state.refresh()
	state.refresh()
	_same([state.gold, state.can_refresh()], [-2, "no_gold"], "金币的下限是 -2 时能花到 -2")
	state.modifiers = [{"stat": "refresh_cost", "op": "set", "value": 0}]
	_same([state.can_refresh(), state.refresh_cost()], ["", 0], "刷新价格变为 0")
	_conserved(state, "刷新之后")


## 买：钱不够不买；买走的格子空着；"这一批刷出来时牌库的张数"买了不变；买的价格是星级
func _test_buy() -> void:
	_groups += 1
	var state := _state(6)
	state.level = 2
	state.free_refreshes = 9
	while CardDB.card(state.shop[0]).star != 2:
		state.refresh()
	var id: String = state.shop[0]
	state.gold = 1
	_same([state.buy_cost(id), state.can_buy(0), state.buy(0).reason, state.shop[0], state.gold, state.hand], [2, "no_gold", "no_gold", id, 1, []], "钱不够不买")
	state.gold = 5
	var out := state.buy(0)
	_same(out.events, [{"type": "buy", "slot": 0, "card": id, "cost": 2}, {"type": "gain", "card": id, "to": [RunState.HAND, 0]}], "买")
	_same([state.gold, state.shop[0], state.hand], [3, "", [_item(id)]], "买走的格子空着")
	_same([state.buy(0).reason, state.can_buy(9)], ["empty", "empty"], "空格、没有的格子不能买")
	state.blocked = ["buy"]
	_same(state.buy(1).reason, "blocked", "不能购买的回合")
	state.blocked = []
	state.modifiers = [{"stat": "buy_cost", "op": "add", "value": -1}]
	_same(state.buy_cost(state.shop[2]), CardDB.card(state.shop[2]).star - 1, "买牌价格减 1")
	_same(state.owned(id), 1, "自己有几张")
	_conserved(state, "买了之后")


## 升级：价格是还差的经验；买一整级、经验清零、不刷新商店；满级不能买
func _test_level() -> void:
	_groups += 1
	var state := _state()
	state.start_round()  # 2 级，经验 0
	state.start_round()  # 2 级，经验 2
	_same([state.level, state.xp, state.level_cost()], [2, 2, 2], "升级的价格是还差的经验")
	var shop := state.shop.duplicate()
	var gold := state.gold
	var out := state.buy_level()
	_same(out.events, [{"type": "level_up", "level": 3, "source": "buy", "cost": 2}], "买一级")
	_same([state.level, state.xp, state.gold, state.shop], [3, 0, gold - 2, shop], "买一级之后（不刷新商店）")
	state.modifiers = [{"stat": "level_cost", "op": "add", "value": -2}, {"stat": "level_cost", "op": "mul", "value": 0.5}]
	_same(state.level_cost(), 2, "升级花费减 2 再减半：(6 - 2) ÷ 2")
	state.gold = 1
	_same([state.buy_level().reason, state.level], ["no_gold", 3], "钱不够不升级")
	state.gold = 99
	state.blocked = ["level_up"]
	_same(state.can_buy_level(), "blocked", "不能升级的回合")
	state.blocked = []
	state.modifiers = []
	while state.level < RunState.MAX_LEVEL:
		state.buy_level()
	_same([state.level, state.can_buy_level(), state.buy_level().reason, state.level_cost()], [7, "max_level", "max_level", 0], "满级")
	_same(state.slots(), 7, "满级上阵人数")
	state.modifiers = [{"stat": "slots", "op": "add", "value": 3}]
	_same(state.slots(), RunState.LINEUP_SIZE, "上阵人数不超过队列的格数")


## 卖：按原价（星级），角色、装备一样；觉醒的（3 倍、回牌库 3 张）、带装备的（只卖角色，装备留下变成手牌）
func _test_sell() -> void:
	_groups += 1
	var state := _state()
	state.hand = [_item("tiger"), _item("soldier", "lionheart"), _item("lionheart")]
	state.lineup_slots[1] = _item("minotaur_awakened", "venom_sac")
	for item in [["tiger", 1], ["soldier", 1], ["lionheart", 2], ["minotaur", 3], ["venom_sac", 1]]:
		state.pool.take(item[0], item[1])
	_conserved(state, "卖之前")
	var gold := state.gold
	var tiger: int = state.pool.counts.tiger
	var out := state.sell([RunState.HAND, 0])
	_same(out.events, [{"type": "sell", "card": "tiger", "from": [RunState.HAND, 0], "price": 1}, {"type": "lose", "card": "tiger", "from": [RunState.HAND, 0], "to": CardPool.RETURN}], "卖一张普通牌")
	_same([state.gold - gold, state.pool.counts.tiger - tiger, state.hand.size()], [1, 1, 2], "卖 1★ 得 1、回牌库 1 张")
	out = state.sell([RunState.HAND, 0])
	_same(state.hand, [_item("lionheart"), _item("lionheart")], "卖手牌里带装备的角色：装备留在原处")
	_check({"type": "unequip", "card": "lionheart", "from": [RunState.HAND, 0], "to": [RunState.HAND, 0]} in out.events, "装备回手牌记了一条")
	gold = state.gold
	var minotaur: int = state.pool.counts.minotaur
	var star: int = CardDB.card("minotaur").star
	_same([state.sell_price("minotaur"), state.sell_price("minotaur_awakened"), state.sell_price("erlang")], [star, star * 3, 5],
		"按原价卖：星级，觉醒的 3 倍")
	_same(state.sell_price("lionheart"), CardDB.card("lionheart").star, "装备也按原价")
	out = state.sell([RunState.LINEUP, 1])
	_same([state.gold - gold, state.pool.counts.minotaur - minotaur, state.lineup_slots[1], state.hand[-1]], [star * 3, 3, {}, _item("venom_sac")],
		"卖场上觉醒的带装备的角色：得原价的 3 倍、回牌库 3 张、装备在手牌末尾")
	_same(_types(out.events), ["sell", "lose", "unequip"], "卖场上带装备的角色记的事")
	_same([state.sell([RunState.LINEUP, 1]).reason, state.sell([RunState.SHOP, 0]).reason], ["empty", "empty"], "空卡位、商店的牌不能卖")
	state.hand.append({"note": "道具牌"})
	_same(state.sell([RunState.HAND, state.hand.size() - 1]).reason, "unknown", "认不出的牌不能卖")
	state.blocked = ["sell"]
	_same(state.sell([RunState.HAND, 0]).reason, "blocked", "不能卖出的回合")
	_conserved(state, "卖了之后")


## 摆阵表的每一行（手牌、场上之间），没解锁的卡位，第一个空卡位
func _test_drops() -> void:
	_groups += 1
	var state := _state()
	state.level = 3  # 3 个卡位
	var H := RunState.HAND
	var L := RunState.LINEUP
	_deal(state, [_item("tiger", "lionheart"), _item("soldier"), _item("venom_sac"), _item("tiger_man")])
	_same(state.first_empty_slot(), 0, "第一个空卡位")
	var out := state.drop([H, 0], [L, 1])
	_same(out.events, [{"type": "move", "card": "tiger", "from": [H, 0], "to": [L, 1]}], "手牌的角色上场")
	_same([state.lineup_slots[1], state.hand.size()], [_item("tiger", "lionheart"), 3], "上场带着装备")
	_same(state.first_empty_slot(), 0, "第一个空卡位（中间可以空着）")
	_same(state.drop([H, 0], [L, state.first_empty_slot()]).events[0].to, [L, 0], "双击上场到第一个空卡位")
	_same(state.lineup(), [["soldier", "", [], []], ["tiger", "lionheart", [], []]], "交给战斗的阵容（[角色, 装备, 角色的标签, 装备的标签]）")
	# 手牌：venom_sac、tiger_man
	out = state.drop([H, 1], [L, 1])
	_same(out.events, [{"type": "move", "card": "tiger_man", "from": [H, 1], "to": [L, 1]}, {"type": "move", "card": "tiger", "from": [L, 1], "to": [H, 1]}], "手牌的角色替换场上的")
	_same([state.lineup_slots[1], state.hand], [_item("tiger_man"), [_item("venom_sac"), _item("tiger", "lionheart")]], "被换下来的带着装备回到手牌原来的位置")
	_same(state.can_drop([H, 0], [L, 2]), "no_target", "装备不能放到空卡位")
	out = state.drop([H, 0], [L, 1])
	_same(out.events, [{"type": "equip", "card": "venom_sac", "from": [H, 0], "at": [L, 1]}], "手牌的装备装上")
	state.hand.insert(0, _item("lionheart"))
	state.pool.take("lionheart")
	out = state.drop([H, 0], [L, 1])
	_same(out.events, [{"type": "equip", "card": "lionheart", "from": [H, 0], "at": [L, 1]}, {"type": "unequip", "card": "venom_sac", "from": [L, 1], "to": [H, 0]}], "换装备")
	_same([state.lineup_slots[1], state.hand[0]], [_item("tiger_man", "lionheart"), _item("venom_sac")], "旧装备回到手牌原来的位置")
	# 场上：soldier、tiger_man+lionheart、空
	out = state.drop([L, 0], [L, 2])
	_same([out.events, state.lineup_slots.slice(0, 3)], [[{"type": "move", "card": "soldier", "from": [L, 0], "to": [L, 2]}], [{}, _item("tiger_man", "lionheart"), _item("soldier")]], "场上的角色移到空卡位，原位置空出来")
	out = state.drop([L, 1], [L, 2])
	_same(state.lineup_slots.slice(0, 3), [{}, _item("soldier"), _item("tiger_man", "lionheart")], "场上的角色互换，各带各的装备")
	_same(_types(out.events), ["move", "move"], "互换记两条")
	_same([state.can_drop([L, 1], [L, 3]), state.can_drop([H, 1], [L, 5]), state.can_drop([H, 1], [L, -1])], ["locked_slot", "locked_slot", "no_slot"], "没解锁的卡位、没有空卡位")
	_same([state.can_drop([L, 1], [L, 1]), state.can_drop([L, 0], [L, 1]), state.can_drop([L, 1], [RunState.SHOP, 0])], ["same", "empty", "invalid"], "放回原处、空卡位拿不起来、不能放到商店")
	# 手牌：venom_sac、tiger+lionheart
	out = state.drop([L, 2], [H, 1])
	_same(state.hand, [_item("venom_sac"), _item("tiger_man"), _item("lionheart"), _item("tiger", "lionheart")], "场上的角色回手牌，和装备拆成两张")
	_same(out.events, [{"type": "move", "card": "tiger_man", "from": [L, 2], "to": [H, 1]}, {"type": "unequip", "card": "lionheart", "from": [L, 2], "to": [H, 2]}], "回手牌记的事")
	out = state.split(3)
	_same([state.hand.slice(3), out.events], [[_item("tiger"), _item("lionheart")], [{"type": "unequip", "card": "lionheart", "from": [H, 3], "to": [H, 4]}]], "手牌里带装备的角色拆开")
	_same([state.split(3).reason, state.split(0).reason, state.split(9).reason], ["no_equip", "no_equip", "empty"], "没有装备的不能拆")
	out = state.drop([H, 0], [H, 99])
	_same([state.hand[-1], out.events], [_item("venom_sac"), [{"type": "move", "card": "venom_sac", "from": [H, 0], "to": [H, 4]}]], "手牌调整顺序（放到末尾）")
	state.drop([H, 4], [H, 1])
	_same(state.hand.map(func(i): return i.card), ["tiger_man", "venom_sac", "lionheart", "tiger", "lionheart"], "手牌调整顺序（放到中间）")
	_same(state.can_drop([H, 4], [H, 4]), "same", "放回原处")
	# 手牌里带装备的角色拖到手牌里：拆开，装备紧跟在后面；放回原处也拆
	state.hand[3].equip = state.hand.pop_back()
	_same(state.can_drop([H, 3], [H, 3]), "", "带装备的角色放回原处不算 same")
	out = state.drop([H, 3], [H, 3])
	_same([state.hand.slice(3), out.events], [[_item("tiger"), _item("lionheart")], [{"type": "move", "card": "tiger", "from": [H, 3], "to": [H, 3]},
		{"type": "unequip", "card": "lionheart", "from": [H, 3], "to": [H, 4]}]], "带装备的角色放回原处：拆开")
	state.hand[3].equip = state.hand.pop_back()
	state.drop([H, 3], [H, 0])
	_same(state.hand.map(func(i): return [i.card, RunState.equip_id(i)]), [["tiger", ""], ["lionheart", ""], ["tiger_man", ""], ["venom_sac", ""], ["lionheart", ""]], "带装备的角色挪到最前面：拆开")
	_same([state.unequip(1).reason, state.unequip(0).reason, state.unequip(9).reason], ["no_equip", "empty", "empty"], "场上没有装备的、空卡位不能卸下")
	state.lineup_slots[1].equip = state.hand.pop_back()
	out = state.unequip(1)
	_same([state.lineup_slots[1], state.hand[-1], out.events], [_item("soldier"), _item("lionheart"), [{"type": "unequip", "card": "lionheart", "from": [L, 1], "to": [H, 4]}]],
		"场上的角色卸下装备：装备回手牌末尾，角色留在场上")
	state.level = 1  # 只有 2 个卡位：第 3 格的人还在，但不上场
	state.lineup_slots[2] = state.lineup_slots[1]
	state.lineup_slots[1] = {}
	_same([state.lineup(), state.first_empty_slot()], [[], 0], "没解锁的卡位不交给战斗")
	_conserved(state, "摆阵之后")


## 商店的牌 → 手牌、卡位、场上的角色：先买再放；买不起整个操作不发生
func _test_shop_drops() -> void:
	_groups += 1
	var state := _state()
	state.level = 3
	var H := RunState.HAND
	var L := RunState.LINEUP
	var S := RunState.SHOP
	_deal(state, [_item("tiger")], {0: _item("soldier", "lionheart")})
	_stock_shop(state, ["tiger_man", "minotaur", "venom_sac"])
	state.gold = 1
	_same([state.can_drop([S, 0], [L, 1]), state.drop([S, 0], [L, 1]).reason, state.shop[0], state.lineup_slots[1], state.gold], ["no_gold", "no_gold", "tiger_man", {}, 1], "买不起整个操作不发生")
	state.gold = 20
	_same(state.can_drop([S, 2], [L, 1]), "no_target", "商店的装备不能放到空卡位")
	var out := state.drop([S, 0], [L, 1])
	_same(out.events, [{"type": "buy", "slot": 0, "card": "tiger_man", "cost": 2}, {"type": "gain", "card": "tiger_man", "to": [L, 1]}], "从商店拖到空卡位直接上场")
	out = state.drop([S, 1], [L, 0])
	_same([state.lineup_slots[0], state.hand[-1]], [_item("minotaur"), _item("soldier", "lionheart")], "从商店拖到有人的卡位替换，换下来的放在手牌末尾")
	_same(_types(out.events), ["buy", "gain", "move"], "替换记的事")
	out = state.drop([S, 2], [L, 1])
	_same([state.lineup_slots[1], _types(out.events)], [_item("tiger_man", "venom_sac"), ["buy", "gain", "equip"]], "从商店拖到场上的角色直接装备")
	_stock_shop(state, ["soldier", "", "lionheart"])
	state.drop([S, 0], [H, 0])
	_same(state.hand[0], _item("soldier"), "从商店拖到手牌的指定位置")
	_same(state.gold, 20 - 2 - 3 - 2 - 1, "花的钱")
	_conserved(state, "从商店拖之后")


## 插入（docs/design/ui.md 5.1）：缝在哪（三个模式共用的 insert_gaps、insert_plan）；往后让、往前让、从场上拿起来的往它原来的格让、
## 没有空位；从手牌（带着装备）、场上、商店、待选的牌插；不能插的什么都不改、不记；插完合成；记的参数；张数守恒
func _test_insert() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var S := RunState.SHOP
	var P := RunState.PENDING
	_same(RunState.insert_gaps([true, true, false, true, true]), [0, 1, 4], "缝：第 0 格有牌时它的左边、相邻两格都有牌的中间")
	_same(RunState.insert_gaps([false, true, true]), [2], "第 0 格空着时最前面那张的左边不算")
	_same(RunState.insert_gaps([true, true, true]), [], "没有空位：一条缝都没有")
	_same(RunState.insert_gaps([true, true, true], 1), [0], "从这一排拿起来的：它原来的格算空位，紧挨着它两边的缝不算")
	_same(RunState.insert_plan([true, true, false, true, true], 1), {"at": 1, "moves": {1: 2}}, "往后让：到后面最近的空位为止，往后挪一格")
	_same(RunState.insert_plan([true, true, true, false, false], 0), {"at": 0, "moves": {0: 1, 1: 2, 2: 3}}, "插到最前面")
	_same(RunState.insert_plan([false, true, true, true, true], 3), {"at": 2, "moves": {1: 0, 2: 1}}, "往前让：后面没有空位，前面的牌往前挪一格，落在 k - 1")
	_same(RunState.insert_plan([true, true, true, true, false, false], 3, 1), {"at": 2, "moves": {2: 1}}, "从这一排往右插：中间的牌往它原来的格挪（后面有空位也一样）")
	_same(RunState.insert_plan([true, true, true, true, false], 1, 3), {"at": 1, "moves": {1: 2, 2: 3}}, "从这一排往左插：中间的牌往后挪到它原来的格")
	_same([RunState.insert_plan([true, true, false], 2), RunState.insert_plan([true, true, true], 1)], [{}, {}], "不是缝、没有空位：插不了")

	var state := _state()
	state.level = 5  # 5 个卡位
	var ops := []
	state.on_op = func(op: String, args: Array, _events: Array) -> void: ops.append([op, args])
	_deal(state, [_item("soldier"), _item("tiger_man", "venom_sac"), _item("lionheart")], {0: _item("tiger"), 1: _item("minotaur"), 3: _item("soldier")})
	_same([state.can_insert([H, 1], 0), state.can_insert([H, 1], 1), state.can_insert([H, 1], 3), state.can_insert([H, 2], 1), state.can_insert([H, 9], 1)],
		["", "", "invalid", "invalid", "empty"], "能插的缝（第 2 格空着，第 3 格前面不是缝）、装备不能插、没有牌")
	var before: Variant = _json(RunStateCodec.to_dict(state))
	_same([state.insert([H, 2], 1).reason, _json(RunStateCodec.to_dict(state)), ops], ["invalid", before, []], "插不了：什么都不改、不记")
	var out := state.insert([H, 1], 1)
	_same(state.lineup_slots.slice(0, 5), [_item("tiger"), _item("tiger_man", "venom_sac"), _item("minotaur"), _item("soldier"), {}], "往后让：带着装备插进去")
	_same(out.events, [{"type": "move", "card": "tiger_man", "from": [H, 1], "to": [L, 1]}, {"type": "move", "card": "minotaur", "from": [L, 1], "to": [L, 2]}],
		"插入记的事：插进来的那张、让开的每张")
	_same(ops[-1], ["insert", [[H, 1], 1]], "记的参数：从哪、插到第几个卡位前面")
	state.insert([H, 0], 0)
	_same(state.lineup_slots.slice(0, 5).map(func(i): return i.card), ["soldier", "tiger", "tiger_man", "minotaur", "soldier"], "插到最前面：一直让到最后的空位")
	state.gain("tiger_man")
	_same([state.can_insert([H, 1], 1), state.insert([H, 1], 1).reason], ["no_slot", "no_slot"], "没有空位：手牌插不了")
	out = state.insert([L, 1], 4)
	_same(state.lineup_slots.slice(0, 5).map(func(i): return i.card), ["soldier", "tiger_man", "minotaur", "tiger", "soldier"], "场上的牌没有空位也能插：中间的牌往它原来的格挪")
	_same(_types(out.events), ["move", "move", "move"], "场上的插入记的事")
	_same([state.can_insert([L, 1], 1), state.can_insert([L, 1], 2), state.can_insert([L, 1], 0)], ["invalid", "invalid", ""], "紧挨着自己两边的缝不算")
	_conserved(state, "插入之后")

	state = _state()
	state.level = 3
	_deal(state, [], {1: _item("soldier"), 2: _item("minotaur")})
	_same(state.can_insert([H, 0], 0), "empty", "没有牌")
	_stock_shop(state, ["tiger", "", "lionheart"])
	_same([state.can_insert([S, 2], 2), state.can_insert([S, 1], 2)], ["invalid", "empty"], "商店的装备不能插、空格")
	state.gold = 0
	_same(state.can_insert([S, 0], 2), "no_gold", "买不起")
	state.gold = 5
	out = state.insert([S, 0], 2)
	_same([state.lineup_slots.slice(0, 3), _types(out.events), state.gold], [[_item("soldier"), _item("tiger"), _item("minotaur")], ["buy", "gain", "move"], 4],
		"从商店插：先买，后面没有空位就往前让")
	_conserved(state, "从商店插之后")

	state = _state()
	state.level = 4
	_deal(state, [_item("tiger")], {0: _item("soldier"), 1: _item("tiger")})
	_stock_shop(state, ["tiger", "", ""])
	out = state.insert([S, 0], 1)
	_same([state.lineup_slots.slice(0, 4), state.hand], [[_item("soldier"), _item("tiger_awakened"), {}, {}], []], "插完凑够三张：落在场上最靠前那张的位置")
	_same(_types(out.events), ["buy", "gain", "move", "awaken"], "插入之后合成")
	_conserved(state, "插入合成之后")

	state = _state()
	state.level = 4
	ops.clear()
	state.on_op = func(op: String, args: Array, _events: Array) -> void: ops.append([op, args])
	_deal(state, [_item("soldier")], {0: _item("tiger"), 1: _item("minotaur")})
	for id in ["tiger_man", "soldier", "lionheart"]:
		state.pool.take(id)
	state.pending_cards.append({"kind": "pack", "source": "beast_low", "cards": ["tiger_man", "soldier", "lionheart"]})
	_same([state.can_insert([P, 2], 1), state.can_insert([P, 0], 1), state.can_refresh()], ["invalid", "", "pending_cards"], "待选的装备不能插")
	out = state.insert([P, 0], 1)
	_same([state.lineup_slots.slice(0, 3), state.card_offer(), _types(out.events)], [[_item("tiger"), _item("tiger_man"), _item("minotaur")], {}, ["choose", "gain", "move"]],
		"从待选的牌插：先选再插")
	_same(ops[-1], ["insert", [[P, 0], 1]], "从待选的牌插记的参数")
	state.gain("soldier")
	for id in ["soldier", "lionheart"]:
		state.pool.take(id)
	state.pending_cards.append({"kind": "pack", "source": "beast_low", "cards": ["soldier", "lionheart"]})
	out = state.insert([P, 0], 1)
	_same([state.lineup_slots.slice(0, 4), state.hand, _types(out.events)], [[_item("tiger"), _item("tiger_man"), _item("minotaur"), {}], [_item("soldier_awakened")],
		["choose", "gain", "awaken"]], "正好凑够三张：只算选中，进手牌末尾再合成")
	_conserved(state, "从待选的牌插之后")
	for id in ["minotaur", "lionheart"]:
		state.pool.take(id)
	state.pending_cards.append({"kind": "swap", "source": "beast_low", "cards": ["minotaur", "lionheart"]})
	_same(state.can_insert([P, 0], 1), "invalid", "置换的不能插")


## 下场时拆不拆装备（drop 的 split，页面按设置传）：不拆时场上的角色带着装备整张回手牌；手牌里拖一下、被替换下来的不看它；
## 记的参数：拆时和以前一样，不拆时多一项 false
func _test_drop_split() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state()
	state.level = 3
	var ops := []
	state.on_op = func(op: String, args: Array, _events: Array) -> void: ops.append([op, args])
	_deal(state, [_item("soldier")], {0: _item("tiger", "lionheart"), 1: _item("minotaur", "venom_sac")})
	var out := state.drop([L, 0], [H, 1], false)
	_same([state.hand, out.events], [[_item("soldier"), _item("tiger", "lionheart")], [{"type": "move", "card": "tiger", "from": [L, 0], "to": [H, 1]}]],
		"不拆：带着装备整张回手牌")
	state.drop([H, 1], [H, 1], false)
	_same(state.hand, [_item("soldier"), _item("tiger"), _item("lionheart")], "手牌里带装备的角色拖一下照样拆开")
	state.drop([L, 1], [H, 0])
	_same(state.hand.slice(0, 2), [_item("minotaur"), _item("venom_sac")], "不给是拆")
	_same(ops, [["drop", [[L, 0], [H, 1], false]], ["drop", [[H, 1], [H, 1], false]], ["drop", [[L, 1], [H, 0]]]], "记的参数：不拆时多一项 false")
	_conserved(state, "下场之后")


## 三张合成：三张都在手牌、两张在场一张买来、三张都带装备；落点和空出来的位置；觉醒的不再合成；买第三张时钱不够不合成
func _test_merge() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state()
	_deal(state, [_item("soldier"), _item("tiger"), _item("lionheart"), _item("tiger")])
	_stock_shop(state, ["tiger", "soldier", "venom_sac"])
	var counts := state.pool.counts.duplicate()
	var out := state.buy(0)
	_same(state.hand, [_item("soldier"), _item("tiger_awakened"), _item("lionheart")], "三张都在手牌：落在最靠前那张的位置，另外两张去掉")
	_same(out.events.slice(2), [{"type": "awaken", "card": "tiger_awakened", "at": [H, 1], "from": [[H, 3], [H, 4]]}], "合成记的事")
	_same([state.pool.counts, state.owned("tiger")], [counts, 3], "合成不动牌库，觉醒的算 3 张")

	state = _state()
	state.level = 4
	_deal(state, [_item("lionheart"), _item("tiger", "venom_sac")], {1: _item("tiger", "lionheart"), 3: _item("tiger", "lionheart")})
	_stock_shop(state, ["tiger", "", ""])
	state.gold = 0
	_same([state.buy(0).reason, state.lineup_slots[1].card], ["no_gold", "tiger"], "买第三张时钱不够不合成")
	state.gold = 1
	_conserved(state, "合成之前")
	out = state.drop([RunState.SHOP, 0], [L, 0])
	# 四张 tiger：场上第 0 格（买来的）、第 1 格、第 3 格，手牌第 1 张；先看场上，所以合成场上的三张，落在第 0 格
	_same(state.lineup_slots.slice(0, 4), [_item("tiger_awakened"), {}, {}, {}], "落在场上最靠前那张的位置，另外两张的位置空出来、不往前补")
	_same(state.hand, [_item("lionheart"), _item("tiger", "venom_sac"), _item("lionheart"), _item("lionheart")], "另外两张的装备回手牌末尾，第四张留在手牌")
	_same(out.events.filter(func(e): return e.type == "awaken"), [{"type": "awaken", "card": "tiger_awakened", "at": [L, 0], "from": [[L, 1], [L, 3]]}], "场上的合成")
	_conserved(state, "场上合成之后")

	state = _state()
	state.level = 4
	_deal(state, [_item("soldier", "venom_sac"), _item("tiger_man", "lionheart")], {2: _item("soldier", "lionheart")})
	out = state.drop([RunState.HAND, 0], [L, 0])
	_same(out.events, [{"type": "move", "card": "soldier", "from": [H, 0], "to": [L, 0]}], "摆阵不让牌变多，不合成")
	var events := state._replace([H, 0], "soldier")  # 原地换出第三张：三张都带装备
	_same([state.lineup_slots[0], state.lineup_slots[2], state.hand], [_item("soldier_awakened", "venom_sac"), {}, [_item("lionheart"), _item("lionheart")]], "三张都带装备：保留落点的装备，另外两张的回手牌")
	_same(events.slice(1), [{"type": "awaken", "card": "soldier_awakened", "at": [L, 0], "from": [[L, 2], [H, 0]]},
		{"type": "unequip", "card": "lionheart", "from": [L, 2], "to": [H, 0]}, {"type": "unequip", "card": "lionheart", "from": [H, 0], "to": [H, 1]}], "三张带装备合成记的事")
	state.gain("soldier")
	state.gain("soldier")
	state.gain("soldier_awakened")
	_same(state.owned("soldier"), 3 + 2 + 3, "觉醒的不和普通的、觉醒的合成")
	_conserved(state, "带装备合成之后")


## 标签跟着牌走（docs/design/adventure.md 6.1）：上场、互换、回手牌、拆开、卸下、换装备都整项搬，装备带着自己的标签；
## 原地换留着；觉醒时另外两张的接在落点那张后面，它们的装备带着标签回手牌；卖出、拿走就没了；存读之后一样
func _test_tags_follow() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var tag := func(amount: int, source: String) -> Dictionary: return {"kind": "strength", "amount": amount, "source": source}
	var tagged := func(card: String, tags: Array, equip := "", equip_tags := []) -> Dictionary:
		var item := _item(card, equip)
		item.tags = tags
		if equip:
			item.equip.tags = equip_tags
		return item
	var state := _state()
	state.level = 4
	_deal(state, [tagged.call("tiger", [tag.call(1, "a")], "lionheart", [tag.call(2, "b")]), tagged.call("venom_sac", [tag.call(3, "c")]),
		tagged.call("soldier", [tag.call(4, "d")])])
	state.drop([H, 0], [L, 0])
	state.drop([H, 1], [L, 1])
	_same([state.lineup_slots[0], state.lineup_slots[1]], [tagged.call("tiger", [tag.call(1, "a")], "lionheart", [tag.call(2, "b")]),
		tagged.call("soldier", [tag.call(4, "d")])], "上场整项搬")
	_same(state.lineup()[0], ["tiger", "lionheart", [tag.call(1, "a")], [tag.call(2, "b")]], "交给战斗的阵容带着角色、装备各自的标签")
	state.drop([L, 0], [L, 1])
	_same(state.lineup_slots[1], tagged.call("tiger", [tag.call(1, "a")], "lionheart", [tag.call(2, "b")]), "互换各带各的")
	state.drop([H, 0], [L, 1])
	_same([state.lineup_slots[1].equip, state.hand[-1]], [tagged.call("venom_sac", [tag.call(3, "c")]), tagged.call("lionheart", [tag.call(2, "b")])],
		"换装备：新的带着标签装上，旧的带着标签回手牌")
	state.unequip(1)
	_same(state.hand[-1], tagged.call("venom_sac", [tag.call(3, "c")]), "卸下的装备带着标签")
	state.drop([L, 0], [H, 0])
	_same(state.hand[0], tagged.call("soldier", [tag.call(4, "d")]), "回手牌带着标签")
	state.drop([H, 1], [L, 1])
	state.drop([L, 1], [H, 0])
	_same(state.hand.slice(0, 2), [tagged.call("tiger", [tag.call(1, "a")]), tagged.call("lionheart", [tag.call(2, "b")])], "回手牌时拆开，装备带着自己的标签")
	state.hand[0].equip = state.hand.pop_at(1)
	state.split(0)
	_same(state.hand.slice(0, 2), [tagged.call("tiger", [tag.call(1, "a")]), tagged.call("lionheart", [tag.call(2, "b")])], "手牌里拆开")
	state._replace([H, 0], "tiger_man")
	_same(state.hand[0], tagged.call("tiger_man", [tag.call(1, "a")]), "原地换（变掉）留着标签")
	var saved := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same([saved.hand, saved.lineup_slots], [state.hand, state.lineup_slots], "存读之后一样（标签里的数还是整数）")
	var price := state.sell_price("tiger_man")
	var gold := state.gold
	state.hand[0].equip = state.hand.pop_at(1)
	state.sell([H, 0])
	_same([state.gold - gold, state.hand[0]], [price, tagged.call("lionheart", [tag.call(2, "b")])], "卖掉：牌的标签没了，装备带着标签留下")
	_conserved(state, "搬动之后")

	state = _state()
	state.level = 4
	_deal(state, [tagged.call("soldier", [tag.call(1, "a")], "lionheart", [tag.call(2, "b")]), tagged.call("soldier", [tag.call(3, "c")], "venom_sac", [tag.call(4, "d")])],
		{2: tagged.call("soldier", [tag.call(5, "e"), tag.call(6, "f")])})
	state._replace([H, 0], "soldier")
	_same(state.lineup_slots[2], tagged.call("soldier_awakened", [tag.call(5, "e"), tag.call(6, "f"), tag.call(1, "a"), tag.call(3, "c")]),
		"觉醒：落点那张留着自己的标签，另外两张的接在后面")
	_same(state.hand, [tagged.call("lionheart", [tag.call(2, "b")]), tagged.call("venom_sac", [tag.call(4, "d")])], "另外两张的装备带着标签回手牌")
	_conserved(state, "带标签合成之后")


## 给牌、收牌、换牌：拿到（gain：指定、牌库里没有、觉醒的）、拿走（_lose：回牌库、这一局移除）、原地换（_replace：普通、觉醒、带装备）
func _test_entries() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state()
	state.level = 3
	var out := state.gain("erlang")
	_same([out.events, state.pool.counts.erlang, state.pool.left("erlang")], [[{"type": "gain", "card": "erlang", "to": [H, 0]}], -1, 0], "拿到一张卡池里没有的牌：牌库欠着")
	state.gain("minotaur")
	state.gain("minotaur")
	out = state.gain("minotaur")
	_same([state.hand, _types(out.events)], [[_item("erlang"), _item("minotaur_awakened")], ["gain", "awaken"]], "拿到 3 张相同的自动合成")
	var counts: int = state.pool.counts.tiger_man
	out = state.gain("tiger_man_awakened")
	_same([state.hand[-1], state.pool.counts.tiger_man - counts], [_item("tiger_man_awakened"), -3], "拿到一张觉醒的：牌库拿 3 张")
	_same(state.gain("nothing").reason, "unknown", "不是卡牌的 id")
	state.drop([H, 1], [L, 0])
	state.drop([H, 1], [L, 1])
	state.gain("venom_sac")
	state.drop([H, 1], [L, 1])
	# 场上：minotaur*、tiger_man*+venom_sac；手牌：erlang
	var before := state.pool.counts.duplicate()
	var events := state._replace([L, 1], "tiger")
	_same(events, [{"type": "replace", "at": [L, 1], "old": "tiger_man_awakened", "card": "tiger_awakened"}], "原地换觉醒的")
	_same([state.lineup_slots[1], state.pool.counts.tiger_man - before.tiger_man, state.pool.counts.tiger - before.tiger], [_item("tiger_awakened", "venom_sac"), 3, -3], "觉醒的换完仍是觉醒的、装备不变，旧的还 3 张、新的拿 3 张")
	state._replace([H, 0], "soldier", CardPool.REMOVE)
	_same([state.hand[0], state.pool.counts.erlang, state.pool.removed.get("erlang", 0)], [_item("soldier"), 0, 0], "原地换普通的；去向是移除时先填平欠着的")
	state.gain("soldier")
	state._replace([L, 0], "soldier_awakened")
	_same([state.lineup_slots[0], state.hand.size()], [_item("soldier_awakened"), 2], "给觉醒牌的 id 也按原来的形态换")
	state._replace([H, 1], "tiger")
	state._replace([H, 0], "tiger")
	_same(state.hand, [_item("tiger"), _item("tiger")], "换成两张普通的")
	_same(_types(state._replace([L, 0], "minotaur")), ["replace"], "觉醒的换完不和普通的合成")
	_same(_types(state._replace([H, 0], "tiger_man")), ["replace"], "原地换让牌变少时不合成")
	state._replace([H, 0], "tiger")
	state.gain("soldier")
	events = state._replace([H, 2], "tiger")
	_same([_types(events), state.hand], [["replace", "awaken"], [_item("tiger_awakened")]], "原地换凑够三张合成")
	_conserved(state, "原地换之后")
	var owed: int = state.pool.counts.minotaur
	events = state._lose([L, 0], CardPool.REMOVE)
	_same([events, state.pool.counts.minotaur, state.pool.removed.get("minotaur", 0)], [[{"type": "lose", "card": "minotaur_awakened", "from": [L, 0], "to": CardPool.REMOVE}], 0, 3 + owed], "拿走一张觉醒的、这一局移除：先填平欠着的，其余移除")
	_same([_types(state._lose([L, 1], CardPool.RETURN)), state.hand[-1]], [["lose", "unequip"], _item("venom_sac")], "拿走带装备的：装备留在手牌")
	_conserved(state, "拿走之后")


## 手牌里有认不出的项：能挪顺序，不能上场、装备、卖、拆开；别的操作照常
func _test_unknown_items() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state()
	var scroll := {"item": "xp_scroll", "uses": 1}
	state.hand = [scroll.duplicate(), {"card": "nothing", "tags": []}]
	state.gain("tiger")
	_same([state.can_drop([H, 0], [L, 0]), state.can_drop([H, 1], [L, 0]), state.sell([H, 0]).reason, state.split(0).reason], ["unknown", "unknown", "unknown", "no_equip"], "认不出的牌")
	state.drop([H, 0], [H, 2])
	_same(state.hand, [{"card": "nothing", "tags": []}, _item("tiger"), scroll], "认不出的牌能挪顺序")
	state.drop([H, 1], [L, 0])
	state.gain("tiger")
	state.gain("tiger")
	_same([state.lineup_slots[0], state.hand], [_item("tiger_awakened"), [{"card": "nothing", "tags": []}, scroll]], "别的操作照常")
	_same(state.owned("nothing"), 0, "认不出的牌不算张数")


## "发生了什么"：3.4 列的每件事都有一条（进入回合、利息、发钱、经验、升级、免费刷新、刷新、锁定、买、卖、得到、失去、合成……）
func _test_event_kinds() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := RunState.new(RunConfig.new(11, ECONOMY.duplicate(true), CARDS))
	var seen := {}
	var log := func(out: RunState.Outcome):
		for e in out.events:
			seen[e.type] = true
	log.call(state.start_round())
	state.gold = 30
	state.modifiers = [{"stat": "round_free_refreshes", "op": "add", "value": 1}]
	log.call(state.start_round())
	log.call(state.refresh())
	log.call(state.refresh())
	log.call(state.set_locked(true))
	log.call(state.buy_level())
	_stock_shop(state, ["tiger", "tiger", "lionheart"])
	log.call(state.buy(0))
	log.call(state.drop([RunState.SHOP, 1], [L, 0]))
	log.call(state.gain("tiger"))
	log.call(state.drop([RunState.SHOP, 2], [L, 0]))
	log.call(state.gain("venom_sac"))
	log.call(state.drop([H, 0], [L, 0]))
	log.call(state.drop([L, 0], [L, 1]))
	log.call(state._finish(state._replace([L, 1], "soldier")))
	log.call(state.sell([L, 1]))
	log.call(state._finish(state._lose([H, 0], CardPool.RETURN)))
	state.gain("venom_sac")
	state.gain("soldier")
	log.call(state.sort_hand())
	var kinds := ["round", "interest", "income", "xp", "level_up", "free_refreshes", "refresh", "lock", "buy", "sell", "gain", "lose",
		"unequip", "move", "equip", "replace", "awaken", "sort"]
	_same(kinds.filter(func(k): return not seen.has(k)), [], "没有出现的事")
	_same(seen.keys().filter(func(k): return not k in kinds), [], "文档里没写的事")


## 存和读：全部状态（含随机数、按玩家存的数、认不出的手牌）往返不变；读回来再做同样的一串操作（含刷新），结果逐项相同。
## 天赋一直生效的不存档、读的时候现算，在 talent_tests.gd 里查
func _test_save() -> void:
	_groups += 1
	var state := _state(31)
	state.gold = 40
	state.config.economy.interest_step = 5
	state.free_refreshes = 2
	state.set_locked(true)
	state.buy(0)
	state.drop([RunState.HAND, 0], [RunState.LINEUP, 0])
	state.buy(2)
	state.hand.append({"item": "xp_scroll", "uses": 2})
	state.rng.randi()
	var saved := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same(_json(RunStateCodec.to_dict(saved)), _json(RunStateCodec.to_dict(state)), "存读往返")
	_same(saved.hand[-1], {"item": "xp_scroll", "uses": 2}, "认不出的手牌存读不丢")
	var steps := [
		func(s: RunState): return s.refresh(),
		func(s: RunState): return s.refresh(),
		func(s: RunState): return s.refresh(),
		func(s: RunState): return s.buy(1),
		func(s: RunState): return s.start_round(),
		func(s: RunState): return s.buy_level(),
		func(s: RunState): return s.gain("tiger"),
		func(s: RunState): return s.start_round(),
		func(s: RunState): return s.refresh(),
	]
	for step in steps:
		var a: RunState.Outcome = step.call(state)
		var b: RunState.Outcome = step.call(saved)
		if _json(a.events) != _json(b.events) or a.reason != b.reason:
			failures.append(_prefix + "读回来接着操作的结果不同：%s、%s" % [a.events, b.events])
			break
	_same(_json(RunStateCodec.to_dict(saved)), _json(RunStateCodec.to_dict(state)), "读回来接着操作之后的状态")
	_same([saved.rng.randi(), saved.pool.rng.randi()], [state.rng.randi(), state.pool.rng.randi()], "两个随机数序列都接得上")


## 随机挑一个位置（含越界的）
func _random_place(state: RunState, pick: RandomNumberGenerator) -> Array:
	var zone: String = [RunState.HAND, RunState.LINEUP, RunState.SHOP][pick.randi_range(0, 2)]
	var size: int = state._zone(zone).size()
	return [zone, pick.randi_range(-1, size)]


## 场上、手牌里 at 的牌是什么（character、equipment；空的、商店的、效果牌、认不出的是 ""）：随机的拿走、原地换只对它们做
func _card_kind(state: RunState, at: Array) -> String:
	return "" if at[0] == RunState.SHOP else state._kind(state.item_at(at))


## 随机做一个操作（拿到、拿走、原地换，摆阵、插入、买卖、刷新、升级、进入回合……），偶尔发点钱
func _random_op(state: RunState, pick: RandomNumberGenerator) -> RunState.Outcome:
	match pick.randi_range(0, 16):
		0:
			return state.start_round()
		1:
			return state.refresh()
		2:
			return state.set_locked(pick.randf() < 0.5)
		3:
			return state.buy(pick.randi_range(-1, state.shop.size()))
		4:
			return state.buy_level()
		5, 6, 7:
			return state.drop(_random_place(state, pick), _random_place(state, pick))
		8:
			if pick.randf() < 0.5:
				return state.unequip(pick.randi_range(-1, RunState.LINEUP_SIZE))
			return state.split(pick.randi_range(-1, state.hand.size()))
		9:
			return state.sell(_random_place(state, pick))
		10:
			return state.gain(GIVE[pick.randi_range(0, GIVE.size() - 1)])
		11:
			var at := _random_place(state, pick)
			var to: String = [CardPool.RETURN, CardPool.REMOVE][pick.randi_range(0, 1)]
			return state._finish(state._lose(at, to)) if _card_kind(state, at) != "" else null
		12:
			var at := _random_place(state, pick)
			var id: String = GIVE[pick.randi_range(0, GIVE.size() - 1)]
			var to: String = [CardPool.RETURN, CardPool.REMOVE][pick.randi_range(0, 1)]
			var fits: bool = CardDB.has(id) and _card_kind(state, at) == CardDB.card(id).type
			return state._finish(state._replace(at, id, to)) if fits else null
		13:
			return state.drop([RunState.HAND, pick.randi_range(0, state.hand.size())], [RunState.LINEUP, state.first_empty_slot()])
		14:
			return state.insert(_random_place(state, pick), pick.randi_range(-1, RunState.LINEUP_SIZE))
	state.gold += 15
	return null


## 随机的操作序列（几千步，含拿到、拿走、原地换）：每一步之后张数守恒，没有凑够三张没合成的；
## 不能做的操作什么都不改，做了的都有记录；中途存一次读回来，接着做同样的操作，结果逐项相同
func _test_random_ops() -> void:
	_groups += 1
	var state := _state(41)
	state.hand.append({"item": "xp_scroll"})
	var pick := RandomNumberGenerator.new()
	pick.seed = 8
	var saved: RunState
	var pick_saved := RandomNumberGenerator.new()
	var done := {}
	for step in 4000:
		if step == 2000:
			saved = RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
			pick_saved.seed = pick.seed
			pick_saved.state = pick.state
		var before: Variant = _json(RunStateCodec.to_dict(state))
		var out := _random_op(state, pick)
		if saved:
			var again := _random_op(saved, pick_saved)
			if out and _json(out.events) != _json(again.events):
				failures.append(_prefix + "随机操作第 %d 步：读回来的结果不同：%s、%s" % [step, out.events, again.events])
				return
		if out == null:
			continue
		done[out.ok()] = done.get(out.ok(), 0) + 1
		for e in out.events:
			done[e.type] = true
		if not out.ok() and _json(RunStateCodec.to_dict(state)) != before:
			failures.append(_prefix + "随机操作第 %d 步：没做成（%s）却改了状态" % [step, out.reason])
			return
		if out.ok() and out.events.is_empty():
			failures.append(_prefix + "随机操作第 %d 步：改了状态却没有记录" % step)
			return
		if not state._triple().is_empty():
			failures.append(_prefix + "随机操作第 %d 步：有三张相同的没合成：%s" % [step, state._triple()])
			return
		var count := failures.size()
		_conserved(state, "随机操作第 %d 步" % step)
		if failures.size() > count:
			return
	_same(_json(RunStateCodec.to_dict(saved)), _json(RunStateCodec.to_dict(state)), "随机操作中途存读，最后的状态一样")
	_check(done.get(true, 0) > 1000 and done.get(false, 0) > 1000, "随机操作做成和没做成的都要有不少：%s" % [done])
	var kinds := ["gain", "lose", "replace", "awaken", "buy", "sell", "move", "equip", "unequip", "refresh", "level_up"]
	_same(kinds.filter(func(k): return not done.has(k)), [], "随机操作里没出现的事")
	_check(state.hand.has({"item": "xp_scroll"}), "认不出的手牌一直留着")


## 机器人（RunBot，临时对手和 just run-demo 用）：正式数据，固定种子打 15 个回合，每一步都是做成了的操作、张数守恒，
## 买、刷新、升级、装备、合成都有
func _test_bot() -> void:
	_groups += 1
	var state := RunState.new(RunConfig.new(3))
	var seen := {}
	var bad := []
	var bot := RunBot.new(state, func(label: String, out: RunState.Outcome):
		if not out.ok():
			bad.append("%s：%s" % [label, out.reason])
		for e in out.events:
			seen[e.type] = true
		var count := failures.size()
		_conserved(state, "机器人：" + label)
		if failures.size() > count:
			bad.append(label))
	for i in 15:
		state.start_round()
		bot.build()
		if bad:
			break
	_same(bad, [], "机器人做了没做成的操作")
	var kinds := ["buy", "refresh", "level_up", "awaken", "equip"]
	_same(kinds.filter(func(k): return not seen.has(k)), [], "机器人 15 个回合里没做过的事")
	_check(state.lineup().size() == state.slots(), "机器人 15 个回合后场上是满的：%s" % [state.lineup()])


## 页面用的查询和整理手牌：利息到了第几档、往下一档走了多少；牌库里还剩几张；整理手牌的顺序
func _test_page_queries() -> void:
	_groups += 1
	var state := _state()
	var seen := []
	for gold in [0, 7, 10, 14, 25, 40, -3]:
		state.gold = gold
		seen.append([state.interest_tier(), roundi(state.interest_progress() * 100)])
	_same(seen, [[0, 0], [0, 70], [1, 0], [1, 40], [2, 0], [2, 0], [0, 0]], "利息的档和进度（%，上限 2 档，到了不再涂）")
	_stock_shop(state, ["tiger", "tiger", "lionheart"])
	_deal(state, [_item("tiger_awakened")])
	_same([state.stock("tiger"), state.stock("tiger_awakened"), state.owned("tiger")], [0, 0, 3], "只数牌库里的（欠着的算 0），商店里摆着的不算")
	state.sell([RunState.HAND, 0])
	_same(state.stock("tiger"), 1, "卖掉回到牌库（先填平欠着的）")
	state.hand = []
	_deal(state, [_item("venom_sac"), {"item": "scroll"}, _item("minotaur"), _item("tiger", "lionheart"), _item("lionheart"), _item("tiger_man_awakened")])
	var out := state.sort_hand()
	_same(state.hand.map(func(i): return i.get("card", "?")), ["tiger", "tiger_man_awakened", "minotaur", "lionheart", "venom_sac", "?"], "整理手牌：序号从小到大，角色在前、装备在后，认不出的在最后")
	_same(out.events, [{"type": "sort"}], "整理手牌记一条")
	_same(state.sort_hand().reason, "same", "已经整理好了")
	_conserved(state, "整理手牌之后")
	_same(range(RunState.LINEUP_SIZE).map(state.unlock_level), [1, 1, 2, 4, 5, 6, 7], "各卡位几级解锁（上阵人数 2/3/3/4/5/6/7）")
	state.modifiers = [{"stat": "slots", "op": "add", "value": 1}]
	_same(range(RunState.LINEUP_SIZE).map(state.unlock_level), [1, 1, 1, 2, 4, 5, 6], "上阵人数 +1 时")
	# 概率表：各等级的上阵人数、概率（权重被改过时放大到 100%）、升级经验
	_same([state.slots_at(1), state.slots_at(7), state.xp_to_next(1), state.xp_to_next(7)], [3, 7, 2, 0], "概率表的上阵人数、升级经验")
	state.modifiers = [{"stat": "odds_1", "op": "mul", "value": 3}]
	_same(state.odds_percent(2).map(func(x): return roundi(x * 100)), [75, 25, 0, 0, 0], "1★ 的权重 ×3 后 2 级的概率")
