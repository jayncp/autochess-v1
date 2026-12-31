extends "res://tests/versus_page_harness.gd"
## 多人的页面测试，由 smoke_tests.gd 的冒烟流程调用：一个进程里自己当房主（内存里的连接），钟由测试拨。
## - 从主菜单进多人：改名片、创建、加入的样子；准备房间的每个按钮（加人机、去掉、切人数、密码、踢人、观战和坐下、开始灰不灰）；
## - 备战页：买、卖、上场、刷新（等房主的：转圈、等着的时候不收别的操作）、准备和取消、都准备了跳到最后 5 秒（冻结、倒计时的声音）、到点开战，
##   打完回备战页；选天赋、收起、到点随机选；玩家列表、细看、天赋的说明；拖放、被校正时整页重画、状态对象换了之后牌和节点对得上；
## - 房间管理的每个按钮、暂停；观战的视角；连接的提示；退出、被踢；继续上次的房间；
## - 一局从头打到尾（页面上由测试替房主点）；手机的安全区和点击范围；一次 changed 页面花多少毫秒（打印出来）。

## - 线上联机的几页（走内存里的假中转 fake_relay.gd）。

const FakeRelay := preload("res://tests/fake_relay.gd")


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
	await _check_two_bids()
	await _check_switch()
	await _check_mirror()
	await _check_quit_room()
	await _check_game_room()
	await _check_reconnect()
	await _check_claim()
	await _check_players()
	await _check_rail()
	await _check_manage()
	await _check_out()
	await _check_watch()
	await _check_kicked()
	await _check_online()
	await _check_resume()
	await _check_records()


## 另一组（versus_game）：手机、耗时、一整局打两遍
func run_games(manager_: Node) -> void:
	manager = manager_
	VersusSave.clear()
	seed(5)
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
	await _check_join(join)
	_click_tile(box.find_child("Join", true, false))
	join = box.find_children("*", "JoinRoom", true, false)[0]
	_same(join.address.text, "192.168.1.23:46011", "记着上次填的地址")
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


## 加入房间的页面：找到的房间一列（空的、有密码的、版本对不上的、去掉的）、地址看不懂；连接用内存里的假连接：要密码、密码错、满了、取消、进去
func _check_join(join: JoinRoom) -> void:
	join.listening = false
	join.finder.stop()
	var nowhere := VersusMemoryHub.new()  # 没人送消息，一直在连
	join.dial = func(_where, password): return _far_session(nowhere, password)
	await _frames(1)
	_check(join._empty.is_visible_in_tree() and join._list.get_child_count() == 0 and join.ok.disabled, "没有房间：提示一句，没填地址“加入”灰着")
	for info in ROOMS:
		join.finder.hear(VersusLan.encode(info.merged({"versions": VersusWire.versions().merged(info.versions, true)}, true)), "10.0.0.%d" % info.people, 100.0)
	await _frames(2)
	var rows := join._list.get_children()
	_same(rows.map(func(r): return [r.find_child("Title", true, false).text, tr(r.find_child("State", true, false).text), r.clickable, r.find_child("Lock", true, false).modulate.a > 0]),
		[["阿橘的房间", "等待中", true, false], ["北风吹的房间", "等待中", true, true], ["豆包的房间", "第 4 回合", true, false],
			["夜猫子的房间", "房主的版本旧", false, false], ["青柠的房间", "你的版本旧", false, false], ["糯米团子的房间", "数据不一样", false, false]], "找到的房间")
	_check(not join._empty.visible, "有房间就不提示")
	_click_tile(rows[3])
	_check(join.session == null, "版本对不上的点不了")
	_click_tile(rows[1])
	_same([join.session != null, join._where], [true, {"address": "10.0.0.3", "port": 46010}], "点一条就连")
	join.cancel()
	_check(join.session == null, "取消")
	join.finder.rooms = []
	await _frames(1)
	_check(join._empty.visible and join._list.get_child_count() == 0, "没有了就去掉")
	join.address.text = "192.168.1"
	join.address.text_changed.emit(join.address.text)
	_press(join, "Ok")
	await _frames(1)
	_check(join.session == null and GameSettings.join_address == "", "地址看不懂：不连、不记")
	await _answer(true)
	join.address.text = "192.168.1.23:46011"
	_press(join, "Ok")
	_same([join._where, GameSettings.join_address], [{"address": "192.168.1.23", "port": 46011}, "192.168.1.23:46011"], "填了端口的地址")
	_check(join.find_child("Reconnecting", true, false) != null, "正在连的时候盖一层")
	join.session.client._gone(VersusClient.LOST)
	await _frames(1)
	_check(join.session == null and _notice().contains("连不上"), "连不上：说一句，留在这一页")
	await _answer(true)
	# 假的房间：有密码
	var hub := VersusMemoryHub.new()
	var far := VersusHost.new(hub.host, "far", func(_sim): return 5.0)
	far.password = "12"
	var deliver := func():
		hub.deliver(0)
		await _frames(1)
	_dial(join, hub)
	await deliver.call()
	var dialog: PasswordDialog = join.find_children("*", "PasswordDialog", true, false)[0]
	_check(join.session == null and join.find_children("*", "Dialog", true, false).is_empty(), "要密码：第一次只弹密码框")
	dialog.free()
	_dial(join, hub, "3")
	await deliver.call()
	_check(_notice().contains("密码不对"), "密码不对说一句")
	await _answer(true)
	join.find_children("*", "PasswordDialog", true, false)[0].free()
	far.password = ""
	far.stage = VersusHost.GAME
	far.run = VersusRun.new(RunConfig.for_versus(1), func(_sim): return 5.0)
	for i in VersusHost.MAX_WATCHERS:
		var link := hub.join()
		var watcher := VersusClient.new("w%d" % i, "观众", "tiger")
		watcher.connect_to(link)
		hub.set_meta("w%d" % i, [link, watcher])
	hub.deliver(0)
	_dial(join, hub)
	await deliver.call()
	_check(_notice().contains("满了"), "满了：%s" % _notice())
	await _answer(true)
	far.run = null
	far.stage = VersusHost.PREP
	var got := []
	join.joined.connect(func(s): got.append(s))
	for c in join.joined.get_connections():  # 不真的交给场景管理器
		if c.callable.get_object() is VersusLobby:
			join.joined.disconnect(c.callable)
	_dial(join, hub)
	await deliver.call()
	_check(got.size() == 1 and join.session == null and got[0].get_parent() == null and got[0].client.inside, "进去了：把连接交出去")
	for s in got:
		s.free()
	join.close()
	await _frames(1)


## 换成内存里的假连接
func _dial(join: JoinRoom, hub: VersusMemoryHub, password := "") -> void:
	join.take(_far_session(hub, password))


func _far_session(hub: VersusMemoryHub, password: String) -> VersusSession:
	var made := VersusSession.new()
	made.manual = true
	made._setup()
	made.client.password = password
	made.client.connect_to(hub.join())
	return made


## 最上面的对话框里写的
func _notice() -> String:
	var dialogs := manager.find_children("*", "Dialog", true, false).filter(func(d): return not d.is_queued_for_deletion())
	return "" if dialogs.is_empty() else "".join(dialogs[-1].find_children("*", "Label", true, false).map(func(l): return tr(l.text)))


func _check_room() -> void:
	var client := session.client
	var page := _room()
	page.addresses = func(): return ["192.168.1.23:46010", "100.64.0.7:46010"]
	page.show_room()
	_same(page._foot.find_children("*", "Label", true, false).slice(1).map(func(l): return l.text), ["192.168.1.23:46010", "100.64.0.7:46010"], "房主的地址都列出来")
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
	var six: Button = page.find_child("Players", true, false).buttons[1]
	_check(not six.disabled, "7、8 号没有真人：能切成 6 人")
	guest.client.ask("sit", [7])
	await _tick(0.1)
	six = page.find_child("Players", true, false).buttons[1]
	_check(six.disabled, "8 号坐着真人：6 人点不了")
	guest.client.ask("sit", [1])
	await _tick(0.1)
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
		seat.bot = null  # 最后几秒也不替他们做完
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
	var until := Time.get_ticks_msec() + 2000
	while board.get_children().any(func(c): return c is MergeFx) and Time.get_ticks_msec() < until:
		await runner.process_frame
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
	var dimmed := func() -> bool: return page.board.shop_cards.any(func(c): return c and c.modulate != Color.WHITE)
	page._process(0.05)
	_check(not dimmed.call(), "刚点的一小段不压暗")
	page._process(0.1)
	_check(page.board.shop_cards.all(func(c): return c == null or c.modulate == ShopOffer.DIM), "还没到：商店压暗")
	page.board.tap_card(page.board.shop_cards[0])
	_same([_hand().size(), _state().gold], [2, gold], "等着的时候不收别的操作")
	_check(not page.board.can_pick(page.board.hand_node.player_hand[0]), "等着的时候牌拿不起来")
	await _tick(1.0)
	_check(not page.busy() and not page.econ.refresh_button.has_node("WaitMark"), "结果到了不再转圈")
	_check(not dimmed.call(), "到了恢复")
	_check(_state().gold < gold and _state().shop == _truth().shop and _state().shop != shop, "刷新的结果和房主一样")
	await _check_nodes("刷新")
	# 等着的时候再点刷新、买经验：排着，前一个到了接着做；买牌不排
	_truth().gold = 100
	session.host.resync()
	await _tick(1.0)
	var before := _truth().gold
	var refreshes := []
	var listening := session.host.run.on_op
	session.host.run.on_op = func(seat, op, args, events, auto):
		if seat == session.client.view().me:
			refreshes.append(op)
		listening.call(seat, op, args, events, auto)
	page.econ.refresh_pressed.emit()
	page.econ.refresh_pressed.emit()
	page.econ.buy_level_pressed.emit()
	page.board.tap_card(page.board.shop_cards[0])
	_same([page._queue.size(), _hand().size()], [2, 2], "排着两个，买牌没有排")
	await _tick(4.0)
	_same(refreshes, ["refresh", "refresh", "buy_level"], "都做了，按先后")
	_check(_state().gold < before and _state().gold == _truth().gold and _state().shop == _truth().shop and not page.busy() and not dimmed.call(), "做完和房主一样")
	# 排着的那一步钱不够：不做
	await _tick(0.1)
	_truth().gold = _truth().refresh_cost()
	session.host.resync()
	await _tick(1.0)
	refreshes.clear()
	page.econ.refresh_pressed.emit()
	page.econ.refresh_pressed.emit()
	await _tick(2.0)
	_same([refreshes, _state().gold, page._queue.size(), page.busy()], [["refresh"], 0, 0, false], "钱不够：第二次没做")
	# 等着的时候暂停了：排着的不做了
	_truth().gold = 20
	session.host.resync()
	await _tick(1.0)
	refreshes.clear()
	page.econ.refresh_pressed.emit()
	page.econ.refresh_pressed.emit()
	session.client.ask("pause")
	await _tick(1.0)
	_same([refreshes.count("refresh"), page._queue.size()], [1, 0], "暂停了：排着的丢掉")
	session.client.ask("unpause")
	await _tick(1.0)
	session.host.run.on_op = listening
	session.hub.delay = 0.0
	# 很快就到的：一次都没有暗过
	page.econ.refresh_pressed.emit()
	page._process(0.03)
	_check(page.busy() and not dimmed.call(), "一瞬间就到的不压暗")
	await _tick(0.1)
	_check(not page.busy() and not dimmed.call(), "到了")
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
	_listen()
	await _tick(mine.ends - 0.1 - session.client.seconds(), 0.25)
	await _tick(0.15, 0.15)
	var row: Control = battle.find_child("Waiting", true, false)
	_check(battle.get_node("%Result").is_visible_in_tree() and row.is_visible_in_tree() and row.modulate.a == 1.0, "自己打完、别的还在打：写“等其他战斗结束”")
	_same(Audio.current, "battle", "自己打完，音乐接着放")
	_same(_result_sounds(), 1, "看着自己那一场演完：响一声")
	await _tick(1.5, 0.5)
	_check(manager.has_node("main") and row.modulate.a == 0.0, "都打完了，那一行收掉，结果还在")
	for f in others:
		f.ends = mine.ends - 1
	battle.show_result(2, "")
	_check(battle.get_node("%Result").is_visible_in_tree() and not row.visible, "自己最后打完的没有这一行")


