extends "res://tests/page_harness.gd"
## 截图（capture.gd 调用）：卡牌一览（cards_*，缩放 1，和样稿 cards.html 的几页对应）：星级、构筑阶段、3★–5★、角色加装备和战斗中、
## 多种族和紧凑卡、未知的牌、觉醒牌、加成的标签，对着目标用的效果牌、成长装备，皮肤（cards_skins*：每张和原版并排）。
## 演示用的卡（测试角色、测试装备）只在截图时加入。


func run(_manager: Node) -> void:
	var names := Translation.new()
	names.locale = "zh_CN"
	names.add_message("card.demo_hero", "测试角色")
	names.add_message("card.demo_gear", "测试装备")
	TranslationServer.add_translation(names)
	CardDB.add_cards([
		{"id": "demo_hero", "no": 0, "type": "character", "star": 3, "races": ["beast", "human", "divine"], "strength": 9,
			"timing_1": ["pre_battle", "on_enter"], "skills_1": {"rage": 2, "rally": 1, "inspire": 1, "corrode": 3}},
		{"id": "demo_gear", "no": 0, "type": "equipment", "star": 3, "strength": 3,
			"timing_2": ["pre_battle", "on_enter", "on_engage"], "skills_2": {"support": 3, "annihilate": 2}, "special_skills": {"sturdy": 2}},
	])
	var tiers := []
	var equipment_tiers := []
	for star in range(1, 6):
		tiers.append({"card": "paladin", "star": star, "caption": "%d★ 角色" % star})
		equipment_tiers.append({"equip": "holy_shield", "star": star, "caption": "%d★ 装备" % star})
	await _card_page("cards_tiers", [["星级：边框材质 + 法阵纹路", tiers], ["装备：底色随星级", equipment_tiers]])

	var characters := ["tiger", "tiger_man", "toad", "wisp", "half_elf", "maneater"].map(func(id): return {"card": id})
	var equipment := ["iron_sword", "holy_shield", "war_banner", "holy_water", "necklace", "hollow"].map(func(id): return {"equip": id})
	await _card_page("cards_build", [["构筑阶段", characters], ["装备卡", equipment]])

	var high := [{"card": "parrot"}, {"card": "shaman"}, {"card": "yao_bikuni"}, {"card": "hydra"},
		{"card": "clockwork_witch", "equip": "ruyi_staff", "caption": "千机魔女：装备 3 倍"}, {"card": "tiger_man", "equip": "clockwork_box", "caption": "千机之匣：全部翻倍"}]
	var high_equipment := ["golden_serpent_head", "sludge_bolt", "golden_chainmail", "parrot_puppet", "petrifying_eye", "clockwork_box"].map(func(id): return {"equip": id})
	await _card_page("cards_high", [["3★–5★ 角色：长句、多个时机、多个特殊技能", high], ["3★–5★ 装备", high_equipment]])

	var pairs := [["tiger_man", "war_banner"], ["porcupine", "holy_shield"], ["fairy", "holy_water"], ["soldier", "necklace"], ["maneater", "hollow"], ["demo_hero", "demo_gear"]]
	var combined := pairs.map(func(pair): return {"card": pair[0], "equip": pair[1]})
	var live := [
		{"card": "tiger_man", "equip": "war_banner", "live": {"firing": "on_engage", "strength": 13, "base_skills": {"rally": 4}}, "caption": "交战发动；改变的数值为紫色"},
		{"card": "porcupine", "equip": "holy_shield", "live": {"specials": {}, "strength": 6}, "caption": "庇护用完"},
		{"card": "fairy", "equip": "holy_water", "live": {"firing": "pre_battle"}, "caption": "战前发动"},
		{"card": "toad", "live": {"firing": "on_enter"}, "caption": "入场发动"},
		{"card": "soldier", "equip": "necklace", "live": {}, "caption": "未发动"},
		{"card": "demo_hero", "equip": "demo_gear", "live": {"firing": "on_enter", "strength": 15}, "caption": "多词条自动缩字"},
	]
	await _card_page("cards_combo", [["角色 + 装备", combined], ["战斗实时状态", live]])

	var races := [[["beast"], 2], [["beast", "human"], 2], [["beast", "human", "divine"], 3], [["beast", "human", "elf", "nature"], 4]]
	var multi := races.map(func(r): return {"card": "tiger_man", "races": r[0], "star": r[1], "caption": "%d 种族" % r[0].size()})
	var compact := [
		{"card": "tiger_man", "equip": "war_banner", "compact": true},
		{"card": "porcupine", "equip": "holy_shield", "compact": true},
		{"card": "fairy", "equip": "holy_water", "compact": true, "live": {"firing": "pre_battle"}, "caption": "紧凑卡 + 实时状态"},
		{"card": "toad", "compact": true},
		{"card": "clockwork_witch", "equip": "ruyi_staff", "compact": true, "caption": "千机魔女：装备 3 倍"},
		{"card": "demo_hero", "equip": "demo_gear", "compact": true},
	]
	await _card_page("cards_compact", [["多种族背景", multi], ["紧凑卡", compact]])

	# 未知的牌（冒险模式查看对手时的信息遮挡）：各种大小，和"角色已知、装备未知"
	var U := CardFace.UNKNOWN
	var unknown_full := [{"card": U, "caption": "未知的角色"}, {"card": U, "equip": U, "caption": "角色、装备都未知"}, {"equip": U, "caption": "未知的装备"},
		{"card": "soldier", "equip": U, "caption": "角色已知、装备未知"}, {"card": "tiger_man", "equip": U, "caption": "2★ 角色、装备未知"}]
	unknown_full = unknown_full.map(func(spec): return spec.merged({"scale": 0.8}))
	var unknown_small := [{"card": U, "compact": true, "scale": 0.8, "caption": "紧凑卡"}, {"card": "soldier", "equip": U, "compact": true, "scale": 0.8},
		{"equip": U, "compact": true, "scale": 0.8},
		{"card": U, "scale": 0.6, "caption": "0.6 倍"}, {"card": "soldier", "equip": U, "scale": 0.6}, {"card": U, "scale": 0.3, "caption": "0.3 倍"}, {"card": "soldier", "equip": U, "scale": 0.3}]
	var portraits := [{"portrait": [U, ""], "caption": "未知"}, {"portrait": [U, U], "caption": "角色、装备都未知"},
		{"portrait": ["soldier", U], "caption": "装备未知"}, {"portrait": ["tiger_man", "war_banner"], "caption": "都已知（对照）"}]
	await _card_page("cards_unknown", [["未知的牌：完整卡（0.8 倍）", unknown_full], ["紧凑卡（0.8 倍）、更小", unknown_small], ["关卡里的头像", portraits]])
	CardDB.all().erase("demo_hero")
	CardDB.all().erase("demo_gear")
	TranslationServer.remove_translation(names)
	var awakened := awakened_rows()
	await _card_page("cards_awakened", awakened.slice(0, 3))
	await _card_page("cards_awakened_more", awakened.slice(3))
	await _card_page("cards_bonus", bonus_rows())
	# 卡包、对着目标用的效果牌、成长装备的卡面
	var packs := ItemDB.all().keys().filter(func(id): return ItemDB.item(id).kind == "pack").map(func(id): return {"card": id, "scale": 0.5})
	await _card_page("cards_packs", [["卡包", packs.slice(0, 9)], ["", packs.slice(9)]])
	var faces := ItemDB.all().keys().filter(func(id): return ItemDB.item(id).kind == "target").map(func(id): return {"card": id, "scale": 0.55})
	await _card_page("cards_items", [["对着目标用的效果牌", faces.slice(0, 7)], ["", faces.slice(7)]])
	var gears := [{"equip": "growth_gear_1"}, {"equip": "growth_gear_2"}, {"card": "holy_lion", "caption": "圣狮"},
		{"card": "holy_lion", "equip": "growth_gear_2", "caption": "圣狮带成长装备 II：特殊技能被盖掉"}]
	await _card_page("cards_growth", [["成长装备（衍生卡，没有卡图时显示图标）", gears]])
	await _card_page("cards_skins", skin_rows(["ink", "uniform"]))
	await _card_page("cards_skins_girl", skin_rows(["girl"]))


