class_name PasswordDialog
extends Modal
## 输密码的框（样稿 mockups/versus/lobby_pass）：加入带锁的房间、房主改密码。取消、确定，不放叉。
## allow_empty 为真时可以是空的（房主改成不设密码）。

signal submitted(text: String)

const WIDTH := 760.0

var edit := LineEdit.new()
var ok: UiButton


static func open(parent: Node, title: String, ok_key := "ui.versus.join", allow_empty := false) -> PasswordDialog:
	var dialog := PasswordDialog.new()
	dialog.close_on_outside = true
	dialog._build(title, ok_key, allow_empty)
	parent.add_child(dialog)
	dialog.edit.grab_focus.call_deferred()
	return dialog


func _build(title: String, ok_key: String, allow_empty: bool) -> void:
	var column := Dialog.frame(self, title, WIDTH)
	column.get_parent().get_parent().emblem_icon = VersusLook.icon("lock")
	edit.name = "Text"
	edit.secret = true
	edit.max_length = 20
	column.add_child(field(edit, "lock", 70))
	column.add_child(Dialog.gap(34))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 40)
	column.add_child(buttons)
	var cancel := UiButton.make("ui.dialog.cancel", &"", Vector2(200, 74), 30)
	cancel.touch_hit = true
	cancel.pressed.connect(close)
	buttons.add_child(cancel)
	ok = UiButton.make(ok_key, &"PrimaryButton", Vector2(200, 74), 30)
	ok.name = "Ok"
	ok.touch_hit = true
	ok.disabled = not allow_empty
	ok.pressed.connect(submit)
	buttons.add_child(ok)
	edit.text_changed.connect(func(text: String): ok.disabled = text == "" and not allow_empty)
	edit.text_submitted.connect(func(_text: String): submit())


func submit() -> void:
	if ok.disabled:
		return
	submitted.emit(edit.text)
	close()


## 多人的几个表单共用的输入框：高一点、字大一点；icon 是左边的图标（没有是 ""）
static func field(input: LineEdit, icon := "", height := 70.0) -> LineEdit:
	input.custom_minimum_size.y = height
	input.size_flags_horizontal = SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 28)
	if icon:
		for state in ["normal", "focus", "read_only"]:
			var box: StyleBox = ThemeDB.get_project_theme().get_stylebox(state, "LineEdit").duplicate()
			box.content_margin_left = 58
			input.add_theme_stylebox_override(state, box)
		var mark := VersusLook.icon_rect(icon, 28, Color(UiStyle.GOLD, 0.8))
		mark.position = Vector2(20, height / 2 - 14)
		mark.size = Vector2(28, 28)
		input.add_child(mark)
	return input
