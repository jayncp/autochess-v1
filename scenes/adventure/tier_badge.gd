class_name TierBadge
extends PanelContainer
## 对手强弱的牌子（docs/design/ui.md 6.8、6.9）：普通是钢蓝（交叉的剑），强敌是暗红（角盔），精英、首领
## 是强敌的颜色、王冠、写"精英""首领"；圆角的底加字，可以带图标；
## 大小按字号（选对手那一层的大牌子 26 带图标，备战页面对手那一行的小牌子 18 不带）。
## STYLES 是这两种的颜色表，带着这个牌子的整块（选对手的一排、对手那一行的圆角牌子）的边框和底色也用它。

## 每种：整块的底（bg）、边（line）、发光（glow，普通没有）；牌子的底（tag）、边（tag_line）、字和图标（text）
const STYLES := {
	false: {"bg": Color(0.055, 0.086, 0.2, 0.92), "line": Color("8fb4e8"), "glow": Color(0, 0, 0, 0),
		"tag": Color("23406e"), "tag_line": Color("8fb4e8"), "text": Color("dbe9ff")},
	true: {"bg": Color(0.17, 0.04, 0.07, 0.92), "line": Color("ff8a7a"), "glow": Color(1, 0.35, 0.27, 0.45),
		"tag": Color("a3243a"), "tag_line": Color("ffb0a2"), "text": Color("ffe6e0")},
}
const ICONS := {false: preload("res://assets/ui/icons/tier_normal.png"), true: preload("res://assets/ui/icons/tier_strong.png")}
const ELITE_ICON := preload("res://assets/ui/icons/tier_elite.png")


## 一个对手是不是精英、首领（make 的 special）：boss、elite，都不是是 ""
static func special_of(foe: Dictionary) -> String:
	if foe.get("boss", false):
		return "boss"
	return "elite" if foe.get("elite", "") != "" else ""


## special 是 elite、boss 时换成王冠和"精英""首领"（special_of）
static func make(strong: bool, font_size: int, with_icon: bool, special := "") -> TierBadge:
	var style: Dictionary = STYLES[strong]
	var badge := TierBadge.new()
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.size_flags_horizontal = SIZE_SHRINK_BEGIN
	badge.size_flags_vertical = SIZE_SHRINK_CENTER
	var big := font_size >= 24
	var box := StyleBoxFlat.new()
	box.bg_color = style.tag
	box.set_corner_radius_all(roundi(font_size * 0.85))
	box.border_color = style.tag_line
	box.set_border_width_all(2 if big else 1)
	box.content_margin_left = font_size * 0.45
	box.content_margin_right = font_size * (0.7 if with_icon else 0.45)
	box.content_margin_top = 4 if big else 3
	box.content_margin_bottom = 4 if big else 3
	box.shadow_color = style.glow
	box.shadow_size = 12 if strong and big else 0
	badge.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	if with_icon:
		var icon := TextureRect.new()
		icon.texture = ELITE_ICON if special else ICONS[strong]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2.ONE * roundf(font_size * 1.15)
		icon.modulate = style.text
		icon.size_flags_vertical = SIZE_SHRINK_CENTER
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(icon)
	var key := "ui.adventure.tier_" + special if special else "ui.adventure.tier_strong" if strong else "ui.adventure.tier_normal"
	row.add_child(UiLabel.make(key, UiStyle.SERIF_HEAVY, font_size, style.text))
	badge.add_child(row)
	return badge
