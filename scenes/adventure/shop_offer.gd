class_name ShopOffer
extends Node2D
## 商店里一张牌身上的标注（样稿 mockups/shop/default_*.png、states_*.png），挂在卡牌节点下面、画在卡面上面：
## - 左上角一枚金币写价格，压住星级（卡面不画星级，价格就是星级）；
## - 卡下面一行"已有 N ▮B/C"：N 是自己场上加手牌有几张（觉醒的算 3 张；角色已有 2 张时数字变黄，0 是淡的），
##   B 是现在牌库里这种牌的张数（含商店里摆着的，同细看面板的"牌库"，买走、卖出都跟着变），C 是这种牌的总张数；
## - 买不起：卡变暗，金币变灰、数字变红，下面一行淡一点。
## 冒险模式待选的牌（打开的卡包、天赋给的几张里选 1 张）只有下面一行"已有 N"（set_owned）：角色已有 2 张时数字变黄、
## 后面接"✦觉醒"，这一行金色的底（选它直接合成）。
## 数都由页面问 RunState 给（set_info、set_owned），这里只画。原点在卡的中心，和卡牌节点一样。

const INFO_H := 34.0
const INFO_GAP := 6.0
const DECK := preload("res://assets/ui/icons/deck.png")
const SPARK := preload("res://assets/ui/icons/spark.png")
const DIM := Color(0.42, 0.42, 0.46)
const TWO := Color("ffd257")

var price := 0
var owned := 0
var stock := 0
var total := 0
var poor := false
## 角色已有 2 张（再买一张就合成）时数字变黄
var near_awaken := false


func set_info(price_: int, owned_: int, stock_: int, total_: int, poor_: bool, near_awaken_: bool) -> void:
	price = price_
	owned = owned_
	stock = stock_
	total = total_
	poor = poor_
	near_awaken = near_awaken_
	var face: CardFace = get_parent().face
	face.hide_stars = true
	face.modulate = DIM if poor else Color.WHITE
	queue_redraw()


## 待选的牌：只写"已有 N"，没有价格和牌库
func set_owned(owned_: int, near_awaken_: bool) -> void:
	price = -1
	owned = owned_
	near_awaken = near_awaken_
	poor = false
	queue_redraw()


## 卡加上下面那一行一共多高（缩放 card_scale 时）
static func height(card_scale: float) -> float:
	return BoardLayout.card_height(card_scale, false) + INFO_GAP + INFO_H


func _draw() -> void:
	var face: CardFace = get_parent().face
	var size := face.get_size()
	var s := face.display_scale
	var pill := Rect2(-size.x / 2, size.y / 2 + INFO_GAP, size.x, INFO_H)
	if price < 0:
		_draw_owned(pill)
		return
	var r := size.x * 0.11
	Coin.draw_price(self, -size / 2 + Vector2.ONE * (6 * s + r), r, price, poor)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.027, 0.07, 0.72)
	box.set_corner_radius_all(roundi(INFO_H / 2))
	box.border_color = Color(UiStyle.GOLD, 0.28)
	box.set_border_width_all(1)
	var fade := 0.7 if poor else 1.0
	draw_style_box(box, pill)
	var label := tr("ui.shop.owned") + " "
	var number := str(owned)
	var pool := "%d/%d" % [stock, total]
	var label_w := UiStyle.SANS_MEDIUM.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var number_w := UiStyle.SANS_BOLD.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var pool_w := UiStyle.SANS_MEDIUM.get_string_size(pool, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var icon := 18.0
	var gap := 14.0
	var width := label_w + number_w + gap + icon + 4 + pool_w
	var x := pill.get_center().x - width / 2
	var y := pill.get_center().y
	var baseline := func(font: Font, font_size: int) -> float:
		return y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2
	draw_string(UiStyle.SANS_MEDIUM, Vector2(x, baseline.call(UiStyle.SANS_MEDIUM, 19)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, 0.65 * fade))
	x += label_w
	var number_color := Color(1, 1, 1, 0.45 * fade) if owned == 0 else (Color(TWO, fade) if near_awaken else Color(1, 1, 1, fade))
	draw_string(UiStyle.SANS_BOLD, Vector2(x, baseline.call(UiStyle.SANS_BOLD, 22)), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, number_color)
	x += number_w + gap
	draw_texture_rect(DECK, Rect2(x, y - icon / 2, icon, icon), false, Color(1, 1, 1, 0.45 * fade))
	x += icon + 4
	draw_string(UiStyle.SANS_MEDIUM, Vector2(x, baseline.call(UiStyle.SANS_MEDIUM, 19)), pool, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, 0.6 * fade))


## 待选的牌下面那一行："已有 N"；已有 2 张的数字变黄、后面接"✦觉醒"，金色的底
func _draw_owned(pill: Rect2) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.235, 0.165, 0.024, 0.85) if near_awaken else Color(0.02, 0.027, 0.07, 0.72)
	box.set_corner_radius_all(roundi(INFO_H / 2))
	box.border_color = TWO if near_awaken else Color(UiStyle.GOLD, 0.28)
	box.set_border_width_all(2 if near_awaken else 1)
	if near_awaken:
		box.shadow_color = Color(1, 0.78, 0.31, 0.45)
		box.shadow_size = 10
	draw_style_box(box, pill)
	var label := tr("ui.shop.owned") + " "
	var number := str(owned)
	var awaken := tr("ui.detail.awakening") if near_awaken else ""
	var label_w := UiStyle.SANS_MEDIUM.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var number_w := UiStyle.SANS_BOLD.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var icon := 18.0
	var awaken_w := UiStyle.SERIF_HEAVY.get_string_size(awaken, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + icon + 3 if near_awaken else 0.0
	var gap := 12.0 if near_awaken else 0.0
	var x := pill.get_center().x - (label_w + number_w + gap + awaken_w) / 2
	var y := pill.get_center().y
	var baseline := func(font: Font, font_size: int) -> float:
		return y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2
	draw_string(UiStyle.SANS_MEDIUM, Vector2(x, baseline.call(UiStyle.SANS_MEDIUM, 19)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, 0.65))
	x += label_w
	var number_color := Color(1, 1, 1, 0.45) if owned == 0 else (TWO if near_awaken else Color.WHITE)
	draw_string(UiStyle.SANS_BOLD, Vector2(x, baseline.call(UiStyle.SANS_BOLD, 22)), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, number_color)
	if near_awaken:
		x += number_w + gap
		draw_texture_rect(SPARK, Rect2(x, y - icon / 2, icon, icon), false, TWO)
		draw_string(UiStyle.SERIF_HEAVY, Vector2(x + icon + 3, baseline.call(UiStyle.SERIF_HEAVY, 20)), awaken, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, TWO)
