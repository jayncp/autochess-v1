extends "res://tests/versus_page_harness.gd"
## 多人的页面测试，由 smoke_tests.gd 的冒烟流程调用：一个进程里自己当房主（内存里的连接），钟由测试拨。
## - 从主菜单进多人：改名片、创建、加入的样子；准备房间的每个按钮（加人机、去掉、切人数、密码、踢人、观战和坐下、开始灰不灰）；
## - 备战页：买、卖、上场、刷新（等房主的：转圈、等着的时候不收别的操作）、准备和取消、都准备了跳到最后 5 秒（冻结、倒计时的声音）、到点开战，
##   打完回备战页；选天赋、收起、到点随机选；玩家列表、细看、天赋的说明；拖放、被校正时整页重画、状态对象换了之后牌和节点对得上；
## - 房间管理的每个按钮、暂停；观战的视角；连接的提示；退出、被踢；继续上次的房间；
## - 一局从头打到尾（页面上由测试替房主点）；手机的安全区和点击范围；一次 changed 页面花多少毫秒（打印出来）。


func _init(test_runner) -> void:
	super(test_runner, "[smoke-versus] ")


func run_all(manager_: Node) -> void:
	manager = manager_
	VersusSave.clear()
	seed(5)
	await _check_lobby()
	await _check_room()
	await _check_shop()
	await _check_waiting()
	await _check_drag()
	await _check_correction()
	await _check_rebind()
	await _check_ready_and_battle()
	await _check_talent()
	await _check_auction()
	await _check_players()
	await _check_manage()
	await _check_watch()
	await _check_kicked()
	await _check_resume()
	await _check_touch()
	await _check_whole_game()


func _check(ok: bool, text: String) -> void:
	if not ok:
		_fail(text)


func _same(got: Variant, expect: Variant, text: String) -> void:
	if got != expect:
		_fail("%s：应是 %s，实际 %s" % [text, expect, got])


func _press(node: Node, name: String) -> void:
	var button := node.find_child(name, true, false) as BaseButton
	if button == null:
		_fail("没有按钮 %s" % name)
	elif button.disabled:
		_fail("按钮 %s 灰着" % name)
	else:
		button.pressed.emit()


## 最上面的对话框点确定（或取消）
func _answer(yes: bool) -> void:
	var dialogs := manager.find_children("*", "Dialog", true, false).filter(func(d): return not d.is_queued_for_deletion())
	if dialogs.is_empty():
		_fail("应弹确认框")
		return
	dialogs[-1]._close(yes)
	await _frames(2)


func _room() -> VersusRoom:
	return manager.current_scene as VersusRoom


func _state() -> RunState:
	return session.client.state


## 房主那边自己这个座位的状态
func _truth() -> RunState:
	return session.host.run.seats[0].state


# ---------- 入口、准备房间 ----------

func _check_lobby() -> void:
	manager.get_node("MenuScene/Menu/multi_mode").pressed.emit()
	await _frames(1)
	var box: VersusLobby = manager.find_children("*", "VersusLobby", true, false)[0]
	_check(GameSettings.player_id.length() == 32 and GameSettings.player_name != "" and GameSettings.can_wear(GameSettings.player_avatar),
		"第一次进多人应生成编号、默认的名字和头像")
	_check(box.find_child("Resume", true, false) == null, "没有存档时不应有继续上次的房间")
	var id := GameSettings.player_id
	_press(box, "Edit")
	var card: PlayerCard = box.find_children("*", "PlayerCard", true, false)[0]
	card.edit.text = "一二三四五六七八"
	card.edit.text_changed.emit(card.edit.text)
	_same(card.edit.text, "一二三四五六", "名字最多 6 个汉字的宽度")
	card.edit.text = " abc小满 "
	card.choose("tiger")
	_press(card, "Ok")
	await _frames(1)
	GameSettings.load()
	_same([GameSettings.player_id, GameSettings.player_name, GameSettings.player_avatar], [id, "abc小满", "tiger"], "名片存进设置，编号不变")
	_same(box.find_child("Name", true, false).text, "abc小满", "选择框里的名片跟着变")
	_click_tile(box.find_child("Join", true, false))
	var join: JoinRoom = box.find_children("*", "JoinRoom", true, false)[0]
	_check(join.ok.disabled and join.port.text == "7777", "加入房间：这一期“加入”灰着")
	join.free()
	_click_tile(box.find_child("Create", true, false))
	var create: CreateRoom = box.find_children("*", "CreateRoom", true, false)[0]
	create.players.buttons[1].button_pressed = true
	create.password.text = "12"
	_press(create, "Ok")
	await _frames(1)
	_take(manager.get_node("VersusFlow"))
	guests = []
	await _tick(0.2)
	_check(_room() != null, "创建之后应进准备房间")
	_same([session.client.room.seats.size(), session.client.room.password, _room().my_seat()], [6, true, 0], "6 人、有密码、自己坐第一个")


