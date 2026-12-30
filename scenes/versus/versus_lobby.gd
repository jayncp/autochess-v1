class_name VersusLobby
extends Modal
## 多人的入口（样稿 mockups/versus/lobby_menu）：主菜单点"多人模式"弹出的选择框，样子同单人模式的。上面是自己的名片（头像、名字、"改"），
## 下面三块：创建房间、加入房间、继续上次的房间（有存档才有：第几回合、几个人、头像；存档接不上时灰着、写为什么）。
## 最下面两个小按钮："线上服务"（OnlineService；后面的点和字是能不能用、还有几天）、"对局记录"（自己当房主打过的局，VersusRecordList）。
## 有能继续的存档时点"创建房间"先确认一次（开了新的一局，存档就换掉了）。创建、加入、名片都是再盖一层；进了房间（自己建的、继续的、加入的）交给 SceneManager（open_room），这一层先关掉。
## 继续上次的房间照上次创建时选的（局域网、线上）；线上的没连上时问要不要先用局域网。

## 进了一个房间
signal open_room(session: VersusSession)
signal open_records

const TILE := {false: Vector2(270, 250), true: Vector2(300, 260)}
const RESUME_W := {false: 500.0, true: 530.0}

var _me := HBoxContainer.new()
var _service := UiButton.make("", &"", Vector2(210, 56))


static func open(parent: Node) -> VersusLobby:
	GameSettings.ensure_player()
	VersusRecord.sweep()
	var box := VersusLobby.new()
	box.close_on_outside = true
	box._build()
	parent.add_child(box)
	return box


func _build() -> void:
	var touch: bool = global_var.touch
	var saved := VersusSave.check()
	var width: float = 2 * TILE[touch].x + 26 + (RESUME_W[touch] + 26 if saved != "none" else 0.0)
	var column := Dialog.frame(self, tr("ui.menu.multi"), maxf(width + 120, 740))
	column.get_parent().get_parent().emblem_icon = VersusLook.icon("users")
	Dialog.add_close_button(column.get_parent().get_parent(), close).name = "Close"
	_me.name = "Me"
	_me.alignment = BoxContainer.ALIGNMENT_CENTER
	_me.add_theme_constant_override("separation", 18)
	column.add_child(_me)
	column.add_child(Dialog.gap(24))
	show_me()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	column.add_child(row)
	var create := _tile("Create", "plus", "ui.versus.create", TILE[touch])
	create.pressed.connect(_on_create)
	row.add_child(create)
	var join := _tile("Join", "chain", "ui.versus.join_room", TILE[touch])
	join.pressed.connect(func(): JoinRoom.open(self).joined.connect(_enter))
	row.add_child(join)
	if saved != "none":
		row.add_child(_resume(saved, Vector2(RESUME_W[touch], TILE[touch].y)))
	column.add_child(Dialog.gap(28))  # 手机上"对局记录"的点击范围往上伸 27，不盖住上面的块
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 22)
	column.add_child(foot)
	_service.name = "Service"
	_service.touch_hit = true
	_service.focus_mode = FOCUS_NONE
	_service.pressed.connect(func(): OnlineService.open(self).saved.connect(show_service))
	foot.add_child(_service)
	show_service()
	var records := UiButton.make("ui.records.title", &"", Vector2(210, 56), 26)
	records.name = "Records"
	records.touch_hit = true
	records.focus_mode = FOCUS_NONE
	records.icon = VersusLook.icon("record")
	records.add_theme_constant_override("icon_max_width", 24)
	records.add_theme_constant_override("h_separation", 8)
	records.pressed.connect(func():
		close()
		open_records.emit())
	foot.add_child(records)


