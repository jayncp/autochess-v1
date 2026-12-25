class_name PickLayer
extends Modal
## 选对手（docs/design/ui.md 6.9，样稿 mockups/adventure/pick_*.png）：盖在备战页面上的整屏的一层，左上角返回（Esc 也是）。
## - 两个对手上下两排（精英的回合只有一排：牌子写"精英"，奖励是精英的图标和赢了给什么；最后一个回合只有首领一排：牌子写"首领"，
##   奖励是通关的王冠、"通关"），位置对齐（交战位都在最左）：
##   左边强弱的牌子（普通钢蓝、强敌暗红，整排的边框和底色跟着变）、奖励（FoeRow.offer，问 AdventureRun.payout：弱的只有卡包，输赢都给；
##   强的、精英、首领的图左上角盖一个"胜"的小印章；图、名字（强敌的后面是另给的金币）、说明）、"选这个"；
##   右边 7 个位置的完整卡，空的位置是虚线框。每张牌点开细看、PC 悬停快看（allow_peek）。
##   卡按对手的看法画（FoeRow.seen）：看不到的是未知的牌（没有快看，点了抖一下）；第一张上面标"交战位"，顺序未知时换成"顺序未知"。
## - 最下面一行是我方现在的阵容（头像，点一下是细看，带着加成的标签）。标题旁边只写"第 N 回合"。
## - 点"选这个"就是选定（chose 交给页面去调 AdventureRun.pick_opponent），不再确认。有东西没选完时（AdventureRun.can_pick 的原因）
##   "选这个"灰着，下面写一句"先选天赋""先处理事件"或"先选完牌"：这时这一层只能看。
## - 查看对手（view）：同一层只有选定的那一排，按钮的位置写"已选定"，标题是"对手"。
## 数都问 AdventureRun，这里只排。

signal chose(index: int)

const BACK_ICON := preload("res://assets/ui/icons/back.png")
## 排法（样稿 pickLayout）：标题那一块的高、左边信息那一列的宽、我方那一行的高，PC、手机
const HEAD := {false: 100.0, true: 112.0}
const INFO := {false: 300.0, true: 330.0}
const OWN := {false: 124.0, true: 112.0}
const OWN_PORTRAIT := {false: 80.0, true: 76.0}
const PACK := {false: 120.0, true: 136.0}
const PAD := {"x": 20.0, "top": 40.0, "bottom": 18.0}
const GAP_CARD := 14.0
const GAP_ROW := 20.0
## 有东西没选完、"选这个"灰着时下面写的一句（按 AdventureRun.can_pick 的原因）
const WAIT_NOTES := {"pending_talent": "ui.adventure.talent_first", "pending_event": "ui.adventure.event_first",
	"pending_cards": "ui.adventure.cards_first"}

## 左边信息那一列的行距、"选这个"的高、两边留的空、我方那一行往下压多少（PC、手机）
const INFO_GAP := {false: 12, true: 14}
const PICK_H := {false: 76.0, true: HitButton.PHONE_BUTTON}
const SIDE := {false: 24.0, true: 8.0}
const OWN_INSET := {false: 18.0, true: 12.0}

var run: AdventureRun
var view := false
var peek: CardPeek
## 每一排：{index, panel, info, cards: [卡的容器（空的位置是 null）]}
var _rows: Array = []
var _head := HBoxContainer.new()
var _own := HBoxContainer.new()
var _back: HitButton


## 打开：view 为真时是"查看对手"（只有选定的那一排）；peek 是页面的快看
static func open(parent: Control, run_: AdventureRun, peek_: CardPeek, view_ := false) -> PickLayer:
	var layer := PickLayer.new()
	layer.run = run_
	layer.view = view_
	layer.peek = peek_
	layer.allow_peek = true
	layer._build()
	parent.add_child(layer)
	return layer


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.016, 0.024, 0.063, 0.9)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	_head.add_theme_constant_override("separation", 22)
	_back = HitButton.make(BACK_ICON, GameMenu.GEAR_SIZE)
	_back.name = "Back"
	_back.pressed.connect(close)
	_head.add_child(_back)
	_head.add_child(UiLabel.title("ui.adventure.foes" if view else "ui.adventure.pick", 46))
	var sub := Label.new()
	sub.text = tr("ui.adventure.round_n") % run.player.turn
	sub.add_theme_font_override("font", UiStyle.SANS_MEDIUM)
	sub.add_theme_font_size_override("font_size", 24)
	sub.add_theme_color_override("font_color", Color(1, 0.94, 0.84, 0.75))
	sub.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(sub)
	add_child(_head)
	for i in ([run.picked] if view else range(run.foes.size())):
		_rows.append(_build_row(i))
	_own.mouse_filter = MOUSE_FILTER_IGNORE
	_own.add_theme_constant_override("separation", 22)
	_own.add_child(UiLabel.ally_tag(tr("ui.board.ally")))
	var units := HBoxContainer.new()
	units.mouse_filter = MOUSE_FILTER_IGNORE
	units.add_theme_constant_override("separation", 14)
	for unit in run.player.lineup():
		units.add_child(UnitPortrait.unit(unit, OWN_PORTRAIT[global_var.touch], self))
	_own.add_child(units)
	add_child(_own)
	resized.connect(_layout)


