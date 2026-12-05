class_name CardPicker
extends PanelContainer
## 科研模式的选卡区：标签页分角色、装备，可以按星级、种族（只有角色）筛选，也可以搜索；下面一排卡横向滚动。
## 点卡发出 tapped（科研模式打开细看面板，双击上场），PC 右键发出 detail_requested；按住往上拖、或者长按出了快看之后往任意方向拖，
## 发出 drag_started（科研模式在指针处生成一张卡接着拖）。PC 悬停、手机长按快看（attach_peek 接上页面的 CardPeek）。
## 右上角是"觉醒"勾选块（variant_toggle：亮着时角色都显示觉醒版，点、双击、拖出来的都是觉醒牌；装备页没有它）和
## "我方 / 对方"切换（双击放到哪一方，side_changed）。发出的 id 是显示着的那张（觉醒版或原版）。
## 顶栏：标签页在左、切换在右，中间是星级、种族的勾选块和搜索框。PC 上放不下时左右拖动，右边渐隐。
## 手机上每个勾选块（和切换）放在 110 宽的格子里，图形小一些、居中，点击范围正好是格子，相邻不重叠；搜索框占剩下的宽。
## 屏幕窄、搜索框不到 PHONE_SEARCH_MIN 时，勾选块收进一个"筛选"按钮（有筛选条件时金框），点开是筛选面板（FilterPanel）。

signal tapped(id: String)
signal detail_requested(id: String)
signal drag_started(id: String)
signal tab_changed
signal side_changed(side: int)

## 顶栏的高（含下面的空）：手机上顶栏一行高 HitButton.HIT，每个标签、勾选块、搜索框的点击范围都是 110
const HEAD_HEIGHT := {false: 76.0, true: 126.0}
## PC 上顶栏里相邻两个之间的空（手机上勾选块各占一个格子，格子之间不再留空）
const HEAD_GAP := 14.0
## 手机上勾选块的图形（宽是最小值，内容宽的按内容）；搜索框最少这么宽，不够就把勾选块收进"筛选"按钮
const PHONE_CHIP := Vector2(72, 48)
const PHONE_SEARCH_MIN := 150.0
const GAP := 18.0
const DRAG_DISTANCE := 16.0

var tab := "character"
var stars := []
var races := []
var search := ""
## 选卡区里卡牌的样子
var card_scale := 0.6
var compact := true
## 双击放到哪一方：1 对方，2 我方
var side := 2
## "觉醒"勾选块所在的一块（手机上是一个格子）；awakened 为真时角色显示觉醒版
var variant_toggle := HBoxContainer.new()
var awakened := false
var awakened_toggle: FilterOption

var _cells := {}  # id -> 格子
var _tabs := {}
var _stars := {}  # 星级 -> 勾选块；0 是"全部星级"
var _races := {}
var _sides := {}  # 1、2 -> 勾选块
## 星级一行、种族一行的勾选块（手机上每块在一个格子里）；手机上收进"筛选"按钮时放在藏起来的 _filter_home 里，打开筛选面板时挪进面板
var _star_row := HBoxContainer.new()
var _race_row := HBoxContainer.new()
var _filter_home := Control.new()
## 手机上的"筛选"按钮（屏幕宽时藏起来）；PC 上为 null
var filter_button: FilterOption
## 手机上勾选块排在顶栏里（不是收进"筛选"按钮）
var inline_filters := true
var _head := HBoxContainer.new()
var _sides_row := HBoxContainer.new()
var _row := HBoxContainer.new()
var _scroll := ScrollContainer.new()
var _fade: TextureRect
var _press := {}  # 按住的卡：id、位置、是否已经拖出
var _peek: CardPeek


