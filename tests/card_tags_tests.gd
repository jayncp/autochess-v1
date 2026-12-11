extends "res://tests/talent_tests.gd"
## 加成的标签的测试（docs/plans/card-tags.md 第 10 节）：每种标签怎么作用到卡上（单独、叠加、角色和装备各带、千机之匣和千机魔女的倍数、
## 指定的技能卡上没有、时机和特殊技能合并之后再加），不带标签时和原来逐项相同；写法的校验、次数、文字；
## 战斗按标签算、和卡面的数一致；RunState 给出的标签、读档认不得的标签。
## 由 run_tests.gd 调用（在测试卡加进来之前，只用正式卡和手写的卡）。标签跟着牌走的搬动在 run_state_tests.gd 的 _test_tags_follow。

const TIGER := {"id": "x_tiger", "strength": 10, "timing_1": ["on_enter"], "skills_1": {"rage": 3, "rally": 1}}
## 装备：时机-2、基础技能-2、战斗力
const BANNER := {"id": "x_banner", "strength": 4, "timing_2": ["pre_battle"], "skills_2": {"inspire": 2}}


func _init(prefix := "[card-tags] ") -> void:
	super(prefix)


func run() -> Array[String]:
	_test_each_kind()
	_test_multipliers()
	_test_merged_kinds()
	_test_untagged_same()
	_test_tag_checks()
	_test_explain()
	_test_tagged_battle()
	_test_state_tags()
	_test_team_targets()
	_test_team_needs()
	_test_permanent()
	_test_team_checks()
	_test_formal_team()
	print("加成的标签：%d 组" % _groups)
	return failures


static func _tag(kind: String, params := {}, source := "s") -> Dictionary:
	var tag := {"kind": kind, "source": source}
	tag.merge(params)
	return tag


## 每种标签单独、几种叠加、角色和装备各带、次数
func _test_each_kind() -> void:
	_groups += 1
	var plus5 := _tag("strength", {"amount": 5})
	_same(CardTags.combine(TIGER, {}, [plus5], []).strength, 15, "战斗力 +5")
	_same(CardTags.combine(TIGER, BANNER, [plus5], [_tag("strength", {"amount": 2})]).strength, 21, "角色、装备各带：10 + 5 + 4 + 2")
	var twice := plus5.duplicate()
	twice["count"] = 2
	_same(CardTags.combine(TIGER, {}, [twice], []).strength, 20, "次数乘在数值上")
	_same(CardTags.combine(TIGER, {}, [_tag("skills", {"amount": 1})], []).base_skills, {"rage": 4, "rally": 2}, "每个基础技能 +1")
	_same(CardTags.combine(TIGER, {}, [_tag("skills", {"amount": 2, "skill": "rage"})], []).base_skills, {"rage": 5, "rally": 1}, "指定狂暴 +2")
	_same(CardTags.combine(TIGER, {}, [_tag("skills", {"amount": 2, "skill": "corrode"})], []).base_skills, {"rage": 3, "rally": 1}, "指定的技能卡上没有就不加")
	_same(CardTags.combine(TIGER, BANNER, [_tag("skills", {"amount": 1})], []).base_skills, {"rage": 4, "rally": 2, "inspire": 2},
		"角色的标签只加角色自己的技能，装备的不加")
	_same(CardTags.combine(TIGER, BANNER, [], [_tag("skills", {"amount": 3})]).base_skills, {"rage": 3, "rally": 1, "inspire": 5}, "装备的标签加装备的技能")
	_same(CardTags.combine(TIGER, {"skills_2": {"rage": 2}}, [_tag("skills", {"amount": 1, "skill": "rage"})], []).base_skills, {"rage": 6, "rally": 1},
		"同名的照原来的规则相加：角色的 3 + 1，装备的 2")
	_same(CardTags.combine(TIGER, {"skills_1": {"corrode": 4}}, [_tag("skills", {"amount": 1})], []).base_skills, {"corrode": 4},
		"装备盖住了基础技能-1：角色的标签跟着那一格被盖掉")
	var stacked := CardTags.combine(TIGER, {}, [plus5, _tag("skills", {"amount": 1}), _tag("strength", {"amount": -3}), _tag("timing", {"timing": "on_engage"})], [])
	_same([stacked.strength, stacked.base_skills, stacked.timings], [12, {"rage": 4, "rally": 2}, ["on_enter", "on_engage"]], "几种叠加")
	_same(TIGER.strength, 10, "牌本身的数不改")


