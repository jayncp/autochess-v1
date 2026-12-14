extends Control
## 图鉴：左侧筛选栏，右侧卡牌网格（上下滚动）；点卡（PC 也可以右键）打开细看面板（CardDetail），PC 悬停、手机长按快看。
## 筛选：组内满足任一、组间同时满足，没勾的组不限制；类型默认两种都勾上。
## 搜索匹配卡名、种族、时机、技能和效果文字。布局按画布宽度算，宽屏时侧栏加宽、网格多一列。
## 顶栏的"觉醒"勾选块（和科研模式选卡区的同一个）：亮着时角色都显示觉醒版，点开细看也是觉醒版（面板里可以临时切回原版），
## 筛选、搜索、排序按觉醒后的文字和数值；装备不受影响。不存档，重置筛选也不动它。
## 两个分区（顶栏左边的标签）：卡牌、皮肤（docs/design/ui.md 6.6）。皮肤分区是所有皮肤的网格（SkinTile），筛选只有品质、有没有，
## 没有搜索、觉醒、排序；重置筛选只重置这个分区的。卡牌分区的格子显示用着的皮肤。顶栏右边是钻石的数。
## 开发模式开着时，皮肤分区的侧栏多一组"调试"：钻石 +100、钻石清零；细看面板里多"解锁 / 收回"这张皮肤（CardDetail）。
## 细看面板从这里打开时能切皮肤（CardDetail 的 skins）：点卡牌停在用着的那一张，点皮肤停在那一张；换了、买了之后格子、钻石跟着变。

signal back_to_menu

const WIDE := 2200.0
const GAP := 26.0
## 网格的上边：顶栏（排序、重置筛选）下面留一点空，滚动时卡牌在这里截断
const HEAD := 72.0
const SORTS := ["no", "star", "strength"]
const TYPES := ["character", "equipment"]
const STARS := [1, 2, 3, 4, 5]
const TABS := ["cards", "skins"]
## 皮肤分区"有没有"的两种：有了、没有
const OWNED := ["owned", "locked"]
## 皮肤分区的格子：名字比卡牌多占的地方，行间距大一点
const SKIN_ROW_GAP := 40.0
const DIAMOND := preload("res://assets/ui/adventure/diamond.png")

## 各组勾选的值：卡牌分区的 types、stars、races、timings、base（基础技能）、special（特殊技能，只有词条）；
## 皮肤分区的 qualities（品质）、owned（OWNED）
var filters := {}
var search := ""
var sort := "no"
## 当前显示的卡，按排序（原卡的 id）
var shown: Array = []
## 角色显示觉醒版
var awakened := false
var awakened_toggle := FilterOption.awakening()
## 现在的分区：cards、skins
var tab := "cards"
## 皮肤分区显示着的皮肤，按文件的先后
var shown_skins: Array = []

var _cells := {}  # id -> 网格里的格子
var _skin_cells := {}  # 皮肤的 id -> SkinTile
var _options := {}  # 组 -> {值: 勾选块}
var _tabs := {}  # 分区 -> 标签
var _card_rail: Array[Control] = []  # 侧栏里卡牌分区的（搜索框、各组筛选）
var _skin_rail: Array[Control] = []  # 侧栏里皮肤分区的
var _skin_scroll := ScrollContainer.new()
var _skin_grid := GridContainer.new()
var _diamonds := UiLabel.make("", UiStyle.SANS_BOLD, 30, Color.WHITE)
var _special_menu: PopupPanel
var _peek := CardPeek.new()

@onready var _grid: GridContainer = %Grid


func _ready() -> void:
	add_child(_peek)
	GameMenu.add_gear(self, open_menu)
	_build_filters()
	_build_skin_filters()
	_build_cards()
	_build_skins()
	_build_head()
	awakened_toggle.size_flags_vertical = SIZE_SHRINK_CENTER
	awakened_toggle.toggled.connect(set_awakened)
	$Head.add_child(awakened_toggle)
	$Head.move_child(awakened_toggle, %Sort.get_index())
	for key in SORTS:
		%Sort.add_item("ui.book.sort_" + key)
	%Sort.item_selected.connect(func(i): set_sort(SORTS[i]))
	%Search.text_changed.connect(set_search)
	$Head/Reset.pressed.connect(reset_filters)
	var count := tr("ui.book.count").split("%s")
	%CountPrefix.text = count[0].strip_edges()
	%CountSuffix.text = count[1].strip_edges()
	filters.merge(_skin_defaults())
	reset_filters()
	set_tab(tab)
	resized.connect(_layout)
	_layout()


