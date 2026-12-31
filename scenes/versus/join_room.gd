class_name JoinRoom
extends Modal
## 加入房间：两个标签，记着上次选的（GameSettings.join_mode）。
## "局域网"（样稿 mockups/versus/lobby_join）：局域网里找到的房间一列（VersusFinder，几秒没有声音了就去掉），点一条就进；
## 下面手动填房主的地址（"地址"或"地址:端口"，记着上次填的）。版本对不上的也列着，灰的、点不了，写哪一边旧。
## "线上"（样稿 online_join）：房间码、"粘贴"、"加入"，下面是经过哪台服务器；没设置线上服务时是一句话和去设置的按钮。点了"粘贴"才读剪贴板，
## 从里面找加入信息（VersusRelay.find_invite），服务器和记着的不一样就换成它。
## 都是先不带密码连一次：没设密码、座位还留着的直接进去了，房主说要密码再弹 PasswordDialog。
## 连上了发 joined（把连接交出去，这一层由打开的人关）；进不去说一句为什么，留在这一页（线上的写在房间码上面）。

signal joined(session: VersusSession)

const WIDTH := 1240.0
## 房间那一列的高（四行）
const ROW_H := 74.0
const GAP := 10.0
const LIST_H := 4 * ROW_H + 3 * GAP

## 两个标签，照 GameSettings.ROOM_MODES 的先后
var tabs: Array[TabButton] = []
var address := LineEdit.new()
var ok: UiButton
## 线上的：房间码、加入
var code := LineEdit.new()
var online_ok: UiButton
## 从剪贴板里读；测试换掉
var paste_from := DisplayServer.clipboard_get
var finder := VersusFinder.new()
## 自己收广播；测试关掉，往 finder 里放
var listening := true
## 怎么连：dial.call(地址, 密码) -> VersusSession；测试换成不碰网络的
var dial := VersusSession.join
## 正在连的，没有是 null
var session: VersusSession

var _list := VBoxContainer.new()
var _empty := UiLabel.make("ui.versus.no_rooms", UiStyle.SANS_MEDIUM, 24, Color(1, 1, 1, 0.6))
var _key := []
var _lan := VBoxContainer.new()
var _online := VBoxContainer.new()
var _tip: Label
var _connecting: Control
## 放面板的那一层（居中）
var _box: Control
## 正在连哪个、给的密码
var _where := {}


static func open(parent: Node) -> JoinRoom:
	var dialog := JoinRoom.new()
	dialog.close_on_outside = true
	dialog._build()
	parent.add_child(dialog)
	return dialog


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.versus.join_room"), WIDTH)
	column.get_parent().get_parent().emblem_icon = VersusLook.icon("chain")
	_box = column.get_parent().get_parent().get_parent()
	Dialog.add_close_button(column.get_parent().get_parent(), close).name = "Close"
	var bar := HBoxContainer.new()
	bar.name = "Tabs"
	bar.add_theme_constant_override("separation", 0)
	var group := ButtonGroup.new()
	for mode in GameSettings.ROOM_MODES:
		var tab := TabButton.new(tr("ui.versus." + mode), "")
		tab.name = mode.capitalize()
		tab.touch_hit = true
		tab.button_group = group
		tab.button_pressed = mode == GameSettings.join_mode
		tab.pressed.connect(choose.bind(mode))
		bar.add_child(tab)
		tabs.append(tab)
	column.add_child(bar)
	column.add_child(Dialog.gap(16))
	for page in [_lan, _online]:
		page.add_theme_constant_override("separation", 0)
		column.add_child(page)
	_lan.name = "LanPage"
	_online.name = "OnlinePage"
	_build_lan(_lan)
	choose(GameSettings.join_mode)


