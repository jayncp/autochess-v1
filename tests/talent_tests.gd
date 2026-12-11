extends "res://tests/adventure_tests.gd"
## 天赋的测试（docs/plans/adventure-logic.md 第 5 节）：正式数据、品质的顺序、摆 6 张和删除、对手的补偿、
## 每种时机和计数、每种效果、效果牌和改数、存和读，正式的每条天赋拿到之后打几个回合不出错。
## 由 run_tests.gd 调用。规则的检查用 run_state_tests.gd 的小经济规则和小卡池，加几条测试用的天赋（数得清）；
## 正式数据只查"读得进来、写法认得、每一次都摆得出 6 张"，再每条跑一遍。

## 品质的六种顺序（彩彩银、彩金金各三种）
const ORDERS := [[1, 3, 3], [2, 2, 3], [2, 3, 2], [3, 1, 3], [3, 2, 2], [3, 3, 1]]


func run() -> Array[String]:
	_test_talent_data()
	_test_desc()
	_test_talent_orders()
	_test_offer()
	_test_offer_flow()
	_test_pending_both()
	_test_compensation()
	_test_triggers()
	_test_actions()
	_test_cards()
	_test_items_and_stats()
	_test_talent_save()
	_test_formal_talents()
	print("天赋：%d 组" % _groups)
	return failures


## 一条测试用的天赋
func _t(effects: Array, quality := 1, stages := [1, 2, 3], requires := {}) -> Dictionary:
	var talent := {"quality": quality, "stages": stages, "effects": effects}
	if requires:
		talent["requires"] = requires
	return talent


## 用小经济规则、小卡池和这几条天赋开一局（品质的顺序 order），进入第 1 回合
func _tstate(talents: Dictionary, order := [1, 2, 3], seed_value := 1) -> RunState:
	var config := RunConfig.new(seed_value, ECONOMY.duplicate(true), CARDS)
	config.talents = talents
	config.talent_order = order
	var state := RunState.new(config)
	state.start_round()
	return state


## 直接拿到天赋 id（第 stage 次天赋）：从天赋池拿出，排在待选的天赋最前面、只有它一张，选它
func _take(state: RunState, id: String, stage := 1) -> RunState.Outcome:
	state.talent_pool.take(id)
	state.pending_talents.push_front({"stage": stage, "quality": state.config.talents[id].quality, "slots": [[id], [], []]})
	return state.choose_talent(0)


## events 里某种事的数（按 key 取）
func _values(events: Array, type: String, key: String) -> Array:
	return events.filter(func(e): return e.type == type).map(func(e): return e[key])


## 正式数据：每条写法都认得、有说明、草稿编号不重复；品质的顺序是那六种（总星数 7）；天赋在第 3、7、11 回合；
## 每种顺序的每一次都摆得出 6 张；每种时机、每种效果都至少有一条用到；写错的认得出来
func _test_talent_data() -> void:
	_groups += 1
	var all := TalentDB.all()
	_check(all.size() >= 100, "天赋的条数 %d" % all.size())
	var bad := []
	var drafts := {}
	var whens := {}
	var dos := {}
	for id in all:
		var talent: Dictionary = all[id]
		if TalentDB.problems(talent) or TalentDB.desc(id) == "talent_desc." + id or drafts.has(talent.draft):
			bad.append(id)
		drafts[talent.draft] = true
		for e in talent.effects:
			whens[e.when] = true
			dos[e.do] = true
	_same(bad, [], "写法不认得、没有说明或草稿编号重复的天赋")
	_same(TalentEngine.WHENS.keys().filter(func(w): return not whens.has(w)), [], "没有天赋用到的时机")
	# 对着一张牌做的那几种由效果牌用（data/items.json 里 kind 是 target 的），事件用的几种由事件用（data/events.json）
	for item in ItemDB.all().values():
		if item.kind == "target":
			dos[item.do] = true
	for event in EventDB.all().values():
		for turn in [1, 20]:
			for e in EventDB._effects_of(EventDB.at_turn(event, turn)) + EventDB._acts_of(EventDB.at_turn(event, turn)):
				dos[e.do] = true
	_same((RunEffects.DOS.keys() + TalentEngine.PASSIVES.keys()).filter(func(d): return not dos.has(d)), [], "没有天赋、效果牌、事件用到的效果")
	var rules := RunConfig.load_adventure("easy")
	var orders: Array = rules.talent_orders.duplicate()
	orders.sort()
	_same(orders, ORDERS, "品质的顺序是那六种")
	var turns := []
	for i in rules.rounds.size():
		if rules.rounds[i].talent:
			turns.append(i + 1)
	_same(turns, [3, 7, 11], "天赋的回合")
	var solo := TalentDB.solo()
	for stage in [1, 2, 3]:
		for quality in [1, 2, 3]:
			var n := solo.values().filter(func(t): return t.quality == quality and stage in t.stages).size()
			_check(n >= RunState.TALENT_OFFER, "第 %d 次天赋、品质 %d 只有 %d 条" % [stage, quality, n])
	var wrong := [
		{"when": "later", "do": "gold", "amount": 1},
		{"when": "always", "do": "gold", "amount": 1},
		{"when": "now", "do": "modifier", "stat": "round_gold", "op": "add", "value": 1},
		{"when": "always", "do": "modifier", "stat": "luck", "op": "add", "value": 1},
		{"when": "now", "do": "gold", "amount": [5, 1]},
		{"when": "now", "do": "gold", "amount": {"of": "mana"}},
		{"when": "now", "do": "card", "card": "nothing"},
		{"when": "now", "do": "card", "filter": {"type": "spell"}},
		{"when": "now", "do": "card"},
		{"when": "round_start", "do": "gold", "amount": 1, "after": 0},
		{"when": "reach_level", "do": "gold", "amount": 1},
		{"when": "always", "do": "block", "ops": ["fly"]},
		{"when": "now", "do": "next_quality", "amount": [1, 2]},
	]
	for e in wrong:
		_check(not TalentEngine.problems(e).is_empty(), "写错的认得出来：%s" % e)


