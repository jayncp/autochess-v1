extends "res://tests/versus_page_harness.gd"
## 截图（capture.gd 调用）：多人的页面，名字前面加 vs_，后面和样稿 mockups/versus/ 的截图对应：入口和加入 vs_lobby_*、准备房间 vs_room_*、
## 备战页 vs_build_*、观战 vs_watch_*、房间管理 vs_host_panel*、连接的提示 vs_net_*、拍卖 vs_auction_*、战斗、出局、名次表 vs_battle_*。
## 人、牌、数摆成样稿的那一局（_deal）。没有样稿的：这一局的概况 vs_build_status、暂停 vs_paused、等房主时转的圈和压暗的商店 vs_waiting、收起时的 vs_waiting_collapsed、有存档时创建房间的确认 vs_lobby_create_over、
## 加入房间没有房间的 vs_lobby_join_empty、滚到底版本对不上的 vs_lobby_join_old、连接中 vs_lobby_connecting、连不上 vs_lobby_unreachable，
## 准备房间里地址很多 vs_room_many_addresses、没有网 vs_room_no_port，出了价在等 vs_auction_wait、别人的一场打完了 vs_battle_other_done、观战的看拍卖 vs_auction_watch、接管和等房主同意 vs_watch_claim*、
## 对局记录的列表 vs_records、空的 vs_records_empty、从记录打开的名次表 vs_record_over、没打完的 vs_record_abandon，
## 观战时收起商店 vs_watch_collapsed、名次表在别人眼里 vs_battle_rank_guest、最挤的 vs_battle_rank_full、点开天赋 vs_battle_rank_tip，最后 3 秒的倒数 vs_battle_countdown。


const FakeRelay := preload("res://tests/fake_relay.gd")


func _shot(name: String) -> void:
	await _frames(4)
	await runner.shot("vs_" + name)


func lobby(manager_: Node) -> void:
	manager = manager_
	_name_card()
	VersusSave.clear()
	var box: VersusLobby = manager._open_multi()
	await _shot("lobby_menu0")
	if global_var.touch:
		await runner.safe_shot(box, "vs_lobby_safe")
	var card := PlayerCard.open(box)
	await _shot("lobby_who")
	card.free()
	var create := CreateRoom.open(box)
	await _shot("lobby_create")
	create.free()
	GameSettings.join_address = "192.168.1.23"
	var join := JoinRoom.open(box)
	join.listening = false
	join.finder.stop()
	await _shot("lobby_join_empty")
	for info in ROOMS:
		join.finder.hear(VersusLan.encode(info.merged({"versions": VersusWire.versions().merged(info.versions, true)}, true)), "192.168.1.%d" % info.people, 100.0)
	await _shot("lobby_join")
	join._list.get_parent().scroll_vertical = 1000
	await _shot("lobby_join_old")
	var connecting := NetHint.reconnecting(join, "ui.versus.connecting", func(): pass, "ui.dialog.cancel")
	await _shot("lobby_connecting")
	connecting.free()
	join._tell(NetHint.why(VersusClient.LOST))
	await _shot("lobby_unreachable")
	join.get_child(-1).free()
	var password := PasswordDialog.open(join, "北风吹的房间")
	password.edit.text = "1234"
	password.ok.disabled = false
	await _shot("lobby_pass")
	box.free()
	# 准备房间：自己是房主
	await _open_room()
	for i in [1, 2]:
		await _join(i)
	session.client.ask("add_bot", [3])
	await _join(5)
	for i in [3, 6]:  # 后来的两个去观战
		(await _join(i)).client.ask("stand")
	session.client.ask("ready", [true])
	guests[0].client.ask("ready", [true])
	guests[2].client.ask("ready", [true])
	await _tick(0.2)
	_room_addresses(["192.168.1.94:46010", "100.101.23.45:46010"])
	await _shot("room_host")
	guests[1].client.ask("ready", [true])
	for k in [5, 6, 7]:
		session.client.ask("add_bot", [k])
	await _tick(0.2)
	await _shot("room_host_ready")
	_room_addresses(["192.168.1.94:46010", "100.101.23.45:46010", "[240e:305:1be2:4f00:185f:12a3:e061:a7bd]:46010", "[240e:305:1be2:4f00:a50a:36cc:2988:aa9d]:46010", "[fd7a:115c:a1e0:0:0:0:1234:5678]:46010"])
	await _shot("room_many_addresses")
	_room_addresses([])
	await _shot("room_no_port")
	_room_addresses(["192.168.1.94:46010", "100.101.23.45:46010"])
	if global_var.touch:
		await runner.safe_shot(manager.current_scene, "vs_room_safe")
	# 别人眼里的：第 3 个座位的人、观战的人
	for pair in [["room_guest", 1], ["room_watch", 3]]:
		for k in [5, 6, 7]:
			session.client.ask("remove_bot", [k])
		await _tick(0.2)
		var page := VersusRoom.create(guests[pair[1]].client, false)
		manager.add_child(page)
		await _shot(pair[0])
		page.free()
	await _leave()


