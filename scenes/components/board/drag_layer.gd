class_name DragLayer
extends Control
## 拖动层：拖着一张卡时盖在页面上，由 BoardDrag 打开、关掉（样稿 design-workspace/mockups/shop/drag_*.png）。
## - 这次能放的区域（zones）：卡位是金色虚线，动作名写在卡位中间偏下；一排（手牌、选卡区）是银色或红色虚线，动作名在右端；
##   指针在哪个上面，哪个实线发光、字变大。区域以外压暗（drag_dim.gdshader 挖掉区域）。
## - 大图：这张牌的完整卡（BIG_SCALE：PC 比快看大一点，手机屏幕小再大一些），放在 band 那一排（这次不能投放的一排）离指针远的一侧、贴着屏幕那一边
##   （band 在上半边就顶着它的上沿，在下半边就贴着它的下沿），比这一排高的部分伸到旁边一排；下沿压一条"当前卡牌"。
##   指针总在另一半边，大图不挡指针所在的区域；一排的区域（手牌、选卡区）和大图重叠时让开大图。
## - 跟手的小卡：手机在手指上方 FINGER_GAP（手指从下面伸过来，挡不住上面），PC 在光标处；不出安全区。
## 区域是字典：rect（画布坐标）、label（动作名的翻译 key）、target（松手时交给 BoardDrag.drop_card 的东西）、
## empty（空卡位：动作名写在位置号下面，不压住数字）、
## style（slot 卡位、hand 手牌那一排、remove 移除、sell 屏幕右下角的卖出、use / use_off 整屏的"用"（冒险模式的效果牌拖出手牌那一排：
## 平时不画，指针在上面时整屏铺一层淡青、在 label_at 写"松开就打开 / 使用"；不能用时是灰色的"现在不能用"）；
## 空字符串是不画的区域，比如原来的卡位：松在那里是放回原处）。区域按先后找，整屏的"用"排在最后。
## 卖出（商店页面，样稿 mockups/shop/drag_sell_*.png）是右下角的一条红色窄条：rect 是判定范围（安全区里面），
## paint 是底色的范围（手机上铺到屏幕边），price 是卖出得几金币，写在"卖出"下面。
## 从商店拖的牌：follow_price 不为 0 时跟手的小卡左上角带着价格金币（压住星级）。
## 盖住整个界面、接收点击（拖动时页面上的按钮不响应）；图层在盖着的一层（Modal）下面。
## 点选目标（open_pick，冒险模式对着目标用的效果牌，docs/plans/target-items.md 第 6 节；特殊事件的也是）：同样压暗、画出能选的目标（区域），
## 没有跟手的小卡和大图；上面一行提示：这张效果牌的小图（事件是图标）、"选一个目标"，右边一个叉（点了取消，cancelled）。
## 这一行在安全区上沿往下一点，挡住能选的目标时往下挪到不挡的地方。已经选了的牌（熔炼的第一张）是 style chosen 的区域：
## 青色的实线框、不写字（和能选的金色虚线分开）。点哪个目标、取消由 BoardDrag 的子类处理（point、zone_at、on_close）。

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
## 右下角卖出那一条：底色（平时、指针在上面时）、里侧上角的圆角
const SELL := {"fill": Color(0.5, 0.1, 0.09, 0.94), "hot": Color(0.78, 0.16, 0.12, 0.97), "edge": Color(1, 0.55, 0.45, 0.8)}
const SELL_RADIUS := 44.0
const LABEL_SIZE := 26
const HOT_LABEL_SIZE := 34
## 整屏的"用"写的字号
const USE_LABEL_SIZE := 44
## 跟手的小卡：缩放（PC、手机）、手机上离手指的距离、倾斜
const FOLLOW_SCALE := {false: 0.42, true: 0.46}
const FINGER_GAP := 20.0
const TILT := -5.0
## 大图：缩放（PC、手机；手机屏幕小，再大一些才看得清卡面），离屏幕（安全区）边的距离
const BIG_SCALE := {false: 1.25, true: 1.5}
const EDGE := 24.0
## "当前卡牌"压在大图下沿：往下伸出这么多
const CAPTION_BELOW := 16.0
const MARGIN := 6.0
const DIM := Color(0.012, 0.02, 0.055, 0.5)

var zones: Array = []
## 从商店拖的牌：价格（0 是不带价格）
var follow_price := 0
## 指针所在的区域；不在任何区域上是空字典
var hot := {}
## 大图在左边
var big_left := true
var pointer := Vector2.ZERO

