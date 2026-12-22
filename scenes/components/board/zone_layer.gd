class_name ZoneLayer
extends Control
## 盖在页面上、画出几块区域的一层：拖动层 DragLayer、点选目标的一层 TargetLayer 共用。区域以外压暗（drag_dim.gdshader 挖掉区域），
## 指针在哪个区域上，哪个实线发光、字变大（hot）。盖住整个界面、接收点击；图层在盖着的一层（Modal）下面。
## 区域是字典：rect（画布坐标）、label（动作名的翻译 key）、target（松手、点了时交给 BoardDrag 的子类的东西）、
## empty（空卡位：动作名写在位置号下面，不压住数字）、
## style（slot 卡位，金色虚线、动作名写在卡位中间偏下；hand 手牌那一排、remove 移除，银色或红色虚线、动作名在右端；
## sell 屏幕右下角的卖出；use / use_off 整屏的"用"（冒险模式的效果牌拖出手牌那一排：平时不画，指针在上面时整屏铺一层淡青、
## 在 label_at 写"松开就打开 / 使用"；不能用时是灰色的"现在不能用"）；chosen 已经选了的牌（点选目标时熔炼的第一张：青色的实线框、
## 不写字，和能选的金色虚线分开）；gap 两张牌中间能插入的缝（拖动层：line 那一条画一条竖的亮线，不写字；rect 是缝隙区，
## 判定用、不画）；空字符串是不画的区域，比如原来的卡位：松在那里是放回原处）。区域按先后找，整屏的"用"排在最后。
## quiet 为真的区域不写动作名（插入时牌滑开了，这一排卡位上的"替换"之类的已经不对了）。
## box：框和动作名画在这一块（角色身上的装备那一小块；框往外放 BOX_GROW，不和卡上装备框自己的边重在一起），
## 判定、压暗挖空还是 rect（整格、整张）；动作名写在它的正下方（不挡装备）。
## dwell 为真的区域要停够才算（拖动层：拖效果牌到手牌里的目标上，同能插入的缝，delayed）：停够之前判定、发光按它下面的区域
## （手牌那一排），停够了才是它（DragLayer.opened），这时屏幕上方写它的 caption（已经翻译好的一句）。
## 卖出（商店页面，样稿 mockups/shop/drag_sell_*.png）是右下角的一条红色窄条：rect 是写字的范围（安全区里面），
## paint 是底色和判定的范围（手机上铺到屏幕边：画出来的地方松手都算），price 是卖出得几金币，写在"卖出"下面。

const Z := 1400
const DIM_SHADER := preload("res://scenes/components/board/drag_dim.gdshader")
const MAX_HOLES := 32
const RADIUS := 12.0
## 区域的颜色：虚线、发光、动作名的字和底；hot 是指针在上面时动作名的底和字
const STYLES := {
	"slot": {"line": Color(UiStyle.GOLD, 0.8), "glow": Color(1, 0.8, 0.45), "fill": Color(UiStyle.GOLD, 0.06),
		"text": Color("ffe7a8"), "edge": Color(UiStyle.GOLD, 0.7), "hot": Color("f2c86a"), "hot_text": Color("2a1800")},
	"hand": {"line": Color(0.784, 0.863, 1, 0.5), "glow": Color(0.7, 0.82, 1), "fill": Color(0.784, 0.863, 1, 0.04),
		"text": Color("dbe8ff"), "edge": Color(0.784, 0.863, 1, 0.55), "hot": Color("c4d6f6"), "hot_text": Color("0d1830")},
	"remove": {"line": Color(1, 0.52, 0.44, 0.8), "glow": Color(1, 0.4, 0.3), "fill": Color(1, 0.4, 0.3, 0.06),
		"text": Color("ffd2c8"), "edge": Color(1, 0.52, 0.44, 0.7), "hot": Color("f08a6e"), "hot_text": Color("2a0800")},
	"use": {"fill": Color(0.45, 0.95, 1, 0.2), "edge": Color(0.6, 1, 1, 0.8), "hot": Color("8ee6ee"), "hot_text": Color("06262a")},
	"use_off": {"fill": Color(0.62, 0.64, 0.7, 0.12), "edge": Color(0.75, 0.77, 0.82, 0.6), "hot": Color(0.17, 0.18, 0.22, 0.94), "hot_text": Color("b9bdc8")},
}
## 已经选了的牌（点选目标时）：青色的实线框
const CHOSEN := Color("4fd1c5")
## 能插入的缝的亮线：平时淡、指针在缝隙区里亮、牌滑开之后最亮（颜色、粗细）；线的高是卡位的多少
const GAP_LINE := {"idle": [Color(1, 0.87, 0.6, 0.4), 4.0], "hot": [Color("ffe7a8"), 6.0], "open": [Color("fff4d6"), 8.0]}
const GAP_LINE_HEIGHT := 0.86
## 右下角卖出那一条：底色（平时、指针在上面时）、里侧上角的圆角
const SELL := {"fill": Color(0.5, 0.1, 0.09, 0.94), "hot": Color(0.78, 0.16, 0.12, 0.97), "edge": Color(1, 0.55, 0.45, 0.8)}
const SELL_RADIUS := 44.0
const LABEL_SIZE := 26
const HOT_LABEL_SIZE := 34
## 画在装备那一小块上的框往外放多少
const BOX_GROW := 5.0
## 整屏的"用"写的字号
const USE_LABEL_SIZE := 44
## 大图、点选目标的提示离安全区的边多远
const EDGE := 24.0
## 区域以外压暗的颜色
const DIM := Color(0.012, 0.02, 0.055, 0.5)

