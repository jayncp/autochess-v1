extends "res://tests/run_state_tests.gd"
## 冒险模式的流程的测试：效果牌和待选的牌、对手的抽法、结算的规则（payout）和一个回合的结算、钻石、
## 存档点、两种重来和次数、首领和再战、存档文件，正式数据对得上，机器人用正式数据打完几局。
## 由 run_tests.gd 调用。规则的检查用 run_harness.gd 的小经济规则和小卡池，加一张小回合表和小对手库（数得清）；
## 正式数据只查"读得进来、互相对得上"。存档文件用测试专用的（这个进程的临时目录里的 run.json）。

## 小对手库的强度分：-1 附近是打得过的（一两个 1★），1、2、3 是一个、两个、三个二郎神（打不过），各带几种 1★ 的变体
const LOW := ["soldier", "tiger", "pixie", "butterfly"]


func _init(prefix := "[adventure] ") -> void:
	super(prefix)


## 小对手库（RunConfig.by_kind 排好的）：每个强度分两类轮着放，-1 附近 20 套，1、2、3 各 9 套
func _library() -> Dictionary:
	var list := []
	for a in LOW:
		for b in [""] + LOW:
			list.append({"code": a + (" / " + b if b else ""), "rating": -1.0 + 0.01 * (list.size() % 5)})
	for n in [1, 2, 3]:
		var erlangs := " / ".join(range(n).map(func(_i): return "erlang"))
		list.append({"code": erlangs, "rating": float(n)})
		for x in LOW:
			list.append({"code": erlangs + " / " + x, "rating": float(n)})
			list.append({"code": x + " / " + erlangs, "rating": float(n)})
	for i in list.size():
		list[i]["kind"] = RunConfig.OPPONENT_KINDS[i % 2]
	return RunConfig.by_kind(list)


func run() -> Array[String]:
	RunSave.path = TestFiles.path("run.json")
	RunSave.clear()
	_test_formal_data()
	_test_items()
	_test_pending()
	_test_pending_drops()
	_test_draw_foes()
	_test_views()
	_test_flow_checks()
	_test_round_marks()
	_test_payout()
	_test_settle()
	_test_save_points()
	_test_save_file()
	_test_diamonds()  # 写进度存档：放在核对这一档战绩的 _test_save_file 后面
	_test_redos()  # 同上
	_test_boss()
	_test_lenient_load()
	_test_whole_runs()
	RunSave.clear()
	print("冒险模式：%d 组" % _groups)
	return failures


## 小回合表：rounds 个回合，弱、强的目标分 -1、1，-1、1，1、2，2、3……，这一回合的卡包是种族包（分组），强的赢了另给 3 金币；
## 凑出来的占一半，不加难度，每回合重来 4 次，没赢扣生命时给 7 金币；钻石：通过第 2 回合 2 个，强对手 1 个、精英 2 个，通关 3 个
func _rules(rounds := 4, life := 2) -> Dictionary:
	var list := []
	for i in rounds:
		var weak: float = [-1.0, -1.0, 1.0, 2.0][mini(i, 3)]
		list.append({"weak": weak, "strong": maxf(weak + 1, 1.0), "gold": 3, "pack": "race", "talent": false, "event": {}})
	return {"life": life, "retries": 4, "share": {"weak": 0.5, "strong": 0.5}, "harder": 0, "talent_comp": 0.5, "mask": ["all"],
		"pack_groups": {"race": ["beast_low", "human_low"]}, "rounds": list, "loss_gold": 7,
		"diamonds": {"progress": {"2": 2}, "strong": 1, "elite": 2, "clear": 3}}


## 用小经济规则、小卡池、小回合表、小对手库开一局，进入第 1 回合
func _run(seed_value := 1, rules := _rules(), persist := false) -> AdventureRun:
	var config := RunConfig.new(seed_value, ECONOMY.duplicate(true), CARDS)
	config.difficulty = "test"
	config.adventure = rules
	config.opponents = _library()
	var run := AdventureRun.new(config)
	run.persist = persist
	run.begin()
	return run


## 正式数据：回合表 20 项，每个回合弱的目标分不比强的高、强的金币不是负的，目标分附近两类对手各至少 FEW_FOES 套
## （前 3 回合的阵容稀，放宽到 5 分；精英只看均衡的），卡包和分组都认得；
## 对手库每条阵容码都认得、类别合法、按强度分排好；效果牌的 id 不和卡牌重复，卡包的条件在满牌库里至少抽得出 count 种
func _test_formal_data() -> void:
	_groups += 1
	var library := RunConfig.load_opponents()
	# 三档难度：生命、第 4 回合起对手的上调、对手的信息、通关给的钻石、每回合重来几次（简单不限）；
	# 三档共用的钻石：通过第 5、10、15 回合各 2 个，强对手 1 个、精英 2 个；没赢扣生命时给 7 金币
	var levels := {"easy": [5, 0.0, ["all"], 3, null], "medium": [4, 0.25, ["half"], 6, 3], "hard": [3, 0.35, ["equip", "order", "half"], 9, 2]}
	_same(RunConfig.difficulties(), levels.keys(), "难度和先后")
	for level in levels:
		var rules := RunConfig.load_adventure(level)
		_same([int(rules.life), float(rules.harder), rules.mask, rules.diamonds.clear, rules.retries], levels[level],
			"难度 %s 的生命、上调、看法、通关的钻石、重来的次数" % level)
		_same([rules.diamonds.progress, rules.diamonds.strong, rules.diamonds.elite, rules.loss_gold], [{"5": 2, "10": 2, "15": 2}, 1, 2, 7],
			"难度 %s 的钻石、没赢的补偿" % level)
		_check(rules.share.weak >= 0 and rules.share.strong <= 1 and rules.mask.all(func(v): return v in AdventureRun.VIEWS), "难度 %s 的两类的比例、看法" % level)
	var rules := RunConfig.load_adventure("easy")
	_same(rules.rounds.size(), 20, "回合表的回合数")
	var near := func(target: float, kind: String, r: int) -> int:
		var width := 0.6 if r >= AdventureRun.HARDER_FROM else 5.0
		return library[kind].filter(func(o): return absf(o.rating - target) <= width).size()
	var talents := []
	# 每回合一个卡包、强对手的金币（计划 wrap-0-3-1 2.2）：最后一个回合只有首领，没有
	var packs := []
	var golds := []
	for r in rules.rounds.size():
		var info: Dictionary = rules.rounds[r]
		if info.talent:
			talents.append(r + 1)
		packs.append(info.pack)
		golds.append(int(info.gold))
		_check(info.weak <= info.strong, "第 %d 回合：弱 %s、强 %s" % [r + 1, info.weak, info.strong])
		if info.pack != "":
			var members := _pack_leaves(info.pack, rules.pack_groups)
			_check(members.all(func(p): return ItemDB.has(p) and ItemDB.item(p).kind == "pack"), "第 %d 回合的卡包 %s 不认得" % [r + 1, info.pack])
		# 各难度的目标分（第 4 回合起加上 harder）、精英附近两类都够
		for level in levels:
			var plus: float = levels[level][1] if r + 1 >= AdventureRun.HARDER_FROM else 0.0
			for side in ["weak", "strong"]:
				for kind in RunConfig.OPPONENT_KINDS:
					_check(near.call(float(info[side]) + plus, kind, r + 1) >= AdventureRun.FEW_FOES, "%s 第 %d 回合 %s 附近的 %s 太少" % [level, r + 1, side, kind])
			if info.event.has("elite_plus") and r + 1 < rules.rounds.size():
				var elite: float = float(rules.rounds[r + 1].strong) + float(info.event.elite_plus) + levels[level][1]
				_check(near.call(elite, "meta", r + 2) >= AdventureRun.FEW_FOES, "%s 第 %d 回合的精英附近的均衡阵容太少" % [level, r + 2])
	_same(talents, [3, 7, 11], "有天赋的回合")
	var expect_packs := []
	for pack in [["star_1", 2], ["mix_2", 4], ["star_3", 4], ["mix_4", 5], ["star_5", 4], ["", 1]]:
		for k in pack[1]:
			expect_packs.append(pack[0])
	_same(packs, expect_packs, "每回合的卡包")
	_same(golds, [2, 2, 2, 4, 4, 4, 6, 6, 6, 8, 8, 8, 8, 8, 10, 10, 10, 10, 10, 0], "强对手的金币")
	var bad := []
	for kind in RunConfig.OPPONENT_KINDS:
		var ratings: Array = library[kind].map(func(o): return o.rating)
		var sorted := ratings.duplicate()
		sorted.sort()
		_check(ratings == sorted and ratings.size() > 0, "对手库的 %s 按强度分排好" % kind)
		for foe in library[kind]:
			if LineupCode.read(foe.code).problems or AdventureRun.lineup_of(foe.code).is_empty() or not foe.rating is float:
				bad.append(foe.code)
	_same(bad, [], "对手库里有问题的阵容")
	var pool := CardPool.new(RunConfig.new().full_pool())
	for id in ItemDB.all():
		var item := ItemDB.item(id)
		_check(not CardDB.has(id), "效果牌 %s 和卡牌的 id 重复" % id)
		_same(ItemDB.problems(item), [], "效果牌 %s 的问题" % id)
		if item.kind == "pack":
			_check(pool.draw_distinct(item.count, CardPool.card_filter(item.filter)).size() == item.count, "卡包 %s 在满牌库里抽不出 %d 种" % [id, item.count])
	_same(ItemDB.all().values().filter(func(i): return i.kind == "pack").size(), 17, "卡包的种数")