## 说明里的数从数据里取：正式的每条，占位符都填得上、填完不剩占位符；几种数的写法（整数、负数和绝对值、范围、骰子、
## 比例、按什么算的、回合的列表、没写的取默认值）；填不上的原样留着，认得出来
func _test_desc() -> void:
	_groups += 1
	var bad := []
	for id in TalentDB.all():
		var filled: Array = TalentDB.fill(String(TranslationServer.translate("talent_desc." + id)), TalentDB.talent(id))
		if filled[1] or "{" in filled[0] or "}" in filled[0]:
			bad.append(id)
	_same(bad, [], "说明里填不上、没填的占位符")
	var talent := _t([
		{"when": "now", "do": "gold", "amount": [4, 18]},
		{"when": "now", "do": "gold", "amount": {"dice": 3, "sides": 6, "times": 3}},
		{"when": "refresh", "do": "free_refreshes", "amount": 1, "chance": 0.45},
		{"when": "round_start", "do": "free_refreshes", "amount": {"of": "gold", "step": 10, "max": 4}, "turns": [7, 11, 15]},
		{"when": "always", "do": "gold_floor", "value": -10},
		{"when": "now", "do": "card", "filter": {"type": "character", "star": 5}},
	])
	var cases := {
		"随机获得 {0.amount} 金币": "随机获得 4–18 金币",
		"掷 {1.amount.dice} 个骰子，点数之和 × {1.amount.times}": "掷 3 个骰子，点数之和 × 3",
		"有 {2.chance} 的概率获得 {2.amount} 次": "有 45% 的概率获得 1 次",
		"每有 {3.amount.step} 金币获得 {3.amount.times} 次（最多 {3.amount.max} 次），第 {3.turns} 回合":
			"每有 10 金币获得 1 次（最多 4 次），第 7、11、15 回合",
		"花到 {4.value}，少 {4.value:abs}": "花到 −10，少 10",
		"获得 {5.count} 张随机 {5.filter.star}★ 角色": "获得 1 张随机 5★ 角色",
	}
	for text in cases:
		_same(TalentDB.fill(text, talent), [cases[text], []], "填：" + text)
	for text in ["{1.amount}", "{9.amount}", "{0.nothing}", "{0.amount:bold}", "{5.filter}", "{5.filter.star.max}"]:
		_same(TalentDB.fill("给 %s 个" % text, talent), ["给 %s 个" % text, [text]], "填不上的原样留着：" + text)


## 品质的顺序：开局时按种子从六种里抽一种（同一个种子一样，几十个种子六种都出现），玩家复制一份
func _test_talent_orders() -> void:
	_groups += 1
	var rules := _rules()
	rules["talent_orders"] = ORDERS
	var seen := {}
	for seed_value in 60:
		var run := _run(seed_value, rules.duplicate(true))
		seen[run.config.talent_order] = true
		_check(run.config.talent_order in ORDERS and run.player.talent_order == run.config.talent_order, "第 %d 个种子的顺序" % seed_value)
	_same(seen.size(), 6, "六种顺序都出现")
	_same(_run(5, rules.duplicate(true)).config.talent_order, _run(5, rules.duplicate(true)).config.talent_order, "同一个种子一样")


## 摆 6 张：同一品质、这一次能出的，3 个位置每个明的一张、盖着的一张；摆着时商店用不了；
## 删掉明的露出盖着的，再删这个位置就空了；只剩 1 张不能删；删掉的这一局移除，没删没选的放回、下次还能出；
## 不够 6 张时先保证明的
func _test_offer() -> void:
	_groups += 1
	var talents := {}
	for q in [1, 2, 3]:
		for i in 8:
			talents["q%d_%d" % [q, i]] = _t([{"when": "now", "do": "gold", "amount": i + 1}], q)
	talents["late"] = _t([{"when": "now", "do": "gold", "amount": 1}], 3, [2])
	var state := _tstate(talents, [3, 1, 3])
	var out := state.offer_talents(1)
	var head := state.talent_offer()
	var ids: Array = []
	for slot in head.slots:
		ids.append_array(slot)
	_same([out.events[0].type, out.events[0].kind, head.quality, head.slots.map(func(s): return s.size())], ["offer", "talent", 3, [2, 2, 2]], "摆法")
	_check(ids.all(func(id): return talents[id].quality == 3 and id != "late"), "同一品质、这一次能出的：%s" % [ids])
	_same([state.waiting(), state.pending_cards, state.choose_card(0).reason, state.can_refresh()], ["pending_talent", [], "empty", ""],
		"天赋排在待选的天赋里，不占待选的牌，商店照常")
	var under: String = head.slots[0][1]
	out = state.discard_talent(0)
	_same([out.events[0].talent, out.events[0].next, head.slots[0]], [ids[0], under, [under]], "删掉明的露出盖着的")
	state.discard_talent(0)
	_same([head.slots[0], state.can_discard_talent(0), state.choose_talent(0).reason], [[], "invalid", "invalid"], "再删这个位置就空了")
	state.discard_talent(1)
	state.discard_talent(1)
	state.discard_talent(2)
	_same(state.can_discard_talent(2), "last", "只剩 1 张不能删")
	var kept: String = head.slots[2][0]
	out = state.choose_talent(2)
	_same(_types(out.events).slice(0, 3), ["choose", "talent", "gold"], "选了：选的那张生效")
	_same([state.pending_talents, state.waiting(), state.talents.map(func(e): return e.id)], [[], "", [kept]], "选完")
	_same([state.choose_talent(0).reason, state.can_discard_talent(0), state.discard_talent(0).reason], ["empty", "empty", "empty"], "没有待选的天赋")
	_same(ids.filter(func(id): return state.talent_pool.removed.get(id, 0) == 1).size(), 5, "删掉的这一局移除")
	# 没删没选的放回：第 3 次（彩）摆出来的是剩下的 3 张彩色和第 2 次才能出的那张
	state = _tstate(talents, [3, 1, 3], 2)
	state.offer_talents(1)
	head = state.talent_offer()
	var first: Array = head.slots.map(func(s): return s[0])
	state.discard_talent(0)
	state.choose_talent(1)
	var gone: Array = [first[0], first[1]]
	state.offer_talents(3)
	var again: Array = []
	for slot in state.talent_offer().slots:
		again.append_array(slot)
	_check(not gone.any(func(id): return id in again), "删掉的、选了的不再出现")
	_same(again.size(), 6, "没删没选的放回，下次还能出")
	# 不够 6 张：先保证明的
	state = _tstate({"a": _t([], 2), "b": _t([], 2)}, [2, 2, 3])
	state.offer_talents(1)
	_same(state.talent_offer().slots.map(func(s): return s.size()), [1, 1, 0], "不够 6 张时先保证明的")
	_same(state.offer_talents(3).reason, "no_cards", "一张都没有")


