class_name CardPicker
extends PanelContainer
## 科研模式的选卡区：标签页分角色、装备，可以按星级、种族（只有角色）筛选，也可以搜索；下面一排卡横向滚动。
## 点卡发出 tapped（科研模式打开细看面板，双击上场），PC 右键发出 detail_requested；按住往上拖、或者长按出了快看之后往任意方向拖，
## 发出 drag_started（科研模式在指针处生成一张卡接着拖）。PC 悬停、手机长按快看（attach_peek 接上页面的 CardPeek）。
## 右上角是"我方 / 对方"切换（双击放到哪一方，side_changed）；"原版 / 觉醒"切换的位置留着（variant_toggle，觉醒那一步加）。
## 顶栏：标签页在左、切换在右，中间的筛选和搜索放不下时左右拖动（手机上点击范围扩到 110 以后放不下，右边渐隐）。

signal tapped(id: String)
signal detail_requested(id: String)
signal drag_started(id: String)
signal tab_changed
signal side_changed(side: int)

## 顶栏的高（含下面的空）：手机上顶栏一行高 HitButton.HIT，每个标签、勾选块、搜索框的点击范围都是 110
const HEAD_HEIGHT := {false: 76.0, true: 126.0}
## 顶栏里相邻两个之间的空；手机上勾选块至少 HIT - HEAD_GAP 宽，点击范围各 110、正好不重叠
const HEAD_GAP := 14.0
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
## "原版 / 觉醒"切换的位置（这一阶段空着、不显示）
var variant_toggle := HBoxContainer.new()

var _cells := {}  # id -> 格子
var _tabs := {}
var _stars := {}  # 星级 -> 勾选块；0 是"全部星级"
var _races := {}
var _sides := {}  # 1、2 -> 勾选块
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
	var head := HBoxContainer.new()
	head.custom_minimum_size.y = HEAD_HEIGHT[touch] - 16
	head.add_theme_constant_override("separation", HEAD_GAP)
	column.add_child(head)

	var group := ButtonGroup.new()
	for type in ["character", "equipment"]:
		var button := TabButton.new(tr("ui.book." + type), str(CardDB.ids(type).size()))
		button.button_group = group
		button.button_pressed = type == tab
		button.pressed.connect(set_tab.bind(type))
		_fit_hit(button)
		head.add_child(button)
		_tabs[type] = button
	# 中间的筛选和搜索：放不下时左右拖动，右边渐隐
	var filter_strip := Control.new()
	filter_strip.size_flags_horizontal = SIZE_EXPAND_FILL
	filter_strip.custom_minimum_size.y = head.custom_minimum_size.y
	head.add_child(filter_strip)
	var filter_scroll := ScrollContainer.new()
	filter_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	filter_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	filter_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	filter_strip.add_child(filter_scroll)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", HEAD_GAP)
	filters.size_flags_vertical = SIZE_EXPAND_FILL
	filter_scroll.add_child(filters)
	# 星级、种族的勾选块不画勾选框（星级到 5★ 以后一行放不下），勾上时是金框
	var all := FilterOption.new({"text": tr("ui.sandbox.all_stars")}, 44, false)
	all.pressed.connect(_clear_stars)
	_fit_hit(all)
	filters.add_child(all)
	_stars[0] = all
	var star_values := {}
	for data in CardDB.all().values():
		star_values[data.star] = true
	for star in range(1, 6):
		if star_values.has(star):
			var option := FilterOption.new({"stars": star}, 44, false)
			option.pressed.connect(_toggle_star.bind(star))
			_fit_hit(option)
			filters.add_child(option)
			_stars[star] = option
	for race in CardDB.RACES:
		var option := FilterOption.new({"icon": race, "tint": CardFace.RACE_COLORS[race]}, 44, false)
		option.pressed.connect(_toggle_race.bind(race))
		_fit_hit(option)
		filters.add_child(option)
		_races[race] = option
	var search_box := SearchBox.new()
	search_box.theme_type_variation = &"SearchEdit"
	search_box.placeholder_text = "ui.sandbox.search_hint"
	search_box.custom_minimum_size = Vector2(260, 48)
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
	filters.add_child(search_box)
	var filter_fade := _fade_texture()
	filter_fade.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	filter_fade.offset_left = -60
	filter_strip.add_child(filter_fade)
	var filter_bar := filter_scroll.get_h_scroll_bar()
	filter_bar.changed.connect(func(): filter_fade.visible = filter_bar.max_value > filter_bar.page + 1)
	variant_toggle.visible = false
	head.add_child(variant_toggle)
	var sides := ButtonGroup.new()
	for value in [2, 1]:
		var option := FilterOption.new({"text": tr("ui.board.ally" if value == 2 else "ui.board.enemy")}, 44, false)
		option.button_group = sides
		option.button_pressed = value == side
		option.pressed.connect(set_side.bind(value))
		_fit_hit(option)
		head.add_child(option)
		_sides[value] = option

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


## 手机上：点击范围扩到 110，勾选块至少 HIT - HEAD_GAP 宽（和旁边的点击范围不重叠），图形竖着居中
func _fit_hit(control: Control) -> void:
	control.set("touch_hit", true)
	if not global_var.touch:
		return
	control.size_flags_vertical = SIZE_SHRINK_CENTER
	if control is FilterOption:
		control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, HitButton.HIT - HEAD_GAP)


## 搜索框：手机上点击范围扩到 110
class SearchBox extends LineEdit:
	func _has_point(point: Vector2) -> bool:
		return HitButton.hit_rect(self, true).has_point(point)


## 快看：悬停、长按；点一下发出 tapped，PC 右键发出 detail_requested
func attach_peek(peek: CardPeek) -> void:
	_peek = peek
	for id in _cells:
		var character: bool = CardDB.card(id).type == "character"
		peek.watch(_cells[id], id if character else "", "" if character else id, tapped.emit.bind(id), detail_requested.emit.bind(id))


## 选卡区里这张卡（双击没有空位时抖一下）
func cell(id: String) -> Control:
	return _cells[id]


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
		_races[race].visible = tab == "character"
	for option in _stars.values() + _races.values():
		option.queue_redraw()
	refresh_cards()


func refresh_cards() -> void:
	for id in _cells:
		var data := CardDB.card(id)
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
			drag_started.emit(id)
