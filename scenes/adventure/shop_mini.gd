class_name ShopMini
extends Button
## 商店收起后细栏里的一张简写（样稿 collapsed_*.png）：金币写价格，挨着卡名，一起居中，字多就缩小；边框是星级的颜色；
## 买不起淡一点、金币灰、价格红；买走的只留虚线框。点一下就买（和展开的商店一样，由页面接 pressed）。
## 手机上点击范围扩到 110（HitButton.hit_rect）。

## 角色和装备之间那道分隔占的宽
const SEPARATOR := 20.0
const STAR_COLORS: Array[Color] = [Color(), Color("a9b1bc"), Color("dcab6a"), Color("eef4ff"), Color("ffd866"), Color("c58aff")]

var id := ""
var price := 0
var poor := false


func _init() -> void:
	flat = true
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _has_point(point: Vector2) -> bool:
	return HitButton.hit_rect(self, true).has_point(point)


## 商店第 i 格：数都问 RunState
func show_offer(state: RunState, i: int) -> void:
	id = state.shop[i]
	price = state.buy_cost(id) if id else 0
	poor = state.can_buy(i) in ["no_gold", "blocked"]
	disabled = id == ""
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if id == "":
		var sold := StyleBoxFlat.new()
		sold.bg_color = Color(0.04, 0.055, 0.13, 0.35)
		sold.set_corner_radius_all(6)
		draw_style_box(sold, rect)
		DragLayer.dashed_rect(self, rect.grow(-1), Color(UiStyle.GOLD, 0.3), 1.5, 6)
		return
	var star: int = CardDB.card(id).star
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 1, 1, 0.1 if is_hovered() else 0.06)
	box.border_color = Color(STAR_COLORS[star], 0.55 if poor else 1.0)
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	draw_style_box(box, rect)
	var r := 18.0 if not global_var.touch else 21.0
	var name := CardDB.card_name(id)
	var font_size := 24 if not global_var.touch else 28
	var gap := 8.0
	var room := size.x - 12 - 2 * r - gap
	var width := UiStyle.SERIF_HEAVY.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width > room:
		font_size = maxi(12, floori(font_size * room / width))
		width = UiStyle.SERIF_HEAVY.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var x := (size.x - (2 * r + gap + width)) / 2
	var cy := size.y / 2
	Coin.draw_price(self, Vector2(x + r, cy), r, price, poor)
	var baseline := cy + (UiStyle.SERIF_HEAVY.get_ascent(font_size) - UiStyle.SERIF_HEAVY.get_descent(font_size)) / 2
	draw_string(UiStyle.SERIF_HEAVY, Vector2(x + 2 * r + gap, baseline), name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.55 if poor else 1.0))
