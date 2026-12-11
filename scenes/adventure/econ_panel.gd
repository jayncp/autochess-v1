class_name EconPanel
extends Control
## 经济区（商店页面右上，和商店同高；样稿 mockups/shop/default_*.png、states_*.png、econ/states.png）：三行，多用图标。
## 1. 金币数；右边一排利息金币（到了一档就亮，下一枚按离下一档的进度从下往上涂金色），下面小字"利息 +N"；
##    利息翻倍时每枚是叠着的两枚，上限超过 3 时排两行（细栏里同样）；
## 2. 等级菱形 + 经验条（一整块，蓝色填的长度就是现在的经验；点它弹出概率表 OddsTable）、升级按钮（箭头 + 价格；钱不够灰、价格红；满级写"满级"）；
## 3. 刷新（价格；有免费次数时写"免费"，右上角一个绿色的小圆写剩几次）、锁定（锁上是蓝色）。
## 数都问 RunState（show_state），按钮按下发信号，由页面调操作。手机上第 2、3 行高 110（点击范围），PC 84。
## 商店收起时（bar）同样的按钮排成一行放进细栏：刷新、锁定 | 金币和利息 | 等级和经验条、升级（样稿 collapsed_*.png），不画底板。

signal level_pressed
signal buy_level_pressed
signal refresh_pressed
signal lock_pressed

const PAD := Vector2(20, 16)
const ROW := {false: 84.0, true: 110.0}
const GAP := 12.0
## 利息金币一行最多几枚（上限更高时排两行）
const INTEREST_ROW := 3
const GOLD_TEXT := Color("ffe08a")
const ICONS := {
	"level_up": preload("res://assets/ui/icons/level_up.png"),
	"refresh": preload("res://assets/ui/icons/refresh.png"),
	"lock": preload("res://assets/ui/icons/lock.png"),
	"unlock": preload("res://assets/ui/icons/unlock.png"),
}

var state: RunState
## 收起后的细栏里：排成一行
var bar := false:
	set(value):
		bar = value
		_layout()
		queue_redraw()
## 细栏里按钮的高（手机上点击范围扩到 110）、相邻两个的空
const BAR_BUTTON := {false: 70.0, true: 84.0}
const BAR_GAP := {false: 11.0, true: 14.0}
const BAR_REFRESH := 150.0
const BAR_GOLD := 230.0
const BAR_XP := {false: 96.0, true: 120.0}
## 免费刷新剩几次：刷新按钮右上角的小圆的半径（PC、手机）
const FREE_BADGE := {false: 15.0, true: 18.0}
## 细栏里两段之间的竖线（x）
var _separators: Array = []

var level_block := PlateButton.new()
var upgrade := PlateButton.new()
var refresh_button := PlateButton.new()
var lock_button := PlateButton.new()


