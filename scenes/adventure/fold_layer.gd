class_name FoldLayer
extends Modal
## 可以收起的弹窗（选天赋的 TalentLayer、特殊事件的 EventLayer 共用；docs/plans/talent-popup.md 4.1，没有样稿）：整屏压暗的一层，盖在备战页面上。
## - 左上角标题（和页面左上角的返回同一个位置），旁边一行小字（第几次天赋、第几回合）；
## - 右下角主按钮的位置是"收起"（盖在页面的主按钮上，同样大小，跟着它挪），点压暗的空白处（不在卡和内容上，见 _keeps）、Esc 也是；
##   收起就是关掉这一层，状态不变；
## - 右上角的齿轮还在最上面（盖在页面的齿轮上，打开页面的同一个菜单）。
## 卡怎么摆、怎么动由子类做（show_state、_layout 接在这里的后面）。数都问 RunState，这里只排。

## 压暗的底色
const DIM := Color(0.016, 0.024, 0.063, 0.9)
## 卡（天赋卡、事件卡一样大）的高是屏幕的几成；两边至少留的空；卡之间、卡和内容之间的空（PC、手机：天赋卡的叉的点击范围在牌外，
## 手机上留够 110）；天赋卡下面盖着的那张往右下错开多少
const CARD_HEIGHT := 0.5
const SIDE := 40.0
const GAP := {false: 90.0, true: 110.0}
const UNDER := 24.0

var state: RunState
## 右下角的"收起"（盖在 main 上）
var fold_button := UiButton.new()
## 页面的主按钮："收起"按它的位置和大小摆
var main: Control
var _head := HBoxContainer.new()
## 标题旁边那一行小字
var _sub := Label.new()


## 卡的大小：高是屏幕的一半，宽按天赋卡的比例；安全区里放不下三张（加上卡之间的空、盖着的那张错开的）时按宽缩小
static func card_size(view: Vector2, safe: Dictionary, touch: bool) -> Vector2:
	var room: float = view.x - safe.left - safe.right - 2 * SIDE - 2 * float(GAP[touch]) - UNDER
	var h := minf(view.y * CARD_HEIGHT, room / (3 * TalentCard.ASPECT))
	return Vector2(h * TalentCard.ASPECT, h)


## 打开（子类的 open 新建之后调）：盖在 page 上，标题是 title（翻译 key）；main 是页面的主按钮，open_menu 是齿轮打开的菜单
func _open(page: Control, state_: RunState, main_: Control, open_menu: Callable, title: String) -> void:
	state = state_
	main = main_
	_build(title)
	page.add_child(self)
	GameMenu.add_gear(self, open_menu)
	show_state(state_)


## 按现在的状态重画（子类实现）
func show_state(_state: RunState, _events: Array = []) -> void:
	pass


func _build(title: String) -> void:
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	_head.add_theme_constant_override("separation", 22)
	_head.add_child(UiLabel.title(title, 46))
	_sub.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	_sub.add_theme_font_override("font", UiStyle.SANS_MEDIUM)
	_sub.add_theme_font_size_override("font_size", 28)
	_sub.add_theme_color_override("font_color", Color(1, 0.94, 0.84, 0.75))
	_sub.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(_sub)
	add_child(_head)
	_build_content()
	fold_button.name = "Fold"
	fold_button.text = "ui.adventure.fold"
	fold_button.touch_hit = true
	fold_button.pressed.connect(close)
	add_child(fold_button)
	# 页面重新布局之后主按钮会挪（它在战斗区的容器里，容器下一帧才排）："收起"跟着它
	resized.connect(_queue_layout)
	if main:
		main.item_rect_changed.connect(_queue_layout)
		main.get_parent().item_rect_changed.connect(_queue_layout)


## 标题之后、"收起"之前加的东西（子类按需要）
func _build_content() -> void:
	pass


func _ready() -> void:
	_queue_layout()


func _queue_layout() -> void:
	_layout.call_deferred()


## 齿轮、收起放到最上面（加了卡之后）
func _raise_controls() -> void:
	move_child(fold_button, -1)
	var gear := get_node_or_null("Gear")
	if gear:
		move_child(gear, -1)


## 点压暗的空白处是收起
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and not _keeps(event.position):
		close()


## 点在 p（这一层的坐标）不收起：在卡和内容上（子类按自己的摆法给）
func _keeps(_p: Vector2) -> bool:
	return false


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), DIM)


## 标题在左上角，收起在页面主按钮的位置；子类接着摆卡（先调这里）
func _layout() -> void:
	var safe := SafeArea.margins(get_viewport())
	_head.position = Vector2(safe.left + GameMenu.GEAR_INSET.x, HitButton.top_inset() + safe.top)
	_head.size = _head.get_combined_minimum_size()
	if is_instance_valid(main):
		var rect := main.get_global_rect()
		fold_button.position = rect.position - global_position
		fold_button.size = rect.size
		fold_button.add_theme_font_size_override("font_size", main.get_theme_font_size("font_size"))
