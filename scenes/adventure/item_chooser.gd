class_name ItemChooser
extends Modal
## 调试控制台（DebugConsole）里选的面板（docs/plans/debug-tools.md 第 4 节）：对话框的框，上面几排筛选（每排单选，第一项是"全部"）、
## 一个可以没有的开关（拿一张牌的"觉醒版"，在最后一排的右边）和一个可以没有的搜索框（第一排的右边），下面每一项一个按钮（滚动），
## 点了就选它、面板关掉；右上角叉、点框外关闭。
## 搜索框里有字时按它找（不分大小写），不管筛选（筛选那几排淡下去），开关照常；清空了回到筛选。
## 每一项是 {id, text, icon（可以没有）, tags: {筛选的键: 值}, alt: 开关开着时换成的 {id, text}（没有就不变）, disabled（灰着），
## search: 搜索框按什么找（没有就按 text）}。按钮的名字是 id（开关开着时也是原来的 id）。
## 现在用它的：调试控制台的拿一张牌（类型、星级，觉醒版，按卡名搜）、拿一张效果牌、给一条天赋、指定下一次天赋（品质，
## 按编号和说明搜）、指定下一个事件。效果牌、事件的条目少，没有搜索框。条目和筛选由 DebugConsole 列。

const WIDTH := {false: 1240.0, true: 1640.0}
const LIST_HEIGHT := {false: 560.0, true: 520.0}
const BUTTON_H := {false: 60.0, true: 96.0}
const FILTER_H := {false: 48.0, true: 64.0}
const SEARCH_W := {false: 300.0, true: 380.0}

## 筛选那几排里的空、筛选的块最窄多宽、按钮的行距、字号、图标的宽、带图标的按钮的字号（PC、手机）
const FILTER_GAP := {false: 12, true: 24}
const CHIP_MIN := {false: 0.0, true: HitButton.HIT}
const ROW_GAP := {false: 12, true: 26}
const FONT := {false: 22, true: 26}
const ICON_W := {false: 44, true: 56}
const ICON_FONT := {false: 18, true: 22}

var _on_pick: Callable
var _title := ""
var _entries: Array = []
## 每排筛选 {key, values: [[值, 名字或 FilterOption 的 spec], ...]}，值是 "" 的是"全部"
var _filters: Array = []
## 开关的名字（翻译 key），"" 是没有开关
var _toggle := ""
## 搜索框里没写字时的提示（翻译 key），"" 是没有搜索框
var _search_hint := ""
var _columns := 4
## 现在每排选了哪个值（key -> 值）、开关开着没有
var _chosen := {}
var _toggled := false
## 搜索框里的字（去掉两头的空白）
var _search := ""
var _buttons: Array[UiButton] = []
## 筛选的那几排（搜索时淡下去）
var _filter_rows: Array[Control] = []


## 打开；on_pick(id) 是点了某一个时做什么（面板已经关了）；title 是标题的翻译 key；entries 是每一项（见文件开头）；
## options：filters（几排筛选）、toggle（开关的名字）、search（搜索框的提示，给了才有搜索框）、columns（一行几个，默认 4）
static func open(parent: Node, on_pick: Callable, title: String, entries: Array, options := {}) -> ItemChooser:
	var chooser := ItemChooser.new()
	chooser.close_on_outside = true
	chooser._on_pick = on_pick
	chooser._title = title
	chooser._entries = entries
	chooser._filters = options.get("filters", [])
	chooser._toggle = options.get("toggle", "")
	chooser._search_hint = options.get("search", "")
	chooser._columns = options.get("columns", 4)
	chooser._build()
	parent.add_child(chooser)
	return chooser


## 这一项现在点了是哪个 id（开关开着、有 alt 时是 alt 的）
func current_id(entry: Dictionary) -> String:
	return entry.alt.id if _toggled and entry.has("alt") else entry.id


## 选一排筛选的值（测试也用）
func set_filter(key: String, value: Variant) -> void:
	_chosen[key] = value
	for chip in find_children("Filter_%s_*" % key, "FilterOption", true, false):
		chip.set_pressed_no_signal(_same(chip.get_meta("value"), value))
	_show()