## 冒险模式的流程：天赋的回合进入回合时摆出来，选完才能选对手；选定之后的天赋不会被重来改掉
func _test_offer_flow() -> void:
	_groups += 1
	var rules := _rules()
	rules["talent_orders"] = ORDERS
	rules.rounds[1].talent = true
	var config := RunConfig.new(3, ECONOMY.duplicate(true), CARDS)
	config.adventure = rules
	config.opponents = LIBRARY
	var talents := {}
	for q in [1, 2, 3]:
		for i in 6:
			talents["q%d_%d" % [q, i]] = _t([{"when": "now", "do": "gold", "amount": 100}], q)
	config.talents = talents
	var run := AdventureRun.new(config)
	run.begin()
	_same([run.player.waiting(), run.talent_stage()], ["", 0], "第 1 回合没有天赋")
	_field(run.player, ["tiger"])
	run.pick_opponent(0)
	run.battle()
	var out := run.settle()
	_check("offer" in _types(out.events), "进入第 2 回合时摆出天赋")
	_same([run.talent_stage(), run.player.talent_offer().quality], [1, config.talent_order[0]], "第 1 次天赋的品质")
	_same([run.can_pick(0), run.pick_opponent(0).reason, run.can_battle()], ["pending_talent", "pending_talent", "no_pick"], "没选完不能选对手")
	run.player.gain("star_1")
	run.player.use(run.player.hand.size() - 1)
	_same(run.can_pick(0), "pending_talent", "天赋和牌都没选时原因是天赋")
	run.player.choose_talent(0)
	_same(run.can_pick(0), "pending_cards", "选了天赋、牌没选完时原因是牌")
	run.player.choose_card(0)
	var gold := run.player.gold
	_same(run.pick_opponent(0).reason, "", "选完能选对手")
	run.player.offer_talents(2)
	_same([run.can_battle(), run.battle().reason], ["pending_talent", "pending_talent"], "天赋没选不能开战")
	run.player.pending_talents.clear()
	run.battle()
	if run.can_retry() == "":
		run.retry()
		_same([run.player.talents.size(), run.player.gold], [1, gold], "重来回到选了天赋之后")


## 待选的天赋和牌分开管（docs/plans/talent-popup.md 第 2 节）：天赋没选时商店（买、刷新、锁定）、开卡包、选牌照常；
## 牌没选完时商店不能用，选天赋、删天赋照常；天赋给的选牌压在卡包上面；按金币算的天赋按选的那一刻的金币算；
## 两样都有时存读，读回来接着操作结果相同
func _test_pending_both() -> void:
	_groups += 1
	var talents := {
		"rich": _t([{"when": "now", "do": "gold", "amount": {"of": "gold", "max": 40}}], 3, [2]),
		"pick": _t([{"when": "now", "do": "pick", "filter": {"type": "character"}, "count": 2}], 3, [1]),
		"other": _t([{"when": "now", "do": "gold", "amount": 1}], 3, [1]),
	}
	var state := _tstate(talents, [3, 3, 3])
	state.gold = 30
	state.offer_talents(1)
	var at := func(s: RunState, id: String) -> int:
		return s.talent_offer().slots.map(func(stack): return stack[0] if stack else "").find(id)
	_same([state.waiting(), state.pending_cards], ["pending_talent", []], "天赋没选")
	var slot: int = range(state.shop.size()).filter(func(i): return state.shop[i] != "")[0]
	_same([state.buy(slot).reason, state.refresh().reason, state.set_locked(true).reason], ["", "", ""], "天赋没选时买、刷新、锁定都能做")
	state.gain("beast_low")
	_same(state.use(state.hand.size() - 1).reason, "", "天赋没选时开卡包")
	_same([state.waiting(), state.can_refresh()], ["pending_talent", "pending_cards"], "两样都有：等着的先说天赋，商店看牌")
	_same(_types(state.choose_card(0).events).slice(0, 2), ["choose", "gain"], "天赋没选时选牌")
	state.gain("beast_low")
	state.use(state.hand.size() - 1)
	_conserved(state, "天赋和卡包都摆着")
	var copy := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same(_json(RunStateCodec.to_dict(copy)), _json(RunStateCodec.to_dict(state)), "两样都有时存读往返")
	var steps := func(s: RunState) -> Array:
		var log := []
		log.append(_json(s.discard_talent(at.call(s, "other")).events))
		log.append(_json(s.choose_talent(at.call(s, "pick")).events))
		log.append([s.pending_cards.map(func(p): return p.kind), s.card_offer().get("talent", "")])
		log.append(_json(s.choose_card(1).events))
		log.append(_json(s.choose_card(0).events))
		return log
	var done: Array = steps.call(state)
	_same(done[2], [["pack", "pick"], "pick"], "牌没选完时删天赋、选天赋；天赋给的选牌压在卡包上面")
	_same(steps.call(copy), done, "读回来接着操作，发生的事一样")
	_same(_json(RunStateCodec.to_dict(copy)), _json(RunStateCodec.to_dict(state)), "之后的状态一样")
	_same([state.waiting(), state.pending_cards, state.pending_talents], ["", [], []], "都选完")
	_conserved(state, "都选完之后")
	# 按金币算的天赋：先卖牌凑金币再选，按选的那一刻的金币算
	state.offer_talents(2)
	state.gold = 10
	state.gain("tiger")
	var sold: int = state.sell([RunState.HAND, state.hand.size() - 1]).events[0].price
	var out := state.choose_talent(0)
	_same([_values(out.events, "gold", "gold"), state.gold], [[10 + sold], 2 * (10 + sold)], "先卖牌再选，按选的那一刻的金币")