## 千机之匣、千机魔女的倍数：标签先加到各自的卡上再乘
func _test_multipliers() -> void:
	_groups += 1
	var box := CardDB.card("clockwork_box")
	var doubled := CardTags.combine(TIGER, box, [_tag("strength", {"amount": 5}), _tag("skills", {"amount": 1})], [])
	_same([doubled.strength, doubled.base_skills], [30, {"rage": 8, "rally": 4}], "千机之匣：(10 + 5) × 2，(3 + 1) × 2、(1 + 1) × 2")
	var witch := CardDB.card("clockwork_witch")
	var staff := CardDB.card("ruyi_staff")
	var tripled := CardTags.combine(witch, staff, [_tag("strength", {"amount": 5})], [_tag("strength", {"amount": 2}), _tag("skills", {"amount": 1})])
	_same([tripled.strength, tripled.base_skills], [15 + 5 + (15 + 2) * 3, {"rage": (13 + 1) * 3}], "千机魔女：装备的标签跟着乘 3，角色的不乘")
	var printed := CardTags.combine(witch, staff, [], [_tag("strength", {"amount": 2})], true)
	_same(printed.strength, 15 + 15 + 2, "印的数（printed）带标签、不乘")


## 时机、词条、唤醒：合并之后再加，装备盖不掉
func _test_merged_kinds() -> void:
	_groups += 1
	var axe := CardDB.card("berserker_axe")
	_same(CardTags.combine(TIGER, {}, [_tag("timing", {"timing": "pre_battle"})], []).timings, ["pre_battle", "on_enter"], "附加的时机，按显示顺序")
	_same(CardTags.combine(TIGER, axe, [_tag("timing", {"timing": "pre_battle"})], []).timings, ["pre_battle", "on_engage"],
		"装备换了时机-1（狂战斧）：角色原来的被换掉，标签给的还在")
	_same(CardTags.combine(TIGER, {}, [_tag("timing", {"timing": "on_enter"})], []).timings, ["on_enter"], "已经有这个时机不重复")
	var paladin := CardDB.card("paladin")
	var shelter := _tag("keyword", {"keyword": "shelter", "amount": 1})
	_same(CardTags.combine(paladin, {}, [shelter], []).special_skills, {"shelter": 2}, "庇护 1 + 1")
	_same(CardTags.combine(TIGER, {}, [shelter], []).special_skills, {"shelter": 1}, "没有庇护的得到 1 层")
	_same(CardTags.combine(paladin, {"special_skills": {"lethal": null}}, [shelter], []).special_skills, {"lethal": null, "shelter": 1},
		"装备的特殊技能盖掉了角色的庇护，标签给的还在")
	_same(CardTags.combine(TIGER, {}, [_tag("keyword", {"keyword": "lethal", "amount": null})], []).special_skills, {"lethal": null}, "没有数值的词条")
	var awaken := _tag("awaken", {"timing": "pre_battle"})
	_same(CardTags.combine(TIGER, {}, [awaken], []).special_skills, {"awaken": {"timings": ["pre_battle"]}}, "战前：唤醒")
	_same(CardTags.combine(CardDB.card("wisp"), {}, [awaken], []).special_skills, {"awaken": {"timings": ["pre_battle", "on_enter"]}}, "已经有入场唤醒的，时机并在一起")
	_same(CardTags.combine(TIGER, {"special_skills": "clear"}, [awaken], []).special_skills, {"awaken": {"timings": ["pre_battle"]}}, "装备清空特殊技能也盖不掉")


## 不带标签时和原来逐项相同：每张角色带每件装备（含觉醒牌）
func _test_untagged_same() -> void:
	_groups += 1
	var characters: Array = CardDB.ids("character") + CardDB.all_awakened().keys()
	var bad := []
	for c in characters:
		for e in [""] + CardDB.ids("equipment"):
			var old := CardDB.combine_data(CardDB.card(c), CardDB.card(e) if e else {})
			if CardDB.combine(c, e) != old or CardTags.combine(CardDB.card(c), CardDB.card(e) if e else {}, [], []) != old:
				bad.append("%s+%s" % [c, e])
	_same(bad, [], "不带标签时和 combine_data 逐项相同")


