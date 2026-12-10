extends SceneTree
## 界面截图：把各界面截到指定目录，用来对照样稿、给用户看。需要窗口（不能 --headless）。
## 用法：just shots <输出目录> [宽度] [高度] [安全区]，默认 1920 × 1080，手机用 2376（宽度超过 2100 时按手机画）；更高的屏幕比如 1920 × 1200（16:10）、1920 × 1440（4:3）。
## 按手机画时按样稿的数模拟安全区（左右 132、底部 50，SafeArea.simulated），第四个参数给 nosafe 不模拟；*_safe 几页把安全区外画成斜纹
## 截图：主菜单、单人模式的选择框（solo_*）、对局记录（records、record_*）、主题控件、对话框；卡牌一览（cards_*，缩放 1，和样稿 cards.html 的几页对应）；用到卡牌的各界面（含科研模式的阵容码面板）；
## 冒险模式备战页面的商店那一半（shop_*，和样稿 mockups/shop/ 的同名图对应）；冒险模式的一局（adv_*，和样稿 mockups/adventure/ 的同名图对应）；设置
## 设置、存档和对局记录用截图专用的临时目录（user://capture_<进程号>/），不读写玩家的存档
## 环境变量 SHOTS=events 时只截特殊事件和额外的天赋的几张（cards_events、adv_event_*、adv_elite_*、adv_extra_*，改这几处界面时看得快）
## SHOTS=debug 只截调试工具的几张，SHOTS=polish 只截界面的小优化（issue #83）的几张（polish_*）

const TestFiles := preload("res://tests/test_files.gd")

var out: String
## 截图画在这个固定大小的视口里（宽 × 高），和窗口、屏幕大小无关
var _view := SubViewport.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "/tmp/autochess_shots"
	var width := int(args[1]) if args.size() > 1 else 1920
	var height := int(args[2]) if args.size() > 2 else 1080
	DirAccess.make_dir_recursive_absolute(out)
	# 设置、进度、一局的存档、对局记录都用这个进程自己的临时目录（user://capture_<进程号>/），截完删掉
	TestFiles.reset("capture")
	GameSettings.path = TestFiles.path("settings.cfg", "capture")
	SaveData.path = TestFiles.path("save.json", "capture")
	RunSave.path = TestFiles.path("run.json", "capture")
	RunRecord.dir = TestFiles.path("records/adventure", "capture")
	# 手机宽度（2376）按手机的样子画：细看面板、菜单项更大，按钮的点击范围扩到 110
	global_var.touch = width > 2100
	if global_var.touch and not (args.size() > 3 and args[3] == "nosafe"):
		SafeArea.simulated = SafeArea.MOCKUP
	_view.size = Vector2i(width, height)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	await _frames(3)

	var manager: Node = load("res://scenes/app/scene_manager.tscn").instantiate()
	_view.add_child(manager)
	await _frames(5)
	if OS.get_environment("SHOTS") == "events":
		await _event_shots(manager)
		await _extra_shots(manager)
		TestFiles.remove("capture")
		quit()
		return
	if OS.get_environment("SHOTS") == "debug":
		await _debug_shots(manager)
		TestFiles.remove("capture")
		quit()
		return
	if OS.get_environment("SHOTS") == "polish":
		await _polish_shots(manager)
		TestFiles.remove("capture")
		quit()
		return
	await _shot("menu")
	manager.free()

	var kit := _ui_kit()
	_view.add_child(kit)
	await _frames(5)
	await _shot("ui_kit")
	Dialog.confirm(kit, "清空全部", "确定要清空双方的阵容吗？")
	await _frames(5)
	await _shot("dialog")
	kit.free()

	await _card_pages()
	await _screens()
	TestFiles.remove("capture")
	quit()


## 主题控件一览
func _ui_kit() -> Control:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/backgrounds/menu.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.add_child(bg)
	var panel := PanelContainer.new()
	panel.position = Vector2(80, 60)
	panel.custom_minimum_size = Vector2(1100, 900)
	page.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 26)
	panel.add_child(column)
	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.text = "主题控件"
	column.add_child(title)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 30)
	column.add_child(buttons)
	for spec in [["返回", ""], ["交换双方", ""], ["开始战斗", "PrimaryButton"], ["不可用", ""]]:
		var b := UiButton.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(0, 66)
		b.theme_type_variation = spec[1]
		b.disabled = spec[0] == "不可用"
		buttons.add_child(b)
	var icon := Button.new()
	icon.theme_type_variation = &"IconButton"
	icon.icon = load("res://assets/ui/icons/back.png")
	icon.expand_icon = true
	icon.custom_minimum_size = Vector2(66, 66)
	buttons.add_child(icon)
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 30)
	column.add_child(toggles)
	for spec in [["紧凑模式", true], ["紧凑模式", false]]:
		var t := CheckButton.new()
		t.text = spec[0]
		t.button_pressed = spec[1]
		toggles.add_child(t)
	for spec in [["角色", true], ["装备", false]]:
		var c := CheckBox.new()
		c.text = spec[0]
		c.button_pressed = spec[1]
		toggles.add_child(c)
	var inputs := HBoxContainer.new()
	inputs.add_theme_constant_override("separation", 30)
	column.add_child(inputs)
	var edit := LineEdit.new()
	edit.placeholder_text = "卡名、种族、词条、效果"
	edit.custom_minimum_size = Vector2(420, 62)
	inputs.add_child(edit)
	var option := OptionButton.new()
	for item in ["排序：序号", "排序：星级", "排序：战斗力"]:
		option.add_item(item)
	option.custom_minimum_size = Vector2(260, 56)
	inputs.add_child(option)
	var tabs := HBoxContainer.new()
	var group := ButtonGroup.new()
	for spec in [["角色", "27"], ["装备", "19"], ["教学关", "即将开放"]]:
		var tab := TabButton.new(spec[0], spec[1])
		tab.button_group = group
		tab.button_pressed = spec[0] == "角色"
		tab.disabled = spec[0] == "教学关"
		tabs.add_child(tab)
	column.add_child(tabs)
	var hint := Label.new()
	hint.theme_type_variation = &"HintLabel"
	hint.text = "长按卡牌查看详情"
	column.add_child(hint)
	var body := Label.new()
	body.text = "正文：每次交战后，自身受到 4 点伤害。"
	column.add_child(body)
	return page


## 卡牌一览：缩放 1，和样稿 cards.html 的几页对应。演示用的卡（测试角色、测试装备）只在截图时加入
func _card_pages() -> void:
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


## 加成的标签（docs/plans/card-tags.md 第 7 节）：和印的不一样的数都是紫色（标签加的、千机之匣乘的）；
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
	_view.add_child(page)
	await _frames(5)
	await _shot(name)
	page.free()


## 一张卡加说明文字；spec 见 _card_pages（star、races 临时覆盖卡牌数据，live 是战斗实时状态，scale 是缩放，portrait 是 [角色, 装备] 的头像）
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


