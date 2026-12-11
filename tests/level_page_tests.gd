extends "res://tests/page_harness.gd"
## 闯关的冒烟检查：关卡选择（同时只展开一个、点头像细看）、布阵的交互规则（拖动的区域和动作名、取消、互换、拆开回手、整理手牌）、
## 布阵的细看面板（上场、拆开、回手牌、双击）、手牌的排法（8 张、12 张）、悬停；两关各打一次、通关记录；设置里清除闯关记录。
## 由 smoke_tests.gd 的冒烟流程调用。

## 能打赢的摆法（冒烟用例里关卡的解），冒烟流程用它记通关。猪突猛进在数值校正后没有解（待重做），用虎虎生风
const WINNING := {"tiger_gale": [["tiger_man", "lionheart"], ["half_elf", "venom_fang"], ["shield_guard", ""], ["tiger_man", ""]]}


func run_all(manager: Node) -> void:
	# 闯关（单人模式的选择框里点闯关）：展开关卡详情；第一关检查布阵交互规则；两关各布阵一次 → 开始战斗 → 返回
	await _open_levels(manager)
	_check_level_select(manager.current_scene)
	manager.current_scene.enter_level(LevelDB.all().keys()[0])
	await runner.create_timer(0.3).timeout  # 等手牌入场动画
	await _check_lineup_rules(manager)
	await _check_setup_detail(manager.current_scene)
	_check_hand(manager.current_scene)
	await _check_hover(manager.current_scene)
	manager.current_scene._on_back_button_pressed()
	await _frames(2)
	# 紧凑模式是记住的值；在布阵的菜单里切换，打完回来还是切过的；赢了才记通关（WINNING 里的关用能赢的摆法）
	for level_id in LevelDB.all():
		manager.current_scene.enter_level(level_id)
		await runner.create_timer(0.3).timeout
		var setup: Node = manager.current_scene
		_expect_compact(setup, GameSettings.compact, "进入构筑阶段")
		var column: Rect2 = setup.get_node("RightColumn").get_rect()
		if setup.get_node("player_hand")._top < column.end.y:
			failures.append("[smoke-layout] 紧凑模式下手牌（顶边 %d）压住了右列（底边 %d）" % [setup.get_node("player_hand")._top, column.end.y])
		var slots: Array = setup.get_node("player_card_slots").get_children()
		if WINNING.has(level_id):
			for i in WINNING[level_id].size():
				for id in WINNING[level_id][i]:
					if id:
						_place(setup, _hand_card(setup, id), slots[i])
		else:
			var hand: Array = setup.get_node("player_hand").player_hand.duplicate()
			var chars := hand.filter(func(card): return card.card_id != "")
			for i in chars.size():
				_place(setup, chars[i], slots[i])
		_toggle_compact(setup)
		var compact_now := GameSettings.compact
		setup._on_start_battle_pressed()
		var winner: int = await _play_battle_and_return(manager)
		_expect_compact(setup, compact_now, "从战斗回到构筑阶段")
		if SaveData.is_cleared(level_id) != (winner == 2):
			failures.append("[smoke-records] %s：胜负 %d，通关记录 %s" % [level_id, winner, SaveData.is_cleared(level_id)])
		setup._on_back_button_pressed()
		await _frames(2)
	if not SaveData.is_cleared(WINNING.keys()[0]):
		failures.append("[smoke-records] 打赢了应记通关")
	_check_cleared_tiles(manager.current_scene, "打完之后")
	manager.current_scene._on_back_button_pressed()
	await _frames(2)

	# 设置：清除闯关记录（确认框点"确定"），关卡选择不再显示已通关
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(2)
	var settings: Node = manager.current_scene
	settings.clear_records()
	await _frames(1)
	var dialogs := settings.find_children("*", "Dialog", true, false)
	if dialogs.size() == 1:
		dialogs[0]._close(true)
	else:
		failures.append("[smoke-settings] 清除闯关记录应弹确认框")
	await _frames(1)
	if LevelDB.all().keys().any(func(id): return SaveData.is_cleared(id)) or not settings._clear.disabled:
		failures.append("[smoke-settings] 清除后不应还有通关记录")
	settings._on_back_button_pressed()
	await _frames(2)
	await _open_levels(manager)
	_check_cleared_tiles(manager.current_scene, "清除之后")
	manager.current_scene._on_back_button_pressed()
	await _frames(2)
	for box in manager.find_children("*", "SoloSelect", true, false):
		box.close()
	await _frames(1)


