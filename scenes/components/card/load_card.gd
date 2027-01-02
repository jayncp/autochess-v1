class_name load_card
## 生成卡牌实例、卡面文字。卡牌节点用 card_id / equip_id 记录自己是哪张角色和装备，卡面由 CardFace 画。

const CARD_SCENE := preload("res://scenes/components/card/card.tscn")


## 生成卡牌实例（位置在初始位置，屏幕外右下角）：只有角色、只有装备，或角色带装备；card_id 是效果牌的 id 时是效果牌（ItemDB）。
## tags 是加成的标签 {card: 角色的, equip: 装备的}（CardFace.show_cards）
static func generate(card_id: String, equip_id: String = "", tags := {}):
	var new_card = CARD_SCENE.instantiate()
	show_cards(new_card, card_id, equip_id, tags)
	return new_card


## 给定 id 生成单张卡牌，按类型决定是角色卡还是装备卡（效果牌和角色一样放在 card_id）
static func generate_single_card(id: String):
	if ItemDB.has(id) or CardDB.card(id).type == "character":
		return generate(id)
	return generate("", id)


## 合并两张卡牌：把卡牌 2 合并到卡牌 1 上，只改卡面，不删除卡牌 2，不更新战斗属性
## 需保证一张为角色、另一张为装备，未做异常处理
static func union_two_cards(card_1, card_2):
	var card_id: String = card_1.card_id if card_1.card_id else card_2.card_id
	var equip_id: String = card_1.equip_id if card_1.equip_id else card_2.equip_id
	show_cards(card_1, card_id, equip_id)


## 按 card_id / equip_id 和加成的标签重新显示卡面
static func show_cards(card, card_id: String, equip_id: String, tags := {}):
	card.card_id = card_id
	card.equip_id = equip_id
	card.tags = tags.duplicate(true)
	card.face.show_cards(card_id, equip_id, tags)


## 搜索（图鉴、科研模式的选卡区）：卡名、种族、时机、技能和效果文字里有没有 text；text 为空时都算匹配
static func matches_search(data: Dictionary, text: String) -> bool:
	if text == "":
		return true
	var names := [CardDB.card_name(data.id)]
	for race in data.get("races", []):
		names.append(UiLabel.translate("race." + race))
	for slot in CardDB.TIMING_SLOTS:
		if data.get(slot) is Array:
			names.append_array(data[slot].map(func(t): return UiLabel.translate("timing." + t)))
	var texts := CardDB.SKILL_SLOTS.map(func(slot): return base_skill_text(data.get(slot)))
	texts.append(special_skill_text(data.get("special_skills")))
	names.append_array(texts.filter(func(t): return t != null))
	return names.any(func(n): return text in n)


## 时机的显示文字，如"战前、交战"；单个时机也可以直接传字符串，null 表示没有，"clear" 显示"空"
static func timing_name(timings):
	if timings == null:
		return null
	if timings is String:
		return UiLabel.translate("ui.card.clear") if timings == CardDB.CLEAR else UiLabel.translate("timing." + timings)
	return UiLabel.translate("ui.card.separator").join(timings.map(func(t): return UiLabel.translate("timing." + t)))


## 基础技能的显示文字，如"狂暴3、腐蚀2"
static func base_skill_text(skills):
	return _skill_text(skills, UiLabel.translate("ui.card.separator"))


## 特殊技能的显示文字，如"坚固4；致命"；带时机的写成"战前：唤醒"，描述型的写整句
static func special_skill_text(skills):
	return _skill_text(skills, UiLabel.translate("ui.card.special_separator"))


## 按 CardDB 的顺序排列；null 表示没有该栏，"clear" 显示"空"，战斗中技能被清空显示"无"
static func _skill_text(skills, separator: String):
	if skills == null:
		return null
	if skills is String:
		return UiLabel.translate("ui.card.clear")
	if skills.is_empty():
		return UiLabel.translate("ui.common.none")
	var parts := []
	for skill in CardDB.sorted_skills(skills):
		parts.append(one_skill_text(skill, skills[skill]))
	return separator.join(parts)


## 一个技能的显示文字，如"狂暴3"、"战前、入场：唤醒"；描述型的写整句（翻译模板里的 {参数名} 换成参数）
static func one_skill_text(skill: String, value) -> String:
	var text: String
	if skill in CardDB.DESCRIPTIVE_SPECIALS:
		text = UiLabel.translate("effect." + skill).format(_effect_params(skill, value))
	else:
		var amount = value.get("amount") if value is Dictionary else value
		text = UiLabel.translate("keyword." + skill) + (str(amount) if amount != null else "")
	if value is Dictionary and value.has("timings"):
		return UiLabel.translate("ui.card.timed_special") % [timing_name(value.timings), text]
	return text


