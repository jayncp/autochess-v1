class_name PickLayer
extends Modal
## 选对手（docs/plans/adventure-mvp-ui.md 4.2，样稿 mockups/adventure/pick_*.png）：盖在备战页面上的整屏的一层，左上角返回（Esc 也是）。
## - 两个对手上下两排，位置对齐（交战位都在最左）：左边强弱的牌子（普通钢蓝、强敌暗红，整排的边框和底色跟着变）、赢了给的卡包
##   （图、"赢了给"、名字、说明）、"选这个"；右边 7 个位置的完整卡，空的位置是虚线框。每张牌点开细看、PC 悬停快看（allow_peek）。
## - 最下面一行是我方现在的阵容（头像）。标题旁边只写"第 N 回合"。
## - 点"选这个"就是选定（chose 交给页面去调 AdventureRun.pick_opponent），不再确认。
## - 查看对手（view）：同一层只有选定的那一排，按钮的位置写"已选定"，标题是"对手"。
## 数都问 AdventureRun，这里只排。

signal chose(index: int)

const BACK_ICON := preload("res://assets/ui/icons/back.png")
const ICONS := {false: preload("res://assets/ui/icons/tier_normal.png"), true: preload("res://assets/ui/icons/tier_strong.png")}
const SANS := preload("res://assets/fonts/sans.tres")
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")
const GOLD := Color("ffd98a")
## 排法（样稿 pickLayout）：标题那一块的高、左边信息那一列的宽、我方那一行的高，PC、手机
const HEAD := {false: 100.0, true: 112.0}
const INFO := {false: 300.0, true: 330.0}
const OWN := {false: 124.0, true: 112.0}
const OWN_PORTRAIT := {false: 80.0, true: 76.0}
const PACK := {false: 120.0, true: 136.0}
const PAD := {"x": 20.0, "top": 40.0, "bottom": 18.0}
const GAP_CARD := 14.0
const GAP_ROW := 20.0
## 两种强弱的颜色：整排的底和边、牌子的底、字、线
const STYLES := {
	false: {"bg": Color(0.055, 0.086, 0.2, 0.92), "line": Color("8fb4e8"), "tag": Color("23406e"), "tag_end": Color("23406e"),
		"text": Color("dbe9ff"), "tag_line": Color("8fb4e8"), "glow": Color(0, 0, 0, 0)},
	true: {"bg": Color(0.17, 0.04, 0.07, 0.92), "line": Color("ff8a7a"), "tag": Color("a3243a"), "tag_end": Color("6a1022"),
		"text": Color("ffe6e0"), "tag_line": Color("ffb0a2"), "glow": Color(1, 0.35, 0.27, 0.45)},
}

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
	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.text = "ui.adventure.foes" if view else "ui.adventure.pick"
	title.add_theme_font_size_override("font_size", 46)
	var gold := ShaderMaterial.new()
	gold.shader = Dialog.GOLD_TEXT_SHADER
	gold.set_shader_parameter("height", 64.0)
	title.material = gold
	_head.add_child(title)
	var sub := Label.new()
	sub.text = tr("ui.adventure.round_n") % run.player.turn
	sub.add_theme_font_override("font", SANS_MEDIUM)
	sub.add_theme_font_size_override("font_size", 24)
	sub.add_theme_color_override("font_color", Color(1, 0.94, 0.84, 0.75))
	sub.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(sub)
	add_child(_head)
	for i in ([run.picked] if view else range(run.foes.size())):
		_rows.append(_build_row(i))
	_own.mouse_filter = MOUSE_FILTER_IGNORE
	_own.add_theme_constant_override("separation", 22)
	_own.add_child(_own_tag())
	var units := HBoxContainer.new()
	units.mouse_filter = MOUSE_FILTER_IGNORE
	units.add_theme_constant_override("separation", 14)
	for unit in run.player.lineup():
		units.add_child(UnitPortrait.small(unit[0], unit[1], OWN_PORTRAIT[global_var.touch]))
	_own.add_child(units)
	add_child(_own)
	resized.connect(_layout)


func _ready() -> void:
	_layout()