## 存档的内容（经过 JSON 的 to_dict）换上用掉的重来次数 n
func _used(data: Dictionary, n: int) -> Dictionary:
	var copy := data.duplicate(true)
	copy.retries_used = float(n)
	return copy


## 一项（卡包或分组）展开到底的卡包
func _pack_leaves(pack: String, groups: Dictionary) -> Array:
	if not groups.has(pack):
		return [pack]
	var found := []
	for member in groups[pack]:
		found.append_array(_pack_leaves(member, groups))
	return found


## 界面用的回合标记：最后一个回合是 final，天赋的回合、事件的回合；收尾是最后 FINALE_ROUNDS 个回合；有天赋的回合、天赋的座；生命的上限。
## 正式数据：第 3、7、11 回合是天赋，第 20 回合是最终对手，第 16–20 回合是收尾
func _test_round_marks() -> void:
	_groups += 1
	var rules := _rules(8)
	rules.rounds[1].talent = true
	rules.rounds[2].event = {"count": 2, "elite_plus": 0.3}
	var run := _run(1, rules)
	_same(range(1, 9).map(func(r): return run.round_mark(r)), ["", "talent", "event", "", "", "", "", "final"], "回合标记")
	_same(range(1, 9).filter(func(r): return run.is_finale(r)), [4, 5, 6, 7, 8], "收尾的回合")
	_same([run.talent_rounds(), run.life_cap()], [[2], 2], "有天赋的回合、生命的上限")
	_same(run.talent_seats(), [""], "天赋的座：还没选是空的")
	var talent := {"kind": "talent", "id": "t001"}
	var event := {"kind": "event", "id": "supply"}
	var debug := {"kind": "debug", "id": ""}
	run.player.talents.append({"id": "t002", "stage": 1, "source": talent})
	run.player.talents.append({"id": "t001", "stage": 1, "source": {}})
	run.player.talents.append({"id": "t003", "stage": 1, "source": event})
	run.player.talents.append({"id": "t004", "stage": 1, "source": debug})
	_same([run.talent_seats(), run.summary().seats, run.summary().talent_rounds], [["t001"], ["t001"], [2]],
		"天赋的座：选了的在那一次的座上，额外的天赋（别的天赋给的、事件给的、调试拿的）不占座")
	_same([run.extra_talents(), run.summary().extras], [[{"id": "t002", "source": talent}, {"id": "t003", "source": event}, {"id": "t004", "source": debug}],
		["t002", "t003", "t004"]], "额外的天赋：按拿到的先后，记着来源")
	var formal := AdventureRun.new(RunConfig.for_adventure(1))
	_same(range(1, 21).filter(func(r): return formal.round_mark(r) != ""), [3, 5, 7, 9, 11, 13, 15, 20], "正式回合表里有标记的回合")
	_same(range(1, 21).filter(func(r): return formal.is_finale(r)), [16, 17, 18, 19, 20], "正式回合表的收尾")


## 效果牌：进手牌、不能上场、不能当装备、能卖（得 0 金币，target_items_tests.gd 里查）、不参与合成、不算张数、整理手牌排在最后、能留到后面的回合；
## 用掉才抽（放在待选的牌的最上面、拿出牌库），抽不出来时不消耗；先买牌再开和先开再买开出来的不同
func _test_items() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state(5)
	var out := state.gain("beast_low")
	_same(out.events, [{"type": "gain", "card": "beast_low", "to": [H, 0]}], "卡包进手牌")
	state.gain("tiger")
	state.gain("tiger")
	_same([state.can_drop([H, 0], [L, 0]), state.can_sell([H, 0]), state.owned("beast_low")], ["unknown", "", 0], "卡包不能上场、能卖、不算张数")
	state.drop([H, 1], [L, 0])
	_same(state.can_drop([H, 0], [L, 0]), "unknown", "卡包不能当装备")
	state.drop([H, 0], [H, 1])
	_same(state.hand.map(func(i): return i.card), ["tiger", "beast_low"], "卡包能在手牌里挪")
	state.gain("tiger")
	_same([state.lineup_slots[0].card, state.hand.map(func(i): return i.card)], ["tiger_awakened", ["beast_low"]], "卡包不参与合成")
	state.gain("venom_sac")
	state.sort_hand()
	_same(state.hand[-1].card, "beast_low", "整理手牌时卡包排在最后")
	for i in 3:
		state.start_round()
	_check(state.hand.any(func(i): return i.card == "beast_low"), "卡包能留到后面的回合")
	_conserved(state, "卡包在手牌里")

	state.gain("elf_high")
	var at := state.hand.size() - 1
	_same([state.can_use(at), state.use(at).reason, state.hand[at].card], ["no_cards", "no_cards", "elf_high"], "抽不出来时牌不消耗")
	_same([state.can_use(99), state.can_use(0)], ["empty", "unknown"], "用的不是效果牌")
	state = _state(6)
	state.gain("beast_low")
	var before := state.pool.counts.duplicate()
	out = state.use(0)
	var cards: Array = state.card_offer().cards
	_same(_types(out.events), ["use"], "打开卡包记一条")
	_same([out.events[0].card, out.events[0].from, out.events[0].cards], ["beast_low", [H, 0], cards], "打开的是哪张、摆出哪几张")
	var sorted := cards.duplicate()
	sorted.sort()
	_same(sorted, ["minotaur", "tiger", "tiger_man"], "动物包摆出 3 种 1–3★ 的动物")
	_check(state.hand.is_empty(), "用掉的卡包离开手牌")
	_check(cards.all(func(c): return state.pool.counts[c] == before[c] - 1), "摆出来的牌拿出牌库")
	_conserved(state, "打开卡包之后")
	state.choose_card(0)
	state.gain("equip_low")
	state.use(state.hand.size() - 1)
	_same(state.card_offer().cards.size(), 2, "装备包只有 2 种装备时出 2 张")

	# 先买牌再开、先开再买：同一个种子，开出来的不同（打开时才抽，用的是牌库的随机数）
	var seen := []
	for buy_first in [true, false]:
		var s := _state(9)
		s.gold = 20
		s.gain("star_1")
		if buy_first:
			s.refresh()
		s.use(s.hand.size() - 1)
		seen.append(s.card_offer().cards)
	_check(seen[0] != seen[1], "先刷新再开、先开再刷新，开出来的应不同：%s" % [seen])


