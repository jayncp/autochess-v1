class_name load_card
## 生成卡牌实例、卡面文字。卡牌节点用 card_id / equip_id 记录自己是哪张角色和装备，卡面由 CardFace 画。

const CARD_SCENE := preload("res://scenes/components/card/card.tscn")


## 生成卡牌实例（位置在初始位置，屏幕外右下角）：只有角色、只有装备，或角色带装备
static func generate(card_id: String, equip_id: String = ""):
	var new_card = CARD_SCENE.instantiate()
	show_cards(new_card, card_id, equip_id)
	return new_card


## 给定 id 生成单张卡牌，按类型决定是角色卡还是装备卡
static func generate_single_card(id: String):
	if CardDB.card(id).type == "character":
		return generate(id)
	return generate("", id)


## 合并两张卡牌：把卡牌 2 合并到卡牌 1 上，只改卡面，不删除卡牌 2，不更新战斗属性
## 需保证一张为角色、另一张为装备，未做异常处理
static func union_two_cards(card_1, card_2):
	var card_id: String = card_1.card_id if card_1.card_id else card_2.card_id
	var equip_id: String = card_1.equip_id if card_1.equip_id else card_2.equip_id
	show_cards(card_1, card_id, equip_id)


## 按 card_id / equip_id 重新显示卡面
static func show_cards(card, card_id: String, equip_id: String):
	card.card_id = card_id
	card.equip_id = equip_id
	card.face.show_cards(card_id, equip_id)


## 搜索（图鉴、科研模式的选卡区）：卡名、种族、时机、技能和效果文字里有没有 text；text 为空时都算匹配
static func matches_search(data: Dictionary, text: String) -> bool:
	if text == "":
		return true
	var names := [CardDB.card_name(data.id)]
	for race in data.get("races", []):
		names.append(_t("race." + race))
	for slot in CardDB.TIMING_SLOTS:
		if data.get(slot) is Array:
			names.append_array(data[slot].map(func(t): return _t("timing." + t)))
	var texts := CardDB.SKILL_SLOTS.map(func(slot): return base_skill_text(data.get(slot)))
	texts.append(special_skill_text(data.get("special_skills")))
	names.append_array(texts.filter(func(t): return t != null))
	return names.any(func(n): return text in n)


## 时机的显示文字，如"战前、交战"；单个时机也可以直接传字符串，null 表示没有，"clear" 显示"空"
static func timing_name(timings):
	if timings == null:
		return null
	if timings is String:
		return _t("ui.card.clear") if timings == CardDB.CLEAR else _t("timing." + timings)
	return _t("ui.card.separator").join(timings.map(func(t): return _t("timing." + t)))


## 基础技能的显示文字，如"狂暴3、腐蚀2"
static func base_skill_text(skills):
	return _skill_text(skills, _t("ui.card.separator"))


## 特殊技能的显示文字，如"坚固4；致命"；带时机的写成"战前：唤醒"，描述型的写整句
static func special_skill_text(skills):
	return _skill_text(skills, _t("ui.card.special_separator"))


## 按 CardDB 的顺序排列；null 表示没有该栏，"clear" 显示"空"，战斗中技能被清空显示"无"
static func _skill_text(skills, separator: String):
	if skills == null:
		return null
	if skills is String:
		return _t("ui.card.clear")
	if skills.is_empty():
		return _t("ui.common.none")
	var parts := []
	for skill in CardDB.sorted_skills(skills):
		parts.append(one_skill_text(skill, skills[skill]))
	return separator.join(parts)


## 一个技能的显示文字，如"狂暴3"、"战前、入场：唤醒"；描述型的写整句（翻译模板里的 {参数名} 换成参数）。
## 按次数算的效果的 {times} 是"一""两"（times.<次数>，不写 times 是一）
static func one_skill_text(skill: String, value) -> String:
	var text: String
	if skill in CardDB.DESCRIPTIVE_SPECIALS:
		var params := {}
		for key in value if value is Dictionary else {}:
			match key:
				"skill":
					params[key] = _t("keyword." + value[key])
					# "〈技能〉值"：任意基础技能写"基础技能数值"
					params.skill_value = _t("keyword.any_value") if value[key] == CardDB.ANY else _t("ui.card.skill_value") % params[key]
				"scope", "timing", "target":
					params[key] = _t("%s.%s" % [key, value[key]])
				_:
					params[key] = value[key] if value[key] != null else ""
		if skill in CardDB.COUNTED_SPECIALS:
			params.times = _t("times.%d" % value.get("times", 1))
		text = _t("effect." + skill).format(params)
	else:
		var amount = value.get("amount") if value is Dictionary else value
		text = _t("keyword." + skill) + (str(amount) if amount != null else "")
	if value is Dictionary and value.has("timings"):
		return _t("ui.card.timed_special") % [timing_name(value.timings), text]
	return text


static func _t(key: String) -> String:
	return String(TranslationServer.translate(key))
