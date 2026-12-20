class_name UpdateNotesPanel
extends Modal
## 更新公告（docs/design/ui.md 6.11）：主菜单右上角的按钮、设置页最下面的版本号打开，盖在页面上。手机和电脑同一个排法。
## 外框同对话框（顶上菱形里是卷轴），标题"更新公告"，右上角叉，点框外、Esc、手机的返回手势关。
## 左边是版本的目录（版本号和日期，新的在上；选中的是金框淡金底，同筛选的勾选块），右边是选中这一版的内容：
## 提醒（红边的一块，最上面）、各组（类型的名字是小标题，每条一行、前面一个点，[b] 是强调），放不下时右边上下滚动。
## 打开时选最新的一版；打开就算看过（UpdateNotes.mark_seen，主菜单按钮上的红点没了）。数据见 UpdateNotes。

const WIDTH := 1500.0
## 目录和内容那一块的高
const HEIGHT := 640.0
const LIST_WIDTH := 260.0
const GAP := 40.0
## 内容右边留给滚动条的空
const SCROLL_GAP := 28.0
## 目录里一项的高：PC、手机（手机上整项就是点击范围，110）
const ITEM_HEIGHT := {false: 88.0, true: HitButton.HIT}
const ITEM_SEPARATION := 12
const ICON := preload("res://assets/ui/icons/notes.png")
## 提醒那一块的边和字
const NOTICE_LINE := Color("ff8a72")
const NOTICE_TEXT := Color("ffc9bd")
## 每条前面的点：半径、离文字多远
const BULLET := 5.0
const BULLET_WIDTH := 30.0

## 选中的是第几项（UpdateNotes.entries 的下标）
var selected := -1
var _list := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _content := VBoxContainer.new()


static func open(parent: Node) -> UpdateNotesPanel:
	var panel := UpdateNotesPanel.new()
	panel.name = "UpdateNotes"
	panel.close_on_outside = true
	panel._build()
	parent.add_child(panel)
	UpdateNotes.mark_seen()
	return panel


## 选一版：目录里这一项亮起来，右边换成它的内容、滚回最上面
func select(index: int) -> void:
	selected = index
	# 按 button_pressed 设（ButtonGroup 才会放开别的项）；它只发 toggled，不发 pressed，不会再调回这里
	(_list.get_child(index) as Button).button_pressed = true
	for child in _content.get_children():
		_content.remove_child(child)
		child.free()
	_fill(UpdateNotes.entries()[index])
	_scroll.scroll_vertical = 0


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.update_notes.title"), WIDTH)
	var box: Dialog.Box = column.get_parent().get_parent()
	box.emblem_icon = ICON
	Dialog.add_close_button(box, close).name = "Close"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(GAP))
	row.custom_minimum_size.y = HEIGHT
	column.add_child(row)

	# 左边：版本的目录，多了也上下滚动
	var list_scroll := ScrollContainer.new()
	list_scroll.name = "ListScroll"
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.custom_minimum_size.x = LIST_WIDTH
	_list.name = "List"
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", ITEM_SEPARATION)
	list_scroll.add_child(_list)
	row.add_child(list_scroll)
	var rule := ColorRect.new()
	rule.color = Color(UiStyle.GOLD, 0.2)
	rule.custom_minimum_size.x = 1
	rule.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(rule)

	# 右边：这一版的内容，放不下时上下滚动（右边给滚动条留空）
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", int(SCROLL_GAP))
	_content.name = "Content"
	_content.size_flags_horizontal = SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 0)
	margin.add_child(_content)
	_scroll.add_child(margin)
	row.add_child(_scroll)

	var group := ButtonGroup.new()
	for i in UpdateNotes.entries().size():
		_list.add_child(_item(i, group))
	if not UpdateNotes.entries().is_empty():
		select(0)


## 目录里的一项：版本号（宋体）和日期（小字），单选；选中时是筛选勾选块的金框淡金底
func _item(index: int, group: ButtonGroup) -> Button:
	var entry: Dictionary = UpdateNotes.entries()[index]
	var button := Button.new()
	button.name = "Item%d" % index
	button.theme_type_variation = &"FilterCheck"
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = FOCUS_NONE
	button.custom_minimum_size.y = ITEM_HEIGHT[global_var.touch]
	button.pressed.connect(select.bind(index))
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.mouse_filter = MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	lines.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	lines.offset_left = 22
	lines.add_child(UiLabel.make(entry.version, UiStyle.SERIF_HEAVY, 32, Color.WHITE))
	lines.add_child(UiLabel.make(entry.date, UiStyle.SANS, 22, Color(1, 0.94, 0.84, 0.65)))
	button.add_child(lines)
	return button


## 右边的内容：提醒（有才有）、各组的小标题和每一条
func _fill(entry: Dictionary) -> void:
	if entry.has("notice"):
		var notice := TilePanel.new()
		notice.name = "Notice"
		notice.line = NOTICE_LINE
		notice.margins = Vector2(26, 16)
		var text := UiLabel.make(entry.notice, UiStyle.SANS_BOLD, 28, NOTICE_TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notice.add_child(text)
		_content.add_child(notice)
		_content.add_child(Dialog.gap(30))
	for i in entry.groups.size():
		var group: Dictionary = entry.groups[i]
		if i > 0:
			_content.add_child(Dialog.gap(26))
		var heading := Label.new()
		heading.name = "Group%d" % i
		heading.theme_type_variation = &"GroupLabel"
		heading.add_theme_font_size_override("font_size", 28)
		heading.text = tr(UpdateNotes.KIND_KEY + group.type)
		heading.mouse_filter = MOUSE_FILTER_IGNORE
		_content.add_child(heading)
		_content.add_child(Dialog.gap(8))
		for item in group.items:
			_content.add_child(_line(item))


## 一条：前面一个金色的点（和第一行字对齐），后面是文字（[b] 是强调，同说明文字），长了折行；下面留一点空
func _line(text: String) -> MarginContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 0)
	var bullet := Control.new()
	bullet.mouse_filter = MOUSE_FILTER_IGNORE
	bullet.custom_minimum_size = Vector2(BULLET_WIDTH, UiStyle.SANS.get_height(30))
	bullet.size_flags_vertical = SIZE_SHRINK_BEGIN
	bullet.draw.connect(func(): bullet.draw_circle(Vector2(BULLET + 4, bullet.size.y / 2), BULLET, UiStyle.GOLD, true, -1, true))
	line.add_child(bullet)
	var prose := UiLabel.prose(text)
	prose.name = "Text"
	prose.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(prose)
	var spaced := MarginContainer.new()
	spaced.mouse_filter = MOUSE_FILTER_IGNORE
	spaced.add_theme_constant_override("margin_bottom", 2)
	spaced.add_child(line)
	return spaced
