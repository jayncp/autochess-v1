class_name VersusFoe
extends Control
## 备战页右下那一列最上面：这一回合的对手（样稿 mockups/versus/build_default、build_mirror、build_freeze）：头像圈、名字、生命一行，
## 下面一排场上的角色（圆头像加装备的小圆，真实的站位）。打的是镜像时头像是紫的、名字后面写"镜像"。
## 最后几秒冻结：冰蓝的框、上面压着"已冻结"的牌子，头像淡一点。整块能点（pressed）：打开玩家列表里这个人的细看。
## 数由页面给（show_foe），没变时不重建。

signal pressed

const PAD := {false: Vector2(11, 9), true: Vector2(14, 12)}
const FACE := {false: 46.0, true: 54.0}
const UNIT := {false: 38.0, true: 46.0}
const GAP := {false: 6.0, true: 8.0}

## 点击范围（本身的坐标；页面在手机上往外扩）
var hit := Rect2()
var frozen := false
var color := Color.WHITE
var _key := ""
var _hover := false
var _press := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


static func height() -> float:
	var touch: bool = global_var.touch
	return 2 * PAD[touch].y + FACE[touch] + GAP[touch] + UNIT[touch]


func _set_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	return (hit if hit.has_area() else Rect2(Vector2.ZERO, size)).has_point(point)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if event.pressed:
		_press = true
	elif _press:
		_press = false
		if _has_point(event.position):
			Audio.play("click")
			pressed.emit()


## seat 是对手的座位号，info 是他的公开信息（view.seats 的一项）；空的是没有对手
func show_foe(seat: int, info: Dictionary, mirror: bool, frozen_: bool) -> void:
	var key := var_to_str([seat, info.get("name"), info.get("avatar"), info.get("life"), info.get("lineup"), mirror, frozen_, size])
	if key == _key:
		return
	_key = key
	frozen = frozen_
	for child in get_children():
		remove_child(child)
		child.queue_free()
	visible = seat >= 0
	if seat < 0:
		return
	color = UiStyle.SEATS[seat]
	var touch: bool = global_var.touch
	var pad: Vector2 = PAD[touch]
	var top := VersusLook.row(9)
	top.add_child(VersusFace.make(info.avatar, FACE[touch], seat, info.life, mirror))
	var life := VersusLook.life_label(info.life, 26)
	var who := VersusLook.who(info.name, seat, 24, size.x - 2 * pad.x - FACE[touch] - 18 - life.get_minimum_size().x - 8, mirror)
	who.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(who)
	top.add_child(life)
	add_child(top)
	top.position = pad
	top.size = Vector2(size.x - 2 * pad.x, FACE[touch])
	var units := VersusLook.row(3)
	units.name = "Units"
	for unit in info.lineup:
		units.add_child(UnitPortrait.small(unit[0], unit[1], UNIT[touch]))
	# 七个人时挤一点
	var room: float = size.x - 2 * pad.x - 6
	var count: int = info.lineup.size()
	if count > 1:
		units.add_theme_constant_override("separation", floori(minf(10, (room - count * UNIT[touch]) / (count - 1))))
	units.modulate = Color(0.85, 0.93, 1, 0.85) if frozen else Color.WHITE
	add_child(units)
	units.position = Vector2(pad.x + 5, pad.y + FACE[touch] + GAP[touch])
	if frozen:
		var tag := VersusLook.frozen_tag(true)
		add_child(tag)
		tag.size = tag.get_combined_minimum_size()
		tag.position = Vector2((size.x - tag.size.x) / 2, -tag.size.y * 0.55)
	queue_redraw()


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.2, 0.32, 0.45, 0.95) if frozen else Color(0.06, 0.08, 0.14, 0.94)
	if _hover and not global_var.touch:
		box.bg_color = box.bg_color.lightened(0.05)
	box.set_corner_radius_all(12)
	box.border_color = VersusLook.ICE if frozen else color
	box.set_border_width_all(2)
	box.shadow_color = Color(0.47, 0.78, 1, 0.45) if frozen else Color(0, 0, 0, 0.5)
	box.shadow_size = 14
	draw_style_box(box, Rect2(Vector2.ZERO, size))