## 待选的牌：没选完时商店用不了（刷新、买、锁定），摆阵、卖、升级、开卡包照常；后来的在上面、先选；选一张进手牌（检查合成）、
## 其余回牌库，露出下面那项；张数守恒；存读不丢
func _test_pending() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state(7)
	state.gold = 50
	state.gain("beast_low")
	state.gain("human_low")
	state.use(0)
	_same([state.waiting(), state.card_offer().source], ["pending_cards", "beast_low"], "开了没选完")
	_same(state.use(0).reason, "", "没选完也能再开一包")
	_same([state.pending_cards.map(func(p): return p.source), state.card_offer().source], [["beast_low", "human_low"], "human_low"],
		"后开的在上面")
	var slot: int = range(state.shop.size()).filter(func(i): return state.shop[i] != "")[0]
	_same([state.can_refresh(), state.refresh().reason, state.can_buy(slot), state.buy(slot).reason, state.set_locked(true).reason, state.can_drop([RunState.SHOP, slot], [H, 0])],
		["pending_cards", "pending_cards", "pending_cards", "pending_cards", "pending_cards", "pending_cards"], "没选完时商店用不了")
	state.gain("soldier")
	_check(state.drop([H, 0], [L, 0]).ok() and state.can_buy_level() == "" and state.sell([L, 0]).ok(), "没选完时摆阵、升级、卖照常")
	var top: Array = state.card_offer().cards
	var below: Array = state.pending_cards[0].cards
	state.gain(top[0])
	state.gain(top[0])
	_conserved(state, "摆着两包")
	var copy := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same(_json(RunStateCodec.to_dict(copy)), _json(RunStateCodec.to_dict(state)), "待选的牌存读往返")
	_same([state.choose_card(-1).reason, state.choose_card(3).reason], ["invalid", "invalid"], "选的位置不对")
	var counts := state.pool.counts.duplicate()
	var out := state.choose_card(0)
	_same(_types(out.events), ["choose", "gain", "awaken"], "选了第三张接着合成")
	_same(out.events[0], {"type": "choose", "kind": "pack", "index": 0, "card": top[0], "source": "human_low"}, "先选的是后开的那包")
	for c in top:
		_same(state.pool.counts[c], counts[c] + (0 if c == top[0] else 1), "选完 %s 的牌库" % c)
	_same([state.pending_cards.map(func(p): return p.source), state.card_offer().cards], [["beast_low"], below], "选完露出先开的那包")
	_conserved(state, "选了一张之后")
	state.choose_card(0)
	_check(state.waiting() == "" and state.can_refresh() == "" and state.can_buy(slot) == "", "选完商店能用了")
	_same([state.card_offer(), state.choose_card(0).reason], [{}, "empty"], "没有待选的牌")
	_conserved(state, "都选完之后")


## 摆一项待选的牌（从牌库拿出，同打开卡包；pick 是天赋给的，gain 张）
func _offer(state: RunState, cards: Array, kind := "pack", gain := 1) -> void:
	for c in cards:
		state.pool.take(c)
	var entry := {"kind": kind, "cards": cards, "source": "t001" if kind == "pick" else "beast_low"}
	if kind == "pick":
		entry["gain"] = gain
	state.pending_cards.append(entry)


## 待选的牌拖到场上、手牌里（choose_card 带 to，规则同从商店拖）：空卡位上场、有人的替换（换下来的在手牌末尾）、装备拖到角色上、
## 拖到手牌的某处；卡位没解锁、装备拖到空卡位不行（什么都不改）；天赋给的"获得 2 张"放下一张、另一张进手牌末尾；
## 正好凑够三张合成的只算选中（进手牌末尾再合成）；置换的不能拖；记进对局记录的参数带着 to，不带 to 的和原来一样；张数守恒
func _test_pending_drops() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state(5)
	state.level = 3
	var ops := []
	state.on_op = func(op: String, args: Array, _events: Array) -> void: ops.append([op, args])
	_deal(state, [_item("soldier")], {0: _item("tiger_man")})
	_offer(state, ["minotaur", "tiger", "venom_sac"])
	_same([state.can_choose_card(0, [L, 5]), state.can_choose_card(2, [L, 1]), state.can_choose_card(0, [RunState.SHOP, 0]),
		state.can_choose_card(5, [L, 1]), state.can_choose_card(0, [L])], ["locked_slot", "no_target", "invalid", "invalid", "invalid"], "放不下的地方")
	var before: Variant = _json(RunStateCodec.to_dict(state))
	_same([state.choose_card(0, [L, 5]).reason, _json(RunStateCodec.to_dict(state)), ops], ["locked_slot", before, []], "放不下：什么都不改、不记")
	var out := state.choose_card(0, [L, 1])
	_same([state.lineup_slots[1], state.card_offer(), _types(out.events)], [_item("minotaur"), {}, ["choose", "gain"]], "拖到空卡位直接上场")
	_same(out.events[1], {"type": "gain", "card": "minotaur", "to": [L, 1]}, "拿到的这一张落在卡位上")
	_same(ops[-1], ["choose_card", [0, [L, 1]]], "记的参数带着放到哪")
	_conserved(state, "拖到空卡位之后")
	_offer(state, ["tiger", "venom_sac"])
	out = state.choose_card(0, [L, 0])
	_same([state.lineup_slots[0], state.hand[-1], _types(out.events)], [_item("tiger"), _item("tiger_man"), ["choose", "gain", "move"]],
		"拖到有人的卡位替换，换下来的放在手牌末尾")
	_offer(state, ["tiger", "venom_sac"])
	out = state.choose_card(1, [L, 1])
	_same([state.lineup_slots[1], _types(out.events)], [_item("minotaur", "venom_sac"), ["choose", "gain", "equip"]], "装备拖到场上的角色直接装上")
	_same(out.events[2].from, [RunState.PENDING, 1], "装上的装备从待选的牌来")
	_offer(state, ["lionheart", "soldier"])
	state.choose_card(1, [H, 0])
	_same(state.hand.map(func(i): return i.card), ["soldier", "soldier", "tiger_man"], "拖到手牌的指定位置")
	_conserved(state, "拖到手牌之后")
	_offer(state, ["soldier", "tiger"])
	out = state.choose_card(0, [L, 2])
	_same([state.lineup_slots[2], state.hand[0].card, _types(out.events)], [{}, "soldier_awakened", ["choose", "gain", "awaken"]],
		"正好凑够三张：只算选中，进手牌末尾再合成")
	_same(out.events[1].to, [H, 3], "合成的那一张照常进手牌末尾")
	_offer(state, ["tiger", "soldier"], "pick", 2)
	out = state.choose_card(1, [L, 2])
	_same([state.lineup_slots[2], state.hand[-1], _types(out.events)], [_item("soldier"), _item("soldier"), ["choose", "gain", "gain"]],
		"获得 2 张：放下一张，另一张进手牌末尾")
	_same(out.events[2].to, [H, state.hand.size() - 1], "另一张在手牌末尾")
	_conserved(state, "获得 2 张之后")
	_offer(state, ["tiger", "minotaur"])
	state.pending_cards[-1].kind = "swap"
	_same([state.can_choose_card(0), state.can_choose_card(0, [L, 2]), state.choose_card(0, [H, 0]).reason], ["", "invalid", "invalid"],
		"置换的只能点、不能拖")
	ops.clear()
	state.pending_cards[-1].kind = "pack"
	state.choose_card(0)
	_same(ops, [["choose_card", [0]]], "点选的参数和原来一样")
	_conserved(state, "都选完之后")


