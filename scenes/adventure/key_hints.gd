class_name KeyHints
extends Control
## 按住 Tab 显示的快捷键（PC，docs/design/ui.md 6.8，样稿 mockups/shop/keys_pc.png、keys_collapsed_pc.png）：
## 画面压暗；有快捷键的按钮（刷新、升级、锁定、收起商店；没显示的不贴）留在暗层上面，右上角贴键帽；悬停的牌上写它能用的键；
## 队列中间一张总表（悬停在牌上、按钮、鼠标三列）。松开就收起（由页面管）。不接收输入。
## 键在 KEYS 里（以后可以在设置里改）。

## 快捷键：功能 -> 键
const KEYS := {"buy": KEY_F, "sell": KEY_E, "refresh": KEY_D, "level": KEY_R, "lock": KEY_Q, "fold": KEY_W}
const KEY_COLOR := Color("f4f1e8")
const MOUSE_COLOR := Color("cfe6ff")
const KEY_TEXT := Color("1a1206")
const Z := 1450

## 要贴键帽的按钮：[按钮, 键名]
var buttons: Array = []
## 悬停的牌（卡牌节点）和它的位置 [区域, 下标]；没有为 null
var card = null
var place: Array = []
## 总表放在哪（中心）
var table_center := Vector2.ZERO
## 暗层上面的一层：按钮的键帽、悬停的牌上的键（按钮和那张牌提到暗层和这一层之间）
var _over := Control.new()
## 正在往哪一层上画（暗层本身或者上面那一层）
var _canvas: CanvasItem = self


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	z_as_relative = false
	z_index = Z
	visible = false
	_over.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.z_index = 2
	_over.draw.connect(_draw_over)
	add_child(_over)


## 显示：按钮提到暗层上面；收起时放回去
func set_shown(on: bool) -> void:
	visible = on
	for entry in buttons:
		var button: Control = entry[0]
		button.z_as_relative = not on
		button.z_index = Z + 1 if on else 0
	set_card(card if on else null, place)
	redraw()


## 按钮、总表挪了之后重画
func redraw() -> void:
	queue_redraw()
	_over.queue_redraw()


## 悬停的牌换了：旧的放回原来的图层，新的提到暗层上面
func set_card(new_card, new_place: Array) -> void:
	if card and is_instance_valid(card) and card != new_card:
		card.z_as_relative = true
		card.z_index = card.old_z_index if card.old_z_index != null else 0
	card = new_card if visible else null
	place = new_place
	if card and is_instance_valid(card):
		card.z_as_relative = false
		card.z_index = Z + 1
	_over.queue_redraw()


func _draw() -> void:
	_canvas = self
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.02, 0.055, 0.55))
	_table()


func _draw_over() -> void:
	_canvas = _over
	for entry in buttons:
		var rect: Rect2 = entry[0].get_global_rect()
		if entry[0].is_visible_in_tree():
			_keycap(Vector2(rect.end.x - 6, rect.position.y + 4), entry[1], KEY_COLOR, true)
	if card and is_instance_valid(card) and place:
		_card_hints()


## 键帽：右上角对着 anchor（right 为真时 anchor 是键帽的右上角，否则是左边中点）；返回宽
func _keycap(anchor: Vector2, text: String, color: Color, right := false, font_size := 22) -> float:
	var canvas: CanvasItem = _canvas
	var width := maxf(40.0, UiStyle.SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + 22)
	var height := font_size + 18.0
	var pos := Vector2(anchor.x - width + 14, anchor.y - 14) if right else Vector2(anchor.x, anchor.y - height / 2)
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(6)
	box.border_color = Color(0, 0, 0, 0.8)
	box.set_border_width_all(2)
	box.border_width_bottom = 4
	box.shadow_color = Color(0, 0, 0, 0.5)
	box.shadow_size = 6
	canvas.draw_style_box(box, Rect2(pos, Vector2(width, height)))
	var baseline := pos.y + height / 2 + (UiStyle.SANS_BOLD.get_ascent(font_size) - UiStyle.SANS_BOLD.get_descent(font_size)) / 2 - 1
	canvas.draw_string(UiStyle.SANS_BOLD, Vector2(pos.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, KEY_TEXT)
	return width


## 悬停的牌上：它能用的键（商店的牌：购买、觉醒后、细看；手牌、场上的牌：卖出、觉醒后、手牌的角色双击上场；效果牌只有卖出）
func _card_hints() -> void:
	var lines := []
	var character: bool = card.card_id != "" and not ItemDB.has(card.card_id)
	if place[0] == RunState.SHOP:
		lines.append([OS.get_keycode_string(KEYS.buy), tr("ui.keys.buy"), KEY_COLOR])
	else:
		lines.append([OS.get_keycode_string(KEYS.sell), tr("ui.keys.sell"), KEY_COLOR])
	if character:
		var awakened := CardDB.is_awakened(card.card_id)
		lines.append(["Shift", tr("ui.keys.original" if awakened else "ui.keys.awakened"), KEY_COLOR])
	if place[0] == RunState.SHOP:
		lines.append([tr("ui.keys.right"), tr("ui.keys.detail"), MOUSE_COLOR])
	elif place[0] == RunState.HAND and character:
		lines.append([tr("ui.keys.double"), tr("ui.keys.deploy"), MOUSE_COLOR])
	var face_size: Vector2 = card.face.get_size()
	var rect := Rect2(card.global_position - face_size / 2, face_size)
	var line_h := 46.0
	var panel := Rect2(rect.position.x + 10, rect.get_center().y - lines.size() * line_h / 2 - 10, rect.size.x - 20, lines.size() * line_h + 20)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.04, 0.094, 0.9)
	box.set_corner_radius_all(8)
	box.border_color = Color(UiStyle.GOLD, 0.5)
	box.set_border_width_all(1)
	_over.draw_style_box(box, panel)
	var glow := StyleBoxFlat.new()
	glow.draw_center = false
	glow.set_corner_radius_all(12)
	glow.border_color = UiStyle.GOLD
	glow.set_border_width_all(3)
	glow.shadow_color = Color(1, 0.84, 0.47, 0.5)
	glow.shadow_size = 20
	_over.draw_style_box(glow, rect.grow(3))
	for i in lines.size():
		var y := panel.position.y + 10 + line_h * (i + 0.5)
		var x := panel.position.x + 12
		var width := _keycap(Vector2(x, y), lines[i][0], lines[i][2], false, 18)
		_text(Vector2(x + width + 10, y), lines[i][1], UiStyle.SERIF_HEAVY, 22, Color("fff3d0"))


