extends "res://tests/page_harness.gd"
## 冒险模式备战页面的商店那一半的冒烟检查，由 smoke_tests.gd 的冒烟流程调用：
## 从主菜单进入；页面上的数和 RunState 一致；点商店的牌买、买不起不买；每一种拖放（商店到手牌、空卡位、有人的卡位、角色身上；
## 手牌到卡位、手牌里换位置、卖出；场上互换、回手牌）亮哪些区域、写什么；细看面板的按钮（上场、卖出、拆开、回手牌）和双击上场；
## 三张合成；待选的牌拖到场上、手牌里；刷新、锁定、升级、整理手牌；菜单（继续、设置、保存并退出）和开发模式下收起下面的"调试"（调试控制台：金币 +50、拿一张效果牌）；开战再回来进入下一回合。
## 一局的流程（选对手、卡包、重来、结算页、入口）在 adventure_page_tests.gd。
## 用正式数据，开局的牌库和商店由固定种子定；需要的牌直接摆进状态（从牌库拿，张数守恒）。存档用测试专用的文件。

## 开局的种子：点"开始"开的一局由它定
const SEED := 1

var page: Control
var board: BuildBoard
var state: RunState


func _init(test_runner) -> void:
	super(test_runner, "[smoke-shop] ")


func run_all(manager: Node) -> void:
	RunSave.path = TestFiles.path("shop_run.json")
	RunSave.clear()
	seed(SEED)
	await _press_adventure(manager, "Start")
	page = manager.current_scene
	if not page.has_method("apply") or AdventureRun.current == null:
		_fail("主菜单的“冒险”应进入备战页面")
		return
	board = page.board
	state = page.state
	_check_start()
	await _check_empty_battle(manager)
	await _check_buy()
	await _check_drags()
	await _check_detail()
	await _check_merge()
	await _check_buttons()
	await _check_collapsed()
	await _check_odds()
	await _check_keys()
	await _check_fold_key()
	await _check_sell_streak()
	await _check_target_items()
	await _check_stacked_targets()
	await _check_target_drag()
	await _check_pending_drag()
	await _check_insert()
	await _check_menu(manager)
	await _check_battle(manager)
	var menu: GameMenu = page.open_menu()
	menu.find_child("SaveQuit", true, false).pressed.emit()
	await _frames(2)
	if AdventureRun.current != null or manager.current_scene != null or not RunSave.exists():
		_fail("保存并退出后应回主菜单、存档留着")
	RunSave.clear()


## 从牌库拿出来摆进手牌、商店（张数守恒）
func _give(ids: Array) -> void:
	for id in ids:
		state.gain(id)
	page.refresh()


func _hand_ids() -> Array:
	return state.hand.map(func(item): return item.card)


## 拖动层里亮着的区域：卡位按序号，别的按 target；不画的区域不算
func _zones(card: Node) -> Dictionary:
	board.start_drag(card)
	board.drag_to(card.position + Vector2(0, -200))
	var got := _lit_zones(board, board.slots)
	board.cancel_drag()
	return got


## 开局：第 1 回合，商店 6 格，卡位按等级解锁（写几级解锁），商店牌的标注都是 RunState 的数
func _check_start() -> void:
	if state.turn != 1 or board.shop_cards.filter(func(c): return c != null).size() != state.shop.size():
		_fail("开局应是第 1 回合、商店 %d 张牌" % state.shop.size())
	for i in page.slots.size():
		if page.slots[i].locked != (i >= state.slots()):
			_fail("第 %d 个卡位应%s" % [i + 1, "没解锁" if i >= state.slots() else "解锁了"])
	if page.slots[4].lock_text != tr("ui.shop.unlock_at") % state.unlock_level(4):
		_fail("没解锁的卡位应写几级解锁，实际 %s" % page.slots[4].lock_text)
	for i in state.shop.size():
		var offer: ShopOffer = board.shop_cards[i].offer
		var id: String = state.shop[i]
		var expect := [state.buy_cost(id), state.owned(id), state.stock(id), state.total_copies(id), state.can_buy(i) == "no_gold"]
		if [offer.price, offer.owned, offer.stock, offer.total, offer.poor] != expect:
			_fail("商店第 %d 格的标注应是 %s，实际 %s" % [i + 1, expect, [offer.price, offer.owned, offer.stock, offer.total, offer.poor]])


## 点商店的牌就买（进手牌，那一格空着）；买不起的拿不起来、点了不买
func _check_buy() -> void:
	_stock_shop(state, ["tiger", "soldier", "tiger_man", "pixie", "lionheart", "venom_sac"])
	page.refresh()
	state.gold = 1
	page.refresh()
	var poor = board.shop_cards[2]
	if board.can_pick(poor) or not poor.offer.poor:
		_fail("买不起的牌应拿不起来、标成买不起")
	_listen()
	board.tap_card(poor)
	_expect_heard(["reject"], "买不起")
	_listen()
	await _frames(1)
	if state.shop[2] != "tiger_man" or state.gold != 1:
		_fail("买不起的牌点了不应买")
	board.tap_card(board.shop_cards[0])
	await _frames(1)
	_expect_heard(["coin_buy"], "买牌")
	if state.shop[0] != "" or _hand_ids() != ["tiger"] or state.gold != 0 or board.shop_cards[0] != null:
		_fail("点商店的牌应买进手牌、那一格空着，实际手牌 %s、商店 %s" % [_hand_ids(), state.shop])
	if board.hand_node.player_hand.size() != 1 or board.hand_node.player_hand[0].card_id != "tiger":
		_fail("买来的牌应出现在手牌里")
	state.gold = 30
	page.refresh()
	await _check_stock()


## 商店牌下面的"▮B/C"：B 是牌库现在的张数（同细看面板的"牌库"）：商店里摆着的已经不在牌库里，买走一张同样的不变、卖回去多一；做完摆回原来的商店
func _check_stock() -> void:
	var shop := state.shop.duplicate()
	_stock_shop(state, ["soldier", "soldier"] + shop.slice(2))
	page.refresh()
	var stock := func() -> Array:
		var detail: CardDetail = board.open_detail(board.shop_cards[1])
		var pair := [board.shop_cards[1].offer.stock, detail.status_for.call("soldier").stock]
		detail.free()
		return pair
	var before: int = state.stock("soldier")
	var got: Array = stock.call()
	if got != [before, before]:
		_fail("商店牌的 B、细看面板的牌库应都是 %d，实际 %s" % [before, got])
	board.tap_card(board.shop_cards[0])
	await _frames(1)
	got = stock.call()
	if got != [before, before]:
		_fail("买走一张同样的牌，另一张的 B 和细看面板应不变（%d），实际 %s" % [before, got])
	_drag(board, board.hand_node.player_hand[1], board.sell_rect.get_center())
	await _frames(1)
	got = stock.call()
	if _hand_ids() != ["tiger"] or got != [before + 1, before + 1]:
		_fail("卖掉买来的那张，B 和细看面板应多一（%d），实际手牌 %s、%s" % [before + 1, _hand_ids(), got])
	_listen()
	var tiger: Node = board.hand_node.player_hand[0]
	_drag(board, tiger, board.hand_zone.get_center())
	_expect_heard(["pickup", "drop"], "手牌拿起来又放回原来的位置")
	await _frames(1)
	_stock_shop(state, shop)
	state.gold = 30
	page.refresh()