func _check_room() -> void:
	var client := session.client
	var page := _room()
	_check(page.start_button.disabled, "没坐满不能开始")
	page.find_child("Players", true, false).chose.emit(0)
	await _tick(0.1)
	_same(client.room.seats.size(), 8, "切成 8 人")
	_press(page, "Password")
	var password: PasswordDialog = page.find_children("*", "PasswordDialog", true, false)[0]
	password.edit.text = ""
	password.submit()
	await _tick(0.1)
	_check(not client.room.password, "改成不设密码")
	_press(page.bars[1], "AddBot")
	await _tick(0.1)
	_check(client.room.seats[1].bot, "加人机")
	_press(page.bars[1], "Kick")
	await _tick(0.1)
	_check(client.room.seats[1].is_empty(), "去掉人机")
	var guest := await _join(1)
	_press(page.bars[1], "Kick")
	await _tick(0.1)
	_same([client.room.seats[1], guest.client.reason], [{}, "kicked"], "踢人")
	guests = []
	_press(page, "Stand")
	await _tick(0.1)
	_same([page.my_seat(), client.room.watchers.size()], [-1, 1], "去观战")
	_press(page.bars[0], "Sit")
	await _tick(0.1)
	_same(page.my_seat(), 0, "坐下")
	# 坐着的人点空位直接换过去，准备取消；按钮和整条都行
	_press(page.bars[0], "Ready")
	await _tick(0.1)
	_check(client.room.seats[0].ready, "准备了")
	_press(page.bars[3], "Sit")
	await _tick(0.1)
	_same([page.my_seat(), client.room.seats[3].ready, client.room.seats[0], client.room.watchers.size()], [3, false, {}, 0], "换到空位：准备取消，不经过观战")
	for pressed in [true, false]:
		page.bars[0].gui_input.emit(_left(pressed, page.bars[0].get_global_rect().get_center()))
	await _tick(0.1)
	_same(page.my_seat(), 0, "点空位那一条也换过去")
	for i in range(1, 8):
		_press(page.bars[i], "AddBot")
		await _tick(0.1)
	_check(page.start_button.disabled, "自己没准备不能开始")
	_press(page.bars[0], "Ready")
	await _tick(0.1)
	_check(not page.start_button.disabled, "坐满、都准备了能开始")
	_press(page, "Start")
	await _tick(0.2)
	_check(_build() != null, "开始之后应进备战页")
	_same(_build().plaque.info.life, 100, "牌子上的生命")


# ---------- 备战页 ----------

## 自己的手牌、场上摆成这样（房主那边改，客户端收到新的状态）；人机不动
func _set_up(hand: Array, lineup: Array = [], gold := 50) -> void:
	var state := _truth()
	state.hand = hand.map(func(id): return RunState.new_item(id))
	for k in RunState.LINEUP_SIZE:
		state.lineup_slots[k] = RunState.new_item(lineup[k]) if k < lineup.size() and lineup[k] else {}
	state.gold = gold
	state.level = 5
	state.pending_talents = []
	state.pending_cards = []
	_stock_shop(state, SHOP)
	var run := session.host.run
	run._start_build()
	for seat in run.seats:
		seat.bot_at = INF
	session.host._dirty = true
	await _tick(0.1)


func _hand() -> Array:
	return _state().hand.map(func(item): return item.card)


## 画面上的牌和状态对得上：手牌、场上每一项都有节点、卡面一样，没有多出来的
func _check_nodes(label: String) -> void:
	var board := _build().board
	var state := _state()
	var hand := state.hand.map(BuildBoard.ids_of)
	# 合成的动画还在飞时，落点上画的还是合成前的那张
	var merging: Array = board.get_children().filter(func(c): return c is MergeFx)
	if merging:
		await runner.create_timer(1.2).timeout
	var shown: Array = board.hand_node.player_hand.map(func(c): return [c.card_id, c.equip_id])
	_same(shown, hand, label + "：手牌的节点")
	for k in RunState.LINEUP_SIZE:
		var card = board.slots[k].card_in_slot
		var item: Dictionary = state.lineup_slots[k]
		_same([card.card_id, card.equip_id] if card else [], BuildBoard.ids_of(item) if item else [], "%s：第 %d 格" % [label, k])
	for pair in board._pairs:
		if board.place_of(pair[1]).is_empty():
			_fail("%s：有节点对不上状态" % label)