func _on_back_button_pressed() -> void:
	back_to_menu.emit()


func open_menu() -> GameMenu:
	var menu := GameMenu.open(self)
	menu.back_pressed.connect(_on_back_button_pressed)
	return menu


func toggle_filter(group: String, value) -> void:
	var values: Array = filters[group]
	if value in values:
		values.erase(value)
	else:
		values.append(value)
	_sync_options()
	_refresh()


func set_search(text: String) -> void:
	search = text.strip_edges()
	if %Search.text != text:
		%Search.text = text
	_refresh()


func set_sort(key: String) -> void:
	sort = key
	%Sort.select(SORTS.find(key))
	_refresh()


## 重置这个分区的筛选
func reset_filters() -> void:
	if tab == "skins":
		filters.merge(_skin_defaults(), true)
		_sync_options()
		_refresh()
		return
	filters.merge({"types": TYPES.duplicate(), "stars": [], "races": [], "timings": [], "base": [], "special": []}, true)
	search = ""
	%Search.text = ""
	set_sort("no")
	_sync_options()


func _skin_defaults() -> Dictionary:
	return {"qualities": [], "owned": []}


## 切分区：侧栏的筛选、网格、顶栏的觉醒和排序跟着换
func set_tab(key: String) -> void:
	tab = key
	for value in _tabs:
		_tabs[value].set_pressed_no_signal(value == key)
		_tabs[value].queue_redraw()
	var skins := key == "skins"
	for node in _card_rail:
		node.visible = not skins
	for node in _skin_rail:
		node.visible = skins
	$Scroll.visible = not skins
	_skin_scroll.visible = skins
	awakened_toggle.visible = not skins
	%Sort.visible = not skins
	_refresh()


## id 是原卡的；切到觉醒时打开觉醒版。能切皮肤，停在用着的那一张
func open_detail(id: String) -> CardDetail:
	return _open(id, SkinDB.using(id))


## 打开这张皮肤的卡的细看，停在这张皮肤上
func open_skin(skin_id: String) -> CardDetail:
	return _open(SkinDB.skin(skin_id).card, skin_id)


func _open(id: String, skin: String) -> CardDetail:
	var character: bool = CardDB.card(id).type == "character"
	var detail := CardDetail.open(self, shown_id(id) if character else "", "" if character else id, {"skins": true, "skin": skin})
	detail.skins_changed.connect(_on_skins_changed)
	return detail


## 细看面板里换了、买了皮肤：卡牌的格子重画卡图，皮肤的格子更新有没有，钻石的数
func _on_skins_changed() -> void:
	for id in _cells:
		_cells[id].get_child(0).refresh_art()
	for tile in _skin_cells.values():
		tile.refresh()
	_diamonds.text = str(SaveData.diamonds())
	if tab == "skins":
		_refresh()


## 网格里这一格显示着的卡：切到觉醒时角色是觉醒版
func shown_id(id: String) -> String:
	return CardDB.form(id, awakened)


func set_awakened(on: bool) -> void:
	awakened = on
	awakened_toggle.set_pressed_no_signal(on)
	awakened_toggle.queue_redraw()
	for id in _cells:
		if CardDB.card(id).type == "character":
			_cells[id].get_child(0).show_cards(shown_id(id), "")
	_refresh()


# ---------- 筛选 ----------