## 对手的抽法：弱的、强的各按这一回合的目标分抽，强的带金币；同一个种子抽到的一样；这一回合的卡包从回合表给的里抽一个，两个对手同一个，
## 分组再抽（可以套几层）；
## 取目标分附近的，不够 FEW_FOES 套就放宽、出现过的不再抽到（都出现过时照样抽得到）、一类空着就用另一类；
## 两类按难度的 share 抽；目标分第 HARDER_FROM 回合起加难度的 harder，走改数的条目
func _test_draw_foes() -> void:
	_groups += 1
	var packs := {}
	var kinds := {}
	for seed_value in 30:
		var run := _run(seed_value)
		var weak: Dictionary = run.foes[0]
		var strong: Dictionary = run.foes[1]
		_check(absf(weak.rating + 1) < 0.1 and strong.rating >= 1.0, "种子 %d 第 1 回合的对手：%s" % [seed_value, run.foes])
		_same([weak.keys(), run.foes.map(AdventureRun.foe_kind), weak.gold, strong.gold, weak.view, strong.view],
			[["code", "rating", "kind", "tier", "pack", "gold", "view"], ["weak", "strong"], 0, 3, "all", "all"], "对手的字段、哪一种、强的金币、看法")
		_check(weak.pack == strong.pack and strong.pack in ["beast_low", "human_low"], "两个对手同一个卡包：%s、%s" % [weak.pack, strong.pack])
		packs[strong.pack] = true
		kinds[weak.kind] = true
		_same(_run(seed_value).foes, run.foes, "同一个种子抽到的对手")
	_same([packs.size(), kinds.size()], [2, 2], "种族包的分组两种、对手的两类都抽到过")
	# 卡包：分组里还可以是组，写几遍多几成
	var groups := {"race": ["beast_low", "human_low"], "mix": ["star_2", "star_2", "race", "equip_low"]}
	var rng := RandomNumberGenerator.new()
	var drawn := {}
	for i in 400:
		var pack := RunConfig.draw_pack(["mix"], groups, rng)
		drawn[pack] = drawn.get(pack, 0) + 1
	_same(drawn.keys().size(), 4, "分组展开到底：%s" % [drawn])
	_check(drawn.star_2 > 150 and drawn.star_2 < 250, "写两遍的占一半上下：%s" % [drawn])
	# 一类 100 套，强度分 0.00–0.99
	var run := _run(3)
	var list := []
	for i in 100:
		for kind in RunConfig.OPPONENT_KINDS:
			list.append({"code": "%s%d" % [kind, i], "rating": i / 100.0, "kind": kind})
	run.config.opponents = RunConfig.by_kind(list)
	run.used = []
	for i in 20:
		var foe := run._draw_foe(0.5, "meta")
		_check(foe.kind == "meta" and absf(foe.rating - 0.5) <= 0.15 + 1e-6, "取目标分上下 0.15 以内的：%s" % [foe])
		_check(run._draw_foe(2.0, "built").rating >= 0.8 - 1e-6, "附近没有就放宽，直到够 %d 套" % AdventureRun.FEW_FOES)
	run.used = range(35, 66).filter(func(i): return i != 50).map(func(i): return "meta%d" % i)
	for i in 20:
		var foe := run._draw_foe(0.5, "meta")
		_check(not foe.code in run.used and absf(foe.rating - 0.5) <= 0.3 + 1e-6, "出现过的不再抽到，不够就放宽一倍：%s" % [foe])
	run.used = list.map(func(o): return o.code)
	_check(run._draw_foe(0.5, "meta").kind == "meta", "都出现过时照样抽得到")
	run.config.opponents = RunConfig.by_kind(list.filter(func(o): return o.kind == "meta"))
	_same(run._draw_foe(0.5, "built").kind, "meta", "一类空着就用另一类")
	# 两类的比例、难度的上调、改数
	run = _run(4)
	run.config.adventure.share = {"weak": 1.0, "strong": 0.0}
	for i in 10:
		run.used = []
		run.foes = run._draw_foes()
		_same([run.foes[0].kind, run.foes[1].kind], ["built", "meta"], "弱的全是凑出来的、强的全是均衡的")
	run.config.adventure.harder = 0.5
	run.player.turn = AdventureRun.HARDER_FROM - 1
	_same(run._target(1.0), 1.0, "第 %d 回合之前不加难度" % AdventureRun.HARDER_FROM)
	run.player.turn = AdventureRun.HARDER_FROM
	_same(run._target(1.0), 1.5, "第 %d 回合起加难度" % AdventureRun.HARDER_FROM)
	run.player.modifiers = [{"stat": "opponent_rating", "op": "add", "value": 0.25}]
	_same(run._target(1.0), 1.75, "改数加在目标分上，不取整")
	run.player.modifiers = [{"stat": "opponent_rating", "op": "set", "value": 3}, {"stat": "opponent_rating", "op": "set", "value": 0.5}]
	_same(run._target(1.0), 0.5, "几个固定值取小的")
	# 一局里两个对手都记下来，不再出现
	run = _run(6, _rules(4, 9))
	var seen := []
	for r in 4:
		seen.append_array(run.foes.map(func(f): return f.code))
		_field(run.player, ["erlang"])
		run.pick_opponent(0)
		run.battle()
		run.settle()
	_same(seen.size(), 7, "4 个回合 7 个对手（最后一个回合只有首领）")
	_same(run.used, seen, "出现过的都记下")


## 能不能：选对手（已经选了、牌没选完、没有这个）、开战（没选、牌没选完、场上没人、打完了）、重来（没打、赢了）、结算（没打）
## 对手的看法：难度的 mask 只有一种时都是它、不用随机数（抽到的对手和全部可见时一样）；几种时每个对手随机一种，
## 顺序未知的另有打乱的顺序（阵容的下标的一种排列）；存读、重来、精英都带着
func _test_views() -> void:
	_groups += 1
	var half := _rules(8)
	half.mask = ["half"]
	for seed_value in 10:
		var plain := _run(seed_value, _rules(8))
		var masked := _run(seed_value, half)
		_same(masked.foes.map(func(f): return f.code), plain.foes.map(func(f): return f.code), "只有一种看法时不占随机数")
		_same(masked.foes.map(func(f): return f.view), ["half", "half"], "只有一种看法时都是它")
	var mixed := _rules(8)
	mixed.mask = ["equip", "order", "half"]
	var seen := {}
	for seed_value in 20:
		var run := _run(seed_value, mixed)
		for turn in 6:
			for foe in run.foes:
				seen[foe.view] = true
				_check(foe.view in mixed.mask, "看法从 mask 里抽：%s" % [foe])
				var size := AdventureRun.lineup_of(foe.code).size()
				if foe.view == "order":
					var sorted: Array = foe.order.duplicate()
					sorted.sort()
					_same(sorted, range(size), "打乱的顺序是阵容下标的一种排列：%s" % [foe])
				else:
					_check(not foe.has("order"), "只有顺序未知的带 order：%s" % [foe])
			run.debug_win()
	_same(seen.size(), 3, "三种看法都抽到过")
	# 存读、重来：看法和打乱的顺序不变
	var run := _run(5, mixed)
	while not run.foes.any(func(f): return f.view == "order"):
		run.debug_win()
	var copy := AdventureRun.from_dict(_json(run.to_dict()), run.config)
	_same(copy.foes, run.foes, "存读往返带着看法和顺序")
	_same(typeof(copy.foes.filter(func(f): return f.view == "order")[0].order[0]), TYPE_INT, "读回来的顺序是整数")
	_field(run.player, ["erlang"])
	run.pick_opponent(0)
	var before: Array = run.foes.duplicate(true)
	run.battle()
	run.fight.result = "loss"
	_same([run.retry().reason, run.foes], ["", before], "重来时看法不变")