func _check_shop() -> void:
	await _set_up(["tiger"])
	var page := _build()
	var board := page.board
	_listen()
	board.tap_card(board.shop_cards[0])
	_same([_hand(), _state().gold], [["tiger", "soldier"], 49], "买牌预演，马上到手")
	_check("coin_buy" in Audio.recent, "买牌的声音")
	await _check_nodes("买牌")
	board.deploy(board.hand_node.player_hand[0])
	_same(_state().lineup_slots[0].get("card"), "tiger", "上场")
	await _tick(0.1)
	page.act("sell", [[RunState.HAND, 0]])
	await _tick(0.1)
	_same([_hand(), session.client.mismatches, session.client.waiting()], [[], 0, false], "卖牌，和房主对得上")
	_same(_truth().lineup_slots[0].get("card"), "tiger", "房主那边也上场了")
	await _check_nodes("卖牌")


func _check_waiting() -> void:
	await _set_up(["tiger", "porcupine"])
	var page := _build()
	session.hub.delay = 0.3
	var shop := _state().shop.duplicate()
	var gold := _state().gold
	page.econ.refresh_pressed.emit()
	_check(page.econ.refresh_button.has_node("WaitMark") and page.busy(), "等房主时刷新按钮上应转圈")
	page.board.tap_card(page.board.shop_cards[0])
	_same([_hand().size(), _state().gold], [2, gold], "等着的时候不收别的操作")
	_check(not page.board.can_pick(page.board.hand_node.player_hand[0]), "等着的时候牌拿不起来")
	await _tick(1.0)
	_check(not page.busy() and not page.econ.refresh_button.has_node("WaitMark"), "结果到了不再转圈")
	_check(_state().gold < gold and _state().shop == _truth().shop and _state().shop != shop, "刷新的结果和房主一样")
	await _check_nodes("刷新")
	session.hub.delay = 0.0
	await _tick(1.0)


func _check_drag() -> void:
	await _set_up(["tiger", "porcupine", "wooden_sword", "tiger"], ["soldier", "fairy"])
	var page := _build()
	var board := page.board
	_drag(board, board.hand_node.player_hand[1], board.slots[2].position)
	_same(_state().lineup_slots[2].get("card"), "porcupine", "拖上场")
	_drag(board, board.hand_node.player_hand[1], board.slots[0].position)
	_same(RunState.equip_id(_state().lineup_slots[0]), "wooden_sword", "拖着装备装上")
	_drag(board, board.slots[0].card_in_slot, board.slots[1].position)
	_same(_state().lineup_slots[1].get("card"), "soldier", "互换")
	await _check_nodes("拖放")
	# 拖着的时候别人那边变了：不打断
	board.start_drag(board.hand_node.player_hand[0])
	board.drag_to(board.slots[3].position)
	session.host.run.seats[1].state.gold += 5
	session.host._dirty = true
	await _tick(1.2)
	_check(board.card_being_dragged != null, "别人的变化不应打断拖动")
	# 自己的状态被换掉：放开，按新的画，没有留下半截的
	_truth().gold += 3
	session.host._dirty = true
	await _tick(0.1)
	_check(board.card_being_dragged == null and board.layer == null, "状态换了应放开拖着的牌")
	_check(board.hand_node.player_hand.all(func(c): return c.modulate == Color.WHITE), "放开之后不留影子")
	await _check_nodes("拖着的时候状态换了")
	_drag(board, board.hand_node.player_hand[0], board.slots[3].position)
	_same(_state().lineup_slots[3].get("card"), "tiger", "换了状态对象之后照样能拖")
	await _tick(0.1)
	_same(session.client.mismatches, 0, "拖放都对得上")


## 故意把客户端的状态改错一处：下一步校验不上，房主给整份的，整页重画
func _check_correction() -> void:
	await _set_up(["tiger", "porcupine"])
	var page := _build()
	_state().gold += 7
	page.act("drop", [[RunState.HAND, 0], [RunState.LINEUP, 0]])
	var before := _state()
	await _tick(0.1)
	_check(session.client.mismatches == 1 and _state() != before, "改错了应被校正")
	_same([_state().gold, page.econ.state], [_truth().gold, _state()], "校正之后页面拿的是新的状态")
	await _check_nodes("被校正")
	session.client.mismatches = 0