## 从 _listen 起胜负的声音响了几次
func _result_sounds() -> int:
	return Audio.recent.count("victory") + Audio.recent.count("defeat")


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


const LOTS := ["star_mage", "fairy", "tiger", "pixie", "sludge", "dryad", "butterfly", "porcupine"]


## 摆一场拍卖，人机不出价；自己有 gold 金币
func _open_auction(gold := 10) -> AuctionLayer:
	await _set_up([], [], gold)
	var run := session.host.run
	run.auction = VersusAuction.new(LOTS, run.rules.auction, run.time)
	for id in LOTS:
		run.pool.take(id)
	run._enter(VersusRun.AUCTION, run.rules.auction.seconds)
	session.host._dirty = true
	await _tick(0.1)
	return _build().auction


## 别的座位出价
func _rival(seat: int, i: int, price: int) -> void:
	_same(session.host.run.act(seat, "bid", [i, price]).reason, "", "第 %d 个座位出价" % seat)
	_hush()
	await _tick(0.1)


## 人机被顶掉之后不自己再出
func _hush() -> void:
	for seat in session.host.run.seats:
		seat.bot_at = INF


func _check_auction() -> void:
	var layer := await _open_auction()
	var page := _build()
	var run := session.host.run
	_check(layer.is_visible_in_tree() and page.busy() and layer.lots.size() == 8, "拍卖盖在备战页上，八张牌，不能操作备战")
	_check(not layer.bid_button.visible, "没选中时没有出价")
	_check(layer.lots.all(func(lot): return lot.look.left == 0), "没顺延的牌上没有小倒计时")
	_check(page.get_node("Gear").z_index > layer.z_index, "齿轮在拍卖上面")
	# 选中
	await _rival(1, 3, 0)
	layer.tap(3)
	_check(layer.selected == 3 and layer.bid_button.visible and layer._price == 1 and layer.lots[3].look.selected, "点一张选中，出价比现价高 1")
	await _tick(0.1)
	await _rival(2, 5, 0)
	_same(layer.selected, 3, "别人出价不影响选中的")
	# 细看：右键、快看
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	layer.lots[0].holder.gui_input.emit(right)
	var details := page.find_children("*", "CardDetail", true, false)
	_check(details.size() == 1 and details[0].card_id == LOTS[0], "右键细看")
	for detail in details:
		detail.free()
	if not global_var.touch:
		layer.lots[0].holder.mouse_entered.emit()
		page.peek._pending.due = 0
		page.peek._process(0)
		_check(page.peek.visible, "悬停快看")
		layer.lots[0].holder.mouse_exited.emit()
	# 出价：等房主时转圈，不能再出
	session.hub.delay = 0.3
	_listen()
	layer.bid_button.pressed.emit()
	_check(layer.lots[3].holder.has_node("WaitMark") and page.bidding(), "出了价、没回来时牌上转圈")
	layer.tap(0)
	_check(layer.selected == 3, "等着的时候不能选别的")
	await _tick(0.8)
	_hush()
	session.hub.delay = 0.0
	_same([layer.mine, layer.selected, "coin_buy" in Audio.recent, layer.lots[3].holder.has_node("WaitMark")], [3, -1, true, false], "领先了")
	_check(layer.lots[3].find_child("Mine", true, false) != null and layer.lots[0].look.dim and not layer.lots[3].look.dim, "领先的亮着，别的压暗")
	layer.tap(0)
	_same(layer.selected, -1, "领先着一张时别的点不了")
	# 被顶掉
	_listen()
	await _rival(4, 3, 2)
	_check(layer.mine < 0 and layer.lots[3].find_child("Beaten", true, false) != null and "reject" in Audio.recent, "被顶掉：抖一下、写被谁顶掉")
	_check(not layer.lots[0].look.dim, "别的牌又能点了")
	# 金币不够
	_truth().gold = 2
	session.host._dirty = true
	await _tick(0.1)
	layer.tap(3)
	_check(layer.bid_button.visible and layer.bid_button.disabled and layer._price == 3, "金币不够：出价灰着")
	layer.tap(3)
	await _tick(0.1)
	_same(run.auction.cards[3].leader, 4, "金币不够时双击也不出")
	# 双击
	layer._tapped = [-1, 0]
	layer.tap(6)
	layer.tap(6)
	await _tick(0.1)
	_same([layer.mine, run.auction.cards[6].leader], [6, 0], "双击直接出价")
	# 最后三秒：这张自己顺延，别的到点定下来
	await _tick(18.5 - session.client.seconds(), 0.5)
	await _rival(5, 6, 1)
	_check(layer.lots[6].look.left == 3 and layer.lots[6].find_child("Left", true, false) != null, "顺延的牌有自己的倒计时 %s" % layer.lots[6].look.left)
	await _tick(20.3 - session.client.seconds(), 0.25)
	_same([layer.timer.shown(), layer.lots[0].closed, layer.lots[6].closed, layer.visible, layer.done], [0, true, false, true, false], "别的都定下来了，这一张还在拍")
	layer.tap(0)
	_same(layer.selected, -1, "定下来的点不了")
	layer.tap(6)
	_same(layer.selected, 6, "顺延的还能出")
	# 结束：谁拿到哪张、随机的写随机
	await _tick(22.0 - session.client.seconds(), 0.25)
	var auction: Array = session.client.view().auction
	_check(layer.done and layer._ring.visible and not layer.timer.visible and not layer.bid_button.visible, "结束：小倒计时")
	_same(auction.map(func(lot): return lot.random), [true, true, true, false, true, false, false, true], "没人出价的是随机分的")
	_same(auction.map(func(lot): return lot.leader).filter(func(who): return who < 0), [], "每张都有人拿到")
	var got: String = auction[layer.mine].card
	_same([layer.lots[layer.mine]._price_text(), _truth().gold], [tr("ui.versus.random"), 2], "随机分到的不花钱")
	_check(page.board.hand_node.player_hand.is_empty(), "看结果时手牌还没画上")
	_listen()
	await _tick(3.1, 0.5)
	_check(not layer.visible, "停 3 秒回备战页")
	_same(_hand(), [got], "拿到的牌在手牌里")
	var card = page.board.hand_node.player_hand[0]
	_check(page.board.has_node("Landing") and card.position.y < card.starting_position.y, "牌从上方落下来")
	await runner.create_timer(VersusBuild.LAND_TIME + 0.4).timeout
	_check(not page.board.has_node("Landing") and card.position.is_equal_approx(card.starting_position) and is_zero_approx(card.rotation), "落进手牌")
	_check("drop" in Audio.recent, "落下的声音")
	await _check_nodes("拍卖完")
	# 每个活着的座位都领先着一张：马上结束；凑成三张的合成
	layer = await _open_auction()
	_truth().hand = ["star_mage", "star_mage"].map(func(id): return RunState.new_item(id))
	session.host._dirty = true
	await _tick(0.1)
	for i in range(1, 8):
		await _rival(i, i, 0)
	_check(not layer.done, "还差自己")
	layer.tap(0)
	layer.tap(0)
	await _tick(0.1)
	_check(layer.done and session.client.seconds() < 1, "都领先着：马上结束")
	await _tick(3.1, 0.5)
	_same(_hand(), [CardDB.awakened_id("star_mage")], "拍到第三张：合成")
	await _check_nodes("拍到第三张")


## 两个人抢同一张：先到的领先，后到的没成，看到新的价
func _check_two_bids() -> void:
	var guest := await _join(1)
	session.client.ask("give", [guest.client.no, 1])
	await _tick(0.1)
	var layer := await _open_auction()
	session.hub.delays[guest.conn] = 0.3
	guest.client.act("bid", [2, 0])
	layer.tap(2)
	layer.bid(2)
	await _tick(0.1)
	_same(layer.mine, 2, "自己先到")
	var replies := []
	guest.client.replied.connect(func(_seq, op, reason, _events): replies.append([op, reason]))
	await _tick(1.0, 0.1)
	_same([replies, session.host.run.auction.cards[2].leader], [[["bid", "price"]], 0], "后到的价已经变了，不算")
	_same([guest.client.view().auction[2].leader, guest.client.view().auction[2].price], [0, 0], "他看到现在是谁领先")
	guest.client.act("bid", [2, 1])
	await _tick(1.0, 0.1)
	_same([layer.mine, layer.lots[2].look.lot.price], [-1, 1], "照新的价出，把自己顶掉了")
	session.hub.delays.clear()
	# 反过来：自己的晚到
	session.hub.delay = 0.3
	layer.tap(5)
	layer.bid(5)
	session.host.run.act(3, "bid", [5, 0])
	_listen()
	await _tick(1.0, 0.1)
	session.hub.delay = 0.0
	_check(layer.mine < 0 and "reject" in Audio.recent and not page_bidding(), "自己的晚到：抖一下，还能再出")
	guest.client.leave()
	guests = []
	await _tick(30, 1.0)
	session.client.ask("to_bot", [1])
	await _tick(0.1)


