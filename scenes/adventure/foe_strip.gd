class_name FoeStrip
extends Control
## 备战页面收起商店后，细栏下面的对方一排（docs/design/ui.md 6.8，样稿 design-workspace/mockups/foe/）。
## 设置"收起商店后显示"（GameSettings.collapsed_view）是"对手"时才有；这一排的位置、高、缩放由页面给（layout），
## 没选、选了对手高度一样，选定的那一下我方的牌不动。
## - 没选：两个对手各一个框，各占一半（只有一个对手时一个框居中，宽度一样）：第一行强弱的牌子、奖励（FoeRow.offer）、
##   最右边"选对手"（直接选定这一个：chose，灰不灰问 AdventureRun.can_pick）；第二行阵容的圆形头像，都按 7 个人放得下的大小画、从左排起，
##   点一下是细看。框里别处不响应点击。
## - 选了：一排紧凑卡（不看设置里的紧凑模式），和我方队列的列对齐；左上角是强弱的牌子和"对方交战位"。点牌细看，悬停快看。
## - 阵容按对手的看法画（FoeRow.seen）。顺序未知另外标明显：没选时框的底是琥珀色的斜纹、奖励后面压一块"顺序未知"的牌子；
##   选了之后整排套琥珀色的虚线框和斜纹底，上边正中压同样的牌子，不写"对方交战位"。
## 不是拖放的目标。数都问 AdventureRun，这里只排。

## 点了第 i 个对手的"选对手"
signal chose(i: int, button: UiButton)

## 紧凑卡的高（缩放 1）；这一排上面比别的排多留的空：选了之后牌子压在这一排的上边，不顶到细栏
const CARD_HEIGHT := 300.0
const TOP_ROOM := 8.0
## 没选时的框：之间的空、圆角、左右的边距、第一行的高、第一行和头像之间、头像之间的空（PC、手机）
const GROUP_GAP := 22.0
const RADIUS := 18.0
const PAD_X := 24.0
const HEAD := {false: 52.0, true: 60.0}
const HEAD_GAP := {false: 20.0, true: 18.0}
const UNIT_GAP := {false: 16.0, true: 20.0}
## 框的上下至少各留多少；头像离框的边距再往里多少（装备的小圆往左伸出来）
const PAD_Y := 22.0
const UNITS_INSET := 10.0
## 头像的外圈比头像大多少（"选对手"的点击范围到这里为止）
const RING := 4.0
const AMBER := Color("ffb84a")
const AMBER_DARK := Color("2a1800")
## 选了之后顺序未知的虚线框比牌多出来多少：左右、上、下（下面是我方的"交战位"）
const BOX := {"x": 12.0, "top": 10.0, "bottom": 4.0}

var run: AdventureRun
var peek: CardPeek
## 细看面板开在哪（页面）
var page: Control
## 没选时每个对手的框：{index, panel, button, units: [头像], tag: "顺序未知"的牌子（没有是 null）}
var groups: Array = []
## 选了之后每张牌的容器（meta "face" 是卡面）
var cards: Array = []
## 选了之后左上角的牌子和字、顺序未知的虚线框和牌子（没有是 null）
var mark: Control
var order_box: Control
var order_tag: Control
var _columns := {}
var _top := 0.0
var _height := 0.0
var _key := ""


## "选对手"：手机上点击范围 110 高，往上伸，下边到头像为止（hit 是按钮自己的坐标；PC 上是按钮本身）
class PickButton extends UiButton:
	var hit := Rect2()

	func _has_point(point: Vector2) -> bool:
		return hit.has_point(point)


func setup(run_: AdventureRun, page_: Control, peek_: CardPeek) -> void:
	run = run_
	page = page_
	peek = peek_
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false


## 摆在哪：columns 是我方队列的列（BoardLayout.columns），top、height 是这一排的上边和高
func layout(columns: Dictionary, top: float, height: float) -> void:
	_columns = columns
	_top = top
	_height = height
	show_run()


## 按这一回合的对手摆：对手、选了哪个、位置都没变时只更新按钮；不显示时不摆
func show_run() -> void:
	if not visible or _columns.is_empty():
		return
	var key := var_to_str([run.player.turn, run.picked, run.foes, _columns.left, _columns.scale, _top, _height])
	if key != _key:
		_key = key
		_rebuild()
	show_buttons()


## "选对手"灰不灰：有东西没选完时灰着（和选对手那一层的"选这个"一样）
func show_buttons() -> void:
	for group in groups:
		group.button.disabled = run.can_pick(group.index) != ""


func _rebuild() -> void:
	if peek:
		peek.cancel()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	groups = []
	cards = []
	mark = null
	order_box = null
	order_tag = null
	if run.picked >= 0:
		_build_cards(run.foes[run.picked])
		return
	var width: float = (_columns.right - _columns.left - GROUP_GAP) / 2
	var count := run.foes.size()
	var x: float = (_columns.left + _columns.right - count * width - (count - 1) * GROUP_GAP) / 2
	for i in count:
		groups.append(_build_group(i, Rect2(x + i * (width + GROUP_GAP), _top, width, _height)))


# ---------- 没选对手 ----------