## 一排：底板、左边的信息（强弱、奖励、按钮）、右边 7 个位置
func _build_row(i: int) -> Dictionary:
	var touch: bool = global_var.touch
	var foe: Dictionary = run.foes[i]
	var strong := bool(foe.strong)
	var style: Dictionary = STYLES[strong]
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
			DragLayer.dashed_rect(panel, rect, Color(1, 1, 1, 0.12), 1.5, 12))
	add_child(panel)

	var info := VBoxContainer.new()
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 14 if touch else 12)
	info.add_child(_tier_badge(strong))
	var reward := HBoxContainer.new()
	reward.mouse_filter = MOUSE_FILTER_IGNORE
	reward.add_theme_constant_override("separation", 14)
	reward.add_child(FoeRow.pack_image(foe.pack, PACK[touch]))
	var text := VBoxContainer.new()
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 2)
	text.add_child(_label(tr("ui.adventure.win_gives"), SANS_MEDIUM, 18, Color(1, 0.94, 0.84, 0.6)))
	text.add_child(_label(ItemDB.item_name(foe.pack), SERIF_HEAVY, 30, Color("ffcf6a")))
	var desc := _label(tr("item_desc." + foe.pack), SANS_MEDIUM, 19, Color(1, 0.94, 0.84, 0.8))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = INFO[touch] - PACK[touch] - 14
	text.add_child(desc)
	reward.add_child(text)
	info.add_child(reward)
	if view:
		info.add_child(_picked_tag())
	else:
		var button := UiButton.new()
		button.name = "Pick%d" % i
		button.text = "ui.adventure.pick_this"
		button.theme_type_variation = &"PrimaryButton"
		button.custom_minimum_size = Vector2(INFO[touch], HitButton.PHONE_BUTTON if touch else 76.0)
		button.touch_hit = true
		button.disabled = run.can_pick(i) != ""
		button.pressed.connect(func(): chose.emit(i))
		info.add_child(button)
	add_child(info)

	var cards := []
	var lineup := AdventureRun.lineup_of(foe.code)
	for k in RunState.LINEUP_SIZE:
		if k >= lineup.size():
			cards.append(null)
			continue
		var holder := Control.new()
		holder.mouse_filter = MOUSE_FILTER_STOP
		var face := CardFace.new()
		face.show_cards(lineup[k][0], lineup[k][1])
		holder.add_child(face)
		holder.set_meta("face", face)
		var ids: Array = lineup[k]
		var detail := func(): CardDetail.open(self, ids[0], ids[1])
		peek.watch(holder, ids[0], ids[1], detail, detail)
		add_child(holder)
		cards.append(holder)
	var front := _front_mark()
	add_child(front)
	return {"index": i, "panel": panel, "info": info, "cards": cards, "front": front}


## 按画布大小排（样稿 pickLayout）：标题在左上角（返回和齿轮对称），各排在中间，我方在最下面；都在安全区里面
func _layout() -> void:
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var x0: float = safe.left
	var x1: float = size.x - safe.right
	var bottom: float = size.y - maxf(14.0, safe.bottom)
	var side := 8.0 if touch else 24.0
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
	_own.position = Vector2(left + PAD.x, bottom - own_h + (12.0 if touch else 18.0))
	_own.size = Vector2(right - left - PAD.x, own_h - (12.0 if touch else 18.0))


## 强弱的大牌子：图标加字（普通：交叉的剑，强敌：角盔）
func _tier_badge(strong: bool) -> Control:
	var style: Dictionary = STYLES[strong]
	var badge := PanelContainer.new()
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.size_flags_horizontal = SIZE_SHRINK_BEGIN
	var box := StyleBoxFlat.new()
	box.bg_color = style.tag
	box.set_corner_radius_all(22)
	box.border_color = style.tag_line
	box.set_border_width_all(2)
	box.content_margin_left = 12
	box.content_margin_right = 18
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	box.shadow_color = style.glow
	box.shadow_size = 12 if strong else 0
	badge.add_theme_stylebox_override("panel", box)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new()
	icon.texture = ICONS[strong]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(30, 30)
	icon.modulate = style.text
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(icon)
	var label := _label(tr("ui.adventure.tier_strong" if strong else "ui.adventure.tier_normal"), SERIF_HEAVY, 26, style.text)
	row.add_child(label)
	badge.add_child(row)
	return badge


## 查看对手时按钮的位置："已选定"（绿色的框）
func _picked_tag() -> Label:
	var label := _label(tr("ui.adventure.picked"), SERIF_HEAVY, 26, Color("9cf08a"))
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


## "我方"的小牌子（同科研模式的阵营标签）
func _own_tag() -> Label:
	var label := _label(tr("ui.board.ally"), SERIF_HEAVY, 24, Color("e6f0ff"))
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Color("1d3d7a")
	box.set_corner_radius_all(4)
	box.border_color = Color("a9c6ff")
	box.set_border_width_all(1)
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	label.add_theme_stylebox_override("normal", box)
	return label


## "交战位"：图标加字，标在第一张上面
func _front_mark() -> HBoxContainer:
	var mark := HBoxContainer.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.add_theme_constant_override("separation", 6)
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/ui/icons/on_engage.png")
	icon.self_modulate = Color("ff7a62")
	icon.custom_minimum_size = Vector2(24, 24)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	mark.add_child(icon)
	var label := Label.new()
	label.text = "ui.board.front"
	label.theme_type_variation = &"GroupLabel"
	label.add_theme_color_override("font_color", Color("ffb3a6"))
	label.add_theme_font_size_override("font_size", 20)
	mark.add_child(label)
	return mark


func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
