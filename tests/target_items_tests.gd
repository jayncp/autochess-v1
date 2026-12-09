extends "res://tests/card_tags_tests.gd"
## 对着目标用的效果牌的测试（docs/plans/target-items.md 第 9 节）：数据认得；能用和不能用的目标（星级、种类、场上和手牌、
## 装在角色身上的装备）；复制（普通版、不带标签、凑齐三张合成）；变掉（进化、重铸：标签、觉醒、装备都在）；置换（摆出几张、
## 必须选一张、和卡包同时有时后来的先选、被置换的不能卖、不参与合成、存读）；打标签的几种和见机行事；呼朋引伴。
## 由 run_tests.gd 调用。用小经济规则和小卡池，加几种测试要用的牌（数得清）。

## 小卡池之外再加的：别的 1★ 角色（置换、重铸要有同星级的别的牌）、1★ 装备、5★ 角色、4★ 角色（3★ 进化）
const MORE := ["pixie", "angel", "wooden_sword", "ring", "erlang", "holy_elf"]
const L := RunState.LINEUP
const H := RunState.HAND
const E := RunState.EQUIP


func run() -> Array[String]:
	_test_target_data()
	_test_targets()
	_test_copy()
	_test_change()
	_test_swap()
	_test_tag_items()
	_test_kin()
	_test_growth()
	_test_each()
	_test_formal_items()
	print("对着目标用的效果牌：%d 组" % _groups)
	return failures


## 一局：场上虎人（带狮心）、老虎；手牌士兵、毒囊、觉醒的牛头人；最后给一张效果牌 item（返回它在手牌的下标）
func _use_state(item: String, seed_value := 1) -> RunState:
	var state := _state(seed_value, ECONOMY, CARDS + MORE)
	state.level = 4
	_deal(state, [_item("soldier"), _item("venom_sac"), _item("minotaur_awakened")], {0: _item("tiger_man", "lionheart"), 1: _item("tiger")})
	state.gain(item)
	return state


## 正式数据：13 种对着目标用的效果牌都认得，各自的目标和效果
func _test_target_data() -> void:
	_groups += 1
	var kinds := {}
	for id in ItemDB.all():
		var def := ItemDB.item(id)
		if def.kind == "target":
			kinds[id] = [def.target.type, def.do]
	_same(kinds, {"copier_low": ["character", "copy"], "copier_high": ["character", "copy"], "equip_copier": ["equipment", "copy"],
		"evolution": ["character", "evolve"], "swap": ["character", "swap"], "equip_reforge": ["equipment", "reroll"],
		"equip_evolution": ["equipment", "evolve"], "protein": ["character", "tags"], "skill_book": ["character", "tags"],
		"force_field": ["character", "tags"], "seize_chance": ["character", "random_timing"], "all_seeing_eye": ["character", "tags"],
		"call_friends": ["character", "kin"]}, "13 种：能对谁用、做什么")
	var bad := [{"id": "x", "kind": "target", "target": {"type": "card"}, "do": "copy"}, {"id": "x", "kind": "target", "target": {"type": "character", "star": [3, 1]}, "do": "copy"},
		{"id": "x", "kind": "target", "target": {"type": "character"}, "do": "gold"}, {"id": "x", "kind": "target", "target": {"type": "character"}, "do": "swap"},
		{"id": "x", "kind": "target", "target": {"type": "character"}, "do": "tags", "tags": [{"kind": "strength"}]}]
	_same(bad.filter(func(item): return ItemDB.problems(item).is_empty()), [], "写错的认得出来")
	_check(not TalentEngine.problems({"when": "now", "do": "copy"}).is_empty(), "天赋不能直接用对着一张牌做的效果")