## 对手的补偿：拿到的星数减去平均应有的（7/3），乘以 0.5；先拿彩色的高、拿银的低，三次拿完是 0；
## 别的天赋给的不算；补偿加在档上再取整；对手的档有几个固定值时取小的
func _test_compensation() -> void:
	_groups += 1
	var talents := {"s": _t([], 1), "g": _t([], 2), "c": _t([], 3), "c2": _t([], 3)}
	var rules := _rules()
	rules["talent_orders"] = ORDERS
	var run := _run(4, rules)
	run.config.talents = talents
	_same(run.talent_shift(), 0.0, "还没有天赋")
	var add := func(id: String, source := {}):
		run.player.talents.append({"id": id, "turn": 1, "stage": 1, "source": source, "counts": [], "fired": [], "kept": "", "stored": 0})
	add.call("c")
	_check(is_equal_approx(run.talent_shift(), 1.0 / 3), "先拿彩色：+1/3 档")
	add.call("c2")
	_check(is_equal_approx(run.talent_shift(), 2.0 / 3), "彩彩：+2/3 档")
	add.call("g", {"kind": "talent", "id": "c"})
	_check(is_equal_approx(run.talent_shift(), 2.0 / 3), "别的天赋给的不算")
	add.call("g", {"kind": "event", "id": "supply"})
	_check(is_equal_approx(run.talent_shift(), 2.0 / 3), "事件给的不算")
	run.player.talents.pop_back()
	add.call("s")
	_check(is_equal_approx(run.talent_shift(), 0.0), "三次拿完是 0")
	run.player.talents = []
	add.call("s")
	_check(is_equal_approx(run.talent_shift(), -2.0 / 3), "先拿银色：-2/3 档")
	run.used = []
	run.player.turn = 3  # 这个回合的档是 2，减 2/3 取整是 1
	_same(run._draw_foes()[0].tier, 1, "补偿加在档上再取整")
	run.player.talents = []
	add.call("c")
	add.call("c2")
	run.player.turn = 1  # 档 1 加 2/3 取整是 2
	run.used = []
	_same(run._draw_foes()[0].tier, 2, "补偿往上")
	run.player.modifiers = [{"stat": "opponent_tier", "op": "set", "value": 3}, {"stat": "opponent_tier", "op": "set", "value": 1}]
	_same(run.player.stat("opponent_tier", 5), 1, "对手的档几个固定值取小的")


## 时机和计数：每回合开始时（不含选的那个回合；after、turns、limit）、等级到了（已经到了就立刻、只一次）、升级、
## 刷新（花钱的和免费的才算，每 every 次一次、概率）、买、合成觉醒
func _test_triggers() -> void:
	_groups += 1
	var gold_at := func(state: RunState, out: RunState.Outcome) -> Array:
		return [state.turn, _values(out.events, "gold", "gold")]
	var talents := {
		"rounds": _t([{"when": "now", "do": "gold", "amount": 3}, {"when": "round_start", "do": "gold", "amount": 2, "limit": 2}]),
		"later": _t([{"when": "round_start", "do": "gold", "amount": 50, "after": 2, "limit": 1}]),
		"turns": _t([{"when": "round_start", "do": "gold", "amount": 7, "turns": [3]}]),
	}
	for id in talents:
		var state := _tstate(talents)
		var log := [gold_at.call(state, _take(state, id))]
		for r in 3:
			log.append(gold_at.call(state, state.start_round()))
		var expect := {
			"rounds": [[1, [3]], [2, [2]], [3, [2]], [4, []]],
			"later": [[1, []], [2, []], [3, [50]], [4, []]],
			"turns": [[1, []], [2, []], [3, [7]], [4, []]],
		}
		_same(log, expect[id], "每回合开始时：" + id)
	# 等级到了：已经到了就立刻；没到等升上去，只一次
	var reach := {"reach": _t([{"when": "reach_level", "do": "gold", "amount": 20, "level": 3}])}
	var state := _tstate(reach)
	state.level = 3
	_same(_values(_take(state, "reach").events, "gold", "gold"), [20], "已经到了就立刻给")
	state = _tstate(reach)
	state.gold = 100
	_same([_values(_take(state, "reach").events, "gold", "gold"), _values(state.buy_level().events, "gold", "gold"),
		_values(state.buy_level().events, "gold", "gold"), _values(state.buy_level().events, "gold", "gold")], [[], [], [20], []], "升到 3 级时给一次")
	# 升级：买的、经验够了自动升的、快速升级都算
	state = _tstate({"lv": _t([{"when": "level_up", "do": "free_refreshes", "amount": {"of": "level", "add": 2}}])})
	state.gold = 100
	_take(state, "lv")
	_same(_values(state.buy_level().events, "free_refreshes", "count"), [4], "买的升级：升到 2 级给 4 次")
	state.xp = 3
	_same(_values(state.start_round().events, "free_refreshes", "count"), [5], "经验够了自动升到 3 级")
	state.gain("level_up")
	_same(_values(state.use(state.hand.size() - 1).events, "free_refreshes", "count"), [6], "快速升级也算")
	# 刷新：每 3 次一次（进入回合的自动刷新不算、免费的算）
	state = _tstate({"every": _t([{"when": "refresh", "do": "free_refreshes", "amount": 1, "every": 3}])})
	state.gold = 100
	_take(state, "every")
	var fired := 0
	for i in 9:
		fired += _types(state.refresh().events).count("trigger")
		if i == 4:
			state.start_round()
	_same(fired, 3, "刷新 9 次，每 3 次一次（免费的也算，进入回合的不算）")
	state = _tstate({"luck": _t([{"when": "refresh", "do": "gold", "amount": 1, "chance": 0.45}])}, [1, 2, 3], 9)
	state.gold = 1000
	_take(state, "luck")
	var hits := 0
	for i in 400:
		hits += _types(state.refresh().events).count("trigger")
	_check(hits > 140 and hits < 220, "45%% 的概率：400 次中了 %d 次" % hits)
	# 买：接下来 2 次各多给 1 张同样的
	state = _tstate({"buy": _t([{"when": "buy", "do": "card", "card": "event", "limit": 2}])})
	state.gold = 100
	_take(state, "buy")
	var bought := []
	for i in 3:
		_stock_shop(state, ["tiger_man", "soldier", "venom_sac"])
		bought.append(_values(state.buy([0, 2, 1][i]).events, "gain", "card"))
	_same(bought, [["tiger_man", "tiger_man"], ["venom_sac", "venom_sac"], ["soldier"]], "买：前 2 次各多给 1 张")
	_conserved(state, "买的时候多给")
	# 合成觉醒：再给一张同星级的觉醒角色，只一次
	state = _tstate({"awaken": _t([{"when": "awaken", "do": "card", "filter": {"type": "character"}, "awakened": true,
		"star": {"of": "star"}, "limit": 1}])})
	_take(state, "awaken")
	state.gain("tiger_man")
	state.gain("tiger_man")
	var given: Array = _values(state.gain("tiger_man").events, "gain", "card")
	_same(given, ["tiger_man", "tiger_man_awakened"], "合成觉醒 2★：再给一张 2★ 觉醒角色")
	_same(_types(_react_last(state, "tiger_man")).count("trigger"), 0, "只一次")
	_conserved(state, "合成时给觉醒牌")