func page_bidding() -> bool:
	return _build().bidding()


# ---------- 战斗 ----------

## 到战斗阶段：自己 mine 对别人的，别的座位 rest（阵容是角色的列表）；配对固定 0-1、2-3、4-5、6-7
func _open_battle(mine: Array, rest: Array) -> VersusBattle:
	await _set_up([], mine)
	var run := session.host.run
	run.history[-1] = {"pairs": [[1, 0], [2, 3], [4, 5], [6, 7]], "mirror": []}
	for i in range(1, 8):
		var team: Array = rest[i - 1]
		for k in RunState.LINEUP_SIZE:
			run.seats[i].state.lineup_slots[k] = RunState.new_item(team[k]) if k < team.size() else {}
	run.deadline = run.time + 0.01
	await _tick(0.05, 0.05)
	return manager.get_node("main").options.versus.head if manager.has_node("main") else null


const LONG := ["shield_guard", "shield_guard", "fairy", "soldier", "tiger"]
const SHORT := ["soldier"]


## 切换看谁：别人正在打的、打完了的、切回来；胜负的声音只响一次；自己接管了座位换成那一场
func _check_switch() -> void:
	# 自己这一场长、赢不赢都行；2-3 最短；4-5 中间
	var head := await _open_battle(LONG, [LONG, SHORT, [], ["tiger", "soldier"], ["soldier", "fairy"], LONG, LONG])
	if head == null:
		_fail("没有开战")
		return
	var battle: Control = manager.get_node("main")
	var play: Node = battle.get_node("battle_manager")
	var view := session.client.view()
	_same([head.own, head.shown, head.chips.size(), VersusBattle.sides_of(view, 0).map(func(s): return s.seat)], [0, 0, 4, [1, 0]], "先看自己的一场，自己在下面")
	_check(battle.get_node("Controls").visible == false and not battle._enemy_tag.visible, "没有速度、旗帜")
	_check(head.chips[0].position.y < head.chips[2].position.y, "自己的一场排在最前面")
	_check(not head.back_button.visible and head.list_button.visible, "看着自己的：没有“回到自己”")
	_check(head.rail.cells[0].look.on and head.rail.cells[1].look.on and head.rail.cells[0].look.me and not head.rail.cells[2].look.on, "玩家的一列：正在看的两个人亮框")
	_check(head._names[1].find_child("Level", true, false) != null, "大头像旁边有等级")
	_listen()
	await _tick(3.0)
	# 玩家的一列点一格：切到他那一场，再从“回到自己”切回来
	head.rail.cells[5].pressed.emit()
	_same([head.shown, head.back_button.visible, head.rail.cells[4].look.on, head.rail.cells[0].look.on], [2, true, true, false], "点一格切到他那一场")
	head.back_button.pressed.emit()
	_same([head.shown, head.back_button.visible], [0, false], "回到自己")
	head.rail.cells[1].pressed.emit()
	_same(head.shown, 0, "点正在看的那一场的人不动")
	# 战斗里的玩家列表：跟着变，点一行是细看
	head.list_button.pressed.emit()
	session.host.run.seats[3].streak = 9
	session.host._dirty = true
	await _tick(1.2)
	_same(head.players.view.seats[3].streak, 9, "开着的玩家列表跟着变")
	head.players.rows[3].pressed.emit()
	_check(is_instance_valid(head.players.detail) and head.players.detail.seat == 3, "点一行是细看")
	head.players.free()
	var clock := func() -> float: return VersusClock.replay_at(session.client.seconds())
	# 正在打的
	_press(head, "Fight2")
	_check(head.shown == 2 and absf(play._clock - clock.call()) < 0.001, "切过去接在现在这一秒")
	_same(play.player_battle_fields.values().map(func(side): return side.size()), [2, 2], "是那一场的牌")
	_same(Audio.current, "battle", "切换时音乐不断")
	# 打完了的：2 号对空的阵容，一开始就结束
	var ends: float = view.fights[1].ends
	await _tick(maxf(ends + 0.2 - session.client.seconds(), 0))
	_check(head.chips[1].find_child("Won", true, false) != null and head.chips[0].find_child("Won", true, false) == null, "打完的在赢家头像上有“胜”")
	_check(head.rail.cells[2].look.won and head.rail.cells[3].look.lost and not head.rail.cells[0].look.won and not head.rail.cells[0].look.lost, "玩家的一列：打完的赢了有“胜”、输了压暗")
	_press(head, "Fight1")
	var winner := play.winner as int
	_check(play._ended and winner == (2 if VersusBattle.sides_of(view, 1)[1].seat == 2 else 1), "切到打完了的：直接是结果")
	_same(battle.get_node("%Result").text, tr("ui.versus.someone_wins") % view.seats[2].name, "写谁赢了")
	_same(battle.find_child("Loss3", true, false).get_child(1).text, "−%d" % view.fights[1].losses[1], "输的人扣了多少")
	_same(play.player_battle_fields.values().map(func(side): return side.size()).max(), 1, "剩下的牌停在场上")
	_check(battle._backing.visible and battle.find_child("Waiting", true, false).visible, "别的还在打")
	_press(head, "Fight0")
	_check(not play._ended and play.winner == 0 and not battle._backing.visible and not battle.get_node("%Result").is_visible_in_tree(), "切回自己：接着打，结果收掉")
	_same(_result_sounds(), 0, "别人的胜负不响")
	# 自己演完的那一刻正看着别的：不响，切回来也不补
	_press(head, "Fight3")
	await _tick(view.fights[0].ends - 0.1 - session.client.seconds(), 0.25)
	_same(_result_sounds(), 0, "还没演完")
	await _tick(0.2, 0.1)
	_same(_result_sounds(), 0, "正看着别人的：不响")
	Audio._last.clear()
	_press(head, "Fight0")
	await _tick(0.5)
	_same([_result_sounds(), play._ended, battle.get_node("%Result").text != ""], [0, true, true], "切回来不补，停在自己的结果上")
	_same(battle.get_node("%Result").text in [tr("ui.battle.win"), tr("ui.battle.lose"), tr("ui.battle.draw")], true, "自己的写胜利、失败、平局")
	_check(battle.find_child("Damage", true, false).is_visible_in_tree(), "扣了多少")
	# 每一场都演完了：红色的 3、2、1；正看着哪一场都一样
	var last: float = view.fights.map(func(f): return f.ends).max()
	_same(head._pill_key[2], 0 if session.client.seconds() < last else 3, "还有没演完的：照常写倍速和时间")
	await _tick(maxf(last - 0.3 - session.client.seconds(), 0), 1.0)
	_same([head._pill_key[0] > 0, head._pill_key[2]], [true, 0], "最后一场快演完了")
	var counts := []
	for k in 3:
		await _tick(last + k + 0.4 - session.client.seconds(), 0.25)
		counts.append(head._pill_key.duplicate())
		_press(head, "Fight%d" % (k + 1))
	_same(counts, [[0, 0, 3], [0, 0, 2], [0, 0, 1]], "都演完了：倒数，没有倍速")
	var late := VersusBattle.create(session.client)
	late._update(session.client.view())
	_same(late._pill_key, [0, 0, 1], "这时才进来的直接是对的数")
	late.free()
	await _tick(session.client.view().total + 0.3 - session.client.seconds(), 1.0)
	_same([manager.has_node("main"), Audio.current], [false, "calm"], "都打完了一起回备战页，音乐换回平时的")


## 打镜像：对方是紫的、名字后面写镜像，被抄的人不扣生命
func _check_mirror() -> void:
	await _set_up([], LONG)
	var run := session.host.run
	run.seats[7].alive = false
	run.seats[7].state.give_back()
	run.history[-1] = {"pairs": [[1, 2], [3, 4], [5, 6]], "mirror": [0, 1]}
	run.deadline = run.time + 0.01
	await _tick(0.05, 0.05)
	var head: VersusBattle = manager.get_node("main").options.versus.head
	var view := session.client.view()
	_same([head.own, VersusBattle.sides_of(view, head.own)[0]], [3, {"seat": 1, "mirror": true, "side": 1}], "对面是镜像")
	_check(head._names[0].get_child(0).mirror and head._names[0].find_child("Mirror", true, false) != null, "紫的头像、写镜像")
	_same(head._names[0].find_child("Level", true, false) != null, true, "镜像也有等级")
	_check(head.rail.cells[7].disabled and not head.rail.cells[7].look.alive, "出局的灰着、点不了")
	await _tick(view.fights[3].ends + 0.2, 1.0)
	var own_fight: Dictionary = session.client.view().fights[0]
	var ended: bool = session.client.seconds() >= own_fight.ends
	_same([head.rail.cells[1].look.won, head.rail.cells[1].look.lost], [ended and own_fight.result == "win", ended and own_fight.result == "loss"], "被抄的人只看他自己那一场的胜负")
	_check(manager.get_node("main").find_child("Loss1", true, false) == null, "镜像输了不扣他本人的")
	await _tick(session.client.view().total + 0.3 - session.client.seconds(), 1.0)


