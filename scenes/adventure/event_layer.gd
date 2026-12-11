class_name EventLayer
extends FoldLayer
## 特殊事件的弹窗（docs/plans/events.md 第 6 节，和选天赋的弹窗 TalentLayer 同一个样子和位置，没有样稿）：可以收起的弹窗
## （FoldLayer：标题、收起、齿轮、压暗）。
## - 左上角标题"特殊事件"，旁边写第几回合。
## - 还没选：两张事件卡（EventCard，和天赋卡一样大）并排居中，点一张就是选它（chose；魔鬼交易、精英由页面先确认一次）。
## - 选了之后：左边是这张事件卡（不能点），右边是这个事件自己的内容：几个选项（补给的五样、特训的三样），或一个"选择目标"
##   （复制；变化、熔炼旁边写"还能做 N 次"，熔炼是"选两张牌"）。一个选项一行：左边按钮，右边一句（能办的写给什么，补给；
##   不能办的灰着、写原因，问 RunState.can_event_option）。点一个是 stepped(选项)，选目标由页面做。内容的右上角是"放弃"
##   （一步都没办）或"完成"（办过一步），点了是 finished（放弃的确认由页面做）。内容比卡高时往上下伸，不出安全区。

signal chose(index: int)
signal stepped(option: int)
signal finished

## 内容那一列的宽是卡宽的几倍、按钮占这一列的几成；选项按钮的高、行间距（PC、手机：手机上点击范围 110 不重叠）
const PANEL_W := 1.3
const BUTTON_W := 0.48
const OPTION_H := {false: 70.0, true: 96.0}
const ROW_GAP := {false: 12.0, true: 18.0}

## 摆出的两张卡（还没选时），选了之后是那一张
var cards: Array[EventCard] = []
## 选了之后右边的内容：选项按钮、放弃或完成
var options: Array[UiButton] = []
var end_button: UiButton
var _panel := VBoxContainer.new()


## 打开：盖在 page 上；main 是页面的主按钮（"收起"摆在它的位置），open_menu 是齿轮打开的菜单
static func open(page: Control, state_: RunState, main_: Control, open_menu: Callable) -> EventLayer:
	var layer := EventLayer.new()
	layer._open(page, state_, main_, open_menu, "ui.event.title")
	return layer


## 选了之后右边的内容（在标题和收起之间）
func _build_content() -> void:
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_panel.add_theme_constant_override("separation", int(ROW_GAP[global_var.touch]))
	add_child(_panel)


## 按现在要处理的事件重画（没有事件时不动，页面会关掉这一层）
func show_state(state_: RunState, _events: Array = []) -> void:
	state = state_
	var offer := state.event_offer()
	if offer.is_empty():
		return
	_sub.text = tr("ui.event.round") % state.turn
	for card in cards:
		remove_child(card)
		card.queue_free()
	cards = []
	for child in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()
	options = []
	end_button = null
	if offer.event == "":
		for i in offer.offer.size():
			var card := EventCard.make(state.event_def(offer.offer[i]))
			card.name = "Event%d" % i
			card.pressed.connect(func(): chose.emit(i))
			add_child(card)
			cards.append(card)
	else:
		var card := EventCard.make(state.event_def())
		card.name = "Chosen"
		card.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(card)
		cards.append(card)
		_build_panel(offer)
	# 齿轮、收起在最上面
	_raise_controls()
	_layout()


## 选了之后右边的内容：右上角放弃或完成，下面每个选项一行：按钮和旁边一句（给什么、为什么不能、还能做几次）
func _build_panel(offer: Dictionary) -> void:
	var def := state.event_def()
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_END
	top.mouse_filter = MOUSE_FILTER_IGNORE
	var stop: bool = offer.steps > 0
	end_button = UiButton.make("ui.event.done" if stop else "ui.event.skip", &"PrimaryButton" if stop else &"DangerButton",
		Vector2(200, OPTION_H[global_var.touch]), 28)
	end_button.name = "End"
	end_button.disabled = state.can_skip_event() != ""
	end_button.touch_hit = true
	end_button.pressed.connect(func(): finished.emit())
	top.add_child(end_button)
	_panel.add_child(top)
	var list := state.event_options()
	for k in list.size():
		var option: Dictionary = list[k]
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 20)
		var button := UiButton.make("", &"", Vector2(0, OPTION_H[global_var.touch]), 28)
		button.name = "Option%d" % k
		button.touch_hit = true
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		if def.has("options"):
			button.text = tr("event_option.%s.%s" % [def.id, option.id])
			button.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		else:
			button.text = "ui.event.pick_two" if def.get("pair", false) else "ui.event.pick_target"
			button.theme_type_variation = &"PrimaryButton"
		var why := state.can_event_option(k)
		button.disabled = why != ""
		button.pressed.connect(func(): stepped.emit(k))
		row.add_child(button)
		options.append(button)
		var note := _note(def, option, why, offer)
		var label := UiLabel.make(note[0], UiStyle.SANS_MEDIUM, 22, note[1])
		label.name = "Note%d" % k
		label.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = SIZE_EXPAND_FILL
		label.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(label)
		_panel.add_child(row)


## 选项下面的一行 [文字, 颜色]：不能办的写原因（淡红）；补给写给什么；对着牌做、能做几次的写还能做几次
func _note(def: Dictionary, option: Dictionary, why: String, offer: Dictionary) -> Array:
	if why != "":
		return [tr("ui.event.reason." + why), Color("ff9a86")]
	if option.has("effects"):
		return ["、".join(option.effects.map(EventCard.effect_text).filter(func(t): return t != "")), Color(1, 0.94, 0.84, 0.75)]
	if def.steps > 1:
		return [tr("ui.event.left") % (def.steps - offer.steps), UiStyle.GOLD]
	return ["", Color.WHITE]


## 点在卡和右边的内容上不收起
func _keeps(p: Vector2) -> bool:
	return cards.any(func(card): return card.get_rect().has_point(p)) or _panel.get_children() and _panel.get_rect().grow(20).has_point(p)


## 标题、收起（FoldLayer）；卡（和天赋卡一样大）在安全区里水平居中，上下在标题和屏幕底之间居中；
## 选了之后卡在左边、内容在右边
func _layout() -> void:
	super()
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var card := card_size(size, safe, touch)
	var gap: float = GAP[touch]
	var chosen := _panel.get_child_count() > 0
	var panel_w := card.x * PANEL_W
	var total := card.x + gap + panel_w if chosen else cards.size() * card.x + (cards.size() - 1) * gap
	var x0: float = safe.left + (size.x - safe.left - safe.right - total) / 2
	var head_bottom := _head.position.y + _head.size.y
	var bottom: float = size.y - safe.bottom
	var top := maxf(head_bottom + 24, (head_bottom + bottom - card.y) / 2)
	for i in cards.size():
		cards[i].position = Vector2(x0 + i * (card.x + gap), top)
		cards[i].size = card
	_panel.visible = chosen
	if chosen:
		for button in options:
			button.custom_minimum_size.x = panel_w * BUTTON_W
		_panel.size = Vector2(panel_w, 0)
		var panel_h := _panel.get_combined_minimum_size().y
		# 和卡的中线对齐；比卡高时往上下伸，不出标题下面到安全区底的范围
		var y := clampf(top + (card.y - panel_h) / 2, head_bottom + 24, bottom - 16 - panel_h)
		_panel.position = Vector2(x0 + card.x + gap, y)
		_panel.size = Vector2(panel_w, panel_h)
	queue_redraw()