## 状态对象换了，没变的牌还是原来的节点；两张一样的卖掉一张，剩下的那张认得准；合成的留下节点
func _check_rebind() -> void:
	await _set_up(["tiger", "porcupine", "tiger", "soldier"], ["fairy"])
	var page := _build()
	var board := page.board
	var nodes: Array = board.hand_node.player_hand.duplicate()
	var front = board.slots[0].card_in_slot
	_truth().hand.remove_at(0)
	session.host._dirty = true
	await _tick(0.1)
	_check(board.hand_node.player_hand == nodes.slice(1), "少了第一张老虎，别的三张应还是原来的节点")
	_check(board.slots[0].card_in_slot == front, "场上的牌应还是原来的节点")
	# 换位置：节点跟着走
	var state := _truth()
	state.lineup_slots[3] = state.hand.pop_at(0)
	session.host._dirty = true
	await _tick(0.1)
	_check(board.slots[3].card_in_slot == nodes[1], "豪猪上场，节点跟着过去")
	await _check_nodes("状态对象换了")
	# 等房主的一步里合成：第三只老虎买来
	await _set_up(["tiger", "tiger"])
	session.client.ask("nothing")  # 有请求在等，后面的一步也要等房主
	session.hub.delay = 0.1
	var out := page.act("buy", [2], board.shop_cards[2])
	_same(out.reason, VersusClient.WAIT, "前面有在等的，买牌也等房主")
	await _tick(0.6)
	session.hub.delay = 0.0
	_same(_hand(), [CardDB.awakened_id("tiger")], "合成觉醒")
	await _check_nodes("等房主的一步里合成")
	await _tick(0.3)


func _check_ready_and_battle() -> void:
	await _set_up(["tiger"], ["soldier", "fairy"])
	var page := _build()
	_same(page.column.main, "idle", "主按钮是准备")
	page.column.main_button.pressed.emit()
	await _tick(0.1)
	_same([page.column.main, session.host.run.seats[0].ready], ["ready", true], "准备了")
	page.act("drop", [[RunState.HAND, 0], [RunState.LINEUP, 2]])
	await _tick(0.1)
	_same(page.column.main, "idle", "做别的操作就退出准备")
	page.column.main_button.pressed.emit()
	await _tick(0.1)
	page.column.main_button.pressed.emit()
	await _tick(0.1)
	_same(page.column.main, "idle", "再点一次是取消")
	page.column.main_button.pressed.emit()
	await _tick(0.1)
	for seat in session.host.run.seats:
		seat.ready = true
	session.host.run._check_ready()
	await _tick(0.05)
	_same([page.column.main, page.view.frozen, page.column.foe.frozen, page.column.timer.hot, page.column.timer.shown()], ["all", true, true, true, 5],
		"都准备了：跳到最后 5 秒、冻结、即将开战")
	# 冻结时别人的变化看不到
	var foe: int = VersusBuild.foe_of(page.view)[0]
	session.host.run.seats[foe].state.gold = 77
	session.host._dirty = true
	_listen()
	for k in 4:
		await _tick(1.0, 0.5)
		Audio._last.clear()
	_check(page.view.seats[foe].gold != 77, "冻结时看不到别人的变化")
	_same(Audio.recent.count(SoundRules.COUNTDOWN), 4, "倒计时每秒一下")
	page.board.start_drag(page.board.slots[0].card_in_slot)
	page.board.drag_to(page.board.slots[4].position)
	await _tick(1.2)
	_check(manager.has_node("main") and not page.visible and page.board.card_being_dragged == null, "到点开战，拖着的牌放开")
	if not manager.has_node("main"):
		return
	var battle: Node = manager.get_node("main")
	var view := session.client.view()
	_check(not battle.get_node("Controls").visible, "多人的战斗没有速度和跳过")
	_same(battle.options.lineups[2].map(func(u): return u[0]), ["soldier", "fairy", "tiger"], "自己在下面")
	# 自己这一边在下面时算出来的胜负，和房主按座位先后算的一样
	var fight: Dictionary = view.fights.filter(func(f): return f.a == 0 or f.b == 0 and not f.mirror)[0]
	var mine: String = fight.result if fight.a == 0 else {"win": "loss", "loss": "win", "draw": "draw"}[fight.result]
	_same({1: "loss", 2: "win", 3: "draw"}[battle.get_node("battle_manager").result().winner], mine, "本地演的胜负和房主的一样")
	var menu: GameMenu = battle.open_menu()
	_check(menu.find_child("Manage", true, false) != null and menu.find_child("Leave", true, false) != null, "战斗里的菜单：房间管理、退出房间")
	menu.free()
	await _check_waiting_fights(battle, fight)
	await _tick(view.total + 0.5, 2.0)
	_check(not manager.has_node("main") and page.visible, "战斗阶段结束回备战页")
	_same([_state().turn, page.plaque.info.turn], [2, 2], "第 2 回合")
	await _check_nodes("打完回来")


