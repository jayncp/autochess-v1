class_name VersusLook
## 多人各页面共用的小部件（样稿 mockups/versus/，图标和颜色一览 colors.png）：座位色的名字（镜像的后面写"镜像"）、生命的数、等级的菱形、
## 金币和手牌的数、连胜连败的牌子、状态的小圆（房主、准备、人机、掉线、出局）、"已冻结"的牌子、在等房主时转的圈。

## 生命不高于这么多时数字变红
const LOW_LIFE := 20
const LOW_COLOR := Color("ff7a6a")
## 冻结的冰蓝：边、牌子的字
const ICE := Color("9fe0ff")
const ICE_TEXT := Color("06304a")
## 状态的小圆：[图标, 边的颜色, 图标的颜色, 底色]
const STATES := {
	"host": ["host", Color("ffd98a"), Color("ffd98a"), Color(0.016, 0.024, 0.063, 0.9)],
	"ready": ["check", Color("8dff7a"), Color("d8ffd0"), Color("1f6a2c")],
	"bot": ["bot", Color("9fb2d6"), Color("c6d4ee"), Color(0.016, 0.024, 0.063, 0.85)],
	"offline": ["offline", Color("ff9a4a"), Color("ffb070"), Color(0.016, 0.024, 0.063, 0.85)],
	"out": ["skull", Color("777777"), Color("aaaaaa"), Color(0.016, 0.024, 0.063, 0.85)],
}
## 小牌子平常的样子（chip 的 tone）：[底, 边, 字]
const CHIP := [Color(0.016, 0.024, 0.063, 0.8), Color(1, 0.85, 0.54, 0.4), Color.WHITE]


static func icon(name: String) -> Texture2D:
	return CardArt.cached_texture("res://assets/ui/icons/%s.png" % name)


## 一个图标，size 见方，染成 color
static func icon_rect(name: String, size: float, color: Color) -> TextureRect:
	var rect := TextureRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture = icon(name)
	rect.modulate = color
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.custom_minimum_size = Vector2.ONE * size
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rect


## 一排放东西的盒子，不接收点击
static func row(separation: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


## 玩家起的名字：不翻译，比 width 宽时末尾省略；color 是座位的颜色
static func name_label(name: String, font_size: int, color: Color, width := 260.0) -> Label:
	var label := UiLabel.make(name, UiStyle.SANS_BOLD, font_size, color)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = minf(ceilf(UiStyle.SANS_BOLD.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 2, width)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_outline(label)
	return label


## 名字（座位的颜色）和后面紫色的"镜像"，一共不超过 width 宽：放不下时名字省略，"镜像"留着
static func who(name: String, seat: int, font_size: int, width: float, mirror := false) -> HBoxContainer:
	var gap := roundi(font_size * 0.3)
	var box := row(gap)
	box.name = "Who"
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if mirror:
		var mark := UiLabel.make("ui.versus.mirror", UiStyle.SANS_BOLD, font_size, UiStyle.MIRROR_TEXT)
		mark.name = "Mirror"
		_outline(mark)
		box.add_child(mark)
		width -= gap + UiStyle.SANS_BOLD.get_string_size(UiLabel.translate("ui.versus.mirror"), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var label := name_label(name, font_size, UiStyle.SEATS[seat], width)
	label.name = "Name"
	box.add_child(label)
	box.move_child(label, 0)
	return box


static func life_label(life: int, font_size: int) -> Label:
	var label := UiLabel.make(str(life), UiStyle.SANS_BOLD, font_size, life_color(life))
	label.name = "Life"
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_outline(label)
	return label


static func life_color(life: int) -> Color:
	return LOW_COLOR if life <= LOW_LIFE else Color.WHITE


static func _outline(label: Label) -> void:
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))


## 等级：深蓝底金边的菱形里写数字，size 是对角线
static func level_mark(level: int, size: float) -> Control:
	var mark := _canvas("Level", Vector2(size, size))
	mark.draw.connect(func():
		var c := mark.size / 2
		UiDraw.diamond(mark, c, size / 2, Color.BLACK)
		UiDraw.diamond(mark, c, size / 2 - 2, UiStyle.GOLD)
		UiDraw.diamond(mark, c, size / 2 - 4.5, Color("141a3a"))
		UiDraw.centered(mark, UiStyle.SANS_BOLD, str(level), c, roundi(size * 0.46), Color.WHITE))
	return mark


## 金币的数（负的写"−"），占 width 宽、左对齐
static func gold_mark(gold: int, font_size: int, width: float) -> Control:
	var r := font_size * 0.54
	var mark := _canvas("Gold", Vector2(width, 2 * r + 4))
	mark.draw.connect(func(): Coin.draw_amount(mark, Vector2(0, mark.size.y / 2), r, EconPanel.gold_text(gold), font_size, Color.WHITE))
	return mark


## 这一局一共拿到多少金币（名次表）：金币加"+523"；同 value_mark、tally_mark 一起占固定的宽，几行才对得齐
static func earned_mark(gold: int, font_size: int, width: float) -> Control:
	var r := font_size * 0.54
	var mark := _canvas("Earned", Vector2(width, 2 * r + 4))
	mark.set_meta("text", "+%d" % gold)
	mark.draw.connect(func(): Coin.draw_amount(mark, Vector2(0, mark.size.y / 2), r, mark.get_meta("text"), font_size, Color.WHITE))
	return mark


## 阵容值多少金币（名次表）：一颗小牌子里双剑、金币、数，和 earned_mark 分得开
static func value_mark(value: int, font_size: int, width: float) -> Control:
	var r := font_size * 0.5
	var mark := _canvas("Value", Vector2(width, font_size * 1.6))
	mark.set_meta("text", str(value))
	mark.draw.connect(func():
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.016, 0.024, 0.063, 0.7)
		box.border_color = Color(UiStyle.GOLD, 0.45)
		box.set_border_width_all(1)
		box.set_corner_radius_all(roundi(mark.size.y / 2))
		var side := font_size * 0.95
		var middle := mark.size.y / 2
		var used := 8 + side + 5 + Coin.amount_width(r, mark.get_meta("text"), font_size) + 10
		mark.draw_style_box(box, Rect2(0, 0, used, mark.size.y))
		mark.draw_texture_rect(icon("tier_normal"), Rect2(8, middle - side / 2, side, side), false, Color("ffd9c8"))
		Coin.draw_amount(mark, Vector2(8 + side + 5, middle), r, mark.get_meta("text"), font_size, Color.WHITE))
	return mark