## 每一种拖放：亮哪些区域、写什么，松开后的状态
func _check_drags() -> void:
	# 商店的角色：空卡位上场、手牌区"放进手牌"，没有卖出
	var got := _zones(board.shop_cards[1])
	var expect := {0: "ui.drop.deploy", 1: "ui.drop.deploy", 2: "ui.drop.deploy", 3: "ui.drop.deploy", "hand": "ui.drop.into_hand"}
	if got != expect:
		_fail("从商店拖角色：期望 %s，实际 %s" % [expect, got])
	_drag(board, board.shop_cards[1], board.slots[1].position)
	await _frames(1)
	if state.lineup_slots[1].get("card") != "soldier" or state.shop[1] != "":
		_fail("商店的角色拖到空卡位应直接上场")
	# 商店的装备：只亮有人的卡位"装备"
	got = _zones(board.shop_cards[4])
	if got != {1: "ui.drop.equip", "hand": "ui.drop.into_hand"}:
		_fail("从商店拖装备应只亮有人的卡位，实际 %s" % [got])
	_drag(board, board.shop_cards[4], board.slots[1].position)
	await _frames(1)
	if RunState.equip_id(state.lineup_slots[1]) != "lionheart":
		_fail("商店的装备拖到场上的角色应装上")
	# 手牌的角色：空卡位上场、有人的替换、卖出、手牌区
	var tiger = board.hand_node.player_hand[0]
	got = _zones(tiger)
	expect = {0: "ui.drop.deploy", 1: "ui.drop.replace", 2: "ui.drop.deploy", 3: "ui.drop.deploy", "sell": "ui.shop.sell", "hand": "ui.drop.hand"}
	if got != expect:
		_fail("拖手牌的角色：期望 %s，实际 %s" % [expect, got])
	_drag(board, tiger, board.slots[1].position)
	await _frames(1)
	if state.lineup_slots[1].get("card") != "tiger" or state.hand.size() != 1 or state.hand[0] != {"card": "soldier", "tags": [], "equip": {"card": "lionheart", "tags": []}}:
		_fail("手牌的角色替换场上的，换下来的应带着装备回手牌，实际场上 %s、手牌 %s" % [state.lineup_slots[1], state.hand])
	# 场上的角色：别的卡位移过去 / 互换、回手牌（拆开）、卖出
	_give(["pixie"])
	_drag(board, board.hand_node.player_hand[1], board.slots[3].position)
	await _frames(1)
	got = _zones(board.slots[1].card_in_slot)
	expect = {0: "ui.drop.move", 2: "ui.drop.move", 3: "ui.drop.swap", "sell": "ui.shop.sell", "hand": "ui.drop.hand"}
	if got != expect:
		_fail("拖场上的角色：期望 %s，实际 %s" % [expect, got])
	_drag(board, board.slots[1].card_in_slot, board.slots[3].position)
	await _frames(1)
	if state.lineup_slots[1].get("card") != "pixie" or state.lineup_slots[3].get("card") != "tiger":
		_fail("场上的角色拖到有人的卡位应互换")
	# 手牌里带装备的角色拖回场上，再拖到手牌区：拆开成两张（手牌那一排写"拆开放回手牌"）
	_drag(board, board.hand_node.player_hand[0], board.slots[0].position)
	await _frames(1)
	got = _zones(board.slots[0].card_in_slot)
	if got.get("hand") != "ui.drop.split_hand":
		_fail("拖场上带装备的角色，手牌那一排应写“拆开放回手牌”，实际 %s" % got.get("hand"))
	_drag(board, board.slots[0].card_in_slot, board.hand_zone.get_center())
	await _frames(1)
	if _hand_ids() != ["soldier", "lionheart"]:
		_fail("场上带装备的角色拖到手牌区应拆成两张，实际 %s" % [_hand_ids()])
	# 手牌里换位置：拖到最左边
	_drag(board, board.hand_node.player_hand[1], Vector2(board.hand_zone.position.x + 2, board.hand_zone.get_center().y))
	await _frames(1)
	if _hand_ids() != ["lionheart", "soldier"]:
		_fail("手牌拖到手牌区最左边应排到第一张，实际 %s" % [_hand_ids()])
	# 卖出：拖到右下角，得卖出价格，牌回牌库；手牌区和卖出之间的空带算放回手牌（排在最右边）
	var gold := state.gold
	_drag(board, board.hand_node.player_hand[0], board.band_zones[1].get_center())
	await _frames(1)
	if _hand_ids() != ["soldier", "lionheart"]:
		_fail("松在手牌区和卖出之间的空带应放回手牌（最右边），实际 %s" % [_hand_ids()])
	_drag(board, board.hand_node.player_hand[1], board.sell_rect.get_center())
	await _frames(1)
	if _hand_ids() != ["soldier"] or state.gold != gold + 1:
		_fail("拖到卖出应卖掉、得 1 金币，实际手牌 %s、金币 %d → %d" % [_hand_ids(), gold, state.gold])
	# 松在空白处：放回原处
	_drag(board, board.hand_node.player_hand[0], Vector2(page.size.x / 2, 30))
	await _frames(1)
	if _hand_ids() != ["soldier"]:
		_fail("松在空白处应放回原处")
	# 手牌里带装备的角色：点一下不拆（打开细看面板）；拖起来松在手牌区、原位置、别处（弹回）都拆开，装备紧跟在后面
	var equip := func() -> void:
		state.gain("lionheart")
		state.hand[0].equip = state.hand.pop_back()
		page.refresh()
	var split_at := {"手牌区": board.hand_zone.get_center(), "原位置": board.hand_node.player_hand[0].position, "空白处": Vector2(page.size.x / 2, 30)}
	for where in split_at:
		equip.call()
		if where == "手牌区":
			got = _zones(board.hand_node.player_hand[0])
			if got.get("hand") != "ui.drop.split_hand":
				_fail("拖手牌里带装备的角色，手牌那一排应写“拆开放回手牌”，实际 %s" % got.get("hand"))
			board.tap_card(board.hand_node.player_hand[0])
			var details := page.find_children("*", "CardDetail", true, false)
			if state.hand.size() != 1 or details.size() != 1:
				_fail("点一下带装备的手牌应打开细看面板、不拆开")
			for detail in details:
				detail.close()
			await _frames(1)
		_drag(board, board.hand_node.player_hand[0], split_at[where])
		await _frames(1)
		if state.hand != [RunState.new_item("soldier"), RunState.new_item("lionheart")] or board.hand_node.player_hand.size() != 2:
			_fail("带装备的手牌拖起来松在%s应拆成两张，实际 %s" % [where, state.hand])
		state.sell([RunState.HAND, 1])
		page.refresh()


## 细看面板：手牌的角色上场、卖出（带装备的多拆开），场上的回手牌、卖出，商店的牌没有按钮；双击手牌的角色上场
func _check_detail() -> void:
	var open := func() -> CardDetail:
		var found := page.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
		return found[0] if found.size() == 1 else null
	var buttons := func(detail: CardDetail) -> Array:
		return detail.find_children("*", "UiButton", true, false).map(func(b): return b.text)
	board.tap_card(board.hand_node.player_hand[0])
	var detail: CardDetail = open.call()
	if detail == null:
		_fail("点手牌应打开细看面板")
		return
	if buttons.call(detail) != ["ui.level_setup.deploy", tr("ui.shop.sell_action") % 1]:
		_fail("手牌的角色应有上场、卖出 +1，实际 %s" % [buttons.call(detail)])
	if not detail.status.visible:
		_fail("细看面板应有“已有、牌库”一行")
	detail.default_action.call()
	detail.close()
	await _frames(1)
	if state.lineup_slots[0].get("card") != "soldier":
		_fail("双击手牌的角色应上场到第一个空卡位，实际 %s" % [state.lineup_slots])
	board.tap_card(board.slots[0].card_in_slot)
	detail = open.call()
	if detail == null or buttons.call(detail) != ["ui.level_setup.to_hand", tr("ui.shop.sell_action") % 1]:
		_fail("场上的角色应有回手牌、卖出")
	if detail:
		detail.close()
	await _frames(1)
	# 带装备的场上角色多一个"卸下装备"：装备回手牌末尾，角色留在场上
	state.gain("lionheart")
	state.lineup_slots[0].equip = state.hand.pop_back()
	page.refresh()
	board.tap_card(board.slots[0].card_in_slot)
	detail = open.call()
	if detail == null or buttons.call(detail) != ["ui.level_setup.to_hand", tr("ui.shop.sell_action") % 1, "ui.sandbox.unequip"]:
		_fail("带装备的场上角色应有回手牌、卖出、卸下装备，实际 %s" % [buttons.call(detail) if detail else null])
	else:
		for button in detail.find_children("*", "UiButton", true, false):
			if button.text == "ui.sandbox.unequip":
				button.pressed.emit()
		await _frames(1)
		if state.lineup_slots[0] != RunState.new_item("soldier") or _hand_ids() != ["lionheart"] or board.hand_node.player_hand.size() != 1:
			_fail("卸下装备应装备回手牌末尾、角色留在场上，实际场上 %s、手牌 %s" % [state.lineup_slots[0], state.hand])
	state.sell([RunState.HAND, 0])
	page.refresh()
	board.open_detail(board.shop_cards[3])
	await _frames(1)
	detail = open.call()
	if detail == null or not buttons.call(detail).is_empty():
		_fail("商店的牌的细看面板应没有按钮")
	if detail:
		detail.close()
	await _frames(1)
	# 没有空位：双击的牌抖一下，提示没有空位
	var empty := range(state.slots()).filter(func(k): return state.lineup_slots[k].is_empty()).size()
	_give(["minotaur", "erlang", "tiger_man", "pegasus", "marksman"].slice(0, empty + 1))
	for i in empty:
		board.deploy(board.hand_node.player_hand[0])
		await _frames(1)
	var last = board.hand_node.player_hand[0]
	board.deploy(last)
	await _frames(1)
	if state.hand.size() != 1 or state.first_empty_slot() != -1:
		_fail("没有空位时双击不应上场")
	for item in state.hand.duplicate():
		state.sell([RunState.HAND, 0])
	page.refresh()