func _test_flow_checks() -> void:
	_groups += 1
	var run := _run(2)
	var state := run.player
	_same([run.can_battle(), run.can_retry(), run.can_settle(), run.battle().reason, run.settle().reason], ["no_pick", "not_fought", "not_fought", "no_pick", "not_fought"], "还没选对手")
	_same([run.can_pick(-1), run.can_pick(2)], ["invalid", "invalid"], "没有这个对手")
	state.gain("star_1")
	state.use(state.hand.size() - 1)
	_same([run.can_pick(0), run.pick_opponent(0).reason], ["pending_cards", "pending_cards"], "牌没选完不能选对手")
	state.choose_card(0)
	_field(state, [])
	_same(_types(run.pick_opponent(1).events), ["pick"], "选定")
	_same([run.can_pick(0), run.picked], ["picked", 1], "选定了不能改")
	_same(run.can_battle(), "no_units", "场上没人不能开战")
	_field(state, ["tiger"])
	state.gain("star_1")
	_same(run.can_battle(), "", "手里没开的卡包不妨碍开战")
	state.use(state.hand.size() - 1)
	_same([run.can_battle(), run.battle().reason], ["pending_cards", "pending_cards"], "开了没选完不能开战")
	state.choose_card(0)
	var out := run.battle()
	_same(_types(out.events), ["battle"], "开战记一条")
	_same([out.events[0].result, run.fight.result, run.fight.sim.winner], ["loss", "loss", 1], "老虎打不过二郎神（对手是第 1 方）")
	_check(run.fight.sim.events.size() > 0, "战斗的事件日志给界面回放")
	_same([run.can_battle(), run.can_retry(), run.can_settle()], ["fought", "", ""], "打完了等结算")


## 钻石（docs/design/adventure.md 第 11.1 节）：活着过了给钻石的回合（赢、平、输了没出局都算；在这个回合出局不算）、打赢强对手 1 个、精英 2 个（不另算强对手）、
## 弱的不给、通关另给；跟着存档点走：输了重来再赢只给一次，存档文件里带着、读回来接着打不多算；
## 写存档的一局结束时（通关、出局）一次加进进度存档，没结束不加（放弃的不给），不写存档的不加，调试的赢输照给
func _test_diamonds() -> void:
	_groups += 1
	var none := {"progress": 0, "strong": 0, "clear": 0}
	var run := _run(30, _rules(4, 3))
	_field(run.player, ["erlang"])
	run.foes[0].code = "soldier"
	run.pick_opponent(0)
	run.battle()
	run.settle()
	_same(run.diamonds, none, "赢了弱的不给")
	# 第 2 回合（给钻石的回合）：强的输了，重来再赢：这个回合的 2 个、强对手 1 个，只给一次
	_field(run.player, ["tiger"])
	run.foes[1].code = "erlang / erlang"
	run.pick_opponent(1)
	run.battle()
	_same(run.fight.result, "loss", "（前提）老虎打两个二郎神要输")
	run.retry()
	_same(run.diamonds, none, "输了、重来不给")
	_field(run.player, ["erlang"])
	run.foes[1].code = "soldier"
	run.battle()
	run.settle()
	_same(run.diamonds, {"progress": 2, "strong": 1, "clear": 0}, "输了重来再赢：这个回合的 2 个、强对手 1 个")
	_same(AdventureRun.from_dict(_json(run.snapshot), run.config).diamonds, run.diamonds, "存档点里带着挣到的钻石")
	# 第 3 回合赢了精英（这里直接换对手）：精英 2 个，不另算强对手；第 4 回合（最后一个）赢了首领：照强对手 1 个，通关 3 个
	run.foes = [run.foes[1]]
	run.foes[0].merge({"code": "soldier", "tier": "elite", "elite": "elite"}, true)
	_field(run.player, ["erlang"])
	run.pick_opponent(0)
	run.battle()
	run.settle()
	_same(run.diamonds, {"progress": 2, "strong": 3, "clear": 0}, "精英 2 个，不另算强对手")
	run.debug_win()
	_same([run.end, run.diamonds, run.diamond_total(), run.summary().diamonds], ["clear", {"progress": 2, "strong": 4, "clear": 3}, 9,
		{"progress": 2, "strong": 4, "clear": 3}], "首领 1 个、通关 3 个，一共 9 个")
	# 平了、输了没出局都算活着过了这个回合；在这个回合出局不算
	run = _run(31, _rules(3, 3))
	run.debug_win()
	_field(run.player, ["soldier"])
	run.foes[0].code = "soldier"
	run.pick_opponent(0)
	run.battle()
	_same(run.fight.result, "draw", "（前提）士兵打士兵是平局")
	run.settle()
	_same(run.diamonds, {"progress": 2, "strong": 0, "clear": 0}, "平了算过了这个回合")
	run = _run(32, _rules(3, 3))
	run.debug_win()
	run.debug_lose()
	_same([run.player.life, run.diamonds], [2, {"progress": 2, "strong": 0, "clear": 0}], "输了没出局也算过了这个回合")
	run = _run(32, _rules(3, 2))
	run.debug_lose()
	run.debug_lose()
	_same([run.end, run.player.turn, run.diamonds], ["out", 2, none], "在这个回合出局不算")
	# 进度存档：写存档的一局结束时才加（调试的赢输照给），不写存档的不加
	var before := SaveData.diamonds()
	run = _run(33, _rules(3, 1), true)
	run.debug_win()
	run.debug_win()
	_same(SaveData.diamonds(), before, "没结束不加")
	run.debug_win()
	_same([run.end, SaveData.diamonds()], ["clear", before + 6], "通关时一次加进进度存档：第 2 回合 2 个、首领（照强对手）1 个、通关 3 个")
	run = _run(34, _rules(3, 1))
	for i in 3:
		run.debug_win()
	_same([run.end, SaveData.diamonds()], ["clear", before + 6], "不写存档的一局不加")
	run = _run(35, _rules(4, 1), true)
	run.debug_win()
	run.debug_win()
	run.debug_lose()
	_same([run.end, SaveData.diamonds()], ["out", before + 8], "出局也加挣到的")
	# 存档文件里带着挣到的钻石：读回来接着打完，只加一次
	run = _run(36, _rules(3, 1), true)
	run.debug_win()
	run.debug_win()
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunSave.path))
	_same(JsonIO.ints(file.run.diamonds), {"progress": 2, "strong": 0, "clear": 0}, "存档文件里带着挣到的钻石")
	var loaded := AdventureRun.from_dict(file.run, run.config)
	loaded.persist = true
	loaded.debug_win()
	_same([loaded.end, SaveData.diamonds()], ["clear", before + 14], "读回来接着打完：第 2 回合 2 个、首领 1 个、通关 3 个，只加一次")


