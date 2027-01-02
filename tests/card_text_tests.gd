extends RefCounted
## 卡牌的文字和卡面：卡面文字、觉醒牌的文字、觉醒后变了什么、战斗中的特殊技能栏、飘字加进来时的位置，还有卡牌数据的校验。
## 是单元测试的后一半（前一半是 battle_tests.gd 的规则的单元测试），由 run_tests.gd 接着调用，在测试卡加进来之后。

const Harness := preload("res://tests/battle_harness.gd")
## 卡牌数据的校验用例：合法和不合法的写法各一张卡
const CARD_CHECKS_PATH := "res://tests/cases/card_checks.json"

var failures: Array[String] = []


## root：飘字要加进场景树
func run(root: Window) -> Array[String]:
	_test_skill_text()
	_test_awakened_text()
	_test_awakening_changes()
	_test_live_specials()
	_test_card_checks()
	_test_badge_placed(root)
	return failures


## 卡面文字：带时机的特殊技能、描述型特殊技能、按结算顺序排列
func _test_skill_text() -> void:
	var cases := [
		[load_card.special_skill_text({"lethal": null, "awaken": {"timings": ["pre_battle"]}}), "战前：唤醒；致命"],
		[load_card.special_skill_text({"awaken": {"timings": ["pre_battle", "on_enter"]}}), "战前、入场：唤醒"],
		[load_card.special_skill_text({"on_trigger_gain": {"skill": "rally", "amount": 2}}), "己方角色触发集结时，自身战斗力 +2"],
		[load_card.special_skill_text({"on_resolve_bonus": {"skill": "corrode", "amount": 2}, "sturdy": 4}), "坚固4；己方角色结算腐蚀时，伤害 +2"],
		[load_card.special_skill_text({"bless": {"timings": ["on_enter"], "amount": 2}}), "入场：神佑2"],
		[load_card.special_skill_text({"immune_lethal": null, "sturdy": 2}), "坚固2；免疫致命"],
		[load_card.special_skill_text({"extra_resolve": {"scope": "self", "skill": "corrode"}}), "自身腐蚀多结算一次"],
		[load_card.special_skill_text({"extra_round": {"scope": "allies", "timing": "on_enter"}}), "己方入场多触发一轮"],
		[load_card.special_skill_text({"extra_round": {"scope": "first", "timing": "pre_battle"}}), "开战时位于己方第 1 位的角色，战前多触发一轮"],
		[load_card.special_skill_text({"grant": {"timings": ["pre_battle"], "target": "next", "skill": "lethal", "amount": null}}), "战前：下一位获得致命"],
		[load_card.special_skill_text({"grant": {"timings": ["on_enter"], "target": "allies", "skill": "rally", "amount": 1}}), "入场：己方全体获得集结1"],
		[load_card.special_skill_text({"clear_skills": {"timings": ["on_enter", "on_engage"], "target": "enemy_first", "count": 2}}), "入场、交战：清除对方前两位的基础技能"],
		[load_card.special_skill_text({"raise_skills": {"timings": ["on_enter"], "skill": "any", "amount": 2}}), "入场：己方全体的基础技能数值 +2"],
		[load_card.special_skill_text({"on_resolve_gain": {"skill": "any", "amount": 2}}), "己方角色结算基础技能时，自身战斗力 +2"],
		[load_card.special_skill_text({"on_enemy_resolve_gain_all": {"skill": "any", "amount": 1}}), "对方角色结算基础技能时，己方全体战斗力 +1"],
		[load_card.special_skill_text({"on_trigger_boost": {"skill": "rally", "amount": 2}}), "己方角色触发集结时，该角色战斗力 +2"],
		[load_card.special_skill_text({"on_trigger_raise": {"skill": "corrode", "amount": 1}}), "己方角色触发腐蚀后，己方全体的腐蚀值 +1"],
		[load_card.special_skill_text({"lethal": null, "on_trigger_gain": {"skill": "corrode", "amount": 4}}), "致命；己方角色触发腐蚀时，自身战斗力 +4"],
		[load_card.special_skill_text({"double_skills": null}), "自身的基础技能数值和开战时的战斗力翻倍"],
		[load_card.special_skill_text({"equipment_times": {"amount": 3}}), "从装备获得的战斗力和基础技能数值变为 3 倍"],
		[load_card.special_skill_text({"copy_skills": {"timings": ["pre_battle", "on_enter"]}}), "战前、入场：额外获得一份对方交战位的基础技能"],
		[load_card.special_skill_text({"gain_skill_sum": {"timings": ["on_enter"]}}), "入场：自身战斗力 + 己方全体基础技能数值之和"],
		[load_card.special_skill_text({"damage_targets": {"timings": ["on_enter"], "target": "enemy_first", "count": 2, "amount": 10}}), "入场：对方前两位各受到 10 点伤害"],
		[load_card.special_skill_text({"on_timing_gain_all": {"timing": "on_enter", "amount": 5}}), "己方角色触发入场时，己方全体战斗力 +5"],
		[load_card.special_skill_text({"lethal": null, "execute": {"timings": ["on_enter"]}}), "致命；入场：对方交战位战斗力高于自身时，对其造成致命伤害"],
		[load_card.special_skill_text({"shelter": 1, "halve_pre_battle_damage": null}), "庇护1；战前时点受到的伤害减半"],
		[load_card.special_skill_text({"halve_noncombat_damage": null}), "受到的非战斗伤害减半"],
		[load_card.special_skill_text({"extra_round": {"scope": "self_and_second", "timing": "pre_battle"}}), "自身和开战时位于己方第 2 位的角色，战前多触发一轮"],
		[load_card.special_skill_text({"extra_round": {"scope": "self_and_front", "timing": "on_engage"}}), "自身和前一位，交战多触发一轮"],
		[load_card.special_skill_text({"sturdy": 4, "grant": {"timings": ["on_engage"], "target": "self", "skill": "sturdy", "amount": 1}}), "坚固4；交战：自身获得坚固1"],
		[load_card.special_skill_text({"grant": {"timings": ["pre_battle"], "target": "next", "count": 2, "skill": "lethal", "amount": null}}), "战前：下两位获得致命"],
		[load_card.special_skill_text({"grant": {"timings": ["pre_battle"], "target": "next", "count": 3, "skill": "lethal", "amount": null}}), "战前：下三位获得致命"],
		[load_card.special_skill_text({"clear_skills": {"timings": ["on_enter"], "target": "enemy_first", "count": 3}}), "入场：清除对方前三位的基础技能"],
		[load_card.special_skill_text({"on_trigger_damage": {"skill": "inspire", "amount": 5}}), "己方角色触发振奋时，对方交战位受到 5 点伤害"],
		[load_card.special_skill_text({"on_trigger_raise": {"skill": "inspire", "amount": 1}, "on_trigger_damage": {"skill": "inspire", "amount": 5}, "sturdy": 2}),
			"坚固2；己方角色触发振奋时，对方交战位受到 5 点伤害；己方角色触发振奋后，己方全体的振奋值 +1"],
		[load_card.base_skill_text({"corrode": 1, "support": 3, "rage": 2}), "狂暴2、支援3、腐蚀1"],
		[load_card.special_skill_text({"wealth": {"timings": ["on_enter"], "amount": 2}}), "入场：财富2"],
		[load_card.special_skill_text({"shelter": 1, "sturdy": 4}), "坚固4；庇护1"],
	]
	for c in cases:
		if c[0] != c[1]:
			failures.append("[unit-skill-text] 期望 %s，实际 %s" % [c[1], c[0]])