## 三张合成：手里两张，买第三张，合成觉醒的落在场上最靠前那张的位置，卡面是觉醒牌
func _check_merge() -> void:
	var id: String = state.lineup_slots[0].card
	_give([id])
	_stock_shop(state, [id, "", "", "", "", ""])
	page.refresh()
	_listen()
	board.tap_card(board.shop_cards[0])
	await _frames(1)
	if state.lineup_slots[0].get("card") != CardDB.awakened_id(id) or state.owned(id) != 3 or state.hand.any(func(item): return item.card == id):
		_fail("凑够三张应立刻合成觉醒的，落在场上那张的位置，另外两张去掉，实际 %s" % [state.lineup_slots[0]])
	# 动画不挡操作：播放中接着刷新
	page.econ.refresh_pressed.emit()
	await runner.create_timer(MergeFx.LIFT + MergeFx.FLY + MergeFx.GATHER + MergeFx.POP + 0.6).timeout
	_expect_heard(["coin_buy", "refresh", "merge"], "买第三张、合成时接着刷新")
	if board.slots[0].card_in_slot.card_id != CardDB.awakened_id(id) or board.slots[0].card_in_slot.scale != Vector2.ONE:
		_fail("合成的动画播完，落点应是觉醒的卡面、原大小")
	var cards := board.get_children().filter(func(c): return "card_id" in c and not c.is_queued_for_deletion())
	var expect := state.hand.size() + state.lineup().size() + state.shop.filter(func(x): return x != "").size()
	if cards.size() != expect or board.get_children().any(func(c): return c is MergeFx):
		_fail("合成的动画播完不应留下多余的卡牌节点，实际 %d 张，应为 %d" % [cards.size(), expect])
	# 动画还没播完就把合成出来的那张卖掉：动画照常收尾、不报错（落点那张已经没了）
	var fresh := func(c: String) -> bool: return CardDB.card(c).star == 1 and CardDB.awakened_id(c) != "" and state.owned(c) == 0 and state.pool.left(c) > 2
	var other: String = CardDB.ids("character").filter(fresh)[0]
	_give([other, other])
	_stock_shop(state, [other, "", "", "", "", ""])
	state.gold += 10
	page.refresh()
	board.tap_card(board.shop_cards[0])
	await _frames(1)
	var merged := state.hand.find_custom(func(item): return item.card == CardDB.awakened_id(other))
	if merged < 0 or not page.apply(state.sell([RunState.HAND, merged])):
		_fail("手牌里凑够三张应合成，合成的那张能卖掉")
	await runner.create_timer(MergeFx.LIFT + MergeFx.FLY + MergeFx.GATHER + MergeFx.POP + 0.3).timeout
	if board.get_children().any(func(c): return c is MergeFx):
		_fail("落点那张卖掉了，合成的动画照样播完、去掉")


## 按钮：刷新（花钱、换一批）、锁定（商店的框变蓝，下一回合不换）、升级、整理手牌
func _check_buttons() -> void:
	var gold := state.gold
	page.econ.refresh_pressed.emit()
	await _frames(1)
	if state.gold != gold - 2 or board.shop_cards.filter(func(c): return c != null).size() != state.shop.filter(func(id): return id != "").size():
		_fail("刷新应花 2 金币、换一批")
	page.econ.lock_pressed.emit()
	if not state.locked or page.econ.lock_button.style != "lock_on":
		_fail("锁定后按钮应是蓝的")
	var level := state.level
	_listen()
	page.econ.upgrade.pressed.emit()
	_expect_heard(["upgrade"], "升级（按钮自己的声音，没有点击）")
	if state.level != level + 1:
		_fail("升级应升一级")
	state.gold = 0
	page.refresh()
	if page.econ.upgrade.style != "off":
		_fail("钱不够升级时按钮应是灰的")
	state.gold = 30
	_give(["venom_sac", "tiger"])
	_listen()
	page.battle.sort_button.pressed.emit()
	_expect_heard(["click"], "整理手牌")
	await _frames(1)
	if _hand_ids() != ["tiger", "venom_sac"]:
		_fail("整理手牌应按序号排，实际 %s" % [_hand_ids()])


## 对着目标用的效果牌（docs/design/ui.md 6.9）：拖的时候只亮场上能用的目标（写动作名）和手牌那一排，没有整屏的"用"；
## 场上、手牌里的牌都拿走（回牌库），效果牌和认不出的直接去掉
func _clear_cards() -> void:
	for i in RunState.LINEUP_SIZE:
		if state.lineup_slots[i]:
			state._lose([RunState.LINEUP, i], CardPool.RETURN)
	while state.hand:
		if state._kind(state.hand[0]) == "":
			state.hand.remove_at(0)
		else:
			state._lose([RunState.HAND, 0], CardPool.RETURN)


## 手牌叠压时点选目标：手牌里每个目标的框只取露出来的那一部分（右边到下一张的左边为止），点的判定跟着它；
## 指针在一张牌被下一张压住的地方，选中的是上面那张（不叠压时是整张牌，_check_target_items 里点的就是）
func _check_stacked_targets() -> void:
	var H := RunState.HAND
	_clear_cards()
	_give(["angel", "pixie", "wisp", "toad", "fairy", "butterfly", "sludge", "paladin", "captain", "maneater", "tiger", "copier_high"])
	await _frames(1)
	var cards: Array = range(state.hand.size()).map(func(i): return board.card_at([H, i]))
	var step: float = cards[1].position.x - cards[0].position.x
	if step >= cards[0].face.get_size().x:
		_fail("要测叠压，手牌应叠着排（多给几张）")
	page.use_item(cards[-1])
	var zones: Dictionary = {}
	for zone in board.picker.zones if board.picker else []:
		zones[zone.target[1]] = zone.rect
	# 最后一张是效果牌自己（不是目标），它也压着前面那张
	for i in range(state.hand.size() - 1):
		var rect: Rect2 = zones.get(i, Rect2())
		var next_left: float = board._rect(cards[i + 1]).position.x
		if not is_equal_approx(rect.end.x, next_left) or not is_equal_approx(rect.position.x, board._rect(cards[i]).position.x):
			_fail("叠压时第 %d 张的框应只到下一张的左边（%d），实际 %s" % [i + 1, next_left, rect])
			break
	# 第 1 张被第 2 张压住的地方：选中的是第 2 张
	var hidden := Vector2(board._rect(cards[1]).position.x + 4, cards[0].position.y)
	if board.picker and board.picker.zone_at(hidden).get("target") != [H, 1]:
		_fail("指针在第 1 张被第 2 张压住的地方，应选中第 2 张，实际 %s" % [board.picker.zone_at(hidden).get("target")])
	board.cancel_drag()
	_clear_cards()
	page.refresh()
	await _frames(1)