## 战斗中途重连：换一个什么都不记得的客户端，画面接到现在这一秒；观战的人看的是备战时看的那个人的一场，也能切
func _check_reconnect() -> void:
	var guest := await _join(2)
	session.client.ask("give", [guest.client.no, 2])
	var watcher := await _join(3)
	await _tick(0.1)
	await _open_battle(LONG, [LONG, LONG, LONG, ["tiger", "soldier"], ["soldier", "fairy"], LONG, LONG])
	watcher.client.ask("watch", [5])
	await _tick(6.0)
	# 自己重连上了：还是那几场就留着战斗页，阵容换过了（房主重开、这一回合重打）就重来
	var shown := manager.get_node("main")
	flow._back = true
	await _tick(0.1)
	_check(manager.get_node("main") == shown, "重连回来还是那几场：战斗页不动")
	flow._battle_key += 1
	flow._back = true
	await _tick(0.1)
	_check(manager.get_node("main") != shown, "重连回来阵容不一样了：战斗页重来")
	_drop_guest(guest)
	await _tick(0.2)
	guest.client = VersusClient.new(guest.client.who, guest.client.name, guest.client.avatar)
	guest.client.advance(session.now)
	_connect_guest(guest)
	await _tick(0.1)
	for pair in [[guest, 2, 1], [watcher, 5, 2]]:
		var client: VersusClient = pair[0].client
		var head := VersusBattle.create(client)
		_same([head.own, VersusBattle.sides_of(client.view(), head.own)[1].seat], [pair[2], pair[1]], "看的是第 %d 个座位的一场" % pair[1])
		var page: Control = preload("res://scenes/battle/battle.tscn").instantiate()
		page.options = {"lineups": VersusBattle.lineups_of(client.view(), head.own), "sim": head.sim_of(head.own), "versus": {"clock": client.seconds, "head": head},
			"ending": func(_w): return {"buttons": []}}
		manager.add_child(page)
		var play: Node = page.get_node("battle_manager")
		_check(absf(play._clock - VersusClock.replay_at(client.seconds())) < 0.01, "画面接到现在这一秒")
		_check(absf(client.seconds() - (session.host.run.time - session.host.run.phase_start)) < 0.15 and client.seconds() > 5, "和房主的钟差不到一步")
		_press(head, "Fight0")
		_same(head.back_button.visible, pair[0] == guest and head.own != 0, "观战的没有“回到自己”")
		_check(head.shown == 0 and absf(play._clock - VersusClock.replay_at(client.seconds())) < 0.01, "能切到别的一场")
		if pair[0] == watcher:
			# 战斗中途坐到 4 号座位上：换成那个座位自己的一场，自己在下面
			session.client.ask("give", [client.no, 4])
			await _tick(0.1)
			_same([head.own, head.shown, VersusBattle.sides_of(client.view(), 2)[1].seat], [2, 2, 4], "中途接管了座位：换成那一场")
			_check(absf(play._clock - VersusClock.replay_at(client.seconds())) < 0.3, "接在现在这一秒")
		page.free()
	for each in [guest, watcher]:
		each.client.leave()
	guests = []
	await _tick(session.client.view().total + 0.3 - session.client.seconds(), 1.0)
	for i in [2, 4]:
		session.client.ask("to_bot", [i])
	await _tick(0.1)
	for seat in session.host.run.seats:  # 后面的测试里他们再来是观战的
		seat.was = {}


## 观战的人申请接管：看人机、掉线的真人时有"接管"，等房主、拒绝、同意；看在线的真人时没有
func _check_claim() -> void:
	await _set_up([], ["soldier"])
	var watcher := await _join(3)
	var guest := await _join(2)
	session.client.ask("give", [guest.client.no, 2])
	watcher.client.ask("watch", [2])
	await _tick(0.1)
	var page: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	page.client = watcher.client
	manager.add_child(page)
	await _tick(0.1)
	var button := page.column.claim_button
	_check(page.column.watching and not button.visible, "看着在线的真人：没有接管")
	_drop_guest(guest)
	guests.erase(guest)
	await _tick(0.1)
	_check(button.visible and not button.disabled, "他掉线了：能接管")
	watcher.client.inside = false
	button.pressed.emit()
	_check(page._waits.is_empty(), "自己断着的时候点接管：发不出去，不等回话")
	watcher.client.inside = true
	button.pressed.emit()
	await _tick(0.1)
	_same([button.disabled, button.text, session.client.room.asks.size()], [true, "ui.versus.claim_wait", 1], "申请了：等房主同意")
	_check(button.position.x + button.size.x <= page.column.size.x + 1 and button.position.x >= page.column.timer.position.x + page.column.timer.size.x, "按钮不伸出这一列、不压着倒计时")
	var heard := []
	watcher.client.noticed.connect(func(n): heard.append(n.what))
	session.client.ask("answer", [watcher.client.no, false])
	await _tick(0.1)
	_check(not button.disabled and button.text == "ui.versus.claim" and "claim_refused" in heard, "拒绝了：又能申请")
	flow._on_noticed({"what": "claim_refused", "seat": 2})
	_check(not manager.find_children("NetToast*", "", false, false).is_empty(), "给一句提示")
	watcher.client.ask("watch", [5])
	await _tick(0.1)
	_check(button.visible, "看人机也能接管")
	watcher.client.ask("watch", [2])
	await _tick(0.1)
	button.pressed.emit()
	await _tick(0.1)
	session.client.ask("answer", [watcher.client.no, true])
	await _tick(0.1)
	_check(not page.readonly() and not page.column.watching and not button.visible and not page._frame.visible, "同意了：坐在那个座位上，换成自己打的样子")
	_same([page.view.me, session.client.room.seats[2].name], [2, watcher.client.name], "座位是他的")
	page.free()
	watcher.client.leave()
	guests = []
	await _tick(0.1)
	session.client.ask("to_bot", [2])
	await _tick(0.1)
	session.host.run.seats[2].was = {}  # 后面的测试里他再来是观战的


## 自己出局：战斗都结束之后弹第几名，垫着战斗页；点观战收掉；看谁都行、能看战斗
func _check_out() -> void:
	await _open_battle(SHORT, [LONG, LONG, LONG, LONG, LONG, LONG, LONG])
	var run := session.host.run
	for i in [0, 4]:
		run.seats[i].state.life = 1
		run.seats[i].life = 1
	run.seats[4].state.life = 100
	run.seats[4].life = 100
	var last: float = session.client.view().fights.map(func(f): return f.ends).max()
	await _tick(last + 0.3, 1.0)
	_listen()
	await _tick(session.client.view().total + 0.3 - session.client.seconds(), 1.0)
	_same(_result_sounds(), 0, "弹第几名不再响失败")
	_check(is_instance_valid(flow.out_box) and manager.has_node("main"), "出局：弹第几名，后面还是战斗页")
	if not is_instance_valid(flow.out_box):
		return
	_same([run.seats[0].alive, flow.out_box.find_child("Rank", true, false).get_child(1).text], [false, str(run.seats[0].rank)], "第几名")
	_same([Audio.current, run.phase in [VersusRun.BUILD, VersusRun.AUCTION]], ["calm", true], "已经是下一回合了")
	_press(flow.out_box, "Watch")
	await _tick(0.1)
	_check(not manager.has_node("main") and _build().visible and _build().readonly(), "点观战：回到备战页看别人")
	await _tick(1.0)
	_check(not is_instance_valid(flow.out_box), "只说一次")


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
	list.tips.toggle("t001", list.rows[1])
	_check(list.find_child("TalentTip", true, false) != null, "点天赋的小图标出说明")
	list.tips.hide_tip()
	list.close()
	await _frames(1)
	page.column.foe.pressed.emit()
	_check(not is_instance_valid(page.players) and page.detail.seat == foe, "点对手那一块：只弹他的细看")
	page.detail.free()
	page.set_collapsed(true)
	await _frames(1)
	page.foe_strip.pressed.emit()
	_check(not is_instance_valid(page.players) and page.detail.seat == foe, "点对方一排：也只弹细看")
	page.detail.free()
	_check(page.strip.visible and not page.column.foe.visible, "收起商店：下面是对方一排，右下不重复")
	_check_views(page)
	page.set_collapsed(false)
	await _frames(1)
	_check(page.column.foe.visible, "展开商店：对手回到右下")


## 收起后的三种样子："完整对手"没有细栏，对方是和我方一样大的完整的卡、列对齐，上面右边是金币和等级；冻结、镜像照样；W 能收起、展开
func _check_views(page: VersusBuild) -> void:
	var shows := GameSettings.collapsed_view
	for view in GameSettings.COLLAPSED_VIEWS:
		GameSettings.collapsed_view = view
		page._layout()
		_same([page.strip.visible, page.shop_frame.bar.visible, page.econ.visible, page.econ_tag.visible, page.column.foe.visible],
			[view != "cards", view != "full", view != "full", view == "full", view == "cards"], "收起后 %s：对方一排、细栏、经济区、金币和等级、右下的对手" % view)
		for k in page.foe_strip.cards.size() if page.strip.visible else 0:
			var card: Control = page.foe_strip.cards[k]
			var face: CardFace = card.get_meta("face")
			_check(face.compact == (view == "foe") and is_equal_approx(face.display_scale, page.board.lineup_scale)
				and is_equal_approx(card.get_rect().get_center().x, page.slots[k].position.x), "%s：对方第 %d 张的样子、对齐" % [view, k + 1])
			_check(view != "full" or card.size.is_equal_approx(page.slots[k].size), "完整对手：第 %d 张和卡位一样大" % [k + 1])
	GameSettings.collapsed_view = "full"
	page._layout()
	_same([page.econ_tag.gold, page.econ_tag.level], [str(_state().gold), tr("ui.shop.level_n") % _state().level], "那一小块写金币和等级")
	_check(not page.econ_tag.get_rect().intersects(page.foe_strip.mark.get_rect()), "金币和等级不碰对手的牌子")
	var foe := VersusBuild.foe_of(page.view)
	page.foe_strip.show_foe(foe[0], page.view.seats[foe[0]], true, true)
	_check(page.foe_strip.tag != null and not page.foe_strip.cards.is_empty()
		and page.foe_strip.cards.all(func(c): return not c.get_meta("face").compact and c.get_meta("face").modulate != Color.WHITE), "完整对手冻结：牌子、发蓝的完整的卡")
	_check(not page.foe_strip.tag.get_rect().intersects(page.econ_tag.get_rect()), "已冻结的牌子不碰金币和等级")
	var before := [_state().gold, _state().level, _state().locked]
	var key := func(code: int) -> void:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = true
		page._unhandled_key_input(event)
	for code in [KEY_D, KEY_R, KEY_Q]:
		key.call(code)
	_same([[_state().gold, _state().level, _state().locked], page.busy()], [before, false], "完整对手收着时刷新、升级、锁定的键不起作用")
	key.call(KEY_W)
	_check(not page.shop_frame.collapsed and page.econ.visible, "W 展开商店")
	page.auction.visible = true
	key.call(KEY_W)
	_check(not page.shop_frame.collapsed, "拍卖盖着时 W 不响应")
	page.auction.visible = false
	key.call(KEY_W)
	_check(page.shop_frame.collapsed, "W 收起商店")
	GameSettings.collapsed_view = shows
	page._layout()