## 各界面：图鉴（默认、筛选中、点卡放大、切到觉醒）、关卡选择（展开详情、关卡多阵容长）、闯关布阵（默认、拖动中、紧凑模式、手牌多）、
## 科研模式（默认、切到觉醒和场上的觉醒牌、紧凑模式加装备页）、战斗开始前（带觉醒牌）、战斗中、点卡查看、战斗结束
func _screens() -> void:
	var manager: Node = load("res://scenes/app/scene_manager.tscn").instantiate()
	_view.add_child(manager)
	await _frames(3)
	manager.get_node("MenuScene")._on_book_mode_pressed()
	await _frames(5)
	await _shot("book")
	var book: Node = manager.current_scene
	# 滚动一段：看网格上边的截断和顶栏对不对齐
	book.get_node("Scroll").scroll_vertical = 200
	await _frames(3)
	await _shot("book_scrolled")
	book.get_node("Scroll").scroll_vertical = 0
	book.toggle_filter("stars", 2)
	book.toggle_filter("special", "shelter")
	book.toggle_filter("special", "lethal")
	book._open_special_menu()
	await _frames(5)
	await _shot("book_filter")
	book._special_menu.hide()
	book.reset_filters()
	var detail: CardDetail = book.open_detail("porcupine")
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("book_detail")
	detail.free()
	# 切到觉醒：小卡都是觉醒版；点开是觉醒后，多"觉醒：变了什么"
	book.set_awakened(true)
	await _frames(5)
	await _shot("book_awakened")
	detail = book.open_detail("paladin")
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("detail_awakened")
	detail.free()
	book.set_awakened(false)
	detail = CardDetail.open(book, "tiger_man", "war_banner")
	detail.show_single("war_banner")
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("detail_single")
	detail.free()
	detail = CardDetail.open(book, "soldier", CardFace.UNKNOWN)
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("detail_unknown_equip")
	detail.free()
	book._on_back_button_pressed()
	await _frames(3)

	manager.get_node("MenuScene")._on_single_mode_pressed()
	manager.find_child("Levels", true, false).pressed.emit()
	await _frames(3)
	var levels: Node = manager.current_scene
	levels.toggle_level(LevelDB.all().keys()[0])
	await _frames(5)
	await _shot("levels")
	await _demo_levels(levels)
	# 布阵：第一关临时限制 5 个卡位，看"未解锁"的样子
	var first: Dictionary = LevelDB.level(LevelDB.all().keys()[0])
	first.slots = 5
	levels.enter_level(first.id)
	await create_timer(0.6).timeout
	await _build_stage(manager.current_scene)
	first.erase("slots")
	manager.current_scene._on_back_button_pressed()
	await _frames(3)
	manager.current_scene._on_back_button_pressed()
	await _frames(3)

	manager.get_node("MenuScene")._on_test_mode_pressed()
	await _frames(3)
	var sandbox: Node = manager.current_scene
	var lineup := [[1, 0, "porcupine", "holy_shield"], [1, 1, "toad", ""], [1, 2, "maneater", "hollow"], [1, 3, "paladin", ""],
		[2, 0, "tiger_man", "war_banner"], [2, 1, "fairy", "holy_water"], [2, 2, "wisp", ""]]
	for slot in lineup:
		sandbox.set_unit(slot[0], slot[1], slot[2], slot[3])
	await _frames(5)
	await _shot("sandbox")
	await _safe_shot(sandbox, "sandbox_safe")
	# 手机上屏幕窄时的筛选面板（星级、种族收进"筛选"按钮；这里直接切过去看样子）
	var picker: CardPicker = sandbox.get_node("Picker")
	if picker.filter_button:
		var inline := picker.inline_filters
		picker._set_inline(false)
		picker._toggle_race("beast")
		var filters := picker.open_filters()
		await _frames(5)
		await _shot("sandbox_filters")
		filters.close()
		picker._toggle_race("beast")
		picker._set_inline(inline)
		sandbox._layout()
		await _frames(3)
	var menu: GameMenu = sandbox.open_menu()
	await _frames(5)
	await _shot("menu")
	menu.free()
	var cell: Control = sandbox.get_node("Picker")._cells["soldier"]
	sandbox._peek.show_card("soldier", "", cell.get_global_rect())
	await _frames(3)
	await _shot("sandbox_peek")
	sandbox._peek.hide_card()
	# 觉醒：选卡区切到觉醒，场上有几张觉醒牌（之后的阵容码、战斗都带着）；场上觉醒牌的面板（设为原版、卸下装备、移除）
	sandbox.set_unit(1, 1, "toad_awakened")
	sandbox.set_unit(2, 1, "fairy_awakened", "holy_water")
	picker.set_awakened(true)
	await _frames(5)
	await _shot("sandbox_awakened")
	# 右上角的"我方 / 对方"切到对方（红色）
	picker.set_side(1)
	await _frames(3)
	await _shot("sandbox_side_enemy")
	picker.set_side(2)
	var awakened_detail: CardDetail = sandbox.get_node("board").open_detail(sandbox._slots[2][1].card_in_slot)
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("sandbox_detail_awakened")
	awakened_detail.free()
	picker.set_awakened(false)
	# 拖动中：选卡区的角色停在我方第 5 位上；场上的卡停在选卡区（右半边，大图在左边）
	var board: Node = sandbox.get_node("board")
	board.start_drag_new("soldier")
	board.drag_to(sandbox._slots[2][4].position - Vector2(0, sandbox._slots[2][4].size.y * 0.22))
	await _frames(5)
	await _shot("sandbox_drag")
	board.cancel_drag()
	board.start_drag(sandbox._slots[1][2].card_in_slot)
	board.drag_to(picker.get_global_rect().position + picker.size * Vector2(0.7, 0.5))
	await _frames(5)
	await _shot("sandbox_drag_lineup")
	board.cancel_drag()
	await _frames(3)
	await _lineup_code_shots(sandbox)
	_set_compact(sandbox, true)
	sandbox.get_node("Picker").set_tab("equipment")
	await _frames(5)
	await _shot("sandbox_compact")
	var panel: LineupCodePanel = sandbox.open_lineup_code()
	await _frames(3)
	await _shot("sandbox_compact_lineup_code")
	panel.close()
	_set_compact(sandbox, false)
	sandbox.get_node("Picker").set_tab("character")
	await _frames(3)
	sandbox._on_start_battle_pressed()
	await _frames(5)
	await _shot("battle_start")
	_set_compact(manager.get_node("main"), true)
	await _frames(3)
	await _shot("battle_compact")
	_set_compact(manager.get_node("main"), false)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	await create_timer(2.2).timeout
	await _shot("battle_mid")
	# 战斗中：菜单 → 设置盖在上面（回放照常推进）
	var battle_menu: GameMenu = manager.get_node("main").open_menu()
	var settings_layer := battle_menu.open_settings()
	await _frames(5)
	await _shot("settings_overlay")
	settings_layer.free()
	battle_menu.free()
	var front = battle_manager.player_battle_fields[2][0]
	var live_detail: CardDetail = manager.get_node("main/cards").open_detail(front)
	await _frames(5)
	await _shot("battle_detail")
	live_detail.free()
	battle_manager._on_skip_button_pressed()
	await _frames(5)
	await _shot("battle_end")
	battle_manager._on_start_battle_pressed_battle()
	await _frames(3)
	manager.current_scene._on_back_button_pressed()
	await _frames(3)

	await _shop_shots(manager)
	await _adventure_shots(manager)
	await _debug_shots(manager)

	# 设置：第 1 关已通关
	SaveData.mark_cleared(LevelDB.all().keys()[0])
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(5)
	await _shot("settings")
	manager.current_scene.clear_records()
	await _frames(5)
	await _shot("settings_clear")
	manager.free()


## 闯关布阵：摆上几张卡；快看、细看面板；拖动中（手牌的角色、装备，场上的卡）；紧凑模式；
## 手牌里带装备的角色和它的快看、8 张、12 张（也看紧凑模式下手牌不压住右列）
func _build_stage(setup: Node) -> void:
	var cards: Node = setup.get_node("advanced_card_manager")
	var slots: Array = setup.get_node("player_card_slots").get_children()
	var hand: Array = setup.get_node("player_hand").player_hand
	var find := func(id: String): return hand.filter(func(c): return (c.card_id if c.card_id else c.equip_id) == id)[0]
	for step in [["tiger_man", 0], ["war_banner", 0], ["half_elf", 1], ["vulture", 2]]:
		cards.start_drag(find.call(step[0]))
		cards.drop_card(slots[step[1]])
	await create_timer(0.3).timeout  # 等手牌归位的动画
	await _shot("level")
	await _safe_shot(setup, "level_safe")
	# 快看：手牌的放大卡在上方；我方一排、对方一排的卡
	for shot in [["level_peek_hand", hand[0]], ["level_peek_lineup", slots[1].card_in_slot], ["level_peek_enemy", cards.enemy_cards[1]]]:
		cards.peek.show_card(shot[1].card_id, shot[1].equip_id, cards._rect(shot[1]))
		await _frames(3)
		await _shot(shot[0])
	cards.peek.hide_card()
	# 细看面板：手牌（上场）；场上带装备的卡（回手牌）
	for shot in [["level_detail_hand", find.call("maneater")], ["level_detail_lineup", slots[0].card_in_slot]]:
		var detail: CardDetail = cards.open_detail(shot[1])
		await create_timer(CardDetail.open_time() + 0.05).timeout
		await _shot(shot[0])
		detail.free()
	# 拖动中：手牌的角色停在第 4 位上；手牌的装备停在第 1 位上；场上的卡停在第 2 位上（左半边，大图在右边）
	for shot in [["level_drag", find.call("maneater"), slots[3]], ["level_drag_equip", find.call("spiked_gauntlet"), slots[0]],
			["level_drag_lineup", slots[2].card_in_slot, slots[1]]]:
		cards.start_drag(shot[1])
		cards.drag_to(shot[2].position - Vector2(0, shot[2].size.y * 0.22))
		await _frames(5)
		await _shot(shot[0])
		cards.cancel_drag()
		await create_timer(0.3).timeout
	_set_compact(setup, true)
	await create_timer(0.3).timeout
	await _shot("level_compact")
	_set_compact(setup, false)
	# 手牌：仙女占了第 1 位，带战旗的虎人整张回手（后面叠着战旗）；8 张整排缩小；12 张叠压
	cards.add_card_to_hand_by_id("fairy")
	cards.start_drag(find.call("fairy"))
	cards.drop_card(slots[0])
	for id in ["holy_water", "soldier", "necklace", "wisp", "toad"]:
		cards.add_card_to_hand_by_id(id)
	await create_timer(0.4).timeout
	await _shot("level_hand_8")
	var combined = find.call("tiger_man")
	cards.peek.show_card(combined.card_id, combined.equip_id, cards._rect(combined), null, true)
	await _frames(3)
	await _shot("level_peek_equip")
	cards.peek.hide_card()
	for id in ["iron_sword", "paladin", "porcupine", "holy_shield"]:
		cards.add_card_to_hand_by_id(id)
	await create_timer(0.4).timeout
	await _shot("level_many")
	_set_compact(setup, true)
	await create_timer(0.4).timeout
	await _shot("level_many_compact")
	_set_compact(setup, false)