## 经济区里的一个按钮：底板（style）和内容（paint）都自己画；手机上点击范围至少 110
class PlateButton extends Button:
	## gold 升级、off 钱不够、max 满级、blue 刷新、plate 锁（没锁）、lock_on 锁上、block 等级那一块（block_hot：开着概率表）
	var style := "plate":
		set(value):
			style = value
			queue_redraw()
	var paint := Callable()

	func _init() -> void:
		flat = true
		focus_mode = FOCUS_NONE
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)

	func _has_point(point: Vector2) -> bool:
		return HitButton.hit_rect(self, true).has_point(point)

	func _draw() -> void:
		var colors: Array = {
			"gold": [Color(0.3, 0.21, 0.06, 0.96), UiStyle.GOLD, 2, Color(1, 0.78, 0.43, 0.35)],
			"off": [Color(0.12, 0.13, 0.18, 0.96), Color(1, 1, 1, 0.22), 1, Color(0, 0, 0, 0)],
			"max": [Color(0.16, 0.12, 0.05, 0.92), Color(UiStyle.GOLD, 0.45), 1, Color(0, 0, 0, 0)],
			"blue": [Color(0.11, 0.14, 0.3, 0.96), Color(UiStyle.GOLD, 0.75), 2, Color(0, 0, 0, 0)],
			"plate": [Color(0.07, 0.09, 0.2, 0.95), Color(UiStyle.GOLD, 0.55), 1, Color(0, 0, 0, 0)],
			"lock_on": [Color(0.15, 0.29, 0.55, 1), Color("bfe0ff"), 2, Color(0.47, 0.7, 1, 0.6)],
			"block": [Color(0.016, 0.024, 0.063, 0.6), Color(UiStyle.GOLD, 0.45), 1, Color(0, 0, 0, 0)],
			"block_hot": [Color(0.06, 0.06, 0.08, 0.9), UiStyle.GOLD, 2, Color(1, 0.84, 0.47, 0.6)],
		}[style]
		var box := StyleBoxFlat.new()
		box.bg_color = colors[0].lightened(0.08) if is_hovered() and not disabled else colors[0]
		box.border_color = colors[1]
		box.set_border_width_all(colors[2])
		box.set_corner_radius_all(6)
		box.shadow_color = colors[3] if colors[3].a > 0 else Color(0, 0, 0, 0.5)
		box.shadow_size = 14 if colors[3].a > 0 else 8
		box.shadow_offset = Vector2.ZERO if colors[3].a > 0 else Vector2(0, 4)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		# 里面一圈细的暗线和淡金线，像样稿的嵌板
		var inner := StyleBoxFlat.new()
		inner.draw_center = false
		inner.border_color = Color(0, 0, 0, 0.4)
		inner.set_border_width_all(2)
		inner.set_corner_radius_all(4)
		draw_style_box(inner, Rect2(Vector2.ONE * colors[2], size - Vector2.ONE * colors[2] * 2))
		if paint.is_valid():
			paint.call(self)


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for button in [level_block, upgrade, refresh_button, lock_button]:
		add_child(button)
	level_block.style = "block"
	level_block.paint = _paint_level
	upgrade.paint = _paint_upgrade
	refresh_button.style = "blue"
	refresh_button.paint = _paint_refresh
	lock_button.paint = _paint_lock
	level_block.pressed.connect(func(): level_pressed.emit())
	upgrade.pressed.connect(func(): buy_level_pressed.emit())
	refresh_button.pressed.connect(func(): refresh_pressed.emit())
	lock_button.pressed.connect(func(): lock_pressed.emit())
	resized.connect(_layout)


## 按状态重画（每次操作之后由页面调用）
func show_state(run_state: RunState) -> void:
	state = run_state
	upgrade.style = {"": "gold", "no_gold": "off", "blocked": "off", "max_level": "max"}[state.can_buy_level()]
	# 待选的东西占着商店时刷新、锁定灰着；天赋禁止的操作也灰着
	var no_refresh := state.can_refresh() in ["pending_cards", "blocked"]
	refresh_button.style = "off" if no_refresh else "blue"
	refresh_button.disabled = no_refresh
	lock_button.style = "off" if state.pending_cards else ("lock_on" if state.locked else "plate")
	lock_button.disabled = not state.pending_cards.is_empty()
	queue_redraw()
	for button in [level_block, upgrade, refresh_button, lock_button]:
		button.queue_redraw()


func row_height() -> float:
	return ROW[global_var.touch]


## 细栏里经济这一段一共多宽
static func bar_width() -> float:
	var touch: bool = global_var.touch
	var h: float = BAR_BUTTON[touch]
	var g: float = BAR_GAP[touch]
	return BAR_REFRESH + g + h + 3 * g + BAR_GOLD + 3 * g + (h - 10 + 26 + BAR_XP[touch]) + g + h + 16


func _layout() -> void:
	if bar:
		_layout_bar()
		return
	var row := row_height()
	var inner := size - PAD * 2
	var bottom := size.y - PAD.y
	lock_button.position = Vector2(size.x - PAD.x - row, bottom - row)
	lock_button.size = Vector2(row, row)
	refresh_button.position = Vector2(PAD.x, bottom - row)
	refresh_button.size = Vector2(inner.x - row - GAP, row)
	var level_y := bottom - row * 2 - GAP
	upgrade.position = Vector2(size.x - PAD.x - row, level_y)
	upgrade.size = Vector2(row, row)
	level_block.position = Vector2(PAD.x, level_y)
	level_block.size = Vector2(inner.x - row - GAP, row)


