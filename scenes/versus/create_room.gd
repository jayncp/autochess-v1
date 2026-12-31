class_name CreateRoom
extends Modal
## 创建房间（样稿 mockups/versus/online_create）：联机（局域网 / 线上，记着上次选的；没设置线上服务时线上灰着）、几人场（8 / 6）、密码（可以不填），"创建"。
## 线上的要等服务答应了（RelayWait），没成说一句，留在这一页。
## 样稿里的房间名、端口不放：房间名是"某某的房间"，端口自己找空着的（VersusWsHost）。

## 房间建好了
signal made(session: VersusSession)

const WIDTH := 900.0
const LABEL_W := 130.0

var mode: SegmentBar
var players: SegmentBar
var password := LineEdit.new()


static func open(parent: Node) -> CreateRoom:
	var dialog := CreateRoom.new()
	dialog.close_on_outside = true
	dialog._build()
	parent.add_child(dialog)
	return dialog


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.versus.create"), WIDTH)
	column.get_parent().get_parent().emblem_icon = VersusLook.icon("plus")
	Dialog.add_close_button(column.get_parent().get_parent(), close).name = "Close"
	var set_up := GameSettings.relay_state() != "none"
	mode = SegmentBar.make(["ui.versus.lan", "ui.versus.online"], 1 if set_up and GameSettings.create_mode == "online" else 0, 70.0)
	mode.name = "Mode"
	for button in mode.buttons:
		button.custom_minimum_size.x = 150
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.add_child(mode)
	if not set_up:
		mode.buttons[1].disabled = true
		mode.buttons[1].mouse_default_cursor_shape = CURSOR_ARROW
		var hint := UiLabel.make("ui.versus.online_unset", UiStyle.SANS_MEDIUM, 21, Color(1, 1, 1, 0.5))
		hint.name = "Unset"
		row.add_child(hint)
	column.add_child(form_row("ui.versus.net_mode", row))
	column.add_child(Dialog.gap(26))
	players = SegmentBar.make(["ui.versus.eight", "ui.versus.six"], 0, 70.0)
	for button in players.buttons:
		button.custom_minimum_size.x = 150
	column.add_child(form_row("ui.versus.player_count", players))
	column.add_child(Dialog.gap(26))
	password.name = "Password"
	password.max_length = 20
	password.placeholder_text = "ui.versus.no_password"
	column.add_child(form_row("ui.versus.password", PasswordDialog.field(password, "lock")))
	column.add_child(Dialog.gap(36))
	var ok := UiButton.make("ui.versus.create_ok", &"PrimaryButton", Vector2(220, 78), 30)
	ok.name = "Ok"
	ok.touch_hit = true
	ok.size_flags_horizontal = SIZE_SHRINK_CENTER
	ok.pressed.connect(submit)
	column.add_child(ok)


func submit() -> void:
	GameSettings.create_mode = GameSettings.ROOM_MODES[mode.index()]
	GameSettings.save()
	var count: int = [8, 6][players.index()]
	if mode.index() == 0:
		made.emit(VersusSession.create(count, password.text))
		return
	var wait := RelayWait.open(self, VersusSession.create(count, password.text, GameSettings.relay_server()))
	wait.opened.connect(func(session: VersusSession): made.emit(session))
	wait.failed.connect(func(error: String): Dialog.notice(self, tr("ui.dialog.hint"), NetHint.relay_why(error)))


## 表单的一行：左边右对齐的名称，右边控件（名片、创建房间共用）
static func form_row(key: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	var label := UiLabel.make(key, UiStyle.SERIF_HEAVY, 28, Color("ffe7a8"))
	label.custom_minimum_size = Vector2(LABEL_W, 70)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = SIZE_SHRINK_BEGIN
	row.add_child(label)
	row.add_child(control)
	return row