func _ready() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var touch := global_var.touch
	_head.custom_minimum_size.y = HEAD_HEIGHT[touch] - 16
	_head.add_theme_constant_override("separation", 0 if touch else HEAD_GAP)
	column.add_child(_head)
	var chip_height := PHONE_CHIP.y if touch else 44.0

	var group := ButtonGroup.new()
	for type in ["character", "equipment"]:
		var button := TabButton.new(tr("ui.book." + type), str(CardDB.ids(type).size()))
		button.button_group = group
		button.button_pressed = type == tab
		button.pressed.connect(set_tab.bind(type))
		_fit_hit(button)
		_head.add_child(button)
		_tabs[type] = button
	if touch:
		filter_button = FilterOption.new({"text": tr("ui.sandbox.filter")}, chip_height, false)
		filter_button.pressed.connect(open_filters)
		_head.add_child(_cell(filter_button))
	# 星级、种族的勾选块不画勾选框（星级到 5★ 以后一行放不下），勾上时是金框
	for row in [_star_row, _race_row]:
		row.add_theme_constant_override("separation", 0 if touch else HEAD_GAP)
	var all := FilterOption.new({"text": tr("ui.sandbox.all_stars")}, chip_height, false)
	all.pressed.connect(_clear_stars)
	_star_row.add_child(_cell(all))
	_stars[0] = all
	var star_values := {}
	for data in CardDB.all().values():
		star_values[data.star] = true
	for star in range(1, 6):
		if star_values.has(star):
			var option := FilterOption.new({"stars": star}, chip_height, false)
			option.pressed.connect(_toggle_star.bind(star))
			_star_row.add_child(_cell(option))
			_stars[star] = option
	for race in CardDB.RACES:
		var option := FilterOption.new({"icon": race, "tint": CardFace.RACE_COLORS[race]}, chip_height, false)
		option.pressed.connect(_toggle_race.bind(race))
		_race_row.add_child(_cell(option))
		_races[race] = option
	var search_box := SearchBox.new()
	search_box.theme_type_variation = &"SearchEdit"
	search_box.placeholder_text = "ui.sandbox.search_hint"
	search_box.custom_minimum_size = Vector2(PHONE_SEARCH_MIN if touch else 260.0, 48)
	search_box.size_flags_vertical = SIZE_SHRINK_CENTER
	search_box.clear_button_enabled = true
	search_box.text_changed.connect(_on_search_changed)
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/ui/icons/search.png")
	icon.modulate = Color(1, 0.851, 0.541, 0.7)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.position = Vector2(18, 11)
	icon.size = Vector2(26, 26)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	search_box.add_child(icon)
	if touch:
		# 手机：勾选块排在顶栏里，搜索框占剩下的宽；放不下时收进"筛选"按钮（fit_head）
		_filter_home.visible = false
		column.add_child(_filter_home)
		_head.add_child(_star_row)
		_head.add_child(_race_row)
		search_box.size_flags_horizontal = SIZE_EXPAND_FILL
		_head.add_child(search_box)
	else:
		# PC：勾选块排在顶栏里，放不下时左右拖动，右边渐隐
		var filter_strip := Control.new()
		filter_strip.size_flags_horizontal = SIZE_EXPAND_FILL
		filter_strip.custom_minimum_size.y = _head.custom_minimum_size.y
		_head.add_child(filter_strip)
		var filter_scroll := ScrollContainer.new()
		filter_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		filter_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		filter_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		filter_strip.add_child(filter_scroll)
		var filters := HBoxContainer.new()
		filters.add_theme_constant_override("separation", HEAD_GAP)
		filters.size_flags_vertical = SIZE_EXPAND_FILL
		filter_scroll.add_child(filters)
		filters.add_child(_star_row)
		filters.add_child(_race_row)
		filters.add_child(search_box)
		var filter_fade := _fade_texture()
		filter_fade.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
		filter_fade.offset_left = -60
		filter_strip.add_child(filter_fade)
		var filter_bar := filter_scroll.get_h_scroll_bar()
		filter_bar.changed.connect(func(): filter_fade.visible = filter_bar.max_value > filter_bar.page + 1)
	awakened_toggle = FilterOption.awakening(chip_height, false)
	awakened_toggle.toggled.connect(set_awakened)
	variant_toggle.add_child(_cell(awakened_toggle))
	_head.add_child(variant_toggle)
	_sides_row.add_theme_constant_override("separation", 0 if touch else HEAD_GAP)
	_head.add_child(_sides_row)
	var sides := ButtonGroup.new()
	for value in [2, 1]:
		var option := FilterOption.new({"text": tr("ui.board.ally" if value == 2 else "ui.board.enemy")}, chip_height, false)
		option.button_group = sides
		option.button_pressed = value == side
		option.pressed.connect(set_side.bind(value))
		_sides_row.add_child(_cell(option))
		_sides[value] = option
	if touch:
		_set_inline(true)

	# 卡牌一排：放不下时左右拖动，右边渐隐
	var strip := Control.new()
	strip.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(strip)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	strip.add_child(_scroll)
	var margin := MarginContainer.new()
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 60)
	_scroll.add_child(margin)
	_row.add_theme_constant_override("separation", GAP)
	_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	margin.add_child(_row)
	_fade = _fade_texture()
	_fade.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	_fade.offset_left = -70
	_fade.offset_bottom = -12
	strip.add_child(_fade)
	var bar := _scroll.get_h_scroll_bar()
	bar.changed.connect(func(): _fade.visible = bar.max_value > bar.page)

	for id in CardDB.all():
		var cell := Control.new()
		cell.size_flags_vertical = SIZE_SHRINK_CENTER
		cell.mouse_filter = MOUSE_FILTER_PASS
		var face := CardFace.new()
		if CardDB.card(id).type == "character":
			face.show_cards(id, "")
		else:
			face.show_cards("", id)
		cell.add_child(face)
		cell.gui_input.connect(_on_cell_input.bind(id))
		_row.add_child(cell)
		_cells[id] = cell
	_sync_filters()
	layout(card_scale, compact)


