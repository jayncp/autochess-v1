extends "res://tests/page_harness.gd"
## 图鉴的冒烟检查：筛选、排序、搜索、觉醒的切换、点卡放大；快看（长按、悬停、Shift 换形态）；细看面板（组成、看单张、按钮、关闭、
## 原版和觉醒后的切换、未知的牌）。由 smoke_tests.gd 的冒烟流程调用。


func run_all(manager: Node) -> void:
	# 图鉴：筛选、排序、点卡放大、快看
	manager.get_node("MenuScene")._on_book_mode_pressed()
	await _frames(2)
	_check_book(manager.current_scene)
	await _check_peek(manager.current_scene._peek)
	await _check_detail(manager.current_scene)
	var book_menu: GameMenu = manager.current_scene.open_menu()
	var book_items: Array = book_menu.find_children("*", "UiButton", true, false).map(func(b): return b.text)
	if book_items != ["ui.game_menu.continue", "ui.menu.settings", "ui.common.back"]:
		failures.append("[smoke-menu] 图鉴的菜单应没有紧凑模式，实际 %s" % [book_items])
	book_menu.close()
	await _frames(2)
	manager.current_scene._on_back_button_pressed()
	await _frames(2)


## 图鉴的筛选：组内满足任一，组间同时满足；排序；点卡放大
func _check_book(book: Node) -> void:
	# 布局：侧栏不被内容撑宽、不压住顶栏和网格；排序、重置筛选在网格的截断线以上
	var rail: Control = book.get_node("Rail")
	var scroll: Control = book.get_node("Scroll")
	if rail.get_rect().end.x > book.get_node("Head").position.x or rail.get_rect().end.x > scroll.position.x:
		failures.append("[smoke-book] 侧栏宽 %d，压住了顶栏或网格" % rail.size.x)
	for button in [book.get_node("%Sort"), book.get_node("Head/Reset")]:
		if button.get_global_rect().end.y > scroll.global_position.y:
			failures.append("[smoke-book] %s 的下边 %d 低于网格的截断线 %d" % [button.name, button.get_global_rect().end.y, scroll.global_position.y])
	var cards: Array = CardDB.all().values()
	var expect := func(label: String, filter: Callable) -> void:
		var count := cards.filter(filter).size()
		if book.shown.size() != count:
			failures.append("[smoke-book] %s 应有 %d 张，实际 %d 张" % [label, count, book.shown.size()])
	book.toggle_filter("types", "character")
	expect.call("只看装备", func(c): return c.type == "equipment")
	book.toggle_filter("types", "character")
	book.toggle_filter("stars", 2)
	expect.call("2★", func(c): return c.star == 2)
	book.toggle_filter("stars", 1)
	expect.call("1★ 或 2★", func(c): return c.star in [1, 2])
	book.toggle_filter("races", "elf")
	expect.call("1★ 或 2★，且是精灵", func(c): return c.star in [1, 2] and "elf" in c.get("races", []))
	book.reset_filters()
	book.toggle_filter("special", "shelter")
	expect.call("庇护", func(c): return c.get("special_skills") is Dictionary and c.special_skills.has("shelter"))
	book.reset_filters()
	book.set_search("集结")
	if book.shown.is_empty():
		failures.append("[smoke-book] 搜索“集结”应有结果")
	book.reset_filters()
	book.set_sort("strength")
	var strengths: Array = book.shown.map(func(id): return CardDB.card(id).get("strength", 0))
	if strengths[0] != strengths.max():
		failures.append("[smoke-book] 按战斗力排序，第一张应是最高的")
	var detail: CardDetail = book.open_detail("porcupine")
	if book.find_children("*", "CardDetail", true, false).size() != 1:
		failures.append("[smoke-book] 点卡应该打开细看面板")
	detail.close()
	# "觉醒"勾选块：角色显示觉醒版，搜索、排序按觉醒后的；装备不变；点开是觉醒版；关掉换回来
	book.set_search("两次")
	var before: Array = book.shown.duplicate()
	book.awakened_toggle.button_pressed = true
	if not book.awakened or "forest_archer" in before or "forest_archer" not in book.shown:
		failures.append("[smoke-book] 切到觉醒后应按觉醒后的文字搜索（“两次”找得到密林射手），实际 %s → %s" % [before, book.shown])
	book.reset_filters()
	if book._cells["soldier"].get_child(0)._character.get("id") != "soldier_awakened" or book._cells["iron_sword"].get_child(0)._equipment.get("id") != "iron_sword":
		failures.append("[smoke-book] 切到觉醒后角色应显示觉醒版，装备不变")
	book.set_sort("strength")
	strengths = book.shown.map(func(id): return CardDB.card(CardDB.form(id, true)).get("strength", 0))
	if strengths[0] != strengths.max() or strengths.max() == CardDB.all().values().map(func(c): return c.get("strength", 0)).max():
		failures.append("[smoke-book] 切到觉醒后应按觉醒后的战斗力排序")
	book.set_sort("no")
	detail = book.open_detail("soldier")
	if detail.card_id != "soldier_awakened" or not detail.awakened_form:
		failures.append("[smoke-book] 切到觉醒后点开应是觉醒版，实际 %s" % detail.card_id)
	detail.close()
	book.awakened_toggle.button_pressed = false
	if book._cells["soldier"].get_child(0)._character.get("id") != "soldier":
		failures.append("[smoke-book] 关掉觉醒应换回原版")


