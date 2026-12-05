extends Control
## 科研模式：双方都可以自由摆阵（上面一排是对方，下面一排是我方），然后开战。
## 从选卡区把卡拖到任意卡位，场上的卡拖到别的卡位或拖回选卡区移除（拖放见 sandbox_board）；点卡打开细看面板。
## 选卡区右上角的"我方 / 对方"决定双击选卡区的角色时放到哪一方，阵容码面板也默认打开这一方。
## 右列：标题、开始战斗、交换双方、清空全部、阵容码；右上角齿轮菜单（紧凑模式、返回主菜单）。布局按画布大小算；紧凑模式下双方队列换成紧凑卡，选卡区放大。

signal back_to_menu
signal start_battle

const MARGIN := 14.0
const GAP_ROWS := 22.0

## 双方阵容：1 是对方（上面一排），2 是我方；每个卡位是 [角色 id, 装备 id] 或 []
var lineups := {1: [], 2: []}

@onready var _board = $board
@onready var _picker: CardPicker = $Picker
var _slots := {1: [], 2: []}
var _enemy_tag := SideTag.new(tr("ui.board.enemy"), true)
var _ally_tag := SideTag.new(tr("ui.board.ally"), false)
var _peek := CardPeek.new()


func _ready() -> void:
	for side in [1, 2]:
		lineups[side] = []
		for i in BoardLayout.SLOTS:
			lineups[side].append([])
			var slot: CardSlot = preload("res://scenes/components/card_slot.tscn").instantiate()
			slot.number = i + 1
			slot.set_meta("side", side)
			slot.set_meta("index", i)
			get_node("slots_%d" % side).add_child(slot)
			_slots[side].append(slot)
	add_child(_enemy_tag)
	add_child(_ally_tag)
	add_child(_peek)
	_board.peek = _peek
	# 手机上按钮变大：交换双方、清空全部并排，阵容码在下一行，右列矮一些
	if global_var.touch:
		var column: VBoxContainer = $RightColumn
		for pair in [[$RightColumn/Swap, $RightColumn/Clear], [$RightColumn/LineupCode]]:
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 24)  # 两个按钮相邻的菱形不碰到一起
			row.mouse_filter = MOUSE_FILTER_IGNORE
			column.add_child(row)
			for button in pair:
				button.reparent(row)
	HitButton.space_column($RightColumn)
	_picker.attach_peek(_peek)
	GameMenu.add_gear(self, open_menu)
	_picker.tapped.connect(open_picker_detail.bind(true))
	_picker.detail_requested.connect(open_picker_detail)
	_picker.drag_started.connect(_board.start_drag_new)
	_picker.tab_changed.connect(refresh)
	resized.connect(_layout)
	# 从战斗回来时重新布局（战斗里可能切了紧凑模式）
	visibility_changed.connect(func():
		if visible:
			_layout())
	_layout()


func _on_back_button_pressed() -> void:
	back_to_menu.emit()



func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, true)
	menu.back_pressed.connect(_on_back_button_pressed)
	menu.compact_changed.connect(_layout)
	return menu


# ---------- 阵容 ----------

## 设置一个卡位：card_id 为空表示清空
func set_unit(side: int, index: int, card_id: String, equip_id := "") -> void:
	lineups[side][index] = [card_id, equip_id] if card_id else []
	refresh()


## 把一张卡放到卡位上：角色替换角色（装备保留），装备装到角色身上（没有角色时不能装，已有装备就换掉）
func place(side: int, index: int, id: String) -> void:
	var unit: Array = lineups[side][index]
	if CardDB.card(id).type == "character":
		lineups[side][index] = [id, unit[1] if unit else ""]
	elif unit:
		lineups[side][index] = [unit[0], id]
	refresh()


## 两个卡位互换（空的就是移过去）
func move_unit(from_side: int, from_index: int, to_side: int, to_index: int) -> void:
	var moving: Array = lineups[from_side][from_index]
	lineups[from_side][from_index] = lineups[to_side][to_index]
	lineups[to_side][to_index] = moving
	refresh()


func swap_sides() -> void:
	var top: Array = lineups[1]
	lineups[1] = lineups[2]
	lineups[2] = top
	refresh()


func clear_all() -> void:
	for side in [1, 2]:
		for i in BoardLayout.SLOTS:
			lineups[side][i] = []
	refresh()


func _on_clear_pressed() -> void:
	if await Dialog.confirm(self, tr("ui.sandbox.clear"), tr("ui.sandbox.clear_confirm")).closed:
		clear_all()


## 选卡区的卡的细看面板（没有按钮）；点一下打开的（double）角色可以双击上场
func open_picker_detail(id: String, double := false) -> CardDetail:
	var character: bool = CardDB.card(id).type == "character"
	var options := {"default": deploy_picked.bind(id)} if character and double else {}
	return CardDetail.open(self, id if character else "", "" if character else id, options)


## 双击选卡区的角色：放到右上角选的那一方的第一个空卡位；没有空位时选卡区那张牌抖一下
func deploy_picked(id: String) -> void:
	var side: int = _picker.side
	var index: int = lineups[side].find([])
	if index < 0:
		CardDetail.shake(_picker.cell(id))
	else:
		place(side, index, id)