## 自己这一场先打完：结果下面有"等其他战斗结束"，都打完了收掉；别的都先打完的没有这一行
func _check_waiting_fights(battle: Node, mine: Dictionary) -> void:
	var fights: Array = session.client.view().fights
	var others := fights.filter(func(f): return f != mine)
	_check(others.size() == 3, "8 个人是四场")
	for f in others:
		f.ends = mine.ends + 1.5
	await _tick(mine.ends + 0.5 - session.client.seconds(), 0.5)
	var row: Control = battle.find_child("Waiting", true, false)
	for k in 100:  # 结果等音乐停了才出来（真实时间）
		if battle.get_node("%Result").is_visible_in_tree():
			break
		await runner.create_timer(0.02).timeout
	_check(battle.get_node("%Result").is_visible_in_tree() and row.is_visible_in_tree() and row.modulate.a == 1.0, "自己打完、别的还在打：写“等其他战斗结束”")
	await _tick(1.5, 0.5)
	_check(manager.has_node("main") and row.modulate.a == 0.0, "都打完了，那一行收掉，结果还在")
	for f in others:
		f.ends = mine.ends - 1
	battle.show_result(2, "")
	_check(battle.get_node("%Result").is_visible_in_tree() and not row.visible, "自己最后打完的没有这一行")


func _check_talent() -> void:
	await _set_up([])
	var page := _build()
	_truth().offer_talents(1)
	session.host._dirty = true
	await _tick(0.1)
	_check(page._talent_open(), "摆出天赋时自动打开选天赋的层")
	_same(page.column.main, "talent", "主按钮是选天赋")
	_check(page._layer_timer.is_visible_in_tree() and page._layer_timer.left > 0, "选天赋的层上有倒计时")
	page.talent_layer.close()
	await _tick(0.1)
	_check(not page._talent_open(), "收起之后不自己再打开")
	page.board.tap_card(page.board.shop_cards[0])
	_same(_hand(), ["soldier"], "收起之后商店照常用")
	page.column.main_button.pressed.emit()
	_check(page._talent_open(), "点选天赋再打开")
	page.talent_layer.chose.emit(1)
	await _tick(0.1)
	await runner.create_timer(TalentLayer.CHOSEN + 0.2).timeout
	await _tick(0.1)
	_same([_state().talents.size(), page._talent_open(), page.plaque.info.seats[0]], [1, false, _state().talents[0].id], "选了天赋，牌子上有了")
	# 到点没选：随机替他选
	await _set_up([], ["soldier"])
	_truth().offer_talents(2)
	session.host._dirty = true
	await _tick(0.1)
	await _tick(session.client.view().total + 0.2, 1.0)
	_check(manager.has_node("main") and _state().talents.filter(RunState.picked_talent).size() == 2, "到点没选的随机选了一个，照常开战")
	await _tick(session.client.view().total + 0.5, 2.0)
	_same(page._talent_open(), not _state().talent_offer().is_empty(), "回到备战页，选天赋的层跟着这一回合有没有天赋")


func _check_auction() -> void:
	await _set_up([])
	var page := _build()
	var run := session.host.run
	run.auction = VersusAuction.new(["soldier", "fairy", "tiger", "pixie", "sludge", "dryad", "butterfly", "porcupine"], run.rules.auction, run.time)
	run._enter(VersusRun.AUCTION, run.rules.auction.seconds)
	session.host._dirty = true
	await _tick(0.1)
	_check(page._auction.visible and page.busy(), "拍卖时是等待的样子，不能操作")
	await _tick(run.rules.auction.seconds + run.rules.auction.result + 0.2, 1.0)
	_same([page._auction.visible, _state().hand.size()], [false, 1], "拍卖完回备战页，手牌里多一张")
	await _check_nodes("拍卖完")


func _check_players() -> void:
	await _set_up([], ["soldier"])
	var page := _build()
	var foe: int = VersusBuild.foe_of(page.view)[0]
	page.column.list_button.pressed.emit()
	var list := page.players
	_same(list.rows.size(), 8, "玩家列表一人一行")
	_check(list.rows[foe].look == "foe" and list.rows[0].look == "me", "对手红框、自己金框")
	# 只重建变了的那一行
	var others: Array = range(8).filter(func(i): return i != 3).map(func(i): return list.rows[i])
	var changed: Control = list.rows[3]
	session.host.run.seats[3].state.gold = 66
	session.host._dirty = true
	await _tick(1.2)
	_check(list.rows[3] != changed and range(8).filter(func(i): return i != 3).map(func(i): return list.rows[i]) == others, "只有变了的一行重建")
	list.rows[foe].pressed.emit()
	_check(is_instance_valid(list.detail) and list.detail.seat == foe, "点一行打开细看")
	list.detail.close()
	list.show_tip("t001", list.rows[1])
	_check(list.find_child("TalentTip", true, false) != null, "点天赋的小图标出说明")
	list.hide_tip()
	list.close()
	await _frames(1)
	page.column.foe.pressed.emit()
	_check(page.players.detail.seat == foe, "点对手那一块打开他的细看")
	page.players.free()
	page.set_collapsed(true)
	await _frames(1)
	_check(page.strip.visible and not page.column.foe.visible, "收起商店：下面是对方一排，右下不重复")
	page.set_collapsed(false)
	await _frames(1)
	_check(page.column.foe.visible, "展开商店：对手回到右下")