## 快看：长按到时间才出现，松开时报告是长按（不算点一下）；短按不出现；PC 悬停停一会儿才出现，移开消失
func _check_peek(peek: CardPeek) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-peek] " + text)
	var anchor := Rect2(800, 500, 250, 350)
	peek.press_on("soldier", "", anchor)
	await runner.create_timer(CardPeek.LONG_PRESS / 2).timeout
	if peek.visible or peek.press_off():
		fail.call("按住不到 %s 秒就松开：不应出现、不算长按" % CardPeek.LONG_PRESS)
	peek.press_on("soldier", "iron_sword", anchor)
	await runner.create_timer(CardPeek.LONG_PRESS + 0.1).timeout
	if not peek.visible:
		fail.call("长按 %s 秒后应出现" % CardPeek.LONG_PRESS)
	if not peek.press_off() or peek.visible:
		fail.call("长按后松开应消失，并报告是长按")
	var touch := global_var.touch
	global_var.touch = false
	peek.hover_on("soldier", "", anchor)
	if peek.visible:
		fail.call("悬停应等 %s 秒再出现" % CardPeek.HOVER_DELAY)
	await runner.create_timer(CardPeek.HOVER_DELAY + 0.1).timeout
	if not peek.visible:
		fail.call("悬停 %s 秒后应出现" % CardPeek.HOVER_DELAY)
	peek.cancel()
	if peek.visible:
		fail.call("移开应消失")
	# PC 上按住 Shift：临时显示另一种形态（原版的显示觉醒后，觉醒的显示原版），松开换回来
	var shift := func(pressed: bool) -> void:
		var key := InputEventKey.new()
		key.keycode = KEY_SHIFT
		key.pressed = pressed
		Input.parse_input_event(key)
		Input.flush_buffered_events()
	for id in ["soldier", "soldier_awakened"]:
		peek.show_card(id, "", anchor)
		shift.call(true)
		var held: String = peek._face._character.get("id", "")
		shift.call(false)
		if held != CardDB.form(id, not CardDB.is_awakened(id)) or peek._face._character.get("id") != id:
			fail.call("%s：按住 Shift 应显示另一种形态、松开换回来，实际 %s、%s" % [id, held, peek._face._character.get("id")])
	peek.hide_card()
	global_var.touch = true
	peek.hover_on("soldier", "", anchor)
	await runner.create_timer(CardPeek.HOVER_DELAY + 0.1).timeout
	if peek.visible:
		fail.call("手机上悬停（触摸模拟的鼠标经过）不应出现")
	global_var.touch = touch