## 皮肤（cards_skins*）：这几个系列的每张皮肤和原版并排；国风墨韵另有觉醒牌、紧凑卡
static func skin_rows(series: Array) -> Array:
	var ids := SkinDB.all().keys().filter(func(id): return SkinDB.skin(id).series in series)
	var skin := func(id: String, extra := {}) -> Dictionary:
		return {"card": SkinDB.skin(id).card, "skin": id, "scale": 0.75, "caption": SkinDB.full_name(id)}.merged(extra)
	var original := func(id: String) -> Dictionary:
		return {"card": SkinDB.skin(id).card, "skin": "", "scale": 0.75, "caption": "原版"}
	if "girl" in series:
		return [["娘化（普通）", ids.map(func(id): return skin.call(id))], ["原版", ids.map(original)]]
	var ink := ids.filter(func(id): return SkinDB.skin(id).series == "ink")
	var pairs := []
	for id in ink:
		pairs.append_array([original.call(id), skin.call(id)])
	var more := []
	for id in ids.filter(func(id): return SkinDB.skin(id).series == "uniform"):
		more.append_array([original.call(id), skin.call(id)])
	more.append(skin.call("monkey_king.ink", {"card": CardDB.awakened_id("monkey_king"), "caption": "觉醒牌"}))
	for id in ink:
		more.append(skin.call(id, {"compact": true, "caption": "紧凑卡"}))
	return [["国风墨韵（史诗）", pairs], ["校服（精良）、觉醒牌、紧凑卡", more]]