## 各区域原来的范围（一排的区域让开大图之前）
var _rects: Array[Rect2] = []
var _band: Rect2
var _bounds: Rect2
var _dim := ColorRect.new()
var _marks := Control.new()
## 大图、"当前卡牌"、跟手的小卡（拖动时才有，在 _build 里建）
var _big: CardFace
var _caption: Control
var _follow: CardFace
## 点选目标的状态：没有跟手的小卡和大图，上面一行提示
var picking := false
## 点选目标时提示里的效果牌小图（_build_pick 里建；事件的是图标）和提示的翻译 key
var _hint_card
var _hint := "ui.pick.target"
## 点选目标时提示右边的叉（点了是 cancelled；BoardDrag 在 _input 里先问 on_close）
var close_button: HitButton
## 提示那一行（小图、字条、叉）的范围
var _hint_row := Rect2()
const HINT_SCALE := 0.26
## 事件的图标多大
const HINT_ICON := 96.0
## 提示那一行：小图和字条、字条和叉之间的空，往下挪时一步多少
const HINT_GAP := 20.0
const HINT_STEP := 8.0

## 点选目标时点了提示右边的叉
signal cancelled


## 打开拖动层：card_id、equip_id、tags（加成的标签）是拖着的牌；zones 见上；band 是放大图的那一排；bounds 是安全区（跟手的小卡、大图不出去）
static func open(parent: Node, card_id: String, equip_id: String, zones_: Array, band: Rect2, bounds: Rect2, price := 0, tags := {}) -> DragLayer:
	var layer := DragLayer.new()
	layer.zones = zones_
	layer.follow_price = price
	for zone in zones_:
		layer._rects.append(zone.rect)
	layer._band = band
	layer._bounds = bounds
	layer._build(card_id, equip_id, tags)
	parent.add_child(layer)
	return layer


## 打开点选目标的一层：item_id 是在用的效果牌（提示里的小图；特殊事件的 id 是事件的图标），zones 是能选的目标（区域的 target 是目标的位置），
## hint 是提示的翻译 key
static func open_pick(parent: Node, item_id: String, zones_: Array, bounds: Rect2, hint := "ui.pick.target") -> DragLayer:
	var layer := DragLayer.new()
	layer.picking = true
	layer._hint = hint
	layer.zones = zones_
	for zone in zones_:
		layer._rects.append(zone.rect)
	layer._bounds = bounds
	layer._build_pick(item_id)
	parent.add_child(layer)
	return layer


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_as_relative = false
	z_index = Z


func _build(card_id: String, equip_id: String, tags: Dictionary) -> void:
	_big = CardFace.new()
	_caption = Control.new()
	_follow = CardFace.new()
	_add_dim_and_marks()
	_caption.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_caption.mouse_filter = MOUSE_FILTER_IGNORE
	_big.show_cards(card_id, equip_id, tags)
	_big.shadow = true
	_big.display_scale = minf(BIG_SCALE[global_var.touch], (_bounds.size.y - 2 * EDGE) / BoardLayout.card_height(1, false))
	add_child(_big)
	_caption.draw.connect(_draw_caption)
	add_child(_caption)
	_follow.show_cards(card_id, equip_id, tags)
	_follow.display_scale = FOLLOW_SCALE[global_var.touch]
	_follow.rotation_degrees = TILT
	_follow.glow = true
	add_child(_follow)
	if follow_price:
		_follow.hide_stars = true
		var coin := Node2D.new()
		coin.draw.connect(func():
			var half := _follow.get_size() / 2
			var r := half.x * 0.22
			Coin.draw_price(coin, -half + Vector2.ONE * (6 * _follow.display_scale + r), r, follow_price))
		_follow.add_child(coin)
	resized.connect(_update_dim)
	_place_big(true)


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


## 点选目标的一层：压暗、区域、上面一行提示（效果牌的小图和"选一个目标"）
func _build_pick(item_id: String) -> void:
	_add_dim_and_marks()
	_marks.draw.connect(_draw_pick_hint)
	if EventDB.has(item_id):
		var icon := TextureRect.new()
		icon.texture = EventCard.icon(item_id)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.size = Vector2.ONE * HINT_ICON
		icon.pivot_offset = icon.size / 2
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		_hint_card = icon
	else:
		var card := CardFace.new()
		card.show_cards(item_id, "")
		card.display_scale = HINT_SCALE
		_hint_card = card
	add_child(_hint_card)
	close_button = HitButton.make(Dialog.CLOSE_ICON, Dialog.CLOSE_SIZE)
	close_button.name = "CancelPick"
	close_button.size = Vector2.ONE * Dialog.CLOSE_SIZE
	close_button.pressed.connect(func(): cancelled.emit())
	add_child(close_button)
	resized.connect(_update_dim)
	resized.connect(_place_hint)
	_place_hint()
	_update_dim()