func _build_filters() -> void:
	_add_group("ui.book.type", 3, "types", TYPES.map(func(t): return [t, {"text": tr("ui.book." + t)}]))
	_add_group("ui.book.star", 3, "stars", STARS.map(func(n): return [n, {"stars": n}]))
	_add_group("ui.book.race", 3, "races", CardDB.RACES.map(func(r): return [r, {"text": tr("race." + r), "icon": r, "tint": CardFace.RACE_COLORS[r]}]))
	_add_group("ui.book.timing", 3, "timings", CardDB.TIMINGS.map(func(t): return [t, {"text": tr("timing." + t), "icon": t, "tint": CardFace.TIMING_COLORS[t]}]))
	var used := _used_skills()
	var base := CardDB.BASE_SKILLS.filter(func(s): return s in used)
	_add_group("ui.book.base_skill", 4, "base", base.map(func(s): return [s, {"chip": [tr("keyword." + s), "", CardFace.CHIP_COLORS[s], false]}]))

	# 特殊技能：多选下拉，只列词条（描述型的大多是角色专属，靠搜索找）；列表弹在按钮上方，点外面关闭
	var title := HBoxContainer.new()
	title.add_child(_group_title("ui.book.special_skill"))
	var multi := Label.new()
	multi.theme_type_variation = &"HintLabel"
	multi.text = "ui.book.multi"
	multi.size_flags_horizontal = SIZE_EXPAND_FILL
	multi.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	multi.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_child(multi)
	%Filters.add_child(title)
	var select := Button.new()
	select.name = "Special"
	select.theme_type_variation = &"SelectButton"
	select.custom_minimum_size.y = 54
	select.alignment = HORIZONTAL_ALIGNMENT_LEFT
	select.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	select.pressed.connect(_open_special_menu)
	%Filters.add_child(select)
	select.icon = select.get_theme_icon("arrow", "OptionButton")
	_special_menu = PopupPanel.new()
	_special_menu.wrap_controls = true
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	_special_menu.add_child(list)
	_options["special"] = {}
	for skill in CardDB.SPECIAL_SKILLS.filter(func(s): return s in used and s not in CardDB.DESCRIPTIVE_SPECIALS):
		var check := FilterOption.new({"text": tr("keyword." + skill)})
		check.pressed.connect(toggle_filter.bind("special", skill))
		list.add_child(check)
		_options["special"][skill] = check
	add_child(_special_menu)


## 皮肤分区的筛选：品质（有皮肤的几档）、有没有；之前的侧栏内容都是卡牌分区的（顶上的返回和标题两个分区都有）
func _build_skin_filters() -> void:
	for node in %Filters.get_children():
		if node.name not in ["Top", "Gap"]:
			_card_rail.append(node)
	var used := SkinDB.all().values().map(func(skin): return skin.quality)
	var qualities := SkinDB.QUALITIES.filter(func(q): return q in used)
	_add_group("ui.book.quality", 3, "qualities", qualities.map(func(q): return [q, {"text": SkinDB.quality_name(q)}]))
	_add_group("ui.book.owned", 3, "owned", OWNED.map(func(o): return [o, {"text": tr("ui.book.owned_" + ("yes" if o == "owned" else "no"))}]))
	if GameSettings.dev_mode:
		_add_debug()
	for node in %Filters.get_children():
		if node.name not in ["Top", "Gap"] and node not in _card_rail:
			_skin_rail.append(node)


## 调试（开发模式）：改钻石的数
func _add_debug() -> void:
	%Filters.add_child(_group_title("ui.debug.title"))
	var row := HBoxContainer.new()
	row.name = "SkinDebug"
	row.add_theme_constant_override("separation", 8)
	for item in [["ui.book.debug_diamonds_add", 100], ["ui.book.debug_diamonds_clear", 0]]:
		var button := UiButton.make(item[0], &"", Vector2(0, 52), 22)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(debug_diamonds.bind(item[1]))
		row.add_child(button)
	%Filters.add_child(row)


## 调试：钻石加这么多；0 是清零
func debug_diamonds(amount: int) -> void:
	SaveData.set_diamonds(SaveData.diamonds() + amount if amount else 0)
	_on_skins_changed()


func _open_special_menu() -> void:
	var select: Control = %Filters.get_node("Special")
	var height := _special_menu.get_contents_minimum_size().y
	_special_menu.popup(Rect2i(Vector2i(select.global_position - Vector2(0, height + 8)), Vector2i(int(select.size.x), int(height))))


## 一组勾选块：标题加网格；options 是 [值, 外观]，外观见 FilterOption
func _add_group(title_key: String, columns: int, group: String, options: Array) -> void:
	%Filters.add_child(_group_title(title_key))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_options[group] = {}
	for option in options:
		var check := FilterOption.new(option[1])
		check.size_flags_horizontal = SIZE_EXPAND_FILL
		check.pressed.connect(toggle_filter.bind(group, option[0]))
		grid.add_child(check)
		_options[group][option[0]] = check
	%Filters.add_child(grid)


func _group_title(key: String) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 9)
	var label := Label.new()
	label.theme_type_variation = &"GroupLabel"
	label.text = key
	margin.add_child(label)
	return margin


## 数据里出现过的技能（没有卡用到的不列）
func _used_skills() -> Array:
	var used := {}
	for data in CardDB.all().values():
		for term in CardDetail.card_terms(data):
			used[term[1]] = true
		if data.get("special_skills") is Dictionary:
			for skill in data.special_skills:
				used[skill] = true
	return used.keys()


