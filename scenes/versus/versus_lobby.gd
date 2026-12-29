class_name VersusLobby
extends Modal
## 多人的入口（样稿 mockups/versus/lobby_menu）：主菜单点"多人模式"弹出的选择框，样子同单人模式的。上面是自己的名片（头像、名字、"改"），
## 下面三块：创建房间、加入房间、继续上次的房间（有存档才有：第几回合、几个人、头像；存档接不上时灰着、写为什么）。
## 最下面一个小按钮"对局记录"（自己当房主打过的局，VersusRecordList）。
## 有能继续的存档时点"创建房间"先确认一次（开了新的一局，存档就换掉了）。创建、加入、名片都是再盖一层；建好了、继续交给 SceneManager（信号），这一层先关掉。

signal create_room(players: int, password: String)
signal resume_room
## 连上了一个房间
signal join_room(session: VersusSession)
signal open_records

const TILE := {false: Vector2(270, 250), true: Vector2(300, 260)}
const RESUME_W := {false: 500.0, true: 530.0}

var _me := HBoxContainer.new()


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
	join.pressed.connect(func(): JoinRoom.open(self).joined.connect(func(session: VersusSession):
		close()
		join_room.emit(session)))
	row.add_child(join)
	if saved != "none":
		row.add_child(_resume(saved, Vector2(RESUME_W[touch], TILE[touch].y)))
	column.add_child(Dialog.gap(28))  # 手机上"对局记录"的点击范围往上伸 27，不盖住上面的块
	var records := UiButton.make("ui.records.title", &"", Vector2(210, 56), 26)
	records.name = "Records"
	records.touch_hit = true
	records.focus_mode = FOCUS_NONE
	records.icon = VersusLook.icon("record")
	records.add_theme_constant_override("icon_max_width", 24)
	records.add_theme_constant_override("h_separation", 8)
	records.size_flags_horizontal = SIZE_SHRINK_CENTER
	records.pressed.connect(func():
		close()
		open_records.emit())
	column.add_child(records)


func _on_create() -> void:
	if VersusSave.check() == "":
		var dialog := Dialog.confirm(self, tr("ui.versus.create_over"), tr("ui.versus.create_over_text"))
		if not await dialog.closed:
			return
	CreateRoom.open(self).submitted.connect(func(players: int, password: String):
		close()
		create_room.emit(players, password))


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
	tile.pressed.connect(func():
		close()
		resume_room.emit())
	return tile