## 线上联机的（样稿 online_*，走假中转）；没有样稿的：体验码显示着 vs_online_service_shown、正在试的一行不截，
## 和服务断了上方的一条 vs_online_host_lost、回不去了 vs_online_room_gone、继续上次的房间没连上 vs_online_resume_lan
func online(manager_: Node) -> void:
	manager = manager_
	_name_card()
	VersusSave.clear()
	var relay := FakeRelay.new()
	relay.install()
	var later: int = relay.codes.K7M2QD4X8WPN.expires
	var unset := {"address": "", "port": VersusRelay.PORT, "code": ""}
	for case in [["", FakeRelay.SERVER, later], ["_unset", unset, 0], ["_expired", FakeRelay.SERVER, 5]]:
		GameSettings.set_relay(case[1], case[2])
		var box: VersusLobby = manager._open_multi()
		await _shot("online_menu" + case[0])
		if case[0] == "" and global_var.touch:
			await runner.safe_shot(box, "vs_online_menu_safe")
		var service := OnlineService.open(box)
		await _shot("online_service" + {"": "", "_unset": "_empty", "_expired": "_expired"}[case[0]])
		if case[0] == "":
			service.code.secret = false
			await _shot("online_service_shown")
			if global_var.touch:
				await runner.safe_shot(service, "vs_online_service_safe")
			service._refuse("unreachable")
			await _shot("online_service_unreachable")
		service.free()
		if case[0] != "_expired":
			GameSettings.create_mode = "online"
			var create := CreateRoom.open(box)
			await _shot("online_create" + case[0])
			create.free()
			GameSettings.join_mode = "online"
			var join := JoinRoom.open(box)
			join.listening = false
			await _shot("online_join" + case[0])
			if case[0] == "":
				join.paste_from = func(): return "gb://203.0.113.5:46100/K7M2QD"
				join._on_paste()
				await _shot("online_join_pasted")
				if global_var.touch:
					await runner.safe_shot(join, "vs_online_join_safe")
				join.find_child("NetNote", true, false).free()
				join._tell(NetHint.relay_why("bad_room"))
				await _shot("online_join_bad")
				join.choose("lan")
				join.finder.stop()
				for info in ROOMS.slice(0, 3):
					join.finder.hear(VersusLan.encode(info.merged({"versions": VersusWire.versions().merged(info.versions, true)}, true)), "192.168.1.%d" % info.people, 100.0)
				await _shot("online_join_lan")
			join.free()
		box.free()
	GameSettings.set_relay(FakeRelay.SERVER, later)
	_take(manager.start_versus(VersusSession.create(8, "", GameSettings.relay_server())))
	guests = []
	await _tick(0.3)
	for i in [1, 2]:
		await _join(i)
	session.client.ask("add_bot", [3])
	await _join(5)
	session.client.ask("ready", [true])
	guests[0].client.ask("ready", [true])
	await _tick(0.2)
	await _shot("online_room_host")
	if global_var.touch:
		await runner.safe_shot(manager.current_scene, "vs_online_room_safe")
	manager.current_scene.find_child("Copy", true, false).pressed.emit()
	await _shot("online_room_copied")
	manager.find_child("NetNote", true, false).free()
	var page := VersusRoom.create(guests[1].client, false)
	page.invite = session.room_invite
	manager.add_child(page)
	await _shot("online_room_guest")
	page.free()
	relay.down = true
	relay.cut(session.net._socket._pipe)
	await _tick(2.0)
	await _shot("online_host_lost")
	relay.drop_rooms()
	relay.down = false
	await _tick(2.0)
	await _shot("online_room_gone")
	for dialog in manager.find_children("*", "Dialog", false, false):
		dialog.free()
	await _leave()
	var last: VersusLobby = manager._open_multi()
	Dialog.confirm(last, tr("ui.dialog.hint"), tr("ui.versus.use_lan_text") % NetHint.relay_why("unreachable"), "ui.versus.use_lan")
	await _shot("online_resume_lan")
	last.free()
	FakeRelay.remove()
	GameSettings.set_relay(unset, 0)
	GameSettings.create_mode = "lan"
	GameSettings.join_mode = "lan"