## 加成的标签（docs/design/art-direction.md 3.3）：和印的不一样的数都是紫色（标签加的、千机之匣乘的）；
## 附加的时机、词条、唤醒（合并之后加的）；紧凑卡、战斗中、单独的装备
static func bonus_rows() -> Array:
	var tag := func(kind: String, params: Dictionary) -> Dictionary: return {"kind": kind, "source": "t139"}.merged(params)
	var plus5: Dictionary = tag.call("strength", {"amount": 5})
	var skills1: Dictionary = tag.call("skills", {"amount": 1})
	var rage2: Dictionary = tag.call("skills", {"amount": 2, "skill": "rage"})
	var build := [
		{"card": "tiger_man", "tags": {"card": [plus5]}, "scale": 0.8, "caption": "战斗力 +5"},
		{"card": "tiger_man", "tags": {"card": [skills1]}, "scale": 0.8, "caption": "每个基础技能 +1"},
		{"card": "tiger_man", "equip": "war_banner", "tags": {"card": [rage2], "equip": [tag.call("strength", {"amount": 2})]}, "scale": 0.8,
			"caption": "角色狂暴 +2、装备战斗力 +2"},
		{"card": "tiger_man", "equip": "clockwork_box", "tags": {"card": [plus5, skills1]}, "scale": 0.8, "caption": "千机之匣：先加再乘"},
		{"card": "tiger_man", "equip": "clockwork_box", "scale": 0.8, "caption": "千机之匣（对照，不带标签）"},
		{"card": "paladin", "tags": {"card": [tag.call("keyword", {"keyword": "shelter", "amount": 1}), tag.call("awaken", {"timing": "pre_battle"})]},
			"scale": 0.8, "caption": "附加庇护1、战前唤醒"},
		{"card": "tiger", "equip": "berserker_axe", "tags": {"card": [tag.call("timing", {"timing": "pre_battle"})]}, "scale": 0.8,
			"caption": "附加的时机（装备换了时机）"},
	]
	var other := [
		{"card": "tiger_man", "equip": "war_banner", "tags": {"card": [rage2, plus5]}, "compact": true, "scale": 0.8, "caption": "紧凑卡"},
		{"card": "tiger", "equip": "berserker_axe", "tags": {"card": [tag.call("timing", {"timing": "pre_battle"})]}, "compact": true, "scale": 0.8,
			"caption": "紧凑卡：附加的时机"},
		{"card": "tiger_man", "equip": "war_banner", "tags": {"card": [rage2, plus5]}, "live": {"firing": "on_engage"}, "scale": 0.8, "caption": "战斗中（开战时）"},
		{"card": "tiger_man", "equip": "war_banner", "tags": {"card": [rage2, plus5]}, "live": {"firing": "on_engage", "strength": 20, "base_skills": {"rally": 6}},
			"scale": 0.8, "caption": "战斗中又变了的"},
		{"card": "paladin", "tags": {"card": [tag.call("keyword", {"keyword": "shelter", "amount": 1})]}, "live": {}, "compact": true, "scale": 0.8,
			"caption": "战斗中：附加庇护1"},
		{"equip": "war_banner", "tags": {"equip": [tag.call("strength", {"amount": 3}), skills1]}, "scale": 0.8, "caption": "单独的装备"},
	]
	return [["加成：构筑阶段", build], ["紧凑卡、战斗中、单独的装备", other]]


