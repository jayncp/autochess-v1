class_name VersusResult
extends Control
## 多人一局结束的名次表（样稿 mockups/versus/battle_rank）：一列，从第 1 名往下：名次（并列的写一样的数）、头像圈、名字、第几回合出局、人机的记号、
## 最后的阵容（真实的站位）。第 1 名金底，自己的白框。下面房主是"退出""回到房间"，别人是"退出房间"和等房主的样子。
## 一局结束之后就不变了：打开时画一次。

signal leave_room
## 房主点了"回到房间"
signal to_room

const MAX_WIDTH := 1500.0
const GAP := 8.0
const BUTTON_H := {false: 72.0, true: HitButton.PHONE_BUTTON}

var view := {}
## 自己坐的（出局之后接管过别的座位的有两个）
var mine := []
var hosting := false
## 从上到下的每一行（meta "seat"）
var rows: Array[Control] = []
var _head := VersusLook.row(22)
var _buttons := VersusLook.row(40)


## no 是自己的公开的号（VersusClient.no）
static func create(view_: Dictionary, room: Dictionary, no: int, hosting_: bool) -> VersusResult:
	var page := VersusResult.new()
	page.name = "VersusResult"
	page.view = view_
	page.hosting = hosting_
	page.mine = range(room.seats.size()).filter(func(i): return room.seats[i].get("no", 0) == no)
	return page


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var background := TextureRect.new()
	background.texture = preload("res://assets/backgrounds/battle.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(background)
	add_child(VersusLook.dim(0.86))
	_head.add_child(UiLabel.title("ui.versus.ranking", 56, 76.0))
	var turn := UiLabel.make(tr("ui.versus.turn") % view.turn, UiStyle.SERIF_HEAVY, 30, Color("ffe9b0"))
	turn.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(turn)
	add_child(_head)
	_build_buttons()
	GameMenu.add_gear(self, open_menu)
	resized.connect(_layout)
	_layout()
	Audio.play("victory" if mine.any(func(i): return view.seats[i].rank == 1) else "panel_open")


func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, "ui.versus.leave", preload("res://assets/ui/icons/home.png"))
	menu.back_pressed.connect(func(): leave_room.emit())
	return menu


func _build_buttons() -> void:
	_buttons.name = "Buttons"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	var size_ := Vector2(260, BUTTON_H[global_var.touch])
	var quit := UiButton.make("ui.versus.quit" if hosting else "ui.versus.leave", &"", size_, 32)
	quit.name = "Leave"
	quit.pressed.connect(func(): leave_room.emit())
	_buttons.add_child(quit)
	var again := UiButton.make("ui.versus.to_room" if hosting else "ui.versus.wait_host", &"PrimaryButton" if hosting else &"", size_, 32)
	again.name = "ToRoom" if hosting else "WaitHost"
	again.disabled = not hosting
	if not hosting:
		again.icon = VersusLook.icon("pre_battle")
		again.add_theme_constant_override("icon_max_width", 28)
	again.pressed.connect(func(): to_room.emit())
	_buttons.add_child(again)
	for button in [quit, again]:
		button.touch_hit = true
		button.focus_mode = FOCUS_NONE
	add_child(_buttons)


func _layout() -> void:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var top: float = HitButton.top_inset() + safe.top
	_head.size = _head.get_combined_minimum_size()
	_head.position = Vector2(safe.left + (24 if touch else 40), top + (GameMenu.GEAR_SIZE - _head.size.y) / 2)
	var bottom := size.y - maxf(20, safe.bottom)
	var button_h: float = BUTTON_H[touch]
	_buttons.size = _buttons.get_combined_minimum_size()
	_buttons.position = Vector2((size.x - _buttons.size.x) / 2, bottom - button_h)
	var from := 108.0 if touch else 104.0
	var width := minf(size.x - safe.left - safe.right - 80, MAX_WIDTH)
	# 两边都让开右上角的齿轮
	width = minf(width, size.x - 2 * (safe.right + GameMenu.GEAR_INSET.x + GameMenu.GEAR_SIZE + 40))
	var order := range(view.seats.size())
	order.sort_custom(func(a, b): return [view.seats[a].rank, a] < [view.seats[b].rank, b])
	var height: float = (bottom - button_h - 18 - from - (order.size() - 1) * GAP) / order.size()
	height = minf(height, 110)
	for row in rows:
		remove_child(row)
		row.queue_free()
	rows = []
	for k in order.size():
		var row := _row(order[k], width, height)
		row.position = Vector2((size.x - width) / 2, from + k * (height + GAP))
		add_child(row)
		rows.append(row)


func _row(i: int, width: float, height: float) -> Control:
	var info: Dictionary = view.seats[i]
	var first: bool = info.rank == 1
	var row := Panel.new()
	row.name = "Rank%d" % i
	row.set_meta("seat", i)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.size = Vector2(width, height)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.29, 0.21, 0.05, 0.96) if first else Color(0.065, 0.085, 0.19, 0.95)
	box.border_color = UiStyle.GOLD if first else Color(UiStyle.SEATS[i], 0.7)
	box.set_border_width_all(2)
	box.set_corner_radius_all(12)
	box.shadow_color = Color(1, 0.78, 0.43, 0.4) if first else Color(0, 0, 0, 0.5)
	box.shadow_size = 16 if first else 8
	row.add_theme_stylebox_override("panel", box)
	if i in mine:
		var ring := Panel.new()
		ring.name = "Me"
		ring.mouse_filter = MOUSE_FILTER_IGNORE
		ring.position = Vector2(-4, -4)
		ring.size = row.size + Vector2(8, 8)
		var line := StyleBoxFlat.new()
		line.draw_center = false
		line.border_color = Color.WHITE
		line.set_border_width_all(3)
		line.set_corner_radius_all(15)
		ring.add_theme_stylebox_override("panel", line)
		row.add_child(ring)
	var inside := VersusLook.row(16)
	inside.position = Vector2(14, 0)
	inside.size = Vector2(width - 36, height)
	row.add_child(inside)
	var rank := UiLabel.make(str(info.rank), UiStyle.SERIF_HEAVY, roundi(minf(60, height * 0.7)), Color("ffe08a") if first else Color(1, 1, 1, 0.75))
	rank.name = "Number"
	rank.custom_minimum_size.x = 64
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.size_flags_vertical = SIZE_SHRINK_CENTER
	inside.add_child(rank)
	inside.add_child(VersusFace.make(info.avatar, height - 10, i))
	inside.add_child(VersusLook.who(info.name, i, 28, 240))
	if info.out_turn:
		var out := UiLabel.make(tr("ui.versus.out_at") % info.out_turn, UiStyle.SANS_MEDIUM, 20, Color(1, 0.94, 0.84, 0.65))
		out.name = "Out"
		out.size_flags_vertical = SIZE_SHRINK_CENTER
		inside.add_child(out)
	if info.bot:
		inside.add_child(VersusLook.state_mark("bot", 36))
	var space := Control.new()
	space.mouse_filter = MOUSE_FILTER_IGNORE
	space.size_flags_horizontal = SIZE_EXPAND_FILL
	inside.add_child(space)
	var units := VersusLook.row(12)
	units.name = "Units"
	units.size_flags_vertical = SIZE_SHRINK_CENTER
	for unit in info.lineup:
		units.add_child(UnitPortrait.small(unit[0], unit[1], minf(62, height - 22)))
	inside.add_child(units)
	return row
