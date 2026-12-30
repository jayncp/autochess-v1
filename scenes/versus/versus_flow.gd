class_name VersusFlow
extends Node
## 多人的页面怎么换（SceneManager 的子节点，从进房间到离开一直在）：拿着这一次的连接（VersusSession），每走一次钟按 VersusClient 手里的东西
## 决定现在该在哪一页：准备房间（VersusRoom）→ 备战（VersusBuild；拍卖是它上面的一层）→ 战斗阶段在备战页上盖着战斗页（看哪一场由
## VersusBattle 管）→ 备战 → … → 名次表（VersusResult）→ 房主点了回到房间又是准备房间。只看状态、不看通知，所以中途进来、重连、
## 继续上次的房间都是同一条路。自己出局的那一回合，战斗页留着，上面盖"第几名"（VersusOut），选了观战才收。
## 房间管理（HostPanel）、连接的提示（NetHint）也从这里开，盖在哪一页上都行。
## 加入别人的房间断了时，VersusSession 自己一直重连，这里按它的样子盖一层：先是"重连中"，连了一次没连上是"房主已断开"
## （这台设备自己没有网时还是"重连中"），点了等待接着转；连上了收掉，页面照状态走。
## 线上的房间：成员只在服务说房主暂时不在时才问，连不上服务的一直是"重连中"；自己是房主时断了只在上方挂一条，不挡着接着打，
## 回不去原来的房间了问一次：退出还是自己接着打。
## 离开（退出、被踢、房间关了）发 done：note 是要告诉玩家的一句（翻译好的，没有是 ""）。

signal done(note: String)

## 断了这么久才转圈：手机切回来重新连一次只要零点几秒，不闪一下
const LOST_DELAY := 0.4

var session: VersusSession
var client: VersusClient
## 场景管理器：换页面、开战都用它的
var manager: Node
var panel: HostPanel
## 战斗页是第几回合的；没有是 0
var _battle_turn := 0
## 战斗页的几场是哪几场（_fights_key）
var _battle_key := 0
## 开着的"第几名"；已经告诉过的出局 [座位, 第几回合]
var out_box: VersusOut
var _told := []
## 重连的一层、"房主已断开"的框，没有断开时是 null；这一次断开已经弹过那个框了
var _waiting: Control
var _host_lost: Dialog
var _asked := false
## 线上的房主和服务断着时上方挂着的一条
var _hint: Control
## 重连上了：战斗页演的可能是断开之前的，要核对
var _back := false
## 已经在离开了
var _leaving := false


static func open(manager_: Node, session_: VersusSession) -> VersusFlow:
	var flow := VersusFlow.new()
	flow.name = "VersusFlow"
	flow.manager = manager_
	flow.session = session_
	flow.client = session_.client
	manager_.add_child(flow)
	flow.add_child(session_)
	session_.advanced.connect(flow._route)
	flow.client.noticed.connect(flow._on_noticed)
	flow.client.left.connect(flow._on_left)
	session_.gave_up.connect(flow._on_gave_up)
	flow.client.entered.connect(func(): flow._back = true)
	return flow


# ---------- 该在哪一页 ----------

func _route() -> void:
	_sync_lost()
	if not client.inside or client.room.is_empty():
		return
	var page = manager.current_scene
	if client.room.stage in [VersusHost.PREP, VersusHost.RESUME]:
		_told = []
		if not page is VersusRoom:
			var room := VersusRoom.create(client, session.hosting())
			if session.online_room():
				room.invite = session.room_invite
			else:
				room.addresses = session.addresses
			_show(room)
	elif client.state == null:
		return
	elif client.view().phase == VersusRun.OVER:
		if not page is VersusResult:
			var result := VersusResult.create(client.view(), client.room, client.no, session.hosting(), session.host.record.path if session.hosting() else "")
			result.to_room.connect(func(): client.ask("to_room"))
			_show(result)
	else:
		if not page is VersusBuild:
			_show(_build_page())
		_sync_out()
		_sync_battle()
	if is_instance_valid(panel):
		panel.show_all(client)