## "线上服务"的按钮：图标、名字、能不能用的点和一句
func show_service() -> void:
	for child in _service.get_children():
		_service.remove_child(child)
		child.queue_free()
	var state := GameSettings.relay_state()
	var line := VersusLook.row(10)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(VersusLook.icon_rect("globe", 24, Color("fff3d0")))
	line.add_child(UiLabel.make("ui.versus.service", _service.get_theme_font("font", "Button"), 26, Color("fff3d0")))
	line.add_child(VersusLook.service_dot(state))
	var note := ""
	if state != "ok":
		note = tr("ui.versus.service_" + state)
	elif GameSettings.relay_days():
		note = tr("ui.versus.service_days") % GameSettings.relay_days()
	if note:
		var label := UiLabel.make(note, UiStyle.SANS_BOLD, 22, VersusLook.SERVICE[state][1])
		label.name = "Note"
		line.add_child(label)
	_service.add_child(line)
	_service.custom_minimum_size.x = line.get_combined_minimum_size().x + 52
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _enter(session: VersusSession) -> void:
	close()
	open_room.emit(session)


func _on_resume() -> void:
	var server := GameSettings.relay_server() if GameSettings.create_mode == "online" else {}
	var session := VersusSession.resume(server)
	if session == null or server.is_empty():
		_enter(session)
		return
	var wait := RelayWait.open(self, session)
	wait.opened.connect(_enter)
	wait.failed.connect(func(error: String):
		var dialog := Dialog.confirm(self, tr("ui.dialog.hint"), tr("ui.versus.use_lan_text") % NetHint.relay_why(error), "ui.versus.use_lan")
		if await dialog.closed:
			_enter(VersusSession.resume()))


func _on_create() -> void:
	if VersusSave.check() == "":
		var dialog := Dialog.confirm(self, tr("ui.versus.create_over"), tr("ui.versus.create_over_text"))
		if not await dialog.closed:
			return
	CreateRoom.open(self).made.connect(_enter)


## 自己的名片：头像、名字、"改"
func show_me() -> void:
	for child in _me.get_children():
		_me.remove_child(child)
		child.queue_free()
	_me.add_child(VersusFace.make(GameSettings.player_avatar, 84, 0))
	_me.add_child(VersusLook.who(GameSettings.player_name, 0, 36, 300))
	var edit := UiButton.make("ui.versus.edit", &"", Vector2(120, 56), 26)
	edit.name = "Edit"
	edit.touch_hit = true
	edit.icon = VersusLook.icon("edit")
	edit.add_theme_constant_override("icon_max_width", 24)
	edit.add_theme_constant_override("h_separation", 8)
	edit.size_flags_vertical = SIZE_SHRINK_CENTER
	edit.pressed.connect(func(): PlayerCard.open(self).saved.connect(show_me))
	_me.add_child(edit)


func _tile(name_: String, icon: String, title: String, size_: Vector2) -> TilePanel:
	var tile := TilePanel.new()
	tile.name = name_
	tile.custom_minimum_size = size_
	tile.margins = Vector2(16, 20)
	tile.clickable = true
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	var mark := VersusLook.icon_rect(icon, 78, Color("ffe3a3"))
	mark.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(mark)
	var label := UiLabel.make(title, UiStyle.SERIF_HEAVY, 36, Color("fff3d0"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	tile.add_child(column)
	return tile


## 继续上次的房间：第几回合、几个人、真人的头像；接不上的灰着、写原因
func _resume(reason: String, size_: Vector2) -> TilePanel:
	var tile := _tile("Resume", "play", "ui.versus.resume", size_)
	var column := tile.get_node("Column")
	if reason:
		tile.clickable = false
		var note := UiLabel.make("ui.adventure.cannot_" + reason, UiStyle.SERIF, 24, SoloSelect.RED)
		note.name = "Note"
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(note)
		return tile
	var info := VersusSave.summary()
	var line := VersusLook.row(12)
	line.name = "Summary"
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(UiLabel.make("%s · %s" % [tr("ui.versus.turn") % info.turn, tr("ui.versus.players") % info.seats.size()], UiStyle.SANS_BOLD, 24,
		Color(1, 0.94, 0.84, 0.85)))
	var faces := VersusLook.row(-10)
	for i in info.seats.size():
		if not info.seats[i].bot:
			faces.add_child(VersusFace.make(info.seats[i].avatar, 44, i, null, false, not info.seats[i].alive))
	line.add_child(faces)
	column.add_child(line)
	tile.pressed.connect(_on_resume)
	return tile