## 关卡选择：同时只展开一个关卡，详情里是它的敌方阵容
func _check_level_select(select: Node) -> void:
	_check_corners(select, select.get_node("Head/BackButton"), "[smoke-levels] 关卡选择")
	var ids: Array = LevelDB.all().keys()
	for id in [ids[0], ids[-1]]:
		select.toggle_level(id)
		var portraits := select.find_children("*", "UnitPortrait", true, false)
		if portraits.size() != LevelDB.level(id).enemy.size():
			failures.append("[smoke-levels] 展开 %s 应显示 %d 个敌方单位，实际 %d 个" % [id, LevelDB.level(id).enemy.size(), portraits.size()])
	# 点头像（按下又松开）：细看面板是这个单位（带装备的是合起来的）；点装备圈是单独的装备
	var portrait: UnitPortrait = select.find_children("*", "UnitPortrait", true, false).filter(func(u): return u.ring != null)[0]
	for target in [[portrait.head, portrait.card_id, portrait.equip_id], [portrait.ring, "", portrait.equip_id]]:
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			target[0].gui_input.emit(click)
		var details := select.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		if details.size() != 1 or [details[0].card_id, details[0].equip_id] != [target[1], target[2]]:
			failures.append("[smoke-levels] 点头像或装备圈应打开 %s" % [target.slice(1)])
		for detail in details:
			detail.close()
	select.toggle_level(ids[-1])
	if not select.find_children("*", "UnitPortrait", true, false).is_empty():
		failures.append("[smoke-levels] 再点一次应该收起详情")