## 拖对着目标用的效果牌（docs/design/ui.md 6.9）：场上的目标指上去上方就写"对 X 使用 Y"（"对""使用"、目标、效果牌分开画）；
## 手牌里能用的目标也亮（不写字、要停够），没停够松手是挪位置、上方不写；停够了它发光、上方写那一句，松手才是用；
## 换一个目标重新计，移开复位；手牌不抬起、不改层级、不滑开。
## 装备的效果牌：目标是角色身上的装备时框和动作名在卡上装备那一小块（box），判定是整格、整张（拖、点选都是）；单独的装备照旧整张
func _check_target_drag() -> void:
	var L := RunState.LINEUP
	var H := RunState.HAND
	_clear_cards()
	_give(["tiger", "soldier", CardDB.awakened_id("fairy"), "copier_high"])
	state.drop([H, 0], [L, 0])
	page.refresh()
	await _frames(1)
	var zone_of := func(at: Array) -> Dictionary:
		var found: Array = board.layer.zones.filter(func(z): return z.target is Array and z.target == at) if board.layer else []
		return found[0] if found else {}
	var use_on := func(target: String, item: String) -> Array: return [["对", "plain"], [target, "target"], ["使用", "plain"], [item, "item"]]
	var copier = board.card_at([H, 2])
	board.start_drag(copier)
	board.drag_to(copier.position + Vector2(0, -200))
	# 场上的老虎：指上去就写（不用停）
	board.drag_to(board.slots[0].position)
	if board.layer.caption() != use_on.call("老虎", "高级复制器"):
		_fail("指着场上的老虎：上方马上写“对 老虎 使用 高级复制器”，实际 %s" % [board.layer.caption()])
	var hand_zones: Array = [zone_of.call([H, 0]), zone_of.call([H, 1])]
	if hand_zones.any(func(z): return z.is_empty() or not z.get("dwell", false) or z.label != "" or z.style != "slot"):
		_fail("拖复制器：手牌里的士兵、仙女*也亮（金色虚线、不写字、要停够），实际 %s" % [hand_zones])
		board.cancel_drag()
		return
	# 没停够：照常是手牌那一排，松手是挪位置（指针在士兵的中线左边：排到它前面）
	board.drag_to(hand_zones[0].rect.get_center() - Vector2(hand_zones[0].rect.size.x / 4, 0))
	if board.layer.hot.get("target") != "hand" or not board.layer.opened.is_empty() or board.layer.caption():
		_fail("刚到手牌里的目标上，亮的应是手牌那一排、上方不写，实际 %s" % [board.layer.hot.get("target")])
	board.finish_drag()
	await _frames(1)
	if _hand_ids() != ["copier_high", "soldier", CardDB.awakened_id("fairy")]:
		_fail("没停够就松手应是挪位置（排到士兵前面），实际手牌 %s" % [_hand_ids()])
	await runner.create_timer(BuildBoard.SETTLE_TIME + 0.05).timeout
	copier = board.card_at([H, 0])
	var cards: Array = [board.card_at([H, 1]), board.card_at([H, 2])]
	var before: Array = cards.map(func(c): return [c.position, c.z_index])
	board.start_drag(copier)
	board.drag_to(copier.position + Vector2(0, -200))
	var fairy: Dictionary = zone_of.call([H, 2])
	await _dwell(board, fairy.rect.get_center())
	if not is_same(board.layer.opened, fairy) or not is_same(board.layer.hot, fairy) or board.layer.caption() != use_on.call("仙女*", "高级复制器"):
		_fail("在仙女*上停够了：它发光，上方写“对 仙女* 使用 高级复制器”，实际 %s" % [board.layer.caption()])
	if cards.map(func(c): return [c.position, c.z_index]) != before:
		_fail("拖动时手牌不抬起、不改层级、不滑开")
	# 换一个目标：重新计（在士兵上没停够，回到仙女上也要从头停够）
	var soldier: Dictionary = zone_of.call([H, 1])
	board.drag_to(soldier.rect.get_center())
	if not board.layer.opened.is_empty() or board.layer.hot.get("target") != "hand":
		_fail("移到士兵上：仙女不再发光，亮的是手牌那一排")
	await runner.create_timer(BoardDrag.INSERT_DELAY * 0.7).timeout
	board.drag_to(fairy.rect.get_center())
	await runner.create_timer(BoardDrag.INSERT_DELAY * 0.7).timeout
	if not board.layer.opened.is_empty():
		_fail("换了目标应重新计时")
	await runner.create_timer(BoardDrag.INSERT_DELAY * 0.6).timeout
	if not is_same(board.layer.opened, fairy):
		_fail("在仙女上重新停够了应发光")
	# 移开（手牌那一排里没有目标的地方）：复位
	board.drag_to(Vector2(board.hand_zone.end.x - 10, board.hand_zone.get_center().y))
	if not board.layer.opened.is_empty() or board.layer.hot.get("target") != "hand" or board.layer.caption():
		_fail("移开后发光和字条应消失")
	await _dwell(board, fairy.rect.get_center())
	board.finish_drag()
	await _frames(1)
	if _hand_ids() != ["soldier", CardDB.awakened_id("fairy"), "fairy"]:
		_fail("停够了松手：对仙女*用复制器（得一张仙女），实际手牌 %s" % [_hand_ids()])
	# 装备复制器：场上老虎身上的军旗、手牌里士兵身上的金色蛇首（框在装备那一小块，判定是整格、整张），单独的金钟罩整张
	_clear_cards()
	state.level = maxi(state.level, 3)
	_give(["tiger", "war_banner", "soldier", "golden_serpent_head", "equip_copier", "golden_bell"])
	state.drop([H, 0], [L, 0])
	state.drop([H, 0], [L, 0])
	state.drop([H, 0], [L, 1])
	state.drop([H, 0], [L, 1])
	state.drop([L, 1], [H, 0], false)
	page.refresh()
	await _frames(1)
	if _hand_ids() != ["soldier", "equip_copier", "golden_bell"] or RunState.equip_id(state.hand[0]) != "golden_serpent_head":
		_fail("要测装备复制器：手牌应是带金色蛇首的士兵、装备复制器、金钟罩，实际 %s" % [_hand_ids()])
		return
	copier = board.card_at([H, 1])
	board.start_drag(copier)
	board.drag_to(copier.position + Vector2(0, -200))
	var banner: Dictionary = zone_of.call([L, 0, RunState.EQUIP])
	var head: Dictionary = zone_of.call([H, 0, RunState.EQUIP])
	var bell: Dictionary = zone_of.call([H, 2])
	var tiger_rect: Rect2 = board.slot_rect(board.slots[0])
	if banner.is_empty() or banner.rect != tiger_rect or banner.get("box") != board._target_rect([L, 0, RunState.EQUIP], true) \
			or banner.label != "ui.drop.copy" or banner.box.size.x > tiger_rect.size.x / 2:
		_fail("老虎身上的军旗：框和“复制”在装备那一小块，判定是整格，实际 %s" % [banner])
	if head.is_empty() or not head.has("box") or head.rect != board._target_rect([H, 0], false) or not head.get("dwell", false):
		_fail("士兵身上的金色蛇首：框在装备那一小块，判定是士兵露出来的部分、要停够，实际 %s" % [head])
	if bell.is_empty() or bell.has("box"):
		_fail("单独的金钟罩照旧整张亮，实际 %s" % [bell])
	# 指着整格里装备那一小块以外的地方也算
	var corner := tiger_rect.end - Vector2(8, 8)
	if banner and (banner.box.has_point(corner) or not is_same(board.layer.zone_at(corner), banner)):
		_fail("指着老虎那一格装备以外的地方，也算对军旗用")
	board.drag_to(corner)
	if not is_same(board.layer.hot, banner) or board.layer.caption() != use_on.call("战旗", "装备复制器"):
		_fail("场上的目标不用停，指上去就亮、上方写“对 战旗 使用 装备复制器”，实际 %s" % [board.layer.caption()])
	corner = head.rect.end - Vector2(8, 8)
	await _dwell(board, corner)
	if head and (head.box.has_point(corner) or not is_same(board.layer.opened, head) or board.layer.caption() != use_on.call("金色蛇首", "装备复制器")):
		_fail("在士兵身上停够了（装备以外的地方）：写“对 金色蛇首 使用 装备复制器”，实际 %s" % [board.layer.caption()])
	board.finish_drag()
	await _frames(1)
	if _hand_ids() != ["soldier", "golden_bell", "golden_serpent_head"]:
		_fail("对金色蛇首用装备复制器：得一张金色蛇首，实际手牌 %s" % [_hand_ids()])
	# 点选也是：框在装备那一小块，点整格就算
	_give(["equip_copier"])
	await _frames(1)
	page.use_item(board.card_at([H, state.hand.size() - 1]))
	var picked: Array = board.picker.zones.filter(func(z): return z.target == [L, 0, RunState.EQUIP]) if board.picker else []
	if picked.size() != 1 or not picked[0].has("box") or picked[0].label != "ui.drop.copy" or not is_same(board.picker.zone_at(tiger_rect.end - Vector2(8, 8)), picked[0]):
		_fail("点选装备复制器：老虎那一格的框在装备那一小块、写“复制”，点整格就是对军旗用")
	board.cancel_drag()
	_clear_cards()
	page.refresh()
	await _frames(1)