## 关卡多、阵容长时的样子：临时加几个示例关卡（第 5 关是 7 人阵容），第 1、4 关标成已通关
func _demo_levels(levels: Node) -> void:
	var names := Translation.new()
	names.locale = "zh_CN"
	var lineup := [["tiger_man", "war_banner"], ["porcupine", "holy_shield"], ["toad", ""], ["paladin", "iron_sword"], ["maneater", "hollow"], ["fairy", "holy_water"], ["wisp", "necklace"]]
	var ids := []
	for i in range(3, 10):
		var id := "demo_%d" % i
		ids.append(id)
		names.add_message("level." + id, "名字比较长的示例关卡，放不下时截断" if i == 3 else "示例关卡")
		LevelDB.all()[id] = {"id": id, "enemy": lineup if i == 5 else [["tiger", ""]], "hand": []}
	TranslationServer.add_translation(names)
	SaveData.mark_cleared(LevelDB.all().keys()[0])
	SaveData.mark_cleared("demo_4")
	levels.toggle_level("demo_5")
	await _frames(5)
	await _shot("levels_long")
	for id in ids:
		LevelDB.all().erase(id)
	TranslationServer.remove_translation(names)
	SaveData.clear_levels()
	levels.toggle_level("demo_5")


## 阵容码面板：打开时是我方的阵容；导入前确认；导入后列出说明（位置最多、说明最长的情况）。截完恢复阵容
func _lineup_code_shots(sandbox: Node) -> void:
	var saved: Dictionary = sandbox.lineups.duplicate(true)
	var panel: LineupCodePanel = sandbox.open_lineup_code()
	await _frames(3)
	await _shot("sandbox_lineup_code")
	panel.code = "密林射手 / 萨满 / 幻梦菇+八咫镜 / 骑士王+锁子黄金甲 / 海德拉+师心 / 齐天大圣+如意金箍棒+铁剑 / 士宾 / 六翼天使 / 老虎"
	panel.import_code()
	await _frames(3)
	await _shot("sandbox_lineup_code_confirm")
	for dialog in panel.find_children("*", "Dialog", true, false):
		dialog._close(true)
	await _frames(3)
	await _shot("sandbox_lineup_code_notes")
	panel.close()
	for side in saved:
		sandbox.lineups[side] = saved[side]
	sandbox.refresh()


## 带安全区标注的一页：安全区外画成斜纹（只在模拟了安全区时）
func _safe_shot(page: Control, name: String) -> void:
	if SafeArea.simulated.is_empty():
		return
	var overlay := SafeArea.overlay(page)
	await _frames(3)
	await _shot(name)
	overlay.free()


## 紧凑模式（齿轮菜单里的开关；截图用自己的设置文件）
func _set_compact(page: Node, on: bool) -> void:
	GameSettings.compact = on
	page._layout()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	_view.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("截图 ", name)