## 觉醒牌（和样稿 awaken.html 对照）：1★–5★ 原版、觉醒版各一排（3★ 以上还没有卡图，借 1★/2★ 的卡图、只换星级），
## 缩小的一对（拖动的小卡、叠压的手牌那么大），带装备、紧凑卡、战斗中、还没有卡图的
static func awakened_rows() -> Array:
	var ids := ["soldier", "half_elf", "paladin", "angel", "fey_tiger"]
	var original := []
	var awakened := []
	var small := []
	for i in ids.size():
		var awake := CardDB.awakened_id(ids[i])
		original.append({"card": ids[i], "star": i + 1, "scale": 0.68})
		awakened.append({"card": awake, "star": i + 1, "scale": 0.68})
		small.append({"card": ids[i], "star": i + 1, "scale": 0.4})
		small.append({"card": awake, "star": i + 1, "scale": 0.4})
	var other := [
		{"card": "tiger_man_awakened", "equip": "war_banner", "scale": 0.68, "caption": "带装备"},
		{"card": "half_elf_awakened", "compact": true, "scale": 0.68, "caption": "紧凑卡"},
		{"card": "half_elf", "compact": true, "scale": 0.68, "caption": "紧凑卡原版"},
		{"card": "fey_tiger_awakened", "live": {"firing": "pre_battle", "strength": 30}, "scale": 0.68, "caption": "战斗中"},
		{"card": "medusa_awakened", "scale": 0.68, "caption": "还没有卡图"},
		{"card": "forest_archer_awakened", "compact": true, "scale": 0.68, "caption": "紧凑卡、没有卡图"},
	]
	return [["原版", original], ["觉醒", awakened], ["缩小（0.4 倍）：左原版、右觉醒", small], ["别的样子", other]]


## 一页：每行一个标题和一排卡
func _card_page(name: String, rows: Array) -> void:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("161c38")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(bg)
	var column := VBoxContainer.new()
	column.position = Vector2(24, 12)
	column.add_theme_constant_override("separation", 6)
	page.add_child(column)
	for row in rows:
		var title := Label.new()
		title.text = row[0]
		title.add_theme_font_size_override("font_size", 26)
		column.add_child(title)
		var cards := HBoxContainer.new()
		cards.add_theme_constant_override("separation", 48 if row[1].size() <= 5 else 16)
		column.add_child(cards)
		for spec in row[1]:
			cards.add_child(_card_cell(spec))
	runner.view.add_child(page)
	await _frames(5)
	await runner.shot(name)
	page.free()


## 一张卡加说明文字；spec 见 _card_pages（star、races 临时覆盖卡牌数据，live 是战斗实时状态，scale 是缩放，portrait 是 [角色, 装备] 的头像，
## skin 是指定的皮肤（"" 是原版））
func _card_cell(spec: Dictionary) -> Control:
	if spec.has("portrait"):
		var unit := VBoxContainer.new()
		unit.add_theme_constant_override("separation", 12)
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 30)
		margin.add_theme_constant_override("margin_top", 16)
		margin.add_child(UnitPortrait.new(spec.portrait[0], spec.portrait[1], 1))
		unit.add_child(margin)
		var label := Label.new()
		label.theme_type_variation = &"HintLabel"
		label.text = spec.get("caption", "")
		unit.add_child(label)
		return unit
	var face := CardFace.new()
	face.display_scale = spec.get("scale", 1.0)
	face.compact = spec.get("compact", false)
	if spec.has("skin"):
		face.skin = spec.skin
	if spec.has("star") or spec.has("races"):
		var original := CardDB.card(spec.get("card", spec.get("equip")))
		var data := original.duplicate(true)
		data.star = spec.get("star", data.star)
		if spec.has("races"):
			data.races = spec.races
		CardDB.add_cards([data])
		face.show_cards(spec.get("card", ""), spec.get("equip", ""))
		CardDB.add_cards([original])
	else:
		face.show_cards(spec.get("card", ""), spec.get("equip", ""), spec.get("tags", {}))
	if spec.has("live"):
		var tags: Dictionary = spec.get("tags", {})
		face.start_live(CardDB.combine(spec.card, spec.get("equip", ""), tags.get("card", []), tags.get("equip", [])))
		var state: Dictionary = spec.live
		face.set_firing(state.get("firing", ""))
		face.set_strength(state.get("strength", face.live.strength))
		face.set_specials(state.get("specials", face.live.special_skills))
		face.live.base_skills.merge(state.get("base_skills", {}), true)
	var cell := VBoxContainer.new()
	var holder := Control.new()
	holder.custom_minimum_size = face.get_size() + Vector2(0, 8)
	face.position = holder.custom_minimum_size / 2
	holder.add_child(face)
	cell.add_child(holder)
	var caption := Label.new()
	caption.theme_type_variation = &"HintLabel"
	caption.text = spec.get("caption", "")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(caption)
	return cell