## 玩家的一列（备战页）：先后跟着生命变、出局的沉底，点一格只弹细看，状态对象换了照样对，拖着牌时不接鼠标
func _check_rail() -> void:
	await _set_up(["tiger"], ["soldier"])
	var page := _build()
	var run := session.host.run
	var rows := func() -> Array:
		var cells := range(8)
		cells.sort_custom(func(a, b): return page.rail.cells[a].position.y < page.rail.cells[b].position.y)
		return cells
	for i in 8:
		run.seats[i].life = 90 - i
		run.seats[i].state.life = 90 - i
	run.seats[2].alive = false
	run.seats[2].life = -5
	run.seats[2].out_turn = 3
	run.seats[2].rank = 8
	run.seats[6].life = 15
	session.host._dirty = true
	await _tick(1.2)
	_same(rows.call(), [0, 1, 3, 4, 5, 7, 6, 2], "活着的按生命从高到低，出局的沉底")
	_same(rows.call(), page.view.order, "和玩家列表的先后一样")
	var foe: int = VersusBuild.foe_of(page.view)[0]
	_same(range(8).filter(func(i): return page.rail.cells[i].look.foe), [foe], "这一回合的对手有交战的记号")
	_same(range(8).filter(func(i): return page.rail.cells[i].look.me), [0], "自己的金底")
	run.seats[0].life = 20
	session.host._dirty = true
	await _tick(1.2)
	_same(rows.call(), [1, 3, 4, 5, 7, 0, 6, 2], "生命变了先后跟着变")
	# 状态对象换了（整份重来）之后点的还是那个人
	var before := session.client.state
	page.act("drop", [[RunState.HAND, 0], [RunState.LINEUP, 1]])
	run.seats[0].state.gold = 33
	session.host._dirty = true
	await _tick(1.2)
	_check(session.client.state != before, "状态对象换了")
	for i in [3, 2, 0]:
		page.rail.cells[i].pressed.emit()
		_check(not is_instance_valid(page.players) and page.detail.seat == i and page.find_children("*", "Modal", true, false).size() == 1, "点一格：只弹第 %d 个人的细看" % i)
		var out := page.detail.find_child("OutNote", true, false)
		_same(out.text if out else "", tr("ui.versus.out_rank") % [3, 8] if i == 2 else "", "出局的写第几回合出局、第几名")
		page.detail.free()
	await _check_status()
	page.board.start_drag(page.board.slots[0].card_in_slot)
	page.board.drag_to(page.board.slots[4].position)
	_check(page.rail.cells.all(func(c): return c.mouse_filter == Control.MOUSE_FILTER_IGNORE), "拖着牌时不接鼠标")
	page.board.let_go()
	_check(page.rail.cells.all(func(c): return c.mouse_filter == Control.MOUSE_FILTER_STOP), "放开之后又能点")


## 点左下角的牌子：这一局的概况。回合进度的格数、对手的头像、天赋的座；开着的时候跟着变；一行放不下换行；点框外、叉都能关
func _check_status() -> void:
	var page := _build()
	var run := session.host.run
	var seat := run.seats[0]
	page.plaque.pressed.emit()
	await _frames(2)
	var status := page.status
	_check(is_instance_valid(status) and page.plaque.open and page.find_children("*", "Modal", true, false).size() == 1, "点牌子：只弹概况，牌子亮着")
	var turn: int = page.view.turn
	_same([status.track.rounds, status.track.current, status.track.faces.size()], [15, turn, turn - 1], "回合进度画到第 15 回合")
	_same(range(1, 16).filter(func(r): return status.track.marks[r - 1] == "talent"), [3, 7, 11], "天赋的回合")
	_same(range(1, 16).filter(func(r): return status.track.marks[r - 1] == "auction"), [5, 9, 13, 15], "拍卖的回合")
	# 开着的时候来了新的状态：第 9 回合，拿了两条天赋，另有一条额外的
	run.turn = 9
	seat.state.turn = 9
	seat.state.talents = []
	TalentEngine.take(seat.state, "t001", 1)
	TalentEngine.take(seat.state, "t020", 2)
	TalentEngine.take(seat.state, "t030", 2, {"kind": "talent", "id": "t001"})
	_deal_results(run, 9)
	session.host._dirty = true
	await _tick(1.2)
	var track: VersusTrack = status.track
	_same(track.results, seat.results.map(func(r): return r.result), "打过的回合是赢、平、输")
	_same(range(1, 9).map(func(r): return [track.faces[r].avatar, track.faces[r].mirror, track.faces[r].gone]),
		seat.results.map(func(r): return [page.view.seats[r.foe].avatar, r.mirror, false]), "每一回合对手的头像：镜像是紫圈，出局的不变灰")
	_check(run.seats[2].alive == false and seat.results.any(func(r): return r.foe == 2), "里面有出局的")
	var badges := status.find_children("*", "TalentBadge", true, false).filter(func(b): return not b.is_queued_for_deletion())
	_same(badges.map(func(b): return b.talent), ["t001", "t020", "", "t030", "t001"], "天赋：两条拿到的、一个座，下面额外的一条和它的来源")
	_check(status.find_child("Extras", true, false) != null, "有额外的天赋")
	# 不变的不重建
	run.seats[4].state.gold += 1
	session.host._dirty = true
	await _tick(1.2)
	_check(status.track == track, "和概况无关的变化不重建")
	# 回合多了：现在 + 4，放不下就换行，都在面板里
	for at in [11, 12, 30]:
		run.turn = at
		_deal_results(run, at)
		session.host._dirty = true
		await _tick(0.2)
		await _frames(2)
		track = status.track
		_same(track.rounds, maxi(15, at + 4), "第 %d 回合画到第几回合" % at)
		var per := track.columns(track.size.x)
		_same(per < track.rounds, at == 30, "第 %d 回合换不换行" % at)
		_same(range(1, at).filter(func(r): return not Rect2(Vector2.ZERO, track.size).grow(1).encloses(Rect2(track.faces[r].position, track.faces[r].size))), [], "第 %d 回合：头像都在回合进度里" % at)
		_check(status._panel.position.y >= 0 and status._panel.get_rect().encloses(Rect2(track.global_position, track.size)), "第 %d 回合：面板不出屏幕" % at)
	status.close()
	await _frames(2)
	_check(not page.plaque.open, "关掉之后牌子不亮了")
	run.turn = turn
	seat.state.turn = turn
	seat.state.talents = []
	_deal_results(run, turn)
	session.host._dirty = true
	await _tick(1.2)
	page.rail.cells[0].pressed.emit()
	_check(page.detail.seat == 0 and not is_instance_valid(page.status), "点自己那一格是细看")
	page.detail.free()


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
	# 出局之后接管了别的座位的人（两个座位）：还在打，不列在观战的里面
	var old: VersusRun.Seat = session.host.run.seats[5]
	var was := [old.who, old.alive]
	old.who = session.host.run.seats[1].who
	old.alive = false
	session.host._dirty = true
	await _tick(0.1)
	_same(panel.find_child("Watchers", true, false).find_children("Kick", "", true, false).size(), 0, "接管了别的座位、还在打的人不算观战的")
	old.who = was[0]
	old.alive = was[1]
	session.host._dirty = true
	await _tick(0.1)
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
	_same([session.client.room.seats[1].name, session.client.room.watchers.size()], ["阿橘", 0], "人机代打的座位：他回来就还给他")
	for button in ["Kick", "ToBot"]:
		_press(panel.find_child("Seat1", true, false), button)
		await _tick(0.1)
	session.host.run.seats[1].was = {}  # 当作给过别人了：回来是观战的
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
	# 概况是所看的那个人的，换了看谁跟着变
	_deal_results(session.host.run, _state().turn)
	var status := page.open_status()
	for i in [5, 3]:
		session.client.ask("watch", [i])
		await _tick(0.2)
		_same([status.info.seat, status.info.results], [i, session.host.run.seats[i].results], "观战：概况是第 %d 个人的" % i)
	status.free()
	session.client.ask("watch", [5])
	await _tick(0.2)
	_same(range(8).filter(func(i): return page.rail.cells[i].look.me or page.rail.cells[i].look.foe), [5], "观战时金底是正在看的座位，没有交战的记号")
	await _check_nodes("观战换人")
	var panel := flow.open_manage()
	_check(not panel.find_child("Finish", true, false).disabled, "没有在座的真人时能提前结束")
	_press(panel, "Finish")
	await _tick(0.2)
	var result := manager.current_scene as VersusResult
	_check(result != null and not is_instance_valid(panel) or panel.is_queued_for_deletion(), "提前结束之后是名次表，房间管理收掉")
	if result == null:
		return
	var seats: Array = session.client.view().seats
	_same(result.rows.map(func(row): return row.find_child("Number", true, false).text.to_int()), range(8).map(func(k): return result.rows[k].get_meta("seat")).map(func(i): return seats[i].rank), "从第 1 名往下")
	_check(result.rows.filter(func(row): return row.has_node("Me")).map(func(row): return row.get_meta("seat")) == [0], "自己的一行白框")
	_check_ties(session.client.view())
	_press(manager.current_scene, "Leave")
	await _frames(3)
	_check(not manager.has_node("VersusFlow") and manager.find_children("*", "VersusLobby", true, false).size() == 1, "退出回到多人的入口")
	_close_lobby()


## 名次表每一行名字下面的几个数、天赋几个，从上到下
func _final_marks(page: VersusResult) -> Array:
	var found := []
	for row in page.rows:
		var marks := ["Earned", "Value", "Tally"].map(func(n): return row.find_child(n, true, false).get_meta("text"))
		found.append([str(page.view.seats[row.get_meta("seat")].level)] + marks + [row.find_child("Talents", true, false).get_child_count()])
	return found


## 最挤的一行：每一块都在框里，互不压着
func _check_crowded() -> void:
	var page := _crowded(9)
	manager.add_child(page)
	var row := page.rows[1]
	await _frames(2)
	var parts: Array = ["Info", "Talents", "Units"].map(func(n): return row.find_child(n, true, false).get_global_rect())
	_check(row.get_global_rect().encloses(parts[0]) and row.get_global_rect().encloses(parts[2]), "最挤的一行放得下 %s" % [parts])
	_check(parts[0].end.x < parts[1].position.x and parts[1].end.x < parts[2].position.x, "三块不压着 %s" % [parts])
	_check(parts[1].encloses(row.find_child("Talent8", true, false).get_global_rect().grow(-0.5)), "天赋多了叠紧，不出格")
	for name in ["Who", "Line"]:
		_check(parts[0].grow(0.5).encloses(row.find_child(name, true, false).get_parent().get_global_rect()), "名字、小字在自己那一块里")
	page.free()


