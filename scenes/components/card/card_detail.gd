class_name CardDetail
extends Modal
## 细看面板：点一张卡打开（图鉴、闯关布阵、科研模式、战斗、关卡选择的头像），规范见 docs/design/ui.md 第 3 节。
## 整屏压暗，居中的框：左边大卡，右边卡名、种族和星级、时机和词条的说明；右上角叉，点框外关闭；打开时淡入、框从稍小放大。三种内容：
## - 单张：一张角色或一件装备；
## - 带装备的角色：大卡是合起来的样子，右边多一行"组成"（角色、装备两张小卡），点小卡看单张，单张里有返回（只钻这一层）；
## - 战斗中（live）：大卡是点开那一刻的实时状态，"组成"里是原始的角色卡（和装备卡）。
## 右下角的动作按钮由打开它的页面给（Action），点了先关面板再执行；看单张时不显示。
## 未知的牌（CardFace.UNKNOWN）：未知的角色、单独的未知装备打不开（open 返回 null，调用方让牌抖一下，见 shake）；
## 角色已知、装备未知时照常打开，大卡的装备框是问号，"组成"里的装备是问号、点了抖一下，说明只有角色的。
## 有觉醒版的角色（不是战斗中的）：大卡上方 above_card 是"原版 / 觉醒后"的切换，点大卡也能切；只是预览，不改变这张牌，打开时是这张牌本来的形态。
## 切到觉醒后，卡名下面 change 列出"觉醒：变了什么"（load_card.awakening_changes）。装备、未知的牌、战斗中的实时大卡没有切换。
## 卡名下面 status（"已有 N ▮牌库 B/C"）：打开它的页面给 status（按卡牌 id 返回 {owned, stock, total}）时才有（商店页面）；衍生卡（成长装备）没有。
## 效果牌（card_id 是 ItemDB 的 id）：大卡是效果牌，右边名字、"卡包 / 效果牌"和一句说明，按钮照样由页面给。
## 双击：打开它的页面可以给一个默认动作（default，比如手牌的角色上场）。点一下照常立刻打开面板；DOUBLE_TAP 秒内、
## 同一位置（不超过点一下的距离）的第二下落在面板上，面板关掉并执行默认动作。PC 的鼠标双击和手机的两次点按走同一条路。没给就没有双击。
## 能双击的面板淡入得慢一点：先停 SOFT_DELAY 秒，再由弱到强（开头几乎看不见），点得快的双击几乎看不到面板。
## 加成的标签（tags，冒险模式的牌，docs/design/ui.md 第 3 节）：大卡、"组成"的小卡按标签现算。数和卡面印的不一样时，
## 说明下面多一栏"加成"，列出所有原因，一个来源一行（CardTags.explain）：角色的标签（牌自己的、全队的加成），"装备 xx"下面是装备的，
## 最后是千机之匣、千机魔女这类装备的倍数；没生效的（装备换掉了那一格）照样列出，灰字、后面写"没生效"。看单张时只列这一张的。
## 附加的（合并之后最后给的时机、词条、唤醒）点一下在那一行下面展开"附加"的说明（keyword_desc.attach），再点收起。
## 皮肤（只在图鉴里打开时，skins 为真，docs/design/ui.md 第 3 节）：有皮肤的卡，大卡左右各一个箭头切皮肤（原版算第 1 张，到头了绕回去），
## 大卡下面"国风墨韵 史诗"（品质的颜色）和"第几张 / 共几张"；大卡按切到的皮肤画（CardFace.skin）。右下角按这张皮肤：用着的是灰的"使用中"，
## 有了的（和原版）是"使用"（换上，面板不关），能买的是钻石和价格（钻石不够时灰着，点了确认一次，买了不自动换上），
## 要达成条件的是一行灰字写条件。换了、买了发 skins_changed。开发模式开着时左边多一个调试的"解锁"（没有的）或"收回"（有了的）。别的页面打开的不放切换，大卡是用着的皮肤。
## 用法：CardDetail.open(页面, card_id, equip_id, {"actions": [CardDetail.Action...], "default": Callable, "live": 战斗中的卡面,
## "status": Callable(id) -> {owned, stock, total}, "tags": {card: 角色的标签, equip: 装备的标签}, "skins": 能切皮肤, "skin": 停在哪张皮肤（"" 是原版）})

## 换了、买了皮肤
signal skins_changed

