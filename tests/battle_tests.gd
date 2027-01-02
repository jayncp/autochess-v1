extends RefCounted
## 战斗用例（tests/cases/ 的规则用例和冒烟用例，含镜像检查、事件日志自洽）和规则的单元测试。
## 由 run_tests.gd 调用，在测试卡加进来之后。

const Harness := preload("res://tests/battle_harness.gd")

var failures: Array[String] = []


func run() -> Array[String]:
	_run_battle_cases()
	_run_unit_tests()
	return failures


## 规则用例（只用测试卡）：结果符合期望；冒烟用例（正式卡）：关卡的解要赢。都检查交换左右后对称、事件日志自洽
func _run_battle_cases() -> void:
	var test_ids := Harness.test_cards().map(func(c): return c.id)
	var cases := Harness.load_cases(Harness.CASES_PATH)
	for c in cases:
		for unit in c.p1 + c.p2:
			for id in unit:
				if id and id not in test_ids:
					failures.append("[%s] 规则用例只用测试卡，%s 是正式卡" % [c.id, id])
		_check_case(c, Harness.run(c.p1, c.p2), c.expect)
	var smoke := Harness.load_cases(Harness.SMOKE_PATH)
	for c in smoke:
		var result := Harness.run(c.p1, c.p2)
		_check_case(c, result, null)
		if c.has("expect") and result.winner != int(c.expect.winner):
			failures.append("[%s] 应该是 P%d 胜，实际 %s" % [c.id, c.expect.winner, Harness.outcome(result)])
	print("战斗用例：规则 %d 条，冒烟 %d 条" % [cases.size(), smoke.size()])


func _check_case(c: Dictionary, result: Dictionary, expect) -> void:
	if expect != null and not Harness.same(result, expect):
		failures.append("[%s] 期望 %s，实际 %s" % [c.id, expect, Harness.outcome(result)])
	var inconsistency := Harness.check_events(result)
	if inconsistency != "":
		failures.append("[%s] 事件日志不自洽：%s" % [c.id, inconsistency])
	var mirrored := Harness.run(c.p2, c.p1)
	if not Harness.same(mirrored, Harness.mirror(result)):
		failures.append("[%s] 交换左右后结果不对称：%s" % [c.id, Harness.outcome(mirrored)])


## 规则的单元测试：只测对战用例触发不到的情况；都用测试卡。单元测试的后一半（卡面文字等）在 card_text_tests.gd
func _run_unit_tests() -> void:
	# 相邻两个单位同时阵亡时都要移除（B6；现有卡牌只有交战位会阵亡，对战中触发不到，湮灭会触发）
	var sim := BattleSim.new([["t_soldier", ""], ["t_soldier", ""], ["t_soldier", ""]], [["t_pixie", ""]])
	sim.fields[1][0].strength = 0
	sim.fields[1][1].strength = -1
	sim.settle_death()
	if sim.fields[1].map(func(u): return u.uid) != ["1-2"]:
		failures.append("[unit-death-adjacent] 相邻两个阵亡单位应一起移除，实际剩余 %s" % [sim.fields[1].map(func(u): return u.uid)])
	_test_annihilate()
	_test_overlay()
	_test_bonus_sources()
	_test_event_details()


## 湮灭（目前没有卡带湮灭）：打对方全体、走伤害流程；同一时间节点先腐蚀后湮灭，所以庇护挡的是腐蚀
func _test_annihilate() -> void:
	var sim := BattleSim.new([["t_soldier", ""]], [["t_paladin", ""], ["t_soldier", ""], ["t_shield_guard", ""], ["t_soldier", ""]])
	var actor = sim.fields[1][0]
	actor.base_skills = {"corrode": 2, "annihilate": 3}
	sim.resolve_timing([actor], "on_enter")
	sim.settle_death()
	var got := {
		"strengths": sim.fields[2].map(func(u): return u.strength),
		"paladin_shelter": sim.fields[2][0].special_skills.has("shelter"),
		"beats": sim.events.filter(func(e): return e.type == "beat").map(func(e): return e.skill),
	}
	# 圣骑士 8：腐蚀 2 被庇护挡下，湮灭 3 打中 → 5；士兵 3 → 0 阵亡；盾卫 6 坚固 4 → 不掉血
	var expected := {"strengths": [5, 6], "paladin_shelter": false, "beats": ["corrode", "annihilate"]}
	if got != expected:
		failures.append("[unit-annihilate] 期望 %s，实际 %s" % [expected, got])