## 冒险模式的备战页面（商店那一半），摆成样稿 mockups/shop/default_*.png 的样子（第 6 回合、3 级、21 金币，商店、队列、手牌同样的牌）；
## 名字和样稿的截图对应：default、states（买不起、已有 2、买走、钱不够升级、锁定）、detail_shop / hand / equip、drag_buy / hand / sell、
## hand_equip、hand_mid（8 张）、hand_many（12 张）、awake_queue、menu；手机另有 safe（安全区外画成斜纹）
func _shop_shots(manager: Node) -> void:
	var run := AdventureRun.start(6, "easy", false)
	var state := run.player
	var stock := func(ids: Array) -> void:
		for id in state.shop:
			if id != "":
				state.pool.put(id)
		for id in ids:
			if id != "":
				state.pool.take(id)
		state.shop = ids.duplicate()
		state.shop_stock = ids.map(func(id): return state.stock(id) if id else 0)
	var make := func(card: String, equip: String) -> Dictionary:
		var item := RunState.new_item(card)
		if equip != "":
			item.equip = RunState.new_item(equip)
		return item
	var deal := func(hand: Array, lineup: Array) -> void:
		for item in state.hand + state.lineup_slots:
			if item:
				state.pool.put(CardDB.base_id(item.card), 3 if CardDB.is_awakened(item.card) else 1)
				if RunState.equip_id(item):
					state.pool.put(RunState.equip_id(item))
		state.hand = []
		for i in RunState.LINEUP_SIZE:
			state.lineup_slots[i] = {}
		for i in lineup.size():
			if lineup[i]:
				state.lineup_slots[i] = make.call(lineup[i][0], lineup[i][1])
		for item in hand:
			state.hand.append(make.call(item[0], item[1] if item.size() > 1 else ""))
		for item in state.hand + state.lineup_slots:
			if item:
				state.pool.take(CardDB.base_id(item.card), 3 if CardDB.is_awakened(item.card) else 1)
				if RunState.equip_id(item):
					state.pool.take(RunState.equip_id(item))
	state.turn = 6
	state.level = 3
	state.xp = 14
	state.gold = 21
	var lineup := [["tiger_man", "war_banner"], ["soldier", ""], ["soldier", ""], ["fairy", ""]]
	var hand := [["tiger"], ["holy_water"], ["porcupine"], ["wooden_sword"], ["shield_guard"]]
	deal.call(hand, lineup)
	stock.call(["soldier", "half_elf", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"])
	var page: Control = load("res://scenes/adventure/build.tscn").instantiate()
	manager._switch(page)
	await _frames(8)
	await _shot("shop_default")
	if global_var.touch:
		await _safe_shot(page, "shop_safe")
	var board: BuildBoard = page.board
	# PC：按住 Tab 显示快捷键（悬停在半精灵人上）
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	if not global_var.touch:
		board.on_hovered_over_card(board.shop_cards[1])
		tab.pressed = true
		page._input(tab)
		await _frames(5)
		await _shot("shop_keys")
		tab.pressed = false
		page._input(tab)
		board.on_hovered_off_card(board.shop_cards[1])
		board.peek.hide_card()
	# 细看面板：商店的牌（没有按钮）、手牌的牌（上场、卖出）
	var detail := board.open_detail(board.shop_cards[2])
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("shop_detail_shop")
	detail.free()
	detail = board.open_detail(board.hand_node.player_hand[0])
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("shop_detail_hand")
	detail.free()
	# 拖动：商店的老虎到空卡位、手牌的老虎到空卡位、手牌的豪猪到卖出
	board.start_drag(board.shop_cards[2])
	board.drag_to(board.slots[4].position)
	await _frames(5)
	await _shot("shop_drag_buy")
	board.cancel_drag()
	board.start_drag(board.hand_node.player_hand[0])
	board.drag_to(board.slots[4].position)
	await _frames(5)
	await _shot("shop_drag_hand")
	board.cancel_drag()
	board.start_drag(board.hand_node.player_hand[2])
	board.drag_to(board.sell_rect.get_center())
	await _frames(5)
	await _shot("shop_drag_sell")
	board.cancel_drag()
	await _frames(3)
	# 各种状态：已有 2（士兵）、买走的空位、买不起、钱不够升级、锁定
	state.gold = 2
	stock.call(["soldier", "", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"])
	state.set_locked(true)
	page.refresh()
	await _frames(5)
	await _shot("shop_states")
	state.set_locked(false)
	state.gold = 21
	# 手牌里带装备的角色、它的细看面板（组成、拆开）
	deal.call([["tiger", "iron_sword"], ["holy_water"], ["porcupine"], ["wooden_sword"], ["shield_guard"]], lineup)
	page.refresh()
	await _frames(5)
	await _shot("shop_hand_equip")
	detail = board.open_detail(board.hand_node.player_hand[0])
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("shop_detail_equip")
	detail.free()
	# 手牌多了：8 张整排缩小，12 张叠压
	var many := [["tiger"], ["holy_water"], ["porcupine"], ["wooden_sword"], ["shield_guard"], ["half_elf"], ["pegasus"], ["iron_sword"],
		["vulture"], ["marksman"], ["naga"], ["fey_tiger"]]
	deal.call(many.slice(0, 8), lineup)
	page.refresh()
	await _frames(5)
	await _shot("shop_hand_mid")
	deal.call(many, lineup)
	page.refresh()
	await _frames(5)
	await _shot("shop_hand_many")
	# 队列里一张觉醒的士兵
	deal.call(hand, [["tiger_man", "war_banner"], ["soldier_awakened", ""], [], ["fairy", ""]])
	page.refresh()
	await _frames(5)
	await _shot("shop_awake_queue")
	# 概率表
	deal.call(hand, lineup)
	page.refresh()
	var odds: OddsTable = page.open_odds()
	await _frames(5)
	await _shot("shop_odds")
	odds.free()
	await _frames(2)
	# 商店收起成细栏
	stock.call(["soldier", "half_elf", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"])
	page.set_collapsed(true)
	await _frames(5)
	await _shot("shop_collapsed")
	if global_var.touch:
		await _safe_shot(page, "shop_safe_collapsed")
	else:
		tab.pressed = true
		page._input(tab)
		await _frames(5)
		await _shot("shop_keys_collapsed")
		tab.pressed = false
		page._input(tab)
	page.set_collapsed(false)
	await _frames(3)
	# 菜单
	var menu: GameMenu = page.open_menu()
	await _frames(3)
	await _shot("shop_menu")
	menu.free()
	await _frames(2)
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)



# ---------- 冒险模式（adv_*，样稿 mockups/adventure/ 的同名图） ----------

## 样稿的两个对手（第 6 回合）：普通的赢了给动物包，强敌赢了给 3★ 包
const ADV_FOES := [
	{"code": "tiger+wooden_sword / soldier+lionheart / pixie / sludge+halo / butterfly", "tier": 4, "system": "rage", "pack": "beast_low", "strong": false},
	{"code": "minotaur+iron_sword / shield_guard+holy_shield / half_elf / fairy+halo / dryad / tiger_man", "tier": 7, "system": "mixed", "pack": "star_3", "strong": true},
]


## 摆成样稿的那一局（第 6 回合、生命 4/5、3 级 14 经验、21 金币，前五回合赢赢赢输赢；样稿的队列、手牌、两个对手），打开备战页面。
## items 是手牌末尾加的效果牌；lineup 给了就换掉队列
func _adventure_run(manager: Node, items: Array = [], lineup: Array = []) -> AdventureRun:
	RunSave.clear()
	var run := AdventureRun.start(6, "easy", false)
	var state := run.player
	run.results = ["win", "win", "win", "loss", "win"]
	# 第 3 回合选了"获得 10 金币"（样稿的零花钱，银色），金币下面再改
	TalentEngine.take(state, "t001", 1)
	state.turn = 6
	state.life = 4
	state.level = 3
	state.xp = 14
	state.gold = 21
	state.pending_talents.clear()
	state.pending_cards.clear()
	for id in ["tiger", "holy_water", "porcupine", "wooden_sword", "shield_guard"] + items:
		state.gain(id)
	for unit in lineup if lineup else [["tiger_man", "war_banner"], ["soldier", ""], ["soldier", ""], ["fairy", ""]]:
		var k := state.first_empty_slot()
		state.gain(unit[0])
		state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, k])
		if unit[1]:
			state.gain(unit[1])
			state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, k])
	# 商店同样稿
	for id in state.shop:
		if id != "":
			state.pool.put(id)
	state.shop = ["soldier", "half_elf", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"]
	for id in state.shop:
		state.pool.take(id)
	state.shop_stock = state.shop.map(func(id): return state.stock(id))
	run.foes = ADV_FOES.duplicate(true)
	manager._open_adventure()
	await _frames(8)
	return run


## 天赋卡和图标一览（样稿 talent_cards）：三种品质的正面（每种品质的第一条天赋）、背面；13 个类别的图标（品质轮着），概况和牌子上的大小
func _talent_sheet() -> Control:
	var sheet := ColorRect.new()
	sheet.color = Color(0.05, 0.06, 0.16)
	sheet.size = _view.size
	sheet.z_index = 3000
	var card_size := Vector2(TalentCard.ASPECT, 1) * 300
	var left := (sheet.size.x - 6 * card_size.x - 5 * 40) / 2
	for quality in [1, 2, 3]:
		var id: String = TalentDB.all().keys().filter(func(t): return int(TalentDB.talent(t).quality) == quality)[0]
		for card in [TalentCard.make(id), TalentCard.back(quality)]:
			card.size = card_size
			card.position = Vector2(left + (2 * (quality - 1) + (0 if card.talent else 1)) * (card_size.x + 40), 120)
			sheet.add_child(card)
	var gap := sheet.size.x / (TalentDB.CATEGORIES.size() + 1)
	for i in TalentDB.CATEGORIES.size():
		var category: String = TalentDB.CATEGORIES[i]
		var quality := i % 3 + 1
		var texture: Texture2D = load("res://assets/ui/talents/%s_%d.png" % [category, quality])
		var center := Vector2(gap * (i + 1), 700)
		sheet.draw.connect(func():
			for at in [[center, 72.0], [center + Vector2(0, 80), 33.0]]:
				var s: float = at[1] * TalentBadge.ART_SCALE
				sheet.draw_texture_rect(texture, Rect2(at[0] - Vector2.ONE * s / 2, Vector2.ONE * s), false)
			EconPanel.centered(sheet, preload("res://assets/fonts/sans_medium.tres"), tr("talent_category." + category), center + Vector2(0, 130), 18,
				Color(1, 0.94, 0.84, 0.85)))
	return sheet


## 冒险模式的一局：备战页面（没选对手、选了强敌、手牌里的卡包、点一下、拖到场上、概况、收起、菜单），选对手（两个、7 个都带装备、查看），
## 打开卡包（三帧、摆好、只开出两张、细看），选天赋的弹窗（6 张、删了露出、删空、只剩 1 张、收起后的备战页面、选对手只能看、
## 选中飞到一半、落到牌子上），战斗之后（战斗中、赢、输、只剩 1 点生命、
## 确认、平、最后一个回合、确认），结算页（出局、止步、通关），入口（主菜单、继续还是新的一局、放弃的确认）；手机另有安全区
func _adventure_shots(manager: Node) -> void:
	var run := await _adventure_run(manager)
	var page: Control = manager.current_scene
	var board: BuildBoard = page.board
	await _shot("adv_build_default")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_build")
	page.open_status()
	await _frames(4)
	await _shot("adv_build_status")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_status")
	Modal.top(self).free()
	if not global_var.touch:
		# PC 悬停在牌子上的天赋：右边的小牌子
		var motion := InputEventMouseMotion.new()
		motion.position = page.plaque._seats[0][0].get_center()
		page.plaque._gui_input(motion)
		await _frames(3)
		await _shot("adv_build_tip_pc")
		page.plaque._hover_talent("")
	page.set_collapsed(true)
	await _frames(4)
	await _shot("adv_build_collapsed")
	# 免费刷新剩 2 次：刷新按钮右上角的小圆（收起后的细栏里、展开的经济区里）
	run.player.free_refreshes = 2
	page.refresh()
	await _frames(3)
	await _shot("adv_build_free_collapsed")
	page.set_collapsed(false)
	await _frames(3)
	await _shot("adv_build_free")
	run.player.free_refreshes = 0
	# 利息的两种变化（样稿 interest）：翻倍（每枚叠着两枚）、上限 6（排两行）、两个都有；收起后的细栏里同样
	var gold := run.player.gold
	for name in ["double", "cap6", "both"]:
		var mods: Array = {"double": [["interest", "mul", 2]], "cap6": [["interest_cap", "add", 3]],
			"both": [["interest", "mul", 2], ["interest_cap", "add", 3]]}[name]
		run.player.modifiers = mods.map(func(m): return {"stat": m[0], "op": m[1], "value": m[2], "talent": "capture"})
		run.player.gold = 21 if name == "double" else 43
		page.refresh()
		await _frames(3)
		await _shot("adv_interest_" + name)
		if name == "both":
			page.set_collapsed(true)
			await _frames(3)
			await _shot("adv_interest_both_collapsed")
			page.set_collapsed(false)
	run.player.modifiers = []
	run.player.gold = gold
	page.refresh()
	var menu: GameMenu = page.open_menu()
	await _frames(3)
	await _shot("adv_build_menu")
	menu.free()
	# 选对手
	var layer: PickLayer = page.open_pick()
	await _frames(4)
	await _shot("adv_pick_default")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_pick")
	layer.free()
	run.foes[1].code = "minotaur+iron_sword / shield_guard+holy_shield / half_elf+butterfly_wings / fairy+halo / dryad+venom_sac / tiger_man+war_horn / naga+thorns"
	layer = page.open_pick()
	await _frames(4)
	await _shot("adv_pick_long")
	layer.free()
	run.foes = ADV_FOES.duplicate(true)
	run.pick_opponent(1)
	page.refresh()
	await _frames(4)
	await _shot("adv_build_chosen")
	layer = page.open_view()
	await _frames(4)
	await _shot("adv_pick_view")
	layer.free()
	# 手牌里的卡包：留着、点一下（细看面板里是"打开"）、拖出手牌那一排（整屏的"松开就打开"）
	run = await _adventure_run(manager, ["beast_low"])
	page = manager.current_scene
	board = page.board
	run.pick_opponent(1)
	page.refresh()
	await _frames(4)
	await _shot("adv_build_pack")
	var pack = board.hand_node.player_hand.filter(func(c): return c.card_id == "beast_low")[0]
	var pack_detail := board.open_detail(pack)
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("adv_build_pack_detail")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_pack_detail")
	pack_detail.free()
	board.start_drag(pack)
	board.drag_to(board.slots[4].global_position)
	await _frames(4)
	await _shot("adv_build_pack_drag")
	board.cancel_drag()
	await _frames(3)
	# 打开卡包：样稿的三帧（落下、一晃、一闪），再加飞出的中途、落定的一刻，播完摆好（和落定的一刻对比，牌不能有位移）；
	# 手里有两张老虎（卡包里的老虎"已有 2 + 觉醒"）。摆出来的牌换成样稿的三张：直接换卡牌节点的卡面（换了状态再重摆会打断动画）
	run.player.gain("tiger")
	page.refresh()
	run.player.pool.take("tiger")
	await create_timer(0.5).timeout
	pack = board.hand_node.player_hand.filter(func(c): return c.card_id == "beast_low")[0]
	page.use_item(pack)
	var fx: PackFx = page.find_children("*", "PackFx", true, false)[0]
	fx._tween.pause()
	var shown := ["tiger", "porcupine", "alpha_wolf"]
	for c in run.player.card_offer().cards:
		run.player.pool.put(c)
	run.player.card_offer().cards = shown.duplicate()
	for i in shown.size():
		run.player.pool.take(shown[i])
		var node = board.pending_cards[i]
		load_card.show_cards(node, shown[i], "")
		node.set_meta("pending_id", shown[i])
		node.set_meta("near", shown[i] == "tiger")
		node.face.glow = shown[i] == "tiger"
	var at := 0.0
	for frame in [[0.15, "1"], [0.47, "2"], [0.72, "3"], [0.85, "fly"], [PackFx.FALL + PackFx.SHAKE + PackFx.FLY + 0.001, "land"]]:
		fx._tween.custom_step(frame[0] - at)
		at = frame[0]
		await _frames(2)
		await _shot("adv_pack_open_" + frame[1])
	fx._tween.play()
	await create_timer(PackFx.END * 2 + 0.15).timeout
	page.refresh()
	await _frames(4)
	await _shot("adv_pack_three")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_pack")
	var detail := board.open_detail(board.pending_cards[0])
	detail.set_form(true)
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("adv_pack_detail")
	detail.free()
	run.player.card_offer().cards = ["tiger", "porcupine"]
	run.player.pool.put("alpha_wolf")
	page.refresh()
	await _frames(4)
	await _shot("adv_pack_two")
	# 天赋给的"几张里选 1 张"一次拿 2 张
	run.player.pending_cards[-1] = {"kind": "pick", "talent": "t085", "cards": ["tiger", "porcupine", "alpha_wolf"], "gain": 2}
	run.player.pool.take("alpha_wolf")
	page.refresh()
	await _frames(4)
	await _shot("adv_pick_gain")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_pick_gain")
	# 选天赋的弹窗：6 张、删了第 1 张（烧到一半、露出下面那张刚翻开发白光）、再删就空了、一共只剩 1 张；收起后的备战页面、
	# 选对手那一层只能看；再打开选中，飞到牌子上的座（飞到一半）；天赋卡和图标一览
	run.player.pending_cards.clear()
	run.picked = -1
	run.player.talent_order = [2, 2, 2]
	run.player.offer_talents(2)
	page.refresh()
	page.open_talent()
	await _frames(4)
	await _shot("adv_talent_six")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_talent")
	page.apply(run.player.discard_talent(0))
	await create_timer(TalentLayer.BURN * 0.45).timeout
	await _shot("adv_talent_burn")
	await create_timer(TalentLayer.RISE_DELAY + TalentLayer.RISE + 2 * TalentLayer.FLIP - TalentLayer.BURN * 0.45 + 0.02).timeout
	await _shot("adv_talent_revealed")
	await create_timer(TalentLayer.SHINE + 0.2).timeout
	page.apply(run.player.discard_talent(0))
	await create_timer(TalentLayer.BURN + 0.1).timeout
	await _shot("adv_talent_empty")
	for i in [1, 1, 2]:
		if run.player.can_discard_talent(i) == "":
			page.apply(run.player.discard_talent(i))
	await create_timer(TalentLayer.BURN + 0.1).timeout
	await _shot("adv_talent_last")
	page.talent_layer.fold_button.pressed.emit()
	await _frames(4)
	await _shot("adv_talent_folded")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_talent_folded")
	var waiting: PickLayer = page.open_pick()
	await _frames(4)
	await _shot("adv_pick_wait")
	waiting.free()
	var talents: TalentLayer = page.open_talent()
	await _frames(4)
	page._choose_talent(talents.slots.find_custom(func(slot): return slot.has("card")))
	talents._tween.pause()
	talents._tween.custom_step(TalentLayer.CHOSEN * 0.55)
	await _frames(2)
	await _shot("adv_talent_chosen")
	talents._tween.custom_step(TalentLayer.CHOSEN)
	await _frames(4)
	await _shot("adv_talent_landed")
	var sheet := _talent_sheet()
	_view.add_child(sheet)
	await _frames(4)
	await _shot("adv_talent_cards")
	sheet.free()
	# 战斗之后
	await _adventure_battle(manager, "fight", [["tiger_man", "war_banner"], ["soldier", ""], ["soldier", ""], ["fairy", ""]], 1)
	await _adventure_battle(manager, "win", [["erlang", ""], ["erlang", ""]], 0)
	await _adventure_battle(manager, "loss", [["soldier", ""], ["pixie", ""]], 1)
	await _adventure_battle(manager, "last", [["soldier", ""]], 1)
	await _adventure_battle(manager, "draw", [["soldier", ""]], 0, "soldier")
	await _adventure_battle(manager, "final", [["soldier", ""]], 1)
	await _bonus_shots(manager)
	await _target_item_shots(manager)
	await _event_shots(manager)
	await _extra_shots(manager)
	# 结算页
	for end in ["out", "stop", "clear"]:
		run = await _adventure_run(manager)
		run.end = end
		run.results = ["win", "win", "win", "loss", "win", "win", "loss", "win", "draw", "win", "loss", "win", "loss", "loss"]
		run.player.turn = 14
		run.player.life = 0
		if end != "out":
			run.results = range(20).map(func(i): return "loss" if i in [3, 10] else ("draw" if i == 8 else "win"))
			run.results[19] = "win" if end == "clear" else "loss"
			run.player.turn = 20
			run.player.life = 3
		manager._show_summary(run)
		await _frames(6)
		await _shot("adv_result_" + end)
		if global_var.touch and end == "out":
			await _safe_shot(manager.current_scene, "adv_safe_result_out")
	# 单人模式的选择框：没有正在进行的一局、能继续（和放弃的确认）、不能继续
	AdventureRun.current = null
	RunSave.clear()
	manager.load_menu_scene()
	await _frames(4)
	await _shot("adv_entry_menu")
	manager.get_node("MenuScene")._on_single_mode_pressed()
	await _frames(5)
	await _shot("solo_none")
	manager.load_menu_scene()
	await _frames(2)
	run = AdventureRun.new(RunConfig.for_adventure(6, "easy"))
	run.persist = true
	run.begin()
	run.player.life = 4
	run.player.turn = 6
	TalentEngine.take(run.player, "t001", 1)
	for unit in [["tiger_man", "war_banner"], ["soldier", ""], ["soldier", ""], ["fairy", ""]]:
		var k := run.player.first_empty_slot()
		run.player.gain(unit[0])
		run.player.drop([RunState.HAND, run.player.hand.size() - 1], [RunState.LINEUP, k])
		if unit[1]:
			run.player.gain(unit[1])
			run.player.drop([RunState.HAND, run.player.hand.size() - 1], [RunState.LINEUP, k])
	run._save()
	manager.get_node("MenuScene")._on_single_mode_pressed()
	await _frames(5)
	await _shot("solo_continue")
	if global_var.touch:
		await _safe_shot(manager.get_node("MenuScene"), "solo_safe")
	manager.find_child("NewRun", true, false).pressed.emit()
	await _frames(5)
	await _shot("solo_confirm")
	# 确认框挂在选择框里面：一起去掉（直接 free 外面那层之后里面的已经没了，会崩）
	for dialog in manager.find_children("*", "Modal", true, false):
		dialog.queue_free()
	await _frames(2)
	# 存着的一局不能继续（来自旧版本）
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RunSave.path))
	saved.run.player.version = RunState.VERSION - 1
	FileAccess.open(RunSave.path, FileAccess.WRITE).store_string(JSON.stringify(saved))
	manager.get_node("MenuScene")._on_single_mode_pressed()
	await _frames(5)
	await _shot("solo_cannot")
	for dialog in manager.find_children("*", "Modal", true, false):
		dialog.queue_free()
	await _frames(2)
	RunSave.clear()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)
	await _record_shots(manager)


