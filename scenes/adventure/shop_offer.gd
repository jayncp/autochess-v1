class_name ShopOffer
extends Node2D
## 商店里一张牌身上的标注（样稿 mockups/shop/default_*.png、states_*.png），挂在卡牌节点下面、画在卡面上面：
## - 左上角一枚金币写价格，压住星级（卡面不画星级，价格就是星级）；
## - 卡下面一行"已有 N ▮B/C"：N 是自己场上加手牌有几张（觉醒的算 3 张；角色已有 2 张时数字变黄，0 是淡的），
##   B 是这一批刷出来时牌库里这种牌的张数，C 是这种牌的总张数；
## - 买不起：卡变暗，金币变灰、数字变红，下面一行淡一点。
## 数都由页面问 RunState 给（set_info），这里只画。原点在卡的中心，和卡牌节点一样。

const INFO_H := 34.0
const INFO_GAP := 6.0
const SANS := preload("res://assets/fonts/sans_medium.tres")
const BOLD := preload("res://assets/fonts/sans_bold.tres")
const DECK := preload("res://assets/ui/icons/deck.png")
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


## 卡加上下面那一行一共多高（缩放 card_scale 时）
static func height(card_scale: float) -> float:
	return BoardLayout.card_height(card_scale, false) + INFO_GAP + INFO_H


func _draw() -> void:
	var face: CardFace = get_parent().face
	var size := face.get_size()
	var s := face.display_scale
	var r := size.x * 0.11
	Coin.draw_price(self, -size / 2 + Vector2.ONE * (6 * s + r), r, price, poor)
	var pill := Rect2(-size.x / 2, size.y / 2 + INFO_GAP, size.x, INFO_H)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.027, 0.07, 0.72)
	box.set_corner_radius_all(roundi(INFO_H / 2))
	box.border_color = Color(1, 0.851, 0.541, 0.28)
	box.set_border_width_all(1)
	var fade := 0.7 if poor else 1.0
	draw_style_box(box, pill)
	var label := tr("ui.shop.owned") + " "
	var number := str(owned)
	var pool := "%d/%d" % [stock, total]
	var label_w := SANS.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var number_w := BOLD.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var pool_w := SANS.get_string_size(pool, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var icon := 18.0
	var gap := 14.0
	var width := label_w + number_w + gap + icon + 4 + pool_w
	var x := pill.get_center().x - width / 2
	var y := pill.get_center().y
	var baseline := func(font: Font, font_size: int) -> float:
		return y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2
	draw_string(SANS, Vector2(x, baseline.call(SANS, 19)), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, 0.65 * fade))
	x += label_w
	var number_color := Color(1, 1, 1, 0.45 * fade) if owned == 0 else (Color(TWO, fade) if near_awaken else Color(1, 1, 1, fade))
	draw_string(BOLD, Vector2(x, baseline.call(BOLD, 22)), number, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, number_color)
	x += number_w + gap
	draw_texture_rect(DECK, Rect2(x, y - icon / 2, icon, icon), false, Color(1, 1, 1, 0.45 * fade))
	x += icon + 4
	draw_string(SANS, Vector2(x, baseline.call(SANS, 19)), pool, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, 0.6 * fade))