## 并列的写一样的数，后面的空出来；不是房主的没有"回到房间"
func _check_ties(view: Dictionary) -> void:
	var tied := view.duplicate(true)
	for i in 8:
		tied.seats[i].rank = [1, 2, 2, 4, 5, 6, 7, 7][i]
	var page := VersusResult.create(tied, session.client.room, 99, false)
	manager.add_child(page)
	_same(page.rows.map(func(row): return row.find_child("Number", true, false).text), ["1", "2", "2", "4", "5", "6", "7", "7"], "并列")
	_check(page.find_child("ToRoom", true, false) == null and page.find_child("WaitHost", true, false).disabled, "别人是等房主的样子")
	page.free()


## 开一个新的房间：自己加 7 个人机，开始（第 1 回合备战）
func _check_game_room() -> void:
	await _open_room()
	for i in range(1, 8):
		session.client.ask("add_bot", [i])
	session.client.ask("ready", [true])
	await _tick(0.1)
	session.client.ask("start")
	await _tick(0.2)


## 直接离开（不走确认框）
func _check_quit_room() -> void:
	await _quit()
	VersusSave.clear()


## 多人的对局记录：入口的按钮、空的列表、一行写什么、留着和删除、别的格式的；从记录打开的名次表（打完的、没打完的）、返回和 Esc
func _check_records() -> void:
	var dir := VersusRecord.dir
	VersusRecord.dir = TestFiles.path("records/versus_page")
	var box: VersusLobby = manager._open_multi()
	_press(box, "Records")
	await _frames(3)
	var list := manager.current_scene as VersusRecordList
	_check(list != null and list._empty.visible and list._empty.text == tr("ui.versus.no_records"), "空的列表：写一句自己当房主打的局才有")
	list.back.emit()
	await _frames(1)
	_same(manager.find_children("*", "VersusLobby", true, false).size(), 1, "返回：回到多人的入口")
	_close_lobby()
	_write_records()
	manager._show_versus_records()
	list = manager.current_scene
	while list.loading():
		await _frames(1)
	var rows := list._rows.get_children()
	_same(rows.map(func(row): return ["Result", "Turn", "Players", "People"].map(func(n): return row.find_child(n, true, false).text if row.find_child(n, true, false) else "")),
		[["未完成", "第 9 回合", "8 人", "7"], ["第 3 名", "第 22 回合", "8 人", "7"], ["第 1 名", "第 22 回合", "8 人", "7"], ["观战", "第 22 回合", "8 人", "7"], ["", "", "", ""]], "每一行写什么")
	_check(rows[4].find_child("Outdated", true, false) != null and not rows[4].clickable, "别的格式的点不开")
	list.toggle_keep(rows[1])
	_check(RecordFiles.kept(rows[1].get_meta("path")) and FileAccess.file_exists(rows[1].get_meta("path")), "留着：改文件名")
	list.delete(rows[4])
	await _frames(1)
	await _answer(true)
	_same(VersusRecord.files().size(), 4, "删除一局")
	# 打完的
	var path: String = rows[1].get_meta("path")
	rows[1].pressed.emit()
	await _frames(2)
	var page := manager.current_scene as VersusResult
	_check(page != null and page.header.end == "over", "点一行打开名次表")
	_same(page.rows.map(func(row): return row.find_child("Number", true, false).text), range(1, 9).map(func(i): return str(i)), "名次从上到下")
	_same([page.rows[2]].map(func(row): return row.find_child("Me", true, false) != null) + ["Unfinished", "ToRoom", "Leave"].map(func(n): return page.find_child(n, true, false) != null),
		[true, false, false, false], "自己的白框；没有回到房间、退出")
	_check(page.find_child("Share", true, false) != null and page.record_path == path, "分享的是这个文件")
	_same(_final_marks(page)[2], ["5", "+254", "14", "12-4-0", 2], "等级、总金币、阵容总价值、战绩、天赋")
	var badge: Control = page.rows[0].find_child("Talent3", true, false)
	page.tips.toggle("t040", badge)
	_check(page.tips._tip != null, "点天赋：出说明")
	page.tips.toggle("t040", badge)
	_check(page.tips._tip == null, "再点收起")
	await _check_crowded()
	manager.back()
	await _frames(1)
	var menus := page.find_children("*", "GameMenu", true, false)
	_same(menus.size(), 1, "Esc 打开菜单")
	menus[0].back_pressed.emit()
	await _frames(1)
	list = manager.current_scene as VersusRecordList
	_check(list != null, "菜单里返回：回到列表")
	while list.loading():
		await _frames(1)
	# 没打完的：活着的按生命在前面、写生命不写名次，出局的写第几名
	list._rows.get_child(0).pressed.emit()
	await _frames(2)
	page = manager.current_scene
	_check(page.find_child("Unfinished", true, false) != null, "标题那里写未完成")
	_same(page.rows.map(func(row): return row.get_meta("seat")), [1, 2, 0, 3, 4, 5, 6, 7], "活着的按生命排在前面")
	_same(page.rows.map(func(row): return row.find_child("Number", true, false).text), ["", "", "", "", "", "", "", "8"], "活着的不写名次")
	_same([page.rows[0].find_child("Life", true, false).text, page.rows[7].find_child("Life", true, false) == null], ["87", true], "活着的写生命")
	page.find_child("Back", true, false).pressed.emit()
	await _frames(1)
	_check(manager.current_scene is VersusRecordList, "左上角返回：回到列表")
	manager.load_menu_scene()
	await _frames(2)
	VersusRecord.dir = dir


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
	# 断开的几层（按 session 的样子盖）：先是重连中，连了一次没连上是房主已断开，点等待接着转，连上了收掉
	var layers := func() -> Array:
		return [manager.find_children("Reconnecting*", "", false, false), manager.find_children("*", "Dialog", false, false)].map(func(list):
			return list.filter(func(l): return not l.is_queued_for_deletion()).size())
	var host := session.host
	session.host = null  # 这几层是加入别人的房间时才有的
	session.lost = true
	session.lost_at = session.now
	await _tick(0.2)
	_same(layers.call(), [0, 0], "刚断的一下不闪")
	await _tick(0.5)
	_same(layers.call(), [1, 0], "重连中")
	session.failed = 1
	await _tick(0.2)
	var online: bool = not VersusLan.addresses(IP.get_local_interfaces()).is_empty()
	_same(layers.call(), [0, 1] if online else [1, 0], "没连上：房主已断开（自己没有网时还是重连中）")
	if online:
		await _answer(true)
		await _tick(0.2)
	_same(layers.call(), [1, 0], "等待：接着重连")
	session.lost = false
	await _tick(0.2)
	_same(layers.call(), [0, 0], "连上了收掉")
	session.host = host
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