func _ready() -> void:
	_layout()


## 一排：底板、左边的信息（强弱、奖励、按钮）、右边 7 个位置
func _build_row(i: int) -> Dictionary:
	var touch: bool = global_var.touch
	var foe: Dictionary = run.foes[i]
	var kind := AdventureRun.foe_kind(foe)
	var strong := kind != "weak"
	var style := TierBadge.style_of(kind)
	var panel := Control.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	panel.draw.connect(func():
		var box := StyleBoxFlat.new()
		box.bg_color = style.bg
		box.set_corner_radius_all(8)
		box.border_color = style.line
		box.set_border_width_all(2)
		box.shadow_color = style.glow if strong else Color(0, 0, 0, 0.5)
		box.shadow_size = 18
		panel.draw_style_box(box, Rect2(Vector2.ZERO, panel.size))
		# 空的位置：虚线框（_layout 记下每个位置的范围）
		for rect in panel.get_meta("empty", []):
			UiDraw.dashed_rect(panel, rect, Color(1, 1, 1, 0.12), 1.5, 12))
	add_child(panel)

	var info := VBoxContainer.new()
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", INFO_GAP[touch])
	info.add_child(TierBadge.make(kind, 26, true))
	var reward := HBoxContainer.new()
	reward.mouse_filter = MOUSE_FILTER_IGNORE
	reward.add_theme_constant_override("separation", 14)
	# 奖励的图（左上角盖着"胜"），另给的金币挪到名字后面
	var items := FoeRow.offer(run, foe, PACK[touch])
	var picture: Control = items[0]
	var gold: Control = items[1] if items.size() > 1 else null
	reward.add_child(picture)
	var text := VBoxContainer.new()
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 2)
	var title := tr("ui.adventure.clear") if kind == "boss" else tr("ui.adventure.elite_reward") if kind == "elite" else ItemDB.item_name(foe.pack)
	var title_row := HBoxContainer.new()
	title_row.mouse_filter = MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 10)
	title_row.add_child(UiLabel.make(title, UiStyle.SERIF_HEAVY, 30, Color("ffcf6a")))
	if gold:
		title_row.add_child(gold)
	text.add_child(title_row)
	var about := tr("ui.adventure.boss_desc") if kind == "boss" else EventCard.reward_text({"reward": run.elite_reward()}) if kind == "elite" \
		else tr("item_desc." + foe.pack)
	var desc := UiLabel.make(about, UiStyle.SANS_MEDIUM, 19, Color(1, 0.94, 0.84, 0.8))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = INFO[touch] - picture.get_combined_minimum_size().x - 14
	text.add_child(desc)
	reward.add_child(text)
	info.add_child(reward)
	if view:
		info.add_child(_picked_tag())
	else:
		var button := UiButton.make("ui.adventure.pick_this", &"PrimaryButton", Vector2(INFO[touch], PICK_H[touch]))
		button.name = "Pick%d" % i
		button.touch_hit = true
		var why := run.can_pick(i)
		button.disabled = why != ""
		button.pressed.connect(func(): chose.emit(i))
		info.add_child(button)
		if WAIT_NOTES.has(why):
			var note := UiLabel.make(tr(WAIT_NOTES[why]), UiStyle.SANS_MEDIUM, 22, Color("ffcf6a"))
			note.name = "Wait%d" % i
			note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			info.add_child(note)
	add_child(info)

	var cards := []
	var lineup := FoeRow.seen(foe)
	for k in RunState.LINEUP_SIZE:
		if k >= lineup.size():
			cards.append(null)
			continue
		var holder := foe_card(lineup[k], peek, self)
		add_child(holder)
		cards.append(holder)
	var front := _front_mark(foe.view == "order")
	add_child(front)
	return {"index": i, "panel": panel, "info": info, "cards": cards, "front": front}