## 一行：刷新、锁定 | 金币和利息 | 等级和经验条、升级，都上下居中
func _layout_bar() -> void:
	var touch: bool = global_var.touch
	var h: float = BAR_BUTTON[touch]
	var g: float = BAR_GAP[touch]
	var y := (size.y - h) / 2
	var x := 0.0
	refresh_button.position = Vector2(x, y)
	refresh_button.size = Vector2(BAR_REFRESH, h)
	x += BAR_REFRESH + g
	lock_button.position = Vector2(x, y)
	lock_button.size = Vector2(h, h)
	x += h + g
	_separators = [x + g / 2]
	x += 2 * g + BAR_GOLD
	_separators.append(x + g / 2)
	x += 2 * g
	level_block.position = Vector2(x, y)
	level_block.size = Vector2(h - 10 + 26 + BAR_XP[touch], h)
	x += level_block.size.x + g
	upgrade.position = Vector2(x, y)
	upgrade.size = Vector2(h + 16, h)


func _draw() -> void:
	if bar:
		_draw_bar()
		return
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.05, 0.065, 0.16, 0.86)
	plate.border_color = Color(UiStyle.GOLD, 0.5)
	plate.set_border_width_all(1)
	plate.set_corner_radius_all(8)
	plate.shadow_color = Color(0, 0, 0, 0.55)
	plate.shadow_size = 18
	plate.shadow_offset = Vector2(0, 8)
	draw_style_box(plate, Rect2(Vector2.ZERO, size))
	if state == null:
		return
	# 第 1 行：金币数，右边利息
	var top := PAD.y
	var line := level_block.position.y - GAP - top
	var center_y := top + line / 2
	var r := 26.0
	Coin.draw(self, Vector2(PAD.x + r, center_y), r)
	var amount := gold_text(state.gold)
	var baseline := center_y + (UiStyle.SANS_BOLD.get_ascent(56) - UiStyle.SANS_BOLD.get_descent(56)) / 2
	draw_string_outline(UiStyle.SANS_BOLD, Vector2(PAD.x + 2 * r + 14, baseline), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, 6, Color.BLACK)
	draw_string(UiStyle.SANS_BOLD, Vector2(PAD.x + 2 * r + 14, baseline), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color.WHITE)
	_draw_interest(Vector2(size.x - PAD.x, center_y), 17.0, 19 if global_var.touch else 17, line)


## 细栏里：两道竖线，中间金币和利息（小一号）
func _draw_bar() -> void:
	for x in _separators:
		draw_line(Vector2(x, 16), Vector2(x, size.y - 16), Color(UiStyle.GOLD, 0.3), 1.5)
	if state == null or _separators.size() < 2:
		return
	var left: float = _separators[0] + BAR_GAP[global_var.touch]
	var center_y := size.y / 2
	var r := 21.0
	Coin.draw(self, Vector2(left + r, center_y), r)
	var amount := gold_text(state.gold)
	var baseline := center_y + (UiStyle.SANS_BOLD.get_ascent(46) - UiStyle.SANS_BOLD.get_descent(46)) / 2
	draw_string_outline(UiStyle.SANS_BOLD, Vector2(left + 2 * r + 10, baseline), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, 5, Color.BLACK)
	draw_string(UiStyle.SANS_BOLD, Vector2(left + 2 * r + 10, baseline), amount, HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Color.WHITE)
	_draw_interest(Vector2(_separators[1] - BAR_GAP[global_var.touch], center_y), 14.0, 16, size.y - 16)


## 金币数：负数（透支的天赋）写"−"
static func gold_text(gold: int) -> String:
	return "−%d" % -gold if gold < 0 else str(gold)


