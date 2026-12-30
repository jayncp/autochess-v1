class_name EconTag
extends Control
## 收起商店、细栏也没有时（设置"收起商店后显示"是"完整对手"），对方那一排上面右边的一小块：金币数和等级（样稿 mini-econ，
## mockups/foe/full_*_econ、versus/build_full_econ）。只看，不接收点击。数问 RunState（show_state），摆在哪由页面给（place）。

const HEIGHT := 40.0
const PAD := 18.0
const GAP := 18.0
const FONT_SIZE := 26
const COIN := 13.0
const COIN_GAP := 8.0
## 等级前面的菱形：半径、占的宽
const MARK := 12.0
const MARK_W := 32.0
const LEVEL_TEXT := Color("dfe8ff")
## 离对方那一排的牌多远
const ABOVE := 2.0

var gold := ""
var level := ""
var _right := 0.0
var _bottom := 0.0


func _init() -> void:
	name = "EconTag"
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


func show_state(state: RunState) -> void:
	gold = EconPanel.gold_text(state.gold)
	level = tr("ui.shop.level_n") % state.level
	_fit()


## 右边对着列的右边，在对方那一排（上边是 row_top）的上面
func place(right: float, row_top: float) -> void:
	_right = right
	_bottom = row_top - ABOVE
	_fit()


func _fit() -> void:
	size = Vector2(2 * PAD + 2 * COIN + COIN_GAP + _width(gold) + GAP + MARK_W + _width(level), HEIGHT)
	position = Vector2(_right - size.x, _bottom - HEIGHT)
	queue_redraw()


static func _width(text: String) -> float:
	return UiStyle.SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.04, 0.05, 0.094, 0.82)
	box.border_color = Color(UiStyle.GOLD, 0.55)
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(HEIGHT / 2))
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 8
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var y := HEIGHT / 2
	var baseline := y + (UiStyle.SANS_BOLD.get_ascent(FONT_SIZE) - UiStyle.SANS_BOLD.get_descent(FONT_SIZE)) / 2
	Coin.draw(self, Vector2(PAD + COIN, y), COIN)
	var x := PAD + 2 * COIN + COIN_GAP
	draw_string(UiStyle.SANS_BOLD, Vector2(x, baseline), gold, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, EconPanel.GOLD_TEXT)
	x += _width(gold) + GAP
	UiDraw.diamond(self, Vector2(x + MARK, y), MARK, UiStyle.GOLD)
	draw_string(UiStyle.SANS_BOLD, Vector2(x + MARK_W, baseline), level, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, LEVEL_TEXT)