## 拖到场上的老虎上就用（打上标签、飘一个数；手牌里的目标见 _check_target_drag）；点"使用"进入点选目标：场上、手牌里能用的都亮，Esc、点空白处取消，点手牌里的目标就用；
## 置换摆出几张、左边写"换掉 X"，选一张原地换掉
func _check_target_items() -> void:
	var L := RunState.LINEUP
	var H := RunState.HAND
	_clear_cards()
	_give(["tiger", "soldier", "protein"])
	state.drop([H, 0], [L, 0])
	page.refresh()
	await _frames(1)
	var protein = board.card_at([H, 1])
	board.start_drag(protein)
	board.drag_to(protein.position + Vector2(0, -200))
	var got: Array = board.layer.zones.filter(func(z): return z.style != "").map(func(z): return [z.target, z.label])
	board.cancel_drag()
	if got != [[[L, 0], "ui.drop.apply"], [[H, 0], ""], ["sell", "ui.shop.sell"], ["hand", "ui.drop.hand"]]:
		_fail("拖蛋白粉应亮场上的老虎（使用）、手牌里的士兵（不写字）、卖出和手牌那一排，实际 %s" % [got])
	_drag(board, protein, board.slots[0].position)
	await _frames(1)
	if state.lineup_slots[0].tags.size() != 1 or state.lineup_slots[0].tags[0].source != "protein" or _hand_ids() != ["soldier"]:
		_fail("拖到场上的老虎上：打上蛋白粉的标签，蛋白粉用掉，实际 %s" % [state.lineup_slots[0]])
	if board.badges.get_child_count() == 0:
		_fail("打上标签时牌上应飘一个加成的数")
	# 效果牌能卖出：细看面板里"卖出 +0"，拖到卖出区丢掉，金币不变
	_give(["protein"])
	await _frames(1)
	var spare = board.card_at([H, 1])
	var texts: Array = board.detail_actions(spare).map(func(a): return a.text)
	if not tr("ui.shop.sell_action") % 0 in texts:
		_fail("效果牌的细看面板应有“卖出 +0”，实际 %s" % [texts])
	var gold := state.gold
	_drag(board, spare, board.sell_rect.get_center())
	await _frames(1)
	if _hand_ids() != ["soldier"] or state.gold != gold:
		_fail("效果牌拖到卖出区：丢掉，金币不变，实际手牌 %s，金币 %d → %d" % [_hand_ids(), gold, state.gold])
	_give(["copier_high"])
	await _frames(1)
	var copier = board.card_at([H, 1])
	page.use_item(copier)
	if board.picker == null or board.layer != null or board.picker.zones.map(func(z): return z.target) != [[L, 0], [H, 0]]:
		_fail("点“使用”应进入点选目标：场上的老虎、手牌里的士兵都亮")
	board.cancel_drag()
	if board.picker != null:
		_fail("Esc 应取消点选目标")
	page.use_item(copier)
	board.pick_at(Vector2(-500, -500))
	if board.picker != null or state.hand.size() != 2:
		_fail("点空白处应取消点选目标，效果牌还在")
	page.use_item(copier)
	var zone: Dictionary = board.picker.zones.filter(func(z): return z.target == [H, 0])[0]
	board.pick_at(zone.rect.get_center())
	await _frames(1)
	if _hand_ids() != ["soldier", "soldier"] or board.picker != null:
		_fail("点手牌里的士兵：复制一张，实际手牌 %s" % [_hand_ids()])
	_give(["swap"])
	await _frames(1)
	page.use_target(board.card_at([H, 2]), [L, 0])
	await _frames(1)
	if page.pending_panel.swapping() != "tiger" or board.pending_cards.size() != state.card_offer().cards.size() or board.pending_cards.is_empty():
		_fail("置换应摆出几张、左边写换掉老虎")
		return
	var chosen: String = state.card_offer().cards[0]
	page.choose_pending(0)
	await _frames(1)
	if CardDB.base_id(state.lineup_slots[0].card) != chosen or state.lineup_slots[0].tags.size() != 1:
		_fail("选了第一张：老虎原地换成它（凑齐三张时合成觉醒），标签留着，实际 %s" % [state.lineup_slots[0]])


## 摆一项待选的牌（从牌库拿出），按状态重画
func _offer(cards: Array, kind := "pack", gain := 1) -> void:
	for c in cards:
		state.pool.take(c)
	var entry := {"kind": kind, "cards": cards, "source": "star_1"}
	if kind == "pick":
		entry = {"kind": kind, "cards": cards, "source": "t001", "gain": gain}
	state.pending_cards.append(entry)
	page.refresh()
	await _frames(1)


## 待选的牌拖到场上、手牌里（issue #83 第 3 条）：拖角色亮的区域同从商店拖（空卡位"上场"、有人的"替换"、手牌区"拿进手牌"，没有卖出），
## 松在别处不选、放回原处；装备拖到角色上装上（空卡位不亮）；角色拖到空卡位上场、拖到有人的卡位替换（换下来的进手牌）；
## 天赋给的"获得 2 张"拖到手牌最左边：放下的那张在最前，另一张在末尾；正好凑够三张的拖到空卡位只算选中（进手牌合成，卡位还空着）；
## 置换的拿不起来；点一下照常选（进手牌末尾）
func _check_pending_drag() -> void:
	var L := RunState.LINEUP
	var H := RunState.HAND
	while state.pending_cards:
		page.choose_pending(0)
	_clear_cards()
	state.level = maxi(state.level, 3)
	_give(["tiger"])
	state.drop([H, 0], [L, 0])
	page.refresh()
	await _frames(1)
	var fresh := func(type: String, star: int) -> String:
		return CardDB.ids(type).filter(func(id): return CardDB.card(id).star == star and state.owned(id) == 0 and state.pool.left(id) > 2)[0]
	var c1: String = fresh.call("character", 1)
	var e1: String = fresh.call("equipment", 1)
	await _offer([c1, e1])
	var got := _zones(board.pending_cards[0])
	var expect := {0: "ui.drop.replace", "hand": "ui.drop.into_hand"}
	for k in range(1, state.slots()):
		expect[k] = "ui.drop.deploy"
	if got != expect:
		_fail("拖待选的角色：期望 %s，实际 %s" % [expect, got])
	_drag(board, board.pending_cards[0], Vector2(page.size.x / 2, 20))
	await _frames(1)
	if state.card_offer().is_empty() or state.hand or board.pending_cards[0].starting_position != board.pending_centers[0]:
		_fail("待选的牌松在别处：不选、放回原处")
	got = _zones(board.pending_cards[1])
	if got != {0: "ui.drop.equip", "hand": "ui.drop.into_hand"}:
		_fail("拖待选的装备应只亮有人的卡位，实际 %s" % [got])
	_drag(board, board.pending_cards[1], board.slots[0].position)
	await _frames(1)
	if RunState.equip_id(state.lineup_slots[0]) != e1 or state.card_offer() or state.hand:
		_fail("待选的装备拖到角色上应装上，实际 %s" % [state.lineup_slots[0]])
	var c2: String = fresh.call("character", 2)
	await _offer([c2, c1])
	_drag(board, board.pending_cards[0], board.slots[1].position)
	await _frames(1)
	if state.lineup_slots[1].get("card") != c2 or board.card_at([L, 1]) == null or state.card_offer():
		_fail("待选的角色拖到空卡位应上场，实际 %s" % [state.lineup_slots[1]])
	await _offer([c1])
	_drag(board, board.pending_cards[0], board.slots[1].position)
	await _frames(1)
	if state.lineup_slots[1].get("card") != c1 or _hand_ids() != [c2]:
		_fail("待选的角色拖到有人的卡位应替换、换下来的进手牌，实际场上 %s、手牌 %s" % [state.lineup_slots[1], _hand_ids()])
	var c3: String = fresh.call("character", 3)
	await _offer([c1, c3], "pick", 2)
	_drag(board, board.pending_cards[1], Vector2(board.hand_zone.position.x + 2, board.hand_zone.get_center().y))
	await _frames(1)
	if _hand_ids() != [c3, c2, c3] or state.card_offer():
		_fail("获得 2 张拖到手牌最左边：一张在最前、一张在末尾，实际 %s" % [_hand_ids()])
	await _offer([c1, c2])
	state.pending_cards[-1].kind = "swap"
	if board.can_pick(board.pending_cards[0]):
		_fail("置换的待选的牌拿不起来，只能点")
	state.pending_cards[-1].kind = "pack"
	# 场上有一张 c1，手牌里再给一张：选 c1 正好凑够三张
	_give([c1])
	_drag(board, board.pending_cards[0], board.slots[2].position)
	await _frames(1)
	if state.lineup_slots[2] or state.lineup_slots[1].get("card") != CardDB.awakened_id(c1) or state.card_offer():
		_fail("正好凑够三张的拖到空卡位：只算选中、合成落在场上那张的位置，卡位还空着，实际 %s" % [state.lineup_slots])
	await _offer([c2, c3])
	board.tap_card(board.pending_cards[0])
	await _frames(1)
	if state.card_offer() or state.hand[-1].card != c2:
		_fail("点一下待选的牌照常选、进手牌末尾")


