class_name JoinRoom
extends Modal
## 加入房间（样稿 mockups/versus/lobby_join）：局域网里找到的房间一列（VersusFinder，几秒没有声音了就去掉），点一条就进；
## 下面手动填房主的地址（"地址"或"地址:端口"，记着上次填的）。版本对不上的也列着，灰的、点不了，写哪一边旧。
## 都是先不带密码连一次：没设密码、座位还留着的直接进去了，房主说要密码再弹 PasswordDialog。
## 连上了发 joined（把连接交出去，这一层由打开的人关）；进不去弹一句为什么，留在这一页。

signal joined(session: VersusSession)

const WIDTH := 1240.0
## 房间那一列的高（四行）
const ROW_H := 74.0
const GAP := 10.0
const LIST_H := 4 * ROW_H + 3 * GAP

var address := LineEdit.new()
var ok: UiButton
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
	if listening:
		finder.advance(Time.get_ticks_msec() / 1000.0)
	show_rooms()
	# 手机的键盘弹出来会盖住下面的地址：整块往上让
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return
	var keyboard := DisplayServer.virtual_keyboard_get_height() * size.y / get_window().size.y
	_box.position.y = -maxf((size.y + _box.get_child(0).size.y) / 2 + 16 - (size.y - keyboard), 0) if keyboard else 0.0


func _exit_tree() -> void:
	finder.stop()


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
	_drop()
	if reason != "password":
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


func _tell(text: String) -> void:
	Dialog.notice(self, tr("ui.dialog.hint"), text)