## 能用的目标：星级、类型、场上和手牌、角色身上装着的装备；没有目标、给错目标
func _test_targets() -> void:
	_groups += 1
	var state := _use_state("copier_low")
	var i := state.hand.size() - 1
	state.lineup_slots[2] = _item("erlang")
	_same(state.targets(i), [[L, 0], [L, 1], [H, 0], [H, 2]], "低级复制器：场上、手牌里 1★–3★ 的角色（二郎神 5★ 不行）")
	_same([state.can_use(i), state.can_use(i, [L, 2]), state.can_use(i, [H, 1]), state.can_use(i, [L, 0, E]), state.can_use(i, [H, i])],
		["", "invalid", "invalid", "invalid", "invalid"], "给错目标：5★、装备、装着的装备、效果牌自己")
	state = _use_state("equip_copier")
	i = state.hand.size() - 1
	_same(state.targets(i), [[L, 0, E], [H, 1]], "装备复制器：角色身上装着的、手牌里单独的")
	state = _state(1, ECONOMY, CARDS + MORE)
	state.gain("equip_copier")
	_same([state.targets(0), state.can_use(0), state.use(0).reason], [[], "no_target", "no_target"], "没有能用的目标")
	_same(state.use(0, [H, 0]).reason, "invalid", "目标不对时不用")
	state = _use_state("protein")
	_same([state.can_use(state.hand.size() - 1), state.use(state.hand.size() - 1).reason], ["", "invalid"], "有能用的目标，但没给目标时不用")


## 复制：普通版、不带标签、放进手牌；凑齐三张合成觉醒；装备复制器复制装着的装备；对局记录里是 use [i, 目标]
func _test_copy() -> void:
	_groups += 1
	var state := _use_state("copier_high")
	state.lineup_slots[1].tags = [_tag("strength", {"amount": 5})]
	var recorded := []
	state.on_op = func(op, args, _events): recorded.append([op, args])
	var out := state.use(state.hand.size() - 1, [L, 1])
	_same([_types(out.events), state.hand[-1], recorded], [["use", "gain"], _item("tiger"), [["use", [3, [L, 1]]]]], "复制场上的老虎：手牌里多一张普通的、不带标签")
	_conserved(state, "复制之后")
	state.gain("copier_high")
	out = state.use(state.hand.size() - 1, [H, 2])
	_same([state.hand[-1].card, state.pool.counts.minotaur], ["minotaur", state.config.full_pool().minotaur - 4], "复制觉醒的牛头人：普通版")
	state.gain("copier_high")
	out = state.use(state.hand.size() - 1, [H, 3])
	_same([_types(out.events), state.lineup_slots[1].card], [["use", "gain", "awaken"], "tiger_awakened"], "复制手牌里的老虎，凑齐三张：合成觉醒，落在场上")
	state.gain("equip_copier")
	state.use(state.hand.size() - 1, [L, 0, E])
	_same([state.hand[-1], state.lineup_slots[0].equip.card], [_item("lionheart"), "lionheart"], "装备复制器：装着的狮心多一件")
	_conserved(state, "复制装备之后")


## 进化、重铸：原地换掉，标签、觉醒、装备都在；装着的装备换掉、角色不变；5★、没有同星级的别的牌不能用
func _test_change() -> void:
	_groups += 1
	var state := _use_state("evolution")
	var tag := _tag("strength", {"amount": 5})
	state.lineup_slots[0].tags = [tag]
	var out := state.use(state.hand.size() - 1, [L, 0])
	_same([_types(out.events), state.lineup_slots[0].card, state.lineup_slots[0].tags, state.lineup_slots[0].equip.card],
		[["use", "replace"], "minotaur", [tag], "lionheart"], "虎人（2★）进化成牛头人（3★）：标签、装备都在")
	state.gain("evolution")
	state.use(state.hand.size() - 1, [H, 2])
	_check(CardDB.is_awakened(state.hand[2].card) and CardDB.card(state.hand[2].card).star == 4, "觉醒的 3★ 进化成觉醒的 4★：%s" % state.hand[2].card)
	_conserved(state, "进化之后")
	state.gain("evolution")
	state.lineup_slots[2] = _item("erlang")
	state.pool.take("erlang")
	_same(state.can_use(state.hand.size() - 1, [L, 2]), "invalid", "5★ 不能进化")
	state.gain("equip_evolution")
	state.use(state.hand.size() - 1, [L, 0, E])
	_same([state.lineup_slots[0].card, CardDB.card(state.lineup_slots[0].equip.card).star], ["minotaur", 2], "装着的狮心（1★）进化成 2★ 装备，角色不变")
	state.gain("equip_reforge")
	var i := state.hand.size() - 1
	_same(state.can_use(i, [H, 1]), "invalid", "毒囊：卡池里没有别的 2★ 装备，不能重铸")
	state.pool.put(state.lineup_slots[0].equip.card)
	state.lineup_slots[0].equip = _item("lionheart")
	state.pool.take("lionheart")
	state.use(i, [L, 0, E])
	var gear: String = state.lineup_slots[0].equip.card
	_check(gear in ["wooden_sword", "ring"], "狮心重铸成别的 1★ 装备：%s" % gear)
	_conserved(state, "重铸之后")