## 写法的校验、加一条（同一来源同样的加次数）、细看面板的文字
func _test_tag_checks() -> void:
	_groups += 1
	var good := [_tag("strength", {"amount": 5}), _tag("skills", {"amount": 1}), _tag("skills", {"amount": 2, "skill": "rage"}),
		_tag("timing", {"timing": "pre_battle"}), _tag("keyword", {"keyword": "shelter", "amount": 1}), _tag("keyword", {"keyword": "lethal", "amount": null}),
		_tag("awaken", {"timing": "pre_battle"}), {"kind": "strength", "amount": 1, "source": "t1", "count": 3}]
	_same(good.filter(func(t): return not CardTags.problems(t).is_empty()), [], "认得的写法")
	var bad := [{"kind": "grow", "source": "s"}, _tag("strength", {"amount": 0}), _tag("strength", {}), {"kind": "strength", "amount": 1},
		_tag("strength", {"amount": 1, "skill": "rage"}), _tag("skills", {"amount": 1, "skill": "lethal"}), _tag("timing", {"timing": "later"}),
		_tag("keyword", {"keyword": "shelter", "amount": null}), _tag("keyword", {"keyword": "lethal", "amount": 1}),
		_tag("keyword", {"keyword": "awaken", "amount": null}), {"kind": "strength", "amount": 1, "source": "s", "count": 0}]
	_same(bad.filter(func(t): return CardTags.problems(t).is_empty()), [], "不认得的写法")
	_check(not CardTags.known("strength") and not CardTags.known({"kind": "grow", "source": "s"}), "不是字典、不认得的种类")
	var tags := []
	CardTags.add(tags, _tag("strength", {"amount": 1}, "t1"))
	CardTags.add(tags, _tag("strength", {"amount": 1}, "t1"))
	CardTags.add(tags, _tag("strength", {"amount": 2}, "t1"))
	CardTags.add(tags, _tag("strength", {"amount": 1}, "t2"))
	_same(tags, [{"kind": "strength", "amount": 1, "source": "t1", "count": 2}, _tag("strength", {"amount": 2}, "t1"), _tag("strength", {"amount": 1}, "t2")],
		"同一来源同样的加次数，数不一样、来源不一样的另起一条")
	var texts := [{"kind": "strength", "amount": 15, "source": "s", "count": 2}, _tag("strength", {"amount": -3}), _tag("skills", {"amount": 1}),
		_tag("skills", {"amount": 2, "skill": "rage"}), _tag("timing", {"timing": "pre_battle"}), _tag("keyword", {"keyword": "shelter", "amount": 1}),
		_tag("keyword", {"keyword": "lethal", "amount": null}), _tag("awaken", {"timing": "pre_battle"})]
	_same(texts.map(func(t): return CardTags.text(t)), ["战斗力 +30", "战斗力 −3", "基础技能 +1", "狂暴 +2", "附加时机：战前", "附加：庇护1", "附加：致命",
		"附加：战前唤醒下一位"], "细看面板的文字：加到本身的写数，最后给的写“附加”")


