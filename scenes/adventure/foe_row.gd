class_name FoeRow
extends HBoxContainer
## 备战页面战斗区上面一行：这一回合的对手（docs/plans/adventure-mvp-ui.md 4.1，样稿 mockups/adventure/build_states_*.png）。
## - 还没选：两个对手各自赢了给的卡包，"赢了给 A 或 B"；
## - 选了：一块圆角的牌子（强弱的小标签、阵容的头像叠着排）→ 赢了给的卡包。普通是钢蓝，强敌是暗红。
## 数都问 AdventureRun（show_run），这里只排。

## 卡包的图、头像的直径（PC、手机）
const PACK := {false: 60.0, true: 72.0}
const PORTRAIT := {false: 34.0, true: 40.0}
const TIERS := {false: {"text": "ui.adventure.tier_normal", "bg": Color("23406e"), "fg": Color("dbe9ff"), "line": Color("8fb4e8")},
	true: {"text": "ui.adventure.tier_strong", "bg": Color("7a1828"), "fg": Color("ffe2dc"), "line": Color("ff8a7a")}}
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")

## 一共能占多宽（头像多时叠得紧一点）
var room := 340.0


func _init() -> void:
	alignment = ALIGNMENT_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)


func show_run(run: AdventureRun) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var touch: bool = global_var.touch
	custom_minimum_size.y = PACK[touch]
	if run.picked < 0:
		add_child(_text("ui.adventure.win_gives"))
		add_child(pack_image(run.foes[0].pack, PACK[touch]))
		add_child(_text("ui.adventure.or"))
		add_child(pack_image(run.foes[1].pack, PACK[touch]))
		return
	var foe: Dictionary = run.foes[run.picked]
	var pill := PanelContainer.new()
	pill.mouse_filter = MOUSE_FILTER_IGNORE
	var style: Dictionary = TIERS[bool(foe.strong)]
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.016, 0.024, 0.063, 0.78)
	box.set_corner_radius_all(30)
	box.border_color = style.line
	box.set_border_width_all(2)
	box.content_margin_left = 5
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	if foe.strong:
		box.shadow_color = Color(1, 0.35, 0.27, 0.35)
		box.shadow_size = 10
	pill.add_theme_stylebox_override("panel", box)
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 6)
	inside.add_child(tier_tag(bool(foe.strong), 18))
	var units := HBoxContainer.new()
	units.mouse_filter = MOUSE_FILTER_IGNORE
	var lineup := AdventureRun.lineup_of(foe.code)
	var size_: float = PORTRAIT[touch]
	# 头像叠着排：放不下时叠得紧一点
	var free_w: float = room - PACK[touch] - 40 - 80
	var step := clampf((free_w - size_) / maxf(1, lineup.size() - 1), size_ * 0.45, size_ - 7)
	units.add_theme_constant_override("separation", int(step - size_))
	for unit in lineup:
		units.add_child(UnitPortrait.small(unit[0], unit[1], size_))
	inside.add_child(units)
	pill.add_child(inside)
	add_child(pill)
	var arrow := Control.new()
	arrow.mouse_filter = MOUSE_FILTER_IGNORE
	arrow.custom_minimum_size = Vector2(14, 20)
	arrow.size_flags_vertical = SIZE_SHRINK_CENTER
	arrow.draw.connect(func(): arrow.draw_colored_polygon(PackedVector2Array([Vector2(1, 1), Vector2(13, 10), Vector2(1, 19)]), Color("ffd98a")))
	add_child(arrow)
	add_child(pack_image(foe.pack, PACK[touch]))


## 强弱的小标签："普通"（钢蓝）、"强敌"（暗红）
static func tier_tag(strong: bool, font_size: int) -> Label:
	var style: Dictionary = TIERS[strong]
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = style.text
	label.add_theme_font_override("font", SERIF_HEAVY)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", style.fg)
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = style.bg
	box.set_corner_radius_all(16)
	box.border_color = style.line
	box.set_border_width_all(1)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	label.add_theme_stylebox_override("normal", box)
	return label


## 卡包的图（效果牌的卡图），size 见方
static func pack_image(id: String, size: float) -> TextureRect:
	var image := TextureRect.new()
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.texture = CardFace.item_art(id)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * size
	image.size_flags_vertical = SIZE_SHRINK_CENTER
	return image


func _text(key: String) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = key
	label.add_theme_font_override("font", SANS_MEDIUM)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1, 0.94, 0.84, 0.7))
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	return label
