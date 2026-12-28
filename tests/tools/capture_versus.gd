extends "res://tests/versus_page_harness.gd"
## 截图（capture.gd 调用）：多人的页面，名字前面加 vs_，后面和样稿 mockups/versus/ 的截图对应：入口和加入 vs_lobby_*、准备房间 vs_room_*、
## 备战页 vs_build_*、观战 vs_watch_*、房间管理 vs_host_panel*、连接的提示 vs_net_*。人、牌、数摆成样稿的那一局（_deal）。
## 没有样稿的：暂停 vs_paused、拍卖的等待 vs_auction_wait、等房主时转的圈 vs_waiting、战斗 vs_battle、有存档时创建房间的确认 vs_lobby_create_over、结果 vs_result。


func _shot(name: String) -> void:
	await _frames(4)
	await runner.shot("vs_" + name)


func lobby(manager_: Node) -> void:
	manager = manager_
	_name_card()
	VersusSave.clear()
	var box: VersusLobby = manager._open_multi()
	await _shot("lobby_menu0")
	var card := PlayerCard.open(box)
	await _shot("lobby_who")
	card.free()
	var create := CreateRoom.open(box)
	await _shot("lobby_create")
	create.free()
	var join := JoinRoom.open(box)
	await _shot("lobby_join")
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
	await _shot("room_host")
	guests[1].client.ask("ready", [true])
	for k in [5, 6, 7]:
		session.client.ask("add_bot", [k])
	await _tick(0.2)
	await _shot("room_host_ready")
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
	var list := page.open_players()
	await _shot("build_list")
	var badge: Control = list.rows[2].find_child("Talent1", true, false)
	list.show_tip("t040", badge)
	await _shot("build_list_tip")
	list.hide_tip()
	list.open_detail(2)
	await _shot("build_list_open")
	list.detail.free()
	list.open_detail(1)
	await _shot("build_list_open_many")
	list.free()
	page.set_collapsed(true)
	await _shot("build_collapsed")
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
	await _shot("build_list_open_mirror")
	page.players.free()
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
	var again := NetHint.reconnecting(manager)
	await _shot("net_reconnect")
	again.free()
	var lost := NetHint.host_lost(manager)
	await _shot("net_host")
	lost.free()
	# 观战：出局的青柠看阿橘
	guests[5].client.ask("watch", [1])
	await _tick(0.1)
	var watch: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	watch.client = guests[5].client
	manager.add_child(watch)
	await _shot("watch_build")
	watch.free()
	# 拍卖的等待
	run._enter(VersusRun.AUCTION, 20.0)
	run.auction = VersusAuction.new(["tiger", "soldier"], run.rules.auction, run.time)
	session.host._dirty = true
	await _tick(4, 1.0)
	await _shot("auction_wait")
	# 开战
	run.auction = null
	run._start_build()
	run.deadline = run.time + 0.1
	await _tick(9, 1.0)
	await _shot("battle")
	# 自己这一场打完了、别的还在打
	var view := session.client.view()
	var mine := VersusFlow.fight_of(view)
	for f in view.fights:
		if f != mine:
			f.ends = maxf(f.ends, mine.ends + 2)
	await _tick(mine.ends + 0.5 - session.client.seconds(), 1.0)
	await runner.create_timer(0.8).timeout
	await _shot("battle_wait")
	run.seats[0].life = 60
	for i in run.seats.size():
		run.seats[i].rank = i + 1
		run.seats[i].out_turn = 0 if i == 0 else 22 - i
	run.phase = VersusRun.OVER
	run.fights = []
	session.host._dirty = true
	await _tick(0.1)
	await _shot("result")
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


## 离开房间，关掉多人的入口，回到主菜单
func _leave() -> void:
	flow._leaving = true
	session.leave()
	flow._finish("")
	await _frames(3)
	for box in manager.find_children("*", "VersusLobby", true, false):
		box.free()
	await _frames(1)