## 细看面板的"加成"列出的原因：每个来源一行、没生效的标出来（装备换掉了那一格、已经有的时机）、附加的标出来、次数，
## 装备的标签另一组，千机之匣、千机魔女的倍数（真的乘过才列）
func _test_explain() -> void:
	_groups += 1
	var plus5 := _tag("strength", {"amount": 5}, "s1")
	var rage2 := _tag("skills", {"amount": 2, "skill": "rage"}, "s2")
	var parts := func(reasons: Array): return reasons.map(func(r): return [r.group, r.name, r.times, r.parts.map(func(p): return [p.text, p.active, p.attach])])
	_same(parts.call(CardTags.explain(TIGER, {"skills_1": {"corrode": 4}}, [plus5, rage2], [])),
		[["card", "s1", 0, [["战斗力 +5", true, false]]], ["card", "s2", 0, [["狂暴 +2", false, false]]]],
		"装备换掉了基础技能-1：加在那一格上的狂暴 +2 没生效")
	var enter := _tag("timing", {"timing": "on_enter"}, "s3")
	_same(parts.call(CardTags.explain(TIGER, CardDB.card("berserker_axe"), [enter], [_tag("strength", {"amount": 2}, "s4")])),
		[["card", "s3", 0, [["附加时机：入场", true, true]]], ["equip", "s4", 0, [["战斗力 +2", true, false]]]],
		"附加的入场：狂战斧把时机-1（入场）换成交战，附加的入场还在、生效；装备的标签另一组")
	_same(parts.call(CardTags.explain(TIGER, {}, [enter, _tag("timing", {"timing": "pre_battle"}, "s3")], [])),
		[["card", "s3", 0, [["附加时机：入场", false, true], ["附加时机：战前", true, true]]]], "已经有入场：附加的入场没生效，战前生效")
	_same(parts.call(CardTags.explain(TIGER, {}, [{"kind": "strength", "amount": 1, "source": "s5", "count": 3}], [])), [["card", "s5", 3, [["战斗力 +3", true, false]]]],
		"同一种加了几次")
	_same(parts.call(CardTags.explain(CardDB.card("tiger_man"), CardDB.card("clockwork_box"), [], [])), [["times", "千机之匣", 0, [["基础技能、战斗力 ×2", true, false]]]],
		"千机之匣的倍数")
	_same(parts.call(CardTags.explain(CardDB.card("clockwork_witch"), CardDB.card("ruyi_staff"), [plus5], [])),
		[["card", "s1", 0, [["战斗力 +5", true, false]]], ["times", "千机魔女", 0, [["装备的战斗力、基础技能 ×3", true, false]]]], "千机魔女的倍数排在最后")
	_same([CardTags.explain(CardDB.card("clockwork_witch"), {}, [], []), CardTags.explain(TIGER, BANNER, [], [])], [[], []], "没有乘过、没有标签：没有原因")
	_same(parts.call(CardTags.explain({}, BANNER, [], [rage2])), [["equip", "s2", 0, [["狂暴 +2", false, false]]]], "单独的装备：卡上没有狂暴，没生效")


## 战斗：建单位时按标签算，开战时的属性和 CardDB.combine（卡面显示的数）一致；标签能改变结果；不给标签和原来一样
func _test_tagged_battle() -> void:
	_groups += 1
	var plus := [_tag("strength", {"amount": 1})]
	var mirror := BattleSim.simulate([["tiger", "lionheart"]], [["tiger", "lionheart"]])
	var tagged := BattleSim.simulate([["tiger", "lionheart", [], []]], [["tiger", "lionheart", plus, []]])
	_same([mirror.winner, tagged.winner], [3, 2], "一样的两边平局，多 1 战斗力的赢")
	var units := [["holy_elf", "lionheart", [_tag("strength", {"amount": 5}), _tag("awaken", {"timing": "pre_battle"})], [_tag("skills", {"amount": 2})]],
		["paladin", "", [_tag("keyword", {"keyword": "shelter", "amount": 1}), _tag("timing", {"timing": "on_engage"})], []]]
	var start: Array = BattleSim.simulate(units, [["tiger", ""]]).events[0].p1
	var shown := units.map(func(u): return CardDB.combine(u[0], u[1], u[2], u[3]))
	var got := start.map(func(u): return {"strength": u.strength, "timings": u.timings, "base_skills": u.base_skills, "special_skills": u.special_skills})
	var want := shown.map(func(s): return {"strength": s.strength, "timings": s.timings, "base_skills": s.base_skills, "special_skills": s.special_skills})
	_same(got, want, "开战时的属性和卡面现算的一致")
	var plain := BattleSim.simulate([["holy_elf", "lionheart"], ["paladin", ""]], [["tiger", ""]])
	var empty := BattleSim.simulate([["holy_elf", "lionheart", [], []], ["paladin", "", [], []]], [["tiger", "", [], []]])
	_same(_json(empty), _json(plain), "空的标签和不给一样")