## 利息：一档一枚金币（上限几档就几枚），到了的亮，下一枚按进度从下往上涂；下面小字"利息 +N"（right_center 是右边缘的中点）。
## 利息翻倍（一档给 2 个）时每枚是叠着的两枚；上限超过 3 时排两行、金币小一号（docs/plans/adventure-mvp-ui.md 4.1，样稿 interest_*.png）。
## 金币和小字一起在 room 那么高里上下居中；排两行时小字放在下面金币会太小（手机上经济区第一行矮），就放到金币左边
func _draw_interest(right_center: Vector2, r: float, small: int, room: float) -> void:
	var count := state.interest_cap()
	var rows := 1 if count <= INTEREST_ROW else 2
	var per_row := ceili(count / float(rows))
	var label_h := UiStyle.SANS_BOLD.get_ascent(small) + UiStyle.SANS_BOLD.get_descent(small)
	var below := true
	if rows > 1:
		r *= 0.8
		var fit := (room - 6 - label_h - (rows - 1) * 4 - r * 0.32) / (2 * rows)
		below = fit >= r * 0.75
		r = minf(r, fit if below else (room - (rows - 1) * 4 - r * 0.32) / (2 * rows))
	var doubled := state.interest_per_tier() > 1
	# 一枚占多宽（叠着两枚时后面那枚往右上错开）、之间的空
	var pip := 2 * r * (1.22 if doubled else 1.0)
	var gap := r * (0.25 if doubled else 0.47)
	var width := per_row * pip + (per_row - 1) * gap
	var bonus := state.interest()
	var label := tr("ui.shop.interest") + " "
	var number := "+%d" % bonus if bonus else "0"
	var label_w := UiStyle.SANS_MEDIUM.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	var total := label_w + UiStyle.SANS_BOLD.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	var text_w := UiStyle.SANS_MEDIUM.get_string_size(tr("ui.shop.interest") + " +0", HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	var center_x := right_center.x - (maxf(width, text_w) if below else width) / 2
	var row_h := 2 * r + 4
	var block := rows * row_h - 4 + (6 + label_h if below else 0.0)
	var first_y := right_center.y - block / 2 + r + (0.16 * r if doubled else 0.0)  # 后面那枚往上错开，整块往下一点
	var tier := state.interest_tier()
	for i in count:
		var row := i / per_row
		var front := Vector2(center_x - width / 2 + (i % per_row) * (pip + gap) + r, first_y + row * row_h)
		var coins := [front + Vector2(0.44, -0.32) * r, front] if doubled else [front]
		for center in coins:
			if i < tier:
				Coin.draw(self, center, r)
			elif i == tier:
				Coin.draw(self, center, r, true, true, state.interest_progress())
			else:
				Coin.draw(self, center, r, true)
	var x := center_x - total / 2
	var y := first_y + (rows - 1) * row_h + r + 6 + UiStyle.SANS_BOLD.get_ascent(small)
	if not below:
		x = center_x - width / 2 - 12 - total
		y = right_center.y + (UiStyle.SANS_BOLD.get_ascent(small) - UiStyle.SANS_BOLD.get_descent(small)) / 2
	draw_string(UiStyle.SANS_MEDIUM, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.6))
	draw_string(UiStyle.SANS_BOLD, Vector2(x + label_w, y), number, HORIZONTAL_ALIGNMENT_LEFT, -1, small, GOLD_TEXT)


## 等级那一块：菱形里写等级、下面小牌子"级"，右边经验条
func _paint_level(button: Control) -> void:
	if state == null:
		return
	var h := button.size.y
	var badge := minf(72.0, h - 10)
	var c := Vector2(6 + badge / 2, h / 2)
	var d := badge / 2 - 8
	var diamond := PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)])
	button.draw_colored_polygon(diamond, Color("4a3410"))
	diamond.append(diamond[0])
	button.draw_polyline(diamond, Color.BLACK, 4, true)
	button.draw_polyline(diamond, UiStyle.GOLD, 2, true)
	centered(button, UiStyle.SERIF_HEAVY, str(state.level), c + Vector2(0, -4), 32, Color("fff3d0"))
	var tag := Rect2(c.x - 14, c.y + d - 10, 28, 20)
	var tag_box := StyleBoxFlat.new()
	tag_box.bg_color = Color("2a1b04")
	tag_box.border_color = Color(UiStyle.GOLD, 0.6)
	tag_box.set_border_width_all(1)
	tag_box.set_corner_radius_all(3)
	button.draw_style_box(tag_box, tag)
	centered(button, UiStyle.SERIF_HEAVY, tr("ui.shop.level"), tag.get_center(), 14, Color("fff3d0"))
	# 经验条
	var bar := Rect2(6 + badge + 10, h / 2 - 16, button.size.x - badge - 32, 32)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.016, 0.024, 0.063, 0.85)
	back.set_corner_radius_all(6)
	var full := state.level >= RunState.MAX_LEVEL
	back.border_color = Color(UiStyle.GOLD, 0.6) if full else Color(0.55, 0.75, 1, 0.5)
	back.set_border_width_all(1)
	button.draw_style_box(back, bar)
	var need := state.xp_needed()
	var fill := 1.0 if full else clampf(float(state.xp) / need, 0, 1)
	# 填的长度就是现在的经验（不画下一回合白送的那一段，免得看起来比实际多）；很短时圆角跟着变小，不画出界
	var width := bar.size.x * fill
	if width >= 1:
		var bar_fill := StyleBoxFlat.new()
		bar_fill.bg_color = Color("b8841e") if full else Color("2f6fd0")
		bar_fill.set_corner_radius_all(mini(6, floori(width / 2)))
		button.draw_style_box(bar_fill, Rect2(bar.position, Vector2(width, bar.size.y)))
	if full:
		return
	var text := "%d/%d" % [state.xp, need]
	centered(button, UiStyle.SANS_BOLD, text, bar.get_center(), 19, Color.WHITE, Color("061430"))