## 觉醒牌的特殊技能文字和设计表"觉醒"页的一样：tests/cases/awakened_texts.json 由 just awaken 和设计表一起生成
func _test_awakened_text() -> void:
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/cases/awakened_texts.json"))
	if expected.keys() != CardDB.all_awakened().keys():
		failures.append("[awakened-text] awakened_texts.json 和觉醒牌对不上，重跑 just awaken")
	for id in CardDB.all_awakened():
		var text = load_card.special_skill_text(CardDB.card(id).get("special_skills"))
		if (text if text != null else "") != expected.get(id):
			failures.append("[awakened-text] %s 的卡面是「%s」，设计表是「%s」" % [id, text, expected.get(id)])


## 觉醒后变了什么（细看面板用）：只写数值的变化，原卡、觉醒牌的 id 一样；装备没有
func _test_awakening_changes() -> void:
	var cases := {
		"soldier": ["战斗力 3 → 6"],
		"snow_yak": ["战斗力 24 → 48", "狂暴 5 → 10", "庇护 1 → 2"],
		"paladin_awakened": ["战斗力 9 → 18", "庇护 1 → 2"],
		"forest_archer": ["自身腐蚀多结算一次 → 两次"],
		"spider_lily": ["下两位 → 下三位"],
		"medusa": ["入场 → 入场、交战：清除对方前两位的基础技能"],
		"erlang": ["狂暴 6 → 12", "集结 3 → 6", "振奋 2 → 4", "对方交战位受到 5 → 10 点伤害"],
		"star_mage": ["自身战斗力 +3 → +6"],
		"clockwork_witch": ["从装备获得的战斗力和基础技能数值变为 3 → 4 倍"],
		"envoy": ["神佑 1 → 2"],
		"iron_sword": [],
	}
	for id in cases:
		if load_card.awakening_changes(id) != cases[id]:
			failures.append("[awakening-changes] %s 应是 %s，实际 %s" % [id, cases[id], load_card.awakening_changes(id)])