## RunState：一个位置上的牌现在的标签、交给战斗的阵容；读档时认不得的标签算认不得
func _test_state_tags() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var state := _state()
	var own := _tag("strength", {"amount": 5}, "t1")
	var gear := _tag("skills", {"amount": 1}, "t2")
	var tiger := _item("tiger", "lionheart")
	tiger.tags = [own]
	tiger.equip.tags = [gear]
	var sac := _item("venom_sac")
	sac.tags = [gear]
	_deal(state, [tiger, sac, _item("soldier")])
	_same([state.tags_at([H, 0]), state.tags_at([H, 1]), state.tags_at([H, 2]), state.tags_at([H, 9])],
		[{"card": [own], "equip": [gear]}, {"card": [], "equip": [gear]}, {"card": [], "equip": []}, {"card": [], "equip": []}],
		"角色、单独的装备、没有标签的、没有牌")
	state.drop([H, 0], [L, 0])
	_same(state.lineup(), [["tiger", "lionheart", [own], [gear]]], "交给战斗的阵容")
	var data: Dictionary = _json(RunStateCodec.to_dict(state))
	_same(RunStateCodec.unknown(data, state.config.talents, state.config.events), [], "认得的标签")
	data.hand[0].tags.append({"kind": "grow", "source": "t9"})
	data.lineup[0].equip.tags.append({"kind": "strength"})
	_same(RunStateCodec.unknown(data, state.config.talents, state.config.events), ["grow", "strength"], "认不得的标签（以后版本的）算认不得")


## 全队的加成：开一局，场上只放这几张（从卡位 0 起，空字符串是空着），拿到 effects 这条天赋（id 是 tt）
func _team_state(effects: Array, field: Array, hand := []) -> RunState:
	var state := _tstate({"tt": _t(effects, 2)})
	state.level = RunState.MAX_LEVEL
	for k in field.size():
		if field[k] != "":
			state.lineup_slots[k] = _item(field[k])
	for id in hand:
		state.hand.append(_item(id))
	_take(state, "tt")
	return state


## 场上各卡位的标签（只看角色的），空的卡位不列
func _field_tags(state: RunState) -> Dictionary:
	var out := {}
	for k in RunState.LINEUP_SIZE:
		if state.lineup_slots[k]:
			out[k] = state.tags_at([RunState.LINEUP, k]).card
	return out


static func _team(tag: Dictionary, extra := {}) -> Dictionary:
	return {"when": "always", "do": "team", "tag": tag}.merged(extra)