## 大卡的缩放、面板的宽：PC、手机各一套
const BIG := {false: 1.36, true: 1.42}
const WIDTH := {false: 1320.0, true: 1440.0}
const SMALL := 0.3
const PADDING := {"left": 52, "top": 44, "right": 56, "bottom": 44}
const GAP := 56
## 面板离屏幕上下边至少这么多；说明太多时说明那一块滚动
const SCREEN_MARGIN := 40.0
const KEY_WIDTH := 120.0
const FADE_IN := 0.12
## 能双击的面板：先停这么久再淡入，淡入用 SOFT_FADE 秒、开头很慢（四次方）
const SOFT_DELAY := 0.05
const SOFT_FADE := 0.14
## 框打开时从这个大小放大到原大
const POP_SCALE := 0.94
## 双击：第二下离打开面板的那一下不超过这么多秒
const DOUBLE_TAP := 0.3
const GOLD_TEXT := Color("f3e6c4")
const DIAMOND := preload("res://assets/ui/theme/diamond.png")
const BACK_ICON := preload("res://assets/ui/icons/back.png")
const FORWARD_ICON := preload("res://assets/ui/icons/forward.png")
const GEM := preload("res://assets/ui/adventure/diamond.png")
## 切皮肤的箭头：图形的边长、和大卡之间的空
const SKIN_ARROW := 54.0
const SKIN_ARROW_GAP := 30.0

## 打开的卡：角色（可以为空）和装备（可以为空），加成的标签 {card, equip}（没有是 {}）
var card_id := ""
var equip_id := ""
var tags := {}
## 战斗中的卡点开那一刻的状态（CardFace.live_state）；不是战斗时是 {}。记下来而不是拿着场上的卡：面板开着时那张卡可能阵亡、重建
var live := {}
var actions: Array[Action] = []
## 双击执行的默认动作；没有为空的 Callable
var default_action := Callable()
## 看单张时是哪一张（角色或装备的 id）；空字符串表示看的是打开的那张
var single := ""

## 大卡上方（"原版 / 觉醒后"的切换）、卡名下面两行（status 是"已有、牌库"，change 是"觉醒：变了什么"）
var above_card := VBoxContainer.new()
var status := HBoxContainer.new()
var change := HBoxContainer.new()
## 已有几张、牌库几张：Callable(id) -> {owned, stock, total}；不给就没有这一行
var status_for := Callable()
## 预览的是不是觉醒版（只对有觉醒版的角色）
var awakened_form := false
var _forms := {}  # false / true -> 切换里的勾选块
## 能切的皮肤（图鉴里打开、这张卡有皮肤时）："" 是原版，后面是这张卡的皮肤（SkinDB.of_card）；不能切时是 []
var skins: Array = []
## 现在看的是 skins 的第几张
var skin_index := 0
var _skin_caption := VBoxContainer.new()

var _box := Dialog.Box.new()
var _left := VBoxContainer.new()
var _right := VBoxContainer.new()
var _big := CardFace.new()
var _gloss_scroll: ScrollContainer
var _gloss: VBoxContainer
## 双击的第二下要在这个时刻（毫秒）之前、落在 _double_at 附近
var _double_until := 0
var _double_at := Vector2.ZERO


## 右下角的一个动作按钮：文字（翻译 key）、点了做什么、能不能按、是不是主要按钮（金色）、按钮下面的小字
class Action:
	var text: String
	var on_press: Callable
	var disabled: bool
	var primary: bool
	var note: String

	func _init(text_: String, on_press_: Callable, disabled_ := false, primary_ := false, note_ := "") -> void:
		text = text_
		on_press = on_press_
		disabled = disabled_
		primary = primary_
		note = note_


static func open(parent: Node, card_id_: String, equip_id_: String, options := {}) -> CardDetail:
	if not can_open(card_id_, equip_id_):
		return null
	Audio.play("click")
	var detail := CardDetail.new()
	detail.close_on_outside = true
	detail.card_id = card_id_
	detail.equip_id = equip_id_
	detail.tags = options.get("tags", {})
	if options.has("live"):
		detail.live = options.live.live_state()
	detail.actions.assign(options.get("actions", []))
	detail.default_action = options.get("default", Callable())
	detail.status_for = options.get("status", Callable())
	detail.awakened_form = card_id_ != CardFace.UNKNOWN and CardDB.is_awakened(card_id_)
	if options.get("skins", false):
		var card := CardDB.base_id(card_id_ if card_id_ else equip_id_)
		if SkinDB.of_card(card):
			detail.skins = [""] + SkinDB.of_card(card)
			detail.skin_index = maxi(0, detail.skins.find(options.get("skin", SkinDB.using(card))))
	detail._build()
	parent.add_child(detail)
	return detail


func _ready() -> void:
	var soft := default_action.is_valid()
	var delay := SOFT_DELAY if soft else 0.0
	var fade := SOFT_FADE if soft else FADE_IN
	modulate.a = 0
	_box.scale = Vector2.ONE * POP_SCALE
	_box.resized.connect(func(): _box.pivot_offset = _box.size / 2)
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "modulate:a", 1.0, fade).set_delay(delay) \
		.set_trans(Tween.TRANS_QUART if soft else Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN if soft else Tween.EASE_OUT)
	tween.tween_property(_box, "scale", Vector2.ONE, fade + 0.04).set_delay(delay) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if soft:
		_double_until = Time.get_ticks_msec() + roundi(DOUBLE_TAP * 1000)
		_double_at = get_global_mouse_position()


## 打开到完全显示要多久（截图等它）
static func open_time() -> float:
	return SOFT_DELAY + SOFT_FADE + 0.04


