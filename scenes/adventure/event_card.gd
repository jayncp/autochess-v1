class_name EventCard
extends Button
## 特殊事件的卡（docs/plans/events.md 第 6 节，没有样稿，照天赋卡的大小和排法做）：竖的牌（宽是高的 TalentCard.ASPECT），深色的底、
## 青色的边（主动选的风险：魔鬼交易、精英是红边），上面事件的图标（assets/ui/events/<id>.png，just art 画的），下面名字、一道分隔线、
## 说明（event_desc），最下面有几样选项的列出来（补给、特训），价格（复制、特训；变化、熔炼写"不收钱"）或代价和奖励（魔鬼交易、精英：红字写代价）。
## 整张是按钮：选事件时点一下就是选它。字都按高度缩放（高 BASE_H 时是下面的数）。
## 别处也用这里的：事件的图标（icon）、一条效果的短文字（effect_text，补给的五样、奖励）、卡下面的那几行（lines）。

## 高 460 时的尺寸：上面留的空、图标、名字的字号、分隔线上下的空、两边留的空、下面留的空、说明和下面几行的字号
const BASE_H := 460.0
const TOP := 26.0
const ICON := 150.0
const NAME := 40
const RULE_GAP := 12.0
const SIDE := 28.0
const BOTTOM := 24.0
const FONT := 24
const LINE_FONT := 22
const RADIUS := 16.0
const TEAL := Color("4fd1c5")
const RED := Color("ff7a62")
const GOLD := Color("ffd98a")
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")

## 事件的 id
var event := ""
## 主动选的风险（魔鬼交易、精英）：红边、选之前确认一次
var risky := false

var _name := Label.new()
var _desc := Label.new()
var _lines := VBoxContainer.new()
var _icon := TextureRect.new()


## 一张事件卡：def 是这个回合的定义（RunState.event_def，随回合的数已经换好）
static func make(def: Dictionary) -> EventCard:
	var card := EventCard.new()
	card.event = def.id
	card.risky = is_risky(def)
	card._icon.texture = icon(def.id)
	card._name.text = EventDB.event_name(def.id)
	card._desc.text = card.tr("event_desc." + def.id)
	for line in lines(def):
		var label := UiLabel.make(line[0], SANS_MEDIUM, LINE_FONT, line[1])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		card._lines.add_child(label)
	return card


## 事件的图标（just art 画的）；不认得的是 null
static func icon(id: String) -> Texture2D:
	var path := "res://assets/ui/events/%s.png" % id
	return CardFace.cached_texture(path) if ResourceLoader.exists(path) else null


## 主动选的风险：不能放弃、选了就成交的（魔鬼交易、精英；选之前确认一次）
static func is_risky(def: Dictionary) -> bool:
	return not def.get("skip", true) and def.get("steps", 0) == 0


## 卡下面的几行 [文字, 颜色]：几样选项的名字（补给、特训；有短名字 event_option_short 的用短的，数写在弹窗右边的选项上）；
## 价格（一个数；按星级的写范围）、不收钱（变化、熔炼），代价（红）和奖励（魔鬼交易：选定时做的效果；精英：下一回合打精英，赢了给的）
static func lines(def: Dictionary) -> Array:
	var out := []
	if def.has("options"):
		var names: Array = def.options.map(func(o): return option_short(def.id, o.id))
		out.append([" · ".join(names), Color(1, 0.94, 0.84, 0.8)])
	var price = def.get("price")
	if price is Array:
		out.append([TranslationServer.translate("ui.event.price_star") % _range(price.min(), price.max()), GOLD])
	elif price != null:
		out.append([TranslationServer.translate("ui.event.price") % price, GOLD])
	elif def.get("steps", 0) > 0 and def.has("act"):
		out.append([TranslationServer.translate("ui.event.free"), Color(1, 0.94, 0.84, 0.7)])
	var costs := []
	var gains := []
	for e in def.get("effects", []):
		var text := effect_text(e)
		if text != "":
			(costs if e.do == "life" and e.amount < 0 else gains).append(text)
	if def.get("elite", false):
		costs.append(TranslationServer.translate("ui.event.fx.elite"))
	if costs:
		out.append([TranslationServer.translate("ui.event.cost") % "、".join(costs), RED])
	if gains:
		out.append([TranslationServer.translate("ui.event.reward") % "、".join(gains), GOLD])
	if def.get("elite", false):
		out.append([TranslationServer.translate("ui.event.win_reward") % reward_text(def), GOLD])
	return out


## 精英赢了给的，几样用顿号连起来
static func reward_text(def: Dictionary) -> String:
	return "、".join(def.get("reward", []).map(effect_text).filter(func(t): return t != ""))


## 一个选项在卡上列的名字：有短名字（event_option_short.<事件>.<选项>）用短的，没有用选项的名字（event_option）
static func option_short(event_id: String, option_id: String) -> String:
	var short := "event_option_short.%s.%s" % [event_id, option_id]
	var text := String(TranslationServer.translate(short))
	return text if text != short else String(TranslationServer.translate("event_option.%s.%s" % [event_id, option_id]))


