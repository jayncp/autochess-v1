extends "res://tests/page_harness.gd"
## 科研模式的冒烟检查：选卡、放卡、拖动的区域和动作名、细看面板、双击、交换双方、清空、选卡区的觉醒、阵容码；
## 齿轮菜单和 Esc（菜单项、盖着的设置）、战斗中的菜单（不暂停、中途退出）；紧凑模式在设置里切（从齿轮菜单打开）、战斗里跟着。
## 由 smoke_tests.gd 的冒烟流程调用。


func run_all(manager: Node) -> void:
	# 科研模式：选卡、拖放规则；设置阵容 → 开始战斗 → 跳过 → 返回 → 主菜单
	# 紧凑模式只有一个值：在科研模式里（齿轮菜单打开的设置）打开，战斗里也是打开的；战斗里关掉，回到科研模式也是关的
	manager.get_node("MenuScene")._on_test_mode_pressed()
	await _frames(2)
	var sandbox: Node = manager.current_scene
	_expect_compact(sandbox, false, "进入科研模式（默认关）")
	await _check_sandbox(sandbox)
	for slot in [[1, 0, "tiger_man", "lionheart"], [2, 0, "porcupine", "holy_shield"], [2, 1, "fairy", ""]]:
		sandbox.set_unit(slot[0], slot[1], slot[2], slot[3])
	await _check_menu(manager, sandbox)
	await _check_battle_menu(manager, sandbox)
	await _toggle_compact(sandbox)
	_expect_compact(sandbox, true, "在科研模式的设置里打开")
	sandbox._on_start_battle_pressed()
	await _frames(2)
	var battle: Control = manager.get_node("main")
	var first_card: Node = battle.get_node("battle_manager").player_battle_fields[2][0]
	if not battle.compact or not first_card.face.compact:
		failures.append("[smoke-compact] 科研模式里打开了紧凑模式，战斗也应是紧凑卡")
	await _toggle_compact(battle)
	if battle.compact or first_card.face.compact:
		failures.append("[smoke-compact] 战斗里（齿轮菜单打开的设置）关掉，关掉设置时应换成完整卡")
	await _play_battle_and_return(manager)
	_expect_compact(sandbox, false, "战斗里关掉，回到科研模式")
	sandbox._on_back_button_pressed()
	await _frames(2)