## 双击的第二下（落在面板的任何地方都算，所以在 _input 里先看）：关掉面板，执行默认动作。只认紧接着的那一下
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or _double_until == 0:
		return
	var second := Time.get_ticks_msec() <= _double_until and get_global_mouse_position().distance_to(_double_at) <= CardPeek.TAP_DISTANCE
	_double_until = 0
	if second:
		get_viewport().set_input_as_handled()
		var action := default_action
		close()
		action.call()


## 能不能打开（快看也按这个）：未知的角色、单独的未知装备不能
static func can_open(card_id_: String, equip_id_: String) -> bool:
	return card_id_ != CardFace.UNKNOWN and (card_id_ != "" or equip_id_ != CardFace.UNKNOWN) and (card_id_ != "" or equip_id_ != "")


## 看单张（点"组成"里的小卡）；空字符串回到打开的那张
func show_single(id: String) -> void:
	single = id
	_render()


## 有"原版 / 觉醒后"的切换：有觉醒版的角色，不是战斗中的
func has_forms() -> bool:
	return live.is_empty() and card_id != "" and card_id != CardFace.UNKNOWN and CardDB.awakened_id(card_id) != ""


## 现在预览的角色（原版或觉醒版）
func shown_character() -> String:
	return CardDB.form(card_id, awakened_form) if has_forms() else card_id


## 切到原版（false）或觉醒后（true）；看单张的角色时跟着换
func set_form(on: bool) -> void:
	var was := shown_character()
	awakened_form = on
	if single == was:
		single = shown_character()
	for value in _forms:
		_forms[value].set_pressed_no_signal(value == on)
		_forms[value].queue_redraw()
	_render()


## 能切皮肤（图鉴里打开、这张卡有皮肤）
func has_skins() -> bool:
	return not skins.is_empty()


## 皮肤是哪张卡的（原卡的 id）
func skin_card() -> String:
	return CardDB.base_id(card_id if card_id else equip_id)


## 现在看的皮肤："" 是原版
func shown_skin() -> String:
	return skins[skin_index] if has_skins() else ""


## 切到第 i 张皮肤（到头了绕回去）
func set_skin(i: int) -> void:
	skin_index = posmod(i, skins.size())
	_render()


## 大卡上方的切换：两个勾选块（同科研模式选卡区的"我方 / 对方"）
func _form_switch() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var group := ButtonGroup.new()
	for value in [false, true]:
		var option := FilterOption.new({"text": tr("ui.detail.awakened" if value else "ui.detail.original")}, 48, false)
		option.custom_minimum_size.x = maxf(option.custom_minimum_size.x, 150)
		option.touch_hit = true
		option.button_group = group
		option.button_pressed = value == awakened_form
		option.pressed.connect(set_form.bind(value))
		row.add_child(option)
		_forms[value] = option
	return row


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.027, 0.063, 0.78)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(center)
	_box.theme_type_variation = &"DialogPanel"
	_box.emblem = false
	_box.mouse_filter = MOUSE_FILTER_STOP
	_box.custom_minimum_size.x = WIDTH[global_var.touch] + (2 * (SKIN_ARROW + SKIN_ARROW_GAP) if has_skins() else 0.0)
	center.add_child(_box)
	var margin := MarginContainer.new()
	for side in PADDING:
		margin.add_theme_constant_override("margin_" + side, PADDING[side])
	_box.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	margin.add_child(row)

	_left.add_theme_constant_override("separation", 22)
	above_card.visible = false
	_left.add_child(above_card)
	_big.display_scale = BIG[global_var.touch]
	var big_holder := _holder(_big)
	if has_skins():
		_left.add_child(_skin_row(big_holder))
		_skin_caption.add_theme_constant_override("separation", 2)
	else:
		_left.add_child(big_holder)
	# 不能切皮肤时也挂着（藏着），跟着面板一起释放
	_skin_caption.visible = has_skins()
	_left.add_child(_skin_caption)
	if has_forms():
		above_card.add_child(_form_switch())
		# 点大卡也切（看单张的装备时不切）
		big_holder.mouse_filter = MOUSE_FILTER_STOP
		big_holder.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and above_card.visible:
				Audio.play("click")
				set_form(not awakened_form))
	row.add_child(_left)
	_right.add_theme_constant_override("separation", 18)
	_right.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_right)
	Dialog.add_close_button(_box, close)
	_render()


