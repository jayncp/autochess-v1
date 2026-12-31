class_name GameMenu
extends Modal
## 齿轮菜单：页面右上角的齿轮打开（图鉴、关卡选择、闯关布阵、科研模式、战斗、冒险的各页面、对局记录；主菜单和设置页面没有）。
## 屏幕中间的对话框（Dialog.frame，顶上菱形里是齿轮），右上角叉、点框外关闭；没有别的面板时 Esc / 返回手势也打开它（SceneManager）。
## 项目：继续（金色，关掉菜单）、阵容码（闯关布阵、冒险的备战页面由页面加：add_lineup_code）、
## 设置（盖在页面上面打开，这时菜单藏起来，关掉设置回到菜单；紧凑模式在设置里，关掉时页面按新的值重新布局：settings_closed）、
## 退出（回上一页，由页面接 back_pressed；冒险模式写"保存并退出"，图标是存盘，结算页写"主菜单"）。
## 用法：页面 _ready 里 GameMenu.add_gear(self, open_menu)；open_menu 里 GameMenu.open(self).back_pressed.connect(...)，
## 页面的 open_menu 也给 SceneManager 的 Esc 用

signal back_pressed
## 盖着的设置关掉了：页面按新的设置刷新（紧凑模式重新布局，关卡选择刷新通关记录）
signal settings_closed

const WIDTH := 620.0
const ITEM_WIDTH := 440.0
const ITEM_HEIGHT := {false: 76.0, true: 96.0}
const GEAR := preload("res://assets/ui/icons/gear.png")
const PLAY := preload("res://assets/ui/icons/play.png")
const BACK := preload("res://assets/ui/icons/back.png")
const CODE := preload("res://assets/ui/icons/code.png")
## 齿轮按钮：边长、离屏幕右边和上边（和左上角的返回对称；手机上离上边见 HitButton.top_inset）
const GEAR_SIZE := 66.0
const GEAR_INSET := Vector2(25, 16)


## 一列大按钮（阵容码由页面另加，插在设置前面）
var _items := VBoxContainer.new()


## back_key、back_icon 是"退出"那一项写什么、用什么图标
static func open(parent: Node, back_key := "ui.game_menu.exit", back_icon: Texture2D = BACK) -> GameMenu:
	var menu := GameMenu.new()
	menu.close_on_outside = true
	menu._build(back_key, back_icon)
	parent.add_child(menu)
	return menu


## 右上角的齿轮：每个页面位置相同，在安全区里面；手机上点击范围扩到 HitButton.HIT
static func add_gear(page: Control, on_press: Callable) -> Button:
	var button := corner_button(page, GEAR, on_press)
	button.name = "Gear"
	return button


## 页面右上角一个只有图标的按钮，位置和大小同齿轮（主菜单没有齿轮，这个位置是更新公告的按钮）
static func corner_button(page: Control, icon: Texture2D, on_press: Callable) -> Button:
	var button := HitButton.make(icon, GEAR_SIZE)
	var safe := SafeArea.margins(page.get_viewport())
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
	var layer := SettingsScene.open_overlay(get_parent())
	visible = false
	layer.tree_exited.connect(func():
		if is_instance_valid(self):
			visible = true
		settings_closed.emit())
	return layer


## "阵容码"（闯关布阵、冒险的备战页面）：插在设置前面，点了关掉菜单、打开阵容码面板（只能导出，只有我方）。
## lineup 是我方场上的阵容（BattleSim 的格式，可以带加成的标签：阵容码不带，面板上提示）；场上没有牌时灰着
func add_lineup_code(lineup: Array) -> UiButton:
	var parent := get_parent()
	var item := add_item("ui.game_menu.lineup_code", CODE, func(): LineupCodePanel.open(parent, {2: lineup}, 2, false))
	item.disabled = lineup.is_empty()
	return item


## 页面另加的一项（冒险、闯关的阵容码，多人的房间管理）：插在设置前面，点了先关掉菜单
func add_item(key: String, icon: Texture2D, action: Callable) -> UiButton:
	var item := _item(key, icon, func():
		close()
		action.call())
	_items.add_child(item)
	_items.move_child(item, _items.get_node("Settings").get_index())
	return item


func _build(back_key: String, back_icon: Texture2D) -> void:
	var column := Dialog.frame(self, tr("ui.game_menu.title"), WIDTH)
	var box: Dialog.Box = column.get_parent().get_parent()
	box.emblem_icon = GEAR
	Dialog.add_close_button(box, close)
	_items.add_theme_constant_override("separation", 18)
	_items.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(Dialog.gap(8))
	column.add_child(_items)
	_items.add_child(_item("ui.game_menu.continue", PLAY, close, true))
	_items.add_child(_item("ui.menu.settings", GEAR, open_settings))
	_items.add_child(_item(back_key, back_icon, func():
		close()
		back_pressed.emit()))


## 一个大按钮：图标加文字
func _item(key: String, icon: Texture2D, action: Callable, primary := false) -> UiButton:
	var button := UiButton.make(key, &"PrimaryButton" if primary else &"", Vector2(ITEM_WIDTH, ITEM_HEIGHT[global_var.touch]), 30)
	button.name = key.get_slice(".", 2).capitalize().replace(" ", "")
	button.icon = icon
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", 32)
	button.add_theme_constant_override("h_separation", 18)
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(action)
	return button