## 阵容码面板：打开时是选卡区右上角选的那一方，可以导出、导入
func open_lineup_code() -> LineupCodePanel:
	var panel := LineupCodePanel.open(self, lineups, _picker.side, true)
	panel.imported.connect(func(side: int, slots: Array):
		lineups[side] = slots.duplicate(true)
		refresh())
	return panel


## 战斗阵容：按卡位从左到右，跳过空的
func battle_lineup(side: int) -> Array:
	return lineups[side].filter(func(u): return not u.is_empty())


func _on_start_battle_pressed() -> void:
	if battle_lineup(1).is_empty() or battle_lineup(2).is_empty():
		Dialog.notice(self, tr("ui.dialog.hint"), tr("ui.sandbox.need_both"))
		return
	global_var.battle_card_list_1 = battle_lineup(1).map(func(u): return u[0])
	global_var.battle_equip_list_1 = battle_lineup(1).map(func(u): return u[1])
	global_var.battle_card_list_2 = battle_lineup(2).map(func(u): return u[0])
	global_var.battle_equip_list_2 = battle_lineup(2).map(func(u): return u[1])
	global_var.battle_level = ""
	start_battle.emit()


## 右列的标题（和它下面的空白）显示不显示
func _show_title(on: bool) -> void:
	var title: Control = $RightColumn/Title
	title.visible = on
	var after := title.get_index() + 1
	if after < $RightColumn.get_child_count() and $RightColumn.get_child(after).get_class() == "Control":
		$RightColumn.get_child(after).visible = on


## 按阵容重摆卡牌
func refresh() -> void:
	_board.render(_slots)
	_picker.refresh_cards()


## 两排卡位和选卡区上下排开，共享高度：卡位的缩放受宽度和高度限制；
## 选卡区的卡填满剩下的高度（最大缩放 1），放得下和队列一样大的完整卡就用完整卡，否则用紧凑卡；
## 卡已经最大还有空余时，选卡区收紧，整体上下居中。都排在安全区里面（背景铺到边）
func _layout() -> void:
	var compact := GameSettings.compact
	var safe := SafeArea.margins(get_viewport())
	var height: float = size.y - safe.top - safe.bottom
	var row_unit := BoardLayout.card_height(1, compact)
	var picker_head := CardPicker.head_height()
	var fit := (height - 2 * MARGIN - 2 * GAP_ROWS - picker_head - 30) / (2 * row_unit + BoardLayout.card_height(1, true))
	var columns := BoardLayout.columns(safe.left + BoardLayout.TAG_COLUMN, size.x - safe.right - BoardLayout.RIGHT_COLUMN, fit)
	var card_scale: float = columns.scale
	var row_height := row_unit * card_scale

	var picker_height := height - 2 * MARGIN - 2 * (row_height + GAP_ROWS)
	var room := picker_height - picker_head - 22
	var picker_scale := minf(1.0, room / BoardLayout.card_height(1, false))
	var full := picker_scale >= card_scale
	if not full:
		picker_scale = minf(1.0, room / BoardLayout.card_height(1, true))
	var spare := maxf(0, room - BoardLayout.card_height(picker_scale, not full))
	picker_height -= spare
	var top: float = safe.top + MARGIN + spare / 2
	var tops := {1: top, 2: top + row_height + GAP_ROWS}
	var picker_top: float = tops[2] + row_height + GAP_ROWS

	for side in [1, 2]:
		for i in BoardLayout.SLOTS:
			var slot: CardSlot = _slots[side][i]
			slot.size = Vector2(columns.width, row_height)
			slot.position = Vector2(columns.center.call(i), tops[side] + row_height / 2)
	_board.lineup_look = [card_scale, compact]
	_picker.position = Vector2(safe.left + 30, picker_top)
	_picker.size = Vector2(size.x - safe.left - safe.right - 60, picker_height)
	_picker.layout(picker_scale, not full)

	var tag_x: float = safe.left + (BoardLayout.TAG_COLUMN - SideTag.WIDTH) / 2 + 8
	_enemy_tag.position = Vector2(tag_x, tops[1] + (row_height - _enemy_tag.size.y) / 2)
	_ally_tag.position = Vector2(tag_x, tops[2] + (row_height - _ally_tag.size.y) / 2)
	var column: VBoxContainer = $RightColumn
	# 右列和两排的分界居中对齐，但不压住右上角的齿轮，按钮的点击范围也不伸进选卡区；放不下时不显示标题
	var gear_bottom: float = safe.top + HitButton.top_inset() + GameMenu.GEAR_SIZE + 10
	var room_bottom: float = picker_top - 8 - HitButton.column_overhang(column)
	for title in [true, false]:
		_show_title(title)
		column.size = column.get_combined_minimum_size()
		var y := maxf(gear_bottom, tops[1] + row_height + GAP_ROWS / 2 - column.size.y / 2)
		column.position = Vector2((columns.right + size.x - safe.right - column.size.x) / 2, minf(y, room_bottom - column.size.y))
		if column.position.y >= gear_bottom:
			break
	refresh()