## 再拿两张 id 凑一次合成（第三张的事），返回最后一张的 events
func _react_last(state: RunState, id: String) -> Array:
	state.gain(id)
	state.gain(id)
	return state.gain(id).events


## 效果：金币（固定、范围、骰子、按手里的金币）、经验、免费刷新、改数、金币的下限（透支）、不能做的操作、
## 刷商店、从商店拿、全部按原价卖出、存入取回、随机另一条天赋、下一个天赋的品质和出现的条件
func _test_actions() -> void:
	_groups += 1
	var once := func(effect: Dictionary, seed_value := 1) -> Array:
		var state := _tstate({"x": _t([effect])}, [1, 2, 3], seed_value)
		return _take(state, "x").events
	for seed_value in 20:
		var n: int = _values(once.call({"when": "now", "do": "gold", "amount": [4, 18]}, seed_value), "gold", "gold")[0]
		_check(n >= 4 and n <= 18, "随机 4–18：%d" % n)
		n = _values(once.call({"when": "now", "do": "gold", "amount": {"dice": 3, "sides": 6, "times": 3}}, seed_value), "gold", "gold")[0]
		_check(n >= 9 and n <= 54 and n % 3 == 0, "3 个骰子 × 3：%d" % n)
	var state := _tstate({"double": _t([{"when": "now", "do": "gold", "amount": {"of": "gold", "max": 40}}])})
	state.gold = 30
	_take(state, "double")
	_same(state.gold, 60, "和手里一样多")
	state = _tstate({"double": _t([{"when": "now", "do": "gold", "amount": {"of": "gold", "max": 40}}])})
	state.gold = 55
	_take(state, "double")
	_same(state.gold, 95, "最多 40")
	state = _tstate({"x": _t([{"when": "now", "do": "xp", "amount": 7}, {"when": "now", "do": "free_refreshes", "amount": 3}])})
	_take(state, "x")
	_same([state.level, state.xp, state.free_refreshes], [3, 1, 3], "经验（够了自动升级）、免费刷新")
	# 改数：每回合多 3 金币；按回合开始时手里的金币给免费刷新
	state = _tstate({"inc": _t([{"when": "always", "do": "modifier", "stat": "round_gold", "op": "add", "value": 3}]),
		"per": _t([{"when": "round_start", "do": "free_refreshes", "amount": {"of": "gold", "step": 10, "max": 4}}])})
	state.gold = 0
	_take(state, "inc")
	_take(state, "per")
	var out := state.start_round()
	_same([_values(out.events, "income", "gold"), _values(out.events, "free_refreshes", "count")], [[7], []], "每回合多 3 金币；7 金币不够 10")
	state.gold = 38
	out = state.start_round()
	_same(_values(out.events, "free_refreshes", "count"), [4], "38 + 2 利息 + 7 = 47，最多 4 次")
	# 透支：可以花到 -10；回合开始时（发完钱）还小于 0 这个回合不能买、刷新、升级
	state = _tstate({"debt": _t([{"when": "always", "do": "gold_floor", "value": -10},
		{"when": "always", "do": "block", "ops": ["buy", "refresh", "level_up"], "debt": true}]),
		"gift": _t([{"when": "now", "do": "gold", "amount": 20}])})
	_take(state, "debt")
	state.gold = 0
	_same([state.can_refresh(), state.gold_floor], ["", -10], "金币 0 也能刷新")
	for i in 10:
		state.refresh()
	_same([state.gold, state.can_refresh()], [-10, "no_gold"], "花到 -10 为止")
	state.start_round()
	_same([state.gold, state.blocked], [-6, ["buy", "refresh", "level_up"]], "发完钱还是 -6：这个回合不能买、刷新、升级")
	_same([state.can_buy(0), state.can_buy_level(), state.interest()], ["blocked", "blocked", 0], "透支时")
	var loaded := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same([loaded.debt, loaded.gold_floor, loaded.blocked], [true, -10, ["buy", "refresh", "level_up"]], "读档之后现算：还是负债的回合")
	_take(state, "gift")
	_same([state.gold, state.blocked], [14, ["buy", "refresh", "level_up"]], "回合中途金币回正：这个回合还是不能（按回合开始时算）")
	state.gold = -6
	state.start_round()
	_same([state.gold, state.blocked], [-2, ["buy", "refresh", "level_up"]], "还是负的")
	state.start_round()
	_same([state.gold, state.blocked], [2, []], "还清了")
	# 不能做的操作：选的回合起 3 个回合不能刷新（自动刷新照常），之后给经验
	state = _tstate({"wait": _t([{"when": "always", "do": "block", "ops": ["refresh"], "rounds": 3},
		{"when": "round_start", "do": "xp", "amount": 35, "after": 3, "limit": 1}])})
	_take(state, "wait")
	var log := [state.can_refresh()]
	for i in 3:
		out = state.start_round()
		log.append([state.turn, state.can_refresh(), "refresh" in _types(out.events), _values(out.events, "xp", "amount")])
	_same(log, ["blocked", [2, "blocked", true, [2]], [3, "blocked", true, [2]], [4, "", true, [2, 35]]], "3 个回合不能刷新，之后给 35 经验")
	# 刷商店：都是 2★（不算刷新的天赋）
	state = _tstate({"shop": _t([{"when": "now", "do": "shop", "star": 2}]),
		"count": _t([{"when": "refresh", "do": "gold", "amount": 1}])})
	_take(state, "count")
	out = _take(state, "shop")
	_same([state.shop, _values(out.events, "refresh", "source"), _types(out.events).count("trigger")],
		[["tiger_man", "tiger_man", "venom_sac"], ["talent"], 0], "刷一次商店，都是 2★；不算刷新")
	_conserved(state, "刷商店")
	# 从商店拿：每回合开始时随机拿走一张（不花钱、不算买）
	state = _tstate({"take": _t([{"when": "round_start", "do": "shop_card"}])})
	_take(state, "take")
	var gold := state.gold
	out = state.start_round()
	var taken: Array = _values(out.events, "take", "card")
	_same([taken.size(), state.shop.count(""), state.hand.map(func(i): return i.card), state.gold - gold],
		[1, 1, taken, 4], "从商店拿走一张")
	_conserved(state, "从商店拿")
	# 全部按原价卖出：场上、手牌的角色和装备（含带的），效果牌留着
	state = _tstate({"sell": _t([{"when": "now", "do": "sell_all"}])})
	_deal(state, [_item("tiger_man", "venom_sac"), _item("minotaur_awakened"), _item("star_1")], {0: _item("soldier", "lionheart")})
	state.gold = 0
	_take(state, "sell")
	_same([state.gold, state.hand, state.lineup()], [2 + 2 + 9 + 1 + 1, [_item("star_1")], []], "全部按原价卖出")
	_conserved(state, "全部卖出")
	# 存入：失去手里全部金币，3 个回合后取回 2 倍（最多 40）
	for start in [15, 30]:
		state = _tstate({"bank": _t([{"when": "now", "do": "deposit"},
			{"when": "round_start", "do": "gold", "amount": {"of": "stored", "times": 2, "max": 40}, "after": 3, "limit": 1}])})
		state.gold = start
		_take(state, "bank")
		var got := [state.gold]
		for i in 3:
			got.append(_values(state.start_round().events, "gold", "gold"))
		_same(got, [0, [], [], [mini(start * 2, 40)]], "存入 %d" % start)
	# 随机另一条天赋：同一次、同一品质，不是这一类自己；记作别的天赋给的，补偿不算它
	var pool := {"rand": _t([{"when": "now", "do": "random_talent", "quality": 2}], 2), "rand2": _t([{"when": "now", "do": "random_talent", "quality": 2}], 2),
		"g": _t([{"when": "now", "do": "gold", "amount": 9}], 2), "late": _t([{"when": "now", "do": "gold", "amount": 1}], 2, [2]),
		"s": _t([{"when": "now", "do": "gold", "amount": 1}], 1)}
	state = _tstate(pool)
	gold = state.gold
	_take(state, "rand")
	_same([state.talents.map(func(e): return [e.id, e.source]), state.gold - gold, state.talent_pool.counts.g, state.talent_stars()],
		[[["rand", {}], ["g", {"kind": "talent", "id": "rand"}]], 9, 0, 2], "随机得到 g 的效果")
	# 事件做的随机另一条天赋：记作那个事件给的，第几次天赋按自己选了几次算；补偿不算它
	state = _tstate(pool)
	_take(state, "s")
	var got_talent := state._event_effects([{"do": "random_talent", "quality": 2}], "supply")
	var supply := {"kind": "event", "id": "supply"}
	_same([state.talents.map(func(e): return [e.id, e.stage, e.source]), got_talent[0], state.talent_stars()],
		[[["s", 1, {}], ["g", 1, supply]], {"type": "talent", "talent": "g", "source": supply}, 1], "事件给的随机天赋")
	# 下一个天赋的品质，和出现的条件
	var shift := {"up": _t([{"when": "now", "do": "next_quality", "amount": 1}], 1, [1, 2], {"next_quality": [1, 2]}),
		"down": _t([{"when": "now", "do": "next_quality", "amount": -1}], 1, [1, 2], {"next_quality": [2, 3]})}
	state = _tstate(shift, [1, 3, 2])
	_same([TalentEngine.offerable(state, "up", 1, 1), TalentEngine.offerable(state, "down", 1, 1), TalentEngine.offerable(state, "up", 3, 1)],
		[false, true, false], "出现的条件看下一次的品质")
	out = _take(state, "down")
	_same([state.talent_order, _values(out.events, "talent_quality", "quality")], [[1, 2, 2], [2]], "下一个天赋品质降一档")
	_same(state.config.talent_order, [1, 3, 2], "设定里的顺序不变")