## 格子模型：逐格覆盖（有就覆盖，"clear" 清空，{} 和省略等价都沿用），再把两格合并
func _test_overlay() -> void:
	var vulture := CardDB.card("t_vulture")  # 秃鹫：7，交战，狂暴3、腐蚀2
	var paladin := CardDB.card("t_paladin")  # 圣骑士：入场，庇护
	var guard := CardDB.card("t_shield_guard")  # 盾卫：坚固4
	var cases := [
		[guard, CardDB.card("t_holy_shield"), "special_source", "t_holy_shield", "特殊技能来自装备"],
		[guard, CardDB.card("t_lionheart"), "special_source", "t_shield_guard", "装备没有特殊技能，来源是角色"],
		[vulture, {"skills_1": {"corrode": 15}}, "base_skills", {"corrode": 15}, "基础技能-1 覆盖"],
		[vulture, {"strength": 12, "skills_1": "clear"}, "base_skills", {}, "基础技能-1 清空（空心）"],
		[vulture, {"strength": 12, "skills_1": "clear"}, "strength", 19, "战斗力相加"],
		[vulture, {"skills_2": {"rage": 2}}, "base_skills", {"rage": 5, "corrode": 2}, "两格同名相加"],
		[vulture, {"timing_1": "clear", "timing_2": ["pre_battle"]}, "timings", ["pre_battle"], "时机-1 清空，时机-2 保留"],
		[{"strength": 1, "timing_2": ["on_enter"], "skills_2": {"rage": 1}}, {"skills_2": {"rally": 1}}, "base_skills", {"rally": 1}, "装备填 2 也是覆盖角色的 2"],
		[{"strength": 1, "timing_2": ["on_enter"]}, {"timing_1": ["pre_battle"]}, "timings", ["pre_battle", "on_enter"], "时机两格取并集"],
		[{"strength": 1, "timing_1": ["on_engage", "pre_battle"]}, {"timing_2": ["on_enter", "on_engage"]}, "timings", ["pre_battle", "on_enter", "on_engage"],
			"一格多个时机；同一个时机出现两次只算一次，按显示顺序"],
		[paladin, {"special_skills": "clear"}, "special_skills", {}, "特殊技能清空"],
		[paladin, {"special_skills": {"lethal": null}}, "special_skills", {"lethal": null}, "特殊技能整体覆盖"],
		[CardDB.card("t_clockwork_witch"), CardDB.card("t_ruyi_staff"), "base_skills", {"rage": 10, "rally": 2}, "千机魔女：从装备获得的基础技能翻倍"],
		[CardDB.card("t_clockwork_witch"), CardDB.card("t_ruyi_staff"), "strength", 35, "千机魔女：从装备获得的战斗力翻倍"],
		[CardDB.card("t_clockwork_witch"), CardDB.card("t_void_heart"), "strength", 45, "千机魔女带虚无之心：特殊技能被清空，不翻倍"],
		[CardDB.card("t_witch_3"), CardDB.card("t_ruyi_staff"), "base_skills", {"rage": 15, "rally": 2}, "千机魔女：倍数是参数，3 倍"],
		[CardDB.card("t_witch_3"), CardDB.card("t_ruyi_staff"), "strength", 45, "千机魔女：从装备获得的战斗力 3 倍"],
		[CardDB.card("t_tiger_man"), CardDB.card("t_clockwork_box"), "base_skills", {"rage": 4, "rally": 2}, "千机之匣：自身的基础技能在合并时翻倍"],
		[CardDB.card("t_tiger_man"), CardDB.card("t_clockwork_box"), "strength", 18, "千机之匣：战斗力在合并时翻倍"],
	]
	for c in cases:
		var got = CardDB.combine_data(c[0], c[1])[c[2]]
		if got != c[3]:
			failures.append("[unit-overlay] %s：期望 %s，实际 %s" % [c[4], c[3], got])
	# 卡面印的数（不翻倍）：卡面据此把翻倍的标紫
	var printed := CardDB.combine_data(CardDB.card("t_clockwork_witch"), CardDB.card("t_ruyi_staff"), true)
	if [printed.strength, printed.base_skills] != [25, {"rage": 5, "rally": 2}]:
		failures.append("[unit-overlay] 千机魔女带如意金箍棒印的是 25、狂暴5、集结2，实际 %s %s" % [printed.strength, printed.base_skills])