## 科研模式：放卡（角色替换角色、装备装到角色身上），拖动的区域和动作名、互换、拖到选卡区移除、空白处放回，点卡打开细看面板，交换双方、清空
func _check_sandbox(sandbox: Node) -> void:
	var expect := func(label: String, side: int, index: int, unit: Array) -> void:
		if sandbox.lineups[side][index] != unit:
			failures.append("[smoke-sandbox] %s：%s 第 %d 位应是 %s，实际 %s" % [label, side, index + 1, unit, sandbox.lineups[side][index]])
	# 右列不压住选卡区，紧凑模式开和关都检查
	for compact in [false, true]:
		GameSettings.compact = compact
		sandbox._layout()
		var column: Rect2 = sandbox.get_node("RightColumn").get_rect()
		if column.end.y > sandbox.get_node("Picker").position.y:
			failures.append("[smoke-layout] 科研模式%s：右列（底边 %d）压住了选卡区（顶边 %d）" % ["紧凑模式" if compact else "", column.end.y, sandbox.get_node("Picker").position.y])
	GameSettings.compact = false
	sandbox._layout()
	# 没有"选中的卡位"了：卡位没有选中的样子，选卡区右上角是"我方 / 对方"
	if sandbox._slots[2][0].get("selected") != null:
		failures.append("[smoke-sandbox] 卡位不应再有选中的样子")
	sandbox.place(2, 0, "tiger")
	expect.call("放角色", 2, 0, ["tiger", ""])
	sandbox.place(2, 0, "iron_sword")
	expect.call("放装备", 2, 0, ["tiger", "iron_sword"])
	sandbox.place(2, 0, "soldier")
	expect.call("换角色，装备保留", 2, 0, ["soldier", "iron_sword"])
	sandbox.place(2, 1, "holy_shield")
	expect.call("空卡位不能放装备", 2, 1, [])
	# 种族只筛角色：勾了种族再切到装备页，装备照常显示；切回角色页种族筛选还在
	var picker: CardPicker = sandbox.get_node("Picker")
	var shown := func() -> Array: return picker._cells.keys().filter(func(id): return picker._cells[id].visible)
	picker._toggle_race("beast")
	picker.set_tab("equipment")
	if shown.call().size() != CardDB.ids("equipment").size():
		failures.append("[smoke-sandbox] 勾了种族后切到装备页，应显示全部 %d 件装备，实际 %d 件" % [CardDB.ids("equipment").size(), shown.call().size()])
	picker.set_tab("character")
	if not shown.call().all(func(id): return "beast" in CardDB.card(id).get("races", [])):
		failures.append("[smoke-sandbox] 切回角色页后应只显示动物")
	picker._toggle_race("beast")
	var board: Node = sandbox.get_node("board")
	var slots: Dictionary = sandbox._slots
	var all_slots: Array = slots[1] + slots[2]
	var picker_point: Vector2 = picker.get_global_rect().position + picker.size * Vector2(0.3, 0.5)
	var blank := Vector2(sandbox.size.x - 20, slots[2][0].global_position.y)
	# 拖动：从选卡区拖出的卡一按下就开始拖动，不留影子（原卡还在选卡区）；角色是空卡位"上场"、有人的"替换"，双方都可以
	board.start_drag_new("soldier")
	if board.layer == null or board.card_being_dragged.visible:
		failures.append("[smoke-sandbox] 从选卡区拖出：应一按下就开始拖动，不留影子")
	var labels := {}
	for i in all_slots.size():
		labels[i] = "ui.drop.replace" if i == 7 else "ui.drop.deploy"
	_expect_zones(board, all_slots, labels, "科研：拖选卡区的角色")
	board.drag_to(blank)
	board.finish_drag()
	expect.call("选卡区的卡松在空白处作废", 2, 1, [])
	board.start_drag_new("holy_shield")
	_expect_zones(board, all_slots, {7: "ui.drop.equip"}, "科研：拖选卡区的装备（只有有角色的卡位）")
	board.drag_to(slots[2][0].global_position)
	board.finish_drag()
	expect.call("选卡区的装备拖到角色身上：换装备", 2, 0, ["soldier", "holy_shield"])
	board.start_drag_new("tiger")
	board.drag_to(slots[2][0].global_position)
	board.finish_drag()
	expect.call("选卡区的角色拖到有人的卡位：替换，装备保留", 2, 0, ["tiger", "holy_shield"])
	sandbox.set_unit(2, 0, "soldier", "iron_sword")
	# 场上的卡：别的卡位"移到这里"、"互换"，选卡区那一排"移除"；松在空白处放回原处
	board.start_drag(slots[2][0].card_in_slot)
	board.drag_to(slots[1][3].global_position)
	labels = {"remove": "ui.drop.remove"}
	for i in all_slots.size():
		if i != 7:
			labels[i] = "ui.drop.move"
	_expect_zones(board, all_slots, labels, "科研：拖场上的卡")
	board.finish_drag()
	expect.call("拖到对方空卡位", 1, 3, ["soldier", "iron_sword"])
	expect.call("原来的卡位空了", 2, 0, [])
	sandbox.set_unit(2, 0, "paladin")
	board.start_drag(slots[2][0].card_in_slot)
	board.drag_to(slots[1][3].global_position)
	board.finish_drag()
	expect.call("互换", 2, 0, ["soldier", "iron_sword"])
	expect.call("互换", 1, 3, ["paladin", ""])
	board.start_drag(slots[1][3].card_in_slot)
	board.drag_to(blank)
	board.finish_drag()
	expect.call("松在空白处放回原处", 1, 3, ["paladin", ""])
	board.start_drag(slots[1][3].card_in_slot)
	board.drag_to(picker_point)
	if board.layer.hot.get("style") != "remove":
		failures.append("[smoke-sandbox] 拖到选卡区那一排应是“移除”")
	board.finish_drag()
	expect.call("拖到选卡区移除", 1, 3, [])
	# 点选卡区的卡：细看面板，没有按钮
	_tap(picker.cell("tiger"))
	var details := sandbox.find_children("*", "CardDetail", true, false)
	if details.size() != 1 or details[0].card_id != "tiger" or not details[0].find_children("*", "UiButton", true, false).is_empty():
		failures.append("[smoke-sandbox] 点选卡区的卡应打开没有按钮的细看面板")
	# 右上角的"我方 / 对方"是一个按钮：点一下换到另一方，再点换回来
	picker.side_toggle.pressed.emit()
	var flipped := [picker.side, picker.side_toggle.side]
	picker.side_toggle.pressed.emit()
	if flipped != [1, 1] or picker.side != 2 or picker.side_toggle.side != 2:
		failures.append("[smoke-sandbox] 点“我方 / 对方”应换到另一方、再点换回来，实际 %s → %s" % [flipped, picker.side])
	# 双击选卡区的角色：放到右上角选的一方的第一个空卡位；切到对方就放到对方；PC 右键同点一下，打开的面板也能双击；装备双击没有作用
	_second_tap(details[0])
	expect.call("双击选卡区的角色", 2, 1, ["tiger", ""])
	picker.set_side(1)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	picker.cell("toad").gui_input.emit(right)
	details = sandbox.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
	if details.size() != 1 or details[0].card_id != "toad":
		failures.append("[smoke-sandbox] 右键选卡区的卡应打开细看面板")
	else:
		_second_tap(details[0])
		expect.call("切到对方，右键打开再双击", 1, 0, ["toad", ""])
	_tap(picker.cell("iron_sword"))
	var equip_detail: CardDetail = sandbox.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())[-1]
	_second_tap(equip_detail)
	if equip_detail.card_id != "" or equip_detail.is_queued_for_deletion() or sandbox.lineups[1][1] != []:
		failures.append("[smoke-sandbox] 双击装备应没有作用")
	equip_detail.free()
	picker.set_side(2)
	sandbox.set_unit(2, 1, "")
	sandbox.set_unit(1, 0, "")
	await _frames(1)
	# 点场上的卡：直接打开细看面板（设为觉醒版、卸下装备、移除）
	board.start_drag(slots[2][0].card_in_slot)
	board.finish_drag()
	details = sandbox.find_children("*", "CardDetail", true, false)
	var actions: Array = details[0].find_children("*", "UiButton", true, false).map(func(b): return b.text) if details.size() == 1 else []
	if actions != ["ui.sandbox.set_awakened", "ui.sandbox.unequip", "ui.sandbox.remove"]:
		failures.append("[smoke-sandbox] 点场上的卡应打开面板（设为觉醒版、卸下装备、移除），实际 %s" % [actions])
	else:
		# 设为觉醒版：直接换这一位，装备、位置不变；再点开是"设为原版"；卸下装备照常
		var press := func(detail: Node, text: String) -> void:
			detail.find_children("*", "UiButton", true, false).filter(func(button): return button.text == text)[0].pressed.emit()
		press.call(details[0], "ui.sandbox.set_awakened")
		expect.call("面板里设为觉醒版", 2, 0, ["soldier_awakened", "iron_sword"])
		await _frames(1)
		board.start_drag(slots[2][0].card_in_slot)
		board.finish_drag()
		details = sandbox.find_children("*", "CardDetail", true, false)
		actions = details[0].find_children("*", "UiButton", true, false).map(func(button): return button.text) if details.size() == 1 else []
		if actions != ["ui.sandbox.set_original", "ui.sandbox.unequip", "ui.sandbox.remove"]:
			failures.append("[smoke-sandbox] 觉醒牌的面板应是设为原版、卸下装备、移除，实际 %s" % [actions])
		else:
			press.call(details[0], "ui.sandbox.unequip")
			expect.call("面板里卸下装备", 2, 0, ["soldier_awakened", ""])
		sandbox.set_unit(2, 0, "soldier", "iron_sword")
	sandbox.swap_sides()
	expect.call("交换双方", 1, 0, ["soldier", "iron_sword"])
	sandbox._on_start_battle_pressed()
	await _frames(2)
	if not sandbox.find_children("*", "Dialog", true, false).is_empty():
		for dialog in sandbox.find_children("*", "Dialog", true, false):
			dialog.queue_free()
	else:
		failures.append("[smoke-sandbox] 我方没有角色时应该提示")
	sandbox.clear_all()
	expect.call("清空全部", 1, 0, [])
	await _check_insert(sandbox)
	await _check_picker_awakened(sandbox)
	await _check_lineup_code(sandbox)


