class_name PendingPanel
extends Control
## 待选的牌占着商店的位置（docs/plans/adventure-mvp-ui.md 4.3，样稿 mockups/adventure/pack_*.png；docs/plans/talent-popup.md 第 2 节）：
## 同样大的一块金框，画待选的牌最上面那项（打开的卡包、天赋给的"几张里选 1 张"）。牌是 BuildBoard 的卡牌节点（点一下就是选它、
## 拖到场上、手牌里是选它放在那里，细看和商店的牌一样），这里只画底板，给出每张牌的中心（card_xs）；天赋给的一次拿几张（gain 大于 1）时，牌左边的空里写
## "选 1 张 / 获得 N 张"，置换（docs/plans/target-items.md）写"选 1 张 / 换掉 X"。天赋在自己的弹窗里（TalentLayer）。

## 待选的牌之间的空（PC、手机）、整块两边留的空
const CARD_GAP := {false: 100.0, true: 130.0}
const PAD := 24.0

var state: RunState
## 卡包的牌左边从哪里开始（本身的坐标，card_xs 算出来的）："选 1 张，获得 N 张"写在它左边的空里
var cards_left := 0.0
## 现在画的是哪一项（变了才重画）
var _key := ""


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## 按待选的牌重画（最上面那项没变就不动）；没有待选的牌时藏起来
func show_state(state_: RunState) -> void:
	var key := var_to_str(state_.card_offer())
	if state_ == state and key == _key:
		return
	_key = key
	state = state_
	visible = not state.card_offer().is_empty()
	queue_redraw()


## 卡包的牌（n 张，宽 card_w）在这一块里水平居中，各自的中心 x（画布坐标）
func card_xs(n: int, card_w: float) -> Array:
	var gap: float = CARD_GAP[global_var.touch]
	var inner := size.x - 2 * PAD
	var room := minf(gap, (inner - n * card_w) / maxf(1, n - 1))
	var total := n * card_w + (n - 1) * room
	var x0 := position.x + PAD + (inner - total) / 2
	if cards_left != x0 - position.x:
		cards_left = x0 - position.x
		queue_redraw()
	var xs := []
	for i in n:
		xs.append(x0 + i * (card_w + room) + card_w / 2)
	return xs


func _draw() -> void:
	if state == null or not visible:
		return
	var rect := Rect2(Vector2.ZERO, size)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.12, 0.09, 0.04, 0.96)
	box.set_corner_radius_all(8)
	box.border_color = UiStyle.GOLD
	box.set_border_width_all(2)
	box.shadow_color = Color(1, 0.78, 0.39, 0.28)
	box.shadow_size = 30
	draw_style_box(box, rect)
	var inner := StyleBoxFlat.new()
	inner.draw_center = false
	inner.border_color = Color(UiStyle.GOLD, 0.25)
	inner.set_border_width_all(1)
	inner.set_corner_radius_all(6)
	draw_style_box(inner, rect.grow(-6))
	for x in [0.0, size.x]:
		var c := Vector2(x, size.y / 2)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 0), c + Vector2(0, 7), c + Vector2(-7, 0)]), Color.BLACK)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)]), UiStyle.GOLD)
	_draw_gain()


## 天赋给的"几张里选 1 张"一次拿几张（大于 1 时写出来）；别的是 0
func gain() -> int:
	var top := state.card_offer() if state else {}
	return int(top.get("gain", 1)) if top.get("kind", "") == "pick" and int(top.get("gain", 1)) > 1 else 0


## 置换的那一项：被换掉的那张的 id；别的是 ""
func swapping() -> String:
	if state == null or state.card_offer().get("kind", "") != "swap":
		return ""
	var at := state.swapping_at()
	return state.item_at(at).card if at else ""


## 牌左边的空里两行："选 1 张"、"获得 N 张"或"换掉 X"（金色、大一些）
func _draw_gain() -> void:
	var n := gain()
	var target := swapping()
	if n == 0 and target == "":
		return
	var center := Vector2((PAD + cards_left) / 2, size.y / 2)
	var top := tr("ui.adventure.pick_one")
	var bottom: String = tr("ui.adventure.swap_out") % CardDB.card_name(target) if target else tr("ui.adventure.gain_n") % n
	UiDraw.centered(self, UiStyle.SANS_MEDIUM, top, center - Vector2(0, 24), 26, Color(1, 0.94, 0.84, 0.8), Color(0, 0, 0, 0.7))
	UiDraw.centered(self, UiStyle.SERIF_HEAVY, bottom, center + Vector2(0, 22), 36, UiStyle.GOLD, Color(0, 0, 0, 0.7))