func _show(page: Control) -> void:
	_close_out()
	_close_battle()
	# 房间管理换阶段时不关，换到准备房间、名次表时没有用了
	if is_instance_valid(panel) and not page is VersusBuild:
		panel.queue_free()
	page.leave_room.connect(ask_leave)
	manager._switch(page)
	_raise()


func _build_page() -> VersusBuild:
	var page: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	page.client = client
	if session.hosting():
		page.open_rooms = open_manage
	return page


## 战斗阶段盖上战斗页，别的阶段收掉（"第几名"还开着时留着给它垫底）
func _sync_battle() -> void:
	var view := client.view()
	if _back:
		_back = false
		# 断开的时候这一回合可能重打了（房主重开）：同一回合、别的阵容，战斗页要重来
		if _battle_turn and view.fights and _fights_key(view) != _battle_key:
			_close_battle()
	if view.phase != VersusRun.BATTLE:
		if not is_instance_valid(out_box) or out_box.is_queued_for_deletion():
			_close_battle()
		return
	if _battle_turn == view.turn or view.fights.is_empty():
		return
	_close_battle()
	_battle_turn = view.turn
	_battle_key = _fights_key(view)
	manager.current_scene.close_layers()
	VersusProbe.run(manager, "开战", _open_battle.bind(view))
	_raise()


func _open_battle(view: Dictionary) -> void:
	var head := VersusBattle.create(client)
	head.shown = maxi(head.shown, 0)
	manager._on_start_battle({"lineups": VersusBattle.lineups_of(view, head.shown), "sim": head.sim_of(head.shown),
		"versus": {"clock": client.seconds, "menu": _battle_menu, "head": head, "waiting": func() -> bool: return _others_fighting(head)},
		"ending": func(_winner: int) -> Dictionary: return {"buttons": []}})


static func _fights_key(view: Dictionary) -> int:
	return hash(view.fights.map(func(f): return [f.a, f.b, f.mirror, f.lineups]))


## 除了正在看的这一场，还有没打完的
func _others_fighting(head: VersusBattle) -> bool:
	var fights: Array = client.view().fights
	return range(fights.size()).any(func(k): return k != head.shown and fights[k].ends > client.seconds())


func _close_battle() -> void:
	if _battle_turn == 0:
		return
	_battle_turn = 0
	if manager.has_node("main"):
		var battle := manager.get_node("main")
		manager._on_back_to_last_scene()
		battle.name = "closing"  # 到这一帧结束才删掉，先让出名字


## 刚打完的这一回合自己出局了：告诉他第几名，观战还是退出。只在紧接着的这个回合说，说过的不再说；又接管了座位的不用说
func _sync_out() -> void:
	var view := client.view()
	if view.me >= 0:
		_close_out()
		return
	if view.phase == VersusRun.BATTLE:
		return
	for i in view.seats.size():
		var info: Dictionary = view.seats[i]
		if client.room.seats[i].get("no", 0) != client.no or info.alive or info.out_turn != view.turn - 1 or [i, info.out_turn] in _told:
			continue
		_told.append([i, info.out_turn])
		_close_out()
		Audio.music("calm")
		out_box = VersusOut.open(manager, info.rank)
		out_box.leave_room.connect(ask_leave)
		_raise()


func _close_out() -> void:
	if is_instance_valid(out_box):
		out_box.queue_free()
	out_box = null


## 战斗里的齿轮菜单和备战页的一样
func _battle_menu(battle: Control) -> GameMenu:
	var menu := GameMenu.open(battle, "ui.versus.leave", preload("res://assets/ui/icons/home.png"))
	if session.hosting():
		menu.add_item("ui.versus.manage", VersusLook.icon("users"), open_manage)
	menu.back_pressed.connect(ask_leave)
	return menu


# ---------- 房间管理、提示 ----------

## 房间管理：盖在现在的页面上，换阶段时不关
func open_manage() -> HostPanel:
	if not is_instance_valid(panel):
		panel = HostPanel.open(manager, client)
	return panel


