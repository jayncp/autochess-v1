class_name DragLayer
extends ZoneLayer
## 拖动层：拖着一张卡时盖在页面上，由 BoardDrag 打开、关掉（样稿 design-workspace/mockups/shop/drag_*.png）。
## - 这次能放的区域（zones，写法见 ZoneLayer）：指针在哪个上面，哪个实线发光、字变大；区域以外压暗。
## - 大图：这张牌的完整卡（BIG_SCALE：PC 比快看大一点，手机屏幕小再大一些），放在 band 那一排（这次不能投放的一排）离指针远的一侧、贴着屏幕那一边
##   （band 在上半边就顶着它的上沿，在下半边就贴着它的下沿），比这一排高的部分伸到旁边一排；下沿压一条"当前卡牌"。
##   指针总在另一半边，大图不挡指针所在的区域；一排的区域（手牌、选卡区）和大图重叠时让开大图。
## - 跟手的小卡：手机在手指上方 FINGER_GAP（手指从下面伸过来，挡不住上面），PC 在光标处；不出安全区。
## 从商店拖的牌：follow_price 不为 0 时跟手的小卡左上角带着价格金币（压住星级）。
## 要停够才算的区域（ZoneLayer.delayed；BoardDrag 管停顿）：
## - 插入：能插入的缝画一条亮线（style gap）；滑开的那一条（opened）最亮，判定的范围换成 open
##  （缝隙区加上让出来的那一格，先找它），那一排卡位上的动作名不写。
## - 手牌里的目标（dwell，拖效果牌时）：停够之前发光的是它下面的区域（手牌那一排）；停够了（opened）它才亮。
## 亮着的区域带 caption 时（拖效果牌：场上的目标指上去就是，手牌里的停够了），屏幕上方居中一行写出来（"对 X 使用 Y"，
## 位置同点选目标时的提示：TargetLayer.hint_center_y）：几段 [字, 哪一种]，"对""使用"小一号的黑体、淡色，目标的名字金色，
## 效果牌的名字青色（CAPTION_LOOK），深色的底、金边发光。
## under 是指针下的区域（BoardDrag 按它等停够），hot 是现在亮着的、松手算的那一个。
## 盖住整个界面、接收点击（拖动时页面上的按钮不响应）。

## 跟手的小卡：缩放（PC、手机）、手机上离手指的距离、倾斜
const FOLLOW_SCALE := {false: 0.42, true: 0.46}
const FINGER_GAP := 20.0
const TILT := -5.0
## 大图：缩放（PC、手机；手机屏幕小，再大一些才看得清卡面）
const BIG_SCALE := {false: 1.25, true: 1.5}
## "当前卡牌"压在大图下沿：往下伸出这么多
const CAPTION_BELOW := 16.0
## 上方那一句"对 X 使用 Y"每一种字的 [字体, 字号, 颜色]，段和段之间的空
const CAPTION_LOOK := {"plain": [UiStyle.SANS_MEDIUM, 26, Color(1, 0.94, 0.84, 0.72)], "target": [UiStyle.SERIF_HEAVY, 38, Color("ffd98a")],
	"item": [UiStyle.SERIF_HEAVY, 38, Color("8ee6ee")]}
const CAPTION_GAP := 14.0
const MARGIN := 6.0

## 从商店拖的牌：价格（0 是不带价格）
var follow_price := 0
## 大图在左边
var big_left := true
var pointer := Vector2.ZERO
## 指针下的区域（dwell 的没停够时也是它；hot 是它下面那个）
var under := {}
## 各区域原来的范围（一排的区域让开大图之前）
var _rects: Array[Rect2] = []
var _band: Rect2
## 大图、"当前卡牌"、跟手的小卡（拖动时才有，在 _build 里建）
var _big: CardFace
var _caption: Control
var _follow: CardFace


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