## 按现在看的是哪一张重排右边：卡名、组成、说明、按钮
func _render() -> void:
	for child in _right.get_children():
		_right.remove_child(child)
		if child not in [status, change]:
			child.queue_free()
	if ItemDB.has(card_id):
		_render_item()
		return
	_gloss = VBoxContainer.new()
	_gloss_scroll = ScrollContainer.new()
	var shown_card := shown_character() if single == "" else (single if CardDB.card(single).type == "character" else "")
	var shown_equip := equip_id if single == "" else (single if CardDB.card(single).type == "equipment" else "")
	var known_equip := "" if shown_equip == CardFace.UNKNOWN else shown_equip
	var shown_tags := _shown_tags()
	_big.skin = shown_skin() if has_skins() else null
	_big.show_cards(shown_card, shown_equip, shown_tags)
	if has_skins():
		_fill_skin_caption()
	if live and single == "":
		_big.show_live(live)
	var main := CardDB.card(shown_card if shown_card else known_equip)

	_right.add_child(_head(main))
	status.visible = status_for.is_valid() and not main.is_empty() and not CardDB.is_derived(main.id)
	if status.visible:
		_fill_status(main.id)
	_right.add_child(status)
	if single == "" and card_id and (equip_id or live):
		_right.add_child(_composition())
	above_card.visible = has_forms() and shown_card != ""
	change.visible = above_card.visible and awakened_form
	if change.visible:
		_fill_change()
	_right.add_child(change)
	_right.add_child(_glossary(_terms(shown_card, known_equip, shown_tags)))
	var reasons := CardTags.explain(CardDB.card(shown_card) if shown_card else {}, CardDB.card(known_equip) if known_equip else {},
		shown_tags.get("card", []), shown_tags.get("equip", []))
	if reasons:
		_right.add_child(_bonus(reasons, known_equip, shown_card != ""))
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	_right.add_child(spacer)
	if single == "" and not actions.is_empty():
		_right.add_child(_actions())
	elif single == "" and has_skins():
		_right.add_child(_skin_action())
	_fit.call_deferred()


## 效果牌：名字、"卡包 / 效果牌"，一句说明，按钮
func _render_item() -> void:
	_big.show_cards(card_id, "")
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	var name_label := UiLabel.title(ItemDB.item_name(card_id))
	name_label.size_flags_vertical = SIZE_SHRINK_END
	head.add_child(name_label)
	var kind := "ui.detail.meta_pack" if ItemDB.item(card_id).kind == "pack" else "ui.detail.meta_item"
	var meta_label := _label(tr(kind), UiStyle.SANS_MEDIUM, 22, Color(1, 0.94, 0.84, 0.65))
	meta_label.size_flags_vertical = SIZE_SHRINK_END
	var lift := StyleBoxEmpty.new()
	lift.content_margin_bottom = 10
	meta_label.add_theme_stylebox_override("normal", lift)
	head.add_child(meta_label)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 60
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(spacer)
	_right.add_child(head)
	var text := _label(tr("item_desc." + card_id), UiStyle.SANS, 30, Color(1, 1, 1, 0.92))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = _right_width()
	_right.add_child(Dialog.gap(12))
	_right.add_child(text)
	var bottom := Control.new()
	bottom.size_flags_vertical = SIZE_EXPAND_FILL
	_right.add_child(bottom)
	# 没有"已有、牌库"和"觉醒后"，也挂在右边（藏着），跟着面板一起释放
	for part in [status, change]:
		part.visible = false
		_right.add_child(part)
	if not actions.is_empty():
		_right.add_child(_actions())


## 这一张用到的时机和词条：战斗中按实时状态，带装备的按合起来的，单张按卡面；带标签的按加过的
func _terms(shown_card: String, shown_equip: String, shown_tags: Dictionary) -> Array:
	if live and single == "":
		return terms(live.live.timings, live.live.base_skills, live.live.special_skills)
	if shown_card and (shown_equip or shown_tags.get("card", [])):
		var merged := CardDB.combine(shown_card, shown_equip, shown_tags.get("card", []), shown_tags.get("equip", []))
		return terms(merged.timings, merged.base_skills, merged.special_skills)
	if shown_card:
		return card_terms(CardDB.card(shown_card))
	return card_terms(CardTags.on_card(CardDB.card(shown_equip), shown_tags.get("equip", [])))


## 现在看的这一张带的标签：看单张的角色、装备时只有它自己的
func _shown_tags() -> Dictionary:
	if single == "":
		return tags
	if CardDB.card(single).type == "character":
		return {"card": tags.get("card", [])}
	return {"equip": tags.get("equip", [])}


## 说明太多、面板比屏幕高时，说明那一块滚动；左边一列（大卡、切换）比右边高时，说明先用掉旁边空着的地方
func _fit() -> void:
	if not is_inside_tree():
		return
	_gloss_scroll.custom_minimum_size.y = 0
	var room := get_viewport_rect().size.y - 2 * SCREEN_MARGIN - _box.get_combined_minimum_size().y
	room += maxf(0, _left.get_combined_minimum_size().y - _right.get_combined_minimum_size().y)
	_gloss_scroll.custom_minimum_size.y = clampf(_gloss.get_combined_minimum_size().y, 0, maxf(120, room))


## 右边一列的宽
func _right_width() -> float:
	return WIDTH[global_var.touch] - PADDING.left - PADDING.right - GAP - CardFace.WIDTH * BIG[global_var.touch]


# ---------- 右边 ----------