## 给牌：指定的、按条件随机的、几张同一种、每种 1 张、觉醒的、按高几级的商店概率、记住再给、
## 从几张里选（拿 2 张）；牌库没有了照样给
func _test_cards() -> void:
	_groups += 1
	var cards_of := func(effect: Dictionary, seed_value := 1) -> Array:
		var state := _tstate({"x": _t([effect])}, [1, 2, 3], seed_value)
		var events := _take(state, "x").events
		_conserved(state, "给牌 %s" % effect)
		return _values(events, "gain", "card")
	_same(cards_of.call({"when": "now", "do": "card", "card": "erlang", "count": 2}), ["erlang", "erlang"], "指定的（卡池外的也给）")
	_same(cards_of.call({"when": "now", "do": "card", "card": "level_up"}), ["level_up"], "效果牌")
	_same(cards_of.call({"when": "now", "do": "card", "filter": {"type": "character", "star": 1}, "each": true}), ["tiger", "soldier"], "每种 1 张")
	_same(cards_of.call({"when": "now", "do": "card", "filter": {"type": "character", "star": 2}, "count": 2, "same": true}),
		["tiger_man", "tiger_man"], "两张同一种")
	_same(cards_of.call({"when": "now", "do": "card", "filter": {"type": "character", "star": 3}, "awakened": true}),
		["minotaur_awakened"], "觉醒的（牌库不够就欠着）")
	_same(cards_of.call({"when": "now", "do": "card", "filter": {"type": "character"}, "odds": 2, "count": 2}),
		["minotaur", "minotaur"], "1 级按 3 级的概率：只出 3★")
	for seed_value in 10:
		var got: Array = cards_of.call({"when": "now", "do": "card", "filter": {"type": "character", "star": 1}, "count": 2}, seed_value)
		_check(got.size() == 2 and got.all(func(c): return c in ["tiger", "soldier"]), "按条件随机：%s" % [got])
	_same(cards_of.call({"when": "now", "do": "card", "filter": {"type": "character", "star": 3}, "count": 4}).size(), 4,
		"牌库只有 2 张 3★ 也给 4 张")
	# 记住再给：升级时再给一张相同的
	var state := _tstate({"kept": _t([{"when": "now", "do": "card", "filter": {"type": "character", "star": 2}, "keep": true},
		{"when": "level_up", "do": "card", "card": "kept"}])})
	state.gold = 100
	_take(state, "kept")
	_same([state.talents[0].kept, _values(state.buy_level().events, "gain", "card")], ["tiger_man", ["tiger_man"]], "记住再给")
	# 从 3 张里选 1 张，拿 2 张
	state = _tstate({"pick": _t([{"when": "now", "do": "pick", "filter": {"type": "character"}, "count": 3, "gain": 2}])})
	var out := _take(state, "pick")
	var head := state.card_offer()
	_same([head.kind, head.cards.size(), head.gain, state.can_refresh(), state.waiting()], ["pick", 3, 2, "pending_cards", "pending_cards"],
		"摆在待选的牌里等着选")
	_conserved(state, "摆着等选")
	var card: String = head.cards[1]
	out = state.choose_card(1)
	_same([out.events[0].talent, _values(out.events, "gain", "card"), state.pending_cards], ["pick", [card, card], []], "选一张拿 2 张")
	_conserved(state, "选完")
	state = _tstate({"pick": _t([{"when": "now", "do": "pick", "filter": {"type": "character", "star": 2}, "count": 3, "awakened": true}])})
	_take(state, "pick")
	_same(state.card_offer().cards, ["tiger_man_awakened"], "觉醒的只有 1 种")
	_conserved(state, "摆着觉醒的")
	state.choose_card(0)
	_conserved(state, "选了觉醒的")