## 插入（交给 RunState.insert，规则的细节在逻辑测试）：手牌的角色停够了插进去、往后让；场上的牌往它原来的格让；商店的牌先买再插；
## 没有空位时手牌的角色没有缝；待选的牌先选再插；装备没有缝。"下场时拆开装备"关着时，场上带装备的角色拖到手牌区、细看的"回手牌"
## 都整张回手牌，记进对局记录的 drop 多一个参数 false
func _check_insert() -> void:
	var L := RunState.LINEUP
	var H := RunState.HAND
	while state.pending_cards:
		page.choose_pending(0)
	_clear_cards()
	var level := state.level
	state.level = 1  # 4 个卡位
	state.gold = 30
	var row := board.slots.slice(0, state.slots())
	var ids: Array = CardDB.ids("character").filter(func(id): return CardDB.card(id).star == 1 and state.owned(id) == 0 and state.pool.left(id) > 2).slice(0, 6)
	var cards := func() -> Array: return state.lineup_slots.slice(0, state.slots()).map(func(item): return item.get("card", ""))
	var expect := func(want: Array, label: String) -> void:
		if cards.call() != want:
			_fail("%s：期望 %s，实际 %s" % [label, want, cards.call()])
	_give(ids.slice(0, 3))
	state.drop([H, 0], [L, 0])
	state.drop([H, 0], [L, 1])
	page.refresh()
	await _frames(1)
	board.start_drag(board.hand_node.player_hand[0])
	await _dwell(board, _gap_at(board, row, 1))
	if _gaps(board) != [0, 1] or board.layer.opened.is_empty() or board.card_at([L, 1]).destination() != row[2].position:
		_fail("手牌的角色：缝是第 1、2 张的左边，停够了第 2 张滑到第 3 格，实际缝 %s" % [_gaps(board)])
	board.finish_drag()
	await _frames(1)
	expect.call([ids[0], ids[2], ids[1], ""], "手牌的角色插进去，后面的往后让")
	board.start_drag(board.card_at([L, 0]))
	await _dwell(board, _gap_at(board, row, 2))
	board.finish_drag()
	await _frames(1)
	expect.call([ids[2], ids[0], ids[1], ""], "场上的牌往右插：中间的往它原来的格让")
	_stock_shop(state, [ids[3], "", "", "", "", ""])
	page.refresh()
	await _frames(1)
	var gold := state.gold - state.buy_cost(ids[3])
	board.start_drag(board.shop_cards[0])
	await _dwell(board, _gap_at(board, row, 1))
	board.finish_drag()
	await _frames(1)
	expect.call([ids[2], ids[3], ids[0], ids[1]], "商店的牌先买再插")
	if state.gold != gold or state.shop[0] != "":
		_fail("从商店插应花掉价格、那一格空着")
	_give([ids[4]])
	await _frames(1)
	board.start_drag(board.hand_node.player_hand[0])
	board.drag_to(_gap_at(board, row, 1))
	if _gaps(board) != []:
		_fail("没有空位时手牌的角色没有能插的缝，实际 %s" % [_gaps(board)])
	board.cancel_drag()
	state.sell([L, 3])
	await _offer([ids[5], "lionheart"])
	board.start_drag(board.pending_cards[1])
	board.drag_to(_gap_at(board, row, 1))
	if _gaps(board) != []:
		_fail("待选的装备没有能插的缝")
	board.cancel_drag()
	board.start_drag(board.pending_cards[0])
	await _dwell(board, _gap_at(board, row, 1))
	board.finish_drag()
	await _frames(1)
	expect.call([ids[2], ids[5], ids[3], ids[0]], "待选的牌先选再插")
	if state.card_offer():
		_fail("从待选的牌插之后待选的那一块应没了")
	# 下场时不拆装备
	GameSettings.split_equip = false
	state.gain("lionheart")
	state.drop([H, state.hand.size() - 1], [L, 0])
	page.refresh()
	await _frames(1)
	if _zones(board.card_at([L, 0])).get("hand") != "ui.drop.hand":
		_fail("不拆装备时拖场上带装备的角色，手牌那一排应写“放回手牌”")
	var run := AdventureRun.current
	var forward: Callable = run.on_op
	var logged := []
	run.on_op = func(op: String, args: Array, events: Array) -> void:
		logged.append([op, args])
		forward.call(op, args, events)
	_drag(board, board.card_at([L, 0]), board.hand_zone.get_center())
	await _frames(1)
	run.on_op = forward
	var whole := {"card": ids[2], "tags": [], "equip": {"card": "lionheart", "tags": []}}
	if not whole in state.hand:
		_fail("不拆装备时拖到手牌区应整张回手牌，实际 %s" % [state.hand])
	if logged.size() != 1 or logged[0][0] != "drop" or logged[0][1].size() != 3 or logged[0][1][2] != false:
		_fail("不拆装备的 drop 记进对局记录时多一个参数 false，实际 %s" % [logged])
	state.drop([H, state.hand.find(whole)], [L, 0])
	page.refresh()
	await _frames(1)
	var detail := board.open_detail(board.card_at([L, 0]))
	detail.find_children("*", "UiButton", true, false).filter(func(b): return b.text == "ui.level_setup.to_hand")[0].pressed.emit()
	await _frames(1)
	if state.hand.back() != whole or state.lineup_slots[0]:
		_fail("不拆装备时细看的“回手牌”应整张放在手牌最后，实际 %s" % [state.hand])
	GameSettings.split_equip = true
	_clear_cards()
	state.level = level
	page.refresh()
	await _frames(1)


## 菜单：继续、阵容码、设置、保存并退出（不确认，最后检查），开发模式开着也一样；阵容码在场上没有牌时灰着，有牌时打开阵容码面板
## （只能导出，写的是场上的阵容），菜单关掉；开发模式开着时收起商店下面有"调试"（调试控制台：金币 +50 不关、
## 拿一张效果牌），关着时没有；在菜单里的设置开关了开发模式，关掉设置时"调试"跟着变
func _check_menu(_manager: Node) -> void:
	for dev in [false, true]:
		GameSettings.dev_mode = dev
		var menu: GameMenu = page.open_menu()
		var items: Array = menu.find_children("*", "UiButton", true, false).map(func(b): return b.text)
		if items != ["ui.game_menu.continue", "ui.game_menu.lineup_code", "ui.menu.settings", "ui.adventure.save_quit"]:
			_fail("菜单项应是继续、阵容码、设置、保存并退出，实际 %s" % [items])
		var settings: Modal = menu.open_settings()
		settings.close()
		await _frames(1)
		if page.debug_button.visible != dev:
			_fail("开发模式%s：关掉设置后“调试”应%s" % ["开着" if dev else "关着", "出现" if dev else "藏起来"])
		menu.close()
		await _frames(1)
	await _check_menu_code()
	var fold: Rect2 = page.fold_button.get_global_rect()
	var debug: Rect2 = page.debug_button.get_global_rect()
	if not is_equal_approx(debug.position.x, fold.position.x) or debug.position.y <= fold.end.y or debug.intersects(page.econ.get_global_rect()):
		_fail("“调试”应在收起的正下方、不碰经济区：收起 %s，调试 %s" % [fold, debug])
	page.debug_button.pressed.emit()
	await _frames(1)
	var consoles := page.find_children("*", "DebugConsole", true, false)
	if consoles.size() != 1:
		_fail("点“调试”应打开调试控制台")
		return
	var gold := state.gold
	consoles[0].find_child("Gold50", true, false).pressed.emit()
	await _frames(1)
	if state.gold != gold + 50 or consoles[0].is_queued_for_deletion():
		_fail("金币 +50 后应多 50、控制台不关")
	# 拿一张效果牌：每种一个按钮，点了进手牌、面板关掉
	consoles[0].find_child("Item", true, false).pressed.emit()
	await _frames(1)
	var choosers := page.find_children("*", "ItemChooser", true, false)
	if choosers.size() != 1 or choosers[0].find_children("*", "UiButton", true, false).size() != ItemDB.all().size() \
			or is_instance_valid(consoles[0]) and not consoles[0].is_queued_for_deletion():
		_fail("拿一张效果牌应关掉控制台、打开每种一个按钮的面板")
		return
	var hand_size := state.hand.size()
	choosers[0].find_child("protein", true, false).pressed.emit()
	await _frames(1)
	if state.hand.size() != hand_size + 1 or state.hand[-1].card != "protein" or not page.find_children("*", "ItemChooser", true, false).all(func(c): return c.is_queued_for_deletion()):
		_fail("点蛋白粉应拿到一张、面板关掉")
	state.hand.pop_back()
	page.refresh()
	GameSettings.dev_mode = false