## 每种"给谁"、按数量算；换站位、上下场、合成之后马上变；手牌里的牌不算；交给战斗的阵容带着
func _test_team_targets() -> void:
	_groups += 1
	var H := RunState.HAND
	var L := RunState.LINEUP
	var plus5 := {"kind": "strength", "amount": 5, "source": "tt"}
	var state := _team_state([_team({"kind": "strength", "amount": 5})], ["tiger", "soldier"], ["tiger_man"])
	_same([_field_tags(state), state.tags_at([H, 0])], [{0: [plus5], 1: [plus5]}, {"card": [], "equip": []}], "全体：场上的都有，手牌里的没有")
	_same(state.lineup()[0], ["tiger", "", [plus5], []], "交给战斗的阵容带着全队的加成")
	_same(BattleSim.simulate(state.lineup(), []).events[0].p1[0].strength, 4 + 5, "战斗按加过的算")
	state.drop([L, 1], [H, 0])
	state.drop([H, 1], [L, 2])
	_same(_field_tags(state), {0: [plus5], 2: [plus5]}, "下场的没了，上场的马上有")
	_same(state.hand[0].tags, [], "全队的加成不存在牌上")

	state = _team_state([_team({"kind": "strength", "amount": 8}, {"to": {"bare": true}})], ["tiger", "soldier"])
	state.lineup_slots[0].equip = _item("lionheart")
	_same(_field_tags(state).values().map(func(t): return t.size()), [0, 1], "没有装备的")

	state = _team_state([_team({"kind": "strength", "amount": 15}, {"to": {"nth": 1}})], ["", "soldier", "tiger"])
	_same(_field_tags(state).values().map(func(t): return t.size()), [1, 0], "开战时的第 1 位：第 1 格空着时是第 2 格的")
	state.drop([L, 2], [L, 0])
	_same(_field_tags(state).keys().filter(func(k): return _field_tags(state)[k]), [0], "换了站位跟着变")
	state.level = 1  # 只有 2 个卡位：第 3 格的人不上场、不算
	state.lineup_slots[0] = {}
	state.lineup_slots[1] = {}
	state.lineup_slots[2] = _item("soldier")
	_same(_field_tags(state), {2: []}, "没解锁的卡位上的不算")
	state.level = RunState.MAX_LEVEL

	state = _team_state([_team({"kind": "strength", "amount": 10}, {"to": {"awakened": true}})], ["tiger", "soldier"], ["tiger", "tiger"])
	_same(_field_tags(state).values().map(func(t): return t.size()), [0, 0], "觉醒的：还没有")
	state.drop([H, 0], [L, 2])
	_same([state.lineup_slots[0].card, _field_tags(state).values().map(func(t): return t.size())], ["tiger_awakened", [1, 0]], "合成之后马上有")

	var per := [_team({"kind": "strength", "amount": 3}, {"per": {"awakened": true}})]
	state = _team_state(per, ["tiger", "soldier"])
	_same(_field_tags(state), {0: [], 1: []}, "按数量算：一名觉醒的都没有就不给")
	state.lineup_slots[2] = _item("tiger_awakened")
	state.lineup_slots[3] = _item("soldier_awakened")
	var times := {"kind": "strength", "amount": 3, "source": "tt", "count": 2}
	_same(_field_tags(state).values(), [[times], [times], [times], [times]], "每上场 1 名觉醒的，全体加一份")
	_same(CardDB.combine("tiger", "", [times]).strength, 4 + 6, "次数乘在数值上")
	state = _team_state([_team({"kind": "strength", "amount": 3}, {"per": {"star": 5}})], ["tiger", "clockwork_witch", "soldier_awakened"])
	_same(_field_tags(state)[0], [{"kind": "strength", "amount": 3, "source": "tt"}], "每上场 1 名 5★ 的（1 名是 1 份）")


## 条件：种族几档（改为）、种族里的第几位、不同的种族几个以上、都有同一个种族
func _test_team_needs() -> void:
	_groups += 1
	var rage := [_team({"kind": "skills", "skill": "rage", "amount": [2, 4]}, {"to": {"race": "beast"}, "need": {"kind": "race", "race": "beast", "at_least": [3, 5]}})]
	var state := _team_state(rage, ["tiger", "soldier", "tiger_man"])
	_same(_field_tags(state).values().map(func(t): return t.size()), [0, 0, 0], "动物不到 3 名")
	state.lineup_slots[3] = _item("minotaur")
	var two := {"kind": "skills", "skill": "rage", "amount": 2, "source": "tt"}
	_same(_field_tags(state).values(), [[two], [], [two], [two]], "3 名动物：动物的狂暴 +2，人族没有")
	_same(state.lineup().map(func(u): return CardDB.combine(u[0], u[1], u[2], u[3]).base_skills), [{"rage": 5}, {"rally": 2}, {"rage": 4, "rally": 1}, {"rage": 6}],
		"牌上有狂暴的加上去")
	state.lineup_slots[4] = _item("tiger")
	state.lineup_slots[5] = _item("tiger")
	_same(_field_tags(state)[0], [{"kind": "skills", "skill": "rage", "amount": 4, "source": "tt"}], "5 名以上改为 +4")

	var elves := ["pixie", "butterfly", "fey_tiger", "half_elf"]
	var awaken := [_team({"kind": "skills", "skill": "support", "amount": 3}, {"to": {"race": "elf"}, "need": {"kind": "race", "race": "elf", "at_least": 3}}),
		_team({"kind": "awaken", "timing": "pre_battle"}, {"to": {"race": "elf", "nth": 3}, "need": {"kind": "race", "race": "elf", "at_least": 5}})]
	state = _team_state(awaken, ["soldier"] + elves)
	var kinds := func(s: RunState): return _field_tags(s).values().map(func(t): return t.map(func(tag): return tag.kind))
	_same(kinds.call(state), [[], ["skills"], ["skills"], ["skills"], ["skills"]], "4 名精灵：只有支援 +3")
	state.lineup_slots[6] = _item("fairy")
	_same(kinds.call(state), [[], ["skills"], ["skills"], ["skills", "awaken"], ["skills"], ["skills"]], "5 名：精灵里的第 3 位多一个战前唤醒")

	var races := [_team({"kind": "strength", "amount": 8}, {"need": {"kind": "races", "at_least": 5}})]
	state = _team_state(races, ["tiger", "soldier", "pixie", "paladin"])
	_same(kinds.call(state), [[], [], [], []], "4 个种族")
	state.lineup_slots[4] = _item("toad")
	_same(kinds.call(state), [["strength"], ["strength"], ["strength"], ["strength"], ["strength"]], "5 个不同的种族：全体")

	var same := [_team({"kind": "strength", "amount": 14}, {"need": {"kind": "same_race"}})]
	state = _team_state(same, ["tiger", "tiger_man"])
	_same(kinds.call(state), [["strength"], ["strength"]], "都有动物")
	state.lineup_slots[2] = _item("soldier")
	_same(kinds.call(state), [[], [], []], "多了一个只有人族的：没有同一个种族")
	state = _team_state(same, [])
	_same(TeamBonus.tags(state), {}, "场上没有角色")