## 效果牌：快速升级（经验留着；满级、超过能用的等级、这个回合不能升级时用不了），清仓（场上的角色和装备按原价卖出）；
## 改数：按原价卖出、商店按高 1 级的概率（满级再高：5★ 加 10%）、升到 7 级的经验减半
func _test_items_and_stats() -> void:
	_groups += 1
	var state := _tstate({})
	state.xp = 1
	state.gain("level_up")
	state.gain("level_up_low")
	var out := state.use(0)
	_same([state.level, state.xp, _values(out.events, "level_up", "source")], [2, 1, ["item"]], "快速升级：升 1 级，经验留着")
	state.level = 6
	_same([state.can_use(0)], ["max_level"], "初级的 5 级以上不能用")
	state.level = 5
	state.blocked = ["level_up"]
	_same(state.can_use(0), "blocked", "这个回合不能升级")
	state.blocked = []
	state.use(0)
	state.gain("level_up")
	state.level = RunState.MAX_LEVEL
	_same(state.can_use(0), "max_level", "满级")
	state = _tstate({})
	state.gain("clearance")
	_same(state.can_use(0), "no_units", "场上没有角色不能清仓")
	_deal(state, [_item("clearance"), _item("tiger")], {0: _item("tiger_man", "venom_sac"), 1: _item("soldier")})
	state.gold = 0
	out = state.use(0)
	_same([state.gold, state.lineup(), state.hand, _values(out.events, "sell", "card").size()], [5, [], [_item("tiger")], 3], "清仓")
	_conserved(state, "清仓")
	state = _tstate({})
	state.modifiers = [{"stat": "sell_at_cost", "op": "set", "value": 1}]
	_same([state.sell_price("tiger"), state.sell_price("minotaur"), state.sell_price("tiger_man_awakened")], [1, 3, 6], "按原价卖出")
	state.modifiers = [{"stat": "shop_level", "op": "add", "value": 1}]
	_same([state.odds_at(1), state.odds_at(2)], [[0.5, 0.5, 0.0, 0.0, 0.0], [0.0, 0.0, 1.0, 0.0, 0.0]], "商店按高 1 级的概率")
	var top: Array = state.odds_at(7)
	_check(is_equal_approx(top[4], 0.3) and is_equal_approx(top[0], 0.175), "满级再高 1 级：5★ 从 20%% 到 30%%，别的按比例少：%s" % [top])
	state.modifiers = [{"stat": "xp_to_7", "op": "mul", "value": 0.5}]
	_same([state.xp_to_next(5), state.xp_to_next(6)], [10, 6], "升到 7 级的经验减半")
	state = _tstate({"half": _t([{"when": "always", "do": "modifier", "stat": "xp_to_7", "op": "mul", "value": 0.5}])})
	state.level = 6
	state.xp = 8
	out = _take(state, "half")
	_same([state.level, state.xp, _values(out.events, "level_up", "level")], [7, 0, [7]], "经验已经够了就直接升")