## 卡名（看单张时前面一个返回）和"人族、动物 · 2★ 角色"
func _head(main: Dictionary) -> HBoxContainer:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	if single != "":
		var back := HitButton.make(BACK_ICON, 54)
		back.size_flags_vertical = SIZE_SHRINK_CENTER
		back.pressed.connect(show_single.bind(""))
		head.add_child(back)
	var name_label := UiLabel.title(CardDB.card_name(main.id))
	name_label.size_flags_vertical = SIZE_SHRINK_END
	head.add_child(name_label)
	var meta: String
	if main.type == "character":
		var races := CardDB.sorted_races(main.races).map(func(r): return tr("race." + r))
		meta = tr("ui.detail.meta_character") % [tr("ui.card.separator").join(races), main.star]
	else:
		meta = tr("ui.detail.meta_equipment") % main.star
	var meta_label := _label(meta, UiStyle.SANS_MEDIUM, 22, Color(1, 0.94, 0.84, 0.65))
	meta_label.size_flags_vertical = SIZE_SHRINK_END
	var lift := StyleBoxEmpty.new()
	lift.content_margin_bottom = 10  # 和卡名的基线大致对齐
	meta_label.add_theme_stylebox_override("normal", lift)
	head.add_child(meta_label)
	# 右边给叉留出地方
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 60
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(spacer)
	return head


## "组成"：角色、装备两张小卡（战斗中没带装备时只有角色），点小卡看单张
func _composition() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	var title := _label(tr("ui.detail.composition"), UiStyle.SERIF, 24, GOLD_TEXT)
	title.custom_minimum_size.x = 76
	row.add_child(title)
	row.add_child(_part(shown_character(), "", tr("ui.book.character"), {"card": tags.get("card", [])}))
	if equip_id:
		row.add_child(_label("+", UiStyle.SANS_BOLD, 34, Color(1, 1, 1, 0.55)))
		row.add_child(_part("", equip_id, tr("ui.book.equipment" if equip_id != CardFace.UNKNOWN else "ui.card.unknown"), {"equip": tags.get("equip", [])}))
	var hint := Label.new()
	hint.theme_type_variation = &"HintLabel"
	hint.text = "ui.detail.drill_hint"
	row.add_child(hint)
	return row


## 一张小卡加下面的说明；点了看单张
func _part(part_card: String, part_equip: String, caption: String, part_tags: Dictionary) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var face := CardFace.new()
	face.display_scale = SMALL
	face.show_cards(part_card, part_equip, part_tags)
	var holder := _holder(face)
	var part_id := part_card if part_card else part_equip
	holder.name = "Part_" + ("unknown" if part_id == CardFace.UNKNOWN else part_id)
	holder.mouse_filter = MOUSE_FILTER_STOP
	holder.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	holder.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			if part_equip == CardFace.UNKNOWN:
				UiDraw.shake(holder)
			else:
				Audio.play("click")
				show_single(part_card if part_card else part_equip))
	box.add_child(holder)
	var label := _label(caption, UiStyle.SANS_MEDIUM, 20, Color(1, 1, 1, 0.7))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return box


