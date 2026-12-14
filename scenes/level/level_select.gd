extends Control
## 关卡选择：标签页分教学关、解谜关（LevelDB.GROUPS，没有关卡的组灰着、写"即将开放"），默认第一个有关卡的组；
## 一行三个关卡，点关卡直接进入，点右边的箭头展开详情（同时只展开一个），
## 详情横跨整行、插在这一行下面，内容是敌方阵容（放不下时左右拖动；PC 悬停、手机长按头像快看，点头像或装备圈打开细看面板）和"进入关卡"。
## 还不能打的关（教学关按顺序解锁，LevelDB.is_unlocked）压暗、角上一把锁，没有展开的箭头，点了抖一下。
## 布局按画布大小算（列表放在背景图的告示板上），画布宽度随屏幕变化时也适用。

signal back_to_menu
signal select_level(level_id)

## 背景图的尺寸和告示板的位置（左右各留 BOARD_SIDE，上边在 BOARD_TOP）；背景按宽度铺满、顶端对齐
const BACKGROUND_SIZE := Vector2(1664, 936)
const BOARD_SIDE := 150.0
const BOARD_TOP := 232.0
const COLUMNS := 3
const MAX_LIST_WIDTH := 1700.0
const HINT := Color(1, 0.94, 0.84, 0.75)

var _open := ""  # 展开详情的关卡
var _group := ""  # 选中的标签页（关卡的组）
var _peek := CardPeek.new()

@onready var _rows: VBoxContainer = %Rows
@onready var _background: TextureRect = $Background


func _ready() -> void:
	add_child(_peek)
	GameMenu.add_gear(self, open_menu)
	_build_tabs()
	_rebuild()
	resized.connect(_layout)
	# 左上角的返回在安全区里面，离边和右上角的齿轮一样
	var safe := SafeArea.margins(get_viewport())
	$Head.position = Vector2(safe.left + GameMenu.GEAR_INSET.x, HitButton.top_inset() + safe.top)
	_layout()


func _on_back_button_pressed() -> void:
	back_to_menu.emit()


## 齿轮菜单；从菜单里打开设置清除了闯关记录、切了开发模式，关掉设置时刷新已通关和解锁的样子
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self)
	menu.back_pressed.connect(_on_back_button_pressed)
	menu.settings_closed.connect(_rebuild)
	return menu


## 切到一个标签页（关卡的组）
func set_group(group: String) -> void:
	_group = group
	_open = ""
	_rebuild()


## 展开或收起一个关卡的详情（还不能打的关不展开）
func toggle_level(level_id: String) -> void:
	if not LevelDB.is_unlocked(level_id):
		return
	_open = "" if _open == level_id else level_id
	_rebuild()


## 进入关卡（还不能打的关不进）
func enter_level(level_id: String) -> void:
	if LevelDB.is_unlocked(level_id):
		select_level.emit(level_id)


## 对方阵容里的一个单位（或它的装备）：细看面板，没有按钮；未知的打不开，头像抖一下
func open_detail(card_id: String, equip_id: String, item: CanvasItem = null) -> CardDetail:
	var detail := CardDetail.open(self, card_id, equip_id)
	if detail == null and item:
		UiDraw.shake(item)
	return detail


func _layout() -> void:
	var background_scale := maxf(size.x / BACKGROUND_SIZE.x, size.y / BACKGROUND_SIZE.y)
	_background.size = BACKGROUND_SIZE * background_scale
	_background.position = Vector2((size.x - _background.size.x) / 2, 0)
	var board_left := BOARD_SIDE * background_scale + _background.position.x
	var board_top := BOARD_TOP * background_scale
	var width := minf(MAX_LIST_WIDTH, size.x - 2 * board_left - 80)
	$Tabs.size = $Tabs.get_combined_minimum_size()
	$Tabs.position = Vector2((size.x - $Tabs.size.x) / 2, board_top - 4)
	# 列表右边留出对号伸出的部分和滚动条
	$List.position = Vector2((size.x - width) / 2, board_top + 62)
	$List.size = Vector2(width + 36, size.y - $List.position.y)
	$Fade.position = Vector2($List.position.x, size.y - 120)
	$Fade.size = Vector2(width, 120)


## 标签页：一组一个，写关卡数；没有关卡的灰着、写"即将开放"
func _build_tabs() -> void:
	var group := ButtonGroup.new()
	for key in LevelDB.GROUPS:
		var count := LevelDB.in_group(key).size()
		var tab := TabButton.new(tr("ui.level_select." + key), str(count) if count else tr("ui.level_select.coming"))
		tab.name = key.capitalize()
		tab.button_group = group
		tab.disabled = count == 0
		tab.pressed.connect(set_group.bind(key))
		if _group == "" and count:
			_group = key
			tab.button_pressed = true
		$Tabs.add_child(tab)