## 置换：摆出同星级的别的角色（觉醒的摆觉醒版），选一张原地换掉；被置换的标着、不能卖、不参与合成；已经有一个没选完时不能再用；
## 和卡包同时有时后来的先选；存读之后接着选一样
func _test_swap() -> void:
	_groups += 1
	var state := _use_state("swap")
	var tag := _tag("strength", {"amount": 5})
	state.lineup_slots[1].tags = [tag]
	state.gain("swap")
	var out := state.use(state.hand.size() - 2, [L, 1])
	var offer := state.card_offer()
	_same([_types(out.events), offer.kind, offer.cards.size(), offer.cards.all(func(c): return c in ["soldier", "pixie", "angel"])],
		[["use", "offer"], "swap", 3, true], "老虎（1★）：摆出 3 张别的 1★ 角色")
	_same([state.can_sell([L, 1]), state.can_use(state.hand.size() - 1, [L, 1]), state.waiting()], ["pending_cards", "pending_cards", "pending_cards"],
		"被置换的不能卖，没选完不能再置换，不能选对手")
	state.gain("tiger")
	state.gain("tiger")
	_same(state.lineup_slots[1].card, "tiger", "被置换的不参与合成")
	state.gain("star_1")
	state.use(state.hand.size() - 1)
	_same([state.card_offer().kind, state.pending_cards.size()], ["pack", 2], "再开一个卡包：盖在置换上面")
	state.choose_card(0)
	var saved := RunState.from_dict(_json(state.to_dict()), state.config)
	var chosen: String = state.card_offer().cards[1]
	out = state.choose_card(1)
	_same([_types(out.events).slice(0, 2), CardDB.base_id(state.lineup_slots[1].card), state.lineup_slots[1].tags, state.lineup_slots[1].has(RunState.SWAPPING)],
		[["choose", "replace"], chosen, [tag], false], "选了第 2 张：原地换掉，标签留着，标记去掉")
	saved.choose_card(1)
	_same(_json(saved.to_dict()), _json(state.to_dict()), "存读之后接着选一样")
	_conserved(state, "置换之后")
	state = _use_state("swap")
	state.lineup_slots[1] = _item("tiger_awakened")
	state.pool.take("tiger", 2)
	state.use(state.hand.size() - 1, [L, 1])
	_check(state.card_offer().cards.all(func(c): return CardDB.is_awakened(c)), "觉醒的：摆觉醒版")
	state.choose_card(0)
	_check(CardDB.is_awakened(state.lineup_slots[1].card), "换完还是觉醒的")
	_conserved(state, "觉醒的置换之后")


## 打标签：蛋白粉、技能书加到本身（来源是效果牌，用两次加次数）；防御力场、全知之眼附加；见机行事附加一个自己没有的时机，
## 按角色自己的卡和身上的标签算、不看装备，三个都有的不能用
func _test_tag_items() -> void:
	_groups += 1
	var state := _use_state("protein")
	state.gain("protein")
	state.use(state.hand.size() - 1, [L, 1])
	state.use(state.hand.size() - 1, [L, 1])
	_same(state.lineup_slots[1].tags, [{"kind": "strength", "amount": 15, "source": "protein", "count": 2}], "蛋白粉两次：战斗力 +15 × 2，来源是蛋白粉")
	_same(CardDB.combine("tiger", "", state.lineup_slots[1].tags).strength, 4 + 30, "战斗力 4 + 30")
	for id in ["skill_book", "force_field", "all_seeing_eye"]:
		state.gain(id)
		state.use(state.hand.size() - 1, [H, 0])
	var soldier := CardDB.combine("soldier", "", state.hand[0].tags)
	_same([soldier.base_skills, soldier.special_skills, soldier.timings], [{"rally": 4}, {"shelter": 1}, CardDB.TIMINGS], "技能书、防御力场、全知之眼")
	state.gain("seize_chance")
	_same(state.can_use(state.hand.size() - 1, [H, 0]), "invalid", "三个时机都有的不能用见机行事")
	var picked := []
	for seed_value in 12:
		state = _use_state("seize_chance", seed_value)
		state.lineup_slots[0].equip = _item("berserker_axe")
		state.use(state.hand.size() - 1, [L, 0])
		picked.append(state.lineup_slots[0].tags[0].timing)
	_same([picked.has("on_engage"), picked.has("pre_battle") and picked.has("on_enter")], [false, true],
		"见机行事：虎人自己有交战，附加的是战前或入场（狂战斧的交战不看）")