## 结算加成（蟾蜍）记在腐蚀伤害上，回放据此在持有者身上弹名字
func _test_bonus_sources() -> void:
	# 伤害记下发动者（后面那只蟾蜍在第 2 位，腐蚀是第 1 位发动的）
	var hits: Array = BattleSim.simulate([["t_toad", ""], ["t_toad", ""]], [["t_pixie", ""]]).events.filter(func(e): return e.type == "beat" and e.skill == "corrode")
	if hits.is_empty() or hits[0].effects[0].get("boosts") != ["1-0", "1-1"]:
		failures.append("[unit-bonus] 蟾蜍的腐蚀应记下加成来源 1-0、1-1")
	elif hits[0].effects[0].by != "1-0":
		failures.append("[unit-bonus] 腐蚀伤害的 by 应是发动者 1-0，实际 %s" % hits[0].effects[0].by)


## 回放依赖的事件细节（结果由规则用例检查）：多一次的标记、多一轮的来源、协战按位置分开、神佑给的层数、
## 拍的发动者和被动的持有者、触发者，击杀和对撞的免疫致命
func _test_event_details() -> void:
	var cases := Harness.load_cases(Harness.CASES_PATH)
	var events := func(id: String) -> Array:
		var c: Dictionary = cases.filter(func(x): return x.id == id)[0]
		return BattleSim.simulate(c.p1, c.p2).events
	var corrode: Array = events.call("rule-extra-resolve").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	var again := corrode.filter(func(f): return f.has("again")).map(func(f): return [f.kind, f.again, f.again_by])
	if again != [["damage", 1, "1-0"]]:
		failures.append("[unit-events] 多一次的那一下应标 again 1、来自 1-0，实际 %s" % [again])
	var rounds: Array = events.call("rule-extra-round-stack").filter(func(e): return e.type == "round").map(func(e): return [e.round, e.units, e.sources])
	if rounds != [[2, ["1-0"], ["1-0"]], [3, ["1-0"], ["1-1"]]]:
		failures.append("[unit-events] 熊猫大侠的两次多一轮应来自自己和金甲虎王，实际 %s" % [rounds])
	# 多两次、多两轮：和两个持有者各带来一次的写法一样，只是来源都是同一个
	var twice: Array = events.call("rule-times-resolve").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	again = twice.filter(func(f): return f.has("again")).map(func(f): return [f.again, f.again_by])
	if again != [[1, "1-0"], [2, "1-0"]]:
		failures.append("[unit-events] 多结算两次应标 again 1、2，都来自 1-0，实际 %s" % [again])
	rounds = events.call("rule-times-round").filter(func(e): return e.type == "round").map(func(e): return [e.round, e.units, e.sources])
	if rounds != [[2, ["1-0"], ["1-0"]], [3, ["1-0"], ["1-0"]]]:
		failures.append("[unit-events] 熊猫大侠（觉醒）的两轮应都来自自己，实际 %s" % [rounds])
	var assists: Array = events.call("rule-assist-order").filter(func(e): return e.type == "assist").map(func(e): return e.effects.map(func(f): return f.by))
	if assists != [["1-1"], ["1-2"], ["1-2"]]:
		failures.append("[unit-events] 协战应按位置分成两个事件（1-1、1-2，第二次交战只剩 1-2），实际 %s" % [assists])
	var grants: Array = events.call("rule-extra-round-special").filter(func(e): return e.type == "special" and e.skill == "bless").map(
		func(e): return e.effects.map(func(f): return [f.unit, f.skill, f.amount, f.value]))
	if grants != [[["1-1", "shelter", 2, 2]], [["1-1", "shelter", 2, 4]]]:
		failures.append("[unit-events] 神佑两轮应给骑士王 2、4 层庇护，实际 %s" % [grants])
	# 千机之匣：获得的基础技能数值也 ×2（圣咏者给的集结1，带千机之匣的士兵 +2）
	var gained: Array = events.call("rule-double-skills-gained").filter(func(e): return e.type == "special" and e.skill == "grant")[0].effects
	if gained.map(func(f): return [f.unit, f.amount, f.value]) != [["1-0", 1, 1], ["1-1", 2, 6]]:
		failures.append("[unit-events] 带千机之匣的士兵应获得集结 2（4 → 6），实际 %s" % [gained])
	# 美杜莎只清前两位，第 3 位的集结值还在
	var cleared: Array = events.call("rule-clear").filter(func(e): return e.type == "special" and e.skill == "clear_skills")[0].effects
	if cleared.map(func(f): return [f.unit, f.skills]) != [["2-0", ["rally"]], ["2-1", ["rage"]]]:
		failures.append("[unit-events] 美杜莎入场应清除 2-0 的集结、2-1 的狂暴，实际 %s" % [cleared])
	cleared = events.call("rule-clear-first-three").filter(func(e): return e.type == "special" and e.skill == "clear_skills")[0].effects
	if cleared.map(func(f): return f.unit) != ["2-0", "2-1", "2-2"]:
		failures.append("[unit-events] 前三位的美杜莎入场应清除 2-0 到 2-2，实际 %s" % [cleared])
	# 二郎真君：触发时的伤害记在振奋那一拍、跟在那一下振奋后面，by 是持有者，被庇护挡下；腐蚀那一拍在后面
	var beats: Array = events.call("rule-trigger-damage-order").filter(func(e): return e.type == "beat").map(
		func(e): return [e.skill, e.effects.map(func(f): return [f.kind, f.get("skill", f.get("source")), f.unit, f.get("by", ""), f.get("shelter", false)])])
	if beats != [["inspire", [["buff", "inspire", "1-0", "", false], ["damage", "on_trigger_damage", "2-0", "1-0", true]]],
			["corrode", [["damage", "corrode", "2-0", "1-0", false]]]]:
		failures.append("[unit-events] 二郎真君的伤害应跟在振奋后面、被庇护挡下，腐蚀在后，实际 %s" % [beats])
	# 尤姆卡克斯：没有基础技能的不加，财富是特殊技能也不加
	var raised: Array = events.call("rule-raise-all").filter(func(e): return e.type == "special").map(
		func(e): return e.effects.map(func(f): return [f.unit, f.skill, f.value]))
	if raised != [[["1-0", "rally", 3], ["1-0", "inspire", 4]]]:
		failures.append("[unit-events] 尤姆卡克斯应只加集结、振奋，实际 %s" % [raised])
	# 萨满：两下腐蚀都结算完才加，中间数值不变；士兵没有腐蚀，不加
	var beat: Array = events.call("rule-raise-after-trigger").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	var order := beat.map(func(f): return [f.kind, f.unit, f.get("value", f.get("amount"))])
	if order != [["damage", "2-0", 7], ["damage", "2-0", 7], ["raise", "1-0", 8], ["raise", "1-1", 7]]:
		failures.append("[unit-events] 萨满的腐蚀加成顺序不对：%s" % [order])
	# 对方结算时己方全体加：多一次的那一下带 again，来源是带镜子的单位，触发者是对方腐蚀的那一位
	var mirror: Array = events.call("rule-enemy-resolve").filter(func(e): return e.type == "beat" and e.skill == "corrode")[0].effects
	var gains := mirror.filter(func(f): return f.kind == "buff").map(func(f): return [f.holder, f.unit, f.skill, f.get("again", 0), f.trigger])
	var by_mirror := "on_enemy_resolve_gain_all"
	if gains != [["1-0", "1-0", by_mirror, 0, "2-0"], ["1-0", "1-1", by_mirror, 0, "2-0"], ["1-0", "1-0", by_mirror, 1, "2-0"],
			["1-0", "1-1", by_mirror, 1, "2-0"]]:
		failures.append("[unit-events] 镜子的加成应是每一下己方全体各一条、由对方的 2-0 触发，实际 %s" % [gains])
	# 拍的发动者：星辰法师在最后一位，支援没有对象，照样是发动者，被动由它自己触发
	var support: Dictionary = events.call("rule-resolve-gain-extra").filter(func(e): return e.type == "beat" and e.skill == "support")[0]
	var passive: Array = support.effects.map(func(f): return [f.kind, f.get("skill"), f.get("holder"), f.get("trigger")])
	if [support.actors, passive] != [["1-1"], [["buff", "on_resolve_gain", "1-1", "1-1"]]]:
		failures.append("[unit-events] 最后一位的支援应记发动者 1-1、被动由它触发，实际 %s %s" % [support.actors, passive])
	# 二郎真君（1-1）的伤害由天使（1-0）的振奋触发：持有者、触发者分开记
	var inspire: Dictionary = events.call("rule-trigger-damage").filter(func(e): return e.type == "beat" and e.skill == "inspire")[0]
	var trigger_hits: Array = inspire.effects.filter(func(f): return f.has("trigger")).map(func(f): return [f.source, f.holder, f.by, f.trigger])
	if [inspire.actors, trigger_hits] != [["1-0"], [["on_trigger_damage", "1-1", "1-1", "1-0"]]]:
		failures.append("[unit-events] 天使的振奋应记发动者 1-0，二郎真君的伤害持有者 1-1、触发者 1-0，实际 %s %s" % [inspire.actors, trigger_hits])
	# 致命：带 lethal，amount、sturdy、dealt 都是 0，战斗力不变（坚固、减半不管它）；被庇护挡下时 shelter 为真
	var clash: Dictionary = events.call("rule-lethal-sturdy").filter(func(e): return e.type == "clash")[0]
	var hit: Dictionary = clash.effects[1]
	if [clash.attacks, hit.unit, hit.by, hit.get("lethal"), hit.get("killed"), hit.amount, hit.sturdy, hit.dealt, hit.shelter, hit.strength] != \
			[[2, 9999], "2-0", "1-0", true, true, 0, 0, 0, false, 9999]:
		failures.append("[unit-events] 致命对撞应记 lethal、killed、0 点、战斗力不变，实际 %s %s" % [clash.attacks, hit])
	var blocked: Dictionary = events.call("rule-execute-shelter").filter(func(e): return e.type == "special" and e.skill == "execute")[0].effects[0]
	if [blocked.get("lethal"), blocked.get("killed"), blocked.shelter, blocked.dealt] != [true, null, true, 0]:
		failures.append("[unit-events] 被庇护挡下的致命伤害应记 lethal、shelter，没有 killed，实际 %s" % [blocked])
	# 对撞时免疫致命：食人花的致命按普通对撞算，打在纯净尊者身上的一下带 immune、不带 lethal
	var immune_clash: Dictionary = events.call("rule-immune-lethal").filter(func(e): return e.type == "clash")[0].effects[1]
	if [immune_clash.get("immune"), immune_clash.get("lethal"), immune_clash.dealt] != [true, null, 2]:
		failures.append("[unit-events] 对撞时免疫致命应带 immune、按普通对撞扣 2，实际 %s" % [immune_clash])
	# 致命伤害打在免疫致命的单位上：0 点，带 immune；战前减半的伤害带 halved
	var immune: Dictionary = events.call("rule-execute-immune").filter(func(e): return e.type == "special" and e.skill == "execute")[0].effects[0]
	if [immune.amount, immune.dealt, immune.get("immune")] != [0, 0, true]:
		failures.append("[unit-events] 致命伤害打免疫致命应是 0 点、带 immune，实际 %s" % [immune])
	var halved: Dictionary = events.call("rule-halve").filter(func(e): return e.type == "beat")[0].effects[0]
	if [halved.amount, halved.sturdy, halved.dealt, halved.get("halved")] != [10, 3, 4, true]:
		failures.append("[unit-events] 战前减半应记 10、坚固 3、实际 4、带 halved，实际 %s" % [halved])
	# 鹦鹉：copy 记下获得之后自己的基础技能
	var copied: Dictionary = events.call("rule-copy").filter(func(e): return e.type == "special" and e.skill == "copy_skills")[0].effects[0]
	if [copied.from, copied.skills] != ["2-0", {"rage": 5, "corrode": 2}]:
		failures.append("[unit-events] 鹦鹉应从 2-0 获得后是狂暴5、腐蚀2，实际 %s" % [copied])
	var copies: Array = events.call("rule-times-copy").filter(func(e): return e.type == "special" and e.skill == "copy_skills")[0].effects
	if copies.map(func(f): return [f.from, f.skills]) != [["2-0", {"rage": 8, "corrode": 4}]]:
		failures.append("[unit-events] 鹦鹉（觉醒）获得两份应只记一条、之后是狂暴8、腐蚀4，实际 %s" % [copies])
