class_name JoinRoom
extends Modal
## 加入房间（样稿 mockups/versus/lobby_join）：局域网里找到的房间一列、手动填地址和端口、"加入"。
## 这一期只有样子：找房间、连接都是第 5 期接上，所以那一列是空的，"加入"灰着。

const WIDTH := 1240.0
## 房间那一列的高（四行）
const LIST_H := 330.0
const PORT := "7777"

var address := LineEdit.new()
var port := LineEdit.new()
var ok: UiButton


static func open(parent: Node) -> JoinRoom:
	var dialog := JoinRoom.new()
	dialog.close_on_outside = true
	dialog._build()
	parent.add_child(dialog)
	return dialog


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.versus.join_room"), WIDTH)
	column.get_parent().get_parent().emblem_icon = VersusLook.icon("chain")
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
	var empty := Control.new()
	empty.name = "Rooms"
	empty.custom_minimum_size.y = LIST_H
	empty.mouse_filter = MOUSE_FILTER_IGNORE
	empty.draw.connect(func(): UiDraw.dashed_rect(empty, Rect2(Vector2.ZERO, empty.size).grow(-1), Color(UiStyle.GOLD, 0.25), 2, 10))
	column.add_child(empty)
	column.add_child(Dialog.gap(22))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	address.name = "Address"
	address.placeholder_text = "ui.versus.address"
	row.add_child(PasswordDialog.field(address))
	port.name = "Port"
	port.text = PORT
	port.max_length = 5
	PasswordDialog.field(port)
	port.size_flags_horizontal = SIZE_FILL
	port.custom_minimum_size.x = 170
	row.add_child(port)
	ok = UiButton.make("ui.versus.join", &"PrimaryButton", Vector2(150, 70), 28)
	ok.name = "Ok"
	ok.touch_hit = true
	ok.disabled = true
	row.add_child(ok)
	column.add_child(row)