# ---------- 房间管理、观战、离开 ----------

func _check_manage() -> void:
	var guest := await _join(1)
	guest.client.ask("claim", [1])
	await _tick(0.1)
	var menu := _build().open_menu()
	_press(menu, "Manage")
	await _frames(1)
	var panel := flow.panel
	_check(is_instance_valid(panel) and panel.find_child("Finish", true, false).disabled, "房间管理：还有真人在打，不能提前结束")
	_press(panel, "Refuse")
	await _tick(0.1)
	_check(session.client.room.asks.is_empty(), "拒绝接管")
	guest.client.ask("claim", [1])
	await _tick(0.1)
	_press(panel, "Accept")
	await _tick(0.1)
	_same(session.client.room.seats[1].name, "阿橘", "同意接管")
	_press(panel, "Pause")
	await _tick(0.1)
	_check(_build()._paused.visible and _build().busy(), "暂停：写着房主暂停了，不能操作")
	var left := _build().column.timer.left
	await _tick(2.0)
	_same(_build().column.timer.left, left, "暂停时倒计时不走")
	_press(panel, "Pause")
	await _tick(0.1)
	_check(not _build()._paused.visible, "继续")
	_press(panel.find_child("Seat1", true, false), "Kick")
	await _tick(0.1)
	_same([guest.client.reason, session.client.room.seats[1].online], ["kicked", false], "踢出在线的真人")
	_press(panel.find_child("Seat1", true, false), "ToBot")
	await _tick(0.1)
	_check(session.client.room.seats[1].bot, "掉线的换成人机")
	_connect_guest(guest)
	await _tick(0.1)
	_press(panel.find_child("Watchers", true, false), "Kick")
	await _tick(0.1)
	_same(guest.client.reason, "kicked", "踢出观战的人")
	guests = []
	panel.close()
	await _frames(1)


## 房主自己出局：页面变成观战的视角，能切换看谁，不能操作；没有在座的真人了，能提前结束
func _check_watch() -> void:
	await _set_up(["tiger"], ["soldier"])
	var page := _build()
	var seat := session.host.run.seats[0]
	seat.alive = false
	seat.life = -3
	seat.rank = 8
	seat.state.give_back()
	session.host._dirty = true
	await _tick(0.2)
	_check(page.readonly() and page.column.watching and page._frame.visible, "出局之后是观战的样子")
	var hand := _state().hand.size()
	var card = page.board.shop_cards.filter(func(c): return c != null)[0]
	_check(not page.board.can_pick(card), "观战时牌拿不起来")
	page.board.tap_card(card)
	var details := page.find_children("*", "CardDetail", true, false)
	_check(details.size() == 1 and details[0].actions.is_empty() and _state().hand.size() == hand, "观战时点牌是细看，没有按钮")
	for detail in details:
		detail.free()
	page.column.cells[5].pressed.emit()
	await _tick(0.2)
	_same([page.view.seat, page.plaque.info.seat], [5, 5], "切换看谁")
	await _check_nodes("观战换人")
	var panel := flow.open_manage()
	_check(not panel.find_child("Finish", true, false).disabled, "没有在座的真人时能提前结束")
	_press(panel, "Finish")
	await _tick(0.2)
	_check(manager.current_scene is VersusResult, "提前结束之后是结果")
	panel = null
	_press(manager.current_scene, "Leave")
	await _frames(3)
	_check(not manager.has_node("VersusFlow") and manager.find_children("*", "VersusLobby", true, false).size() == 1, "退出回到多人的入口")
	_close_lobby()


func _close_lobby() -> void:
	for box in manager.find_children("*", "VersusLobby", true, false):
		box.free()


## 提示的几个部件；退出要确认；房主那边断了时的对话框
func _check_kicked() -> void:
	await _open_room()
	_room().find_child("Back", true, false).pressed.emit()
	await _frames(1)
	await _answer(false)
	_check(_room() != null, "取消就不退出")
	flow._on_left(VersusClient.LOST)
	await _frames(1)
	await _answer(true)
	_check(flow.find_child("Reconnecting", true, false) != null, "等待：显示重连中")
	flow._on_left("room_closed")
	await _frames(3)
	var notices := manager.find_children("*", "Dialog", true, false)
	_check(notices.size() == 1 and manager.current_scene == null, "房间关了：回到入口，说一句为什么")
	for notice in notices:
		notice.free()
	_close_lobby()
	var toast := NetHint.toast(manager, "offline", "阿橘", 1, "掉线了")
	_check(toast.get_global_rect().size.x > 200, "掉线的提示")
	toast.free()


