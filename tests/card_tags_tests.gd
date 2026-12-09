extends "res://tests/talent_tests.gd"
## 加成的标签的测试（docs/plans/card-tags.md 第 10 节）：每种标签怎么作用到卡上（单独、叠加、角色和装备各带、千机之匣和千机魔女的倍数、
## 指定的技能卡上没有、时机和特殊技能合并之后再加），不带标签时和原来逐项相同；写法的校验、次数、文字；
## 战斗按标签算、和卡面的数一致；RunState 给出的标签、读档认不得的标签。
## 由 run_tests.gd 调用（在测试卡加进来之前，只用正式卡和手写的卡）。标签跟着牌走的搬动在 run_state_tests.gd 的 _test_tags_follow。

const TIGER := {"id": "x_tiger", "strength": 10, "timing_1": ["on_enter"], "skills_1": {"rage": 3, "rally": 1}}
## 装备：时机-2、基础技能-2、战斗力
const BANNER := {"id": "x_banner", "strength": 4, "timing_2": ["pre_battle"], "skills_2": {"inspire": 2}}


func run() -> Array[String]:
	_test_each_kind()
	_test_multipliers()
	_test_merged_kinds()
	_test_untagged_same()
	_test_tag_checks()
	_test_tagged_battle()
	_test_state_tags()
	print("加成的标签：%d 组" % _groups)
	return failures


static func _tag(kind: String, params := {}, source := "s") -> Dictionary:
	var tag := {"kind": kind, "source": source}
	tag.merge(params)
	return tag


func _combined(c: Dictionary, e: Dictionary, tags: Array, equip_tags := []) -> Dictionary:
	return CardTags.combine(c, e, tags, equip_tags)


## 每种标签单独、几种叠加、角色和装备各带、次数
func _test_each_kind() -> void:
	_groups += 1
	var plus5 := _tag("strength", {"amount": 5})
	_same(_combined(TIGER, {}, [plus5]).strength, 15, "战斗力 +5")
	_same(_combined(TIGER, BANNER, [plus5], [_tag("strength", {"amount": 2})]).strength, 21, "角色、装备各带：10 + 5 + 4 + 2")
	var twice := plus5.duplicate()
	twice["count"] = 2
	_same(_combined(TIGER, {}, [twice]).strength, 20, "次数乘在数值上")
	_same(_combined(TIGER, {}, [_tag("skills", {"amount": 1})]).base_skills, {"rage": 4, "rally": 2}, "每个基础技能 +1")
	_same(_combined(TIGER, {}, [_tag("skills", {"amount": 2, "skill": "rage"})]).base_skills, {"rage": 5, "rally": 1}, "指定狂暴 +2")
	_same(_combined(TIGER, {}, [_tag("skills", {"amount": 2, "skill": "corrode"})]).base_skills, {"rage": 3, "rally": 1}, "指定的技能卡上没有就不加")
	_same(_combined(TIGER, BANNER, [_tag("skills", {"amount": 1})]).base_skills, {"rage": 4, "rally": 2, "inspire": 2},
		"角色的标签只加角色自己的技能，装备的不加")
	_same(_combined(TIGER, BANNER, [], [_tag("skills", {"amount": 3})]).base_skills, {"rage": 3, "rally": 1, "inspire": 5}, "装备的标签加装备的技能")
	_same(_combined(TIGER, {"skills_2": {"rage": 2}}, [_tag("skills", {"amount": 1, "skill": "rage"})]).base_skills, {"rage": 6, "rally": 1},
		"同名的照原来的规则相加：角色的 3 + 1，装备的 2")
	_same(_combined(TIGER, {"skills_1": {"corrode": 4}}, [_tag("skills", {"amount": 1})]).base_skills, {"corrode": 4},
		"装备盖住了基础技能-1：角色的标签跟着那一格被盖掉")
	var stacked := _combined(TIGER, {}, [plus5, _tag("skills", {"amount": 1}), _tag("strength", {"amount": -3}), _tag("timing", {"timing": "on_engage"})])
	_same([stacked.strength, stacked.base_skills, stacked.timings], [12, {"rage": 4, "rally": 2}, ["on_enter", "on_engage"]], "几种叠加")
	_same(TIGER.strength, 10, "牌本身的数不改")