## 布阵交互规则（docs/design/ui.md 5.1），用第一关的手牌：
## 秃鹫、食人花、半精灵人、虎人、战旗、尖刺拳套
func _check_lineup_rules(manager: Node) -> void:
	var setup: Node = manager.current_scene
	var s: Array = setup.get_node("player_card_slots").get_children()
	setup._on_start_battle_pressed()
	await _frames(1)
	if manager.has_node("main"):
		failures.append("[smoke-lineup] 一个角色都没上场也开始了战斗")
	for dialog in setup.find_children("*", "Dialog", true, false):
		dialog._close(true)
	await _frames(1)
	# 拖动：移动超过点一下的距离才打开拖动层；能放的卡位写着动作名；右键、Esc 取消，放回手牌
	var cards: Node = setup.get_node("advanced_card_manager")
	var dragged := _hand_card(setup, "vulture")
	cards.start_drag(dragged)
	if cards.layer != null:
		failures.append("[smoke-drag] 还没移动就打开了拖动层")
	cards.drag_to(s[0].global_position)
	var deploy_all := {"hand": "ui.drop.hand"}
	for i in s.size():
		deploy_all[i] = "ui.drop.deploy"
	_expect_zones(cards, s, deploy_all, "闯关：拖手牌的角色，队列空着")
	if cards.layer.hot.get("target") != s[0] or dragged.modulate.a >= 1:
		failures.append("[smoke-drag] 指针所在的卡位应发光，原卡留下半透明的影子")
	cards.cancel_drag()
	await _frames(1)
	if cards.layer != null or dragged not in setup.get_node("player_hand").player_hand or dragged.modulate != Color.WHITE:
		failures.append("[smoke-drag] 取消拖动后应关掉拖动层，卡回到手牌")
	cards.start_drag(dragged)
	cards.drag_to(s[2].global_position)
	manager.back()
	await _frames(1)
	if cards.card_being_dragged != null or dragged not in setup.get_node("player_hand").player_hand or Modal.top(runner) != null:
		failures.append("[smoke-drag] 拖动中 Esc 应先取消拖动，不打开菜单")
	cards.start_drag(_hand_card(setup, "war_banner"))
	cards.drag_to(s[0].global_position)
	_expect_zones(cards, s, {"hand": "ui.drop.hand"}, "闯关：拖装备，队列空着（空卡位不亮）")
	cards.cancel_drag()
	var steps := [
		["war_banner", 0, [[]], "装备不能单独上场"],
		["vulture", 0, [["vulture", ""]], "角色放入空格"],
		["maneater", 1, [["vulture", ""], ["maneater", ""]], "角色放入空格"],
		["war_banner", 0, [["vulture", "war_banner"], ["maneater", ""]], "装备拖到角色上：合并"],
		["spiked_gauntlet", 0, [["vulture", "spiked_gauntlet"], ["maneater", ""]], "装备拖到已合并的卡上：换装备"],
		[1, 0, [["maneater", ""], ["vulture", "spiked_gauntlet"]], "场上互换"],
		["half_elf", 0, [["half_elf", ""], ["vulture", "spiked_gauntlet"]], "手牌占位"],
		[1, -1, [["half_elf", ""], []], "拖到格子以外：拆开回手"],
		[0, 0, [["half_elf", ""], []], "拖回原来的格子：不变"],
	]
	for step in steps:
		var card = s[step[0]].card_in_slot if step[0] is int else _hand_card(setup, step[0])
		_place(setup, card, s[step[1]] if step[1] >= 0 else null)
		await _frames(1)
		var got := []
		for i in step[2].size():
			var c = s[i].card_in_slot
			got.append([c.card_id, c.equip_id] if c else [])
		if got != step[2]:
			failures.append("[smoke-lineup] %s：期望 %s，实际 %s" % [step[3], step[2], got])
	for id in ["war_banner", "maneater", "vulture", "spiked_gauntlet"]:
		if _hand_card(setup, id) == null:
			failures.append("[smoke-lineup] %s 应该回到手牌" % id)
	# 区域和动作名：第 1 位半精灵人。手牌的角色：有人"替换"、空的"上场"；装备：只有有人的"装备"；场上的卡：别的卡位"移到这里"、"互换"，原来的卡位不亮
	var labels := {"hand": "ui.drop.hand", 0: "ui.drop.replace"}
	for i in range(1, s.size()):
		labels[i] = "ui.drop.deploy"
	cards.start_drag(_hand_card(setup, "maneater"))
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, labels, "闯关：拖手牌的角色")
	cards.cancel_drag()
	cards.start_drag(_hand_card(setup, "spiked_gauntlet"))
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, {"hand": "ui.drop.hand", 0: "ui.drop.equip"}, "闯关：拖手牌的装备")
	cards.cancel_drag()
	_place(setup, _hand_card(setup, "maneater"), s[3])
	labels = {"hand": "ui.drop.hand", 3: "ui.drop.swap"}
	for i in range(1, s.size()):
		if i != 3:
			labels[i] = "ui.drop.move"
	cards.start_drag(s[0].card_in_slot)
	cards.drag_to(s[1].global_position)
	_expect_zones(cards, s, labels, "闯关：拖场上的卡")
	cards.drag_to(cards.player_hand_reference.row_rect().get_center())
	cards.finish_drag()
	await _frames(1)
	if s[0].card_in_slot != null or _hand_card(setup, "half_elf") == null:
		failures.append("[smoke-lineup] 场上的卡拖到手牌那一排应回手")
	_place(setup, s[3].card_in_slot, null)
	_place(setup, _hand_card(setup, "half_elf"), s[0])
	# 整理手牌：按图鉴的默认顺序（卡牌序号）
	var hand: Node = setup.get_node("player_hand")
	hand.sort_hand()
	var numbers: Array = hand.player_hand.map(func(c): return CardDB.card(c.card_id if c.card_id else c.equip_id).no)
	var sorted := numbers.duplicate()
	sorted.sort()
	if numbers != sorted:
		failures.append("[smoke-lineup] 整理手牌后应按序号排列，实际 %s" % [numbers])


