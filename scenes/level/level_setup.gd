extends Control
## 闯关布阵（构筑阶段）：上面一排是对方，中间一排是我方的卡位，底部一整行是手牌；
## 右列是关卡名（和对方一排对齐）、上场计数、"开始战斗"、整理手牌（和我方一排对齐）。
## 右上角齿轮菜单（阵容码、设置、退出回关卡选择）。
## 有开场文字的关（教学关）进来先弹开场的框（LevelIntro），关卡名左边一个书的按钮再打开。
## 打赢了记通关，第一次通关给钻石、按条件发皮肤（LevelDB.clear），战斗结束时的结果那里带"+钻石"、弹获得皮肤的提示。
## 战斗结束时的按钮：输了、平了是"再试一次"（回这一页，阵容留着）、"关卡选择"；赢了是"下一关"（同一组里的下一关，
## 这一组的最后一关没有）、"关卡选择"。
## 布局按画布大小算，多出来的高度给手牌；紧凑模式下双方队列换成紧凑卡，腾出的高度也给手牌。拖放规则在 advanced_card_manager。

signal back_to_level_select
## 战斗结束时点了"下一关"：进同一组里的下一关（id）
signal next_level(id: String)
signal start_battle(options: Dictionary)

const PLAY_ICON := preload("res://assets/ui/icons/play.png")
const RETRY_ICON := preload("res://assets/ui/icons/refresh.png")
const BACK_ICON := preload("res://assets/ui/icons/back.png")

## 对方一排的缩放（非紧凑模式）
const ENEMY_SCALE := 0.6
const MARGIN := 14.0
const GAP_ENEMY_ALLY := 30.0
const GAP_ALLY_HAND := 24.0
## 右列和手牌之间至少空这么多
const GAP_COLUMN_HAND := 16.0
## 手牌最大缩放；紧凑模式下队列的缩放要保证手牌至少能按 HAND_MIN 显示
const HAND_MAX := 1.0
const HAND_MIN := 0.87

var level_id
## 卡位上限（关卡数据的 slots，默认 7）
var slot_limit := BoardLayout.SLOTS

@onready var _cards = $advanced_card_manager
@onready var _hand = $player_hand
var _enemy_tag := SideTag.new(tr("ui.board.enemy"), true)
var _ally_tag := SideTag.new(tr("ui.board.ally"), false)
var _peek := CardPeek.new()


func _ready() -> void:
	var level := LevelDB.level(level_id)
	slot_limit = level.get("slots", BoardLayout.SLOTS)
	%Name.text = tr("level." + level_id)
	%Subtitle.text = tr("ui.level_setup.subtitle") % [tr("ui.level_select." + level.group), LevelDB.number(level_id)]
	%Limit.text = "/ %d" % slot_limit
	if LevelDB.has_intro(level_id):
		var intro := HitButton.make(LevelIntro.ICON, 50)
		intro.name = "Intro"
		intro.size_flags_vertical = SIZE_SHRINK_CENTER
		intro.pressed.connect(open_intro)
		# 放在关卡名左边：手机上点击范围扩到 110，放右边会和右上角的齿轮重叠
		$Title/NameRow.add_child(intro)
		$Title/NameRow.move_child(intro, 0)
	for i in BoardLayout.SLOTS:
		var slot: CardSlot = preload("res://scenes/components/card_slot.tscn").instantiate()
		slot.number = i + 1
		slot.locked = i >= slot_limit
		$player_card_slots.add_child(slot)
	add_child(_enemy_tag)
	add_child(_ally_tag)
	add_child(_peek)
	_cards.peek = _peek
	# 手机上右列按钮的点击范围扩到 110，按钮之间留够空、点击范围不重叠
	HitButton.space_column($RightColumn)
	GameMenu.add_gear(self, open_menu)
	_cards.lineup_changed.connect(_update_count)
	resized.connect(_layout)
	# 从战斗回来时重新布局（战斗里可能切了紧凑模式）
	visibility_changed.connect(func():
		if visible:
			_layout())
	_layout()
	_update_count()
	if LevelDB.has_intro(level_id):
		open_intro()


## 开场的框：进关时弹一次，关卡名左边的按钮再打开
func open_intro() -> LevelIntro:
	return LevelIntro.open(self, level_id)


func _on_back_button_pressed() -> void:
	back_to_level_select.emit()


## 齿轮菜单：继续、阵容码（我方场上的，只能导出）、设置（关掉时按新的紧凑模式重新布局）、退出回关卡选择
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self)
	menu.add_lineup_code(lineup())
	menu.back_pressed.connect(_on_back_button_pressed)
	menu.settings_closed.connect(_layout)
	return menu


func _on_start_battle_pressed() -> void:
	var mine := lineup()
	# 至少上场一个角色（装备不能单独上场，所以场上的卡都有角色）
	if mine.is_empty():
		Dialog.notice(self, tr("ui.dialog.hint"), tr("ui.level_setup.need_character"))
		return
	var enemy: Array = LevelDB.level(level_id).enemy.map(func(u): return [u[0], u[1]])
	start_battle.emit({"lineups": {1: enemy, 2: mine}, "ending": _ending})


## 战斗结束时（battle.gd 的 options.ending）：输了、平了是"再试一次"（回这一页，阵容留着）、"关卡选择"；
## 打赢了记通关，结果那里带这次给的钻石，新拿到的皮肤弹提示，按钮是"下一关"（这一组的最后一关没有）、"关卡选择"
func _ending(winner: int) -> Dictionary:
	var to_select := {"text": "ui.level_setup.level_select", "icon": BACK_ICON, "style": "plain", "on_press": _on_back_button_pressed}
	if winner != 2:
		return {"buttons": [{"text": "ui.level_setup.retry", "icon": RETRY_ICON, "style": "primary", "on_press": func(): pass}, to_select]}
	var got := LevelDB.clear(level_id)
	var buttons := [to_select]
	var next := LevelDB.next(level_id)
	if next:
		buttons.push_front({"text": "ui.level_setup.next_level", "icon": PLAY_ICON, "style": "primary", "on_press": func(): next_level.emit(next)})
	else:
		to_select.style = "primary"
	return {"diamonds": got.diamonds, "skins": got.skins, "buttons": buttons}