## 插入：双方的队列各自能插。选卡区的角色要这一方有空卡位（满了的一方没有缝），停够了插进去；场上的卡插到自己这一排总能插、
## 往它原来的格让；插到另一方同选卡区的角色（那一方要有空位）；选卡区的装备没有缝。结束时清空
func _check_insert(sandbox: Node) -> void:
	var board: Node = sandbox.get_node("board")
	var slots: Dictionary = sandbox._slots
	var units := func(side: int) -> Array: return sandbox.lineups[side].slice(0, 4).map(func(u): return u[0] if u else "")
	var expect := func(side: int, want: Array, label: String) -> void:
		if units.call(side) != want:
			failures.append("[smoke-sandbox-insert] %s：期望 %s，实际 %s" % [label, want, units.call(side)])
	for i in BoardLayout.SLOTS:
		sandbox.lineups[1][i] = ["toad", ""]
	sandbox.lineups[2][0] = ["tiger", ""]
	sandbox.lineups[2][1] = ["soldier", ""]
	sandbox.refresh()
	board.start_drag_new("holy_shield")
	if _gaps(board) != []:
		failures.append("[smoke-sandbox-insert] 选卡区的装备不应有能插的缝，实际 %s" % [_gaps(board)])
	board.cancel_drag()
	board.start_drag_new("paladin")
	await _dwell(board, _gap_at(board, slots[2], 1))
	if _gaps(board) != [[2, 0], [2, 1]] or board.layer.opened.is_empty():
		failures.append("[smoke-sandbox-insert] 选卡区的角色：只有有空位的一方有缝，停够了滑开，实际 %s" % [_gaps(board)])
	board.finish_drag()
	expect.call(2, ["tiger", "paladin", "soldier", ""], "选卡区的角色插进去")
	sandbox.lineups[1][2] = ["fairy", ""]
	sandbox.refresh()
	board.start_drag(slots[1][2].card_in_slot)
	await _dwell(board, _gap_at(board, slots[1], 0))
	board.finish_drag()
	expect.call(1, ["fairy", "toad", "toad", "toad"], "场上的卡插到自己这一排：满了也能插，往它原来的格让")
	board.start_drag(slots[1][0].card_in_slot)
	await _dwell(board, _gap_at(board, slots[2], 2))
	board.finish_drag()
	expect.call(2, ["tiger", "paladin", "fairy", "soldier"], "场上的卡插到另一方")
	expect.call(1, ["", "toad", "toad", "toad"], "原来的卡位空出来")
	sandbox.clear_all()
	await _frames(1)