## 闯关布阵的细看面板（接着 _check_lineup_rules：第 1 位半精灵人，其余空着）：
## 手牌的角色"上场"到第一个空卡位，带装备的多一个"拆开"；场上的卡"回手牌"；对方的卡没有按钮；没有空位时"上场"灰掉
func _check_setup_detail(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-setup-detail] " + text)
	var cards: Node = setup.get_node("advanced_card_manager")
	var s: Array = setup.get_node("player_card_slots").get_children()
	# 点一下：按下又松开、没动
	var tap := func(card: Node) -> CardDetail:
		if cards.can_pick(card):
			cards.start_drag(card)
			cards.finish_drag()
		else:
			cards.tap_card(card)
		var open := setup.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		return open[0] if open.size() == 1 else null
	var buttons := func(detail: CardDetail) -> Dictionary:
		var found := {}
		for button in detail.find_children("*", "UiButton", true, false):
			found[button.text] = button
		return found
	var detail: CardDetail = tap.call(_hand_card(setup, "vulture"))
	if detail == null:
		fail.call("点手牌应打开细看面板")
		return
	var found: Dictionary = buttons.call(detail)
	if found.keys() != ["ui.level_setup.deploy"] or found["ui.level_setup.deploy"].disabled:
		fail.call("手牌的角色应只有可以按的“上场”，实际 %s" % [found.keys()])
		detail.close()
		return
	found["ui.level_setup.deploy"].pressed.emit()
	await _frames(1)
	if s[1].card_in_slot == null or s[1].card_in_slot.card_id != "vulture":
		fail.call("“上场”应放到第一个空卡位（第 2 位）")
		return
	detail = tap.call(s[1].card_in_slot)
	found = buttons.call(detail)
	if found.keys() != ["ui.level_setup.to_hand"]:
		fail.call("场上的卡应只有“回手牌”，实际 %s" % [found.keys()])
	else:
		found["ui.level_setup.to_hand"].pressed.emit()
		await _frames(1)
		if s[1].card_in_slot != null or _hand_card(setup, "vulture") == null:
			fail.call("“回手牌”后第 2 位应空着、秃鹫回到手牌")
	# 带装备的角色（场上的、手牌里的）拖起来，手牌那一排写"拆开放回手牌"（松在那里会拆开）
	var hand_label := func(card: Node) -> String:
		cards.start_drag(card)
		cards.drag_to(s[2].global_position)
		var label: String = _lit_zones(cards, s).get("hand", "")
		cards.cancel_drag()
		return label
	# 带装备的手牌：半精灵人装上战旗，再被秃鹫占位，整张回手
	_place(setup, _hand_card(setup, "war_banner"), s[0])
	if hand_label.call(s[0].card_in_slot) != "ui.drop.split_hand":
		fail.call("拖场上带装备的角色，手牌那一排应写“拆开放回手牌”")
	_place(setup, _hand_card(setup, "vulture"), s[0])
	await _frames(1)
	var combined: Node = null
	for card in setup.get_node("player_hand").player_hand:
		if card.card_id == "half_elf" and card.equip_id == "war_banner":
			combined = card
	if combined == null:
		fail.call("被占位的带装备的卡应整张回手")
		return
	if combined.behind == null or combined.behind.position != Vector2(combined.BEHIND, -combined.BEHIND):
		fail.call("手牌里带装备的角色后面应叠着装备牌、往右上错开")
	if hand_label.call(combined) != "ui.drop.split_hand":
		fail.call("拖手牌里带装备的角色，手牌那一排应写“拆开放回手牌”")
	await _frames(1)
	detail = tap.call(combined)
	found = buttons.call(detail)
	if found.keys() != ["ui.level_setup.deploy", "ui.level_setup.split"]:
		fail.call("带装备的手牌应有“上场”“拆开”，实际 %s" % [found.keys()])
		detail.close()
	else:
		found["ui.level_setup.split"].pressed.emit()
		await _frames(1)
		if _hand_card(setup, "half_elf") == null or _hand_card(setup, "war_banner") == null:
			fail.call("“拆开”后手牌里应有半精灵人和战旗两张")
	# 对方的卡：没有按钮，不会进手牌
	var enemy: Node = cards.enemy_cards[0]
	detail = tap.call(enemy)
	if detail == null or not buttons.call(detail).is_empty() or enemy in setup.get_node("player_hand").player_hand:
		fail.call("对方的卡应打开没有按钮的面板，也不进手牌")
	if detail:
		detail.close()
	# 双击：手牌的角色上场到第一个空卡位（第 2 位）；装备、场上的卡双击没有作用（面板开着）；第二下来得太晚不算
	detail = tap.call(_hand_card(setup, "maneater"))
	_second_tap(detail)
	await _frames(1)
	if s[1].card_in_slot == null or s[1].card_in_slot.card_id != "maneater" or is_instance_valid(detail) and not detail.is_queued_for_deletion():
		fail.call("双击手牌的角色应关掉面板、上场到第 2 位")
	for card in [_hand_card(setup, "war_banner"), s[1].card_in_slot]:
		detail = tap.call(card)
		_second_tap(detail)
		if detail.is_queued_for_deletion() or s[1].card_in_slot.card_id != "maneater":
			fail.call("双击装备、场上的卡应没有作用")
		detail.close()
		await _frames(1)
	detail = tap.call(_hand_card(setup, "half_elf"))
	detail._double_until = Time.get_ticks_msec() - 1
	_second_tap(detail)
	if detail.is_queued_for_deletion() or s[2].card_in_slot != null:
		fail.call("第二下超过 %s 秒不算双击" % CardDetail.DOUBLE_TAP)
	detail.close()
	await _frames(1)
	# 没有空位：卡位都占满（这一关 7 个卡位，手牌的角色不够，先多发几张），"上场"灰掉
	for id in ["toad", "fairy", "wisp", "soldier"]:
		cards.add_card_to_hand_by_id(id)
	for slot in s:
		if slot.card_in_slot == null:
			var spare: Array = setup.get_node("player_hand").player_hand.filter(func(c): return c.card_id != "" and c.equip_id == "")
			if spare.is_empty():
				break
			cards.place_card(spare[0], slot)
	var left: Array = setup.get_node("player_hand").player_hand.filter(func(c): return c.card_id != "")
	if s.all(func(slot): return slot.card_in_slot != null) and not left.is_empty():
		detail = tap.call(left[0])
		if not buttons.call(detail)["ui.level_setup.deploy"].disabled:
			fail.call("没有空位时“上场”应灰掉")
		_second_tap(detail)
		if not left[0].has_meta("shake") or left[0] not in setup.get_node("player_hand").player_hand:
			fail.call("没有空位时双击，牌应抖一下、留在手牌")
	else:
		fail.call("没能把卡位占满")
	await _frames(1)