## 升级：箭头在上、价格在下；满级写"满级"
func _paint_upgrade(button: Control) -> void:
	if state == null:
		return
	var center := button.size / 2
	if state.level >= RunState.MAX_LEVEL:
		centered(button, UiStyle.SERIF_HEAVY, tr("ui.shop.max_level"), center, 24, Color(1, 0.91, 0.67, 0.8))
		return
	var off := state.can_buy_level() != ""
	var icon := 32.0
	button.draw_texture_rect(ICONS.level_up, Rect2(center.x - icon / 2, center.y - icon - 2, icon, icon), false, Color(0.95, 0.9, 0.77, 0.3) if off else GOLD_TEXT)
	_price(button, Vector2(center.x, center.y + 18), state.level_cost(), 28, off)


## 刷新：图标 + 价格；有免费次数时写"免费"，右上角的小圆写剩几次
func _paint_refresh(button: Control) -> void:
	if state == null:
		return
	var icon := 40.0
	var free := state.free_refreshes > 0
	var text := tr("ui.shop.free")
	var cost := state.refresh_cost()
	var poor := state.can_refresh() != ""
	var content := icon + 12 + (UiStyle.SERIF_HEAVY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x if free else Coin.amount_width(15, str(cost), 30))
	var x := (button.size.x - content) / 2
	var cy := button.size.y / 2
	button.draw_texture_rect(ICONS.refresh, Rect2(x, cy - icon / 2, icon, icon), false, Color(UiStyle.GOLD, 0.4) if poor else UiStyle.GOLD)
	x += icon + 12
	if free:
		button.draw_string(UiStyle.SERIF_HEAVY, Vector2(x, cy + (UiStyle.SERIF_HEAVY.get_ascent(28) - UiStyle.SERIF_HEAVY.get_descent(28)) / 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("9cf08a"))
		_free_badge(button, state.free_refreshes)
	else:
		Coin.draw_amount(button, Vector2(x, cy), 15, str(cost), 30, Coin.POOR_TEXT if poor else GOLD_TEXT, poor)


## 免费刷新剩几次：按钮右上角压一个绿色的小圆（一半伸出按钮），写次数；按钮灰着时跟着变淡
static func _free_badge(button: Button, count: int) -> void:
	var r: float = FREE_BADGE[global_var.touch]
	var c := Vector2(button.size.x - r * 0.45, r * 0.45)
	var alpha := 0.4 if button.disabled else 1.0
	button.draw_circle(c, r + 2, Color(0, 0, 0, 0.6 * alpha), true, -1, true)
	button.draw_circle(c, r, Color(Color("9cf08a"), alpha), true, -1, true)
	button.draw_circle(c, r - 2, Color(Color("1f5a2a"), alpha), true, -1, true)
	centered(button, UiStyle.SANS_BOLD, str(count), c, roundi(r * 1.25), Color(Color("eaffe0"), alpha))


func _paint_lock(button: Control) -> void:
	if state == null:
		return
	var icon := 38.0
	var color := Color("e6f3ff") if state.locked else Color("ffe7a8")
	if button.disabled:
		color = Color(color, 0.3)
	button.draw_texture_rect(ICONS.lock if state.locked else ICONS.unlock, Rect2((button.size - Vector2.ONE * icon) / 2, Vector2.ONE * icon), false, color)


## 金币 + 数字，水平居中在 center
func _price(canvas: CanvasItem, center: Vector2, value: int, font_size: int, poor: bool) -> void:
	var r := font_size * 0.5
	var width := Coin.amount_width(r, str(value), font_size)
	Coin.draw_amount(canvas, Vector2(center.x - width / 2, center.y), r, str(value), font_size, Coin.POOR_TEXT if poor else GOLD_TEXT, poor)


## 一行字的中心放在 center（可以带描边）；待选的那一块也用
static func centered(canvas: CanvasItem, font: Font, text: String, center: Vector2, font_size: int, color: Color, outline := Color(0, 0, 0, 0)) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := Vector2(center.x - width / 2, center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2)
	if outline.a > 0:
		canvas.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, outline)
	canvas.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