func _check_resume() -> void:
	await _open_mockup()
	var run := session.host.run
	run.snapshot = run.to_dict()
	VersusSave.write(run.snapshot)
	_build().open_menu().back_pressed.emit()
	await _frames(1)
	await _answer(true)
	await _frames(2)
	var box: VersusLobby = manager.find_children("*", "VersusLobby", true, false)[0]
	# 有能继续的存档时创建房间先确认一次
	for yes in [false, true]:
		_click_tile(box.find_child("Create", true, false))
		await _frames(1)
		_check(box.find_children("*", "CreateRoom", true, false).is_empty(), "先确认，不直接进创建的页面")
		await _answer(yes)
		_same(box.find_children("*", "CreateRoom", true, false).size(), 1 if yes else 0, "确认了才进创建的页面")
	box.find_children("*", "CreateRoom", true, false)[0].free()
	_check(VersusSave.check() == "", "只是打开创建的页面，存档还在")
	_click_tile(box.find_child("Resume", true, false))
	await _frames(1)
	_take(manager.get_node("VersusFlow"))
	guests = []
	await _tick(0.2)
	var page := _room()
	_same([session.client.room.stage, session.client.room.turn, page.my_seat()], [VersusHost.RESUME, 9, 0], "继续上次的房间：先进准备房间，回到自己的座位")
	_check(page.find_child("Sit", true, false) == null, "继续上次的房间不能换座位")
	_check(page.bars[2].find_child("ToBot", true, false) != null and page.start_button.disabled, "没回来的能换成人机，自己没准备不能继续")
	_press(page.bars[2], "ToBot")
	await _tick(0.1)
	_check(session.client.room.seats[2].bot, "换成人机")
	_press(page.bars[0], "Ready")
	await _tick(0.1)
	_press(page, "Start")
	await _tick(0.2)
	_same([_build() != null, session.client.view().turn], [true, 9], "接着第 9 回合打")
	# 存档接不上：写为什么，点不动
	await _quit()
	TestFiles.write(VersusSave.path, "{")
	TestFiles.write(VersusSave.path + ".bak", "{")
	box = manager._open_multi()
	var tile: TilePanel = box.find_child("Resume", true, false)
	_check(tile != null and not tile.clickable and tile.find_child("Note", true, false) != null, "存档读不了：灰着写原因")
	box.free()
	VersusSave.clear()


func _quit() -> void:
	flow.ask_leave()
	await _frames(1)
	await _answer(true)
	await _frames(2)
	_close_lobby()


# ---------- 手机、耗时、一整局 ----------

## 手机：备战页、房间、玩家列表、房间管理都在安全区里，右下那一列的点击范围不重叠；紧凑模式切了照样排得好
func _check_touch() -> void:
	await _open_mockup()
	await _tick(1.0)
	_measure_changed()
	var touch := global_var.touch
	global_var.touch = true
	SafeArea.simulated = SafeArea.MOCKUP
	var view := SubViewport.new()
	view.size = Vector2i(2376, 1080)
	runner.root.add_child(view)
	var safe := SafeArea.rect(view)
	var page: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	page.client = session.client
	view.add_child(page)
	await _frames(3)
	var column := page.column
	var controls: Array = [column.foe, column.list_button, column.sort_button, column.main_button]
	var hits: Array = controls.map(func(c): return Rect2(c.global_position + c.hit.position, c.hit.size))
	for a in hits.size():
		_check(safe.grow(1).encloses(hits[a]), "%s 的点击范围应在安全区里 %s" % [controls[a].name, hits[a]])
		_check(hits[a].size.x >= HitButton.HIT - 0.5 and hits[a].size.y >= 76, "%s 的点击范围太小 %s" % [controls[a].name, hits[a].size])
		for b in a:
			_check(not hits[a].grow(-0.5).intersects(hits[b]), "%s、%s 的点击范围重叠" % [controls[a].name, controls[b].name])
	_check(safe.encloses(page.plaque.get_global_rect()), "牌子在安全区里")
	for slot in page.slots:
		_check(not hits[0].intersects(Rect2(slot.global_position - slot.size / 2, slot.size)), "对手那一块的点击范围不伸进卡位")
	var list := page.open_players()
	await _frames(2)
	_check(safe.encloses(list._panel.get_global_rect()), "玩家列表在安全区里 %s" % list._panel.get_global_rect())
	for i in 8:
		var detail := list.open_detail(i)
		await _frames(2)
		_check(safe.grow(1).encloses(detail._panel.get_global_rect()), "细看在安全区里 %s" % detail._panel.get_global_rect())
		detail.free()
	list.free()
	var compact := GameSettings.compact
	GameSettings.compact = true
	page.set_collapsed(true)
	await _frames(2)
	_check(page.strip.visible and safe.encloses(page.foe_strip.mark.get_global_rect()), "收起商店的对方一排在安全区里")
	GameSettings.compact = compact
	page.free()
	var panel := HostPanel.open(view, session.client)
	await _frames(2)
	_check(safe.encloses(panel._panel.get_global_rect()), "房间管理在安全区里 %s" % panel._panel.get_global_rect())
	panel.free()
	view.free()
	SafeArea.simulated = {}
	global_var.touch = touch
	await _quit()
	VersusSave.clear()