## 对局记录：列表（records）、一局的页面（record，往下滚 record_end）、旧版本的（record_old）；手机另有 records_safe、record_safe。
## 记录由机器人打出来（输了的回合两种重来各一次）：三局打完、一局第 5 回合放弃，标记一局留着
func _record_shots(manager: Node) -> void:
	for seed_value in [21, 22, 23, 24]:
		var run := AdventureRun.start(seed_value, "easy", true)
		var bot := RunBot.new(run.player)
		while run.end == "" and not (seed_value == 24 and run.player.turn == 5):
			bot.play(run)
			run.battle()
			if run.fight.result != "win":
				run.rewind()
				run.battle()
			if run.fight.result != "win":
				run.retry()
				run.battle()
			run.settle()
	AdventureRun.start(25, "easy", true)
	AdventureRun.current = null
	RunSave.clear()
	RunRecord.set_kept(RunRecord.dir.path_join(RunRecord.files()[2]), true)
	manager._show_records()
	while manager.current_scene.loading():
		await _frames(1)
	await _frames(4)
	await _shot("records")
	if global_var.touch:
		await _safe_shot(manager.current_scene, "records_safe")
	manager._show_record(RunRecord.dir.path_join(RunRecord.files()[1]), manager._show_records)
	await _frames(6)
	await _shot("record")
	if global_var.touch:
		await _safe_shot(manager.current_scene, "record_safe")
	manager.current_scene._scroll.scroll_vertical = 100000
	await _frames(4)
	await _shot("record_end")
	var old := RunRecord.read(RunRecord.dir.path_join(RunRecord.files()[1]))
	old.header.battle_version = BattleSim.VERSION - 1
	var old_path := RunRecord.dir.path_join("20000101-0000-out.json.gz")
	RunRecord._write(old_path, JSON.stringify(old).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	manager._show_record(old_path, manager._show_records)
	await _frames(6)
	await _shot("record_old")
	manager.load_menu_scene()
	await _frames(3)


## 对着目标用的效果牌（docs/plans/target-items.md 第 6 节）：拖蛋白粉到场上的目标（能用的卡位亮、写"使用"）、点选目标的状态
## （高级复制器：场上和手牌里能用的都亮，上面一行提示）、用了之后（蛋白粉打上的标签飘一个数）、置换摆出来的几张、
## 带着成长装备的角色的细看面板、技能书点选目标（没有基础技能的不亮）和它的细看面板（使用、卖出 +0）、效果牌和成长装备的卡面一览
func _target_item_shots(manager: Node) -> void:
	var run := await _adventure_run(manager, ["protein", "copier_high", "swap"])
	var page: Control = manager.current_scene
	var board = page.board
	var state := run.player
	var at := func(id: String) -> Node: return board.card_at([RunState.HAND, state.hand.map(func(i): return i.card).find(id)])
	var protein = at.call("protein")
	board.start_drag(protein)
	board.drag_to(board.slots[1].position)
	await _frames(4)
	await _shot("adv_item_drag")
	board.finish_drag()
	await create_timer(0.35).timeout
	await _shot("adv_item_used")
	page.use_item(at.call("copier_high"))
	board.layer.point(board.slots[0].position)
	await _frames(4)
	await _shot("adv_item_pick")
	board.end_pick()
	page.use_target(at.call("swap"), [RunState.LINEUP, 2])
	await _frames(6)
	await _shot("adv_item_swap")
	page.choose_pending(0)
	# 成长装备 II 装在虎人身上，已经长了 5 回合（虎人身上一条战斗力 +6 ×5，来源是这件装备）：细看面板
	state.gain("growth_gear_2")
	state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, 0])
	var grow: int = CardDB.card("growth_gear_2").special_skills[CardDB.GROW].amount
	state.lineup_slots[0].tags = [{"kind": "strength", "amount": grow, "source": "growth_gear_2", "count": 5}]
	page.refresh()
	await _frames(4)
	board.open_detail(board.card_at([RunState.LINEUP, 0]))
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("adv_item_growth")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.free()
	# 技能书只能对有基础技能的角色用：场上圣骑士、带狮心的豪猪不亮，虎人、精灵亮；技能书的细看面板（使用、卖出 +0）
	run = await _adventure_run(manager, ["skill_book"], [["paladin", ""], ["porcupine", "lionheart"], ["tiger_man", "war_banner"], ["fairy", ""]])
	page = manager.current_scene
	state = run.player
	var book = page.board.card_at([RunState.HAND, state.hand.size() - 1])
	page.use_item(book)
	page.board.layer.point(page.board.slots[0].position)
	await _frames(4)
	await _shot("adv_item_pick_book")
	page.board.end_pick()
	page.board.open_detail(book)
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("adv_item_detail")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.free()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)
	var faces := ItemDB.all().keys().filter(func(id): return ItemDB.item(id).kind == "target").map(func(id): return {"card": id, "scale": 0.55})
	await _card_page("cards_items", [["对着目标用的效果牌", faces.slice(0, 7)], ["", faces.slice(7)]])
	var gears := [{"equip": "growth_gear_1"}, {"equip": "growth_gear_2"}, {"card": "holy_lion", "caption": "圣狮"},
		{"card": "holy_lion", "equip": "growth_gear_2", "caption": "圣狮带成长装备 II：特殊技能被盖掉"}]
	await _card_page("cards_growth", [["成长装备（衍生卡，没有卡图时显示图标）", gears]])