## 对方的一张牌（选对手的一层、备战页面的对方一排 FoeStrip）：unit 是看得到的 [角色, 装备]，点一下细看（开在 parent 上，未知的牌抖一下），
## 悬停快看。返回卡的容器，meta "face" 是卡面；大小、缩放由调用的地方排
static func foe_card(unit: Array, peek_: CardPeek, parent: Node) -> Control:
	var holder := Control.new()
	holder.mouse_filter = MOUSE_FILTER_STOP
	var face := CardFace.new()
	face.show_cards(unit[0], unit[1])
	holder.add_child(face)
	holder.set_meta("face", face)
	peek_.watch(holder, unit[0], unit[1], func():
		if CardDetail.open(parent, unit[0], unit[1]) == null:
			UiDraw.shake(face))
	return holder


## 按画布大小排（样稿 pickLayout）：标题在左上角（返回和齿轮对称），各排在中间，我方在最下面；都在安全区里面
func _layout() -> void:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var x0: float = safe.left
	var x1: float = size.x - safe.right
	var bottom: float = size.y - maxf(14.0, safe.bottom)
	var side: float = SIDE[touch]
	var left := x0 + side
	var right := x1 - side
	_head.position = Vector2(x0 + GameMenu.GEAR_INSET.x, HitButton.top_inset() + safe.top)
	_head.size = _head.get_combined_minimum_size()
	var info_w: float = INFO[touch]
	var own_h: float = OWN[touch]
	var head_h: float = HEAD[touch] + safe.top
	var lineup_x := left + PAD.x + info_w + 26
	var lineup_w := right - PAD.x - lineup_x
	var rows := _rows.size()
	var card_h := BoardLayout.card_height(1, false)
	var by_width := (lineup_w - (RunState.LINEUP_SIZE - 1) * GAP_CARD) / RunState.LINEUP_SIZE / CardFace.WIDTH
	var by_height := ((bottom - head_h - own_h - (rows - 1) * GAP_ROW - 8) / rows - PAD.top - PAD.bottom) / card_h
	var s := minf(1.0, minf(by_width, by_height))
	var cw := CardFace.WIDTH * s
	var row_h := PAD.top + card_h * s + PAD.bottom
	var used := rows * row_h + (rows - 1) * GAP_ROW
	var y := head_h + maxf(0.0, (bottom - own_h - head_h - used) / 2)
	for row in _rows:
		row.panel.position = Vector2(left, y)
		row.panel.size = Vector2(right - left, row_h)
		row.info.position = Vector2(left + PAD.x, y)
		row.info.size = Vector2(info_w, row_h)
		var top := y + PAD.top
		var empty := []
		for k in RunState.LINEUP_SIZE:
			var x := lineup_x + k * (cw + GAP_CARD)
			var holder = row.cards[k]
			if holder == null:
				empty.append(Rect2(x - left, PAD.top, cw, card_h * s))
				continue
			var face: CardFace = holder.get_meta("face")
			face.display_scale = s
			holder.position = Vector2(x, top)
			holder.size = Vector2(cw, card_h * s)
			face.position = holder.size / 2
		row.front.size = row.front.get_combined_minimum_size()
		row.front.position = Vector2(lineup_x + 4, top - 18 - row.front.size.y / 2)
		row.panel.set_meta("empty", empty)
		row.panel.queue_redraw()
		y += row_h + GAP_ROW
	_own.position = Vector2(left + PAD.x, bottom - own_h + OWN_INSET[touch])
	_own.size = Vector2(right - left - PAD.x, own_h - OWN_INSET[touch])


## 查看对手时按钮的位置："已选定"（绿色的框）
func _picked_tag() -> Label:
	var label := UiLabel.make(tr("ui.adventure.picked"), UiStyle.SERIF_HEAVY, 26, Color("9cf08a"))
	label.size_flags_horizontal = SIZE_SHRINK_BEGIN
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.16, 0.08, 0.8)
	box.set_corner_radius_all(4)
	box.border_color = Color("6fd16a")
	box.set_border_width_all(2)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	label.add_theme_stylebox_override("normal", box)
	return label


## "交战位"：图标加字，标在第一张上面；顺序未知（shuffled）时是"顺序未知"和交叉的箭头
func _front_mark(shuffled: bool) -> HBoxContainer:
	var mark := HBoxContainer.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.add_theme_constant_override("separation", 6)
	var icon := TextureRect.new()
	icon.texture = FoeRow.VIEW_ICONS.order if shuffled else preload("res://assets/ui/icons/on_engage.png")
	icon.self_modulate = Color("ff7a62")
	icon.custom_minimum_size = Vector2(24, 24)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	mark.add_child(icon)
	var label := Label.new()
	label.text = "ui.difficulty.view_order" if shuffled else "ui.board.front"
	label.theme_type_variation = &"GroupLabel"
	label.add_theme_color_override("font_color", Color("ffb3a6"))
	label.add_theme_font_size_override("font_size", 20)
	mark.add_child(label)
	return mark
