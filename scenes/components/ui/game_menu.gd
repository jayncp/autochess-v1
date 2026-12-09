class_name GameMenu
extends Modal
## 齿轮菜单：页面右上角的齿轮打开（图鉴、关卡选择、闯关布阵、科研模式、战斗；主菜单和设置页面没有）。
## 屏幕中间的对话框（Dialog.frame，顶上菱形里是齿轮），右上角叉、点框外关闭；没有别的面板时 Esc / 返回手势也打开它（SceneManager）。
## 项目：继续（金色，关掉菜单）、紧凑模式（开关，只在有队列的页面：闯关布阵、科研模式、战斗；切了立刻生效、立刻保存）、
## 设置（盖在页面上面打开，这时菜单藏起来，关掉设置回到菜单）、页面自己加的项（extra，冒险模式调试版的"加 50 金币"）、
## 返回（回上一页，由页面接 back_pressed；冒险模式写"保存并退出"，图标是存盘）。
## 用法：页面 _ready 里 GameMenu.add_gear(self, open_menu)；open_menu 里 GameMenu.open(self).back_pressed.connect(...)，
## 页面的 open_menu 也给 SceneManager 的 Esc 用

signal back_pressed
## 切了紧凑模式（已经存进设置）：页面按新的值重新布局
signal compact_changed
## 盖着的设置关掉了（关卡选择用来刷新通关记录）
signal settings_closed

const WIDTH := 620.0
const ITEM_WIDTH := 440.0
const ITEM_HEIGHT := {false: 76.0, true: 96.0}
const GEAR := preload("res://assets/ui/icons/gear.png")
const PLAY := preload("res://assets/ui/icons/play.png")
const BACK := preload("res://assets/ui/icons/back.png")
## 齿轮按钮：边长、离屏幕右边和上边（和左上角的返回对称；手机上离上边见 HitButton.top_inset）
const GEAR_SIZE := 66.0
const GEAR_INSET := Vector2(25, 16)


## extra：设置和返回之间多加的项，每项 [翻译 key, 图标, 点了做什么]（点了先关菜单）；back_key、back_icon 是"返回"那一项写什么、用什么图标
static func open(parent: Node, compact_item := false, pause_below_ := false, extra: Array = [], back_key := "ui.common.back",
		back_icon: Texture2D = BACK) -> GameMenu:
	var menu := GameMenu.new()
	menu.pause_below = pause_below_
	menu._build(compact_item, extra, back_key, back_icon)
	parent.add_child(menu)
	return menu


## 右上角的齿轮：每个页面位置相同，在安全区里面；手机上点击范围扩到 HitButton.HIT
static func add_gear(page: Control, on_press: Callable) -> Button:
	var button := HitButton.make(GEAR, GEAR_SIZE)
	var safe := SafeArea.margins(page.get_viewport())
	button.name = "Gear"
	button.set_anchors_preset(PRESET_TOP_RIGHT)
	button.offset_left = -GEAR_INSET.x - safe.right - GEAR_SIZE
	button.offset_right = -GEAR_INSET.x - safe.right
	button.offset_top = HitButton.top_inset() + safe.top
	button.offset_bottom = HitButton.top_inset() + safe.top + GEAR_SIZE
	button.pressed.connect(on_press)
	page.add_child(button)
	return button


## 盖着的设置（从菜单的"设置"打开）：和菜单同一层级，菜单先藏起来，设置关掉后再出现
func open_settings() -> Modal:
	var layer := SettingsScene.open_overlay(get_parent(), pause_below)
	visible = false
	layer.tree_exited.connect(func():
		if is_instance_valid(self):
			visible = true
		settings_closed.emit())
	return layer


## 紧凑模式：存进设置，页面重新布局
func set_compact(on: bool) -> void:
	GameSettings.compact = on
	GameSettings.save()
	var item := find_child("Compact", true, false) as Button
	if item:
		item.icon = item.get_theme_icon("checked" if on else "unchecked", "CheckButton")
	compact_changed.emit()


func _build(compact_item: bool, extra: Array, back_key: String, back_icon: Texture2D) -> void:
	var column := Dialog.frame(self, tr("ui.game_menu.title"), WIDTH)
	var box: Dialog.Box = column.get_parent().get_parent()
	box.emblem_icon = GEAR
	Dialog.add_close_button(box, close)
	var items := VBoxContainer.new()
	items.add_theme_constant_override("separation", 18)
	items.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(Dialog.gap(8))
	column.add_child(items)
	items.add_child(_item("ui.game_menu.continue", PLAY, close, true))
	if compact_item:
		# 开关画在右边（主题里 CheckButton 的图标），按钮本身不保持按下的样子
		var compact := _item("ui.board.compact", null, func(): set_compact(not GameSettings.compact))
		compact.icon = compact.get_theme_icon("checked" if GameSettings.compact else "unchecked", "CheckButton")
		compact.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		compact.add_theme_constant_override("icon_max_width", 0)
		items.add_child(compact)
	items.add_child(_item("ui.menu.settings", GEAR, open_settings))
	for entry in extra:
		items.add_child(_item(entry[0], entry[1], func():
			close()
			entry[2].call()))
	items.add_child(_item(back_key, back_icon, func():
		close()
		back_pressed.emit()))


## 一个大按钮：图标加文字
func _item(key: String, icon: Texture2D, action: Callable, primary := false) -> UiButton:
	var button := UiButton.new()
	button.name = key.get_slice(".", 2).capitalize().replace(" ", "")
	button.text = key
	button.icon = icon
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", 32)
	button.add_theme_constant_override("h_separation", 18)
	button.custom_minimum_size = Vector2(ITEM_WIDTH, ITEM_HEIGHT[global_var.touch])
	button.add_theme_font_size_override("font_size", 30)
	button.focus_mode = FOCUS_NONE
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	button.pressed.connect(action)
	return button


## 点框外关闭
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()
