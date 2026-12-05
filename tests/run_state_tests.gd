extends RefCounted
## 对局状态的测试（docs/plans/run-state.md 第 4 节）：牌库和抽取、数值的算法、对局状态的规则和操作。
## 由 run_tests.gd 调用，只用正式卡（要有觉醒版）。规则的测试用一套小的经济规则和小卡池（ECONOMY、CARDS），数好数；
## 和正式数据对得上的只查开局。带随机的都用固定种子，比例的检查给了足够的余量，结果是确定的。

## 小的经济规则：1 级只出 1★，2 级 1★、2★ 各半，3 级只出 3★；商店 2 个角色格、1 个装备格
const ECONOMY := {
	"odds": [[1, 0, 0, 0, 0], [0.5, 0.5, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 1, 0], [0, 0, 0, 0, 1], [0.2, 0.2, 0.2, 0.2, 0.2], [0.2, 0.2, 0.2, 0.2, 0.2]],
	"slots": [2, 3, 3, 4, 5, 6, 7],
	"xp": [2, 4, 6, 8, 10, 12],
	"copies": {"character": [3, 2, 2, 2, 1], "equipment": [3, 2, 2, 2, 1]},
	"shop": {"character": 2, "equipment": 1},
	"start_gold": 5,
	"round_gold": 4,
	"round_xp": 2,
	"refresh": 1,
	"sell": 1,
	"interest_step": 10,
	"interest_cap": 2,
}
## 小卡池：1★ 角色两种、2★、3★ 角色各一种，1★、2★ 装备各一种
const CARDS := ["tiger", "soldier", "tiger_man", "minotaur", "lionheart", "venom_sac"]

var failures: Array[String] = []
var _groups := 0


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
	print("对局状态：%d 组" % _groups)
	return failures


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append("[run] " + label)


func _same(actual: Variant, expected: Variant, label: String) -> void:
	if var_to_str(actual) != var_to_str(expected):
		failures.append("[run] %s：%s，应为 %s" % [label, var_to_str(actual), var_to_str(expected)])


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
			failures.append("[run] 抽 3 种不同的角色：%s" % [three])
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


func _state(seed_value := 1, economy := ECONOMY, cards := CARDS) -> RunState:
	var state := RunState.new(RunConfig.new(seed_value, economy.duplicate(true), cards))
	state.start_round()
	return state


func _item(card: String, equip := "") -> Dictionary:
	return {"card": card, "equip": equip}


## 张数守恒：牌库（含负数）+ 这一局移除的 + 商店 + 手里的（觉醒算 3 张，带的装备也算）等于开局的总数
func _conserved(state: RunState, label: String) -> void:
	var count := {}
	for id in state.pool.counts:
		count[id] = count.get(id, 0) + state.pool.counts[id]
	for id in state.pool.removed:
		count[id] = count.get(id, 0) + state.pool.removed[id]
	for id in state.shop:
		if id != "":
			count[id] = count.get(id, 0) + 1
	for item in state.hand + state.lineup_slots:
		if CardDB.has(item.get("card", "")):
			var base := CardDB.base_id(item.card)
			count[base] = count.get(base, 0) + (3 if CardDB.is_awakened(item.card) else 1)
		if item.get("equip", ""):
			count[item.equip] = count.get(item.equip, 0) + 1
	var full := state.config.full_pool()
	for id in count.keys() + full.keys():
		if count.get(id, 0) != full.get(id, 0):
			failures.append("[run] %s：%s 一共 %d 张，应为 %d" % [label, id, count.get(id, 0), full.get(id, 0)])
			return


