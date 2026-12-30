class_name VersusResult
extends Control
## 多人一局结束的名次表（样稿 mockups/versus/battle_rank）：一列，从第 1 名往下：名次（并列的写一样的数）、头像圈、名字、第几回合出局、人机的记号，
## 名字下面一行小的：等级、这一局一共拿到的金币、最后的阵容值多少金币、几胜几负几平；然后是天赋的小图标（点一下出说明）、最后的阵容（真实的站位）。第 1 名金底，自己的白框。下面房主是"退出""回到房间"，别人是"退出房间"和等房主的样子。
## 房主那边中间另有"分享"（这一局的对局记录的文件），客户端没有记录，也就没有这个按钮。
## 一局结束之后就不变了：打开时画一次。
## 从对局记录打开的（from_record）是同一张：不连房间，左上角返回、下面只有"分享"。没打完的标题后面写"未完成"，还活着的不写名次、
## 按生命排在前面，"第几回合出局"的位置写生命。

signal leave_room
## 房主点了"回到房间"
signal to_room
## 从对局记录打开的：回到列表
signal back

const MAX_WIDTH := 1500.0
const GAP := 8.0
## 名字和下面一行小字的那一块多宽；天赋多宽、图标多大（多了叠紧）；阵容按 7 个留位置，几行的天赋才对得齐
const INFO_W := 392.0
const TALENTS_W := 326.0
const TALENT := {false: 48.0, true: 52.0}
const UNIT := 62.0
const UNIT_GAP := 12
const BUTTON_H := {false: 72.0, true: HitButton.PHONE_BUTTON}

var view := {}
## 自己坐的（出局之后接管过别的座位的有两个）
var mine := []
var hosting := false
## 对局记录的文件（"分享"用），没有是 ""
var record_path := ""
## 从对局记录打开的：文件头（VersusRecord.read_header）；刚打完的是空的
var header := {}
## 从上到下的每一行（meta "seat"）
var rows: Array[Control] = []
var tips := TalentTips.new()
var _head := VersusLook.row(22)
var _buttons := VersusLook.row(40)


## no 是自己的公开的号（VersusClient.no）
static func create(view_: Dictionary, room: Dictionary, no: int, hosting_: bool, record_path_ := "") -> VersusResult:
	var page := VersusResult.new()
	page.name = "VersusResult"
	page.view = view_
	page.hosting = hosting_
	page.record_path = record_path_
	page.mine = range(room.seats.size()).filter(func(i): return room.seats[i].get("no", 0) == no)
	return page


## 从对局记录打开（列表里点得开的才来：文件头读得出来）
static func from_record(path: String) -> VersusResult:
	var page := VersusResult.new()
	page.name = "VersusResult"
	page.header = VersusRecord.read_header(path)
	page.view = VersusRecord.view_of(page.header)
	page.mine = page.header.mine
	page.record_path = path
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
	if header:
		var back_button := HitButton.make(preload("res://assets/ui/icons/back.png"), GameMenu.GEAR_SIZE)
		back_button.name = "Back"
		back_button.size_flags_vertical = SIZE_SHRINK_CENTER
		back_button.pressed.connect(func(): back.emit())
		_head.add_child(back_button)
	_head.add_child(UiLabel.title("ui.versus.ranking", 56, 76.0))
	var turn := UiLabel.make(tr("ui.versus.turn") % view.turn, UiStyle.SERIF_HEAVY, 30, Color("ffe9b0"))
	turn.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(turn)
	if header and header.end != VersusRecord.OVER:
		var unfinished := UiLabel.make("ui.records.abandon", UiStyle.SERIF_HEAVY, 30, Color(1, 1, 1, 0.6))
		unfinished.name = "Unfinished"
		unfinished.size_flags_vertical = SIZE_SHRINK_CENTER
		_head.add_child(unfinished)
	add_child(_head)
	_build_buttons()
	add_child(tips)
	GameMenu.add_gear(self, open_menu)
	resized.connect(_layout)
	_layout()
	if header.is_empty():
		Audio.play("victory" if mine.any(func(i): return view.seats[i].rank == 1) else "panel_open")