## 描述型特殊技能的模板参数。按次数算的效果的 {times} 是"一次""两轮"这样的词（times.<效果>.<次数>，不写 times 是 1）
static func _effect_params(skill: String, value) -> Dictionary:
	var params := {}
	for key in value if value is Dictionary else {}:
		match key:
			"skill":
				params[key] = UiLabel.translate("keyword." + value[key])
				# "〈技能〉值"：任意基础技能写"基础技能数值"
				params.skill_value = UiLabel.translate("keyword.any_value") if value[key] == CardDB.ANY else UiLabel.translate("ui.card.skill_value") % params[key]
			"scope", "target":
				params[key] = _range(key, value)
			"timing":
				params[key] = UiLabel.translate("%s.%s" % [key, value[key]])
			"count":
				pass  # 写在范围、对象的字里（_range）
			_:
				params[key] = value[key] if value[key] != null else ""
	if skill in CardDB.COUNTED_SPECIALS:
		params.times = _times(skill, value)
	return params


## 范围（scope）、对象（target）的字；带位数的（前 N 位、下 N 位、对方前 N 位）把 {count} 换成"一""两"这样的字
## （count.<位数>，不写 count 是 1）
static func _range(key: String, value: Dictionary) -> String:
	return UiLabel.translate("%s.%s" % [key, value[key]]).format({"count": UiLabel.translate("count.%d" % value.get("count", 1))})


static func _times(skill: String, value) -> String:
	return UiLabel.translate("times.%s.%d" % [skill, value.get("times", 1)])


## 觉醒后变了什么（细看面板，以后商店的细看也用）：给角色的 id（原卡、觉醒牌都行），返回几行文字，只写数值的变化，按卡面的顺序：
## 战斗力、基础技能、词条的数值写"支援 13 → 20""庇护 1 → 2"；描述型的写数值所在的那一小句，数值写成"旧 → 新"
## （"自身战斗力 +4 → +8""自身腐蚀多结算一次 → 两次"）；对象只写"下两位 → 下三位"；
## 多了时机的写"入场 → 入场、交战：清除对方前两位的基础技能"。没有觉醒版（装备）时是空的
static func awakening_changes(id: String) -> Array:
	var awakened := CardDB.awakened_id(id)
	if awakened == "":
		return []
	var before := CardDB.card(CardDB.base_id(id))
	var after := CardDB.card(awakened)
	var lines := []
	if before.strength != after.strength:
		lines.append(UiLabel.translate("ui.detail.change") % [UiLabel.translate("ui.detail.strength"), before.strength, after.strength])
	for slot in CardDB.SKILL_SLOTS:
		var old = before.get(slot)
		var new = after.get(slot)
		if old is Dictionary and new is Dictionary:
			for skill in CardDB.sorted_skills(new):
				if old.get(skill) != new[skill]:
					lines.append(UiLabel.translate("ui.detail.change") % [UiLabel.translate("keyword." + skill), old.get(skill), new[skill]])
	var old_specials = before.get("special_skills")
	var new_specials = after.get("special_skills")
	if old_specials is Dictionary and new_specials is Dictionary:
		for skill in CardDB.sorted_skills(new_specials):
			if old_specials.get(skill) != new_specials[skill]:
				lines.append_array(_special_changes(skill, old_specials.get(skill), new_specials[skill]))
	return lines


## 一个特殊技能觉醒后的变化（见 awakening_changes）
static func _special_changes(skill: String, old, new) -> Array:
	if not new is Dictionary:
		return [UiLabel.translate("ui.detail.change") % [UiLabel.translate("keyword." + skill), old, new]]
	var lines := []
	for key in new:
		var before = old.get(key, 1 if key in ["times", "count"] else null)
		if before == new[key]:
			continue
		if key == "amount" and skill not in CardDB.DESCRIPTIVE_SPECIALS:
			# 神佑、财富：词条加数值
			lines.append(UiLabel.translate("ui.detail.change") % [UiLabel.translate("keyword." + skill), before, new[key]])
		elif key == "timings":
			var effect: Dictionary = new.duplicate()
			effect.erase("timings")
			var timings := UiLabel.translate("ui.detail.arrow") % [timing_name(before), timing_name(new[key])]
			lines.append(UiLabel.translate("ui.card.timed_special") % [timings, one_skill_text(skill, effect)])
		elif key == "count":
			var kind := "target" if new.has("target") else "scope"
			lines.append(UiLabel.translate("ui.detail.arrow") % [_range(kind, old), _range(kind, new)])
		else:
			var template := UiLabel.translate("effect." + skill)
			var params := _effect_params(skill, new)
			if key == "times":
				params.times = UiLabel.translate("ui.detail.arrow") % [_times(skill, old), params.times]
			elif "+{amount}" in template:
				params.amount = UiLabel.translate("ui.detail.arrow") % [before, "+%s" % new[key]]
			else:
				params.amount = UiLabel.translate("ui.detail.arrow") % [before, new[key]]
			# 只留数值所在的那一小句
			var text := template.format(params)
			for clause in text.split("，"):
				if "→" in clause:
					text = clause
			lines.append(text)
	return lines
