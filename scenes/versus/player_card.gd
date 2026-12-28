class_name PlayerCard
extends Modal
## 我的名片（样稿 mockups/versus/lobby_who）：改名字（最多 6 个汉字的宽度，超了的打不进去）、从自己有的卡图里选头像（角色卡的原画和自己有的皮肤，
## 八个一行，上下滚）。点"确定"才存进设置（GameSettings.set_player）。

signal saved

const WIDTH := 1040.0
const COLUMNS := 8
const FACE := 88.0
const GAP := {false: 14, true: 22}
## 头像那一块露出几行多一点（看得出能滚）
const ROWS := 2.55

var edit := LineEdit.new()
var avatar := ""
## 头像 -> 那一格
var picks := {}


static func open(parent: Node) -> PlayerCard:
	var dialog := PlayerCard.new()
	dialog.close_on_outside = true
	dialog._build()
	parent.add_child(dialog)
	return dialog


func _build() -> void:
	avatar = GameSettings.player_avatar
	var column := Dialog.frame(self, tr("ui.versus.my_card"), WIDTH if not global_var.touch else WIDTH + 70)
	column.get_parent().get_parent().emblem_icon = VersusLook.icon("user")
	Dialog.add_close_button(column.get_parent().get_parent(), close).name = "Close"
	edit.name = "NameEdit"
	edit.text = GameSettings.player_name
	edit.text_changed.connect(func(text: String):
		var fitted := GameSettings.fit_name(text) if GameSettings.name_width(text) > GameSettings.NAME_WIDTH else text
		if fitted != text:
			var at := edit.caret_column
			edit.text = fitted
			edit.caret_column = mini(at, fitted.length()))
	column.add_child(CreateRoom.form_row("ui.versus.name", PasswordDialog.field(edit)))
	column.add_child(Dialog.gap(22))
	var gap: int = GAP[global_var.touch]
	var scroll := ScrollContainer.new()
	scroll.name = "Avatars"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * (FACE + gap) + 28, ROWS * (FACE + gap))
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.mouse_filter = MOUSE_FILTER_PASS
	grid.add_theme_constant_override("h_separation", gap)
	grid.add_theme_constant_override("v_separation", gap)
	# 用着的排在第一个，打开就看得到
	var all := GameSettings.avatars()
	all.erase(avatar)
	for id in [avatar] + all:
		var pick := Pick.new(id)
		pick.on = id == avatar
		pick.pressed.connect(choose.bind(id))
		grid.add_child(pick)
		picks[id] = pick
	# 选着的一圈光画在格子外面，四边留一点
	var margin := MarginContainer.new()
	margin.mouse_filter = MOUSE_FILTER_PASS
	for edge in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 6)
	margin.add_child(grid)
	scroll.add_child(margin)
	column.add_child(CreateRoom.form_row("ui.versus.avatar", scroll))
	column.add_child(Dialog.gap(30))
	var ok := UiButton.make("ui.dialog.confirm", &"PrimaryButton", Vector2(220, 78), 30)
	ok.name = "Ok"
	ok.touch_hit = true
	ok.size_flags_horizontal = SIZE_SHRINK_CENTER
	ok.pressed.connect(func():
		GameSettings.set_player(edit.text, avatar)
		saved.emit()
		close())
	column.add_child(ok)


func choose(id: String) -> void:
	if picks.has(avatar):
		picks[avatar].on = false
	avatar = id
	picks[id].on = true


## 一个头像：圆的，选着的一圈金光
class Pick extends Button:
	var on := false:
		set(value):
			on = value
			queue_redraw()
	var _face: VersusFace

	func _init(id: String) -> void:
		custom_minimum_size = Vector2.ONE * FACE
		flat = true
		focus_mode = FOCUS_NONE
		mouse_filter = MOUSE_FILTER_PASS
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		_face = VersusFace.make(id, FACE, -1)
		_face.size = Vector2.ONE * FACE
		add_child(_face)

	func _draw() -> void:
		if on:
			var c := size / 2
			draw_circle(c, FACE / 2 + 5, Color(1, 0.85, 0.54, 0.35), true, -1, true)
			draw_circle(c, FACE / 2 + 2, UiStyle.GOLD, true, -1, true)