func _types(events: Array) -> Array:
	return events.map(func(e): return e.type)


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
		{"stat": "sell_price", "op": "set", "value": 2},
		{"stat": "sell_price", "op": "set", "value": 5},
	]
	_same([state.stat("buy_cost", 3), state.stat("sell_price", 1)], [1, 5], "几个固定值：花费取小的，收入取大的，盖掉加减")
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
			failures.append("[run] 开局商店第 %d 格应是 1★ %s：%s" % [i, type, state.shop[i]])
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
	_same([state.interest(), state.interest_gap()], [2, 0], "利息到上限时不再差")
	state.gold = 14
	_same([state.interest(), state.interest_gap()], [1, 6], "14 金币的利息和下一档差几个")
	state.gold = -3
	_same([state.interest(), state.interest_gap()], [0, 13], "金币是负数时没有利息")
	state.gold = 50
	state.modifiers = [{"stat": "interest_cap", "op": "set", "value": 4}, {"stat": "interest", "op": "mul", "value": 2}]
	_same([state.interest(), state.interest_gap()], [8, 0], "利息上限提高到 4、利息翻倍")
	state.economy.interest_step = 5
	state.modifiers = []
	state.gold = 7
	_same([state.interest(), state.interest_gap()], [1, 3], "利息的档改成每 5 金币 1 个（改按玩家存的数）")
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
			failures.append("[run] 1 级只出 1★：%s" % [state.shop])
			break
	# 1 级的 1★ 角色只有 tiger、soldier 各 3 张：两格摆着 2 张，每次都先放回再抽，不会越抽越少
	_conserved(state, "刷新 30 次之后")
	_same(state.shop_stock.slice(0, 2).map(func(n): return n >= 2), [true, true], "牌库的张数含商店里的")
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
			failures.append("[run] 1★ 角色抽空后应全出 2★：%s" % [state.shop])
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
			failures.append("[run] 同一个种子刷新的结果应一样：%s、%s" % [a.shop, b.shop])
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
	var stock := state.shop_stock.duplicate()
	state.gold = 1
	_same([state.buy_cost(id), state.can_buy(0), state.buy(0).reason, state.shop[0], state.gold, state.hand], [2, "no_gold", "no_gold", id, 1, []], "钱不够不买")
	state.gold = 5
	var out := state.buy(0)
	_same(out.events, [{"type": "buy", "slot": 0, "card": id, "cost": 2}, {"type": "gain", "card": id, "to": [RunState.HAND, 0]}], "买")
	_same([state.gold, state.shop[0], state.hand, state.shop_stock], [3, "", [_item(id)], stock], "买走的格子空着，牌库的张数不变")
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


## 卖：普通牌、觉醒的（3 倍、回牌库 3 张）、带装备的（装备留下变成手牌）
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
	_same([state.gold - gold, state.pool.counts.tiger - tiger, state.hand.size()], [1, 1, 2], "卖普通牌得 1、回牌库 1 张")
	out = state.sell([RunState.HAND, 0])
	_same(state.hand, [_item("lionheart"), _item("lionheart")], "卖手牌里带装备的角色：装备留在原处")
	_check({"type": "unequip", "card": "lionheart", "from": [RunState.HAND, 0], "to": [RunState.HAND, 0]} in out.events, "装备回手牌记了一条")
	gold = state.gold
	var minotaur: int = state.pool.counts.minotaur
	_same(state.sell_price("minotaur_awakened"), 3, "觉醒的卖 3 倍")
	out = state.sell([RunState.LINEUP, 1])
	_same([state.gold - gold, state.pool.counts.minotaur - minotaur, state.lineup_slots[1], state.hand[-1]], [3, 3, {}, _item("venom_sac")], "卖场上觉醒的带装备的角色：得 3、回牌库 3 张、装备在手牌末尾")
	_same(_types(out.events), ["sell", "lose", "unequip"], "卖场上带装备的角色记的事")
	_same([state.sell([RunState.LINEUP, 1]).reason, state.sell([RunState.SHOP, 0]).reason], ["empty", "empty"], "空卡位、商店的牌不能卖")
	state.hand.append({"note": "道具牌"})
	_same(state.sell([RunState.HAND, state.hand.size() - 1]).reason, "unknown", "认不出的牌不能卖")
	state.blocked = ["sell"]
	_same(state.sell([RunState.HAND, 0]).reason, "blocked", "不能卖出的回合")
	_conserved(state, "卖了之后")