func _build_lan(column: VBoxContainer) -> void:
	var scanning := VersusLook.row(10)
	var spinner := NetHint.Spinner.new()
	spinner.custom_minimum_size = Vector2(20, 20)
	spinner.draw_scale = 20.0 / 46.0
	spinner.size_flags_vertical = SIZE_SHRINK_CENTER
	scanning.add_child(spinner)
	scanning.add_child(UiLabel.make("ui.versus.scanning", UiStyle.SANS_MEDIUM, 20, Color(1, 1, 1, 0.55)))
	column.add_child(scanning)
	column.add_child(Dialog.gap(12))
	var area := Control.new()
	area.name = "Rooms"
	area.custom_minimum_size.y = LIST_H
	area.mouse_filter = MOUSE_FILTER_IGNORE
	area.draw.connect(func():
		if _empty.visible:
			UiDraw.dashed_rect(area, Rect2(Vector2.ZERO, area.size).grow(-1), Color(UiStyle.GOLD, 0.25), 2, 10))
	column.add_child(area)
	_empty.name = "Empty"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	area.add_child(_empty)
	_empty.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 60)
	_empty.visibility_changed.connect(area.queue_redraw)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	area.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", roundi(GAP))
	scroll.add_child(_list)
	column.add_child(Dialog.gap(22))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	address.name = "Address"
	address.placeholder_text = "ui.versus.address"
	address.text = GameSettings.join_address
	address.max_length = 80
	address.text_changed.connect(func(_text: String): ok.disabled = address.text.strip_edges() == "")
	address.text_submitted.connect(func(_text: String): join_address())
	row.add_child(PasswordDialog.field(address))
	ok = UiButton.make("ui.versus.join", &"PrimaryButton", Vector2(150, 70), 28)
	ok.name = "Ok"
	ok.touch_hit = true
	ok.disabled = address.text == ""
	ok.pressed.connect(join_address)
	row.add_child(ok)
	column.add_child(row)


func _process(_delta: float) -> void:
	if listening and _lan.visible:
		finder.advance(Time.get_ticks_msec() / 1000.0)
	show_rooms()
	lift_for_keyboard(self, _box)


## 手机的键盘弹出来会盖住下面的输入框：整块往上让。box 是放面板的那一层（居中，铺满 layer）
static func lift_for_keyboard(layer: Control, box: Control) -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return
	var keyboard := DisplayServer.virtual_keyboard_get_height() * layer.size.y / layer.get_window().size.y
	box.position.y = -maxf((layer.size.y + box.get_child(0).size.y) / 2 + 16 - (layer.size.y - keyboard), 0) if keyboard else 0.0


func _exit_tree() -> void:
	finder.stop()
	if code.get_parent() == null:
		code.free()


## 换标签
func choose(mode: String) -> void:
	tabs[GameSettings.ROOM_MODES.find(mode)].button_pressed = true
	_lan.visible = mode == "lan"
	_online.visible = mode == "online"
	if mode == "online":
		finder.stop()
		show_online()
	if mode != GameSettings.join_mode:
		GameSettings.join_mode = mode
		GameSettings.save()


# ---------- 线上 ----------

