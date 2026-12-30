class_name ShopFrame
extends Control
## 备战页面的商店那一块（docs/design/ui.md 6.8，样稿 design-workspace/mockups/shop/）：
## - 自己是商店的底板：金边（锁定后蓝边），买走的格子只留虚线框（不写字，到下次刷新），角色和装备之间一道竖的分隔线；
## - 收起成细栏（collapsed，样稿 collapsed_*.png）时是 bar：同样的底板画成一行，左边这批牌的简写 minis（点一下就买，角色和装备之间
##   一道分隔），右边经济区排成一行；设置"收起商店后显示"是"完整对手"时（bare）细栏也没有，简写和经济区都藏起来。
## 布局按页面给的范围算：商店每一格的中心、牌的缩放交给 BuildBoard，经济区摆在旁边（收起时排进细栏）。
## 细栏 bar 和简写 minis 由页面加进场景树（细栏在待选的那一块和经济区之间，简写在最上面），点简写做什么也由页面接。

## 商店：上下左右的空、角色和装备之间多出来的空、相邻两张最少空多少、最多空多少（PC、手机）、牌最大的缩放；经济区最矮多少
const PAD := {"top": 12.0, "bottom": 10.0, "x": 22.0}
const SEP := 40.0
const MIN_GAP := 30.0
const MAX_GAP := {false: 40.0, true: 56.0}
const SCALE := 0.68
const ECON_MIN := 316.0
## 商店、细栏离安全区左边多远（PC、手机）
const INSET := {false: 16.0, true: 8.0}
## 收起后的细栏：高（手机上点击范围 110，PC 100）、里面的边距和简写之间的空
const BAR_HEIGHT := {false: 100.0, true: 110.0}
const BAR_PAD := 14.0
const MINI_GAP := 10.0

var page: BuildPage
var state: RunState:
	get:
		return page.state
var board: BuildBoard
var econ: EconPanel
## 商店收起成细栏（这一页里记着，不存档）
var collapsed := false
## 收着的时候细栏也不显示
var bare: bool:
	get:
		return collapsed and GameSettings.collapsed_view == "full"
## 收起后的细栏、这批牌的简写（页面加进场景树）
var bar := Control.new()
var minis: Array[ShopMini] = []
## 商店那一块的范围（页面的坐标；待选的牌也占着这一块）
var shop_rect := Rect2()
## 角色和装备之间的分隔线的 x（商店、细栏）
var _separator_x := 0.0
var _bar_separator_x := 0.0


## 页面搭起来时调：页面（状态每次问它要）、卡牌（商店每一格的中心交给它）、经济区（摆在旁边，锁定时细栏跟着重画）
func setup(page_: BuildPage, board_: BuildBoard, econ_: EconPanel) -> void:
	page = page_
	board = board_
	econ = econ_
	mouse_filter = MOUSE_FILTER_IGNORE
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_bar)
	bar.visible = false
	econ.draw.connect(func(): bar.queue_redraw())
	for i in state.shop.size():
		var mini := ShopMini.new()
		mini.name = "Mini%d" % i
		mini.visible = false
		minis.append(mini)


## 商店的牌、收起后的简写压暗，或者恢复（多人在等新的商店）
func set_waiting(on: bool) -> void:
	for item in board.shop_cards + minis:
		if is_instance_valid(item):
			item.modulate = ShopOffer.DIM if on else Color.WHITE


## 按状态重画：底板（锁定、买走的格子），收起时细栏里的简写
func show_state() -> void:
	queue_redraw()
	if collapsed:
		for i in minis.size():
			minis[i].show_offer(state, i)


## 底板在展开、没有待选的牌时露出来；细栏和里面的简写在收起时，经济区一直在（完全收起时都没有）
func show_frame() -> void:
	visible = not collapsed and state.card_offer().is_empty()
	bar.visible = collapsed and not bare
	econ.visible = not bare
	for mini in minis:
		mini.visible = bar.visible


## 商店那一块：从安全区左边 x0 往右到经济区（econ_rect，高由这里定）之前；算出每一格的中心和牌的缩放交给 BuildBoard，
## 没收起时经济区摆在 econ_rect
func layout(x0: float, econ_rect: Rect2, touch: bool) -> void:
	var left: float = x0 + INSET[touch]
	var shop_w := econ_rect.position.x - 22 - left
	var room := shop_w - 2 * PAD.x - SEP
	var count := state.shop.size()
	var card_w := minf(CardFace.WIDTH * SCALE, (room - (count - 1) * MIN_GAP) / count)
	var card_scale := card_w / CardFace.WIDTH
	var card_h := BoardLayout.card_height(card_scale, false)
	var offer_h := ShopOffer.height(card_scale)
	var shop_h := maxf(PAD.top + offer_h + PAD.bottom, ECON_MIN)
	shop_h = maxf(shop_h, 2 * econ.row_height() + 2 * EconPanel.PAD.y + 2 * EconPanel.GAP + 70)
	var gap := minf(MAX_GAP[touch], (room - count * card_w) / (count - 1))
	shop_rect = Rect2(left, econ_rect.position.y, shop_w, shop_h)
	econ_rect.size.y = shop_h
	if not collapsed:
		econ.position = econ_rect.position
		econ.size = econ_rect.size
	var x := left + PAD.x + (room - count * card_w - (count - 1) * gap) / 2
	var top := shop_rect.position.y + PAD.top + (shop_h - PAD.top - PAD.bottom - offer_h) / 2
	var centers := []
	var characters := int(state.config.economy.shop.character)
	for i in count:
		if i == characters:
			_separator_x = x - gap + (SEP + gap) / 2
			x += SEP
		centers.append(Vector2(x + card_w / 2, top + card_h / 2))
		x += card_w + gap
	board.shop_centers = centers
	board.shop_scale = card_scale
	position = shop_rect.position
	size = shop_rect.size