var zones: Array = []
## 指针所在的区域；不在任何区域上是空字典
var hot := {}
## 牌滑开了的那条缝（拖动层设，style gap 的区域）；没有是空字典
var opened := {}
## 安全区（跟手的小卡、大图、提示不出去）
var _bounds: Rect2
var _dim := ColorRect.new()
var _marks := Control.new()


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_as_relative = false
	z_index = Z


## 压暗的一层（区域那里挖空）和画区域的一层，拖动、点选目标都有
func _add_dim_and_marks() -> void:
	_dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_dim.mouse_filter = MOUSE_FILTER_IGNORE
	_dim.material = ShaderMaterial.new()
	_dim.material.shader = DIM_SHADER
	_dim.material.set_shader_parameter("color", DIM)
	_dim.material.set_shader_parameter("radius", RADIUS)
	add_child(_dim)
	_marks.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_marks.mouse_filter = MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_zones)
	add_child(_marks)


## 要停够才算的区域：能插入的缝、dwell 的（拖效果牌到手牌里的目标上）
static func delayed(zone: Dictionary) -> bool:
	return zone.get("style", "") == "gap" or zone.get("dwell", false)


## p 所在的区域（按先后找；有底色范围 paint 的按它判定）；skip_delayed 为真时不算要停够才算的区域（delayed）。不在任何区域上是空字典
func zone_at(p: Vector2, skip_delayed := false) -> Dictionary:
	for zone in zones:
		if skip_delayed and delayed(zone):
			continue
		if zone.get("paint", zone.rect).has_point(p):
			return zone
	return {}


