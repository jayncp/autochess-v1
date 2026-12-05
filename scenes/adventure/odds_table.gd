class_name OddsTable
extends Modal
## 商店概率表（docs/plans/shop-build-ui.md 3.3，样稿 mockups/shop/odds_*.png）：点经济区的"等级 + 经验条"那一块弹出，
## 挂在那一块下面、尖角指着它，那一块留在暗层上面发亮。每行一个等级：上场人数、1–5★ 的概率、升到下一级要的经验（7 级写满级）；
## 当前级金色底、下一级蓝色底，各带一个小标签；0% 淡掉。右上角叉、点框外关闭。数都问 RunState（概率按权重放大到 100%）。

const SANS := preload("res://assets/fonts/sans_bold.tres")
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const SERIF := preload("res://assets/fonts/serif_heavy.tres")
const GOLD := Color("ffd98a")
const STAR_COLORS: Array[Color] = [Color("c4cbd4"), Color("e8b878"), Color("f4f8ff"), Color("ffd84a"), Color("c58aff")]
const TIP := 11.0
## 字号、行高、每列的宽：PC、手机
const FONT := {false: 22, true: 26}
const ROW := {false: 46.0, true: 54.0}
const COLUMNS := {false: [150.0, 80.0, 86.0, 86.0, 86.0, 86.0, 86.0, 120.0], true: [170.0, 92.0, 100.0, 100.0, 100.0, 100.0, 100.0, 140.0]}

var _panel := PanelContainer.new()
var _block: Control
var _tip_x := 0.0


## 打开：state 给数，block 是被点的"等级 + 经验条"那一块（挂在它下面）
static func open(parent: Control, state: RunState, block: Control) -> OddsTable:
	var table := OddsTable.new()
	table._block = block
	table._build(state)
	parent.add_child(table)
	table._place.call_deferred()
	return table


func _build(state: RunState) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.027, 0.063, 0.45)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.2, 0.98)
	box.border_color = Color(1, 0.851, 0.541, 0.6)
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 24
	box.set_content_margin_all(26)
	box.content_margin_left = 30
	box.content_margin_right = 30
	_panel.add_theme_stylebox_override("panel", box)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	_panel.draw.connect(_draw_tip)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	_panel.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	head.add_child(_text(tr("ui.shop.odds_title"), SERIF, 30, Color("ffe7a8")))
	head.add_child(_text(tr("ui.shop.odds_hint"), SANS_MEDIUM, 20, Color(1, 0.94, 0.84, 0.6)))
	# 标题这一行高一些，右上角的叉在这一行里、不压住表头
	head.custom_minimum_size.y = Dialog.CLOSE_SIZE + 8
	column.add_child(head)
	column.add_child(Dialog.gap(6))
	var touch: bool = global_var.touch
	var widths: Array = COLUMNS[touch]
	var header := [tr("ui.shop.odds_level"), tr("ui.board.deployed")]
	for star in 5:
		header.append("%d★" % (star + 1))
	header.append(tr("ui.shop.odds_xp"))
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 0)
	for i in header.size():
		var color := STAR_COLORS[i - 2] if i >= 2 and i < 7 else Color(1, 0.94, 0.84, 0.6)
		header_row.add_child(_cell(header[i], widths[i], SANS, 20 if i < 2 or i == 7 else 22, color, i == 0))
	column.add_child(header_row)
	for lv in range(1, RunState.MAX_LEVEL + 1):
		column.add_child(_row(state, lv, widths))
	Dialog.add_close_button(_panel, close)