## 呼朋引伴：获得 4 张和它有共同种族的随机角色，星级按现在等级的商店概率
func _test_kin() -> void:
	_groups += 1
	var state := _use_state("call_friends")
	state.level = 1
	var out := state.use(state.hand.size() - 1, [L, 0])
	var given: Array = out.events.filter(func(e): return e.type == "gain").map(func(e): return e.card)
	_same([given.size(), given.all(func(c): return CardDB.card(c).races.any(func(r): return r in ["beast", "human"]))], [4, true],
		"虎人（动物、人族）：4 张动物或人族")
	_check(given.all(func(c): return state.shop_odds()[CardDB.card(c).star - 1] > 0), "星级都是 1 级的商店刷得出来的：%s" % [given])
	_conserved(state, "呼朋引伴之后")


## 小经济规则、小卡池加 MORE，拿到 effects 这条天赋（id 是 tt）之前先摆好：场上 field、手牌 hand（[角色, 装备]）
func _talent_state(effects: Array, field: Array, hand := []) -> RunState:
	var config := RunConfig.new(1, ECONOMY.duplicate(true), CARDS + MORE)
	config.talents = {"tt": _t(effects, 2)}
	config.talent_order = [1, 2, 3]
	var state := RunState.new(config)
	state.start_round()
	state.level = RunState.MAX_LEVEL
	var units := {}
	for k in field.size():
		units[k] = _item(field[k][0], field[k][1])
	_deal(state, hand.map(func(h): return _item(h[0], h[1])), units)
	_take(state, "tt")
	return state


## 成长装备：衍生卡（不进牌库），天赋给的时候带着成长；每回合开始时长一次（在手牌、装在角色身上、换人带都长）；
## 卡面的战斗力是长了的；细看面板里从 0 开始也算生效；存读不丢；卖掉不回牌库
func _test_growth() -> void:
	_groups += 1
	var grow := {"kind": "grow", "amount": 4, "total": 0}
	var state := _talent_state([{"when": "now", "do": "card", "card": "growth_gear", "tags": [grow]}], [["tiger", ""], ["soldier", ""]])
	var gear: Dictionary = state.hand[-1]
	_same([gear.card, gear.tags, state.pool.counts.has("growth_gear")], ["growth_gear", [{"kind": "grow", "amount": 4, "total": 0, "source": "tt"}], false],
		"拿到成长装备：带着成长（来源是这条天赋），不进牌库")
	_same(CardTags.explain({}, CardDB.card("growth_gear"), [], gear.tags)[0].parts.map(func(p): return [p.text, p.active]), [["成长：每回合 +4，现在 +0", true]],
		"细看面板：从 0 开始也算生效")
	var out := state.start_round()
	_same([_values(out.events, "grow", "at"), gear.tags[0].total], [[[RunState.HAND, 0]], 4], "回合开始时在手牌里长一次")
	state.drop([RunState.HAND, 0], [RunState.LINEUP, 0])
	state.start_round()
	_same([state.lineup_slots[0].equip.tags[0].total, CardDB.combine("tiger", "growth_gear", [], state.lineup_slots[0].equip.tags).strength], [8, 4 + 8],
		"装在角色身上照样长；战斗力是长了的")
	state.unequip(0)
	state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, 1])
	state.start_round()
	_same(state.lineup_slots[1].equip.tags[0].total, 12, "换人带接着长")
	var saved := RunState.from_dict(_json(state.to_dict()), state.config)
	_same(saved.lineup_slots[1].equip, state.lineup_slots[1].equip, "存读不丢")
	var gold := state.gold
	state.unequip(1)
	state.sell([RunState.HAND, state.hand.size() - 1])
	_same([state.gold - gold, state.pool.counts.has("growth_gear")], [state.sell_price("growth_gear"), false], "卖掉得金币，不回牌库")
	_conserved(state, "成长装备之后")