## 商店的牌（和待选的牌）的中心的 y：在这一块里上下居中
func card_y() -> float:
	return shop_rect.position.y + PAD.top + (shop_rect.size.y - PAD.top - PAD.bottom - ShopOffer.height(board.shop_scale)) / 2 \
		+ BoardLayout.card_height(board.shop_scale, false) / 2


## 收起后的细栏：从安全区左边 x0 往右到 right，上边在 top；右边经济区排成一行，左边这批牌的简写
func layout_bar(x0: float, right: float, top: float, touch: bool) -> void:
	var left: float = x0 + INSET[touch]
	bar.position = Vector2(left, top)
	bar.size = Vector2(right - left, BAR_HEIGHT[touch])
	var econ_w := EconPanel.bar_width()
	econ.size = Vector2(econ_w, bar.size.y)
	econ.position = Vector2(bar.get_rect().end.x - BAR_PAD - econ_w, bar.position.y)
	var count := minis.size()
	var characters := int(state.config.economy.shop.character)
	var room := econ.position.x - MINI_GAP - bar.position.x - BAR_PAD - (count - 1) * MINI_GAP - ShopMini.SEPARATOR
	var width := room / count
	var height: float = EconPanel.BAR_BUTTON[touch]
	var x := bar.position.x + BAR_PAD
	for i in count:
		if i == characters:
			_bar_separator_x = x + ShopMini.SEPARATOR / 2 - MINI_GAP / 2
			x += ShopMini.SEPARATOR
		minis[i].position = Vector2(x, bar.position.y + (bar.size.y - height) / 2)
		minis[i].size = Vector2(width, height)
		x += width + MINI_GAP


## 商店的底板：金边（锁定后蓝边），买走的格子的虚线框，角色和装备之间一道竖的分隔线
func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.065, 0.16, 0.84)
	box.set_corner_radius_all(8)
	var locked := state.locked
	box.border_color = Color("9fd0ff") if locked else Color(UiStyle.GOLD, 0.5)
	box.set_border_width_all(2 if locked else 1)
	box.shadow_color = Color(0.47, 0.7, 1, 0.35) if locked else Color(0, 0, 0, 0.55)
	box.shadow_size = 22 if locked else 18
	box.shadow_offset = Vector2.ZERO if locked else Vector2(0, 8)
	draw_style_box(box, rect)
	var inner := StyleBoxFlat.new()
	inner.draw_center = false
	inner.border_color = Color(0.62, 0.82, 1, 0.25) if locked else Color(UiStyle.GOLD, 0.14)
	inner.set_border_width_all(1)
	inner.set_corner_radius_all(6)
	draw_style_box(inner, rect.grow(-5))
	# 买走的格子：只留虚线框（不写字），到下次刷新
	var card_size := Vector2(CardFace.WIDTH, BoardLayout.card_height(1, false)) * board.shop_scale
	for i in state.shop.size():
		if state.shop[i] == "" and i < board.shop_centers.size():
			var sold := Rect2(board.shop_centers[i] - card_size / 2 - position, card_size)
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(0.04, 0.055, 0.13, 0.35)
			fill.set_corner_radius_all(12)
			draw_style_box(fill, sold)
			UiDraw.dashed_rect(self, sold.grow(-1), Color(UiStyle.GOLD, 0.3), 1.5, 12)
	var x := _separator_x - position.x
	var gold := Color(UiStyle.GOLD, 0.55)
	draw_line(Vector2(x, 24), Vector2(x, rect.size.y - 24), gold, 2)
	var c := Vector2(x, rect.size.y / 2)
	var d := 5.0
	UiDraw.diamond(self, c, d, UiStyle.GOLD)


## 细栏的底板，简写里角色和装备之间一道短的分隔线
func _draw_bar() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.065, 0.16, 0.9)
	box.set_corner_radius_all(8)
	var locked := state.locked
	box.border_color = Color("9fd0ff") if locked else Color(UiStyle.GOLD, 0.5)
	box.set_border_width_all(2 if locked else 1)
	box.shadow_color = Color(0.47, 0.7, 1, 0.35) if locked else Color(0, 0, 0, 0.55)
	box.shadow_size = 22 if locked else 16
	bar.draw_style_box(box, Rect2(Vector2.ZERO, bar.size))
	var x := _bar_separator_x - bar.position.x
	var c := Vector2(x, bar.size.y / 2)
	bar.draw_line(c - Vector2(0, 28), c + Vector2(0, 28), Color(UiStyle.GOLD, 0.6), 2)
	var d := 4.0
	UiDraw.diamond(bar, c, d, UiStyle.GOLD)