## 菜单里的阵容码：场上没有牌时灰着；有牌时点了关掉菜单、打开阵容码面板（只能导出，只有我方，写的是场上的阵容，带加成的提示不含加成）
func _check_menu_code() -> void:
	var kept: Array = state.lineup_slots.duplicate()
	state.lineup_slots.assign(kept.map(func(_s): return {}))
	var menu: GameMenu = page.open_menu()
	if not menu.find_child("LineupCode", true, false).disabled:
		_fail("场上没有牌时阵容码应灰着")
	menu.close()
	state.lineup_slots.assign(kept)
	if state.lineup().is_empty():
		_give(["soldier"])
		state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, 0])
		page.refresh()
	await _frames(1)
	menu = page.open_menu()
	var code: Button = menu.find_child("LineupCode", true, false)
	if code.disabled:
		_fail("场上有牌时阵容码应能点")
	code.pressed.emit()
	await _frames(1)
	var panels := page.find_children("*", "LineupCodePanel", true, false)
	if panels.size() != 1 or panels[0].importable or panels[0].code != LineupCode.write(state.lineup()) \
			or is_instance_valid(menu) and not menu.is_queued_for_deletion():
		_fail("阵容码应关掉菜单、打开只能导出的面板，写的是场上的阵容")
	for panel in panels:
		panel.close()
	await _frames(1)


## 开战：双方的阵容交给战斗（对手是这一回合选定的那个）；打完回来进入下一回合（发了金币、商店锁着就不换）
func _check_battle(manager: Node) -> void:
	var run: AdventureRun = page.run
	var turn := state.turn
	var gold := state.gold
	var shop := state.shop.duplicate()
	var foe := run.foe_lineup(run.picked)
	page._on_start_pressed()
	if Audio.current != "battle":
		_fail("开战应换成战斗的音乐")
	var lineups: Dictionary = manager.get_node("main").options.get("lineups", {})
	if lineups.get(2, []) != state.lineup() or lineups.get(1, []) != foe:
		_fail("开战时双方的阵容应交给战斗，实际我方 %s、对方 %s" % [lineups.get(2), lineups.get(1)])
	if await _finish_battle(manager, "Continue") < 0:
		_fail("打完应有“继续”")
	await _frames(2)
	state = page.state
	if Audio.current != "calm" or not "coin_sell" in Audio.recent:
		_fail("打完回来应换回平时的音乐、结算放拿到金币的声音，实际 %s、%s" % [Audio.current, Audio.recent])
	if state.turn != turn + 1 or state.gold <= gold:
		_fail("打完回来应进入第 %d 回合、发金币，实际第 %d 回合、金币 %d → %d" % [turn + 1, state.turn, gold, state.gold])
	if state.shop != shop or state.locked:
		_fail("锁着的商店下一回合不换，然后解锁")


## 还没选对手时主按钮是"选对手"；选了之后是"开始战斗"，队列空着时灰着
func _check_empty_battle(_manager: Node) -> void:
	if page.battle.start_button.text != "ui.adventure.pick" or page.battle.view_button.disabled == false:
		_fail("还没选对手时主按钮应是“选对手”、查看对手灰着")
	page._on_start_pressed()
	await _frames(1)
	var layers := page.find_children("*", "PickLayer", true, false)
	if layers.size() != 1:
		_fail("点“选对手”应打开选对手的一层")
		return
	layers[0].find_child("Pick0", true, false).pressed.emit()
	await _frames(1)
	if page.run.picked != 0 or page.battle.start_button.text != "ui.battle.start" or not page.battle.start_button.disabled:
		_fail("选了对手、队列空着时主按钮应是灰着的“开始战斗”")


## 商店收起成细栏：商店牌的节点去掉，细栏里六张简写（买走的只留虚线框），点简写就买；经济区排成一行，刷新照常；展开回来
func _check_collapsed() -> void:
	_stock_shop(state, ["tiger", "soldier", "", "pixie", "lionheart", "venom_sac"])
	page.refresh()
	GameSettings.collapsed_view = "foe"
	page.fold_button.pressed.emit()
	await _frames(1)
	if not page.shop_frame.collapsed or board.shop_cards.any(func(c): return c != null and is_instance_valid(c) and not c.is_queued_for_deletion()):
		_fail("收起后商店的牌应去掉")
	if not page.econ.bar or page.shop_frame.minis.filter(func(m): return m.visible).size() != 6 or page.shop_frame.minis[2].id != "":
		_fail("收起后细栏里应有六张简写（第 3 格买走了）、经济区排成一行")
	var gold := state.gold
	page.shop_frame.minis[0].pressed.emit()
	await _frames(1)
	if state.shop[0] != "" or state.gold != gold - 1 or page.shop_frame.minis[0].id != "":
		_fail("点细栏里的简写应买下")
	page.econ.refresh_pressed.emit()
	await _frames(1)
	if page.shop_frame.minis.any(func(m): return m.id == "") and state.shop.all(func(id): return id != ""):
		_fail("细栏里刷新后简写应跟着换")
	# 收起时拖动的大图会压到手牌区和卖出那一条（选"更大的牌"时手牌那一排更高）：三种设置下指针在左半边（大图在右边）、右半边各拖一次，不报错
	_give(["pixie"])
	for view in ["cards", "foe", "full"]:
		GameSettings.collapsed_view = view
		page._layout()
		if page.foe_strip.visible != (view != "cards"):
			_fail("收起商店后显示是 %s 时，对方一排应%s" % [view, "没有" if view == "cards" else "出现"])
		var card = board.hand_node.player_hand[-1]
		board.start_drag(card)
		board.drag_to(Vector2(page.size.x * 0.1, board.hand_zone.get_center().y))
		board.drag_to(Vector2(page.size.x * 0.9, board.hand_zone.get_center().y))
		board.drag_to(board.sell_rect.get_center())
		board.cancel_drag()
	page.econ.lock_pressed.emit()  # 刷新会解锁；后面开战要检查锁着的商店不换
	page.fold_button.pressed.emit()
	await _frames(1)
	if page.shop_frame.collapsed or page.foe_strip.visible or page.econ.bar or board.shop_cards.filter(func(c): return c != null).size() != state.shop.filter(func(id): return id != "").size():
		_fail("展开后商店的牌应回来")


## 概率表：点"等级 + 经验条"弹出，7 行，当前级、下一级标出来，数是 RunState 的；再点、点框外关闭
func _check_odds() -> void:
	page.econ.level_block.pressed.emit()
	await _frames(2)
	var tables := page.find_children("*", "OddsTable", true, false)
	if tables.size() != 1:
		_fail("点等级那一块应弹出概率表")
		return
	var table: OddsTable = tables[0]
	var rows := table.find_children("Level*", "PanelContainer", true, false)
	if rows.size() != RunState.MAX_LEVEL:
		_fail("概率表应有 %d 行，实际 %d" % [RunState.MAX_LEVEL, rows.size()])
	var row: Node = table.find_child("Level%d" % state.level, true, false)
	var texts: Array = row.find_children("*", "Label", true, false).map(func(l): return l.text)
	var odds: Array = state.odds_percent(state.level).map(func(p): return "%d%%" % roundi(p * 100))
	if not tr("ui.shop.odds_current") in texts or not odds.all(func(t): return t in texts) or not str(state.slots()) in texts:
		_fail("当前级那一行应标“当前”、写上场人数和概率，实际 %s" % [texts])
	page.econ.level_block.pressed.emit()
	await _frames(1)
	if page.find_children("*", "OddsTable", true, false).any(func(t): return not t.is_queued_for_deletion()):
		_fail("再点等级那一块应关掉概率表")
	await _frames(1)
	if page.econ.level_block.z_index != 0:
		_fail("关掉概率表后等级那一块应回到原来的图层")