## 结算的规则（AdventureRun.payout_of，docs/design/adventure.md 第 1 节）：这个对手、这个结果给什么、扣什么。
## 赢了：弱的给卡包，强的给卡包和金币，精英给精英的奖励，首领是通关；没赢（输了、平了一样）：扣 1 点生命、给 loss_gold，弱的照给卡包；
## 只剩 1 点生命时出局（别的不给）；首领没赢是止步（不扣生命），再战扣 1 点、给 loss_gold。实例的 payout 按这一局现在的生命问
func _test_payout() -> void:
	_groups += 1
	var rules := {"loss_gold": 7}
	var foes := {"weak": {"tier": "weak", "pack": "star_2", "gold": 0}, "strong": {"tier": "strong", "pack": "star_2", "gold": 4},
		"elite": {"tier": "elite", "pack": "", "gold": 0, "elite": "elite"}, "boss": {"tier": "boss", "pack": "", "gold": 0}}
	var reward := [{"do": "gold", "amount": 10}]
	var none := {"pack": "", "gold": 0, "reward": [], "life": 0, "comp": 0, "end": ""}
	var cases := [
		["weak", "win", 3, false, {"pack": "star_2"}, "弱的赢了：卡包"],
		["weak", "loss", 3, false, {"pack": "star_2", "life": 1, "comp": 7}, "弱的输了：照给卡包，扣 1 点生命，7 金币"],
		["weak", "draw", 3, false, {"pack": "star_2", "life": 1, "comp": 7}, "平了同输了"],
		["weak", "loss", 1, false, {"life": 1, "end": "out"}, "只剩 1 点生命没赢：出局，别的不给"],
		["strong", "win", 1, false, {"pack": "star_2", "gold": 4}, "强的赢了：卡包和金币"],
		["strong", "loss", 3, false, {"life": 1, "comp": 7}, "强的输了：没有卡包"],
		["strong", "draw", 2, false, {"life": 1, "comp": 7}, "强的平了同输了"],
		["elite", "win", 3, false, {"reward": reward}, "精英赢了：精英的奖励"],
		["elite", "draw", 3, false, {"life": 1, "comp": 7}, "精英没赢同强的"],
		["boss", "win", 1, false, {"end": "clear"}, "首领赢了：通关"],
		["boss", "loss", 3, false, {"end": "stop"}, "首领输了：止步，不扣生命"],
		["boss", "draw", 1, false, {"end": "stop"}, "首领平了：止步"],
		["boss", "loss", 3, true, {"life": 1, "comp": 7}, "首领没赢、再战：扣 1 点生命，7 金币"],
	]
	for c in cases:
		_same(AdventureRun.payout_of(rules, foes[c[0]], c[1], c[2], reward, c[3]), none.merged(c[4], true), c[5])
	var run := _run(3, _rules(4, 1))
	_same(run.payout(run.foes[0], "loss"), none.merged({"life": 1, "end": "out"}, true), "实例的 payout 按这一局现在的生命问")


## 一个回合的结算（settle）：按 payout 给、扣，先后是 财富的金币 → 战斗结束时的天赋 → 扣生命和补偿的金币 → 卡包、强对手的金币
## → 进入下一回合（利息在这之后算）；每个回合的结果记下来；出局、止步、通关时这一局结束，不再给东西
func _test_settle() -> void:
	_groups += 1
	# 先后：正式数据，t179（每上场 1 名财宝，每场战斗结束后 1 金币）；弱的输了，财富 2
	var run := AdventureRun.new(RunConfig.for_adventure(41))
	run.begin()
	_field(run.player, ["mimic"])
	TalentEngine.take(run.player, "t179", 1)
	run.pick_opponent(0)
	run.battle()
	run.fight.result = "loss"
	run.fight.fortune = 2
	var gold := run.player.gold
	var pack: String = run.foes[0].pack
	var out := run.settle()
	var kinds := _types(out.events)
	_same(kinds.slice(0, kinds.find("round")), ["result", "fortune", "trigger", "gold", "life", "gold", "gain"],
		"先后：财富、战斗结束时的天赋、扣生命和补偿、卡包，再进入下一回合（利息在后面）")
	_check(kinds.find("interest") > kinds.find("round"), "利息按进入下一回合时手里的金币算")
	_same([run.player.life, run.player.hand[-1].card, run.results], [4, pack, ["loss"]], "弱的输了：扣 1 点生命，卡包照给（手牌末尾）")
	_check(run.player.gold >= gold + 2 + 1 + 7, "财富、天赋、补偿的金币都入账")
	# 强的赢了：卡包、另给金币；平了同输了（强的没有卡包）
	run = _run(8, _rules(3, 3))
	_field(run.player, ["erlang"])
	run.foes[1].code = "soldier"
	run.pick_opponent(1)
	run.battle()
	var hand := run.player.hand.size()
	gold = run.player.gold
	out = run.settle()
	_same([_types(out.events).slice(0, 4), out.events[2].gold, run.player.life, run.player.hand.size()], [["result", "gain", "gold", "round"], 3, 3, hand + 1],
		"强的赢了：卡包、另给 3 金币，不扣生命")
	_check(run.player.gold >= gold + 3, "金币入账")
	_field(run.player, ["soldier"])
	run.foes[1].code = "soldier"
	run.pick_opponent(1)
	run.battle()
	_same(run.fight.result, "draw", "（前提）士兵打士兵是平局")
	hand = run.player.hand.size()
	out = run.settle()
	_same([_types(out.events).slice(0, 4), run.player.life, run.player.hand.size(), run.results], [["result", "life", "gold", "round"], 2, hand, ["win", "draw"]],
		"平了同输了：扣 1 点生命、给 7 金币，强的没有卡包")
	# 最后一个回合（首领）没赢：止步，不扣生命
	_field(run.player, ["tiger"])
	run.pick_opponent(0)
	run.battle()
	out = run.settle()
	_same([run.end, run.player.life, _types(out.events)], ["stop", 2, ["result", "end"]], "最后一个回合没赢是止步，不扣生命、不给东西")
	_same([run.can_pick(0), run.can_battle(), run.summary().end, run.summary().wins, run.summary().results], ["over", "over", "stop", 1, ["win", "draw", "loss"]],
		"结束之后")
	# 只剩 1 点生命没赢：出局，不给卡包、金币
	run = _run(9, _rules(4, 1))
	_field(run.player, ["tiger"])
	run.pick_opponent(0)
	run.battle()
	run.fight.result = "loss"
	out = run.settle()
	_same([run.end, run.player.life, _types(out.events)], ["out", 0, ["result", "life", "end"]], "只剩 1 点生命没赢：出局，不给卡包、金币")
	# 打赢最后一个回合：通关（首领换成打得过的）
	run = _run(10, _rules(2, 2))
	for i in 2:
		_field(run.player, ["erlang"])
		if run.final_round():
			run.foes[0].code = "soldier"
		run.pick_opponent(0)
		run.battle()
		out = run.settle()
	_same([run.end, run.results, run.summary().lineup, _types(out.events)], ["clear", ["win", "win"], [["erlang", "", [], []]], ["result", "end"]],
		"打赢最后一个回合通关，不再给卡包")