## 指针移到 p：小卡跟着走，大图在指针的另一侧，指针下的区域发光
func point(p: Vector2) -> void:
	pointer = p
	_place_big(p.x > _bounds.get_center().x)
	var half := _follow.get_size() / 2 + Vector2.ONE * MARGIN
	var center := p - Vector2(0, FINGER_GAP + half.y) if global_var.touch else p
	_follow.position = center.clamp(_bounds.position + half, _bounds.end - half)
	under = zone_at(p)
	_relight()


## 亮着的区域：指针下的；dwell 的没停够时是它下面那个（手牌那一排）
func _relight() -> void:
	var lit := under
	if under.get("dwell", false) and not is_same(under, opened):
		lit = zone_at(pointer, true)
	if lit != hot:
		hot = lit
		_marks.queue_redraw()
		_caption.queue_redraw()


## 现在写在屏幕上方的那一句（亮着的区域的 caption，几段 [字, 哪一种]）；没有是空的
func caption() -> Array:
	return hot.get("caption", [])


## p 所在的区域：停够了的那一块先找（滑开的缝按它插入的范围：缝隙区加上让出来的那一格），别的同 ZoneLayer
func zone_at(p: Vector2, skip_delayed := false) -> Dictionary:
	if not skip_delayed and opened and opened.get("open", opened.rect).has_point(p):
		return opened
	return super.zone_at(p, skip_delayed)


## 停够了：滑开的缝最亮，那一排卡位上的动作名不写；手牌里的目标亮
func open_zone(zone: Dictionary) -> void:
	opened = zone
	for z in zones:
		if z["style"] == "slot" and z.target in zone.get("slots", []):
			z["quiet"] = true
	_relight()
	_marks.queue_redraw()
	_caption.queue_redraw()


## 离开了（牌滑回去了、手牌里的目标不亮了）
func close_zone() -> void:
	opened = {}
	for z in zones:
		z.erase("quiet")
	_relight()
	_marks.queue_redraw()
	_caption.queue_redraw()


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


## 大图下沿的"当前卡牌"；亮着的区域的 caption（屏幕上方居中）
func _draw_caption() -> void:
	if caption():
		_draw_use_on(caption())
	var text := tr("ui.drop.current")
	var font_size := 20
	var width := UiStyle.SERIF_TITLE.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pill := Vector2(width + 36, font_size * 1.25 + 6)
	var bottom := _big.position.y + _big.get_size().y / 2
	_pill(_caption, Rect2(Vector2(_big.position.x - pill.x / 2, bottom + CAPTION_BELOW - pill.y), pill), text, font_size,
		Color(0.03, 0.04, 0.094, 0.92), Color("ffe7a8"), Color(UiStyle.GOLD, 0.7), false)


## 屏幕上方居中的一句（parts 见 caption）：深色圆角的底、金边、金色的外发光，几段按 CAPTION_LOOK 排成一行、底线对齐
func _draw_use_on(parts: Array) -> void:
	var widths := []
	var total := CAPTION_GAP * (parts.size() - 1)
	for part in parts:
		var look: Array = CAPTION_LOOK[part[1]]
		widths.append(look[0].get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1, look[1]).x)
		total += widths[-1]
	var big: Font = CAPTION_LOOK.target[0]
	var big_size: int = CAPTION_LOOK.target[1]
	var pill := Vector2(total + 72, big_size * 1.25 + 24)
	var center := Vector2(_bounds.get_center().x, TargetLayer.hint_center_y(_bounds))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.04, 0.094, 0.94)
	box.set_corner_radius_all(roundi(pill.y / 2))
	box.border_color = UiStyle.GOLD
	box.set_border_width_all(2)
	box.shadow_color = Color(1, 0.8, 0.45, 0.45)
	box.shadow_size = 18
	_caption.draw_style_box(box, Rect2(center - pill / 2, pill))
	var baseline := center.y + (big.get_ascent(big_size) - big.get_descent(big_size)) / 2
	var x := center.x - total / 2
	for k in parts.size():
		var look: Array = CAPTION_LOOK[parts[k][1]]
		_caption.draw_string(look[0], Vector2(x, baseline), parts[k][0], HORIZONTAL_ALIGNMENT_LEFT, -1, look[1], look[2])
		x += widths[k] + CAPTION_GAP