## "每回合开始时，场上的角色战斗力永久 +1"：存在牌上，次数往上加；下场了还带着；存读不丢
func _test_permanent() -> void:
	_groups += 1
	var state := _team_state([{"when": "round_start", "do": "tag", "tag": {"kind": "strength", "amount": 1}}], ["tiger", "soldier"], ["tiger_man"])
	_same(state.lineup_slots[0].tags, [], "选的那个回合不给")
	var out := state.start_round()
	_same(_values(out.events, "tag", "at"), [[RunState.LINEUP, 0], [RunState.LINEUP, 1]], "进入回合：场上的各一条")
	state.start_round()
	var twice := {"kind": "strength", "amount": 1, "source": "tt", "count": 2}
	_same([state.lineup_slots[0].tags, state.lineup_slots[1].tags, state.hand[0].tags], [[twice], [twice], []], "次数往上加，手牌里的没有")
	state.drop([RunState.LINEUP, 0], [RunState.HAND, 0])
	_same(state.hand[0].tags, [twice], "下场了还带着")
	var saved := RunStateCodec.from_dict(_json(RunStateCodec.to_dict(state)), state.config)
	_same(saved.hand[0].tags, [twice], "存读不丢")


## 写法认不认得；说明里几档的占位符
func _test_team_checks() -> void:
	_groups += 1
	var good := [_team({"kind": "strength", "amount": 5}), _team({"kind": "strength", "amount": 8}, {"to": {"bare": true}}),
		_team({"kind": "strength", "amount": 15}, {"to": {"nth": 1}}), _team({"kind": "strength", "amount": 3}, {"per": {"star": 5}}),
		_team({"kind": "skills", "skill": "rage", "amount": [2, 4]}, {"to": {"race": "beast"}, "need": {"kind": "race", "race": "beast", "at_least": [3, 5]}}),
		_team({"kind": "strength", "amount": 8}, {"need": {"kind": "races", "at_least": 5}}), _team({"kind": "strength", "amount": 14}, {"need": {"kind": "same_race"}}),
		{"when": "round_start", "do": "tag", "tag": {"kind": "strength", "amount": 1}}]
	_same(good.filter(func(e): return not TalentEngine.problems(e).is_empty()), [], "认得的写法")
	var bad := [_team({"kind": "grow", "amount": 1}), _team({"kind": "strength", "amount": 1, "source": "x"}), _team({"kind": "strength", "amount": 1}, {"to": {"race": "orc"}}),
		_team({"kind": "strength", "amount": 1}, {"to": {"nth": 0}}), _team({"kind": "strength", "amount": 1}, {"per": {"nth": 1}}),
		_team({"kind": "strength", "amount": [1, 2]}), _team({"kind": "strength", "amount": [1, 2]}, {"need": {"kind": "races", "at_least": [5]}}),
		_team({"kind": "strength", "amount": 1}, {"need": {"kind": "race", "at_least": 3}}), _team({"kind": "strength", "amount": 1}, {"need": {"kind": "races", "at_least": [5, 3]}}),
		_team({"kind": "strength", "amount": 1}, {"need": {"kind": "mood"}}), {"when": "now", "do": "team", "tag": {"kind": "strength", "amount": 1}},
		{"when": "round_start", "do": "tag", "tag": {"kind": "strength", "amount": [1, 2]}}]
	_same(bad.filter(func(e): return TalentEngine.problems(e).is_empty()), [], "不认得的写法")
	var talent := _t([_team({"kind": "skills", "skill": "rage", "amount": [2, 4]}, {"to": {"race": "beast"}, "need": {"kind": "race", "race": "beast", "at_least": [3, 5]}})])
	_same(TalentDB.fill("{0.need.at_least.0} 名以上 +{0.tag.amount.0}；{0.need.at_least.1} 名以上改为 +{0.tag.amount.1}", talent),
		["3 名以上 +2；5 名以上改为 +4", []], "说明里几档的数")