func _key(keycode: int, pressed := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = pressed
	return event


## PC 快捷键：D 刷新、Q 锁定、R 升级、F 买悬停的商店牌、E 卖悬停的牌；按住 Tab 显示快捷键（按钮提到暗层上面），松开收起
func _check_keys() -> void:
	state.gold = 40
	var locked := state.locked
	page._unhandled_key_input(_key(KEY_Q))
	if state.locked == locked:
		_fail("Q 应切换锁定")
	page._unhandled_key_input(_key(KEY_Q))
	var gold := state.gold
	page._unhandled_key_input(_key(KEY_D))
	if state.gold != gold - state.refresh_cost() - 0 and state.gold != gold - 1:
		_fail("D 应刷新")
	var level := state.level
	if state.level < RunState.MAX_LEVEL:
		page._unhandled_key_input(_key(KEY_R))
		if state.level != level + 1:
			_fail("R 应升级")
	_stock_shop(state, ["tiger", "soldier", "pixie", "angel", "lionheart", "venom_sac"])
	page.refresh()
	var shop_card = board.shop_cards[1]
	board.hovered = shop_card
	board.on_hovered_over_card(shop_card)
	page._unhandled_key_input(_key(KEY_F))
	await _frames(1)
	if state.shop[1] != "" or not state.hand.any(func(item): return item.card == "soldier"):
		_fail("F 应买下悬停的商店牌")
	board.hovered = null
	board.on_hovered_off_card(shop_card)
	var hand_card = board.hand_node.player_hand[-1]
	var count := state.hand.size()
	board.hovered = hand_card
	board.on_hovered_over_card(hand_card)
	page._input(_key(KEY_TAB))
	if not page.keys.visible or page.econ.refresh_button.z_index <= KeyHints.Z or page.keys.card != hand_card:
		_fail("按住 Tab 应显示快捷键，按钮和悬停的牌提到暗层上面")
	page._input(_key(KEY_TAB, false))
	if page.keys.visible or page.econ.refresh_button.z_index != 0 or hand_card.z_as_relative == false:
		_fail("松开 Tab 应收起快捷键，按钮和牌放回原来的图层")
	page._unhandled_key_input(_key(KEY_E))
	await _frames(1)
	if state.hand.size() != count - 1:
		_fail("E 应卖掉悬停的牌")
	board.hovered = null
	if state.locked != locked:  # 刷新会解锁；后面开战要检查锁着的商店不换
		state.set_locked(locked)
		page.refresh()


## W 展开、收起商店，三种样子都能用；"完整对手"收着时 D、R、Q、F 不起作用，E 照常，展开后恢复；
## 有弹窗、拖着牌、点选目标、待选的牌占着商店时 W 不响应；按住 Tab 时收起的按钮提到暗层上面
func _check_fold_key() -> void:
	_give(["pixie", "angel"])
	var free := state.free_refreshes
	var locked := state.locked
	state.free_refreshes = 0
	for view in GameSettings.COLLAPSED_VIEWS:
		GameSettings.collapsed_view = view
		state.gold = 40
		state.level = 3
		page.refresh()
		page._unhandled_key_input(_key(KEY_W))
		await _frames(1)
		if not page.shop_frame.collapsed:
			_fail("W 应收起商店（%s）" % view)
		var works: bool = view != "full"
		if page.econ.refresh_button.is_visible_in_tree() != works or page.econ.upgrade.is_visible_in_tree() != works:
			_fail("收起后 %s：刷新、升级的按钮应%s" % [view, "在" if works else "没有"])
		for pair in [[KEY_D, "刷新"], [KEY_R, "升级"], [KEY_Q, "锁定"], [KEY_F, "买"]]:
			var before := var_to_str([state.gold, state.level, state.locked, state.shop, state.hand])
			page._unhandled_key_input(_key(pair[0]))
			if (var_to_str([state.gold, state.level, state.locked, state.shop, state.hand]) != before) != (works and pair[0] != KEY_F):
				_fail("收起后 %s：%s的键应%s" % [view, pair[1], "照常" if works else "不起作用"])
		page._input(_key(KEY_TAB))
		if page.fold_button.z_index <= KeyHints.Z or not page.keys.buttons.any(func(b): return b == [page.fold_button, "W"]):
			_fail("按住 Tab 时收起的按钮应在暗层上面、贴着 W")
		page._input(_key(KEY_TAB, false))
		page._unhandled_key_input(_key(KEY_W))
		await _frames(1)
		var lock := state.locked
		page._unhandled_key_input(_key(KEY_Q))
		if page.shop_frame.collapsed or not page.econ.visible or state.locked == lock:
			_fail("再按 W 应展开商店、锁定的键恢复（%s）" % view)
	# 完整对手收着时 E 照常卖
	page.set_collapsed(true)
	var count := state.hand.size()
	board.hovered = board.hand_node.player_hand[-1]
	page._unhandled_key_input(_key(KEY_E))
	await _frames(1)
	if state.hand.size() != count - 1:
		_fail("完整对手收着时 E 应照常卖牌")
	board.hovered = null
	page.set_collapsed(false)
	# 不该响应的时候
	var menu: GameMenu = page.open_menu()
	page._unhandled_key_input(_key(KEY_W))
	var in_menu: bool = page.shop_frame.collapsed
	menu.free()
	board.start_drag(board.hand_node.player_hand[0])
	page._unhandled_key_input(_key(KEY_W))
	var dragging: bool = page.shop_frame.collapsed
	board.cancel_drag()
	page.fold_button.disabled = true
	page._unhandled_key_input(_key(KEY_W))
	var pending: bool = page.shop_frame.collapsed
	page.fold_button.disabled = false
	if in_menu or dragging or pending:
		_fail("有弹窗、拖着牌、收起的按钮灰着时 W 不应响应：%s" % [[in_menu, dragging, pending]])
	state.free_refreshes = free
	if state.locked != locked:
		state.set_locked(locked)
	page.refresh()


## 指针移到画布上的 p（无头运行时窗口和画布的大小不同：按屏幕变换换算成 Input 的坐标），等一个物理帧
func _point(p: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = board.get_viewport().get_screen_transform() * board.get_canvas_transform() * p
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await runner.physics_frame


## 连续按 E 卖手牌，指针不动：卖掉一张后手牌先不重新居中，下一张挪到指针下，悬停和快看跟着换（快看按落点放）；
## 卖掉这一排最后一张，指针下没有牌了，快看收起；指针离开这一排，手牌重新居中
func _check_sell_streak() -> void:
	for i in range(state.hand.size() - 1, -1, -1):
		state.sell([RunState.HAND, i])
	_give(["tiger", "soldier", "pixie", "angel", "lionheart"])
	if state.hand.size() != 5:
		_fail("连续按 E：手牌应只有给的 5 张，实际 %s" % [_hand_ids()])
		return
	var hand = board.hand_node
	for card in hand.player_hand:
		card.stop_moving()
		card.position = card.starting_position
	var wait := BuildBoard.SETTLE_TIME + BoardDrag.HOVER_SETTLE + 0.1
	var k := 1
	var spot: Vector2 = hand.player_hand[k].position
	var size: Vector2 = hand.player_hand[k].face.get_size()
	await _point(spot - Vector2(size.x * 0.2, 0))  # 叠压时右边那张压住这张的右边，指针放在露出来的部分
	board._update_hover()
	if board.hovered != hand.player_hand[k]:
		_fail("连续按 E：指针下应悬停第 %d 张" % k)
	for n in 2:
		var next = hand.player_hand[k + 1]
		page._unhandled_key_input(_key(KEY_E))
		await runner.create_timer(wait).timeout
		var anchor: Rect2 = page.peek._shown[2] if page.peek.visible else Rect2()
		if state.hand.size() != 4 - n or not next.position.is_equal_approx(spot):
			_fail("第 %d 次按 E：应卖掉一张，下一张挪到指针下 %s（实际 %s）" % [n + 1, spot, next.position])
		elif board.hovered != next:
			_fail("第 %d 次按 E：应悬停挪过来的 %s，实际 %s" % [n + 1, next.card_id, board.hovered.card_id if board.hovered else "没有"])
		elif not page.peek.visible or page.peek._shown[0] != next.card_id or absf(anchor.get_center().x - board.to_global(spot).x) > 1:
			_fail("第 %d 次按 E：快看应换成挪过来的 %s，按它的落点放" % [n + 1, next.card_id])
	var last = hand.player_hand[-1]
	await _point(last.position)
	board._update_hover()
	page._unhandled_key_input(_key(KEY_E))
	await runner.create_timer(wait).timeout
	if state.hand.size() != 2 or board.hovered != null or page.peek.visible:
		_fail("卖掉这一排最后一张：指针下没有牌，不应悬停、快看应收起（悬停 %s）" % [board.hovered.card_id if board.hovered else "没有"])
	await _point(Vector2(spot.x, hand.row_rect().position.y - 60))
	await runner.create_timer(hand.SORT_TIME + 0.05).timeout
	var left: float = hand.player_hand[0].position.x - hand.player_hand[0].face.get_size().x / 2 - hand._left
	var right: float = hand._right - (hand.player_hand[-1].position.x + hand.player_hand[-1].face.get_size().x / 2)
	if absf(left - right) > 1:
		_fail("指针离开手牌那一排，手牌应重新居中（左边空 %.0f，右边空 %.0f）" % [left, right])