## 选卡区的"觉醒"勾选块：角色都显示觉醒版，点开、双击、拖出来的都是觉醒牌；装备不变，装备页没有勾选块；关掉换回原版
func _check_picker_awakened(sandbox: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-awakened] " + text)
	var picker: CardPicker = sandbox.get_node("Picker")
	var board: Node = sandbox.get_node("board")
	var slots: Dictionary = sandbox._slots
	picker.set_side(2)
	picker.awakened_toggle.button_pressed = true
	var cell := picker.cell("soldier")
	if not picker.awakened or cell.get_child(0)._character.get("id") != "soldier_awakened" or picker.cell("iron_sword").get_child(0)._equipment.get("id") != "iron_sword":
		fail.call("切到觉醒后选卡区的角色应显示觉醒版，装备不变")
	# 点一下：细看面板是觉醒版；双击放上去的是觉醒牌
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.global_position = cell.get_global_rect().get_center()
	cell.gui_input.emit(click)
	var up: InputEventMouseButton = click.duplicate()
	up.pressed = false
	cell.gui_input.emit(up)
	var details := sandbox.find_children("*", "CardDetail", true, false)
	if details.size() != 1 or details[0].card_id != "soldier_awakened":
		fail.call("切到觉醒后点选卡区的角色应打开觉醒版的面板")
	else:
		_second_tap(details[0])
		if sandbox.lineups[2][0] != ["soldier_awakened", ""]:
			fail.call("切到觉醒后双击放上去的应是觉醒牌，实际 %s" % [sandbox.lineups[2][0]])
	# 往上拖：拖出来的是觉醒牌，放到卡位上也是
	cell.gui_input.emit(click)
	var motion := InputEventMouseMotion.new()
	motion.global_position = click.global_position + Vector2(0, -60)
	cell.gui_input.emit(motion)
	if board.card_being_dragged == null or board.card_being_dragged.picked != "soldier_awakened" \
			or board.card_being_dragged.face._character.get("id") != "soldier_awakened":
		fail.call("切到觉醒后从选卡区拖出来的应是觉醒牌")
	else:
		board.drag_to(slots[2][1].global_position)
		board.finish_drag()
		if sandbox.lineups[2][1] != ["soldier_awakened", ""]:
			fail.call("拖到卡位上的应是觉醒牌，实际 %s" % [sandbox.lineups[2][1]])
	var drop: InputEventMouseButton = up.duplicate()
	drop.global_position = motion.global_position
	cell.gui_input.emit(drop)
	picker.set_tab("equipment")
	if picker.variant_toggle.visible:
		fail.call("装备页不应有觉醒勾选块")
	picker.set_tab("character")
	picker.awakened_toggle.button_pressed = false
	if cell.get_child(0)._character.get("id") != "soldier":
		fail.call("关掉觉醒应换回原版")
	sandbox.clear_all()
	await _frames(1)