## 开关（觉醒版）
func set_toggled(on: bool) -> void:
	_toggled = on
	var chip := find_child("Toggle", true, false) as FilterOption
	if chip:
		chip.set_pressed_no_signal(on)
	_show()


## 搜索框里写了 text（测试也用）
func set_search(text: String) -> void:
	_search = text.strip_edges()
	var box := find_child("Search", true, false) as LineEdit
	if box and box.text != text:
		box.text = text
	_show()


## 现在看得到的按钮（筛选过的）
func shown() -> Array:
	return _buttons.filter(func(b): return b.visible)


func _build() -> void:
	var touch: bool = global_var.touch
	var column := Dialog.frame(self, tr(_title), WIDTH[touch])
	Dialog.add_close_button(column.get_parent().get_parent(), close)
	for row in _filters:
		_chosen[row.key] = row.values[0][0]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", FILTER_GAP[touch])
		var chips := HBoxContainer.new()
		chips.add_theme_constant_override("separation", FILTER_GAP[touch])
		line.add_child(chips)
		_filter_rows.append(chips)
		var group := ButtonGroup.new()
		for value in row.values:
			var chip := FilterOption.new(value[1], FILTER_H[touch], false)
			# 手机上一样宽（不小于点击范围），相邻的点击范围不重叠
			chip.custom_minimum_size.x = maxf(chip.natural_width, CHIP_MIN[touch])
			chip.name = "Filter_%s_%s" % [row.key, value[0]]
			chip.set_meta("value", value[0])
			chip.button_group = group
			chip.touch_hit = true
			chip.button_pressed = _same(value[0], _chosen[row.key])
			chip.pressed.connect(set_filter.bind(row.key, value[0]))
			chips.add_child(chip)
		var spacer := Control.new()
		spacer.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(spacer)
		if row == _filters[-1] and _toggle != "":
			var toggle := FilterOption.new({"text": tr(_toggle)}, FILTER_H[touch])
			toggle.name = "Toggle"
			toggle.touch_hit = true
			toggle.toggled.connect(set_toggled)
			line.add_child(toggle)
		if row == _filters[0] and _search_hint != "":
			var search := SearchBox.make(_search_hint, SEARCH_W[touch])
			search.name = "Search"
			search.text_changed.connect(set_search)
			line.add_child(search)
		column.add_child(line)
		# 手机上上下两排的点击范围（110）不重叠
		column.add_child(Dialog.gap(int(HitButton.HIT - FILTER_H[touch]) if touch else 10))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = LIST_HEIGHT[touch]
	column.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = _columns
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", ROW_GAP[touch])
	scroll.add_child(grid)
	var width: float = (WIDTH[touch] - 160 - 20) / _columns - 16
	for entry in _entries:
		var button := UiButton.make(entry.text, &"", Vector2(width, BUTTON_H[touch]), FONT[touch])
		button.name = entry.id
		button.set_meta("entry", entry)
		button.disabled = entry.get("disabled", false)
		button.touch_hit = true
		button.focus_mode = FOCUS_NONE
		if entry.has("icon"):
			button.icon = entry.icon
			button.expand_icon = false
			button.add_theme_constant_override("icon_max_width", ICON_W[touch])
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.add_theme_font_size_override("font_size", ICON_FONT[touch])
		button.pressed.connect(_pick.bind(button))
		grid.add_child(button)
		_buttons.append(button)
	_show()


## 按搜索（有字时）或筛选显示按钮、换上开关后的名字；搜索时筛选那几排淡下去
func _show() -> void:
	for button in _buttons:
		var entry: Dictionary = button.get_meta("entry")
		var tags: Dictionary = entry.get("tags", {})
		if _search != "":
			button.visible = String(entry.get("search", entry.text)).findn(_search) >= 0
		else:
			button.visible = _chosen.keys().all(func(key): return _same(_chosen[key], "") or _same(tags.get(key), _chosen[key]))
		button.text = entry.alt.text if _toggled and entry.has("alt") else entry.text
	for row in _filter_rows:
		row.modulate.a = 0.4 if _search != "" else 1.0


## 筛选的值一样（类型也一样："全部"是 ""，星级、品质是数）
static func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


func _pick(button: UiButton) -> void:
	var id := current_id(button.get_meta("entry"))
	close()
	_on_pick.call(id)