## 千机之匣、千机魔女的倍数：标签先加到各自的卡上再乘
func _test_multipliers() -> void:
	_groups += 1
	var box := CardDB.card("clockwork_box")
	var doubled := _combined(TIGER, box, [_tag("strength", {"amount": 5}), _tag("skills", {"amount": 1})])
	_same([doubled.strength, doubled.base_skills], [30, {"rage": 8, "rally": 4}], "千机之匣：(10 + 5) × 2，(3 + 1) × 2、(1 + 1) × 2")
	var witch := CardDB.card("clockwork_witch")
	var staff := CardDB.card("ruyi_staff")
	var tripled := _combined(witch, staff, [_tag("strength", {"amount": 5})], [_tag("strength", {"amount": 2}), _tag("skills", {"amount": 1})])
	_same([tripled.strength, tripled.base_skills], [15 + 5 + (15 + 2) * 3, {"rage": (13 + 1) * 3}], "千机魔女：装备的标签跟着乘 3，角色的不乘")
	var printed := CardTags.combine(witch, staff, [], [_tag("strength", {"amount": 2})], true)
	_same(printed.strength, 15 + 15 + 2, "印的数（printed）带标签、不乘")


## 时机、词条、唤醒：合并之后再加，装备盖不掉
func _test_merged_kinds() -> void:
	_groups += 1
	var axe := CardDB.card("berserker_axe")
	_same(_combined(TIGER, {}, [_tag("timing", {"timing": "pre_battle"})]).timings, ["pre_battle", "on_enter"], "多一个时机，按显示顺序")
	_same(_combined(TIGER, axe, [_tag("timing", {"timing": "pre_battle"})]).timings, ["pre_battle", "on_engage"],
		"装备换了时机-1（狂战斧）：角色原来的被换掉，标签给的还在")
	_same(_combined(TIGER, {}, [_tag("timing", {"timing": "on_enter"})]).timings, ["on_enter"], "已经有这个时机不重复")
	var paladin := CardDB.card("paladin")
	var shelter := _tag("keyword", {"keyword": "shelter", "amount": 1})
	_same(_combined(paladin, {}, [shelter]).special_skills, {"shelter": 2}, "庇护 1 + 1")
	_same(_combined(TIGER, {}, [shelter]).special_skills, {"shelter": 1}, "没有庇护的得到 1 层")
	_same(_combined(paladin, {"special_skills": {"lethal": null}}, [shelter]).special_skills, {"lethal": null, "shelter": 1},
		"装备的特殊技能盖掉了角色的庇护，标签给的还在")
	_same(_combined(TIGER, {}, [_tag("keyword", {"keyword": "lethal", "amount": null})]).special_skills, {"lethal": null}, "没有数值的词条")
	var awaken := _tag("awaken", {"timing": "pre_battle"})
	_same(_combined(TIGER, {}, [awaken]).special_skills, {"awaken": {"timings": ["pre_battle"]}}, "战前：唤醒")
	_same(_combined(CardDB.card("wisp"), {}, [awaken]).special_skills, {"awaken": {"timings": ["pre_battle", "on_enter"]}}, "已经有入场唤醒的，时机并在一起")
	_same(_combined(TIGER, {"special_skills": "clear"}, [awaken]).special_skills, {"awaken": {"timings": ["pre_battle"]}}, "装备清空特殊技能也盖不掉")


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
	_same(texts.map(func(t): return CardTags.text(t)), ["战斗力 +30", "战斗力 −3", "基础技能 +1", "狂暴 +2", "多一个时机：战前", "庇护 +1", "致命", "战前：唤醒"], "细看面板的文字")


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
	var data: Dictionary = _json(state.to_dict())
	_same(RunState.unknown(data, state.config.talents), [], "认得的标签")
	data.hand[0].tags.append({"kind": "grow", "source": "t9"})
	data.lineup[0].equip.tags.append({"kind": "strength"})
	_same(RunState.unknown(data, state.config.talents), ["grow", "strength"], "认不得的标签（以后版本的）算认不得")