func _room_addresses(list: Array) -> void:
	manager.current_scene.addresses = func(): return list
	manager.current_scene.show_room()


## 收起商店后显示"完整对手"的一张
func _full(page: VersusBuild, name: String) -> void:
	GameSettings.collapsed_view = "full"
	page._layout()
	await _shot(name)
	if global_var.touch:
		await runner.safe_shot(page, "vs_%s_safe" % name)
	GameSettings.collapsed_view = "foe"
	page._layout()


func build(manager_: Node) -> void:
	manager = manager_
	await _open_mockup()
	var run := session.host.run
	run.seats[1].ready = true
	run.seats[5].ready = true
	_drop_guest(guests[2])
	await _tick(17, 1.0)
	for toast in manager.find_children("NetToast*", "", false, false):
		toast.free()
	var page := _build()
	await _shot("build_default")
	if global_var.touch:
		await runner.safe_shot(page, "vs_build_safe")
	page.open_status()
	await _shot("build_status")
	if global_var.touch:
		await runner.safe_shot(page, "vs_build_status_safe")
	page.status.free()
	var list := page.open_players()
	await _shot("build_list")
	var badge: Control = list.rows[2].find_child("Talent1", true, false)
	list.tips.toggle("t040", badge)
	await _shot("build_list_tip")
	list.tips.hide_tip()
	list.open_detail(2)
	await _shot("build_list_open")
	list.detail.free()
	list.open_detail(1)
	await _shot("build_list_open_many")
	list.free()
	page.open_foe()
	await _shot("build_foe_open")
	page.detail.free()
	page.open_detail(7)
	await _shot("build_out_open")
	page.detail.free()
	page.set_collapsed(true)
	await _shot("build_collapsed")
	if global_var.touch:
		await runner.safe_shot(page, "vs_build_collapsed_safe")
	await _full(page, "build_full")
	page.set_collapsed(false)
	run.seats[0].ready = true
	session.host._dirty = true
	await _tick(0.1)
	await _shot("build_ready")
	# 掉线的提示
	NetHint.toast(manager, "offline", "糯米团子", 3, tr("ui.versus.dropped"))
	await _shot("net_drop")
	for toast in manager.find_children("NetToast*", "", false, false):
		toast.free()
	# 最后几秒
	run.seats[0].ready = false
	await _tick(run.deadline - run.time - 4.0, 1.0)
	await _shot("build_freeze")
	page.open_players()
	await _shot("build_list_freeze")
	page.players.free()
	page.set_collapsed(true)
	await _shot("build_collapsed_freeze")
	page.set_collapsed(false)
	# 都准备了
	_deal()
	for seat in run.seats:
		seat.ready = true
	run._check_ready()
	await _tick(0.05)
	await _shot("build_all_ready")
	# 打镜像
	_deal(9, true)
	await _tick(17, 1.0)
	await _shot("build_mirror")
	page.open_foe()
	await _shot("build_foe_open_mirror")
	page.detail.free()
	await _tick(run.deadline - run.time - 4.0, 1.0)
	page.set_collapsed(true)
	await _full(page, "build_full_freeze")
	page.set_collapsed(false)
	# 选天赋
	_deal(7)
	run.seats[0].state.talents.resize(1)
	run.seats[0].state.offer_talents(2)
	await _tick(0.1)
	await _shot("build_talent")
	page.talent_layer.free()
	await _shot("build_talent_folded")
	await _leave()