## 队列中间的总表：标题一行，三列（悬停在牌上、按钮、鼠标），最下面一行小字
func _table() -> void:
	var columns := [
		[tr("ui.keys.hover"), [[OS.get_keycode_string(KEYS.buy), "ui.keys.buy", "ui.keys.shop_card", KEY_COLOR],
			[OS.get_keycode_string(KEYS.sell), "ui.keys.sell", "ui.keys.own_card", KEY_COLOR], ["Shift", "ui.keys.shift", "", KEY_COLOR]]],
		[tr("ui.keys.buttons"), [[OS.get_keycode_string(KEYS.refresh), "ui.keys.refresh", "", KEY_COLOR],
			[OS.get_keycode_string(KEYS.level), "ui.keys.level", "", KEY_COLOR], [OS.get_keycode_string(KEYS.lock), "ui.keys.lock", "", KEY_COLOR],
			[OS.get_keycode_string(KEYS.fold), "ui.keys.fold", "", KEY_COLOR]]],
		[tr("ui.keys.mouse"), [[tr("ui.keys.left"), "ui.keys.buy", "ui.keys.shop_card", MOUSE_COLOR],
			[tr("ui.keys.right"), "ui.keys.detail", "ui.keys.shop_card", MOUSE_COLOR], [tr("ui.keys.double"), "ui.keys.deploy", "ui.keys.hand_char", MOUSE_COLOR]]],
	]
	var widths := [340.0, 210.0, 260.0]
	var gap := 40.0
	var size_ := Vector2(widths.reduce(func(a, b): return a + b) + gap * 2 + 60, 382)
	var panel := Rect2(table_center - size_ / 2, size_)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.065, 0.16, 0.96)
	box.set_corner_radius_all(8)
	box.border_color = Color(UiStyle.GOLD, 0.6)
	box.set_border_width_all(2)
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 24
	draw_style_box(box, panel)
	var x := panel.position.x + 30
	var y := panel.position.y + 40
	var width := _keycap(Vector2(x, y), "Tab", Color("e9c46a"), false, 20)
	_text(Vector2(x + width + 14, y), tr("ui.keys.title"), UiStyle.SERIF_HEAVY, 24, Color("ffe7a8"))
	draw_line(Vector2(x, y + 32), Vector2(panel.end.x - 30, y + 32), Color(UiStyle.GOLD, 0.25), 1)
	for c in columns.size():
		var cy := y + 66
		_text(Vector2(x, cy), columns[c][0], UiStyle.SANS_MEDIUM, 18, Color(1, 0.94, 0.84, 0.6))
		for row in columns[c][1]:
			cy += 52
			var w := _keycap(Vector2(x, cy), row[0], row[3], false, 18)
			var label := tr(row[1])
			_text(Vector2(x + w + 12, cy), label, UiStyle.SERIF_HEAVY, 24, Color.WHITE)
			if row[2]:
				var lw := UiStyle.SERIF_HEAVY.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
				_text(Vector2(x + w + 12 + lw + 10, cy + 2), tr(row[2]), UiStyle.SANS_MEDIUM, 17, Color(1, 1, 1, 0.55))
		x += widths[c] + gap
	var note := tr("ui.keys.later")
	var note_w := UiStyle.SANS_MEDIUM.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(Vector2(panel.end.x - 30 - note_w, panel.end.y - 26), note, UiStyle.SANS_MEDIUM, 17, Color(1, 1, 1, 0.45))


## 一段字，左边中点在 left_center
func _text(left_center: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	var baseline := left_center.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2
	_canvas.draw_string_outline(font, Vector2(left_center.x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.7))
	_canvas.draw_string(font, Vector2(left_center.x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