## 科研模式的阵容码：打开时是选卡区右上角选的那一方；复制、清空、再导入，阵容和原来一样；导入到已有阵容的一方先确认；
## 带问题的文字：认不出的卡位空着，说明列在文本框下面；一个角色都认不出时不导入；切换一方；点框外、右上角的叉都能关闭
func _check_lineup_code(sandbox: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-lineup-code] " + text)
	var dialogs := func(panel: Node) -> Array: return panel.find_children("*", "Dialog", true, false)
	var lineup := [["parrot", "lionheart"], ["soldier", ""], ["soldier", ""], ["clockwork_witch", "iron_sword"], [], [], []]
	sandbox.lineups[2] = lineup.duplicate(true)
	var picker: CardPicker = sandbox.get_node("Picker")
	picker.set_side(2)
	var panel: LineupCodePanel = sandbox.open_lineup_code()
	var code := panel.code
	if panel.side != 2 or code != "鹦鹉+狮心 / 士兵 / 士兵 / 千机魔女+铁剑":
		fail.call("打开时应是我方现在的阵容，实际第 %d 方：%s" % [panel.side, code])
	panel.close()
	sandbox.clear_all()
	panel = sandbox.open_lineup_code()
	if panel.code != "":
		fail.call("没有角色时文本框应是空的，实际 %s" % panel.code)
	panel.code = code
	panel.import_code()
	await _frames(1)
	if sandbox.lineups[2] != lineup:
		fail.call("复制、清空、再导入后应和原来一样，实际 %s" % [sandbox.lineups[2]])
	if is_instance_valid(panel):
		fail.call("没有问题时导入后应关掉面板")

	panel = sandbox.open_lineup_code()
	panel.code = "老虎/士宾/士兵"
	panel.import_code()
	if dialogs.call(panel).size() == 1:
		dialogs.call(panel)[0]._close(false)
	else:
		fail.call("导入到已有阵容的一方应先确认")
	await _frames(1)
	if sandbox.lineups[2] != lineup:
		fail.call("取消后阵容应不变")
	panel.import_code()
	for dialog in dialogs.call(panel):
		dialog._close(true)
	await _frames(1)
	var partial := [["tiger", ""], [], ["soldier", ""], [], [], [], []]
	if sandbox.lineups[2] != partial:
		fail.call("认不出的卡位应空着，实际 %s" % [sandbox.lineups[2]])
	if panel.code != "老虎 / 士兵" or panel._notes.text != tr("ui.lineup_code.unknown") % [2, "士宾"]:
		fail.call("导入后文本框应是标准写法、下面列出说明，实际 %s；%s" % [panel.code, panel._notes.text])

	panel.code = "你好"
	panel.import_code()
	if not dialogs.call(panel).is_empty() or sandbox.lineups[2] != partial:
		fail.call("一个角色都认不出时应不问、不导入")
	if panel._notes.text != "\n".join([tr("ui.lineup_code.nothing"), tr("ui.lineup_code.unknown") % [1, "你好"]]):
		fail.call("一个角色都认不出时应提示并列出不认识的名字，实际 %s" % panel._notes.text)

	panel.set_side(1)
	panel.code = code
	panel.import_code()
	await _frames(1)
	if sandbox.lineups[1] != lineup or sandbox.lineups[2] != partial:
		fail.call("切到对方导入，应只改对方")
	picker.set_side(1)
	panel = sandbox.open_lineup_code()
	if panel.side != 1 or panel.code != code:
		fail.call("选卡区切到对方时应打开对方，实际第 %d 方：%s" % [panel.side, panel.code])
	picker.set_side(2)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	panel._gui_input(click)
	await _frames(1)
	if is_instance_valid(panel):
		fail.call("点框外应关掉面板")
	panel = sandbox.open_lineup_code()
	panel._close.pressed.emit()
	await _frames(1)
	if is_instance_valid(panel):
		fail.call("点右上角的叉应关掉面板")
	sandbox.clear_all()