## 勾选块、下拉、标签跟着 filters 走
func _sync_options() -> void:
	for group in _options:
		for value in _options[group]:
			_options[group][value].set_pressed_no_signal(value in filters.get(group, []))
			_options[group][value].queue_redraw()
	var names := CardDB.SPECIAL_SKILLS.filter(func(s): return s in filters.special).map(func(s): return tr("keyword." + s))
	%Filters.get_node("Special").text = tr("ui.card.separator").join(names) if names else tr("ui.book.all")


func _matches(id: String) -> bool:
	var data := CardDB.card(shown_id(id))
	var terms := CardDetail.card_terms(data)
	var of_kind := func(kind: String): return terms.filter(func(t): return t[0] == kind).map(func(t): return t[1])
	return data.type in filters.types \
		and _any(filters.stars, [data.star]) \
		and _any(filters.races, data.get("races", [])) \
		and _any(filters.timings, of_kind.call("timing")) \
		and _any(filters.base, of_kind.call("base")) \
		and _any(filters.special, of_kind.call("special")) \
		and load_card.matches_search(data, search)


## 组内满足任一；没勾的组不限制
func _any(selected: Array, values: Array) -> bool:
	return selected.is_empty() or selected.any(func(v): return v in values)


## 排序：序号；星级从低到高；战斗力从高到低。相同时按序号
func _before(a: String, b: String) -> bool:
	var x := CardDB.card(shown_id(a))
	var y := CardDB.card(shown_id(b))
	match sort:
		"star":
			if x.star != y.star:
				return x.star < y.star
		"strength":
			if x.get("strength", 0) != y.get("strength", 0):
				return x.get("strength", 0) > y.get("strength", 0)
	return x.no < y.no


func _matches_skin(id: String) -> bool:
	var skin := SkinDB.skin(id)
	return _any(filters.qualities, [skin.quality]) and _any(filters.owned, [OWNED[0] if SkinDB.owns(id) else OWNED[1]])


func _refresh() -> void:
	if tab == "skins":
		shown_skins = SkinDB.all().keys().filter(_matches_skin)
		for id in _skin_cells:
			_skin_cells[id].visible = id in shown_skins
		%Count.text = str(shown_skins.size())
		_rebuild_tags()
		return
	shown = CardDB.all().keys().filter(_matches)
	shown.sort_custom(_before)
	for id in _cells:
		_cells[id].visible = id in shown
	for i in shown.size():
		_grid.move_child(_cells[shown[i]], i)
	%Count.text = str(shown.size())
	_rebuild_tags()


## 卡牌分区已选的条件：[文字, 点了做什么]
func _card_tags() -> Array:
	var tags := []
	if filters.types.size() == 1:
		tags.append([tr("ui.book." + filters.types[0]), toggle_filter.bind("types", TYPES[1 - TYPES.find(filters.types[0])])])
	for star in filters.stars:
		tags.append(["★".repeat(star), toggle_filter.bind("stars", star)])
	for race in filters.races:
		tags.append([tr("race." + race), toggle_filter.bind("races", race)])
	for timing in filters.timings:
		tags.append([tr("timing." + timing), toggle_filter.bind("timings", timing)])
	for group in ["base", "special"]:
		for skill in filters[group]:
			tags.append([tr("keyword." + skill), toggle_filter.bind(group, skill)])
	if search:
		tags.append(["“%s”" % search, set_search.bind("")])
	return tags


## 皮肤分区已选的条件
func _skin_tags() -> Array:
	var tags := []
	for quality in filters.qualities:
		tags.append([SkinDB.quality_name(quality), toggle_filter.bind("qualities", quality)])
	for owned in filters.owned:
		tags.append([tr("ui.book.owned_" + ("yes" if owned == "owned" else "no")), toggle_filter.bind("owned", owned)])
	return tags


## 已选的条件：类型（只勾了一种时）、各组勾选的值、搜索词；点一下去掉
func _rebuild_tags() -> void:
	for child in %Tags.get_children():
		%Tags.remove_child(child)
		child.queue_free()
	var tags := _skin_tags() if tab == "skins" else _card_tags()
	for tag in tags:
		var button := Button.new()
		button.theme_type_variation = &"TagButton"
		button.text = tag[0] + "  ×"
		button.custom_minimum_size.y = 40
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		button.pressed.connect(tag[1])
		%Tags.add_child(button)