## 提示的那一行（小图、字条、叉）：水平居中，安全区上沿往下一点；挡住能选的目标（叉算上手机上的点击范围）时一步步往下挪，
## 挪到底也不行就放回上面。小图在字条的左边（卡牌节点的位置是中心，事件的图标是左上角），叉在右边
func _place_hint() -> void:
	var card := _hint_size()
	var pill := _pill_size()
	var close := Dialog.CLOSE_SIZE
	var width := card.x + HINT_GAP + pill.x + HINT_GAP + close
	var height := maxf(card.y, maxf(pill.y, close))
	var left := _bounds.get_center().x - width / 2
	var first := _bounds.position.y + EDGE
	var top := first
	while _hint_blocks(Rect2(left, top, width, height)) and top + height + HINT_STEP <= _bounds.end.y:
		top += HINT_STEP
	if _hint_blocks(Rect2(left, top, width, height)):
		top = first
	_hint_row = Rect2(left, top, width, height)
	var center := Vector2(left + card.x / 2, top + height / 2)
	_hint_card.position = center if _hint_card is CardFace else center - card / 2
	close_button.position = Vector2(_hint_row.end.x - close, top + (height - close) / 2)
	_marks.queue_redraw()


## 提示那一行放在 row 时挡不挡能选的目标（叉的点击范围算进去）
func _hint_blocks(row: Rect2) -> bool:
	var pad := close_button.hit_pad if close_button else Vector2.ZERO
	var hit := Rect2(Vector2(row.end.x - Dialog.CLOSE_SIZE, row.get_center().y - Dialog.CLOSE_SIZE / 2) - pad, Vector2.ONE * Dialog.CLOSE_SIZE + pad * 2)
	return zones.any(func(zone): return zone.rect.intersects(row) or zone.rect.intersects(hit))


## p 在不在提示的叉上（手机上算扩大的点击范围）
func on_close(p: Vector2) -> bool:
	return close_button != null and close_button._has_point(p - close_button.position)


## 提示的字条的大小
func _pill_size() -> Vector2:
	var width := UiStyle.SERIF_TITLE.get_string_size(tr(_hint), HORIZONTAL_ALIGNMENT_LEFT, -1, HOT_LABEL_SIZE).x
	return Vector2(width + 60, HOT_LABEL_SIZE * 1.25 + 20)


## 提示里小图的大小
func _hint_size() -> Vector2:
	return _hint_card.get_size() if _hint_card is CardFace else _hint_card.size


func _draw_pick_hint() -> void:
	var pill := _pill_size()
	var at := Vector2(_hint_row.position.x + _hint_size().x + HINT_GAP, _hint_row.get_center().y - pill.y / 2)
	_pill(_marks, Rect2(at, pill), tr(_hint), HOT_LABEL_SIZE, Color(0.03, 0.04, 0.094, 0.92), Color("ffe7a8"), Color(UiStyle.GOLD, 0.7), false)


## 指针移到 p：小卡跟着走，大图在指针的另一侧，指针下的区域发光（点选目标时只有区域发光）
func point(p: Vector2) -> void:
	pointer = p
	if picking:
		var target := zone_at(p)
		if target != hot:
			hot = target
			_marks.queue_redraw()
		return
	_place_big(p.x > _bounds.get_center().x)
	var half := _follow.get_size() / 2 + Vector2.ONE * MARGIN
	var center := p - Vector2(0, FINGER_GAP + half.y) if global_var.touch else p
	_follow.position = center.clamp(_bounds.position + half, _bounds.end - half)
	var zone := zone_at(p)
	if zone != hot:
		hot = zone
		_marks.queue_redraw()


## p 所在的区域（先找卡位）；不在任何区域上是空字典
func zone_at(p: Vector2) -> Dictionary:
	for zone in zones:
		if zone.rect.has_point(p):
			return zone
	return {}


## 跟手的小卡的中心（松手时卡牌从这里飞到落点）
func follow_position() -> Vector2:
	return _follow.position