## 存和读：带着天赋（计数、记住的牌、存入的金币）、摆着的天赋、天赋池、改过的品质顺序经过 JSON 往返不变；
## 读回来做同样的一串操作，结果逐项相同。一直生效的（改数的条目、金币的下限、不能做的操作）不存档，读的时候按设定现算：
## 和存之前一样，限时的照样到期；调了天赋的数值，进行中的一局读回来用新的
func _test_talent_save() -> void:
	_groups += 1
	var talents := {
		"every": _t([{"when": "refresh", "do": "gold", "amount": 2, "every": 2}]),
		"kept": _t([{"when": "now", "do": "card", "filter": {"type": "character"}, "keep": true}, {"when": "round_start", "do": "card", "card": "kept"}]),
		"bank": _t([{"when": "now", "do": "deposit"}, {"when": "round_start", "do": "gold", "amount": {"of": "stored", "times": 2}, "after": 2, "limit": 1}]),
		"down": _t([{"when": "now", "do": "next_quality", "amount": 1}]),
		"luck": _t([{"when": "refresh", "do": "gold", "amount": {"dice": 2, "sides": 6, "times": 1}, "chance": 0.5}]),
		"cap": _t([{"when": "always", "do": "modifier", "stat": "interest_cap", "op": "add", "value": 2},
			{"when": "always", "do": "gold_floor", "value": -5}, {"when": "always", "do": "block", "ops": ["sell"], "rounds": 2}]),
	}
	for q in [1, 2, 3]:
		for i in 7:
			talents["q%d_%d" % [q, i]] = _t([{"when": "now", "do": "free_refreshes", "amount": 1}], q)
	var state := _tstate(talents, [1, 1, 3], 21)
	state.gold = 20
	for id in ["bank", "every", "kept", "down", "luck", "cap"]:
		_take(state, id)
	state.gold = 30
	state.refresh()
	state.offer_talents(2)
	state.discard_talent(1)
	var copy := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same(_json(RunStateCodec.to_dict(copy)), _json(RunStateCodec.to_dict(state)), "往返不变")
	_same(["modifiers", "gold_floor", "blocked"].filter(func(k): return RunStateCodec.to_dict(state).has(k)), [], "算出来的不存档")
	var passive := func(s: RunState) -> Array:
		return [s.modifiers, s.gold_floor, s.blocked, s.interest_cap()]
	_same(passive.call(copy), passive.call(state), "一直生效的读回来现算")
	_same(passive.call(copy), [[{"stat": "interest_cap", "op": "add", "value": 2}], -5, ["sell"], 4], "现算出来的（利息上限 2 + 2）")
	var steps := func(s: RunState) -> Array:
		var log := []
		s.choose_talent(2)
		for r in 3:
			log.append(_json(s.start_round().events))
			log.append(_json(s.refresh().events))
			log.append(_json(s.refresh().events))
		return log
	_same(steps.call(copy), steps.call(state), "读回来接着做，发生的事一样")
	_same(_json(RunStateCodec.to_dict(copy)), _json(RunStateCodec.to_dict(state)), "之后的状态一样")
	_same([copy.blocked, passive.call(copy)], [[], passive.call(state)], "限时的到期了，两边一样")
	var tuned := RunConfig.new(state.config.rng_seed, state.config.economy, state.config.cards)
	tuned.talents = talents.duplicate(true)
	tuned.talents.cap.effects[0].value = 4
	tuned.talent_order = state.config.talent_order
	_same(RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), tuned).interest_cap(), 6, "调了数值，读回来用新的（2 + 4）")


## 正式的每条天赋：正式数据开一局，在它能出的第一次天赋的回合拿到，机器人再打 6 个回合：不出错、张数守恒、
## 没有凑够三张没合成的
func _test_formal_talents() -> void:
	_groups += 1
	var config := RunConfig.for_adventure(77)
	config.talent_order = [3, 2, 1]
	var turns := {1: 3, 2: 7, 3: 11}
	var bad := []
	for id in config.talents:
		var talent: Dictionary = config.talents[id]
		var stage: int = talent.stages[0]
		var state := RunState.new(config)
		var bot := RunBot.new(state, func(label: String, out: RunState.Outcome):
			if not out.ok() and not out.reason in ["no_cards", "max_level", "blocked"]:
				bad.append("%s %s：%s" % [id, label, out.reason]))
		for r in turns[stage]:
			state.start_round()
			state.level = mini(1 + floori(state.turn / 2.0), RunState.MAX_LEVEL)
		state.gold += 20
		_field(state, ["tiger", "soldier", "tiger_man"])
		_take(state, id, stage)
		for r in 7:
			bot.resolve()
			bot.open_items()
			bot.act()
			bot.resolve()
			var count := failures.size()
			_conserved(state, "%s 第 %d 回合" % [id, state.turn])
			if failures.size() > count:
				return
			if not state._triple().is_empty():
				bad.append("%s 第 %d 回合有三张没合成" % [id, state.turn])
				break
			state.start_round()
	_same(bad, [], "正式的天赋打几个回合")
