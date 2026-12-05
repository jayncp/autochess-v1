extends RefCounted
## 对局状态的测试（docs/plans/run-state.md 第 4 节）：牌库和抽取。由 run_tests.gd 调用，只用正式卡（要有觉醒版）。
## 带随机的都用固定种子，比例的检查给了足够的余量，结果是确定的。

var failures: Array[String] = []
var _groups := 0


func run() -> Array[String]:
	_test_pool_filters()
	_test_pool_weights()
	_test_pool_debt()
	_test_pool_table()
	_test_pool_save()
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
