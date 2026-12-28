class_name PlayerList
extends Modal
## 多人的玩家列表（样稿 mockups/versus/build_list*）：备战页右下"玩家列表"打开，盖在页面上。一人一行，按 view.order 从上到下：头像圈、名字、生命、
## 等级、金币、手牌的张数、连胜连败、天赋的小图标、场上的阵容（圆头像加装备的小圆，真实的站位）、状态（准备、人机、掉线、出局）。
## 自己那一行是金的；这一回合的对手红框、左边一个交战的记号（打的是镜像时头像是紫的、名字后面写"镜像"）；出局的淡。
## 点一行打开他的细看（PlayerDetail），点天赋的小图标在旁边出说明。最后几秒冻结：整张表冰蓝的框，上边压"已冻结"。
## 开着的时候别人的信息变了就跟着变（show_view）：哪一行变了只重建哪一行。

const ROW_H := {false: 88.0, true: 110.0}
const ROW_GAP := 7.0
const MAX_WIDTH := 1960.0
## 各列的宽：名字、天赋（PC、手机）
const NAME_W := {false: 216.0, true: 250.0}
const TALENT_W := {false: 240.0, true: 268.0}
const TALENT := {false: 36.0, true: 40.0}

var view := {}
var foe := -1
var mirror := false
var detail: PlayerDetail
## 每个座位的一行
var rows := {}
var _panel := Panel.new()
var _tag: Control
var _keys := {}
var _tip: Control


## 打开；foe_、mirror_ 是这一回合的对手（没有是 -1）
static func open(parent: Node, view_: Dictionary, foe_: int, mirror_: bool) -> PlayerList:
	var list := PlayerList.new()
	list.close_on_outside = true
	parent.add_child(list)
	list.show_view(view_, foe_, mirror_)
	return list


func _init() -> void:
	super()
	add_child(VersusLook.dim())
	_panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(_panel)
	Dialog.add_close_button(_panel, close).name = "Close"
	resized.connect(_layout)


func show_view(view_: Dictionary, foe_: int, mirror_: bool) -> void:
	view = view_
	foe = foe_
	mirror = mirror_
	for i in view.seats.size():
		var key := var_to_str([view.seats[i], i == foe, mirror and i == foe, view.frozen, size])
		if _keys.get(i) == key:
			continue
		_keys[i] = key
		if rows.has(i):
			rows[i].queue_free()
			_panel.remove_child(rows[i])
		rows[i] = _build_row(i)
		_panel.add_child(rows[i])
	_panel.add_theme_stylebox_override("panel", VersusLook.panel_box(VersusLook.ICE, 3, Color(0.47, 0.78, 1, 0.5)) if view.frozen else VersusLook.panel_box())
	if view.frozen and _tag == null:
		_tag = VersusLook.frozen_tag()
		_panel.add_child(_tag)
	elif not view.frozen and _tag:
		_tag.queue_free()
		_tag = null
	_layout()
	if is_instance_valid(detail):
		detail.show_view(view, foe, mirror)


## 点了第 i 个人那一行
func open_detail(i: int) -> PlayerDetail:
	detail = PlayerDetail.open(self, view, i, foe, mirror)
	return detail


func _width() -> float:
	var safe := SafeArea.margins(get_viewport())
	return minf(size.x - safe.left - safe.right - 40, MAX_WIDTH)


func _layout() -> void:
	if view.is_empty():
		return
	var h: float = ROW_H[global_var.touch]
	var safe := SafeArea.rect(get_viewport())
	var count: int = view.seats.size()
	# 手机上八行放不下时矮一点
	h = minf(h, (safe.size.y - 40 - 44 - (count - 1) * ROW_GAP) / count)
	var width := _width()
	var height := 44 + count * h + (count - 1) * ROW_GAP
	_panel.size = Vector2(width, height)
	_panel.position = safe.get_center() - _panel.size / 2
	for k in view.order.size():
		var item: Control = rows[view.order[k]]
		item.position = Vector2(30, 22 + k * (h + ROW_GAP))
		item.size = Vector2(width - 30 - 86, h)
	if _tag:
		_tag.size = _tag.get_combined_minimum_size()
		_tag.position = Vector2((width - _tag.size.x) / 2, -_tag.size.y / 2)
		_panel.move_child(_tag, -1)