## 顶栏的高（含下面的空）
static func head_height() -> float:
	return HEAD_HEIGHT[global_var.touch]


## 右边渐隐（放不下时盖在一排的右端）
func _fade_texture() -> TextureRect:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.03, 0.035, 0.094, 0), Color(0.03, 0.035, 0.094, 0.95)])
	var fade := TextureRect.new()
	fade.texture = GradientTexture2D.new()
	fade.texture.gradient = gradient
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = MOUSE_FILTER_IGNORE
	return fade


## 手机上：点击范围扩到 110，图形竖着居中
func _fit_hit(control: Control) -> void:
	control.set("touch_hit", true)
	if global_var.touch:
		control.size_flags_vertical = SIZE_SHRINK_CENTER


## 勾选块放进顶栏的样子：PC 上就是它自己；手机上放在一个 110 宽（内容宽的再宽一点）、110 高的格子里，
## 图形至少 PHONE_CHIP 宽、居中，点击范围正好是格子
func _cell(option: FilterOption) -> Control:
	_fit_hit(option)
	if not global_var.touch:
		return option
	# 宽取偶数：图形在格子里正好居中，点击范围和格子对齐，不跟旁边的重叠半个像素
	option.custom_minimum_size.x = ceilf(maxf(option.natural_width, PHONE_CHIP.x) / 2) * 2
	var cell := CenterContainer.new()
	cell.mouse_filter = MOUSE_FILTER_IGNORE
	cell.custom_minimum_size = Vector2(maxf(HitButton.HIT, option.custom_minimum_size.x + 6), HitButton.HIT)
	cell.add_child(option)
	return cell


## 勾选块在顶栏里占的那一块（手机上是格子）：显示、隐藏都对它
func _holder(option: FilterOption) -> Control:
	return option.get_parent() if global_var.touch else option


## 手机：选卡区宽 width 时，顶栏放得下勾选块（搜索框还有 PHONE_SEARCH_MIN 宽）就排在顶栏里，放不下就收进"筛选"按钮。不左右拖动。
## 页面在设大小之前调（排在顶栏里时选卡区的最小宽度很大，设了也窄不下来）
func fit_head(width: float) -> void:
	if not global_var.touch:
		return
	var needed := PHONE_SEARCH_MIN
	for control in _tabs.values() + [_sides_row]:
		needed += control.get_combined_minimum_size().x
	for row in [_star_row, _race_row, variant_toggle]:
		for cell in row.get_children():
			needed += cell.custom_minimum_size.x
	var room := width - get_theme_stylebox("panel").get_minimum_size().x
	if (needed <= room) != inline_filters:
		_set_inline(needed <= room)


func _set_inline(on: bool) -> void:
	inline_filters = on
	filter_button.get_parent().visible = not on
	for row in [_star_row, _race_row]:
		row.reparent(_head if on else _filter_home)
	if on:
		_head.move_child(_star_row, filter_button.get_parent().get_index() + 1)
		_head.move_child(_race_row, _star_row.get_index() + 1)


## 手机上的筛选面板：星级一行、种族一行（装备页没有种族），勾选块点了立刻生效；右上角叉、点框外、Esc 关闭
func open_filters() -> FilterPanel:
	var panel := FilterPanel.new(self)
	_update_filter_button()
	get_parent().add_child(panel)
	return panel


## "筛选"按钮：有筛选条件（星级，或者角色页的种族）时是金框
func _update_filter_button() -> void:
	if filter_button:
		filter_button.set_pressed_no_signal(not stars.is_empty() or (tab == "character" and not races.is_empty()))
		filter_button.queue_redraw()


class FilterPanel extends Modal:
	const WIDTH := 920.0

	var _picker: CardPicker

	func _init(picker: CardPicker) -> void:
		super()  # 带参数的 _init 不会自动调 Modal 的：整屏、图层、"modal" 组都在那里
		_picker = picker
		var column := Dialog.frame(self, tr("ui.sandbox.filter"), WIDTH)
		Dialog.add_close_button(column.get_parent().get_parent(), close)  # 框：column 在框的边距容器里
		for group in [["ui.book.star", picker._star_row], ["ui.book.race", picker._race_row]]:
			var label := Label.new()
			label.theme_type_variation = &"GroupLabel"
			label.text = group[0]
			var row: HBoxContainer = group[1]
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			label.visible = row == picker._star_row or picker.tab == "character"
			row.visible = label.visible
			column.add_child(label)
			row.reparent(column)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			close()

	## 勾选块放回选卡区里藏起来的地方
	func close() -> void:
		for row in [_picker._star_row, _picker._race_row]:
			row.visible = true
			row.reparent(_picker._filter_home)
		queue_free()


