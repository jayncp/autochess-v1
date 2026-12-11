class_name BattleColumn
extends VBoxContainer
## 备战页面右下的战斗区（docs/plans/adventure-mvp-ui.md，样稿 design-workspace/mockups/adventure/）：
## - 这一回合的对手（FoeRow，整行能点：选了之后是查看对手，没选时打开选对手的那一层，有东西没选完时只能看）；
## - 一排图标按钮：查看对手、特殊事件（有事件没处理完时亮，打开事件的弹窗）、整理手牌；手机上之间留够空，点击范围各 110 不重叠；
## - 主按钮：按页面在等什么（AdventureBuild._waiting）写选择天赋、处理事件、选对手、开始战斗。
## 在手牌那一排的高度里排开（间距按高度定），手机上主按钮的点击范围不伸出安全区。点了做什么由页面接。

## 图标按钮的图形边长、之间的空；主按钮的宽、高、字号（PC、手机）
const ICON_BUTTON := {false: 66.0, true: 96.0}
const ICON_GAP := {false: 18, true: 24}
const START_WIDTH := {false: 290, true: 320}
const START_HEIGHT := {false: 84.0, true: 104.0}
const START_FONT := {false: 32, true: 34}
## 主按钮在等什么时写什么
const START_TEXT := {"talent": "ui.adventure.choose_talent", "event": "ui.event.handle", "pick": "ui.adventure.pick", "battle": "ui.battle.start"}

var foe_row := FoeRow.new()
var view_button: HitButton
var event_button: HitButton
var sort_button: HitButton
var start_button := UiButton.new()


## 搭起来：width 是这一列的宽（对手那一行按它排）
func build(width: float) -> void:
	var touch: bool = global_var.touch
	mouse_filter = MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 22)
	foe_row.room = width
	foe_row.name = "FoeRow"
	add_child(foe_row)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", ICON_GAP[touch])
	row.mouse_filter = MOUSE_FILTER_IGNORE
	for icon in ["eye", "compass", "sort"]:
		var button := HitButton.make(load("res://assets/ui/icons/%s.png" % icon), ICON_BUTTON[touch])
		button.name = icon.capitalize()
		row.add_child(button)
		if icon == "sort":
			sort_button = button
		elif icon == "eye":
			view_button = button
		else:
			event_button = button
	add_child(row)
	start_button.text = "ui.adventure.pick"
	start_button.theme_type_variation = &"PrimaryButton"
	start_button.custom_minimum_size = Vector2(START_WIDTH[touch], START_HEIGHT[touch])
	start_button.add_theme_font_size_override("font_size", START_FONT[touch])
	start_button.size_flags_horizontal = SIZE_SHRINK_CENTER
	start_button.touch_hit = true
	add_child(start_button)


## 按在等什么重画：主按钮的字和灰不灰（选择天赋、处理事件一直能点，选对手、开始战斗问 AdventureRun），
## 查看对手（选了才亮）、特殊事件（有事件没处理完时亮），对手那一行（这一局结束了就不能点）
func show_state(run: AdventureRun, waiting: String) -> void:
	start_button.text = START_TEXT[waiting]
	match waiting:
		"pick":
			start_button.disabled = run.can_pick(0) != ""
		"battle":
			start_button.disabled = run.can_battle() != ""
		_:
			start_button.disabled = false
	view_button.disabled = run.picked < 0
	event_button.disabled = run.player.event_offer().is_empty()
	foe_row.disabled = run.end != ""


## 摆在手牌那一排：左上角 at、宽 width、手牌那一排的高 hand_h；above 是这一排上面到队列的卡位还空多少
func layout(at: Vector2, width: float, hand_h: float, above: float, touch: bool) -> void:
	var battle_h: float = hand_h - (HitButton.HIT - START_HEIGHT[touch]) / 2 if touch else hand_h
	var content: float = FoeRow.PACK[touch] + ICON_BUTTON[touch] + START_HEIGHT[touch]
	var separation := int(clampf((battle_h - content) / 2, 8, 22))
	add_theme_constant_override("separation", separation)
	# 对手那一行的点击范围（手机上往 110 高扩）：往下伸到图标按钮的点击范围为止，往上伸到卡位为止；
	# 战斗区夹在队列和安全区的下边之间，三行都扩到 110 差一点放不下，就扩到碰上为止
	var stretch := maxf(0, HitButton.HIT - FoeRow.PACK[touch]) if touch else 0.0
	var down_room := maxf(0, separation - maxf(0, HitButton.HIT - ICON_BUTTON[touch]) / 2)
	var up_room := maxf(0, above + maxf(0, (battle_h - content - 2 * separation) / 2) - 2)
	foe_row.hit_down = minf(down_room, stretch / 2)
	foe_row.hit_up = minf(up_room, stretch - foe_row.hit_down)
	foe_row.hit_down = minf(down_room, stretch - foe_row.hit_up)
	position = at
	size = Vector2(width, battle_h)