## 手牌的排法：8 张、12 张。都在这一排里、贴着底、不超过牌少时的大小；8 张只整排缩小（不小于 0.8 倍）；
## 12 张叠压：不小于 0.68 倍，每张露出的不少于七成、也不少于卡名的右端。场上的卡没有叠在后面的装备牌
func _check_hand(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-hand] " + text)
	var hand: Node = setup.get_node("player_hand")
	var cards: Node = setup.get_node("advanced_card_manager")
	var extra := ["toad", "fairy", "wisp", "soldier", "paladin", "porcupine", "holy_water", "necklace", "iron_sword", "holy_shield", "tiger", "angel"]
	for count in [8, 12]:
		while hand.player_hand.size() > count:
			var card = hand.player_hand.back()
			hand.remove_card_from_hand(card)
			card.free()
		while hand.player_hand.size() < count:
			cards.add_card_to_hand_by_id(extra.pop_front())
		var plan: Dictionary = hand.arrangement()
		var s0: float = hand.card_scale
		var width: float = CardFace.WIDTH * plan.scale
		var row: Rect2 = hand.row_rect().grow_individual(0, -12, 0, -12)
		for card in hand.player_hand:
			var rect := Rect2(card.starting_position - card.face.get_size() / 2, card.face.get_size())
			if rect.position.x < row.position.x - 0.5 or rect.end.x > row.end.x + 0.5 or absf(rect.end.y - row.end.y) > 0.5:
				fail.call("%d 张：牌应在这一排里、贴着底，实际 %s，这一排 %s" % [count, rect, row])
				break
		if plan.scale > s0 + 0.001:
			fail.call("%d 张：不应比牌少时大" % count)
		if count == 8 and plan.scale < 0.8 * s0 - 0.001:
			fail.call("8 张应只整排缩小（不小于 0.8 倍），实际 %.2f 倍" % (plan.scale / s0))
		if count == 12:
			var longest: float = hand.player_hand.map(func(c): return CardFace.name_width(c.card_id if c.card_id else c.equip_id)).max()
			var need: float = maxf(0.7 * width, (CardFace.WIDTH / 2 + longest / 2) * plan.scale)
			if plan.scale < 0.68 * s0 - 0.001 or plan.step < need - 0.5:
				fail.call("12 张：不小于 0.68 倍、每张露出 %d 以上，实际 %.2f 倍、露出 %d" % [need, plan.scale / s0, plan.step])
	if cards.get_parent().get_node("player_card_slots").get_children().any(func(slot): return slot.card_in_slot and slot.card_in_slot.behind):
		fail.call("场上的卡不应叠着装备牌")