## 一条效果（随回合的数已经换好）的短文字："4★ 角色"、"高级种族包 ×2"、"15 经验"……；做了没有东西的（0 金币）、不认得的是 ""
static func effect_text(e: Dictionary) -> String:
	var tr_ := func(key: String) -> String: return String(TranslationServer.translate(key))
	var count: int = e.get("count", 1)
	var text := ""
	match e.do:
		"card":
			var star = e.get("star", e.get("filter", {}).get("star", 0))
			var stars: String = _range(star[0], star[1]) if star is Array else str(star)
			text = tr_.call("ui.event.fx.card") % [stars, tr_.call("ui.event.fx." + e.filter.get("type", "character"))]
		"pack":
			var names: Array = e.packs.map(func(p): return ItemDB.item_name(p) if ItemDB.has(p) else tr_.call("ui.event.group." + p))
			text = tr_.call("ui.event.fx.or").join(names)
		"gold":
			text = tr_.call("ui.event.fx.gold") % e.amount if e.amount else ""
		"xp":
			text = tr_.call("ui.event.fx.xp") % e.amount
		"free_refreshes":
			text = tr_.call("ui.event.fx.refresh") % e.amount
		"life":
			text = tr_.call("ui.event.fx.life") % e.amount if e.amount > 0 else tr_.call("ui.event.fx.life_cost") % -e.amount
	return tr_.call("ui.event.fx.times") % [text, count] if text != "" and count > 1 else text


static func _range(low: int, high: int) -> String:
	return str(low) if low == high else "%d–%d" % [low, high]


func _init() -> void:
	theme_type_variation = &"PlainButton"
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_icon)
	for label in [_name, _desc]:
		label.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(label)
	_name.add_theme_font_override("font", SERIF_HEAVY)
	_name.add_theme_color_override("font_color", GOLD)
	_name.add_theme_constant_override("outline_size", 6)
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.add_theme_font_override("font", SANS_MEDIUM)
	_desc.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_lines.mouse_filter = MOUSE_FILTER_IGNORE
	_lines.alignment = BoxContainer.ALIGNMENT_END
	add_child(_lines)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	resized.connect(_layout)


func _ready() -> void:
	_layout()


## 图标、名字、分隔线、说明、下面几行，按高度缩放
func _layout() -> void:
	var k := size.y / BASE_H
	_icon.size = Vector2.ONE * ICON * k
	_icon.position = Vector2((size.x - _icon.size.x) / 2, TOP * k)
	_name.add_theme_font_size_override("font_size", roundi(NAME * k))
	_name.size = Vector2(size.x, 0)
	_name.position = Vector2(0, _icon.position.y + _icon.size.y + 2 * k)
	_name.size = Vector2(size.x, _name.get_combined_minimum_size().y)
	var rule_y := _rule_y()
	_desc.add_theme_font_size_override("font_size", roundi(FONT * k))
	_desc.position = Vector2(SIDE * k, rule_y + RULE_GAP * k)
	_desc.size = Vector2(size.x - 2 * SIDE * k, 0)
	for label in _lines.get_children():
		label.add_theme_font_size_override("font_size", roundi(LINE_FONT * k))
	_lines.add_theme_constant_override("separation", roundi(4 * k))
	var lines_h := _lines.get_combined_minimum_size().y
	_lines.size = Vector2(size.x - 2 * SIDE * k, lines_h)
	_lines.position = Vector2(SIDE * k, size.y - BOTTOM * k - lines_h)
	queue_redraw()


func _rule_y() -> float:
	return _name.position.y + _name.size.y + RULE_GAP * size.y / BASE_H


func _draw() -> void:
	var edge := RED if risky else TEAL
	var hover := is_hovered() and not disabled
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.17, 0.05, 0.08, 0.97) if risky else Color(0.04, 0.1, 0.16, 0.97)
	box.set_corner_radius_all(roundi(RADIUS))
	box.border_color = edge.lightened(0.3) if hover else edge
	box.set_border_width_all(3 if hover else 2)
	box.shadow_color = Color(edge, 0.55 if hover else 0.28)
	box.shadow_size = 26 if hover else 14
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var inner := StyleBoxFlat.new()
	inner.draw_center = false
	inner.border_color = Color(edge, 0.3)
	inner.set_border_width_all(1)
	inner.set_corner_radius_all(roundi(RADIUS - 4))
	draw_style_box(inner, Rect2(Vector2.ONE * 6, size - Vector2.ONE * 12))
	# 名字下面的分隔线，中间一颗菱形
	var y := _rule_y()
	var k := size.y / BASE_H
	draw_line(Vector2(SIDE * k, y), Vector2(size.x - SIDE * k, y), Color(edge, 0.45), 1.5)
	var c := Vector2(size.x / 2, y)
	var d := 5.0 * k
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), edge)
