extends "res://tests/page_harness.gd"
## 截图（capture.gd 调用）：冒险模式备战页面的商店那一半（shop_*，和样稿 mockups/shop/ 的同名图对应）。


## 冒险模式的备战页面（商店那一半），摆成样稿 mockups/shop/default_*.png 的样子（第 6 回合、3 级、21 金币，商店、队列、手牌同样的牌）；
## 名字和样稿的截图对应：default、states（买不起、已有 2、买走、钱不够升级、锁定）、detail_shop / hand / equip、drag_buy / hand / sell、
## hand_equip、hand_mid（8 张）、hand_many（12 张）、awake_queue、menu；手机另有 safe（安全区外画成斜纹）。
## 没有样稿的：插入 drag_gap（指针在缝上，亮线变亮）、drag_insert（停够了，旁边的牌滑开）、drag_gap_zones（缝隙区的判定范围画成
## 半透明的蓝框、缝本身是红的，截图专用，游戏里不画）
func run(manager: Node) -> void:
	var run := AdventureRun.start(6, "easy", false)
	var state := run.player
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
	_stock_shop(state, ["soldier", "half_elf", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"])
	var page: Control = load("res://scenes/adventure/build.tscn").instantiate()
	manager._switch(page)
	await _frames(8)
	await runner.shot("shop_default")
	if global_var.touch:
		await runner.safe_shot(page, "shop_safe")
	var board: BuildBoard = page.board
	# PC：按住 Tab 显示快捷键（悬停在半精灵人上）
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	if not global_var.touch:
		board.on_hovered_over_card(board.shop_cards[1])
		tab.pressed = true
		page._input(tab)
		await _frames(5)
		await runner.shot("shop_keys")
		tab.pressed = false
		page._input(tab)
		board.on_hovered_off_card(board.shop_cards[1])
		board.peek.hide_card()
	# 细看面板：商店的牌（没有按钮）、手牌的牌（上场、卖出）
	var detail := board.open_detail(board.shop_cards[2])
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	await runner.shot("shop_detail_shop")
	detail.free()
	detail = board.open_detail(board.hand_node.player_hand[0])
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	await runner.shot("shop_detail_hand")
	detail.free()
	# 拖动：商店的老虎到空卡位、手牌的老虎到空卡位、手牌的豪猪到卖出
	board.start_drag(board.shop_cards[2])
	board.drag_to(board.slots[4].position)
	await _frames(5)
	await runner.shot("shop_drag_buy")
	board.cancel_drag()
	board.start_drag(board.hand_node.player_hand[0])
	board.drag_to(board.slots[4].position)
	await _frames(5)
	await runner.shot("shop_drag_hand")
	board.cancel_drag()
	board.start_drag(board.hand_node.player_hand[2])
	board.drag_to(board.sell_rect.get_center())
	await _frames(5)
	await runner.shot("shop_drag_sell")
	board.cancel_drag()
	await _frames(3)
	# 插入：手牌的老虎。先停在空卡位上，把缝隙区的范围画出来；再到第 2、3 张中间的缝上（亮线变亮），停够了旁边的牌滑开
	board.start_drag(board.hand_node.player_hand[0])
	board.drag_to(board.slots[4].position)
	var outline := Control.new()
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outline.z_as_relative = false
	outline.z_index = ZoneLayer.Z + 1
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.draw.connect(func() -> void:
		for zone in board.layer.zones.filter(func(z): return z.style == "gap"):
			outline.draw_rect(zone.rect, Color(0.3, 0.75, 1, 0.22))
			outline.draw_rect(zone.rect, Color(0.3, 0.75, 1, 0.9), false, 2)
			outline.draw_rect(zone.line, Color(1, 0.3, 0.3, 0.4)))
	page.add_child(outline)
	await _frames(5)
	await runner.shot("shop_drag_gap_zones")
	outline.free()
	board.drag_to(_gap_at(board, board.slots, 2))
	await _frames(3)
	await runner.shot("shop_drag_gap")
	await runner.create_timer(BoardDrag.INSERT_DELAY + BoardDrag.MOVE_TIME + 0.1).timeout
	await runner.shot("shop_drag_insert")
	board.cancel_drag()
	await _frames(10)
	# 各种状态：已有 2（士兵）、买走的空位、买不起、钱不够升级、锁定
	state.gold = 2
	_stock_shop(state, ["soldier", "", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"])
	state.set_locked(true)
	page.refresh()
	await _frames(5)
	await runner.shot("shop_states")
	state.set_locked(false)
	state.gold = 21
	# 手牌里带装备的角色、它的细看面板（组成、拆开）
	deal.call([["tiger", "iron_sword"], ["holy_water"], ["porcupine"], ["wooden_sword"], ["shield_guard"]], lineup)
	page.refresh()
	await _frames(5)
	await runner.shot("shop_hand_equip")
	detail = board.open_detail(board.hand_node.player_hand[0])
	await runner.create_timer(CardDetail.open_time() + 0.05).timeout
	await runner.shot("shop_detail_equip")
	detail.free()
	# 手牌多了：8 张整排缩小，12 张叠压
	var many := [["tiger"], ["holy_water"], ["porcupine"], ["wooden_sword"], ["shield_guard"], ["half_elf"], ["pegasus"], ["iron_sword"],
		["vulture"], ["marksman"], ["naga"], ["fey_tiger"]]
	deal.call(many.slice(0, 8), lineup)
	page.refresh()
	await _frames(5)
	await runner.shot("shop_hand_mid")
	deal.call(many, lineup)
	page.refresh()
	await _frames(5)
	await runner.shot("shop_hand_many")
	# 队列里一张觉醒的士兵
	deal.call(hand, [["tiger_man", "war_banner"], ["soldier_awakened", ""], [], ["fairy", ""]])
	page.refresh()
	await _frames(5)
	await runner.shot("shop_awake_queue")
	# 概率表
	deal.call(hand, lineup)
	page.refresh()
	var odds: OddsTable = page.open_odds()
	await _frames(5)
	await runner.shot("shop_odds")
	odds.free()
	await _frames(2)
	# 商店收起成细栏
	_stock_shop(state, ["soldier", "half_elf", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"])
	page.set_collapsed(true)
	await _frames(5)
	await runner.shot("shop_collapsed")
	if global_var.touch:
		await runner.safe_shot(page, "shop_safe_collapsed")
	else:
		tab.pressed = true
		page._input(tab)
		await _frames(5)
		await runner.shot("shop_keys_collapsed")
		tab.pressed = false
		page._input(tab)
	page.set_collapsed(false)
	await _frames(3)
	# 菜单
	var menu: GameMenu = page.open_menu()
	await _frames(3)
	await runner.shot("shop_menu")
	menu.free()
	await _frames(2)
	AdventureRun.current = null
	manager.load_menu_scene()
	await _frames(3)



# ---------- 冒险模式（adv_*，样稿 mockups/adventure/ 的同名图） ----------