## 正式数据（天赋表 v3 第二批的 16 条）：说明里的数按数据填，和表里的一样；正式的写法在一局里算得出来
func _test_formal_team() -> void:
	_groups += 1
	var want := {
		"t139": "上场的角色战斗力各 +5", "t140": "上场的角色战斗力各 +8", "t141": "上场的角色里，没有装备的战斗力各 +8",
		"t142": "开战时位于第 1 位的角色战斗力 +15", "t143": "上场的觉醒角色战斗力各 +10",
		"t144": "每上场 1 名觉醒角色，上场的角色战斗力各 +3", "t145": "每上场 1 名 5★ 角色，上场的角色战斗力各 +3",
		"t146": "每回合开始时，上场的角色战斗力各永久 +1", "t147": "上场的角色每个基础技能数值 +1",
		"t148": "上场 3 名以上动物时，动物的狂暴值 +2；5 名以上时改为 +4", "t149": "上场 3 名以上人族时，人族的集结值 +1；5 名以上时改为 +2",
		"t150": "上场 3 名以上精灵时，精灵的支援值 +3；5 名以上时，第 3 位精灵附加：战前唤醒下一位",
		"t151": "上场 3 名以上神族时，神族的振奋值 +1；5 名以上时，神族各附加 1 层庇护",
		"t152": "上场 3 名以上自然时，自然的腐蚀值 +1；5 名以上时改为 +3",
		"t153": "上场的角色有 5 个以上不同的种族时，战斗力各 +8", "t154": "上场的角色都有同一个种族时，战斗力各 +14",
	}
	_same(want.keys().map(func(id): return TalentDB.desc(id)), want.values(), "说明（数和天赋表 v3 一样）")
	_same(want.keys().map(func(id): return [TalentDB.talent(id).draft, TalentDB.talent(id).quality]),
		[[182, 2], [183, 3], [184, 2], [185, 2], [186, 2], [187, 2], [188, 2], [191, 3], [192, 3], [196, 2], [197, 2], [198, 2], [199, 2], [200, 2], [202, 2], [203, 3]],
		"草稿编号和品质")
	# 神族、精灵各 5 名：神族都有庇护 +1；精灵里的第 3 位（精灵祭司）多一个战前唤醒
	var config := RunConfig.for_adventure(1)
	var state := RunState.new(config)
	state.start_round()
	state.level = RunState.MAX_LEVEL
	for id in ["fairy", "paladin", "holy_elf", "angel", "elf_priestess", "pixie", "butterfly"]:
		state.gain(id)
		state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, state.first_empty_slot()])
	for id in ["t150", "t151"]:
		TalentEngine.take(state, id, 1)
	var units: Array = state.lineup().map(func(u): return CardDB.combine(u[0], u[1], u[2], u[3]))
	_same(units.map(func(u): return [u.special_skills.get("shelter", 0), u.special_skills.has("awaken")]),
		[[1, false], [2, false], [2, false], [1, false], [1, true], [0, false], [0, false]], "神族都有庇护 +1；精灵里的第 3 位（精灵祭司）多一个战前唤醒")
