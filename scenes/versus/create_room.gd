class_name CreateRoom
extends Modal
## 创建房间（样稿 mockups/versus/lobby_create）：几人场（8 / 6）、密码（可以不填），"创建"。
## 样稿里的房间名、端口不放：房间名是"某某的房间"，端口自己找空着的（VersusWsHost）。

signal submitted(players: int, password: String)

const WIDTH := 900.0
const LABEL_W := 130.0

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
	ok.pressed.connect(func():
		submitted.emit([8, 6][players.index()], password.text))
	column.add_child(ok)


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