func _build_row(i: int) -> Control:
	var touch: bool = global_var.touch
	var info: Dictionary = view.seats[i]
	var me: bool = i == view.me
	var is_foe := i == foe
	var h: float = ROW_H[touch]
	var item := RowPanel.new()
	item.name = "Row%d" % i
	item.look = "me" if me else ("foe" if is_foe else ("frozen" if view.frozen and info.alive else ""))
	item.pressed.connect(func(): open_detail(i))
	item.modulate.a = 1.0 if info.alive else 0.55
	var line := VersusLook.row(20 if not touch else 24)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.offset_left = 20
	line.offset_right = -14
	item.add_child(line)
	var sign := VersusLook.icon_rect("tier_normal", 24, Color("ffe2dc"))
	var slot := CenterContainer.new()
	slot.mouse_filter = MOUSE_FILTER_IGNORE
	slot.custom_minimum_size.x = 40
	if is_foe:
		var disc := Control.new()
		disc.name = "FoeMark"
		disc.mouse_filter = MOUSE_FILTER_IGNORE
		disc.custom_minimum_size = Vector2(40, 40)
		disc.draw.connect(func():
			disc.draw_circle(disc.size / 2, 20, Color("7a1828"), true, -1, true)
			disc.draw_arc(disc.size / 2, 19, 0, TAU, 40, Color("ff8a7a"), 2, true))
		sign.position = Vector2(8, 8)
		sign.size = Vector2(24, 24)
		disc.add_child(sign)
		slot.add_child(disc)
	else:
		sign.free()
	line.add_child(slot)
	line.add_child(VersusFace.make(info.avatar, h - 14 if not touch else 76, i, info.life, mirror and is_foe, not info.alive))
	var who := VersusLook.who(info.name, i, 26 if touch else 24, NAME_W[touch], mirror and is_foe)
	who.custom_minimum_size.x = NAME_W[touch]
	line.add_child(who)
	var life := VersusLook.life_label(info.life, 32)
	life.custom_minimum_size.x = 64
	line.add_child(life)
	line.add_child(VersusLook.level_mark(info.level, 50))
	var trio := VersusLook.row(4)
	trio.add_child(VersusLook.gold_mark(info.gold, 26, 88))
	trio.add_child(VersusLook.hand_mark(info.hand, 26, 72))
	trio.add_child(VersusLook.streak_mark(info.streak, 20))
	line.add_child(trio)
	line.add_child(_talents(info.talents))
	var units := VersusLook.row(8)
	units.name = "Units"
	units.size_flags_horizontal = SIZE_EXPAND_FILL
	units.size_flags_vertical = SIZE_SHRINK_CENTER
	if info.alive:
		# 七个人时头像小一点：放得下
		var room: float = _width() - 116 - 34 - (40 + (h - 14) + NAME_W[touch] + 64 + 50 + 230 + TALENT_W[touch] + 90 + 8 * (24 if touch else 20))
		var unit_size := minf(h - 30, (room - 6 * 8) / 7)
		for unit in info.lineup:
			units.add_child(UnitPortrait.small(unit[0], unit[1], unit_size))
	line.add_child(units)
	var states := VersusLook.row(6)
	states.name = "States"
	states.custom_minimum_size.x = 90
	states.alignment = BoxContainer.ALIGNMENT_END
	if info.alive and info.ready:
		states.add_child(VersusLook.state_mark("ready", 40))
	for state in VersusLook.states_of(info):
		states.add_child(VersusLook.state_mark(state, 40))
	line.add_child(states)
	return item


## 天赋的小图标：一排，多了叠紧；点一个在旁边出说明（再点、点别处收起）
func _talents(talents: Array) -> Control:
	var touch: bool = global_var.touch
	var d: float = TALENT[touch]
	var box := Control.new()
	box.name = "Talents"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(TALENT_W[touch], d)
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	var step := minf(d + 6, (TALENT_W[touch] - d) / maxf(1, talents.size() - 1))
	for k in talents.size():
		var id: String = talents[k].id
		var badge := TalentBadge.make(id, d)
		badge.name = "Talent%d" % k
		badge.position = Vector2(k * step, 0)
		badge.size = Vector2(d, d)
		badge.mouse_filter = MOUSE_FILTER_STOP
		badge.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		badge.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				badge.accept_event()
				if not event.pressed:
					show_tip(id, badge))
		box.add_child(badge)
	return box


## 天赋的说明：一块小牌子摆在图标旁边；同一个再点一下收起
func show_tip(id: String, at: Control) -> void:
	var same: bool = _tip != null and _tip.get_meta("talent") == id
	hide_tip()
	if same:
		return
	Audio.play("click")
	_tip = TalentTip.make([id])
	_tip.set_meta("talent", id)
	add_child(_tip)
	TalentTip.beside(_tip, at.get_global_rect(), SafeArea.rect(get_viewport()))


func hide_tip() -> void:
	if _tip:
		_tip.queue_free()
		_tip = null


## 点别处先收起天赋的说明
func _input(event: InputEvent) -> void:
	if _tip and event is InputEventMouseButton and event.pressed and not _over_talent(event.global_position):
		hide_tip()


func _over_talent(p: Vector2) -> bool:
	return find_children("Talent*", "TalentBadge", true, false).any(func(b): return b.get_global_rect().has_point(p))


## 一行的底板：深色；自己金的、对手红的、冻结的冰蓝；整行能点（pressed）
class RowPanel extends Control:
	signal pressed
	const LOOKS := {
		"": [Color(0.024, 0.03, 0.086, 0.8), Color(1, 1, 1, 0.12), 2],
		"me": [Color(0.27, 0.21, 0.06, 0.65), Color("ffd98a"), 2],
		"foe": [Color(0.27, 0.06, 0.09, 0.6), Color("ff6a5a"), 3],
		"frozen": [Color(0.14, 0.22, 0.32, 0.8), Color(0.62, 0.88, 1, 0.55), 2],
	}
	var look := ""
	var _press_at := Vector2.INF
	var _hover := false

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_STOP
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		mouse_entered.connect(_set_hover.bind(true))
		mouse_exited.connect(_set_hover.bind(false))

	func _set_hover(on: bool) -> void:
		_hover = on
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				_press_at = event.global_position
			elif _press_at.distance_to(event.global_position) <= CardPeek.TAP_DISTANCE:
				Audio.play("click")
				pressed.emit()

	func _draw() -> void:
		var style: Array = LOOKS[look]
		var box := StyleBoxFlat.new()
		box.bg_color = style[0].lightened(0.06) if _hover and not global_var.touch else style[0]
		box.border_color = style[1]
		box.set_border_width_all(style[2])
		box.set_corner_radius_all(10)
		if look == "foe":
			box.shadow_color = Color(1, 0.35, 0.27, 0.4)
			box.shadow_size = 10
		draw_style_box(box, Rect2(Vector2.ZERO, size))