## 特殊事件（docs/plans/events.md 第 6 节）：七张事件卡一览；弹窗里摆出的两张（补给、魔鬼交易）、魔鬼交易的确认；
## 选了之后的内容（补给的五样，生命满了那一样灰着；特训的三样）；复制的点选目标（虎人身上的战旗是那一小块）；熔炼选第二张；
## 变化摆出的三张、选完之后弹窗再打开（还能做 1 次、完成）；收起之后的主按钮和指南针、选对手那一层"先处理事件"；
## 这一局的概况里选过的事件；精英的回合（牌子、对手那一行、选对手那一层、选了之后）；调试控制台的"指定下一个事件"
func _event_shots(manager: Node) -> void:
	var sheet := ColorRect.new()
	sheet.color = Color(0.03, 0.04, 0.09)
	sheet.size = Vector2(_view.size)
	var probe := RunState.new(RunConfig.for_adventure(1))
	probe.turn = 13
	# 两排（4 + 3），第 13 回合的数
	var ids := EventDB.all().keys()
	var h := (sheet.size.y - 3 * 30) / 2
	var w := h * TalentCard.ASPECT
	for i in ids.size():
		var row := i / 4
		var count := 4 if row == 0 else ids.size() - 4
		var left := (sheet.size.x - count * w - (count - 1) * 30) / 2
		var card := EventCard.make(probe.event_def(ids[i]))
		sheet.add_child(card)
		card.position = Vector2(left + (i % 4) * (w + 30), 30 + row * (h + 30))
		card.size = Vector2(w, h)
	_view.add_child(sheet)
	await _frames(4)
	await _shot("cards_events")
	sheet.free()
	var run := await _adventure_run(manager, ["lionheart"], [["tiger_man", "war_banner"], ["soldier", "holy_water"], ["porcupine", ""], ["fairy", ""]])
	var page: Control = manager.current_scene
	var state := run.player
	state.turn = 5
	await _offer_events(page, ["supply", "devil"])
	await _shot("adv_event_two")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_event_two")
	page.event_layer.chose.emit(1)
	await _frames(5)
	await _shot("adv_event_confirm")
	for dialog in page.find_children("*", "Dialog", true, false):
		dialog.free()
	await _frames(2)
	state.life = 5
	state.max_life = 5
	page.event_layer.chose.emit(0)
	await _frames(5)
	await _shot("adv_event_supply")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_event_supply")
	page.event_layer.close()
	await _frames(3)
	await _shot("adv_event_folded")
	page.open_pick()
	await _frames(4)
	await _shot("adv_pick_event_wait")
	for layer in page.find_children("*", "PickLayer", true, false):
		layer.free()
	await _offer_events(page, ["training", "copy"])
	page.event_layer.chose.emit(0)
	await _frames(5)
	await _shot("adv_event_training")
	await _offer_events(page, ["copy", "elite"])
	page.event_layer.chose.emit(0)
	await _frames(3)
	page.event_layer.stepped.emit(0)
	await _frames(3)
	page.board.layer.point(page.board.slots[0].position + Vector2(-60, 20))
	await _frames(4)
	await _shot("adv_event_pick")
	page.board.end_pick(false)
	await _offer_events(page, ["smelt", "supply"])
	page.event_layer.chose.emit(0)
	await _frames(3)
	page.event_layer.stepped.emit(0)
	await _frames(3)
	page.board.pick_at(page.board.slots[1].position)
	await _frames(4)
	await _shot("adv_event_pick_second")
	page.board.end_pick(false)
	await _offer_events(page, ["change", "supply"])
	page.event_layer.chose.emit(0)
	await _frames(3)
	page.event_layer.close()
	page._do_event_step(0, [[RunState.LINEUP, 3]])
	await _frames(6)
	await _shot("adv_event_change_cards")
	page.choose_pending(0)
	await create_timer(0.4).timeout
	await _shot("adv_event_change_again")
	page.event_layer.finished.emit()
	await _frames(3)
	page.open_status()
	await _frames(5)
	await _shot("adv_event_status")
	for status in page.find_children("*", "RunStatus", true, false):
		status.free()
	page.open_console().open_events()
	await _frames(4)
	await _shot("adv_event_debug")
	for chooser in page.find_children("*", "ItemChooser", true, false):
		chooser.free()
	# 精英：这一回合办了精英，牌子上下一回合是"精英"；下一回合只有一个对手
	state.event_log.append({"event": "elite", "turn": 5, "steps": 0, "end": "done"})
	page.refresh()
	await _frames(3)
	await _shot("adv_elite_next")
	state.turn = 6
	run.foes = [ADV_FOES[1].duplicate()]
	run.foes[0].merge({"pack": "", "elite": "elite", "tier": 11}, true)
	page.foe_row.set_meta("key", [])
	page.refresh()
	await _frames(4)
	await _shot("adv_elite_build")
	page.open_pick()
	await _frames(4)
	await _shot("adv_elite_pick")
	if global_var.touch:
		await _safe_shot(page, "adv_safe_elite_pick")
	for layer in page.find_children("*", "PickLayer", true, false):
		layer.free()
	run.pick_opponent(0)
	page.refresh()
	await _frames(4)
	await _shot("adv_elite_picked")
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 额外的天赋（不占座的），三种来源各一条：样稿的那一局里第 3 回合选的换成 t132（随机给了另一条），第 5 回合魔鬼交易给一条（现在的事件不给天赋，
## 直接记一条），再用调试入口拿一条（天赋池里的第一条）：牌子上的"+3"（压着右边框）、PC 悬停在"+N"上右边的小牌子、概况里"额外"一行（徽章、说明、来源）
func _extra_shots(manager: Node) -> void:
	var run := await _adventure_run(manager)
	var page: Control = manager.current_scene
	var state := run.player
	var turn := state.turn
	state.talents = []
	state.turn = 3
	TalentEngine.take(state, "t132", 1)
	state.turn = 5
	if state.talent_pool.counts.get("t010", 0) > 0:
		state.talent_pool.take("t010")
	TalentEngine.take(state, "t010", 1, {"kind": "event", "id": "devil"})
	state.turn = turn
	state.debug_talent(state.talent_pool.counts.keys().filter(func(id): return state.talent_pool.left(id) > 0)[0])
	state.gold = 21
	page.refresh()
	await _frames(4)
	await _shot("adv_extra_plaque")
	if not global_var.touch:
		var motion := InputEventMouseMotion.new()
		motion.position = page.plaque._extra.get_center()
		page.plaque._gui_input(motion)
		await _frames(3)
		await _shot("adv_extra_tip_pc")
		page.plaque._hover_talent("")
	page.open_status()
	await _frames(4)
	await _shot("adv_extra_status")
	Modal.top(self).free()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 截图用：直接摆出这两个事件（换掉待处理的），打开事件的弹窗