func _build_group(i: int, rect: Rect2) -> Dictionary:
	var touch: bool = global_var.touch
	var foe: Dictionary = run.foes[i]
	var kind := AdventureRun.foe_kind(foe)
	var style := TierBadge.style_of(kind)
	var shuffled: bool = foe.view == "order"
	var panel := Control.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.position = rect.position
	panel.size = rect.size
	panel.draw.connect(func():
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.06, 0.075, 0.135, 0.9)
		box.set_corner_radius_all(int(RADIUS))
		box.border_color = style.line
		box.set_border_width_all(2)
		box.shadow_color = Color(style.glow, 0.28) if kind != "weak" else Color(0, 0, 0, 0.5)
		box.shadow_size = 14
		var area := Rect2(Vector2.ZERO, panel.size)
		panel.draw_style_box(box, area)
		if shuffled:
			UiDraw.stripes(panel, area.grow(-2), RADIUS - 2, Color(AMBER, 0.13)))
	add_child(panel)

	var head_h: float = HEAD[touch]
	var gap: float = UNIT_GAP[touch]
	var most := RunState.LINEUP_SIZE
	var portrait: float = minf(rect.size.y - head_h - HEAD_GAP[touch] - 2 * PAD_Y, (rect.size.x - 2 * PAD_X - (most - 1) * gap) / most)
	var y: float = (rect.size.y - head_h - HEAD_GAP[touch] - portrait) / 2

	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 16)
	head.add_child(TierBadge.make(kind, 22, false))
	var reward := HBoxContainer.new()
	reward.mouse_filter = MOUSE_FILTER_IGNORE
	reward.add_theme_constant_override("separation", 6)
	for item in FoeRow.offer(run, foe, head_h):
		reward.add_child(item)
	head.add_child(reward)
	var tag: Control = null
	if shuffled:
		tag = _order_tag()
		head.add_child(tag)
	panel.add_child(head)
	head.position = Vector2(PAD_X, y)
	head.size = Vector2(0, head_h)

	var button := PickButton.new()
	button.name = "Choose%d" % i
	button.text = "ui.adventure.pick"
	button.theme_type_variation = &"PrimaryButton"
	button.focus_mode = FOCUS_NONE
	button.custom_minimum_size = Vector2(118, head_h - 4)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(func(): chose.emit(i, button))
	panel.add_child(button)
	button.size = button.get_combined_minimum_size()
	button.position = Vector2(rect.size.x - PAD_X - button.size.x, y + (head_h - button.size.y) / 2)
	var units_y: float = y + head_h + HEAD_GAP[touch]
	button.hit = Rect2(Vector2.ZERO, button.size)
	if touch:
		var hit := button.size.max(Vector2.ONE * HitButton.HIT)
		var below := minf((button.size.y + hit.y) / 2, units_y - RING - button.position.y)
		button.hit = Rect2((button.size.x - hit.x) / 2, below - hit.y, hit.x, hit.y)

	var units := []
	for unit in FoeRow.seen(foe):
		var item := UnitPortrait.unit(unit, portrait, page)
		item.position = Vector2(PAD_X + UNITS_INSET + units.size() * (portrait + gap), units_y)
		item.size = Vector2.ONE * portrait
		panel.add_child(item)
		units.append(item)
	return {"index": i, "panel": panel, "button": button, "units": units, "tag": tag}


# ---------- 选了对手 ----------

func _build_cards(foe: Dictionary) -> void:
	var lineup := FoeRow.seen(foe)
	var shuffled: bool = foe.view == "order"
	var row := Rect2(_columns.left, _top, _columns.x.call(lineup.size() - 1) + _columns.width - _columns.left, _height)
	if shuffled:
		order_box = Control.new()
		order_box.mouse_filter = MOUSE_FILTER_IGNORE
		var area := row.grow_individual(BOX.x, BOX.top, BOX.x, BOX.bottom)
		order_box.position = area.position
		order_box.size = area.size
		order_box.draw.connect(func():
			var inside := Rect2(Vector2.ZERO, order_box.size)
			UiDraw.stripes(order_box, inside, 16, Color(AMBER, 0.16))
			UiDraw.dashed_rect(order_box, inside, AMBER, 3, 16))
		add_child(order_box)
	for k in lineup.size():
		var holder := PickLayer.foe_card(lineup[k], peek, page)
		add_child(holder)
		var face: CardFace = holder.get_meta("face")
		face.compact = true
		face.display_scale = _columns.scale
		holder.position = Vector2(_columns.x.call(k), _top)
		holder.size = Vector2(_columns.width, _height)
		face.position = holder.size / 2
		cards.append(holder)
	var marks := HBoxContainer.new()
	marks.mouse_filter = MOUSE_FILTER_IGNORE
	marks.add_theme_constant_override("separation", 10)
	marks.add_child(TierBadge.make(AdventureRun.foe_kind(foe), 20, false))
	if not shuffled:
		marks.add_child(UiLabel.front_mark("ui.adventure.foe_front"))
	mark = marks
	_put(marks, Vector2(_columns.left + 4, _top - 16), 0)
	if shuffled:
		order_tag = _order_tag()
		_put(order_tag, Vector2(row.get_center().x, _top - BOX.top - 2), 0.5)


## 放一块按内容定大小的牌子：at 是它的左边（anchor 0）或正中（0.5）、上下的正中
func _put(item: Control, at: Vector2, anchor: float) -> void:
	add_child(item)
	item.size = item.get_combined_minimum_size()
	item.position = at - Vector2(item.size.x * anchor, item.size.y / 2)


## "顺序未知"：实心的琥珀色牌子，打乱的图标加字
func _order_tag() -> PanelContainer:
	var tag := PanelContainer.new()
	tag.name = "OrderTag"
	tag.mouse_filter = MOUSE_FILTER_IGNORE
	tag.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = AMBER
	box.set_corner_radius_all(18)
	box.border_color = AMBER_DARK
	box.set_border_width_all(2)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	tag.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = FoeRow.VIEW_ICONS.order
	icon.modulate = AMBER_DARK
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(24, 24)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(icon)
	row.add_child(UiLabel.make("ui.difficulty.view_order", UiStyle.SERIF_HEAVY, 21, AMBER_DARK))
	tag.add_child(row)
	return tag