## 战斗中的特殊技能栏：庇护被消耗还有剩余时显示新的层数（标紫），用完就移除，不显示"庇护0"
func _test_live_specials() -> void:
	var face := CardFace.new()
	face.show_cards("t_shelter_3", "")
	face.start_live(BattleSim.new([["t_shelter_3", ""]], [["t_pixie", ""]]).fields[1][0].describe())
	face.set_specials({"shelter": 1})
	var parts := face._special_parts()
	if parts.size() != 1 or parts[0][0] != "庇护1" or parts[0][2] != CardFace.CHANGED_SPECIAL:
		failures.append("[unit-live-specials] 庇护剩 1 层应显示紫色的庇护1，实际 %s" % [parts])
	face.set_specials({})
	if not face._special_parts().is_empty():
		failures.append("[unit-live-specials] 庇护用完应移除，实际 %s" % [face._special_parts()])
	face.free()
	# 基础技能和卡面印的比：带千机之匣的开局就标紫
	face = CardFace.new()
	face.show_cards("t_tiger_man", "t_clockwork_box")
	face.start_live(BattleSim.new([["t_tiger_man", "t_clockwork_box"]], [["t_pixie", ""]]).fields[1][0].describe())
	var chips := face._chips(face.live.base_skills, face._origin.base_skills)
	if chips.map(func(chip): return [chip[1], chip[3]]) != [["4", true], ["2", true]]:
		failures.append("[unit-live-specials] 带千机之匣的虎人开局应显示紫色的狂暴4、集结2，实际 %s" % [chips])
	face.free()


## 卡牌数据的校验（tests/cases/card_checks.json，和 Rust 版共用）：ok 的要通过，其余每张都要报出问题
func _test_card_checks() -> void:
	for entry in Harness.load_cases(CARD_CHECKS_PATH):
		var bad := CardDB.problems(CardDB._normalize(entry.card))
		if bad.is_empty() != entry.ok:
			failures.append("[unit-card-checks] %s：%s" % [entry.note, "应该通过，实际报 %s" % [bad] if entry.ok else "应该报错，实际通过"])


## 飘字一加进场景树就摆在跟着的卡上，不能等到下一帧的 _process（否则会在左上角闪一下）
func _test_badge_placed(root: Window) -> void:
	var card := Node2D.new()
	card.position = Vector2(600, 400)
	var badge := FloatBadge.skill("rage", 2)
	badge.card = card
	root.add_child(card)
	root.add_child(badge)
	if badge.position.distance_to(card.position) > 100:
		failures.append("[unit-badge] 飘字加进来时应在卡上（%s 附近），实际在 %s" % [card.position, badge.position])
	badge.free()
	card.free()