## 几胜几负几平（名次表）：回合进度上赢、输、平的菱形，后面是数
static func tally_mark(tally: Dictionary, font_size: int, width: float) -> Control:
	var mark := _canvas("Tally", Vector2(width, font_size * 1.6))
	mark.set_meta("text", "%d-%d-%d" % [tally.win, tally.loss, tally.draw])
	mark.draw.connect(func():
		var side := font_size * 1.8  # 图四周留了空
		var baseline := mark.size.y / 2 + (UiStyle.SANS_BOLD.get_ascent(font_size) - UiStyle.SANS_BOLD.get_descent(font_size)) / 2
		var kinds := ["win", "loss", "draw"]
		for k in 3:
			var x: float = k * width / 3
			mark.draw_texture_rect(RunLook.icon_of("round_" + kinds[k]), Rect2(x - side * 0.16, mark.size.y / 2 - side / 2, side, side), false)
			mark.draw_string(UiStyle.SANS_BOLD, Vector2(x + side * 0.72, baseline), str(tally[kinds[k]]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE))
	return mark


## 手牌的张数：一叠牌的图标加数
static func hand_mark(count: int, font_size: int, width: float) -> Control:
	var side := font_size * 1.1
	var mark := _canvas("Hand", Vector2(width, side + 4))
	mark.draw.connect(func():
		mark.draw_texture_rect(icon("deck"), Rect2(0, mark.size.y / 2 - side / 2, side, side), false, Color("b9c8e8"))
		var baseline := mark.size.y / 2 + (UiStyle.SANS_BOLD.get_ascent(font_size) - UiStyle.SANS_BOLD.get_descent(font_size)) / 2
		mark.draw_string(UiStyle.SANS_BOLD, Vector2(side + 6, baseline), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE))
	return mark


## 连胜（橙）、连败（蓝）："胜4""败2"；没有连着的是空的，占同样的宽
static func streak_mark(streak: int, font_size: int) -> Control:
	var mark := _canvas("Streak", Vector2(font_size * 3.1, font_size * 1.7))
	if streak == 0:
		return mark
	var text := UiLabel.translate("ui.versus.win_streak" if streak > 0 else "ui.versus.loss_streak") % absi(streak)
	mark.set_meta("text", text)
	mark.draw.connect(func():
		var box := StyleBoxFlat.new()
		box.bg_color = Color("7a3a08") if streak > 0 else Color("1c3560")
		box.border_color = Color("ffb84a") if streak > 0 else Color("7ab0ff")
		box.set_border_width_all(2)
		box.set_corner_radius_all(roundi(mark.size.y / 2))
		mark.draw_style_box(box, Rect2(Vector2.ZERO, mark.size))
		UiDraw.centered(mark, UiStyle.SERIF_HEAVY, text, mark.size / 2, font_size, Color("ffd98a") if streak > 0 else Color("bcd8ff")))
	return mark


## 状态的小圆：which 是 STATES 的键
static func state_mark(which: String, size: float) -> Control:
	var look: Array = STATES[which]
	var mark := _canvas(which.capitalize(), Vector2(size, size))
	mark.draw.connect(func():
		var c := mark.size / 2
		mark.draw_circle(c, size / 2, look[3], true, -1, true)
		mark.draw_arc(c, size / 2 - 1, 0, TAU, 40, look[1], maxf(1.5, size * 0.04), true)
		var s := size * 0.62
		mark.draw_texture_rect(icon(look[0]), Rect2(c - Vector2(s, s) / 2, Vector2(s, s)), false, look[2]))
	return mark


## 打完的一场赢的人头像上的"胜"：r 是半径
static func draw_won(on: CanvasItem, center: Vector2, r: float) -> void:
	on.draw_circle(center, r, UiStyle.GOLD, true, -1, true)
	on.draw_circle(center, r - 2, Color("7a3a08"), true, -1, true)
	UiDraw.centered(on, UiStyle.SERIF_HEAVY, UiLabel.translate("ui.versus.won"), center, roundi(r * 1.06), Color("ffe08a"))


## 一个座位现在的状态有哪些小圆（房间的名单、玩家列表共用）：出局的只有出局；人机、掉线
static func states_of(seat: Dictionary) -> Array:
	if not seat.get("alive", true):
		return ["out"]
	return ["bot"] if seat.bot else ([] if seat.online else ["offline"])


## "已冻结"：冰蓝的圆角牌子，雪花加字
static func frozen_tag(small := false) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.name = "Frozen"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color("b4e8ff")
	box.set_corner_radius_all(18)
	box.border_color = ICE_TEXT
	box.set_border_width_all(2)
	box.shadow_color = Color(0.55, 0.86, 1, 0.6)
	box.shadow_size = 10
	box.content_margin_left = 11 if small else 16
	box.content_margin_right = box.content_margin_left
	box.content_margin_top = 0 if small else 2
	box.content_margin_bottom = box.content_margin_top
	tag.add_theme_stylebox_override("panel", box)
	var line := row(5 if small else 8)
	line.add_child(icon_rect("frost", 20 if small else 24, ICE_TEXT))
	line.add_child(UiLabel.make("ui.versus.frozen", UiStyle.SERIF_HEAVY, 18 if small else 21, ICE_TEXT))
	tag.add_child(line)
	return tag


## 线上服务能不能用的点（GameSettings.relay_state）：[颜色, 字的颜色]
const SERVICE := {
	"ok": [Color("6fe08a"), Color("8ff0a4")],
	"expired": [Color("ff6f5e"), Color("ff9a8a")],
	"none": [Color("7d8496"), Color(1, 1, 1, 0.6)],
}


## 房间码的字：粗体，字和字隔开 spacing
static func code_font(spacing: int) -> Font:
	var font: FontVariation = UiStyle.SANS_BOLD.duplicate()
	font.spacing_glyph = spacing
	return font


static func service_dot(state: String) -> Control:
	var dot := _canvas("Dot", Vector2(16, 16))
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.draw.connect(func():
		if state != "none":
			dot.draw_circle(dot.size / 2, 12, Color(SERVICE[state][0], 0.25), true, -1, true)
		dot.draw_circle(dot.size / 2, 7, SERVICE[state][0], true, -1, true))
	return dot


## 一颗小牌子（房间页的"8 人""第 9 回合"、座位上的"人机""没准备"）：图标可以没有；tone 是 [底, 边, 字]
static func chip(text: String, icon_name := "", tone: Array = CHIP, font_size := 22, height := 42.0) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.custom_minimum_size.y = height
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = tone[0]
	box.border_color = tone[1]
	box.set_border_width_all(2)
	box.set_corner_radius_all(roundi(height / 2))
	box.content_margin_left = height * 0.38
	box.content_margin_right = box.content_margin_left
	tag.add_theme_stylebox_override("panel", box)
	var line := row(8)
	if icon_name:
		line.add_child(icon_rect(icon_name, height * 0.55, tone[2]))
	if text:
		line.add_child(UiLabel.make(text, UiStyle.SERIF_HEAVY, font_size, tone[2]))
	tag.add_child(line)
	return tag


## 一块面板的底（房间、玩家列表、房间管理）：深蓝渐暗、淡金边；line 换边的颜色，glow 是外面一圈光
static func panel_box(line := UiStyle.GOLD, width := 2, glow := Color(0, 0, 0, 0.6)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.055, 0.07, 0.17, 0.98)
	box.set_corner_radius_all(12)
	box.border_color = line
	box.set_border_width_all(width)
	box.shadow_color = glow
	box.shadow_size = 28
	return box


## 压暗整个屏幕的一层底
static func dim(alpha := 0.72) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color(0.02, 0.027, 0.063, alpha)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _canvas(name: String, size: Vector2) -> Control:
	var canvas := Control.new()
	canvas.name = name
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.custom_minimum_size = size
	canvas.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return canvas