## 照线上服务设置没设置重画；填着的房间码留着（输入框只有一个，重画时先摘下来）
func show_online() -> void:
	if code.get_parent():
		code.get_parent().remove_child(code)
	for child in _online.get_children():
		_online.remove_child(child)
		child.queue_free()
	_online.add_child(Dialog.gap(50))
	if GameSettings.relay_state() == "none":
		_tip = _line_of("ui.versus.online_unset_long", Color(1, 1, 1, 0.55))
		_online.add_child(_tip)
		_online.add_child(Dialog.gap(26))
		var button := _marked("ui.versus.service", "globe", 270)
		button.name = "Service"
		button.size_flags_horizontal = SIZE_SHRINK_CENTER
		button.pressed.connect(func(): OnlineService.open(self).saved.connect(show_online))
		_online.add_child(button)
		_online.add_child(Dialog.gap(70))
		return
	_tip = _line_of("ui.versus.online_tip", Color(1, 1, 1, 0.55))
	_online.add_child(_tip)
	_online.add_child(Dialog.gap(22))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	if not code.text_changed.is_connected(_on_code):
		code.name = "RoomCode"
		code.max_length = 12
		code.placeholder_text = "ui.versus.room_code"
		code.alignment = HORIZONTAL_ALIGNMENT_CENTER
		PasswordDialog.field(code, "", 96)
		code.text_changed.connect(_on_code)
		code.text_submitted.connect(func(_text: String): join_online())
	row.add_child(code)
	var paste := _marked("ui.versus.paste", "paste", 190)
	paste.name = "Paste"
	paste.pressed.connect(_on_paste)
	row.add_child(paste)
	online_ok = UiButton.make("ui.versus.join", &"PrimaryButton", Vector2(190, 96), 32)
	online_ok.name = "OnlineOk"
	online_ok.pressed.connect(join_online)
	row.add_child(online_ok)
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", 50)
	indent.add_theme_constant_override("margin_right", 50)
	indent.add_child(row)
	_online.add_child(indent)
	_online.add_child(Dialog.gap(22))
	var via := VersusLook.row(10)
	via.name = "Via"
	via.alignment = BoxContainer.ALIGNMENT_CENTER
	via.add_child(VersusLook.service_dot(GameSettings.relay_state()))
	var server := UiLabel.make(VersusLan.join(GameSettings.relay_address, GameSettings.relay_port), UiStyle.SANS_MEDIUM, 21, Color(1, 1, 1, 0.45))
	server.name = "Server"
	server.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	via.add_child(server)
	_online.add_child(via)
	_online.add_child(Dialog.gap(50))
	_on_code("")


func _line_of(text: String, color: Color) -> Label:
	var label := UiLabel.make(text, UiStyle.SANS_BOLD, 23, color)
	label.name = "Tip"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## 高一点的按钮，字前面有图标
func _marked(key: String, icon: String, width: float) -> VersusButton:
	var button := VersusButton.new()
	button.text = key
	button.custom_minimum_size = Vector2(width, 96)
	button.add_theme_font_size_override("font_size", 32)
	button.focus_mode = FOCUS_NONE
	button.mark = VersusLook.icon(icon)
	return button


## 填着的时候字大、隔开，空着是小字的提示；够 6 个字符才能加入
func _on_code(_text: String) -> void:
	var at := code.caret_column
	code.text = code.text.to_upper()
	code.caret_column = at
	code.add_theme_font_override("font", VersusLook.code_font(12) if code.text else UiStyle.SANS_MEDIUM)
	code.add_theme_font_size_override("font_size", 50 if code.text else 28)
	online_ok.disabled = VersusRelay.room_of(code.text) == ""


func _on_paste() -> void:
	var found := VersusRelay.find_invite(paste_from.call())
	if found.is_empty():
		NetHint.note(self, tr("ui.versus.no_invite"))
		return
	GameSettings.move_relay(found.address, found.port)
	show_online()
	code.text = found.room
	_on_code("")
	NetHint.note(self, tr("ui.versus.pasted") % [VersusLan.join(found.address, found.port), found.room])


func join_online() -> void:
	if online_ok.disabled or session:
		return
	start(GameSettings.relay_server().merged({"room": VersusRelay.room_of(code.text)}))


# ---------- 房间的一列 ----------

## 照 finder 里有的画；没变就不动
func show_rooms() -> void:
	var key := finder.rooms.map(func(r): return [r.id, r.name, r.owner, r.avatar, r.people, r.seats, r.password, r.turn, r.address, r.port, r.differs])
	if key == _key:
		return
	_key = key
	_empty.visible = finder.rooms.is_empty()
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for room in finder.rooms:
		_list.add_child(_row(room))


