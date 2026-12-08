class_name AdventureEntry
extends Modal
## 主菜单"冒险"的入口（docs/plans/adventure-mvp-ui.md 4.6，样稿 mockups/adventure/entry_*.png）：有存着的一局时弹的对话框。
## - 能继续：画出这一局的样子（回合、生命、阵容；天赋是 3b 的事），不写"第 N 回合，生命 x/5"；下面"新的一局""继续"。
##   "新的一局"再确认一次"放弃这一局？"（红色的"放弃并开始"，不放叉）。叉在对话框的右上角，点框外也关。
## - 不能继续（RunSave.check 的原因：读不了、来自更新的版本、来自旧版本 old、战斗规则变了）：说明一句，只给"新的一局"（不用再确认）。
## 没有存着的一局时不弹，由 SceneManager 直接开始。

signal continued
signal started

const WIDTH := 1000.0
const PLAY := preload("res://assets/ui/icons/play.png")
const EMBLEM := preload("res://assets/ui/icons/on_engage.png")
const SANS_BOLD := preload("res://assets/fonts/sans_bold.tres")
const SERIF := preload("res://assets/fonts/serif.tres")
const GOLD := Color("ffd98a")

## RunSave.check() 的结果；能继续是 ""
var reason := ""
var info := {}


static func open(parent: Node) -> AdventureEntry:
	var entry := AdventureEntry.new()
	entry.reason = RunSave.check()
	entry.info = RunSave.summary() if entry.reason == "" else {}
	entry._build()
	parent.add_child(entry)
	return entry


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.menu.adventure"), WIDTH)
	var box: Dialog.Box = column.get_parent().get_parent()
	box.emblem_icon = EMBLEM
	box.emblem_tint = Color("ff8a72")
	Dialog.add_close_button(box, close).name = "Close"
	if reason == "":
		column.add_child(_glance())
	else:
		var text := Label.new()
		text.text = "ui.adventure.cannot_" + reason
		text.add_theme_font_size_override("font_size", 30)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(text)
	column.add_child(Dialog.gap(36))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 40)
	column.add_child(buttons)
	var fresh := _button("ui.adventure.new_run", reason != "")
	fresh.name = "NewRun"
	fresh.pressed.connect(_new_run)
	buttons.add_child(fresh)
	if reason == "":
		var go := _button("ui.adventure.continue", true)
		go.name = "Continue"
		go.icon = PLAY
		go.pressed.connect(func():
			close()
			continued.emit())
		buttons.add_child(go)


## 这一局的样子：回合、生命（3 + 2 两排）、阵容的头像
func _glance() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.016, 0.024, 0.063, 0.6)
	style.set_corner_radius_all(6)
	style.border_color = Color(GOLD, 0.25)
	style.set_border_width_all(1)
	style.content_margin_left = 30
	style.content_margin_right = 30
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	var round_box := VBoxContainer.new()
	round_box.alignment = BoxContainer.ALIGNMENT_CENTER
	round_box.add_theme_constant_override("separation", 0)
	var caption := _label(tr("ui.adventure.round"), SERIF, 18, Color(0.95, 0.9, 0.77, 0.75))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_box.add_child(caption)
	var number := HBoxContainer.new()
	number.add_child(_label(str(info.turn), SANS_BOLD, 46, Color.WHITE))
	var total := _label("/%d" % info.rounds, SANS_BOLD, 22, Color(1, 1, 1, 0.55))
	total.size_flags_vertical = SIZE_SHRINK_END
	number.add_child(total)
	round_box.add_child(number)
	row.add_child(round_box)
	row.add_child(_separator())
	var hearts := VBoxContainer.new()
	hearts.alignment = BoxContainer.ALIGNMENT_CENTER
	hearts.add_theme_constant_override("separation", 0)
	var kinds := RunPlaque.hearts(info.life, info.max_life, info.life_cap)
	for part in [kinds.slice(0, 3), kinds.slice(3)]:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 3)
		for kind in part:
			var heart := TextureRect.new()
			heart.texture = RunPlaque.icon_of(kind)
			heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			heart.custom_minimum_size = Vector2(38, 38)
			line.add_child(heart)
		hearts.add_child(line)
	row.add_child(hearts)
	row.add_child(_separator())
	var units := HBoxContainer.new()
	units.alignment = BoxContainer.ALIGNMENT_CENTER
	units.add_theme_constant_override("separation", 8)
	units.size_flags_horizontal = SIZE_EXPAND_FILL
	for unit in info.lineup:
		units.add_child(UnitPortrait.small(unit[0], unit[1], 62))
	row.add_child(units)
	panel.add_child(row)
	return panel


## "新的一局"：存着的一局能继续时先确认一次（放弃并开始是红色的），不能继续时直接开始
func _new_run() -> void:
	if reason == "":
		var dialog := Dialog.confirm(self, tr("ui.adventure.abandon_title"), "", "ui.adventure.abandon", true)
		if not await dialog.closed:
			return
	close()
	started.emit()


func _separator() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(GOLD, 0.25)
	line.custom_minimum_size = Vector2(1, 60)
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	return line


func _button(key: String, primary: bool) -> UiButton:
	var button := UiButton.new()
	button.text = key
	button.custom_minimum_size = Vector2(240, HitButton.PHONE_BUTTON if global_var.touch else 74.0)
	button.add_theme_font_size_override("font_size", 30)
	button.touch_hit = true
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	return button


func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## 点框外关闭
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()