## 悬停一律是指针下最上面那张（12 张叠压的手牌）：两张重叠的地方是上面那张，只露出下面那张的地方是下面那张，移开是没有
func _check_hover(setup: Node) -> void:
	var fail := func(text: String) -> void: failures.append("[smoke-hover] " + text)
	var board: BoardDrag = setup.get_node("advanced_card_manager")
	var cards: Array = setup.get_node("player_hand").player_hand
	for card in cards:
		card.stop_moving()
		card.position = card.starting_position
	await runner.physics_frame
	var lower = cards[4]
	var upper = cards[5]
	var half: Vector2 = upper.face.get_size() / 2
	var at := {"重叠的地方": [Vector2(upper.position.x - half.x + 4, upper.position.y), upper],
		"只露出下面那张的地方": [Vector2(lower.position.x - half.x + 4, lower.position.y), lower], "牌外": [Vector2(4, 4), null]}
	for where in at:
		# 无头运行时窗口和画布的大小不同：按屏幕变换换算成 Input 的坐标
		var motion := InputEventMouseMotion.new()
		motion.position = board.get_viewport().get_screen_transform() * board.get_canvas_transform() * at[where][0]
		motion.global_position = motion.position
		Input.parse_input_event(motion)
		await runner.physics_frame
		board._update_hover()
		if board.hovered != at[where][1]:
			fail.call("指针在%s应悬停 %s，实际 %s（指针 %s）" % [where, at[where][1].card_id if at[where][1] else "没有",
				board.hovered.card_id if board.hovered else "没有", board.get_global_mouse_position()])


## 模拟玩家把卡拖到某个格子（null 表示空白处：右列下面，不在任何区域里）：按下、移过去、松开
func _place(setup: Node, card: Node, slot: Node) -> void:
	_drag(setup.get_node("advanced_card_manager"), card, slot.global_position if slot else Vector2(setup.size.x - 20, setup.size.y / 2))


func _hand_card(setup: Node, id: String) -> Node:
	for card in setup.get_node("player_hand").player_hand:
		if (card.card_id if card.card_id else card.equip_id) == id:
			return card
	return null


## 单人模式的选择框里点闯关，进关卡选择（真的按下、松开，走 TilePanel 的点击）
func _open_levels(manager: Node) -> void:
	_click_tile(_solo_box(manager).find_child("Levels", true, false))
	await _frames(2)


## 关卡选择的已通关样式和存档一致
func _check_cleared_tiles(select: Node, label: String) -> void:
	var ids: Array = LevelDB.all().keys()
	var tiles := select.find_children("*", "LevelTile", true, false)
	for i in tiles.size():
		if tiles[i].cleared != SaveData.is_cleared(ids[i]):
			failures.append("[smoke-records] %s：关卡 %s 的已通关样式和存档不一致" % [label, ids[i]])