## 两种重来（平了、输了）：调整阵容回到开战那一刻（存档点不动），重来这回合回到选定对手那一刻（阵容、金币、商店、随机数、手牌里没开的卡包
## 都是那时的）；财富的金币不给；之后同样的操作刷出来、开出来的一样，可以交替用。
## 次数：两种共用这一回合的次数（retry_limit），各算一次；用完了两种都不能用，只能结算；不跟着读回去：记进存档点和存档文件，退出重进不回满；
## 进入新的回合回满。不限（简单，回合表里写 null）：一直能重来，retries_left 是 -1
func _test_redos() -> void:
	_groups += 1
	RunSave.clear()
	var rules := _rules(4, 3)
	rules.retries = 2
	var run := _run(11, rules, true)
	var state := run.player
	state.gold = 30
	_field(state, ["tiger", "mimic"])
	state.gain("star_1")
	run.pick_opponent(1)
	var picked: Variant = _json(run.to_dict())
	var saved := func() -> int: return int(JSON.parse_string(FileAccess.get_file_as_string(RunSave.path)).run.retries_used)
	var steps := func(s: RunState) -> Array:
		var seen := []
		s.refresh()
		seen.append(s.shop.duplicate())
		s.buy(0)
		s.use(s.hand.map(func(i): return i.card).find("star_1"))
		seen.append(s.card_offer().cards.duplicate())
		s.choose_card(0)
		return seen
	var first: Array = steps.call(state)
	var at_battle: Variant = _json(run.to_dict())
	_same([run.rewind().reason, run.retry().reason], ["not_fought", "not_fought"], "没开战不能重来")
	run.battle()
	var fight: Dictionary = run.fight.duplicate()
	_same([fight.result, fight.fortune > 0, run.retry_limit(), run.retries_left(), run.can_retry()], ["loss", true, 2, 2, ""], "输了（带着财富），两次都在")
	var out := run.rewind()
	_same(_types(out.events), ["rewind"], "调整阵容记一条")
	_same([_json(run.to_dict()), _json(run.snapshot), saved.call()], [_used(at_battle, 1), _used(picked, 1), 1],
		"调整阵容回到开战那一刻（财富不给）；存档点还是选定对手那一刻，只记上用掉的次数（存档文件也是）")
	_same(AdventureRun.from_dict(_json(run.snapshot), run.config).retries_used, 1, "退出重进（读存档点）不回满")
	run.battle()
	_same([run.fight.result, run.fight.fortune], [fight.result, fight.fortune], "同样的阵容再开战结果相同")
	out = run.retry()
	_same(_types(out.events), ["retry"], "重来记一条")
	_same([_json(run.to_dict()), run.before_fight, saved.call()], [_used(picked, 2), {}, 2], "重来这回合回到选定对手那一刻（两种共用次数）")
	_check(run.fight.is_empty() and run.player.hand.any(func(i): return i.card == "star_1"), "开了的卡包退回成没开的那张牌")
	_same(steps.call(run.player), first, "重来之后同样的操作，刷出来、开出来的一样")
	run.battle()
	_same([run.retries_left(), run.can_retry(), run.retry().reason, run.rewind().reason, run.can_settle()], [0, "no_retries", "no_retries", "no_retries", ""],
		"用完了两种都不能用，只能结算")
	_same(run.settle().reason, "", "结算")
	_same([run.player.turn, run.retries_used, run.retries_left(), run.snapshot.retries_used, saved.call()], [2, 0, 2, 0, 0], "进入新的回合回满")
	# 不限（简单）
	rules = _rules(4, 3)
	rules.retries = null
	run = _run(12, rules)
	_field(run.player, ["tiger"])
	run.pick_opponent(1)
	for i in 6:
		run.battle()
		_check(run.can_retry() == "" and run.retries_left() == -1, "不限：第 %d 次也能重来" % (i + 1))
		if i % 2:
			run.retry()
		else:
			run.rewind()
	_same(run.retries_used, 6, "不限的也记着用了几次")
	RunSave.clear()


## 最后一个回合只有一个首领：照强对手的目标分和抽法，看法同普通的，没有卡包和金币，打赢的钻石照强对手算（加上通关的）。
## 没赢、生命大于 1 时可以再战（不看重来的次数）：回到选定对手那一刻，扣 1 点生命、给 7 金币、重来的次数回满，存档；
## 可以一直用到只剩 1 点生命；不是最后一个回合、赢了不能再战；止步（结算）不扣生命
func _test_boss() -> void:
	_groups += 1
	RunSave.clear()
	var rules := _rules(4, 3)
	rules.share = {"weak": 1.0, "strong": 0.0}
	var run := _run(31, rules, true)
	_field(run.player, ["tiger"])
	run.pick_opponent(1)
	run.battle()
	_same([run.can_rematch(), run.rematch().reason], ["not_final", "not_final"], "不是最后一个回合不能再战")
	run.retry()
	for i in 3:
		run.debug_win()
	_same([run.player.turn, run.round_mark(4), run.final_round()], [4, "final", true], "第 4 回合是最后一个")
	var boss: Dictionary = run.foes[0]
	_same([run.foes.size(), AdventureRun.foe_kind(boss), boss.pack, boss.gold, boss.kind, boss.view], [1, "boss", "", 0, "meta", "all"],
		"最后一个回合只有一个首领，照强对手的比例抽（这里强的全是均衡的），没有卡包和金币")
	# 小对手库里 3 分附近的均衡阵容不到 FEW_FOES 套，范围放宽到 2 分那一档
	_check(absf(boss.rating - 3.0) <= 1.0 and boss.code in run.used, "首领按强对手的目标分抽：%s" % [boss])
	_same([run.can_pick(1), run.pick_opponent(0).reason], ["invalid", ""], "只能选首领")
	var life := run.player.life
	var gold := run.player.gold
	var at_pick: Dictionary = _json(run.snapshot)
	run.battle()
	run.rewind()
	run.battle()
	_same([run.fight.result, run.retries_used, run.can_rematch()], ["loss", 1, ""], "输了，生命大于 1：能再战（不看重来的次数）")
	var out := run.rematch()
	at_pick.player.life = float(life - 1)
	at_pick.player.gold = float(gold + 7)
	_same(_types(out.events), ["rematch", "life", "gold"], "再战记一条，扣生命、给金币")
	_same([run.player.life, run.player.gold, run.retries_used, run.retries_left(), run.fight, run.before_fight], [life - 1, gold + 7, 0, 4, {}, {}],
		"扣 1 点生命、给 7 金币，次数回满")
	_same([_json(run.to_dict()), _json(run.snapshot), JSON.parse_string(FileAccess.get_file_as_string(RunSave.path)).run],
		[at_pick, at_pick, at_pick], "回到选定对手那一刻（少 1 点生命、多 7 金币），存档")
	run.battle()
	run.retry()
	_same([run.player.life, run.player.gold, run.retries_used], [life - 1, gold + 7, 1], "再战之后重来，扣掉的生命、给的金币退不回去")
	run.battle()
	run.rematch()
	_same(run.player.life, 1, "再战到只剩 1 点生命")
	run.battle()
	_same([run.can_rematch(), run.rematch().reason], ["low_life", "low_life"], "只剩 1 点生命不能再战")
	var copy := AdventureRun.from_dict(_json(run.snapshot), run.config)
	copy.battle()
	copy.fight.result = "win"
	var gems: Dictionary = copy.diamonds.duplicate()
	copy.settle()
	_same([copy.end, copy.diamonds.strong - gems.strong, copy.diamonds.clear], ["clear", 1, 3], "打赢首领：通关，钻石照强对手算")
	run.persist = false  # 结束时不往进度存档里加钻石
	var settled := run.settle()
	_same([run.end, run.player.life, _types(settled.events).has("life")], ["stop", 1, false], "止步：不扣生命，这一局结束")
	RunSave.clear()


## 存档点：进入回合、选定对手各存一次（snapshot），经过 JSON 读回来接着打，结果逐项相同；开战、开卡包不存
func _test_save_points() -> void:
	_groups += 1
	var run := _run(12, _rules(4, 3))
	var round_start: Variant = _json(run.snapshot)
	_same(_json(run.to_dict()), round_start, "进入回合时存档")
	run.player.gold += 7
	_same(_json(run.snapshot), round_start, "备战的操作不存档")
	_field(run.player, ["erlang"])
	run.pick_opponent(0)
	_same(_json(run.snapshot), _json(run.to_dict()), "选定对手时存档")
	var copy := AdventureRun.from_dict(_json(run.snapshot), run.config)
	_same(_json(copy.to_dict()), _json(run.to_dict()), "读回来的和存档点一样")
	for r in [run, copy]:
		r.battle()
		r.settle()
		var bot := RunBot.new(r.player)
		while r.end == "":
			if not bot.play_round(r).ok():
				break
	_same([_json(copy.to_dict()), copy.results, copy.end], [_json(run.to_dict()), run.results, run.end], "读回来接着打到底，结果逐项相同")


