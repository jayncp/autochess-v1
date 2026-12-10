class_name TilePanel
extends PanelContainer
## 一块底板（单人模式的选择框里的块、对局记录的一行、一局的页面里的一行）：深色的底、淡金的边，四周留 margins。
## clickable 时整块能点：悬停金边、底亮一点；按下和松开在同一处（挪动不超过 DRAG）才算点一下，发 pressed
## （在滚动的列表里拖动是滚动：事件照样往上传给滚动的那一层）。里面的按钮各管各的；里面能点开细看的头像（UnitPortrait.unit）
## 点了盖上一层细看面板，这时松开不算点这一块（这一块自己在一层里时，比如单人模式的选择框，只看它上面有没有别的层）。

signal pressed

const GOLD := Color("ffd98a")
## 按下之后挪动超过这么多就不算点一下
const DRAG := 14.0

var clickable := false:
	set(value):
		clickable = value
		_style()
## 里面的内容离边多远（左右、上下）
var margins := Vector2(30, 24):
	set(value):
		margins = value
		_style()
## 边的颜色（不亮时的透明度另算）
var line := GOLD:
	set(value):
		line = value
		_style()
var _hover := false
var _press_at := Vector2.INF


func _init() -> void:
	mouse_filter = MOUSE_FILTER_PASS
	_style()
	mouse_entered.connect(func():
		_hover = true
		_style())
	mouse_exited.connect(func():
		_hover = false
		_press_at = Vector2.INF
		_style())


func _style() -> void:
	var lit := clickable and _hover
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.07, 0.15, 0.95) if lit else Color(0.03, 0.04, 0.1, 0.85)
	box.set_corner_radius_all(8)
	box.border_color = line if lit else Color(line, 0.3)
	box.set_border_width_all(2 if lit else 1)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_content_margin(side, margins.x)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		box.set_content_margin(side, margins.y)
	add_theme_stylebox_override("panel", box)
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if clickable else CURSOR_ARROW


func _gui_input(event: InputEvent) -> void:
	if not clickable or not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_press_at = event.global_position
	elif _press_at != Vector2.INF:
		var moved: float = event.global_position.distance_to(_press_at)
		_press_at = Vector2.INF
		if moved <= DRAG and get_global_rect().has_point(event.global_position) and not _covered():
			pressed.emit()


## 上面盖着一层（不是这一块所在的那一层，比如点头像刚打开的细看面板）
func _covered() -> bool:
	var top := Modal.top(get_tree())
	return top != null and not top.is_ancestor_of(self)
