class_name TalentCard
extends Button
## 天赋卡（docs/plans/talent-popup.md 4.1，画法照样稿 mockups/adventure/talent_*.png）：竖的牌（宽是高的 ASPECT），上面八角徽章
## （TalentBadge），下面留一行给以后的名字（现在空着），一道分隔线，再下面说明（TalentDB.desc，数按数据填好）。
## 外框是品质的材质（素材 assets/ui/talents/card_<品质>.png，按九宫格拉伸）；背面（talent 为空）是同一品质的框、菱格纹和
## 八角的封印（back_<品质>.png），封印里写问号。
## 大小由用的地方给（选天赋的弹窗 TalentLayer 里高约屏幕的一半），徽章、字都按高度缩放（高 BASE_H 时是下面的数）。
## 说明放不下时字号往小缩（最小 MIN_FONT），fits()、lines() 告诉原来的字号放不放得下、折成几行（cli/talent_fit.gd）。
## 整张是按钮（选天赋时点一下就是选它）；背面不接收点击。glow 是刚翻开时的一圈白光（0–1）。

## 宽是高的几倍（素材按这个比例画，414×460）
const ASPECT := 0.9
## 高 460 时的尺寸：上面留的空（边框 5 + 23）、徽章、以后的名字占的一行（徽章和分隔线之间，现在空着）、分隔线上下的空、
## 左右留的空（边框 5 + 25）、下面留的空
const BASE_H := 460.0
const TOP := 28.0
const ICON := 100.0
const NAME := 44.0
const RULE_GAP := 12.0
const SIDE := 30.0
const BOTTOM := 26.0
## 说明的字号（高 460 时）、放不下时最小缩到几、行高是字号的几倍
const FONT := 26
const MIN_FONT := 20
const LINE := 1.38
## 素材的九宫格：四个角不拉伸的大小（圆角 16 + 边框 5，取整）
const MARGIN := 24
const RADIUS := 16.0
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")
## 悬停时外面一圈光的颜色（按品质）
const HOVER := {1: Color(0.86, 0.92, 1, 0.5), 2: Color(1, 0.82, 0.4, 0.55), 3: Color(0.82, 0.6, 1, 0.6)}

## 天赋的 id；空的是背面
var talent := ""
var quality := 1
## 刚翻开时的白光（0–1）
var glow := 0.0:
	set(value):
		glow = value
		queue_redraw()

var _desc := Label.new()
var _fits := true
var _lines := 0

static var _frames := {}


## 正面：这条天赋（品质按它自己的）
static func make(id: String) -> TalentCard:
	var card := TalentCard.new()
	card.talent = id
	card.quality = int(TalentDB.talent(id).quality)
	card._desc.text = TalentDB.desc(id)
	return card


## 背面：这个品质的
static func back(quality_: int) -> TalentCard:
	var card := TalentCard.new()
	card.quality = quality_
	card.mouse_filter = MOUSE_FILTER_IGNORE
	return card


func _init() -> void:
	theme_type_variation = &"PlainButton"
	focus_mode = FOCUS_NONE
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_desc.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	_desc.mouse_filter = MOUSE_FILTER_IGNORE
	_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.add_theme_font_override("font", SANS_MEDIUM)
	_desc.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	add_child(_desc)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY or what == NOTIFICATION_RESIZED:
		_layout()


## 原来的字号放不放得下说明（放不下时已经缩小了字号）
func fits() -> bool:
	_layout()
	return _fits


## 原来的字号下说明折成几行
func lines() -> int:
	_layout()
	return _lines


## 原来的字号下，分隔线下面那一块最多放几行
func max_lines() -> int:
	var k := size.y / BASE_H
	return floori((size.y - (_rule_y() + RULE_GAP + 1 + BOTTOM) * k + 1) / (roundi(FONT * k) * LINE))