## 我方场上的阵容：按卡位从左到右，每个单位 [角色, 装备]（装备为空字符串表示不带）
func lineup() -> Array:
	var units := []
	for slot in $player_card_slots.get_children():
		if slot.card_in_slot:
			units.append([slot.card_in_slot.card_id, slot.card_in_slot.equip_id])
	return units


func _update_count() -> void:
	%Deployed.text = str(lineup().size())


## 对方、我方、手牌三行上下居中排开；我方一排的缩放受宽度和高度限制；
## 多出来的高度给手牌（最大 1），再给对方一排（最大和我方一样大）。紧凑模式下队列是紧凑卡，手牌更大；
## 这时我方一排比右列矮，手牌往下让，不压住右列的按钮。都排在安全区里面（背景铺到边）
func _layout() -> void:
	var compact := GameSettings.compact
	var safe := SafeArea.margins(get_viewport())
	var height: float = size.y - safe.top - safe.bottom
	var full := BoardLayout.card_height(1, false)
	var short := BoardLayout.card_height(1, true)
	var fit: float
	if compact:
		fit = (height - 2 * MARGIN - GAP_ENEMY_ALLY - GAP_ALLY_HAND - full * HAND_MIN) / (2 * short)
	else:
		fit = (height - 2 * MARGIN - full * ENEMY_SCALE - GAP_ENEMY_ALLY - GAP_ALLY_HAND) / 2 / full
	var columns := BoardLayout.columns(safe.left + BoardLayout.TAG_COLUMN, size.x - safe.right - BoardLayout.RIGHT_COLUMN, fit)
	var card_scale: float = columns.scale
	var row_height := BoardLayout.card_height(card_scale, compact)
	var enemy_scale := card_scale if compact else minf(ENEMY_SCALE, card_scale)
	var enemy_height := BoardLayout.card_height(enemy_scale, compact)
	# 右列和我方一排居中对齐；右列比这一排高时，伸出的部分下面才放手牌
	var column_height: float = $RightColumn.get_combined_minimum_size().y
	var hand_gap := maxf(GAP_ALLY_HAND, (column_height - row_height) / 2 + GAP_COLUMN_HAND)
	# 多出来的高度先给手牌（最大 HAND_MAX），再给对方一排（最大和我方一样大），剩下的上下平分
	var room := height - 2 * MARGIN - enemy_height - GAP_ENEMY_ALLY - row_height - hand_gap
	var hand_scale := minf(HAND_MAX, room / full)
	if not compact:
		enemy_scale = minf(card_scale, enemy_scale + (room - full * hand_scale) / full)
		enemy_height = BoardLayout.card_height(enemy_scale, compact)
	var used := enemy_height + GAP_ENEMY_ALLY + row_height + hand_gap + full * hand_scale
	var enemy_y: float = safe.top + (height - used) / 2
	var ally_y := enemy_y + enemy_height + GAP_ENEMY_ALLY
	var hand_y := ally_y + row_height + hand_gap

	var enemy: Array = _cards.enemy_cards
	for i in enemy.size():
		enemy[i].set_look(enemy_scale, compact)
		enemy[i].position = Vector2(columns.center.call(i), enemy_y + enemy_height / 2)
	_cards.lineup_look = [card_scale, compact]
	# 拖动时的大图放在对方一排（上到屏幕顶，下到我方一排）
	_cards.preview = Rect2(0, safe.top + MARGIN / 2, size.x, ally_y - safe.top - MARGIN)
	var slots := $player_card_slots.get_children()
	for i in slots.size():
		var slot: CardSlot = slots[i]
		slot.size = Vector2(columns.width, row_height)
		slot.position = Vector2(columns.center.call(i), ally_y + row_height / 2)
		if slot.card_in_slot:
			slot.card_in_slot.set_look(card_scale, compact)
			slot.card_in_slot.move_to(slot.position, 0)
	_hand.layout(hand_y, safe.left + 40, size.x - safe.right - 40, hand_scale)
	# 手牌那一排（拖动时"放回手牌"）往下一直到屏幕边：牌在安全区里面，松手的范围放大
	var row: Rect2 = _hand.row_rect()
	_cards.hand_zone = Rect2(row.position, Vector2(row.size.x, size.y - row.position.y))

	var tag_x: float = safe.left + (BoardLayout.TAG_COLUMN - SideTag.WIDTH) / 2 + 8
	_enemy_tag.position = Vector2(tag_x, enemy_y + (enemy_height - _enemy_tag.size.y) / 2)
	_ally_tag.position = Vector2(tag_x, ally_y + (row_height - _ally_tag.size.y) / 2)
	var front: Control = $FrontMark
	front.size = front.get_combined_minimum_size()
	front.position = Vector2(columns.center.call(0) - front.size.x / 2, enemy_y + enemy_height + 2)
	var right_center: float = (columns.right + size.x - safe.right) / 2
	_center($Title, Vector2(right_center, enemy_y + enemy_height / 2))
	_center($RightColumn, Vector2(right_center, ally_y + row_height / 2))


func _center(control: Control, center: Vector2) -> void:
	control.size = control.get_combined_minimum_size()
	control.position = center - control.size / 2