## 压暗的一层挖掉画出来的区域
func _update_dim() -> void:
	var holes := PackedVector4Array()
	# dwell 的（手牌里的目标）在手牌那一排里面，那一排已经挖空了，不占个数
	for zone in zones:
		if not zone["style"] in ["", "use", "use_off", "gap"] and not zone.get("dwell", false) and holes.size() < MAX_HOLES:
			var rect: Rect2 = zone.get("paint", zone.rect)
			holes.append(Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	_dim.material.set_shader_parameter("size", size)
	_dim.material.set_shader_parameter("holes", holes)
	_dim.material.set_shader_parameter("count", holes.size())


func _draw_zones() -> void:
	if hot.get("style", "") in ["use", "use_off"]:
		_draw_use(hot)
	# 倒着画：先找的（叠在上面的手牌、角色身上的装备那一小块）画在上面
	for k in range(zones.size() - 1, -1, -1):
		var zone: Dictionary = zones[k]
		if zone["style"] in ["", "use", "use_off"]:
			continue
		if zone["style"] == "sell":
			_draw_sell(zone, zone == hot)
			continue
		if zone["style"] == "chosen":
			_draw_chosen(zone.rect, zone == hot)
			continue
		if zone["style"] == "gap":
			_draw_gap(zone.line, "open" if is_same(zone, opened) else "hot" if zone == hot else "idle")
			continue
		var style: Dictionary = STYLES[zone["style"]]
		var on: bool = zone == hot
		var rect: Rect2 = zone.box.grow(BOX_GROW) if zone.has("box") else zone.rect
		# 外发光只在框外（draw_center 为假时 StyleBoxFlat 不在框里面画阴影），再画底色
		var glow := StyleBoxFlat.new()
		glow.draw_center = false
		glow.set_corner_radius_all(roundi(RADIUS))
		glow.shadow_color = Color(style.glow, 0.6 if on else 0.3)
		glow.shadow_size = 40 if on else 18
		_marks.draw_style_box(glow, rect)
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(roundi(RADIUS))
		box.bg_color = Color(style.fill, style.fill.a * (2.6 if on else 1.0))
		if on:
			box.border_color = style.line.lightened(0.5)
			box.set_border_width_all(4)
		_marks.draw_style_box(box, rect)
		if on:
			var outer := StyleBoxFlat.new()
			outer.draw_center = false
			outer.set_corner_radius_all(roundi(RADIUS + 3))
			outer.border_color = Color(style.line, 1)
			outer.set_border_width_all(3)
			_marks.draw_style_box(outer, rect.grow(3))
		else:
			UiDraw.dashed_rect(_marks, rect.grow(-1.5), style.line, 3.0 if zone["style"] == "slot" else 2.5, RADIUS)
		var text := tr(zone.label)
		if text == "" or zone.get("quiet", false):
			continue
		var font_size := HOT_LABEL_SIZE if on else LABEL_SIZE
		var pad := Vector2(26, 8) if on else Vector2(18, 6)
		var width := UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		# 卡位窄时字缩小，动作名不出卡位（画在装备那一小块的，不出整格、整张）
		var room: float = zone.rect.size.x - 16 - pad.x * 2
		if width > room:
			font_size = maxi(14, floori(font_size * room / width))
			width = UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pill := Vector2(width + pad.x * 2, font_size * 1.25 + pad.y * 2)
		var center := Vector2(rect.end.x - 26 - pill.x / 2, rect.get_center().y)
		if zone.has("box"):
			# 装备那一小块的正下方、对着它的中间，不出整格、整张
			var half := pill / 2
			center = Vector2(clampf(rect.get_center().x, zone.rect.position.x + 4 + half.x, zone.rect.end.x - 4 - half.x),
				minf(rect.end.y + 4 + half.y, zone.rect.end.y - 4 - half.y))
		elif zone["style"] == "slot":
			# 卡位中间偏下（盖住技能那几行，不挡卡图和卡名）；空卡位写在位置号下面，不压住数字
			var y := rect.position.y + rect.size.y * 0.62
			if zone.get("empty", false):
				y = maxf(y, rect.get_center().y + rect.size.x * CardSlot.NUMBER_SIZE / 2 + 10 + pill.y / 2)
			center = Vector2(rect.get_center().x, minf(y, rect.end.y - 8 - pill.y / 2))
		_pill(_marks, Rect2(center - pill / 2, pill), text, font_size,
			style.hot if on else Color(0.03, 0.04, 0.094, 0.88), style.hot_text if on else style.text, Color.BLACK if on else style.edge, on)


## 能插入的缝：一条竖的亮线（圆头），在 line 的正中；state 是 idle、hot、open（亮的带外发光）
func _draw_gap(line: Rect2, state: String) -> void:
	var look: Array = GAP_LINE[state]
	var width: float = look[1]
	var height := line.size.y * GAP_LINE_HEIGHT
	var bar := Rect2(line.get_center() - Vector2(width, height) / 2, Vector2(width, height))
	var box := StyleBoxFlat.new()
	box.bg_color = look[0]
	box.set_corner_radius_all(ceili(width / 2))
	if state != "idle":
		box.shadow_color = Color(1, 0.8, 0.45, 0.75 if state == "open" else 0.5)
		box.shadow_size = 22 if state == "open" else 14
	_marks.draw_style_box(box, bar)


## 已经选了的牌：青色的实线框和外发光，不写字；指针在上面时更亮
func _draw_chosen(rect: Rect2, on: bool) -> void:
	var glow := StyleBoxFlat.new()
	glow.draw_center = false
	glow.set_corner_radius_all(roundi(RADIUS))
	glow.shadow_color = Color(CHOSEN, 0.7 if on else 0.45)
	glow.shadow_size = 34 if on else 22
	_marks.draw_style_box(glow, rect)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(roundi(RADIUS))
	box.bg_color = Color(CHOSEN, 0.14 if on else 0.08)
	box.border_color = CHOSEN.lightened(0.3) if on else CHOSEN
	box.set_border_width_all(5)
	_marks.draw_style_box(box, rect.grow(2))


## 右下角卖出那一条：红色底（里侧上角大圆角），"卖出"，下面金币和得几
func _draw_sell(zone: Dictionary, on: bool) -> void:
	var paint: Rect2 = zone.get("paint", zone.rect)
	var rect: Rect2 = zone.rect
	var box := StyleBoxFlat.new()
	box.bg_color = SELL.hot if on else SELL.fill
	box.corner_radius_top_left = roundi(SELL_RADIUS)
	box.border_color = SELL.edge
	box.border_width_left = 2
	box.border_width_top = 2
	box.shadow_color = Color(1, 0.3, 0.2, 0.55 if on else 0.25)
	box.shadow_size = 36 if on else 16
	_marks.draw_style_box(box, paint)
	var text := tr(zone.label)
	var font_size := 46 if on else 40
	# 写在这一条的下半段（跟手的小卡多半在上半段）
	var center := Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.66)
	var width := UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := center.y + (UiStyle.SERIF_TITLE.get_ascent(font_size) - UiStyle.SERIF_TITLE.get_descent(font_size)) / 2
	_marks.draw_string_outline(UiStyle.SERIF_TITLE, Vector2(center.x - width / 2, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0.2, 0, 0, 0.8))
	_marks.draw_string(UiStyle.SERIF_TITLE, Vector2(center.x - width / 2, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
	var price := "+%d" % zone.get("price", 0)
	var r := 18.0
	var price_w := Coin.amount_width(r, price, 40)
	Coin.draw_amount(_marks, Vector2(center.x - price_w / 2, center.y + font_size * 1.3), r, price, 40, Color("fff3d0"))


## 整屏的"用"：铺一层淡青（不能用时是灰的），label_at 处写"松开就打开 / 使用"（"现在不能用"）
func _draw_use(zone: Dictionary) -> void:
	var on: bool = zone["style"] == "use"
	var style: Dictionary = STYLES[zone["style"]]
	_marks.draw_rect(Rect2(Vector2.ZERO, size), style.fill)
	var text := tr(zone.label)
	var width := UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, USE_LABEL_SIZE).x
	var pill := Vector2(width + 80, USE_LABEL_SIZE * 1.25 + 24)
	var center: Vector2 = zone.get("label_at", size / 2)
	_pill(_marks, Rect2(center - pill / 2, pill), text, USE_LABEL_SIZE, style.hot, style.hot_text, Color.BLACK if on else style.edge, on)


## 圆角的字条：底色、字、边（发光的字条边是黑色描边加外发光）
func _pill(canvas: CanvasItem, rect: Rect2, text: String, font_size: int, fill: Color, text_color: Color, edge: Color, glow: bool) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(roundi(rect.size.y / 2))
	box.border_color = edge
	box.set_border_width_all(2 if glow else 1)
	box.shadow_color = Color(fill, 0.8) if glow else Color(0, 0, 0, 0.6)
	box.shadow_size = 18 if glow else 8
	box.shadow_offset = Vector2.ZERO if glow else Vector2(0, 4)
	canvas.draw_style_box(box, rect)
	var baseline := rect.get_center().y + (UiStyle.SERIF_TITLE.get_ascent(font_size) - UiStyle.SERIF_TITLE.get_descent(font_size)) / 2
	canvas.draw_string(UiStyle.SERIF_TITLE, Vector2(rect.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, text_color)