## 存档文件（RunSave）：每个存档点写文件、读回来一样，开战不写；概要；正式文件坏了读备份；
## 版本比游戏新、战斗规则变了、读不了的不能继续；一局结束删掉
func _test_save_file() -> void:
	_groups += 1
	RunSave.clear()
	_same([RunSave.exists(), RunSave.check(), RunSave.load_run(), RunSave.summary()], [false, "none", null, {}], "没有存档")
	var config := RunConfig.for_adventure(13)
	var run := AdventureRun.new(config)
	run.persist = true
	run.begin()
	_same(RunSave.check(), "", "进入回合时写了存档")
	var loaded := RunSave.load_run()
	_same(_json(loaded.to_dict()), _json(run.to_dict()), "读回来的一局和进入回合时一样")
	_check(loaded.persist and loaded.config.difficulty == "easy" and loaded.config.opponents.meta.size() == config.opponents.meta.size(), "读回来的设定按难度现读")
	_field(run.player, ["erlang"])
	run.pick_opponent(0)
	var at_pick: Variant = _json(run.to_dict())
	run.player.gold += 5
	run.battle()
	run.battle()
	_same(_json(RunSave.load_run().to_dict()), at_pick, "开战不存档：读到的是选定对手那一刻")
	var info := RunSave.summary()
	_same([info.turn, info.life, info.max_life, info.life_cap, info.lineup, info.results], [1, 5, 5, 5, [["erlang", "", [], []]], []], "概要")
	# 正式文件坏了读备份（上一次写的：进入回合时，还没选对手）
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunSave.path))
	FileAccess.open(RunSave.path, FileAccess.WRITE).store_string("{\"version\": 2, \"run\": ")
	_same([RunSave.check(), RunSave.load_run().picked], ["", -1], "正式文件坏了读备份")
	var cases := [["newer", func(d): d.version = 9], ["newer", func(d): d.run.player.version = 99],
		["old", func(d): d.version = RunSave.VERSION - 1], ["old", func(d): d.run.player.version = RunState.VERSION - 1],
		["rules", func(d): d.battle_version = 0],
		["broken", func(d): d.erase("run")]]
	for c in cases:
		var data := good.duplicate(true)
		c[1].call(data)
		for suffix in ["", ".bak"]:
			FileAccess.open(RunSave.path + suffix, FileAccess.WRITE).store_string(JSON.stringify(data))
		_same([RunSave.check(), RunSave.load_run(), RunSave.summary()], [c[0], null, {}], "不能继续：" + c[0])
	RunSave.clear()
	_same([RunSave.exists(), RunSave.check()], [false, "none"], "删掉存档")
	# 一局结束删掉存档
	run = _run(14, _rules(1, 1), true)
	_field(run.player, ["tiger"])
	run.pick_opponent(0)
	run.battle()
	_check(RunSave.exists(), "打完还没结算时存档还在")
	run.settle()
	_same([run.end, RunSave.exists()], ["stop", false], "一局结束删掉存档")
	# 这一档难度的战绩（SaveData）：写存档的一局进入回合时更新最远的回合，通关时加一；不写存档的不记
	_same(SaveData.adventure_stats("test"), {"played": 0, "cleared": 0, "best": 1}, "进入第 1 回合时记下最远的回合")
	run = _run(15, _rules(2, 1), true)
	run.debug_win()
	run.debug_win()
	_same([run.end, SaveData.adventure_stats("test")], ["clear", {"played": 0, "cleared": 1, "best": 2}], "通关加一、最远到第 2 回合")
	run = _run(16, _rules(2, 1))
	run.debug_win()
	run.debug_win()
	_same(SaveData.adventure_stats("test").cleared, 1, "不写存档的一局不记")
	var before := SaveData.adventure_stats("easy")
	AdventureRun.start(17, "easy")
	_same(SaveData.adventure_stats("easy"), {"played": before.played + 1, "cleared": before.cleared, "best": maxi(before.best, 1)}, "开一局记一局")
	AdventureRun.current = null
	RunRecord.abandon()
	RunSave.clear()


## 读档的宽松规则（docs/design/save-data.md 第 2 节）：这一局里有认不得的卡、天赋、效果牌、难度时作废（old）；
## 只是数值变了的接着打：天赋的效果条数变了，计数按现在的条数补齐
func _test_lenient_load() -> void:
	_groups += 1
	var run := AdventureRun.new(RunConfig.for_adventure(21))
	run.persist = true
	run.begin()
	var bot := RunBot.new(run.player)
	while run.player.talents.is_empty():
		bot.play(run)
		if run.player.talents.is_empty():
			run.battle()
			run.settle()
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunSave.path))
	_same([RunSave.check(), AdventureRun.unknown(good.run)], ["", []], "正式数据的存档都认得")
	var cases := [
		["牌库里的卡", func(d): d.run.player.pool.counts["ghost"] = 1],
		["手牌", func(d): d.run.player.hand.append({"card": "ghost", "tags": []})],
		["对手的阵容", func(d): d.run.foes[0].code = "ghost / soldier"],
		["对手的卡包", func(d): d.run.foes[1].pack = "ghost"],
		["选了的天赋", func(d): d.run.player.talents[0].id = "ghost"],
		["天赋池", func(d): d.run.player.talent_pool.removed["ghost"] = 1],
		["难度", func(d): d.run.difficulty = "ghost"],
	]
	for c in cases:
		var data := good.duplicate(true)
		c[1].call(data)
		for suffix in ["", ".bak"]:
			FileAccess.open(RunSave.path + suffix, FileAccess.WRITE).store_string(JSON.stringify(data))
		_same([RunSave.check(), RunSave.load_run()], ["old", null], "认不得的%s：不能继续" % c[0])
	var data := good.duplicate(true)
	for key in ["counts", "fired"]:
		data.run.player.talents[0][key] = []
	FileAccess.open(RunSave.path, FileAccess.WRITE).store_string(JSON.stringify(data))
	var loaded := RunSave.load_run()
	var effects: int = TalentDB.talent(good.run.player.talents[0].id).effects.size()
	_check(loaded != null and loaded.player.talents[0].counts == range(effects).map(func(_n): return 0)
		and loaded.player.talents[0].fired.size() == effects, "天赋的效果条数变了：照读，计数补齐")
	RunSave.clear()


## 整局：正式数据，机器人用两种选对手的打法各打几局：每一步做成、张数守恒、没有凑够三张没合成的，生命和回合不越界；
## 结束时是出局、通关、止步之一
func _test_whole_runs() -> void:
	_groups += 1
	var ends := {}
	for game in 4:
		var run := AdventureRun.new(RunConfig.for_adventure(100 + game))
		var bad := []
		var bot := RunBot.new(run.player, func(label: String, out: RunState.Outcome):
			if not out.ok():
				bad.append("%s：%s" % [label, out.reason]))
		bot.pick_mode = RunBot.STRONG if game % 2 else RunBot.WEAK
		run.begin()
		while run.end == "" and not bad:
			var out := bot.play_round(run)
			if not out.ok():
				bad.append("开战：" + out.reason)
				break
			var state := run.player
			var count := failures.size()
			_conserved(state, "整局第 %d 局第 %d 回合" % [game + 1, state.turn])
			if failures.size() > count:
				return
			if not state._triple().is_empty() or state.life < 0 or state.life > state.max_life or state.turn > run.rounds():
				bad.append("第 %d 回合：生命 %d，%s" % [state.turn, state.life, state._triple()])
		_same(bad, [], "整局第 %d 局" % (game + 1))
		_check(run.end in ["out", "clear", "stop"], "整局第 %d 局怎么结束的：%s" % [game + 1, run.end])
		ends[run.end] = true
		_check(run.results.size() == run.player.turn and run.player.hand.all(func(i): return CardDB.has(i.card) or ItemDB.has(i.card)), "每个回合都有结果")