## 齿轮菜单和 Esc：齿轮在右上角；Esc 先关面板，再开菜单、关菜单；菜单 → 设置盖在上面，Esc 关掉设置回到菜单，阵容还在
func _check_menu(manager: Node, page: Control) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-menu] " + text)
	var menus := func() -> Array: return page.find_children("*", "GameMenu", true, false).filter(func(m): return not m.is_queued_for_deletion())
	var gear: Button = page.get_node("Gear")
	if gear.get_global_rect().end.x < page.size.x - 40 or gear.get_global_rect().position.y > 40:
		fail.call("齿轮应在右上角，实际 %s" % gear.get_global_rect())
	# 手机上只有图标的按钮点击范围是 110（图形 66 不变），PC 上就是图形
	var touch := global_var.touch
	for on in [true, false]:
		global_var.touch = on
		var probe := HitButton.make(GameMenu.GEAR, 66)
		probe.size = Vector2(66, 66)
		if probe._has_point(Vector2(-20, 33)) != on or probe._has_point(Vector2(-30, 33)):
			fail.call("%s 上图标按钮的点击范围不对" % ("手机" if on else "PC"))
		probe.free()
	global_var.touch = touch
	var lineups: Dictionary = page.lineups.duplicate(true)
	CardDetail.open(page, "soldier", "")
	manager.back()
	await _frames(1)
	if not page.find_children("*", "CardDetail", true, false).is_empty() or not menus.call().is_empty():
		fail.call("有面板时 Esc 应只关面板")
	manager.back()
	if menus.call().size() != 1:
		fail.call("没有面板时 Esc 应打开菜单")
		return
	var menu: GameMenu = menus.call()[0]
	var items: Array = menu.find_children("*", "UiButton", true, false).map(func(b): return b.text)
	if items != ["ui.game_menu.continue", "ui.menu.settings", "ui.game_menu.exit"]:
		fail.call("科研模式的菜单项应是 继续、设置、退出，实际 %s" % [items])
	menu.find_child("Settings", true, false).pressed.emit()
	var layers := page.find_children("SettingsLayer", "", true, false)
	if layers.size() != 1 or menu.visible:
		fail.call("菜单里的设置应盖在当前页面上面打开，菜单藏起来")
	else:
		var settings: SettingsScene = layers[0].get_child(0)
		if settings.get_node("Background").visible or manager.current_scene != page:
			fail.call("盖着的设置不应换场景、不应有自己的背景")
		var speed := GameSettings.speed
		settings.set_speed(2.0)
		settings.set_speed(speed)
		manager.back()
		await _frames(1)
		if is_instance_valid(layers[0]) or menus.call().size() != 1 or not menu.visible:
			fail.call("Esc 应先关掉设置、回到菜单")
	manager.back()
	await _frames(1)
	if not menus.call().is_empty():
		fail.call("再按 Esc 应关掉菜单")
	if page.lineups != lineups:
		fail.call("开关菜单和设置后阵容应不变")
	gear.pressed.emit()
	menu = menus.call()[0] if menus.call().size() == 1 else null
	if menu == null:
		fail.call("点齿轮应打开菜单")
		return
	menu.find_child("Continue", true, false).pressed.emit()
	await _frames(1)
	if not menus.call().is_empty():
		fail.call("“继续”应关掉菜单")


## 战斗中打开菜单：回放照常推进（不暂停）；菜单里"退出"中途回到开战前的页面，不报错
func _check_battle_menu(manager: Node, page: Control) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-battle-menu] " + text)
	page._on_start_battle_pressed()
	await _frames(2)
	var battle: Control = manager.get_node("main")
	var battle_manager: Node = battle.get_node("battle_manager")
	battle_manager.battle_speed = 2.0
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	var menu: GameMenu = battle.open_menu()
	var shown := func() -> Array: return [battle.get_node("%PhaseLabel").text, battle.get_node("%Sub").text, battle_manager.winner]
	var before: Array = shown.call()
	await runner.create_timer(1.5).timeout
	if runner.paused or shown.call() == before:
		fail.call("菜单打开时战斗应照常推进，实际停在 %s" % [before])
	var layer := menu.open_settings()
	await runner.create_timer(0.3).timeout
	layer.close()
	await _frames(1)
	if battle_manager.winner != 0:
		fail.call("测试要在战斗中途返回，战斗已经结束了（调慢速度）")
	menu.find_child("Exit", true, false).pressed.emit()
	await _frames(3)
	if manager.has_node("main") or not page.visible or manager.current_scene != page:
		fail.call("菜单里的“退出”应回到开战前的页面")