## 大图放在左边或右边；一排的区域让开它
func _place_big(left: bool) -> void:
	big_left = left
	var half := _big.get_size() / 2
	var x := _bounds.position.x + EDGE + half.x if left else _bounds.end.x - EDGE - half.x
	var y := _band.position.y + half.y if _band.get_center().y < _bounds.get_center().y else _band.end.y - CAPTION_BELOW - half.y
	_big.position = Vector2(x, clampf(y, _bounds.position.y + MARGIN + half.y, _bounds.end.y - CAPTION_BELOW - MARGIN - half.y))
	var big := Rect2(_big.position - half, half * 2).grow(MARGIN * 2)
	# 只有一排的区域（手牌、选卡区）让开大图；卡位、角上的卖出、不画的区域不动（大图总在指针的另一侧，挡住它们时指针也不在那里）。
	# 让开后宽度不小于 0（大图整个盖住它时就是空的）
	for i in zones.size():
		var rect := _rects[i]
		if not zones[i]["style"] in ["hand", "remove"] or not rect.intersects(big):
			zones[i]["rect"] = rect
		elif left:
			var start := minf(big.end.x, rect.end.x)
			zones[i]["rect"] = Rect2(start, rect.position.y, rect.end.x - start, rect.size.y)
		else:
			zones[i]["rect"] = Rect2(rect.position.x, rect.position.y, maxf(0, big.position.x - rect.position.x), rect.size.y)
	_update_dim()
	_marks.queue_redraw()
	_caption.queue_redraw()


## 压暗的一层挖掉画出来的区域
func _update_dim() -> void:
	var holes := PackedVector4Array()
	for zone in zones:
		if not zone["style"] in ["", "use", "use_off"] and holes.size() < MAX_HOLES:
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
		var style: Dictionary = STYLES[zone["style"]]
		var on: bool = zone == hot
		var rect: Rect2 = zone.rect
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
			dashed_rect(_marks, rect.grow(-1.5), style.line, 3.0 if zone["style"] == "slot" else 2.5, RADIUS)
		var text := tr(zone.label)
		if text == "":
			continue
		var font_size := HOT_LABEL_SIZE if on else LABEL_SIZE
		var pad := Vector2(26, 8) if on else Vector2(18, 6)
		var width := UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		# 卡位窄时字缩小，动作名不出卡位
		var room := rect.size.x - 16 - pad.x * 2
		if width > room:
			font_size = maxi(14, floori(font_size * room / width))
			width = UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pill := Vector2(width + pad.x * 2, font_size * 1.25 + pad.y * 2)
		var center := Vector2(rect.end.x - 26 - pill.x / 2, rect.get_center().y)
		if zone["style"] == "slot":
			# 卡位中间偏下（盖住技能那几行，不挡卡图和卡名）；空卡位写在位置号下面，不压住数字
			var y := rect.position.y + rect.size.y * 0.62
			if zone.get("empty", false):
				y = maxf(y, rect.get_center().y + rect.size.x * CardSlot.NUMBER_SIZE / 2 + 10 + pill.y / 2)
			center = Vector2(rect.get_center().x, minf(y, rect.end.y - 8 - pill.y / 2))
		_pill(_marks, Rect2(center - pill / 2, pill), text, font_size,
			style.hot if on else Color(0.03, 0.04, 0.094, 0.88), style.hot_text if on else style.text, Color.BLACK if on else style.edge, on)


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


## 大图下沿的"当前卡牌"
func _draw_caption() -> void:
	var text := tr("ui.drop.current")
	var font_size := 20
	var width := UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pill := Vector2(width + 36, font_size * 1.25 + 6)
	var bottom := _big.position.y + _big.get_size().y / 2
	_pill(_caption, Rect2(Vector2(_big.position.x - pill.x / 2, bottom + CAPTION_BELOW - pill.y), pill), text, font_size,
		Color(0.03, 0.04, 0.094, 0.92), Color("ffe7a8"), Color(UiStyle.GOLD, 0.7), false)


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


## 虚线圆角框：四条边画虚线，四个角画实线圆弧（卡位也用）
static func dashed_rect(canvas: CanvasItem, rect: Rect2, color: Color, width: float, radius: float) -> void:
	var r := radius
	var a := rect.position
	var b := rect.end
	for edge in [[Vector2(a.x + r, a.y), Vector2(b.x - r, a.y)], [Vector2(b.x, a.y + r), Vector2(b.x, b.y - r)],
			[Vector2(b.x - r, b.y), Vector2(a.x + r, b.y)], [Vector2(a.x, b.y - r), Vector2(a.x, a.y + r)]]:
		canvas.draw_dashed_line(edge[0], edge[1], color, width, 7.0)
	for corner in [[Vector2(a.x + r, a.y + r), PI], [Vector2(b.x - r, a.y + r), -PI / 2], [Vector2(b.x - r, b.y - r), 0.0], [Vector2(a.x + r, b.y - r), PI / 2]]:
		canvas.draw_arc(corner[0], r, corner[1], corner[1] + PI / 2, 8, color, width, true)