## 一个等级一行：当前级金色底、下一级蓝色底
func _row(state: RunState, lv: int, widths: Array) -> PanelContainer:
	var touch: bool = global_var.touch
	var row := PanelContainer.new()
	row.name = "Level%d" % lv
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.set_corner_radius_all(8)
	var tag := ""
	if lv == state.level:
		box.bg_color = Color(1, 0.78, 0.35, 0.16)
		box.border_color = Color("ffd257")
		box.border_width_left = 3
		tag = "current"
	elif lv == state.level + 1:
		box.bg_color = Color(0.35, 0.63, 1, 0.13)
		box.border_color = Color("5aa2ff")
		box.border_width_left = 3
		tag = "next"
	row.add_theme_stylebox_override("panel", box)
	var cells := HBoxContainer.new()
	cells.add_theme_constant_override("separation", 0)
	cells.custom_minimum_size.y = ROW[touch]
	row.add_child(cells)
	var first := HBoxContainer.new()
	first.custom_minimum_size.x = widths[0]
	first.add_theme_constant_override("separation", 10)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 12
	first.add_child(spacer)
	first.add_child(_text(str(lv), SERIF, FONT[touch] + 6, Color("fff3d0")))
	if tag:
		first.add_child(_tag(tag))
	cells.add_child(first)
	var font: int = FONT[touch]
	cells.add_child(_cell(str(state.slots_at(lv)), widths[1], SANS, font, Color.WHITE))
	var odds := state.odds_percent(lv)
	for star in 5:
		var p: float = odds[star]
		cells.add_child(_cell("%d%%" % roundi(p * 100), widths[2 + star], SANS, font, Color(1, 1, 1, 0.22) if p <= 0 else Color.WHITE))
	var xp := state.xp_to_next(lv)
	cells.add_child(_cell(str(xp) if xp else tr("ui.shop.max_level"), widths[7], SANS_MEDIUM, font, Color(0.67, 0.8, 1, 0.85)))
	return row


## "当前"金色、"下一级"蓝色的小标签
func _tag(kind: String) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(12)
	box.content_margin_left = 10
	box.content_margin_right = 10
	box.content_margin_top = 1
	box.content_margin_bottom = 2
	var current := kind == "current"
	box.bg_color = Color("e0b04f") if current else Color("2d5aa6")
	if not current:
		box.border_color = Color("9fd0ff")
		box.set_border_width_all(1)
	tag.add_theme_stylebox_override("panel", box)
	tag.add_child(_text(tr("ui.shop.odds_current" if current else "ui.shop.odds_next"), SANS, 17, Color("2a1800") if current else Color("e6f3ff")))
	return tag


func _cell(text: String, width: float, font: Font, font_size: int, color: Color, left := false) -> Label:
	var label := _text(text, font, font_size, color)
	label.custom_minimum_size.x = width
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER
	if left:
		label.text = "  " + text
	return label


func _text(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	return label


## 挂在那一块下面：右边和那一块所在的经济区（或细栏）对齐、不出安全区；尖角对着那一块的中间。那一块提到暗层上面
func _place() -> void:
	var block := _block.get_global_rect()
	var safe := SafeArea.rect(get_viewport())
	_panel.size = _panel.get_combined_minimum_size()
	var x := clampf(block.end.x - _panel.size.x + 40, safe.position.x + 8, safe.end.x - _panel.size.x - 8)
	_panel.position = Vector2(x, block.end.y + TIP + 6)
	_tip_x = block.get_center().x - x
	_panel.queue_redraw()
	_block.z_as_relative = false
	_block.z_index = Z + 1
	var style: Variant = _block.get("style")
	if style != null:
		_block.set("style", "block_hot")
	tree_exiting.connect(func():
		if is_instance_valid(_block):
			_block.z_index = 0
			_block.z_as_relative = true
			if style != null:
				_block.set("style", style))


func _draw_tip() -> void:
	var c := Vector2(_tip_x, 0)
	_panel.draw_colored_polygon(PackedVector2Array([c + Vector2(-TIP, 1), c + Vector2(0, -TIP), c + Vector2(TIP, 1)]), Color(0.07, 0.09, 0.2, 0.98))
	_panel.draw_polyline(PackedVector2Array([c + Vector2(-TIP, 0), c + Vector2(0, -TIP), c + Vector2(TIP, 0)]), Color(1, 0.851, 0.541, 0.6), 2, true)


## 点框外关闭
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()