func open_menu() -> GameMenu:
	if header:
		var plain := GameMenu.open(self)
		plain.back_pressed.connect(func(): back.emit())
		return plain
	var menu := GameMenu.open(self, "ui.versus.leave", preload("res://assets/ui/icons/home.png"))
	menu.back_pressed.connect(func(): leave_room.emit())
	return menu


func _build_buttons() -> void:
	_buttons.name = "Buttons"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_buttons)
	var size_ := Vector2(260, BUTTON_H[global_var.touch])
	if header:
		_buttons.add_child(_share(size_))
		return
	var quit := UiButton.make("ui.versus.quit" if hosting else "ui.versus.leave", &"", size_, 32)
	quit.name = "Leave"
	quit.pressed.connect(func(): leave_room.emit())
	_buttons.add_child(quit)
	if record_path:
		_buttons.add_child(_share(size_))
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


func _share(size_: Vector2) -> UiButton:
	return RecordShare.button(self, func(): return record_path, size_, 32)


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
	var order := VersusRecord.ranking(view.seats)
	var height: float = (bottom - button_h - 18 - from - (order.size() - 1) * GAP) / order.size()
	height = minf(height, 110)
	for row in rows:
		remove_child(row)
		row.queue_free()
	rows = []
	tips.hide_tip()
	for k in order.size():
		var row := _row(order[k], width, height)
		row.position = Vector2((size.x - width) / 2, from + k * (height + GAP))
		add_child(row)
		move_child(tips, -1)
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
	var rank := UiLabel.make(str(info.rank) if info.rank else "", UiStyle.SERIF_HEAVY, roundi(minf(60, height * 0.7)), Color("ffe08a") if first else Color(1, 1, 1, 0.75))
	rank.name = "Number"
	rank.custom_minimum_size.x = 64
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.size_flags_vertical = SIZE_SHRINK_CENTER
	inside.add_child(rank)
	inside.add_child(VersusFace.make(info.avatar, height - 10, i))
	inside.add_child(_info(info, i))
	inside.add_child(tips.row(info.talents.map(func(t): return t.id), TALENTS_W, TALENT[global_var.touch], height - 8))
	var side := minf(UNIT, height - 22)
	var units := VersusLook.row(UNIT_GAP)
	units.name = "Units"
	units.alignment = BoxContainer.ALIGNMENT_END
	units.size_flags_horizontal = SIZE_EXPAND_FILL
	units.custom_minimum_size.x = RunState.LINEUP_SIZE * side + (RunState.LINEUP_SIZE - 1) * UNIT_GAP
	units.size_flags_vertical = SIZE_SHRINK_CENTER
	for unit in info.lineup:
		units.add_child(UnitPortrait.small(unit[0], unit[1], side))
	inside.add_child(units)
	return row


## 名字那一块：上面是名字、第几回合出局（没打完的写生命）、人机的记号，下面是等级和几个数
func _info(info: Dictionary, i: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Info"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.custom_minimum_size.x = INFO_W
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 4)
	var top := VersusLook.row(12)
	top.custom_minimum_size.y = 38
	top.add_child(VersusLook.who(info.name, i, 28, 186))
	if info.out_turn:
		var out := UiLabel.make(tr("ui.versus.out_at") % info.out_turn, UiStyle.SANS_MEDIUM, 20, Color(1, 0.94, 0.84, 0.65))
		out.name = "Out"
		out.size_flags_vertical = SIZE_SHRINK_CENTER
		top.add_child(out)
	elif info.rank == 0:
		var heart := TextureRect.new()
		heart.mouse_filter = MOUSE_FILTER_IGNORE
		heart.texture = RunLook.icon_of("life_full")
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.custom_minimum_size = Vector2(28, 28)
		heart.size_flags_vertical = SIZE_SHRINK_CENTER
		top.add_child(heart)
		top.add_child(VersusLook.life_label(info.life, 26))
	if info.bot:
		top.add_child(VersusLook.state_mark("bot", 36))
	box.add_child(top)
	var line := VersusLook.row(6)
	line.name = "Line"
	line.add_child(VersusLook.level_mark(info.level, 38))
	line.add_child(VersusLook.earned_mark(info.earned, 21, 88))
	line.add_child(VersusLook.value_mark(info.value, 20, 102))
	line.add_child(VersusLook.tally_mark(info.tally, 20, 156))
	box.add_child(line)
	return box