func others(manager_: Node) -> void:
	manager = manager_
	await _open_mockup()
	var run := session.host.run
	await _tick(17, 1.0)
	var page := _build()
	# 等房主：刷新按钮上转一圈
	session.hub.delay = 1.0
	page.econ.refresh_pressed.emit()
	await runner.create_timer(0.3).timeout
	await _shot("waiting")
	page.set_collapsed(true)
	await _shot("waiting_collapsed")
	page.set_collapsed(false)
	session.hub.delay = 0.0
	await _tick(2.2)
	# 房主的菜单、房间管理
	var menu := page.open_menu()
	await _shot("watch_host_menu")
	menu.free()
	guests[5].client.ask("claim", [4])
	await _tick(0.1)
	for toast in manager.find_children("NetToast*", "", false, false):
		toast.free()
	var panel := flow.open_manage()
	await _shot("host_panel")
	if global_var.touch:
		await runner.safe_shot(panel, "vs_host_panel_safe")
	session.client.ask("pause")
	await _tick(0.1)
	await _shot("host_panel_paused")
	panel.free()
	await _shot("paused")
	session.client.ask("unpause")
	await _tick(0.1)
	# 连接的提示
	var again := NetHint.reconnecting(manager, "ui.versus.reconnecting", func(): pass)
	await _shot("net_reconnect")
	again.free()
	var lost := NetHint.host_lost(manager)
	await _shot("net_host")
	lost.free()
	# 观战：出局的青柠看阿橘
	page.visible = false  # 下面几张是盖在上面的另一页
	guests[5].client.ask("watch", [1])
	await _tick(0.1)
	var watch: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	watch.client = guests[5].client
	manager.add_child(watch)
	await _shot("watch_build")
	watch.free()
	# 看人机：能接管；申请了等房主同意
	session.client.ask("answer", [guests[5].client.no, false])
	guests[5].client.ask("watch", [4])
	await _tick(0.1)
	watch = load("res://scenes/versus/build.tscn").instantiate()
	watch.client = guests[5].client
	manager.add_child(watch)
	await _shot("watch_claim")
	watch.column.claim_button.pressed.emit()
	await _tick(0.1)
	await _shot("watch_claim_wait")
	watch.set_collapsed(true)
	await _shot("watch_collapsed")
	watch.free()
	await _leave()
	# 继续上次的房间：存着样稿那一局
	await _open_mockup()
	run = session.host.run
	run.snapshot = run.to_dict()
	VersusSave.write(run.snapshot)
	await _leave()
	var box: VersusLobby = manager._open_multi()
	await _shot("lobby_menu")
	box._on_create()
	await _shot("lobby_create_over")
	box.free()
	_take(manager.start_versus(VersusSession.resume()))
	guests = []
	for i in [1, 5]:
		(await _join(i)).client.ask("ready", [true])
	session.client.ask("ready", [true])
	await _tick(0.2)
	await _shot("room_resume")
	await _leave()


## 样稿里摆出来的牌
const LOTS := ["minotaur", "spirit_deer", "holy_monk", "star_mage", "assassin", "forest_archer", "celestial_soldier", "alpha_wolf"]
const LOTS_FIVE := ["heart_potion", "general_token", "omniscient_robe", "moon_dial", "golden_sword"]


## 拍卖摆成样稿的样子：bids 是每张牌 [领先的座位（-1 没有）, 价]，过了 at 秒
func _set_auction(ids: Array, turn: int, bids: Array, at: float) -> AuctionLayer:
	var run := session.host.run
	run.turn = turn
	run.auction = VersusAuction.new(ids, run.rules.auction, run.time)
	run._enter(VersusRun.AUCTION, run.rules.auction.seconds)
	for i in bids.size():
		run.auction.cards[i].leader = bids[i][0]
		run.auction.cards[i].price = bids[i][1]
	session.host._dirty = true
	_build()._award = []
	await _tick(at, 1.0)
	for lot in _build().auction.lots:
		lot.beaten_until = 0
	return _build().auction