## 线上（走假中转）：入口的按钮、线上服务的面板、创建房间、加入房间的线上标签、准备房间的房间码、房主断了的提示、回不去了
func _check_online() -> void:
	var relay := FakeRelay.new()
	relay.install()
	VersusSession.fake_look = func() -> Array: return ["192.168.1.9"]
	var box: VersusLobby = manager._open_multi()
	var note := func(): return tr(box._service.find_child("Note", true, false).text)
	_same(note.call(), "未设置", "线上服务没设置")
	# 创建房间：线上灰着
	_click_tile(box.find_child("Create", true, false))
	var create: CreateRoom = box.find_children("*", "CreateRoom", true, false)[0]
	_check(create.mode.index() == 0 and create.mode.buttons[1].disabled and create.find_child("Unset", true, false) != null, "没设置时线上灰着、旁边一句")
	create.free()
	# 加入房间：去设置
	_click_tile(box.find_child("Join", true, false))
	var join: JoinRoom = box.find_children("*", "JoinRoom", true, false)[0]
	join.listening = false
	join.finder.stop()
	_same([join._lan.visible, join._online.visible], [true, false], "第一次是局域网")
	_press(join, "Online")
	_same([join._lan.visible, join._online.visible, GameSettings.join_mode], [false, true, "online"], "换到线上，记住")
	_check(join.find_child("RoomCode", true, false) == null, "没设置：没有房间码的框")
	_press(join, "Service")
	var service: OnlineService = join.find_children("*", "OnlineService", true, false)[0]
	var says := func(): return tr(service._line.find_child("Text", true, false).text)
	_check(service.ok.disabled and service.port.text == "46100" and says.call().contains("填好之后"), "空的面板")
	service.address.text = "203.0.113.5"
	service.address.text_changed.emit("")
	service.paste_from = func(): return "没有码"
	_press(service, "Paste")
	_check(service.code.text == "" and service.find_child("NetNote", true, false) != null, "粘贴的里面没有体验码：提示一句")
	service.paste_from = func(): return "给你：k7m2qd4x8wpp"
	_press(service, "Paste")
	_same([service.code.text, service.code.secret], ["K7M2-QD4X-8WPP", true], "粘贴体验码，遮着")
	service.code.grab_focus()
	_check(not service.code.secret, "点一下才显示")
	service.code.release_focus()
	_check(service.code.secret, "离开又遮上")
	var submit := func():
		_press(service, "Ok")
		await _frames(3)
	await submit.call()
	_same([says.call(), GameSettings.relay_state()], ["体验码不对", "none"], "体验码不对：不记")
	service.code.text = " k7m2 qd4x 8wpn"
	service.code.text_changed.emit("")
	relay.down = true
	await submit.call()
	_same([says.call(), GameSettings.relay_state()], ["连不上这个地址", "none"], "连不上：不记")
	relay.down = false
	var later: int = relay.codes.K7M2QD4X8WPN.expires
	relay.codes.K7M2QD4X8WPN.expires = 5
	await submit.call()
	_same([says.call(), GameSettings.relay_state(), note.call()], ["体验码过期了", "expired", "未设置"], "过期了：记下，留在这一页")
	relay.codes.K7M2QD4X8WPN.expires = later
	await submit.call()
	_check(not is_instance_valid(service), "能用：关掉")
	_same([GameSettings.relay_server(), GameSettings.relay_days()], [FakeRelay.SERVER, 23], "记进设置")
	_check(join.find_child("RoomCode", true, false) != null, "设置好了：房间码的框出来")
	box.show_service()
	_same(note.call(), "还有 23 天", "入口上写还有几天")
	service = OnlineService.open(box)
	var again: String = service._line.find_child("Text", true, false).text
	_check(again.contains("能用") and again.contains("还有 23 天"), "再打开：哪天到期")
	service.free()
	# 粘贴加入信息
	var tip := func(): return tr(join._tip.text)
	join.paste_from = func(): return "你好"
	_press(join, "Paste")
	_check(join.online_ok.disabled and join.find_child("NetNote", true, false) != null, "没有加入信息：提示一句")
	join.paste_from = func(): return "复制这一条：gb://198.51.100.7:5000/k7m2qd 快来"
	_press(join, "Paste")
	_same([join.code.text, join.online_ok.disabled, GameSettings.relay_address, GameSettings.relay_port, GameSettings.relay_code, join.find_child("Server", true, false).text],
		["K7M2QD", false, "198.51.100.7", 5000, FakeRelay.OK_CODE, "198.51.100.7:5000"], "填好了，换成粘贴来的服务器")
	GameSettings.set_relay(FakeRelay.SERVER, later)
	_press(join, "OnlineOk")
	_check(join.find_child("Reconnecting", true, false) != null, "正在连")
	await _frames(4)
	_same([tip.call(), join.session, join.code.text], ["没有这个房间", null, "K7M2QD"], "没有这个房间：写在上面，留在这一页")
	join.choose("lan")
	join.choose("online")
	_same([join.code.text, join.online_ok.disabled, join.find_children("RoomCode", "", true, false).size()], ["K7M2QD", false, 1], "换到局域网再换回来：填着的房间码留着")
	for pair in [["no_host", "房主暂时断开"], ["busy", "试错太多"], ["code_full", "人满了"], ["full", "满了"], ["expired", "过期"], ["bad_code", "体验码不对"], ["bad_request", "版本"]]:
		relay.answer_with = pair[0]
		join.join_online()
		await _frames(4)
		_check(tip.call().contains(pair[1]), "%s：%s" % [pair[0], tip.call()])
	relay.answer_with = ""
	GameSettings.set_relay(FakeRelay.SERVER, later)
	# 真的进一个有密码的
	var far := VersusSession.create(8, "12", FakeRelay.SERVER)
	manager.add_child(far)
	await _frames(3)
	var mine := GameSettings.player_id
	GameSettings.player_id = "someone-else"
	join.code.text = far.net.room
	join._on_code("")
	_press(join, "OnlineOk")
	await _frames(8)
	var ask := join.find_children("*", "PasswordDialog", true, false)
	_same(ask.size(), 1, "要密码")
	if ask:
		ask[0].edit.text = "12"
		ask[0].ok.disabled = false
		ask[0].submit()
	await _frames(8)
	GameSettings.player_id = mine
	_take(manager.get_node("VersusFlow"))
	await _tick(0.3)
	_check(_room() != null and not _room().hosting and _room().find_child("Copy", true, false) != null and _room().find_child("Code", true, false).text == far.net.room,
		"成员的准备房间也有房间码和复制")
	flow.ask_leave()
	await _frames(3)
	far.leave()
	far.free()
	_close_lobby()
	# 自己创建一个线上的
	box = manager._open_multi()
	_click_tile(box.find_child("Create", true, false))
	create = box.find_children("*", "CreateRoom", true, false)[0]
	create.mode.buttons[1].button_pressed = true
	relay.answer_with = "code_full"
	_press(create, "Ok")
	await _frames(4)
	_check(_notice().contains("人满了") and is_instance_valid(create), "没建成：说一句，留在这一页")
	await _answer(true)
	relay.answer_with = ""
	_press(create, "Ok")
	await _frames(4)
	guests = []
	_take(manager.get_node("VersusFlow"))
	await _tick(0.3)
	_same([GameSettings.create_mode, _room() != null, session.net is VersusRelayHost, _room().find_child("Code", true, false).text],
		["online", true, true, session.net.room], "线上的准备房间")
	_press(_room(), "Copy")
	_check(manager.find_child("NetNote", true, false) != null, "复制了，说一句")
	# 房主断了：上方挂一条，不挡着；回来了收掉
	var hints := func(): return manager.find_children("NetToast*", "", false, false).filter(func(t): return not t.is_queued_for_deletion()).size()
	relay.down = true
	relay.cut(session.net._socket._pipe)
	await _tick(4.0)
	_same([hints.call(), manager.find_children("Reconnecting*", "", false, false).size()], [1, 0], "房主断了：只挂一条")
	relay.down = false
	await _tick(2.0)
	_same([hints.call(), session.lost], [0, false], "回来了收掉")
	# 回不去了：接着打、退出
	for stay in [true, false]:
		relay.cut(session.net._socket._pipe)
		relay.drop_rooms()
		await _tick(1.0)
		_check(_notice().contains("线上的房间没有了"), "回不去了问一次")
		await _answer(stay)
		if stay:
			_room().show_room()  # 平时一秒看一次
			_check(is_instance_valid(flow) and _room() != null and _room().find_child("Code", true, false) == null, "自己接着打")
			session.leave()
			session.queue_free()
			flow.queue_free()
			_take(manager.start_versus(VersusSession.create(8, "", GameSettings.relay_server())))
			await _tick(0.5)
	await _frames(3)
	_check(manager.get_node_or_null("VersusFlow") == null and manager.find_children("*", "VersusLobby", true, false).size() == 1, "退出：回到入口")
	_close_lobby()
	# 继续上次的房间：照上次创建时选的，是一个新的房间码；连不上时问要不要用局域网
	await _open_mockup()
	session.host.run.snapshot = session.host.run.to_dict()
	VersusSave.write(session.host.run.snapshot)
	await _quit()
	relay.down = true
	box = manager._open_multi()
	_click_tile(box.find_child("Resume", true, false))
	await _frames(4)
	_check(_notice().contains("连不上") and _notice().contains("局域网"), "连不上：问要不要用局域网")
	await _answer(false)
	relay.down = false
	_click_tile(box.find_child("Resume", true, false))
	await _frames(4)
	guests = []
	_take(manager.get_node("VersusFlow"))
	await _tick(0.3)
	_same([session.client.room.stage, session.net is VersusRelayHost, _room().find_child("Code", true, false).text], [VersusHost.RESUME, true, session.net.room], "继续上次的房间，线上的")
	await _quit()
	VersusSave.clear()
	FakeRelay.remove()
	VersusSession.fake_look = Callable()
	GameSettings.create_mode = "lan"
	GameSettings.join_mode = "lan"
	GameSettings.set_relay({"address": "", "port": VersusRelay.PORT, "code": ""}, 0)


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
	var probe := VersusRoom.create(VersusClient.new("probe", "probe", "tiger"), false)
	probe.client.no = 3
	probe.client.room = {"seats": [{"no": 3, "rank": 8}, {}, {"no": 3, "rank": 0}, {"no": 4, "rank": 0}]}
	_same(probe.my_seat(), 2, "出局之后接管了别的座位：自己的座位是还能打的那个")
	probe.free()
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
	var controls: Array = [column.foe, column.list_button, column.sort_button, column.main_button] + page.rail.cells
	var hits: Array = controls.map(func(c): return Rect2(c.global_position + c.hit.position, c.hit.size))
	for a in hits.size():
		_check(safe.grow(1).encloses(hits[a]), "%s 的点击范围应在安全区里 %s" % [controls[a].name, hits[a]])
		_check(hits[a].size.x >= HitButton.HIT - 0.5 and hits[a].size.y >= (76 if a < 4 else 62), "%s 的点击范围太小 %s" % [controls[a].name, hits[a].size])
		for b in a:
			_check(not hits[a].grow(-0.5).intersects(hits[b]), "%s、%s 的点击范围重叠" % [controls[a].name, controls[b].name])
	_check(safe.encloses(page.plaque.get_global_rect()), "牌子在安全区里")
	for slot in page.slots:
		for a in [0, 4, 11]:
			_check(not hits[a].intersects(Rect2(slot.global_position - slot.size / 2, slot.size)), "%s 的点击范围不伸进卡位" % controls[a].name)
	var status := page.open_status()
	await _frames(2)
	_check(safe.encloses(status._panel.get_global_rect()), "概况在安全区里 %s" % status._panel.get_global_rect())
	# 最高的样子：换了行，又有两排额外的天赋
	var tall: Dictionary = page.view.duplicate(true)
	tall.turn = 26
	var busy := RunStateCodec.from_dict(RunStateCodec.to_dict(page.state, true), page.state.config, 0)
	for id in ["t030", "t040", "t050", "t060"]:
		TalentEngine.take(busy, id, 2, {"kind": "talent", "id": "t001"})
	status.show_view(tall, busy, page.plaque.get_global_rect())
	await _frames(3)
	_check(status.track.columns(status.track.size.x) < status.track.rounds and safe.encloses(status._panel.get_global_rect()), "最高的概况也在安全区里 %s" % status._panel.get_global_rect())
	status.free()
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
	for mode in ["foe", "full"]:
		GameSettings.collapsed_view = mode
		page._layout()
		await _frames(2)
		_check(page.strip.visible and safe.encloses(page.foe_strip.mark.get_global_rect()), "收起商店的对方一排在安全区里 %s" % mode)
		for card in page.foe_strip.cards:
			_check(safe.encloses(card.get_global_rect()), "对方的牌在安全区里 %s %s" % [mode, card.get_global_rect()])
	_check(safe.encloses(page.econ_tag.get_global_rect()) and page.econ_tag.get_global_rect().end.x < page.fold_button.global_position.x, "金币和等级在安全区里、不碰齿轮那一竖条")
	GameSettings.compact = compact
	page.free()
	# 自己打、观战，商店展开、收起后的三种样子：玩家的一列都不碰右下那一列
	guests[5].client.ask("watch", [4])
	await _tick(0.1)
	_same([guests[5].client.view().me, guests[5].client.view().seat], [-1, 4], "出局的在看 4 号")
	var shows := GameSettings.collapsed_view
	for client in [session.client, guests[5].client]:
		page = load("res://scenes/versus/build.tscn").instantiate()
		page.client = client
		view.add_child(page)
		for mode in ["", "full", "foe", "cards"]:
			if mode:
				GameSettings.collapsed_view = mode
				page.set_collapsed(true)
			await _frames(2)
			var bottom: float = page.rail.cells[page.view.order[-1]].get_global_rect().end.y
			for part in [page.column.foe, page.column.watch_bar]:
				if part.is_visible_in_tree():
					_check(bottom <= part.global_position.y + 1, "玩家的一列到 %s，不压着 %s（%s，%s）" % [bottom, part.name, part.global_position.y, mode])
		page.free()
	GameSettings.collapsed_view = shows
	var panel := HostPanel.open(view, session.client)
	await _frames(2)
	_check(safe.encloses(panel._panel.get_global_rect()), "房间管理在安全区里 %s" % panel._panel.get_global_rect())
	panel.free()
	_check_touch_play(view, safe)
	view.free()
	SafeArea.simulated = {}
	global_var.touch = touch
	await _measure_switch()
	await _quit()
	VersusSave.clear()