## 说明排在分隔线下面那一块里，上下居中；放不下就一号一号缩小
func _layout() -> void:
	_desc.visible = talent != ""
	if talent == "" or size.y <= 0:
		return
	var k := size.y / BASE_H
	var top := (_rule_y() + RULE_GAP + 1) * k
	var room := size.y - top - BOTTOM * k
	var width := size.x - 2 * SIDE * k
	_desc.position = Vector2(SIDE * k, top)
	# 先只定宽（按这个宽折行），量完再定高：高度不会小于折好的字，先定高会被撑大
	_desc.size = Vector2(width, 0)
	for font in range(FONT, MIN_FONT - 1, -1):
		var font_size := roundi(font * k)
		_desc.add_theme_font_size_override("font_size", font_size)
		_desc.add_theme_constant_override("line_spacing", roundi(font_size * LINE - SANS_MEDIUM.get_height(font_size)))
		var count := _desc.get_line_count()
		if font == FONT:
			_lines = count
		_fits = font == FONT
		if count * font_size * LINE <= room + 1:
			break
	_desc.size = Vector2(width, room)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var k := size.y / BASE_H
	var halo := StyleBoxFlat.new()
	halo.bg_color = Color(0, 0, 0, 0)
	halo.set_corner_radius_all(roundi(RADIUS * k))
	halo.shadow_color = Color(0, 0, 0, 0.6)
	halo.shadow_size = roundi(24 * k)
	halo.shadow_offset = Vector2(0, 10 * k)
	if glow > 0:
		halo.shadow_color = Color(1, 0.96, 0.85, 0.9 * glow)
		halo.shadow_size = roundi(28 * k)
		halo.shadow_offset = Vector2.ZERO
	elif talent and is_hovered():
		halo.shadow_color = HOVER[quality]
		halo.shadow_size = roundi(22 * k)
		halo.shadow_offset = Vector2.ZERO
	draw_style_box(halo, rect)
	draw_style_box(_frame("card" if talent else "back", quality), rect)
	if talent == "":
		var font_size := roundi(64 * k)
		var width := SERIF_HEAVY.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var baseline := size.y / 2 + (SERIF_HEAVY.get_ascent(font_size) - SERIF_HEAVY.get_descent(font_size)) / 2
		draw_string(SERIF_HEAVY, Vector2((size.x - width) / 2, baseline), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 0.94, 0.82, 0.8))
		return
	var badge := badge_rect()
	TalentBadge.draw(self, talent, badge.get_center(), badge.size.x)
	var y := _rule_y() * k
	var half := size.x * 0.31
	var line := Color(1, 0.9, 0.7, 0.6)
	draw_polyline_colors(PackedVector2Array([Vector2(size.x / 2 - half, y), Vector2(size.x / 2, y), Vector2(size.x / 2 + half, y)]),
		PackedColorArray([Color(line, 0), line, Color(line, 0)]), 1.0, true)
	if glow > 0:
		var white := StyleBoxFlat.new()
		white.bg_color = Color(1, 1, 1, 0.35 * glow)
		white.set_corner_radius_all(roundi(RADIUS * k))
		draw_style_box(white, rect)


## 徽章的范围（本身的坐标）：选中的动画按它飞到牌子上的座
func badge_rect() -> Rect2:
	var k := size.y / BASE_H
	var s := ICON * k
	return Rect2(Vector2(size.x / 2, (TOP + ICON / 2) * k) - Vector2.ONE * s / 2, Vector2.ONE * s)


## 分隔线的高度（高 BASE_H 时）：徽章、名字那一行下面
static func _rule_y() -> float:
	return TOP + ICON + NAME + RULE_GAP


## 外框的九宫格（kind 是 card 或 back）
static func _frame(kind: String, quality_: int) -> StyleBoxTexture:
	var key := "%s_%d" % [kind, quality_]
	if not _frames.has(key):
		var box := StyleBoxTexture.new()
		box.texture = load("res://assets/ui/talents/%s.png" % key)
		box.set_texture_margin_all(MARGIN)
		_frames[key] = box
	return _frames[key]