func auction(manager_: Node) -> void:
	manager = manager_
	await _open_mockup()
	var run := session.host.run
	var bids := [[1, 2], [4, 0], [2, 5], [5, 2], [-1, 0], [6, 1], [-1, 0], [3, 0]]
	run.seats[7].alive = true
	var layer := await _set_auction(LOTS, 5, bids, 6)
	layer.tap(3)
	await _shot("auction_pick")
	if global_var.touch:
		await runner.safe_shot(_build(), "vs_auction_safe")
	session.hub.delay = 5.0
	layer.bid(3)
	await runner.create_timer(0.3).timeout
	await _shot("auction_wait")
	session.hub.delay = 0.0
	await _tick(6, 1.0)
	bids[3] = [0, 3]
	layer = await _set_auction(LOTS, 5, bids, 9)
	await _shot("auction_lead")
	run.auction.cards[3].leader = 5
	run.auction.cards[3].price = 4
	session.host._dirty = true
	await _tick(0.1)
	await runner.create_timer(0.4).timeout
	await _shot("auction_outbid")
	bids[3] = [5, 2]
	run.seats[0].state.gold = 4
	layer = await _set_auction(LOTS, 5, bids, 6)
	layer.tap(2)
	await _shot("auction_poor")
	run.seats[0].state.gold = 23
	bids = [[2, 2], [4, 0], [1, 6], [0, 4], [-1, 0], [6, 1], [-1, 0], [3, 0]]
	layer = await _set_auction(LOTS, 5, bids, 1)
	run.auction.cards[2].ends = run.phase_start + 22
	run.deadline = run.phase_start + 22
	session.host._dirty = true
	await _tick(19.3, 1.0)
	await _shot("auction_extend")
	await _tick(2.0, 1.0)
	await _shot("auction_done")
	# 观战的人看拍卖
	bids[3] = [5, 2]
	await _set_auction(LOTS, 5, bids, 6)
	run.seats[7].alive = false
	session.host._dirty = true
	await _tick(0.1)
	var watch: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	watch.client = guests[5].client
	manager.add_child(watch)
	await _shot("auction_watch")
	watch.free()
	_deal(9)
	await _tick(0.1)
	await _set_auction(LOTS_FIVE, 9, [[1, 3], [-1, 0], [5, 1], [2, 6], [0, 0]], 8)
	await _shot("auction_five")
	# 拍到的牌落进手牌
	run.auction = null
	run._start_build()
	session.host._dirty = true
	await _tick(0.1)
	var page := _build()
	run.seats[0].state.pool.take("star_mage")
	page._award = run.seats[0].state.gain("star_mage").events
	page._drawn = null
	session.host._dirty = true
	await _tick(0.05, 0.05)
	await runner.create_timer(VersusBuild.LAND_TIME * 0.75).timeout
	await runner.shot("vs_build_drop")
	await _leave()


## 开战：每一场的时长改成 ends，结果照实际的；到第 at 秒
func _fight(ends: Array, at: float) -> VersusBattle:
	var run := session.host.run
	run._start_battle()
	for k in ends.size():
		if ends[k]:
			run.fights[k].ends = ends[k]
	run.deadline = run.time + 90
	session.host._dirty = true
	await _tick(at, 1.0)
	return manager.get_node("main").options.versus.head