# ---------- 卡牌网格 ----------

func _build_cards() -> void:
	for id in CardDB.all():
		var face := CardFace.new()
		if CardDB.card(id).type == "character":
			face.show_cards(id, "")
		else:
			face.show_cards("", id)
		var cell := Control.new()
		cell.mouse_filter = MOUSE_FILTER_PASS
		cell.add_child(face)
		# 点卡打开细看面板：按下和松开的位置差不多才算点击（拖动是在滚动网格）
		var character: bool = CardDB.card(id).type == "character"
		_peek.watch_with(cell, func(): return [shown_id(id), ""] if character else ["", id], open_detail.bind(id))
		_grid.add_child(cell)
		_cells[id] = cell


## 皮肤分区的网格：和卡牌的网格同一块地方，按文件的先后；点一格打开细看、停在这张皮肤上
func _build_skins() -> void:
	_skin_scroll.name = "SkinScroll"
	_skin_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 100)
	_skin_scroll.add_child(margin)
	_skin_grid.name = "SkinGrid"
	_skin_grid.add_theme_constant_override("h_separation", roundi(GAP))
	_skin_grid.add_theme_constant_override("v_separation", roundi(SKIN_ROW_GAP))
	margin.add_child(_skin_grid)
	add_child(_skin_scroll)
	move_child(_skin_scroll, $Scroll.get_index() + 1)
	for id in SkinDB.all():
		var tile := SkinTile.make(id, 0.6)
		tile.tapped.connect(open_skin.bind(id))
		_skin_grid.add_child(tile)
		_skin_cells[id] = tile


## 顶栏：左边"卡牌 / 皮肤"两个标签，右边钻石的数
func _build_head() -> void:
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 0)
	var group := ButtonGroup.new()
	for key in TABS:
		var button := TabButton.new(tr("ui.book." + key), "")
		button.name = "Tab_" + key
		button.touch_hit = global_var.touch
		button.button_group = group
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		button.pressed.connect(set_tab.bind(key))
		tabs.add_child(button)
		_tabs[key] = button
	$Head.add_child(tabs)
	$Head.move_child(tabs, 0)
	var diamonds := HBoxContainer.new()
	diamonds.name = "Diamonds"
	diamonds.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.texture = DIAMOND
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(38, 38)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	diamonds.add_child(icon)
	_diamonds.text = str(SaveData.diamonds())
	_diamonds.size_flags_vertical = SIZE_SHRINK_CENTER
	diamonds.add_child(_diamonds)
	$Head.add_child(diamonds)


## 侧栏宽度、网格列数和卡牌缩放按画布宽度算
func _layout() -> void:
	var wide := size.x >= WIDE
	# 侧栏（左上角的返回和筛选）整个挪进安全区，底色铺到屏幕边
	var safe := SafeArea.margins(get_viewport())
	$Rail/Margin.add_theme_constant_override("margin_left", 26 + roundi(safe.left))
	$Rail/Margin.add_theme_constant_override("margin_top", roundi(HitButton.top_inset() + safe.top) + 2)
	var rail: float = (520.0 if wide else 470.0) + safe.left
	var columns := 6 if wide else 5
	var left := rail + 40
	var right: float = size.x - 50 - safe.right
	var card_scale := (right - left - (columns - 1) * GAP) / columns / CardFace.WIDTH
	$Rail.position = Vector2.ZERO
	$Rail.size = Vector2(rail, size.y)
	# 顶栏右边给齿轮让出地方
	var head_right: float = size.x - safe.right - GameMenu.GEAR_INSET.x - GameMenu.GEAR_SIZE - 24
	$Head.position = Vector2(left, 3)
	$Head.size = Vector2(head_right - left, 70)
	$Scroll.position = Vector2(left, HEAD)
	$Scroll.size = Vector2(size.x - 20 - safe.right - left, size.y - HEAD)
	_skin_scroll.position = $Scroll.position
	_skin_scroll.size = $Scroll.size
	_skin_grid.columns = columns
	$Fade.position = Vector2(rail, size.y - 120)
	$Fade.size = Vector2(size.x - rail, 120)
	_grid.columns = columns
	for cell in _cells.values():
		var face: CardFace = cell.get_child(0)
		face.display_scale = card_scale
		cell.custom_minimum_size = face.get_size()
		face.position = face.get_size() / 2
	for tile in _skin_cells.values():
		tile.set_card_scale(card_scale)

