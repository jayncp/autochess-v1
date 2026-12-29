class_name VersusOut
extends Modal
## 自己出局了（样稿 mockups/versus/battle_out）：这一回合的战斗都结束之后弹在战斗页上，第几名，"退出房间"和"观战"。
## 关掉（Esc、返回手势）就是观战。

signal watch
signal leave_room


static func open(parent: Node, rank: int) -> VersusOut:
	var box := VersusOut.new()
	box.name = "VersusOut"
	box._build(rank)
	parent.add_child(box)
	return box


func _build(rank: int) -> void:
	var column := Dialog.frame(self, "", 700)
	for child in column.get_children().slice(0, 2):  # 没有标题
		column.remove_child(child)
		child.queue_free()
	var frame: Dialog.Box = column.get_parent().get_parent()
	frame.emblem_icon = VersusLook.icon("skull")
	var line := VersusLook.row(22)
	line.name = "Rank"
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	var words := tr("ui.versus.rank").split("%d")
	for part in [[words[0].strip_edges(), 46], [str(rank), 110], [words[1].strip_edges(), 46]]:
		var label := UiLabel.make(part[0], UiStyle.SERIF_HEAVY, part[1], Color("cfd8ea"))
		label.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(label)
	column.add_child(line)
	column.add_child(Dialog.gap(30))
	var buttons := VersusLook.row(40)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var quit := UiButton.make("ui.versus.leave", &"", Vector2(220, HitButton.PHONE_BUTTON), 30)
	quit.name = "Leave"
	quit.pressed.connect(func(): leave_room.emit())
	var go := UiButton.make("ui.versus.watchers", &"PrimaryButton", Vector2(220, HitButton.PHONE_BUTTON), 30)
	go.name = "Watch"
	go.icon = VersusLook.icon("eye")
	go.add_theme_constant_override("icon_max_width", 32)
	go.add_theme_constant_override("h_separation", 10)
	go.pressed.connect(close)
	for button in [quit, go]:
		button.touch_hit = true
		button.focus_mode = FOCUS_NONE
		buttons.add_child(button)
	column.add_child(buttons)


func close() -> void:
	watch.emit()
	super()