## 换了页面、开了战斗之后，房间管理、提示还在最上面
func _raise() -> void:
	for child in manager.get_children():
		if child is HostPanel or child.name.begins_with("NetToast"):
			manager.move_child(child, -1)


## 某个座位上的人：[名字, 座位]
func _who(seat: int) -> Array:
	var seats: Array = client.room.get("seats", [])
	return [seats[seat].get("name", ""), seat] if seat >= 0 and seat < seats.size() else ["", -1]


func _on_noticed(notice: Dictionary) -> void:
	match notice.what:
		"leave":
			var who := _who(notice.seat)
			NetHint.toast(manager, "offline", who[0], who[1], tr("ui.versus.dropped"))
		"claim":
			NetHint.toast(manager, "host", "", -1, tr("ui.versus.wants_seat") % [notice.name, _who(notice.seat)[0]])
		"claim_refused":
			NetHint.toast(manager, "host", "", -1, tr("ui.versus.claim_refused"))


# ---------- 离开 ----------

## 退出房间：房主先确认一次（退出就是关房间），别人直接退
func ask_leave() -> void:
	if session.hosting() and not client.view().get("phase", "") == VersusRun.OVER:
		var dialog := Dialog.confirm(manager, tr("ui.versus.close_title"), tr("ui.versus.close_text"), "ui.versus.close", true)
		if not await dialog.closed:
			return
	_leave()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	session.leave()
	_finish("")


## 被踢、房间关了，重连时进不去了（版本变了、观战位满了）。只是断了的不在这里：session 自己重连，提示见 _sync_lost
func _on_left(reason: String) -> void:
	if _leaving or reason in ["", VersusClient.LOST]:
		return
	_leaving = true
	_finish(NetHint.why(reason, client.differs))


## 线上的不用再试了：成员回到入口，说一句为什么；房主那边一局还在，问他退不退
func _on_gave_up(error: String) -> void:
	if _leaving:
		return
	if not session.hosting():
		_leaving = true
		_finish(NetHint.relay_why(error, true))
		return
	_sync_hint()
	var dialog := NetHint.room_gone(manager, client.room.get("stage", "") != VersusHost.PREP)
	dialog.closed.connect(func(stay: bool):
		if not stay:
			_leave())


## 自己是线上的房主：断着的时候上方挂一条
func _sync_hint() -> void:
	var on := session.lost and session.now - session.lost_at >= LOST_DELAY and not _leaving
	if on and not is_instance_valid(_hint):
		_hint = NetHint.toast(manager, "offline", "", -1, tr("ui.versus.relay_back"), true)
	elif not on and is_instance_valid(_hint):
		_hint.queue_free()
		_hint = null


## 断开的时候盖着的一层
func _sync_lost() -> void:
	if session.hosting():
		_sync_hint()
		return
	if not session.lost or _leaving:
		_asked = false
		_close_lost()
		return
	if session.now - session.lost_at < LOST_DELAY:
		return
	var host_away := session.relay_error() == "no_host" if session.online_room() else true
	if session.failed > 0 and not _asked and host_away and VersusLan.addresses(IP.get_local_interfaces()):
		_asked = true
		_close_lost()
		_host_lost = NetHint.host_lost(manager)
		_host_lost.closed.connect(func(wait: bool):
			_host_lost = null
			if not wait:
				ask_leave())
	elif not is_instance_valid(_waiting) and _host_lost == null:
		_waiting = NetHint.reconnecting(manager, "ui.versus.reconnecting", ask_leave)


func _close_lost() -> void:
	for layer in [_waiting, _host_lost, _hint]:
		if is_instance_valid(layer):
			layer.queue_free()
	_hint = null
	_waiting = null
	_host_lost = null


func _finish(note: String) -> void:
	_close_lost()
	_close_out()
	_close_battle()
	if is_instance_valid(panel):
		panel.queue_free()
	done.emit(note)