## "觉醒"加觉醒后变了什么（一行一条）
## "已有 N　▮牌库 B/C"
func _fill_status(id: String) -> void:
	for child in status.get_children():
		child.queue_free()
	status.add_theme_constant_override("separation", 10)
	var info: Dictionary = status_for.call(id)
	var hint := Color(1, 1, 1, 0.7)
	status.add_child(_label(tr("ui.shop.owned"), UiStyle.SANS_MEDIUM, 22, hint))
	status.add_child(_label(str(info.owned), UiStyle.SANS_BOLD, 26, Color.WHITE))
	status.add_child(Dialog.gap(0))
	status.get_child(-1).custom_minimum_size.x = 18
	var icon := TextureRect.new()
	icon.texture = preload("res://assets/ui/icons/deck.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(22, 22)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	icon.modulate = Color(1, 1, 1, 0.5)
	status.add_child(icon)
	status.add_child(_label(tr("ui.shop.pool"), UiStyle.SANS_MEDIUM, 22, hint))
	status.add_child(_label(str(info.stock), UiStyle.SANS_BOLD, 26, Color.WHITE))
	status.add_child(_label("/%d" % info.total, UiStyle.SANS_MEDIUM, 22, hint))


func _fill_change() -> void:
	for child in change.get_children():
		change.remove_child(child)
		child.queue_free()
	change.add_theme_constant_override("separation", 22)
	var title := _label(tr("ui.detail.awakening"), UiStyle.SERIF, 24, CardFace.GILD_NAME)
	title.custom_minimum_size.x = 76
	title.size_flags_vertical = SIZE_SHRINK_BEGIN
	change.add_child(title)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	for line in load_card.awakening_changes(card_id):
		lines.add_child(_label(line, UiStyle.SANS_MEDIUM, 25, Color(1, 1, 1, 0.92)))
	change.add_child(lines)


## 说明：标题加一条条说明；太多时滚动
func _glossary(items: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.add_child(section_head("ui.detail.glossary"))
	_gloss_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gloss.add_theme_constant_override("separation", 0)
	_gloss.size_flags_horizontal = SIZE_EXPAND_FILL
	for term in items:
		_gloss.add_child(_term(term))
	_gloss_scroll.add_child(_gloss)
	column.add_child(_gloss_scroll)
	return column


## 一栏的标题：金色的菱形加字（细看面板、关卡开场的框共用）
static func section_head(key: String) -> HBoxContainer:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var diamond := TextureRect.new()
	diamond.texture = DIAMOND
	diamond.modulate = UiStyle.GOLD
	diamond.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	diamond.custom_minimum_size = Vector2(12, 12)
	diamond.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(diamond)
	head.add_child(_term_label(UiLabel.translate(key), UiStyle.SERIF, 22, GOLD_TEXT))
	return head


## "加成"：数变了的原因，一个来源一行（CardTags.explain）：左边来源的名字和"×几"，右边这一行的几种加成（浅紫，"、"隔开）；
## 没生效的那种灰字，后面写"没生效"，整行都没生效时名字也灰。角色带着的装备的标签在一行小字"装备 xx"下面（角色自己没有标签时也有；
## character 为假是单独的装备，不写）；倍数排在最后。
## 附加的那种是没有底板的按钮（Attach），点了在这一行下面展开、收起"附加"的说明（AttachDesc）
func _bonus(reasons: Array, shown_equip: String, character: bool) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.add_child(section_head("ui.detail.bonus"))
	var dim := Color(1, 1, 1, 0.42)
	var captioned := false
	for reason in reasons:
		if reason.group == "equip" and not captioned and character:
			column.add_child(_label(tr("ui.detail.bonus_equip") % CardDB.card_name(shown_equip), UiStyle.SANS_MEDIUM, 22, Color(1, 1, 1, 0.6)))
			captioned = true
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var active: bool = reason.parts.any(func(part): return part.active)
		var name_label := _label(reason.name + ("  ×%d" % reason.times if reason.times else ""), UiStyle.SANS_MEDIUM, 25, Color(1, 1, 1, 0.92) if active else dim)
		name_label.custom_minimum_size.x = KEY_WIDTH * 2.2
		name_label.size_flags_vertical = SIZE_SHRINK_BEGIN
		row.add_child(name_label)
		var parts := HFlowContainer.new()
		parts.add_theme_constant_override("h_separation", 0)
		parts.custom_minimum_size.x = _right_width() - 18 - KEY_WIDTH * 2.2
		var desc: Label = null
		if reason.parts.any(func(part): return part.attach):
			desc = _label(tr("ui.detail.term") % [tr("keyword." + CardTags.ATTACH), tr("keyword_desc." + CardTags.ATTACH)], UiStyle.SANS, 22, Color(1, 1, 1, 0.72))
			desc.name = "AttachDesc"
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.custom_minimum_size.x = _right_width() - 18 - KEY_WIDTH * 2.2
			desc.visible = false
		for i in reason.parts.size():
			var part: Dictionary = reason.parts[i]
			var text: String = part.text + (tr("ui.card.separator") if i < reason.parts.size() - 1 and part.active else "")
			var color: Color = CardFace.CHANGED_SPECIAL if part.active else dim
			if part.attach:
				parts.add_child(_attach_button(text, color, desc))
			else:
				parts.add_child(_label(text, UiStyle.SANS_BOLD, 25, color))
			if not part.active:
				var note := _label(" " + tr("ui.detail.bonus_inactive") + (tr("ui.card.separator") if i < reason.parts.size() - 1 else ""),
					UiStyle.SANS_MEDIUM, 21, dim)
				note.name = "Inactive"
				parts.add_child(note)
		row.add_child(parts)
		column.add_child(row)
		if desc:
			var indent := MarginContainer.new()
			indent.add_theme_constant_override("margin_left", roundi(KEY_WIDTH * 2.2 + 18))
			indent.add_child(desc)
			column.add_child(indent)
	return column


## 附加的那种加成：没有底板的按钮，点了展开、收起"附加"的说明 desc
func _attach_button(text: String, color: Color, desc: Label) -> Button:
	var button := Button.new()
	button.name = "Attach"
	button.theme_type_variation = &"PlainButton"
	button.text = text
	button.add_theme_font_override("font", UiStyle.SANS_BOLD)
	button.add_theme_font_size_override("font_size", 25)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, color.lightened(0.25) if state == "font_hover_color" else color)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(func(): desc.visible = not desc.visible)
	return button


## 一条说明：左边是时机（图标加名称）、基础技能方块或特殊技能，右边是说明，下面一条细线
func _term(term: Array) -> Control:
	return term_row(term, _right_width())


## 一条说明（细看面板、关卡开场的框共用）：term 是 [类型, id, 数值]（terms），width 是这一行的宽
static func term_row(term: Array, width: float) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(Dialog.gap(14))
	box.add_child(row)
	box.add_child(Dialog.gap(14))
	var line := ColorRect.new()
	line.color = Color(UiStyle.GOLD, 0.18)
	line.custom_minimum_size.y = 1
	box.add_child(line)

	var key := HBoxContainer.new()
	key.custom_minimum_size.x = KEY_WIDTH
	key.add_theme_constant_override("separation", 6)
	key.size_flags_vertical = SIZE_SHRINK_BEGIN
	var description := ""
	var amount = term[2].get("amount") if term[2] is Dictionary else term[2]
	match term[0]:
		"timing":
			var color: Color = CardFace.TIMING_COLORS[term[1]]
			var icon := TextureRect.new()
			icon.texture = load("res://assets/ui/icons/%s.png" % term[1])
			icon.modulate = color
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.custom_minimum_size = Vector2(28, 28)
			icon.size_flags_vertical = SIZE_SHRINK_CENTER
			key.add_child(icon)
			key.add_child(_term_label(UiLabel.translate("timing." + term[1]), UiStyle.SANS_BOLD, 26, color))
			description = UiLabel.translate("timing_desc." + term[1])
		"base":
			key.add_child(Chip.new([UiLabel.translate("keyword." + term[1]), str(term[2]), CardFace.CHIP_COLORS[term[1]], false], 24))
			description = UiLabel.translate("keyword_desc." + term[1]).replace("N", str(amount))
		"special":
			key.add_child(_term_label(load_card.one_skill_text(term[1], term[2]), UiStyle.SANS_BOLD, 26, Color.WHITE))
			description = UiLabel.translate("keyword_desc." + term[1])
			if amount != null:
				description = description.replace("N", str(amount))
	row.add_child(key)
	var text := _term_label(description, UiStyle.SANS, 27, Color(1, 1, 1, 0.92))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# 自动换行的字要先定宽，第一帧的高度才对
	text.custom_minimum_size.x = width - 18 - maxf(KEY_WIDTH, key.get_combined_minimum_size().x)
	row.add_child(text)
	return box


static func _term_label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := UiLabel.make(text, font, font_size, color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


## 右下角的动作按钮，靠右排开；按钮多时窄一点，不超出右边一列
func _actions() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var gap := 40.0 if actions.size() < 3 else 24.0
	row.add_theme_constant_override("separation", gap)
	var width := minf(240, floorf((_right_width() - gap * (actions.size() - 1)) / actions.size()))
	for action in actions:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		var button := UiButton.make(action.text, &"PrimaryButton" if action.primary else &"", Vector2(width, 84), 32)
		button.disabled = action.disabled
		button.pressed.connect(func():
			close()
			action.on_press.call())
		column.add_child(button)
		if action.note:
			var note := Label.new()
			note.theme_type_variation = &"HintLabel"
			note.text = action.note
			note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			column.add_child(note)
		row.add_child(column)
	return row


# ---------- 皮肤 ----------

## 大卡和左右两个箭头
func _skin_row(big_holder: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", SKIN_ARROW_GAP)
	for step in [-1, 1]:
		var arrow := HitButton.make(BACK_ICON if step < 0 else FORWARD_ICON, SKIN_ARROW)
		arrow.name = "SkinPrev" if step < 0 else "SkinNext"
		arrow.size_flags_vertical = SIZE_SHRINK_CENTER
		arrow.pressed.connect(func(): set_skin(skin_index + step))
		row.add_child(arrow)
		if step < 0:
			row.add_child(big_holder)
	return row


## 大卡下面：皮肤的名字和品质（原版只写"原版"），"第几张 / 共几张"
func _fill_skin_caption() -> void:
	for child in _skin_caption.get_children():
		_skin_caption.remove_child(child)
		child.queue_free()
	var id := shown_skin()
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 12)
	if id == "":
		line.add_child(_label(tr("ui.detail.original"), UiStyle.SERIF_HEAVY, 28, GOLD_TEXT))
	else:
		var quality: String = SkinDB.skin(id).quality
		var color := SkinTile.quality_color(quality)
		var name_label := _label(SkinDB.series_name(id), UiStyle.SERIF_HEAVY, 28, color)
		name_label.name = "SkinName"
		line.add_child(name_label)
		var tag := _label(SkinDB.quality_name(quality), UiStyle.SANS_BOLD, 18, color)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(color, 0.14)
		box.border_color = Color(color, 0.8)
		box.set_border_width_all(1)
		box.set_corner_radius_all(4)
		box.content_margin_left = 8
		box.content_margin_right = 8
		box.content_margin_top = 1
		box.content_margin_bottom = 1
		tag.add_theme_stylebox_override("normal", box)
		tag.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(tag)
	_skin_caption.add_child(line)
	var count := _label(tr("ui.detail.skin_index") % [skin_index + 1, skins.size()], UiStyle.SANS_MEDIUM, 20, Color(1, 1, 1, 0.55))
	count.name = "SkinIndex"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skin_caption.add_child(count)


## 右下角皮肤的按钮：用着的灰的"使用中"；有了的（和原版）"使用"；能买的钻石和价格（不够时灰着）；要达成条件的一行灰字写条件
func _skin_action() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "SkinAction"
	row.alignment = BoxContainer.ALIGNMENT_END
	var card := skin_card()
	var id := shown_skin()
	var button_size := Vector2(240, 84)
	if GameSettings.dev_mode and id != "":
		var owned := SkinDB.owns(id)
		var debug := UiButton.make("ui.detail.skin_debug_take" if owned else "ui.detail.skin_debug_give", &"", Vector2(150, 84), 26)
		debug.name = "SkinDebug"
		debug.pressed.connect(func():
			if owned:
				SaveData.remove_skin(id)
			else:
				SaveData.add_skins([id])
			skins_changed.emit()
			_render())
		row.add_child(debug)
		row.add_theme_constant_override("separation", 12)
	if id == SkinDB.using(card):
		var using := UiButton.make("ui.detail.skin_using", &"", button_size, 32)
		using.disabled = true
		row.add_child(using)
	elif SkinDB.can_use(card, id):
		var use := UiButton.make("ui.detail.skin_use", &"PrimaryButton", button_size, 32)
		use.pressed.connect(func():
			SkinDB.use(card, id)
			skins_changed.emit()
			_render())
		row.add_child(use)
	elif SkinDB.price(id) > 0:
		var buy := UiButton.make(str(SkinDB.price(id)), &"PrimaryButton", button_size, 34)
		buy.icon = GEM
		buy.add_theme_constant_override("icon_max_width", 40)
		buy.disabled = SkinDB.can_buy(id) == "poor"
		buy.pressed.connect(_confirm_buy.bind(id))
		row.add_child(buy)
	else:
		var lock := TextureRect.new()
		lock.texture = SkinTile.LOCK
		lock.modulate = Color(1, 1, 1, 0.45)
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.custom_minimum_size = Vector2(26, 26)
		lock.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(lock)
		row.add_theme_constant_override("separation", 10)
		var note := _label(SkinTile.unlock_text(id), UiStyle.SANS_MEDIUM, 26, Color(1, 1, 1, 0.5))
		note.name = "Unlock"
		note.custom_minimum_size.y = button_size.y
		row.add_child(note)
	for child in row.get_children():
		if child is UiButton:
			child.touch_hit = true
	return row


## 买一张皮肤：确认一次（花钻石算要紧的），买了刷新（不自动换上）
func _confirm_buy(id: String) -> void:
	var dialog := Dialog.confirm(self, tr("ui.detail.skin_buy_title") % SkinDB.full_name(id), tr("ui.detail.skin_buy_text") % SkinDB.price(id),
		"ui.detail.skin_buy", false, GEM)
	Audio.quiet(dialog.ok_button)
	if await dialog.closed and SkinDB.buy(id):
		Audio.play("coin_buy")
		skins_changed.emit()
		_render()


# ---------- 说明的内容 ----------

## 时机（包括带时机的特殊技能的时机）、基础技能、特殊技能，按显示顺序：[类型, id, 数值]。
## 描述型特殊技能卡面上已经是整句，不列
static func terms(timings: Array, base: Dictionary, specials: Dictionary) -> Array:
	var all_timings := timings.duplicate()
	for value in specials.values():
		if value is Dictionary and value.has("timings"):
			all_timings.append_array(value.timings)
	var result := []
	for timing in CardDB.TIMINGS.filter(func(t): return t in all_timings):
		result.append(["timing", timing, null])
	for skill in CardDB.sorted_skills(base):
		result.append(["base", skill, base[skill]])
	for skill in CardDB.sorted_skills(specials):
		if skill not in CardDB.DESCRIPTIVE_SPECIALS:
			result.append(["special", skill, specials[skill]])
	return result


## 一张卡（卡面上印的）用到的：两格的时机合起来，两格同名的基础技能相加
static func card_terms(data: Dictionary) -> Array:
	var timings := []
	for slot in CardDB.TIMING_SLOTS:
		if data.get(slot) is Array:
			timings.append_array(data[slot])
	var base := {}
	for slot in CardDB.SKILL_SLOTS:
		if data.get(slot) is Dictionary:
			for skill in data[slot]:
				base[skill] = base.get(skill, 0) + data[slot][skill]
	return terms(timings, base, data.special_skills if data.get("special_skills") is Dictionary else {})


# ---------- 工具 ----------

func _holder(face: CardFace) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = face.get_size()
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = SIZE_SHRINK_CENTER
	face.position = face.get_size() / 2
	holder.add_child(face)
	return holder


func _label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


## 一个基础技能方块（和卡面上的一样）
class Chip extends Control:
	var chip: Array
	var px: int

	func _init(chip_: Array, px_: int) -> void:
		chip = chip_
		px = px_
		custom_minimum_size = Vector2(CardFace.chip_width(chip, px), roundf(px * 1.5))
		size_flags_vertical = SIZE_SHRINK_CENTER

	func _draw() -> void:
		CardFace.draw_chip(self, chip, Rect2(Vector2.ZERO, size), px)