func battle(manager_: Node) -> void:
	manager = manager_
	await _open_mockup()
	var run := session.host.run
	var head := await _fight([], 31)
	await _shot("battle_fight")
	if global_var.touch:
		await runner.safe_shot(manager.get_node("main"), "vs_battle_safe")
	head.watch(1)
	await _shot("battle_other")
	var fights: Array = session.client.view().fights
	var last: float = fights.map(func(f): return f.ends).max()
	var other := range(4).filter(func(k): return k != head.own and fights[k].ends < last)[0] as int
	await _tick(maxf(fights[other].ends + 0.3 - session.client.seconds(), 0.05), 1.0)
	head.watch(other)
	await _shot("battle_other_done")
	# 自己先打完：别的几场拖长
	head.watch(head.own)
	await _tick(maxf(fights[head.own].ends + 0.3 - session.client.seconds(), 0.05), 1.0)
	for f in run.fights:
		if f.a != 0 and f.b != 0:
			f.ends = 85.0
	session.host._dirty = true
	head._was = 0.0
	await _tick(0.1)
	manager.get_node("main").get_node("battle_manager").show_fight(VersusBattle.lineups_of(session.client.view(), head.own), head.sim_of(head.own))
	await _shot("battle_wait")
	run.fights = []
	_deal(9, true)
	await _tick(0.1)
	await _fight([], 18)
	await _shot("battle_mirror")
	# 每一场都演完了：最后 3 秒的倒数
	run.deadline = run.time + 90
	await _tick(run.fights.map(func(f): return f.ends).max() + 0.5 - session.client.seconds(), 1.0)
	await _shot("battle_countdown")
	# 出局
	run.fights = []
	_deal()
	await _tick(0.1)
	run.seats[0].state.lineup_slots[0] = {}
	run.seats[0].state.life = 1
	run.seats[0].life = 1
	await _fight([], 60)
	run.deadline = run.time + 0.1
	await _tick(0.3)
	if is_instance_valid(flow.out_box):
		await _shot("battle_out")
		flow.out_box.close()
	# 名次表
	_deal()
	var ranks := [3, 1, 2, 6, 5, 4, 7, 8]
	for i in 8:
		run.seats[i].rank = ranks[i]
		run.seats[i].alive = ranks[i] == 1
		run.seats[i].out_turn = [0, 21, 19, 17, 16, 14, 12, 9][ranks[i] - 1]
	run.turn = 22
	run.phase = VersusRun.OVER
	session.host.record.path = "摆出来的"  # 有记录才有"分享"
	session.host._dirty = true
	await _tick(0.1)
	await _shot("battle_rank")
	if global_var.touch:
		await runner.safe_shot(manager.current_scene, "vs_battle_rank_safe")
	var theirs := VersusResult.create(guests[1].client.view(), guests[1].client.room, guests[1].client.no, false)
	manager.add_child(theirs)
	await _shot("battle_rank_guest")
	theirs.free()
	var crowded := _crowded(7)
	manager.add_child(crowded)
	await _shot("battle_rank_full")
	crowded.tips.toggle(crowded.view.seats[0].talents[6].id, crowded.rows[0].find_child("Talent6", true, false))
	await _shot("battle_rank_tip")
	crowded.free()
	await _leave()


## 对局记录：空的列表、有记录的（含没打完的、别的格式的）、从记录打开的名次表
func records(manager_: Node) -> void:
	manager = manager_
	# 自己的目录：前面几组开过的局会留下没打完的记录
	var dir := VersusRecord.dir
	VersusRecord.dir = TestFiles.path("records/versus_shots")
	manager._show_versus_records()
	await _shot("records_empty")
	_write_records()
	RecordFiles.set_kept(VersusRecord.dir.path_join(VersusRecord.files()[1]), true)
	manager._show_versus_records()
	await _shot("records")
	if global_var.touch:
		await runner.safe_shot(manager.current_scene, "vs_records_safe")
	for pair in [["record_over", 1], ["record_abandon", 0]]:
		manager.current_scene._rows.get_child(pair[1]).pressed.emit()
		await _shot(pair[0])
		if global_var.touch:
			await runner.safe_shot(manager.current_scene, "vs_%s_safe" % pair[0])
		manager.current_scene.back.emit()
		await _frames(4)
	manager.load_menu_scene()
	await _frames(1)
	VersusRecord.dir = dir


## 离开房间，关掉多人的入口，回到主菜单
func _leave() -> void:
	flow._leaving = true
	session.leave()
	flow._finish("")
	await _frames(3)
	for box in manager.find_children("*", "VersusLobby", true, false):
		box.free()
	await _frames(1)