## 一次 changed 页面花多少毫秒：别人的变化（一个人、玩家列表开着）、自己的状态整个换了
func _measure_changed() -> void:
	var page := _build()
	var run := session.host.run
	var parts := {}
	var measure := func(name: String, change: Callable) -> void:
		var total := 0.0
		for k in 20:
			change.call(k)
			session.host._dirty = true
			session.advance(1.05)
			var at := Time.get_ticks_usec()
			page._process(0)
			total += (Time.get_ticks_usec() - at) / 1000.0
		parts[name] = snappedf(total / 20, 0.01)
	run.deadline = INF  # 别走到冻结
	for seat in run.seats:
		seat.bot_at = INF
	measure.call("别人的金币变了", func(k): run.seats[3].state.gold = k)
	measure.call("对手的阵容变了", func(k): run.seats[1].state.lineup_slots[5] = RunState.new_item(["dryad", "tiger"][k % 2]))
	page.open_players()
	measure.call("玩家列表开着、一个人的阵容变了", func(k): run.seats[1].state.lineup_slots[5] = RunState.new_item(["dryad", "tiger"][k % 2]))
	page.players.free()
	measure.call("自己的状态整个换了", func(k): run.seats[0].state.gold = 20 + k % 2)
	run.deadline = run.time + 30.0
	print("多人的页面：一次 changed（毫秒）%s" % parts)


## 页面上房主加 7 个人机，由测试替房主点，打到结束
func _check_whole_game() -> void:
	await _open_room()
	for i in range(1, 8):
		_press(_room().bars[i], "AddBot")
		await _tick(0.1)
	_press(_room().bars[0], "Ready")
	await _tick(0.1)
	_press(_room(), "Start")
	await _tick(0.2)
	var turns := 0
	var out := false
	while not manager.current_scene is VersusResult and turns < 60:
		var view := session.client.view()
		turns = maxi(turns, view.turn)
		var page := _build()
		if view.phase == VersusRun.BUILD and not page.readonly() and not view.frozen:
			await _play_turn(page)
			await _check_nodes("第 %d 回合" % view.turn)
		elif page.readonly() and not out:
			out = true
			_check(page.column.watching or view.phase != VersusRun.BUILD, "出局之后观战")
		await _tick(2.0, 2.0)
	_check(manager.current_scene is VersusResult, "一局应打得完，实际第 %d 回合" % turns)
	_same(session.client.mismatches, 0, "一整局里预演都对得上")
	_check(not VersusSave.exists(), "打完了存档删掉")
	print("多人的页面：一局 %d 回合" % turns)
	if manager.current_scene is VersusResult:
		_same(manager.current_scene.find_child("Column", true, false).find_children("Rank*", "HBoxContainer", false, false).size(), 8, "结果列出八个人")
		_press(manager.current_scene, "Leave")
	await _frames(3)
	_close_lobby()


## 替房主打一个回合：选天赋、选待选的牌、买得起的都买、上场、刷新一次、升级、准备
func _play_turn(page: VersusBuild) -> void:
	if page._talent_open():
		page.talent_layer.chose.emit(0)
		await _tick(0.1)
		await runner.create_timer(TalentLayer.CHOSEN + 0.1).timeout
	while not _state().card_offer().is_empty():
		page.choose_pending(0)
		await _tick(0.1)
	for round in 2:
		for card in page.board.shop_cards.duplicate():
			if card and is_instance_valid(card) and card.shop >= 0 and page.board.can_pick(card):
				page.board.tap_card(card)
				await _tick(0.05)
		while _state().first_empty_slot() >= 0:
			var free: Array = page.board.hand_node.player_hand.filter(func(c): return c.card_id != "" and not ItemDB.has(c.card_id))
			if free.is_empty():
				break
			page.board.deploy(free[0])
			await _tick(0.05)
		if round == 0:
			page.econ.refresh_pressed.emit()
			await _tick(0.1)
	page.econ.buy_level_pressed.emit()
	await _tick(0.1)
	if page.column.main == "idle":
		page.column.main_button.pressed.emit()
	await _tick(0.1)
