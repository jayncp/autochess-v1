class_name VersusStrip
extends Control
## 多人备战页收起商店后的对方一排（样稿 mockups/versus/build_collapsed、build_collapsed_freeze、build_full_*）：这一回合对手场上的牌，
## 紧凑卡，设置"收起商店后显示"是"完整对手"时是完整的卡；
## 真实的站位，和我方队列的列对齐；左上角一块牌子是头像圈、名字、生命（点了是他的细看）。最后几秒外面一个冰蓝的框，上边正中压"已冻结"。
## 位置、高、缩放由页面给（layout）。点牌细看，悬停快看；不是拖放的目标。

signal pressed

## 这一排上面比别的排多留的空：牌子压在这一排的上边
const TOP_ROOM := 46.0
## "完整对手"时这一排和我方队列之间
const FULL_GAP := 54.0
const BOX := 12.0

var page: Control
var peek: CardPeek
## 每张牌的容器（meta "face" 是卡面）
var cards: Array = []
var mark: PanelContainer
var tag: Control
var _columns := {}
var _top := 0.0
var _height := 0.0
var _full := false
var _foe := [-1, {}, false, false]
var _key := ""


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func layout(columns: Dictionary, top: float, height: float, full: bool) -> void:
	_columns = columns
	_top = top
	_height = height
	_full = full
	_show()


## seat 是对手的座位号（没有是 -1），info 是他的公开信息
func show_foe(seat: int, info: Dictionary, mirror: bool, frozen: bool) -> void:
	_foe = [seat, info, mirror, frozen]
	_show()


func _show() -> void:
	if not visible or _columns.is_empty():
		return
	var info: Dictionary = _foe[1]
	var key := var_to_str([_foe[0], _foe[2], _foe[3], info.get("name"), info.get("avatar"), info.get("life"), info.get("lineup"),
		_columns.left, _columns.scale, _top, _height, _full])
	if key == _key:
		return
	_key = key
	if peek:
		peek.cancel()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	cards = []
	mark = null
	tag = null
	if _foe[0] >= 0:
		_build(_foe[0], info, _foe[2], _foe[3])
	queue_redraw()


func _build(seat: int, info: Dictionary, mirror: bool, frozen: bool) -> void:
	for k in info.lineup.size():
		var holder := PickLayer.foe_card(info.lineup[k], peek, page)
		add_child(holder)
		var face: CardFace = holder.get_meta("face")
		face.compact = not _full
		face.display_scale = _columns.scale
		holder.position = Vector2(_columns.x.call(k), _top)
		holder.size = Vector2(_columns.width, _height)
		face.position = holder.size / 2
		if frozen:
			face.modulate = Color(0.78, 0.88, 1)
		cards.append(holder)
	mark = PanelContainer.new()
	mark.name = "Mark"
	mark.mouse_filter = MOUSE_FILTER_STOP
	mark.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mark.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			Audio.play("click")
			pressed.emit())
	var box := StyleBoxFlat.new()
	box.bg_color = Color("10141f")
	box.border_color = UiStyle.SEATS[seat]
	box.set_border_width_all(2)
	box.set_corner_radius_all(28)
	box.content_margin_left = 4
	box.content_margin_right = 16
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	mark.add_theme_stylebox_override("panel", box)
	var line := VersusLook.row(10)
	line.add_child(VersusFace.make(info.avatar, 48, seat, info.life, mirror))
	line.add_child(VersusLook.who(info.name, seat, 24, 260, mirror))
	line.add_child(VersusLook.life_label(info.life, 26))
	mark.add_child(line)
	add_child(mark)
	mark.size = mark.get_combined_minimum_size()
	mark.position = Vector2(_columns.left + 4, _top - 32 - mark.size.y / 2)
	if frozen:
		tag = VersusLook.frozen_tag()
		add_child(tag)
		tag.size = tag.get_combined_minimum_size()
		var area := _box()
		tag.position = Vector2(maxf(area.get_center().x - tag.size.x / 2, mark.get_rect().end.x + 12), area.position.y - tag.size.y / 2)


## 冻结的框：比牌多出一圈，上边够放牌子
func _box() -> Rect2:
	var count := maxi(cards.size(), 1)
	var right: float = _columns.x.call(count - 1) + _columns.width
	return Rect2(_columns.left - BOX, _top - 32, right - _columns.left + 2 * BOX, _height + 32 + BOX / 2)


func _draw() -> void:
	if _foe[0] < 0 or not _foe[3]:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.35, 0.6, 0.8, 0.18)
	box.border_color = VersusLook.ICE
	box.set_border_width_all(3)
	box.set_corner_radius_all(16)
	box.shadow_color = Color(0.47, 0.78, 1, 0.4)
	box.shadow_size = 18
	draw_style_box(box, _box())