## 一条：房间名，房主的头像和名字，几个真人 / 几人场，锁，等待中 / 第几回合 / 哪一边旧
func _row(room: Dictionary) -> TilePanel:
	var fits: bool = room.differs.is_empty()
	var tile := TilePanel.new()
	tile.custom_minimum_size.y = ROW_H
	tile.margins = Vector2(16, 8)
	tile.clickable = fits
	tile.pressed.connect(func(): start({"address": room.address, "port": room.port}))
	var line := VersusLook.row(12)
	tile.add_child(line)
	var title := VersusLook.name_label(room.name, 28, Color.WHITE, 100)
	title.name = "Title"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(title)
	line.add_child(VersusLook.state_mark("host", 38))
	line.add_child(VersusFace.make(room.avatar, 50, -1, null, false, not fits))
	line.add_child(_cell(VersusLook.name_label(room.owner, 24, Color("e8ecf8"), 100), 190))
	line.add_child(VersusLook.icon_rect("user", 26, Color("ffe3a3")))
	line.add_child(_cell(UiLabel.make("%d/%d" % [room.people, room.seats], UiStyle.SANS_BOLD, 28, Color("fff3d0")), 80))
	var lock := VersusLook.icon_rect("lock", 28, Color("ffd98a") if room.password else Color.TRANSPARENT)
	lock.name = "Lock"
	line.add_child(lock)
	var state := UiLabel.make("ui.versus.in_prep", UiStyle.SANS_BOLD, 22, Color("9fe0a0"))
	state.name = "State"
	if not fits:
		state.text = "ui.versus.old_" + {"host": "host", "client": "mine", "": "data"}[VersusWire.older(room.differs)]
		state.add_theme_color_override("font_color", Color("ffb070"))
	elif room.turn:
		state.text = tr("ui.versus.turn") % room.turn
		state.add_theme_color_override("font_color", Color("ffcf8a"))
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(_cell(state, 180))
	if not fits:
		for part in line.get_children().slice(0, -1):
			part.modulate.a *= 0.45
	return tile


func _cell(label: Label, width: float) -> Label:
	label.custom_minimum_size.x = width
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	return label


# ---------- 连接 ----------

## 手动填的地址
func join_address() -> void:
	if ok.disabled or session:
		return
	var where := VersusLan.parse(address.text)
	if where.is_empty():
		_tell(tr("ui.versus.bad_address"))
		return
	GameSettings.join_address = address.text.strip_edges()
	GameSettings.save()
	start(where)


## 连 where（{address, port}）。连着的时候盖一层"连接中"，能取消
func start(where: Dictionary, password := "") -> void:
	if session:
		return
	_where = where
	take(dial.call(where, password))


## 等这个连接有结果（测试自己给一个）
func take(session_: VersusSession) -> void:
	session = session_
	add_child(session)
	_connecting = NetHint.reconnecting(self, "ui.versus.connecting", cancel, "ui.dialog.cancel")
	session.client.entered.connect(_on_entered)
	session.client.left.connect(_on_left)


func cancel() -> void:
	if session:
		var gone := session
		_drop()
		gone.leave()


func close() -> void:
	cancel()
	super.close()


func _on_entered() -> void:
	var ready := session
	_drop(false)
	remove_child(ready)
	joined.emit(ready)


func _on_left(reason: String) -> void:
	var password := session.client.password
	var differs := session.client.differs
	var reached := session.reached()
	var online := session.online_room()
	var error := session.relay_error()
	_drop()
	if reason != "password":
		if online and reason == VersusClient.LOST and not reached:
			_tell(NetHint.relay_why(error if error else VersusRelay.UNREACHABLE))
		else:
			_tell(NetHint.why(reason, differs, reached))
		return
	PasswordDialog.open(self, tr("ui.versus.password")).submitted.connect(func(text: String): start(_where, text))
	if password:
		_tell(NetHint.why(reason))


## 这一次连接完了：放开它，去掉"连接中"
func _drop(free_it := true) -> void:
	session.client.entered.disconnect(_on_entered)
	session.client.left.disconnect(_on_left)
	if free_it:
		session.queue_free()
	session = null
	_connecting.queue_free()


## 说一句：线上的写在房间码上面，别的弹出来
func _tell(text: String) -> void:
	if _online.visible:
		_tip.text = text
		_tip.add_theme_color_override("font_color", VersusLook.SERVICE.expired[1])
		return
	Dialog.notice(self, tr("ui.dialog.hint"), text)