## 手机：拍卖、战斗、出局、名次表的部件在安全区里，点击范围不重叠
func _check_touch_play(view: SubViewport, safe: Rect2) -> void:
	var run := session.host.run
	run.auction = VersusAuction.new(LOTS, run.rules.auction, run.time)
	run._enter(VersusRun.AUCTION, 20)
	session.host._dirty = true
	session.advance(0.1)
	var page: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	page.client = session.client
	view.add_child(page)
	page.auction.update(session.client.view(), 1.0)
	page.auction.tap(0)
	var parts: Array = page.auction.lots.map(func(lot): return lot.holder) + [page.auction.bid_button, page.auction._gold, page.auction._head]
	for part in parts:
		_check(safe.grow(1).encloses(part.get_global_rect()), "拍卖：%s 在安全区里 %s" % [part.name, part.get_global_rect()])
	_check(not page.auction.lots[0].get_global_rect().intersects(page.auction.bid_button.get_global_rect()), "出价不压着牌")
	page.free()
	run.auction = null
	run._start_build()
	run._start_battle()
	session.host._dirty = true
	session.advance(0.1)
	var head := VersusBattle.create(session.client)
	var battle: Control = preload("res://scenes/battle/battle.tscn").instantiate()
	battle.options = {"lineups": VersusBattle.lineups_of(session.client.view(), 0), "sim": head.sim_of(0), "versus": {"clock": session.client.seconds, "head": head}}
	view.add_child(battle)
	for k in [0, 1]:  # 1 时有“回到自己”
		head.watch(k)
		var controls: Array = head.chips.values() + head.rail.cells + [head.list_button] + ([head.back_button] if head.back_button.visible else [])
		_same(controls.size(), 13 + k, "战斗：看别人的一场时多一个按钮")
		var hits: Array = controls.map(func(c): return Rect2(c.global_position + c.hit.position, c.hit.size))
		for a in hits.size():
			_check(safe.grow(1).encloses(hits[a]) and hits[a].size.y >= (90 if a < 4 else 62), "战斗：%s 的点击范围 %s" % [controls[a].name, hits[a]])
			for b in a:
				_check(not hits[a].grow(-0.5).intersects(hits[b]), "战斗：%s、%s 的点击范围重叠" % [controls[a].name, controls[b].name])
			for side in [1, 2]:
				for n in RunState.LINEUP_SIZE:
					var card := Rect2(battle.slot_position(side, n) - Vector2(battle._columns.width, BoardLayout.card_height(battle.card_scale, battle.compact)) / 2,
						Vector2(battle._columns.width, BoardLayout.card_height(battle.card_scale, battle.compact)))
					_check(not hits[a].grow(-0.5).intersects(card), "战斗：%s 的点击范围不伸进牌" % controls[a].name)
	for names in head._names:
		_check(safe.grow(1).encloses(names.get_global_rect()), "战斗：名字在安全区里 %s" % names.get_global_rect())
	battle.free()
	var result := _crowded(7)
	view.add_child(result)
	for part in result.rows + [result._buttons]:
		_check(safe.grow(5).encloses(part.get_global_rect()), "名次表：%s 在安全区里 %s" % [part.name, part.get_global_rect()])
	_check(result.rows[-1].get_global_rect().end.y <= result._buttons.global_position.y, "名次表不压着按钮")
	result.free()
	run.fights = []
	run._start_build()
	run.deadline = INF
	session.host._dirty = true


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
			for guest in guests:  # 别的客户端也跟着走，不然没有心跳、房主当他们掉线了
				guest.client.advance(session.now + 1.05)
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
	# 八个人的拍卖里别人出一次价：两张牌轮着涨
	run.auction = VersusAuction.new(LOTS, run.rules.auction.merged({"seconds": 1000, "max": 2000}, true), run.time)
	run._enter(VersusRun.AUCTION, 1000)
	session.host._dirty = true
	session.advance(0.05)
	page._process(0)
	measure.call("拍卖里别人出价", func(k):
		run.auction.cards[k % 2].price += 1
		run.auction.cards[k % 2].leader = 1 + k % 5)
	run.auction = null
	run._start_build()
	run.deadline = INF
	measure.call("自己的状态整个换了", func(k): run.seats[0].state.gold = 20 + k % 2)
	run.deadline = run.time + 30.0
	print("多人的页面：一次 changed（毫秒）%s" % parts)


## 后期（双方都是七个带装备的）的战斗里切一场花多少毫秒：第一次看到那一场（含算结算）、之后
func _measure_switch() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var replay := preload("res://tests/versus_replay_tests.gd")
	var run := session.host.run
	run._start_battle()
	for f in run.fights:
		f.lineups = [replay.lineup(rng, true), replay.lineup(rng, true)]
		f.ends = 60.0
	session.host._dirty = true
	await _tick(20, 1.0)
	var head: VersusBattle = manager.get_node("main").options.versus.head
	var spent := {"first": [], "again": []}
	for round in 5:
		for k in run.fights.size():
			if k == head.shown:
				continue
			var at := Time.get_ticks_usec()
			var first := not head._sims.has(k)
			head.watch(k)
			spent["first" if first else "again"].append((Time.get_ticks_usec() - at) / 1000.0)
	for key in spent:
		spent[key].sort()
	print("多人的战斗：切一场（毫秒）第一次看 %.1f，再看中位 %.1f、最多 %.1f" % [spent.first[-1], spent.again[spent.again.size() / 2], spent.again[-1]])


## 页面上房主加 7 个人机，由测试替房主点，打到名次表；回到房间再打完一局
func _check_whole_game() -> void:
	await _open_room()
	for i in range(1, 8):
		_press(_room().bars[i], "AddBot")
		await _tick(0.1)
	var names: Array = session.client.room.seats.map(func(s): return s.name)
	var seeds := []
	for round in 2:
		_press(_room().bars[0], "Ready")
		await _tick(0.1)
		_press(_room(), "Start")
		await _tick(0.2)
		seeds.append(session.host.run.config.rng_seed)
		_check(VersusSave.exists(), "开始了就有存档")
		await _play_game()
		if not manager.current_scene is VersusResult:
			return
		_check(not VersusSave.exists(), "打完了存档删掉")
		var result: VersusResult = manager.current_scene
		_check(result.find_child("Share", true, false) != null and result.record_path == VersusRecord.dir.path_join(VersusRecord.files()[0]), "刚打完的名次表能分享这一局的记录")
		var replayed: Array = VersusCommon.check_record(result.record_path)
		_check(replayed[0], "在页面上打的一局也能重演：" + replayed[1])
		var saved := VersusResult.from_record(result.record_path)
		manager.add_child(saved)
		_same(_final_marks(saved), _final_marks(result), "从记录打开的和刚打完的一样")
		_same(saved.rows.map(func(row): return row.find_child("Units", true, false).get_child_count()), result.rows.map(func(row): return row.find_child("Units", true, false).get_child_count()), "阵容也一样")
		saved.free()
		var guest := VersusResult.create(session.client.view(), session.client.room, session.client.no, false)
		manager.add_child(guest)
		_check(guest.find_child("Share", true, false) == null, "客户端没有分享")
		guest.free()
		if round == 0:
			_press(manager.current_scene, "ToRoom")
			await _tick(0.2)
			_check(_room() != null and _room().start_button.disabled, "回到准备房间，要重新准备")
			_same(session.client.room.seats.map(func(s): return s.name), names, "座位照原来的，人机留着")
			_press(_room().bars[7], "Kick")
			await _tick(0.1)
			_press(_room().bars[7], "AddBot")
			await _tick(0.1)
	_check(seeds[0] != seeds[1], "新的种子")
	_press(manager.current_scene, "Leave")
	await _frames(3)
	_close_lobby()


func _play_game() -> void:
	var turns := 0
	var out := false
	var bids := 0
	while not manager.current_scene is VersusResult and turns < 60:
		var view := session.client.view()
		turns = maxi(turns, view.turn)
		var page := _build()
		if is_instance_valid(flow.out_box) and not flow.out_box.is_queued_for_deletion():
			out = true
			_press(flow.out_box, "Watch")
		elif view.phase == VersusRun.BUILD and not page.readonly() and not view.frozen:
			await _play_turn(page)
			await _check_nodes("第 %d 回合" % view.turn)
		elif view.phase == VersusRun.AUCTION and page.auction.mine < 0 and not page.readonly():
			var i := range(page.auction.lots.size()).find_custom(func(k): return page.auction.open_for(k) and page.auction.next_price(k) <= _state().gold)
			if i >= 0:
				page.auction.tap(i)
				page.auction.bid(i)
				bids += 1
		elif manager.has_node("main"):
			var head: VersusBattle = manager.get_node("main").options.versus.head
			head.watch((head.shown + 1) % view.fights.size())
		await _tick(2.0, 2.0)
	_check(manager.current_scene is VersusResult, "一局应打得完，实际第 %d 回合" % turns)
	_same(session.client.mismatches, 0, "一整局里预演都对得上")
	_check(bids > 0, "拍卖出过价")
	if manager.current_scene is VersusResult:
		_same(manager.current_scene.rows.size(), 8, "名次表列出八个人")
		_check(out or session.client.view().seats[0].out_turn in [0, turns], "中途出局的弹过第几名")
	print("多人的页面：一局 %d 回合，出价 %d 次" % [turns, bids])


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