## 重新排列表：每行三个，展开的关卡所在的行下面插入详情
func _rebuild() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var ids := LevelDB.in_group(_group)
	for start in range(0, ids.size(), COLUMNS):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 22)
		var open_tile: LevelTile = null
		for i in range(start, start + COLUMNS):
			if i >= ids.size():
				var filler := Control.new()
				filler.size_flags_horizontal = SIZE_EXPAND_FILL
				row.add_child(filler)
				continue
			var tile := LevelTile.new()
			tile.number = i + 1
			tile.title = tr("level." + ids[i])
			tile.open = ids[i] == _open
			tile.cleared = SaveData.is_cleared(ids[i])
			tile.locked = not LevelDB.is_unlocked(ids[i])
			tile.enter_requested.connect(enter_level.bind(ids[i]))
			tile.detail_requested.connect(toggle_level.bind(ids[i]))
			row.add_child(tile)
			if tile.open:
				open_tile = tile
		_rows.add_child(row)
		if open_tile:
			_rows.add_child(_detail(_open, open_tile))


## 详情：敌方阵容和"进入关卡"，顶上一个小箭头指向展开的关卡
func _detail(level_id: String, tile: LevelTile) -> Control:
	var level := LevelDB.level(level_id)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"DetailPanel"
	panel.draw.connect(_draw_pointer.bind(panel, tile))
	tile.resized.connect(panel.queue_redraw)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, {"left": 34, "top": 10, "right": 30, "bottom": 22}[side])
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	margin.add_child(row)

	var label := VBoxContainer.new()
	label.alignment = BoxContainer.ALIGNMENT_CENTER
	label.add_theme_constant_override("separation", 8)
	label.add_child(_text(tr("ui.level_select.enemy"), 22, HINT))
	label.add_child(_count(level.enemy.size()))
	row.add_child(label)

	# 阵容：放不下时可以左右拖动，右边渐隐
	var strip := Control.new()
	strip.size_flags_horizontal = SIZE_EXPAND_FILL
	strip.custom_minimum_size.y = 200
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	strip.add_child(scroll)
	var units_margin := MarginContainer.new()
	units_margin.add_theme_constant_override("margin_left", 26)
	units_margin.add_theme_constant_override("margin_top", 20)
	units_margin.add_theme_constant_override("margin_right", 40)
	units_margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(units_margin)
	var units := HBoxContainer.new()
	units.add_theme_constant_override("separation", 40)
	units_margin.add_child(units)
	for i in level.enemy.size():
		var portrait := UnitPortrait.new(level.enemy[i][0], level.enemy[i][1], i + 1)
		var open_unit := open_detail.bind(portrait.card_id, portrait.equip_id, portrait.head)
		_peek.watch(portrait.head, portrait.card_id, portrait.equip_id, open_unit)
		if portrait.ring:
			var open_equip := open_detail.bind("", portrait.equip_id, portrait.ring)
			_peek.watch(portrait.ring, "", portrait.equip_id, open_equip)
		units.add_child(portrait)
	var fade := TextureRect.new()
	fade.texture = _fade_texture()
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	fade.offset_left = -120
	strip.add_child(fade)
	var bar := scroll.get_h_scroll_bar()
	bar.changed.connect(func(): fade.visible = bar.max_value > bar.page)
	row.add_child(strip)

	var enter := UiButton.make("ui.level_select.enter", &"PrimaryButton", Vector2(250, 80), 30)
	enter.size_flags_vertical = SIZE_SHRINK_CENTER
	enter.pressed.connect(enter_level.bind(level_id))
	row.add_child(enter)
	return panel


## 详情顶上的小箭头，指向展开的关卡
func _draw_pointer(panel: PanelContainer, tile: LevelTile) -> void:
	var x := tile.position.x + tile.size.x / 2
	var r := 15.0
	var fill := (panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color
	panel.draw_colored_polygon(PackedVector2Array([Vector2(x - r, 1), Vector2(x, 1 - r), Vector2(x + r, 1)]), fill)
	panel.draw_polyline(PackedVector2Array([Vector2(x - r, 0), Vector2(x, -r), Vector2(x + r, 0)]), UiStyle.GOLD, 2, true)


func _text(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## "共 4 人"：数字大一号
func _count(n: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var parts := tr("ui.level_select.enemy_count").split("%s")
	box.add_child(_text(parts[0].strip_edges(), 22, HINT))
	var number := _text(str(n), 26, Color.WHITE)
	number.add_theme_font_override("font", UiStyle.SANS_BOLD)
	box.add_child(number)
	box.add_child(_text(parts[1].strip_edges(), 22, HINT))
	return box


func _fade_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.03, 0.04, 0.1, 0), Color(0.03, 0.04, 0.1, 0.97)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	return texture