## 细看面板：带装备的角色有"组成"，点小卡看单张、返回；按钮先关面板再执行；点框外、叉、Esc 关闭；打开时快看消失
func _check_detail(page: Control) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-detail] " + text)
	var release := func(target: Control) -> void:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		target.gui_input.emit(click)
	var pressed := []
	var detail := CardDetail.open(page, "tiger_man", "war_banner", {"actions": [CardDetail.Action.new("ui.sandbox.remove", func(): pressed.append(1))]})
	await _frames(1)
	var part: Control = detail.find_child("Part_war_banner", true, false)
	if part == null or detail.find_child("Part_tiger_man", true, false) == null:
		fail.call("带装备的角色应有组成：角色、装备两张小卡")
		detail.close()
		return
	release.call(part)
	if detail.single != "war_banner" or detail._big._character or detail._big._equipment.get("id") != "war_banner":
		fail.call("点装备的小卡应看单张装备，实际 %s" % detail.single)
	if not detail.find_children("*", "UiButton", true, false).is_empty():
		fail.call("看单张时不应有动作按钮")
	detail.show_single("")
	await _frames(1)
	if detail._big._character.get("id") != "tiger_man" or detail._big._equipment.get("id") != "war_banner":
		fail.call("返回后应看合起来的那张")
	var buttons := detail.find_children("*", "UiButton", true, false)
	if buttons.size() != 1:
		fail.call("应有 1 个动作按钮，实际 %d 个" % buttons.size())
	else:
		buttons[0].pressed.emit()
		await _frames(1)
		if pressed != [1] or is_instance_valid(detail):
			fail.call("点动作按钮应先关面板再执行")
	# 点框外、右上角的叉关闭；单张没有组成
	detail = CardDetail.open(page, "soldier", "")
	if detail.find_child("Part_soldier", true, false) != null:
		fail.call("单张不应有组成")
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	detail._gui_input(outside)
	await _frames(1)
	if is_instance_valid(detail):
		fail.call("点框外应关掉面板")
	detail = CardDetail.open(page, "", "iron_sword")
	var peek: CardPeek = page.find_children("*", "CardPeek", true, false)[0]
	peek.show_card("soldier", "", Rect2(800, 500, 250, 350))
	if peek.visible:
		fail.call("面板开着时不应出现快看")
	var close: Button = detail.find_children("*", "Button", true, false).filter(func(b): return b.icon == Dialog.CLOSE_ICON)[0]
	close.pressed.emit()
	await _frames(1)
	if is_instance_valid(detail):
		fail.call("点右上角的叉应关掉面板")
	# 有觉醒版的角色：大卡上方"原版 / 觉醒后"，打开时是这张牌本来的形态；切到觉醒后多"觉醒：变了什么"，点大卡也切，只是预览；
	# 看单张的装备、单独的装备没有切换；觉醒牌打开时是觉醒后
	detail = CardDetail.open(page, "soldier", "iron_sword")
	await _frames(1)
	if not detail.above_card.visible or detail.awakened_form or detail.change.visible:
		fail.call("有觉醒版的角色应有切换，打开时是原版、没有变了什么")
	detail._forms[true].pressed.emit()
	var lines: Array = detail.change.get_child(1).get_children().map(func(l): return l.text) if detail.change.get_child_count() > 1 else []
	if detail._big._character.get("id") != "soldier_awakened" or detail.card_id != "soldier" or not detail.change.visible \
			or lines != load_card.awakening_changes("soldier"):
		fail.call("切到觉醒后大卡应是觉醒版、列出变了什么（%s），打开的牌不变；实际 %s、%s" % [load_card.awakening_changes("soldier"), detail._big._character.get("id"), lines])
	release.call(detail._big.get_parent())
	if detail.awakened_form or detail._big._character.get("id") != "soldier" or detail._forms[true].button_pressed:
		fail.call("点大卡应切回原版")
	detail.show_single("iron_sword")
	if detail.above_card.visible:
		fail.call("看单张的装备时不应有切换")
	detail.close()
	detail = CardDetail.open(page, "", "iron_sword")
	if detail.above_card.visible:
		fail.call("装备不应有切换")
	detail.close()
	detail = CardDetail.open(page, "soldier_awakened", "")
	await _frames(1)
	if not detail.awakened_form or not detail.change.visible or not detail._forms[true].button_pressed:
		fail.call("觉醒牌打开时应是觉醒后")
	detail.close()
	# 未知的牌：未知的角色、单独的未知装备打不开，也没有快看；角色已知、装备未知的照常打开，组成里的装备点不开
	var U := CardFace.UNKNOWN
	if CardDetail.open(page, U, "") != null or CardDetail.open(page, U, U) != null or CardDetail.open(page, "", U) != null:
		fail.call("未知的牌不应打开面板")
	peek.show_card(U, "", Rect2(800, 500, 250, 350))
	if peek.visible:
		fail.call("未知的牌不应有快看")
	peek.show_card("soldier", U, Rect2(800, 500, 250, 350))
	if not peek.visible:
		fail.call("角色已知、装备未知的应有快看")
	peek.hide_card()
	detail = CardDetail.open(page, "soldier", U)
	part = detail.find_child("Part_unknown", true, false) if detail else null
	if part == null:
		fail.call("角色已知、装备未知时应打开面板，组成里有问号")
	else:
		release.call(part)
		if detail.single != "":
			fail.call("组成里未知的装备不应能看单张")
		if detail._gloss.get_child_count() != CardDetail.card_terms(CardDB.card("soldier")).size():
			fail.call("装备未知时说明应只有角色的")
		detail.close()