## 搜索框：手机上点击范围扩到 110
class SearchBox extends LineEdit:
	func _has_point(point: Vector2) -> bool:
		return HitButton.hit_rect(self, true).has_point(point)


## 快看：悬停、长按；点一下发出 tapped，PC 右键发出 detail_requested
func attach_peek(peek: CardPeek) -> void:
	_peek = peek
	for id in _cells:
		var character: bool = CardDB.card(id).type == "character"
		peek.watch_with(_cells[id], func(): return [shown_id(id), ""] if character else ["", id],
			func(): tapped.emit(shown_id(id)), func(): detail_requested.emit(shown_id(id)))


## 选卡区里这张卡（双击没有空位时抖一下）；觉醒牌找它的原卡那一格
func cell(id: String) -> Control:
	return _cells[CardDB.base_id(id)]


## 这一格显示着的卡：切到觉醒时角色是觉醒版
func shown_id(id: String) -> String:
	return CardDB.form(id, awakened)


## "觉醒"勾选块：角色都换成觉醒版（或换回原版）
func set_awakened(on: bool) -> void:
	awakened = on
	awakened_toggle.set_pressed_no_signal(on)
	awakened_toggle.queue_redraw()
	for id in _cells:
		if CardDB.card(id).type == "character":
			_cells[id].get_child(0).show_cards(shown_id(id), "")
	refresh_cards()


func set_tab(type: String) -> void:
	tab = type
	_tabs[type].button_pressed = true
	_sync_filters()
	tab_changed.emit()


## 双击放到哪一方（右上角的切换）
func set_side(value: int) -> void:
	side = value
	_sides[value].set_pressed_no_signal(true)
	side_changed.emit(value)


## 选卡区里卡牌的缩放和是否紧凑卡
func layout(scale_: float, compact_: bool) -> void:
	card_scale = scale_
	compact = compact_
	for cell in _cells.values():
		var face: CardFace = cell.get_child(0)
		face.display_scale = card_scale
		face.compact = compact
		cell.custom_minimum_size = face.get_size()
		face.position = face.get_size() / 2


func _on_search_changed(text: String) -> void:
	search = text.strip_edges()
	refresh_cards()


func _toggle_star(star: int) -> void:
	if star in stars:
		stars.erase(star)
	else:
		stars.append(star)
	_sync_filters()


## "全部星级"：去掉所有星级勾选
func _clear_stars() -> void:
	stars = []
	_sync_filters()


func _toggle_race(race: String) -> void:
	if race in races:
		races.erase(race)
	else:
		races.append(race)
	_sync_filters()


## 勾选状态跟着筛选条件走，然后刷新卡牌
func _sync_filters() -> void:
	_stars[0].set_pressed_no_signal(stars.is_empty())
	for star in _stars:
		if star > 0:
			_stars[star].set_pressed_no_signal(star in stars)
	for race in _races:
		_races[race].set_pressed_no_signal(race in races)
		_holder(_races[race]).visible = tab == "character"
	variant_toggle.visible = tab == "character"
	for option in _stars.values() + _races.values():
		option.queue_redraw()
	_update_filter_button()
	refresh_cards()


func refresh_cards() -> void:
	for id in _cells:
		var data := CardDB.card(shown_id(id))
		# 种族只筛角色：装备页不显示种族按钮，勾选的种族留着，切回角色页照旧生效
		var shown: bool = data.type == tab \
			and (stars.is_empty() or data.star in stars) \
			and (tab != "character" or races.is_empty() or races.any(func(r): return r in data.get("races", []))) \
			and load_card.matches_search(data, search)
		_cells[id].visible = shown
	_scroll.scroll_horizontal = 0


## 按住往上拖：拿起这张卡；长按出了快看之后往任意方向拖也是（点一下、快看由 CardPeek.watch 处理）
func _on_cell_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_press = {"id": id, "position": event.global_position, "dragged": false} if event.pressed else {}
	elif event is InputEventMouseMotion and _press.get("id") == id:
		# 拿起来以后不再滚动选卡区（移动事件不传给 ScrollContainer；松开还要传，它才会结束拖动）
		if _press.dragged:
			accept_event()
			return
		var delta: Vector2 = event.global_position - _press.position
		# 往上拖（和水平方向夹角大于约 22°）才算拿卡；横着拖是在滚动
		var upward := delta.y < -DRAG_DISTANCE and -delta.y > absf(delta.x) * 0.4
		var after_peek: bool = _peek != null and _peek.long_pressed and delta.length() > CardPeek.TAP_DISTANCE
		if upward or after_peek:
			_press.dragged = true
			accept_event()
			if _peek:
				_peek.cancel()
			drag_started.emit(shown_id(id))
