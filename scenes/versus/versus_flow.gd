class_name VersusFlow
extends Node
## 多人的页面怎么换（SceneManager 的子节点，从进房间到离开一直在）：拿着这一次的连接（VersusSession），每走一次钟按 VersusClient 手里的东西
## 决定现在该在哪一页：准备房间（VersusRoom）→ 备战（VersusBuild；拍卖的回合上面盖一层等待）→ 战斗阶段在备战页上盖着自己那一场
## → 备战 → … → 结果（VersusResult）。只看状态、不看通知，所以中途进来、重连、继续上次的房间都是同一条路。
## 房间管理（HostPanel）、连接的提示（NetHint）也从这里开，盖在哪一页上都行。
## 离开（退出、被踢、房间关了）发 done：note 是要告诉玩家的一句（翻译 key，没有是 ""）。

signal done(note: String)

## 断开的原因（VersusClient.left）→ 告诉玩家什么
const NOTES := {"kicked": "ui.versus.kicked", "replaced": "ui.versus.replaced", "room_closed": "ui.versus.room_closed"}

var session: VersusSession
var client: VersusClient
## 场景管理器：换页面、开战都用它的
var manager: Node
var panel: HostPanel
## 正演着哪一场：[第几回合, 看的座位]；没有是 []
var _fight := []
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
	return flow


# ---------- 该在哪一页 ----------

func _route() -> void:
	if not client.inside or client.room.is_empty():
		return
	var page = manager.current_scene
	if client.room.stage in [VersusHost.PREP, VersusHost.RESUME]:
		if not page is VersusRoom:
			_show(VersusRoom.create(client, session.hosting()))
	elif client.state == null:
		return
	elif client.view().phase == VersusRun.OVER:
		if not page is VersusResult:
			_show(VersusResult.create(client.view()))
	else:
		if not page is VersusBuild:
			_show(_build_page())
		_sync_battle()
	if is_instance_valid(panel):
		panel.show_all(client)


func _show(page: Control) -> void:
	_close_battle()
	page.leave_room.connect(ask_leave)
	manager._switch(page)
	_raise()


func _build_page() -> VersusBuild:
	var page: VersusBuild = load("res://scenes/versus/build.tscn").instantiate()
	page.client = client
	if session.hosting():
		page.open_rooms = open_manage
	return page


## 战斗阶段盖上所看的座位那一场，别的阶段收掉
func _sync_battle() -> void:
	var view := client.view()
	if view.phase != VersusRun.BATTLE:
		_close_battle()
		return
	if _fight == [view.turn, view.seat]:
		return
	_close_battle()
	var shown := lineups_of(view)
	if shown.is_empty():
		return
	_fight = [view.turn, view.seat]
	manager.current_scene.close_layers()
	manager._on_start_battle({"lineups": shown, "versus": {"clock": client.seconds, "menu": _battle_menu, "waiting": _others_fighting},
		"ending": func(_winner: int) -> Dictionary: return {"buttons": []}})
	_raise()


## 所看的座位那一场双方的阵容 {1: 对手, 2: 自己}（自己在下面）；别人打他的镜像的那一场不算；没有是 {}
static func lineups_of(view: Dictionary) -> Dictionary:
	var fight := fight_of(view)
	if fight.is_empty():
		return {}
	var first: bool = fight.a == view.seat
	return {1: fight.lineups[1 if first else 0], 2: fight.lineups[0 if first else 1]}


static func fight_of(view: Dictionary) -> Dictionary:
	for fight in view.fights:
		if fight.a == view.seat or fight.b == view.seat and not fight.mirror:
			return fight
	return {}


## 除了正在看的这一场，还有没打完的
func _others_fighting() -> bool:
	var view := client.view()
	var mine := fight_of(view)
	return view.fights.any(func(f): return f != mine and f.ends > client.seconds())


func _close_battle() -> void:
	if _fight.is_empty():
		return
	_fight = []
	if manager.has_node("main"):
		var battle := manager.get_node("main")
		manager._on_back_to_last_scene()
		battle.name = "closing"  # 到这一帧结束才删掉，先让出名字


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
		"out":
			if client.room.seats[notice.seat].no == client.no:
				NetHint.toast(manager, "out", "", -1, tr("ui.versus.you_are_out") % notice.rank)


# ---------- 离开 ----------

## 退出房间：房主先确认一次（退出就是关房间），别人直接退
func ask_leave() -> void:
	if session.hosting() and not client.view().get("phase", "") == VersusRun.OVER:
		var dialog := Dialog.confirm(manager, tr("ui.versus.close_title"), tr("ui.versus.close_text"), "ui.versus.close", true)
		if not await dialog.closed:
			return
	if _leaving:
		return
	_leaving = true
	session.leave()
	_finish("")


## 房主断开、被踢、房间关了。房主断了时等他重开（真的重连第 5 期接上）
func _on_left(reason: String) -> void:
	if _leaving or reason == "":
		return
	if reason == VersusClient.LOST:
		var dialog := NetHint.host_lost(manager)
		if await dialog.closed:
			NetHint.reconnecting(self)
			return
	_leaving = true
	_finish(NOTES.get(reason, ""))


func _finish(note: String) -> void:
	_close_battle()
	if is_instance_valid(panel):
		panel.queue_free()
	done.emit(note)