func _offer_events(page: Control, pair: Array) -> void:
	if page.event_open():
		page.event_layer.free()
	page.state.pending_events = []
	page.state.offer_events(pair)
	page.refresh()
	page.open_event()
	await _frames(5)


## 加成的标签（docs/plans/card-tags.md 第 7 节）：全队的加成（上场的角色战斗力各 +5、3 名以上动物时狂暴 +2）和牌上的标签
## （每回合永久 +1，3 次）：备战页面上紫色的数；细看面板的"加成"：虎人带着空心（基础技能-1 清空，狂暴 +2 没生效），
## 牛头人带着千机之匣（倍数）；战斗开始时；5 名神族时圣骑士附加的庇护（点开"附加"的说明）
func _bonus_shots(manager: Node) -> void:
	var run := await _adventure_run(manager, [], [["tiger_man", "hollow"], ["tiger", ""], ["minotaur", "clockwork_box"], ["fairy", ""]])
	var page: Control = manager.current_scene
	var state := run.player
	for id in ["t139", "t148", "t151"]:
		TalentEngine.take(state, id, 2)
	state.lineup_slots[0].tags = [{"kind": "strength", "amount": 1, "source": "t146", "count": 3}]
	page.refresh()
	await _frames(4)
	await _shot("adv_bonus_build")
	for shot in [[0, "adv_bonus_detail"], [2, "adv_bonus_detail_times"]]:
		page.board.open_detail(page.board.card_at([RunState.LINEUP, shot[0]]))
		await create_timer(CardDetail.open_time() + 0.05).timeout
		await _shot(shot[1])
		for detail in page.find_children("*", "CardDetail", true, false):
			detail.free()
	run.pick_opponent(0)
	page.refresh()
	page._on_start_pressed()
	await _frames(6)
	await _shot("adv_bonus_battle")
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)
	# 5 名神族时各附加 1 层庇护：圣骑士的细看面板，点附加的那一行展开"附加"的说明
	run = await _adventure_run(manager, [], [["paladin", ""], ["angel", ""], ["fairy", ""], ["holy_elf", ""]])
	page = manager.current_scene
	state = run.player
	state.level = 5
	state.gain("elf_priestess")
	state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, state.first_empty_slot()])
	TalentEngine.take(state, "t151", 2)
	page.refresh()
	await _frames(4)
	page.board.open_detail(page.board.card_at([RunState.LINEUP, 0]))
	await create_timer(CardDetail.open_time() + 0.05).timeout
	for button in page.find_children("Attach", "Button", true, false):
		button.pressed.emit()
	await _frames(3)
	await _shot("adv_bonus_detail_attach")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.free()
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 战斗之后的一张：kind 是 fight（战斗中）、win、loss、last（只剩 1 点生命）、draw、final（最后一个回合）；
## last、final 另截点了"结束这一局"的确认。我方是 lineup，对手是样稿的第 foe 个（draw 换成 foe_code）
func _adventure_battle(manager: Node, kind: String, lineup: Array, foe: int, foe_code := "") -> void:
	var run := await _adventure_run(manager, [], lineup)
	var page: Control = manager.current_scene
	if kind == "last":
		run.player.life = 1
	if kind == "final":
		run.player.turn = run.rounds()
		run.results = range(19).map(func(i): return "win")
	if foe_code:
		run.foes[foe].code = foe_code
	run.pick_opponent(foe)
	page.refresh()
	page._on_start_pressed()
	await _frames(4)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	if kind == "fight":
		await create_timer(2.5).timeout
		await _shot("adv_result_fight")
		if global_var.touch:
			await _safe_shot(manager.get_node("main"), "adv_safe_result_fight")
	else:
		await _frames(2)
		battle_manager._on_skip_button_pressed()
		await _frames(6)
		await _shot("adv_result_" + kind)
		if global_var.touch and kind in ["loss", "final"]:
			await _safe_shot(manager.get_node("main"), "adv_safe_result" + ("_final" if kind == "final" else ""))
		if kind in ["last", "final"]:
			manager.get_node("main")._buttons.find_child("End", false, false).pressed.emit()
			await _frames(5)
			await _shot("adv_result_%s_confirm" % kind)
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)


