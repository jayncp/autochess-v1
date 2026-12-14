class_name SkinTile
extends Control
## 皮肤的一格（图鉴的皮肤分区，docs/design/ui.md 6.6）：用了这张皮肤的卡（CardFace 指定这张皮肤），外面一圈品质颜色的边和淡淡的光，
## 下面"卡名-皮肤名"（品质的颜色，深色的描边，压在亮的背景上也看得清）；还没有的卡压暗、右上角一把锁。点一下（按下和松开差不多在一处，拖动是在滚动；右键同点一下）发 tapped。
## 品质的颜色（QUALITY_COLORS）细看面板、获得皮肤的提示也用。

signal tapped

## 品质的颜色：普通银灰、精良蓝、史诗紫、传说橙金、典藏红
const QUALITY_COLORS := {
	"common": Color("c5ced8"), "rare": Color("5aa9ff"), "epic": Color("c07bff"), "legendary": Color("ffb84d"), "collector": Color("ff5f7e"),
}
const LOCK := preload("res://assets/ui/icons/lock.png")
## 卡和名字之间、名字的字号
const GAP := 12.0
const NAME_SIZE := 24
## 名字的描边
const NAME_OUTLINE := 8
## 品质的边：比卡大出多少、线宽
const RING := 4.0
const RING_WIDTH := 3.0

var skin_id := ""
var face := CardFace.new()
var _name := UiLabel.make("", UiStyle.SANS_BOLD, NAME_SIZE, Color.WHITE)
var _lock := Control.new()
var _press_at := Vector2.INF


static func quality_color(quality: String) -> Color:
	return QUALITY_COLORS[quality]


## 要达成条件的皮肤怎么得（"简单难度第一次通关"、"教学关全部通关"）；买的是 ""
static func unlock_text(id: String) -> String:
	var unlock: Dictionary = SkinDB.skin(id).unlock
	if unlock.has("clear"):
		return UiLabel.translate("skin_unlock.clear") % RecordList.difficulty_name(unlock.clear)
	if unlock.has("levels"):
		return UiLabel.translate("skin_unlock.levels." + unlock.levels)
	return ""


static func make(id: String, card_scale: float) -> SkinTile:
	var tile := SkinTile.new()
	tile.skin_id = id
	var data := SkinDB.skin(id)
	if CardDB.card(data.card).type == "character":
		tile.face.show_cards(data.card, "")
	else:
		tile.face.show_cards("", data.card)
	tile.face.skin = id
	tile._name.text = SkinDB.full_name(id)
	tile._name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.set_card_scale(card_scale)
	tile.refresh()
	return tile


func _init() -> void:
	mouse_filter = MOUSE_FILTER_PASS
	add_child(face)
	_name.add_theme_constant_override("outline_size", NAME_OUTLINE)
	_name.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.1))
	add_child(_name)
	_lock.mouse_filter = MOUSE_FILTER_IGNORE
	_lock.draw.connect(_draw_lock)
	add_child(_lock)


## 卡的缩放（图鉴按画布宽度算）：卡、名字、锁跟着排
func set_card_scale(card_scale: float) -> void:
	face.display_scale = card_scale
	var card := face.get_size()
	face.position = card / 2
	_name.position = Vector2(0, card.y + GAP)
	_name.size = Vector2(card.x, NAME_SIZE * 1.4)
	_lock.position = Vector2(card.x - 64, 8)
	_lock.size = Vector2(56, 56)
	custom_minimum_size = Vector2(card.x, card.y + GAP + NAME_SIZE * 1.4)
	queue_redraw()


## 有没有变了（买了、发了）：没有的压暗、有锁
func refresh() -> void:
	var owned := SkinDB.owns(skin_id)
	var color := quality_color(SkinDB.skin(skin_id).quality)
	face.modulate = Color.WHITE if owned else Color(0.42, 0.42, 0.48)
	_name.add_theme_color_override("font_color", color if owned else color.darkened(0.3))
	_lock.visible = not owned
	queue_redraw()


func is_locked() -> bool:
	return _lock.visible


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		tapped.emit()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_at = event.global_position
		elif _press_at != Vector2.INF:
			var moved: bool = event.global_position.distance_to(_press_at) > CardPeek.TAP_DISTANCE
			_press_at = Vector2.INF
			if not moved:
				tapped.emit()


## 品质的边：卡外面一圈圆角的线，后面一层淡淡的光（没有的暗一点）
func _draw() -> void:
	var card := Rect2(Vector2.ZERO, face.get_size())
	var color := quality_color(SkinDB.skin(skin_id).quality)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = color if not is_locked() else Color(color, 0.55)
	ring.set_border_width_all(roundi(RING_WIDTH))
	ring.set_corner_radius_all(roundi(CardFace.RADIUS * face.display_scale + RING))
	ring.shadow_color = Color(color, 0.3 if not is_locked() else 0.12)
	ring.shadow_size = 12
	draw_style_box(ring, card.grow(RING))


## 锁：深色的圆、白色的锁
func _draw_lock() -> void:
	var center := _lock.size / 2
	_lock.draw_circle(center, 26, Color(0.03, 0.04, 0.1, 0.85))
	_lock.draw_arc(center, 26, 0, TAU, 40, Color(UiStyle.GOLD, 0.6), 2, true)
	_lock.draw_texture_rect(LOCK, Rect2(center - Vector2(15, 15), Vector2(30, 30)), false, Color(1, 1, 1, 0.9))