## 全场进化（选天赋那一刻场上的角色各进化一次，5★ 不变；没解锁的卡位不算）；手里的牌每回合变（手牌里的角色和单独的装备各变成同星级的
## 另一张，效果牌和角色身上装着的不变，卡池里没有别的同星级的不变）
func _test_each() -> void:
	_groups += 1
	var state := _talent_state([{"when": "now", "do": "each", "zone": "lineup", "act": {"do": "evolve"}}],
		[["tiger", ""], ["tiger_man", "lionheart"], ["erlang", ""]])
	_same(state.lineup_slots.slice(0, 3).map(func(u): return [CardDB.card(u.card).star, RunState.equip_id(u)]), [[2, ""], [3, "lionheart"], [5, ""]],
		"场上的各高 1 星，装备留着，5★ 不变")
	_conserved(state, "全场进化之后")
	state = _talent_state([{"when": "round_start", "do": "each", "zone": "hand", "act": {"do": "reroll"}}], [],
		[["tiger", ""], ["venom_sac", ""], ["tiger_man", "lionheart"], ["soldier", ""]])
	state.gain("protein")
	var before: Array = state.hand.map(func(i): return [i.card, RunState.equip_id(i)])
	state.start_round()
	var after: Array = state.hand.map(func(i): return [i.card, RunState.equip_id(i)])
	_same([after[1], after[2], after[4]], [before[1], before[2], before[4]], "毒囊、虎人（卡池里没有别的同星级的）、身上的狮心、效果牌不变")
	_check(after[0][0] in ["soldier", "pixie", "angel"] and after[3][0] in ["tiger", "pixie", "angel"], "老虎、士兵各变成别的 1★ 角色：%s" % [after])
	_conserved(state, "手里的牌变了之后")


## 正式数据（天赋表 v3 第二批的 24 条）：说明里的数按数据填，和表里的一样；草稿编号和品质
func _test_formal_items() -> void:
	_groups += 1
	var drafts := {"t155": [154, 1], "t156": [155, 2], "t157": [156, 3], "t158": [157, 3], "t159": [158, 2], "t160": [159, 3], "t161": [162, 1],
		"t162": [163, 2], "t163": [164, 1], "t164": [165, 3], "t165": [167, 2], "t166": [168, 2], "t167": [169, 1], "t168": [170, 3],
		"t169": [171, 3], "t170": [172, 3], "t171": [173, 2], "t172": [174, 3], "t173": [175, 1], "t174": [176, 1], "t175": [177, 1],
		"t176": [178, 1], "t177": [179, 2], "t178": [211, 1]}
	_same(drafts.keys().map(func(id): return [TalentDB.talent(id).draft, TalentDB.talent(id).quality]), drafts.values(), "草稿编号和品质")
	var some := {
		"t157": "获得 1 张高级复制器（对角色使用，获得一张它的普通版）；3 个回合后再获得 1 张",
		"t158": "获得 1 张高级复制器；第 7、11、15 回合开始时各再获得 1 张低级复制器（对 1★–3★ 角色使用，获得一张它的普通版）",
		"t168": "获得 3 张蛋白粉（对角色使用，战斗力永久 +15）",
		"t169": "获得 1 件成长装备：每回合开始时它的战斗力永久 +4（从 0 开始，带不带在角色身上都长）",
		"t170": "获得 1 件成长装备：战斗力 12，每回合开始时永久 +4（带不带在角色身上都长）",
		"t174": "获得 3 张装备重铸（对装备使用，变成同星级的另一件随机装备）",
		"t178": "获得 4 金币；每回合开始时，手牌里的角色、单独的装备各变成同星级的另一张随机牌（觉醒保留）",
	}
	_same(some.keys().map(func(id): return TalentDB.desc(id)), some.values(), "说明（数和天赋表 v3 一样）")
	var items := {}
	for id in drafts:
		for e in TalentDB.talent(id).effects:
			if e.do == "card" and ItemDB.has(e.card):
				items[e.card] = true
	_same(items.size(), 13, "13 种对着目标用的效果牌都有天赋给")