## 调试工具（docs/plans/debug-tools.md）：设置里开发模式的开关（settings_dev）、调试控制台（debug_console）、选的面板（debug_cards、debug_talents）；
## 对局记录的一局的页面里调试的赢、输的回合和开发模式的"从这里开始""接着打"（record_debug：机器人打两个回合，再赢一个、输一个，
## 第 4 回合加了金币、选了对手之后放弃）；列表里调试的标记和"接自"（records_debug：从那一局的第 2 回合接出来，又放弃了）
func _debug_shots(manager: Node) -> void:
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(3)
	manager.current_scene.set_dev_mode(true)
	await _frames(3)
	await _shot("settings_dev")
	manager.load_menu_scene()
	await _frames(3)
	var run := await _adventure_run(manager)
	var page: Control = manager.current_scene
	page.open_console()
	await _frames(4)
	await _shot("debug_console")
	for console in page.find_children("*", "DebugConsole", true, false):
		console.free()
	# 选的面板：拿一张牌（筛 3★、觉醒版）、给一条天赋（金色；已经有的灰着）
	var cards: ItemChooser = page.open_console().open_cards()
	cards.set_filter("star", 3)
	cards.set_toggled(true)
	await _frames(4)
	await _shot("debug_cards")
	cards.free()
	var talents: ItemChooser = page.open_console().open_talents()
	talents.set_filter("quality", 2)
	await _frames(4)
	await _shot("debug_talents")
	talents.free()
	AdventureRun.current = null
	run = null
	RunSave.clear()
	var played := AdventureRun.start(26, "easy", true)
	var bot := RunBot.new(played.player)
	for i in 2:
		bot.play_round(played)
	played.debug_win()
	played.player.choose_talent(0)
	played.debug_lose()
	played.player.debug_gold(10)
	played.pick_opponent(0)
	RunRecord.abandon()
	var path := RunRecord.dir.path_join(RunRecord.files()[0])
	manager._show_record(path, manager.load_menu_scene)
	await _frames(5)
	await _shot("record_debug")
	# 从第 2 回合接出来的一局（放弃了）：列表里有"接自"和调试的标记
	var record := RunRecord.read(path)
	AdventureRun.start_from(record, record.rounds[1], path.get_file())
	RunRecord.abandon()
	AdventureRun.current = null
	RunSave.clear()
	manager._show_records()
	while manager.current_scene.loading():
		await _frames(1)
	await _frames(3)
	await _shot("records_debug")
	GameSettings.dev_mode = false
	manager.load_menu_scene()
	await _frames(3)


## 界面的小优化（issue #83）：收起商店下面的"调试"（展开、收起）；选的面板的搜索框（拿一张牌搜卡名、给一条天赋搜编号）；
## 待选的牌拖到空卡位、装备拖到角色上；选对手那一层、对局记录里的头像（_polish_record_shots）
func _polish_shots(manager: Node) -> void:
	GameSettings.dev_mode = true
	var run := await _adventure_run(manager)
	var page: Control = manager.current_scene
	await _shot("polish_debug_button")
	page.set_collapsed(true)
	await _frames(4)
	await _shot("polish_debug_button_collapsed")
	page.set_collapsed(false)
	var cards: ItemChooser = page.open_console().open_cards()
	cards.set_filter("star", 3)
	cards.set_toggled(true)
	cards.set_search("狮")
	await _frames(4)
	await _shot("polish_search_cards")
	cards.free()
	var talents: ItemChooser = page.open_console().open_talents()
	talents.set_filter("quality", 2)
	talents.set_search("金币")
	await _frames(4)
	await _shot("polish_search_talents")
	talents.free()
	# 待选的牌（打开了的 1★ 包）：角色拖到空卡位、装备拖到角色上
	var state := run.player
	for c in ["soldier", "lionheart", "pixie"]:
		state.pool.take(c)
	state.pending_cards.append({"kind": "pack", "item": "star_1", "cards": ["soldier", "lionheart", "pixie"]})
	page.refresh()
	await _frames(3)
	var board: BuildBoard = page.board
	board.start_drag(board.pending_cards[2])
	board.drag_to(board.slots[4].position)
	await _frames(5)
	await _shot("polish_pending_drag")
	board.cancel_drag()
	board.start_drag(board.pending_cards[1])
	board.drag_to(board.slots[1].position)
	await _frames(5)
	await _shot("polish_pending_drag_equip")
	board.cancel_drag()
	# 选对手那一层：我方的头像点开细看
	run.player.lineup_slots[0].tags = [{"kind": "strength", "amount": 5, "source": "t001"}]
	var layer: PickLayer = page.open_pick()
	await _frames(3)
	var own: Array = layer.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("unit"))
	_tap(own[0])
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("polish_pick_detail")
	AdventureRun.current = null
	run = null
	RunSave.clear()
	GameSettings.dev_mode = false
	await _polish_record_shots(manager)
	manager.load_menu_scene()
	await _frames(3)


## 点一下（按下、松开）一个接了快看的控件（头像）
func _tap(control: Control) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.global_position = control.get_global_rect().get_center()
		control.gui_input.emit(click)


## 对局记录里的头像（issue #83 第 4、5 条）：列表（最新的一局里有觉醒的头像，盖着流金）、列表里点头像的细看、
## 一局的页面里悬停的快看和点开的细看（觉醒的、带着加成的）；一局的页面里天赋的小牌子、事件卡（第 6 条）。
## 记录由机器人打出来（三局），最新的一局改几个单位：觉醒的、带标签的
func _polish_record_shots(manager: Node) -> void:
	for seed_value in [21, 22, 23]:
		var played := AdventureRun.start(seed_value, "easy", true)
		var bot := RunBot.new(played.player)
		while played.end == "":
			bot.play_round(played)
	AdventureRun.current = null
	RunSave.clear()
	var path := RunRecord.dir.path_join(RunRecord.files()[0])
	var record := RunRecord.read(path)
	var tag := {"kind": "strength", "amount": 5, "source": "t139"}
	for round in record.rounds:
		for unit in round.lineup + (round.battles[-1].mine if round.battles else []):
			if CardDB.awakened_id(unit.card) != "" and round.turn % 2 == 0:
				unit.card = CardDB.awakened_id(unit.card)
			unit.tags.append(tag)
	RunRecord._write(path, JSON.stringify(record).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	manager._show_records()
	while manager.current_scene.loading():
		await _frames(1)
	await _frames(4)
	var list: Control = manager.current_scene
	await _shot("polish_records")
	var portraits: Array = list.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("unit"))
	_tap(portraits[0])
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("polish_records_detail")
	manager._show_record(path, manager._show_records)
	await _frames(6)
	var page: Control = manager.current_scene
	portraits = page.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("unit"))
	var awakened: Array = portraits.filter(func(c): return CardDB.is_awakened(c.get_meta("unit")[0]))
	var target: Control = awakened[0] if awakened else portraits[0]
	var unit: Array = target.get_meta("unit")
	page._peek.show_card(unit[0], unit[1], target.get_global_rect(), null, false, {"card": unit[2], "equip": unit[3]})
	await _frames(3)
	await _shot("polish_record_peek")
	page._peek.hide_card()
	_tap(target)
	await create_timer(CardDetail.open_time() + 0.05).timeout
	await _shot("polish_record_detail")
	for detail in page.find_children("*", "CardDetail", true, false):
		detail.free()
	# 每一行里的天赋、事件：弹出天赋的小牌子、事件卡
	var talent_row: Variant = record.rounds.filter(func(r): return r.talents).front()
	var event_row: Variant = record.rounds.filter(func(r): return r.get("event", {}).get("event", "") != "").front()
	if talent_row:
		var badge: Control = page.find_child("Round%d" % talent_row.turn, true, false).find_child("Talents", true, false).get_child(0)
		page.open_popup(badge, RunPlaque.talent_tip([talent_row.talents[0]]))
		await _frames(3)
		await _shot("polish_record_talent")
	if event_row:
		var icon: Control = page.find_child("Round%d" % event_row.turn, true, false).find_child("Event", true, false)
		page.open_popup(icon, page._event_card(event_row.event.event, int(event_row.turn)))
		await _frames(3)
		await _shot("polish_record_event")
	page.close_popup()
