class_name FoeRow
extends HBoxContainer
## 备战页面战斗区上面一行：这一回合的对手（docs/design/ui.md 6.8，样稿 mockups/adventure/build_states_*.png）。
## 奖励按 offer 画（问 AdventureRun.payout）：弱的只有卡包（输赢都给）；强的卡包左上角盖一个"胜"的小印章、后面另给的金币；
## 精英是盖着"胜"的精英的图标，首领是盖着"胜"的通关的王冠。
## - 还没选：两个对手的奖励，"A 或 B"；精英、首领的回合（只有一个）是"精英""首领"的小标签和它的奖励；
## - 选了：一块圆角的牌子（强弱的小标签、阵容的头像叠着排，按对手的看法画：seen）→ 它的奖励。
##   普通是钢蓝，强敌、精英、首领是暗红。
## 整行能点（pressed）：选了之后是查看对手，没选时打开选对手的那一层（有东西没选完时那一层只能看）；这一局结束了（disabled）没有反应。
## 点击范围是内容的范围，手机上扩到 110 高（往上、往下各伸多少由页面按旁边的按钮定：hit_up、hit_down）、至少 110 宽。
## 数都问 AdventureRun（show_run），这里只排。

signal pressed

## 卡包的图、头像的直径（PC、手机）
const PACK := {false: 60.0, true: 72.0}
const PORTRAIT := {false: 34.0, true: 40.0}
## 对手的看法的图标（全部可见的没有）和它们的颜色："顺序未知"的牌子、对局记录、选难度
const VIEW_ICONS := {"half": preload("res://assets/ui/icons/view_half.png"), "equip": preload("res://assets/ui/icons/view_equip.png"),
	"order": preload("res://assets/ui/icons/view_order.png")}
const VIEW_TINT := Color("b9c4e6")
## "顺序未知"的琥珀色（牌子的底、对方一排的斜纹和虚线框），牌子上的字和边
const ORDER_COLOR := Color("ffb84a")
const ORDER_TEXT := Color("2a1800")
## 金币的半径、数字的字号（PC、手机）
const COIN := {false: 11.0, true: 13.0}
const COIN_FONT := {false: 22, true: 26}

## 一共能占多宽（头像多时叠得紧一点）
var room := 340.0
var disabled := false:
	set(value):
		disabled = value
		mouse_default_cursor_shape = CURSOR_ARROW if value else CURSOR_POINTING_HAND
		queue_redraw()
## 点击范围往上、往下多伸出的距离（手机上由页面给；PC 是 0）
var hit_up := 0.0
var hit_down := 0.0
## 现在摆的是哪一回合、选了哪个、哪几个对手（变了才重新摆）
var _key := ""
var _pressing := false
var _hover := false


func _init() -> void:
	alignment = ALIGNMENT_CENTER
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	add_theme_constant_override("separation", 8)
	mouse_entered.connect(func():
		_hover = true
		queue_redraw())
	mouse_exited.connect(func():
		_hover = false
		queue_redraw())


## 点击范围（本身的坐标）：内容的范围，上下按 hit_up、hit_down 伸出去，手机上不窄于 110
func hit_rect() -> Rect2:
	var content := Rect2()
	for child in get_children():
		if child is Control and child.visible:
			content = child.get_rect() if content.size == Vector2.ZERO else content.merge(child.get_rect())
	var rect := Rect2(content.position.x, content.position.y - hit_up, content.size.x, content.size.y + hit_up + hit_down)
	if global_var.touch and rect.size.x < HitButton.HIT:
		rect = rect.grow_individual((HitButton.HIT - rect.size.x) / 2, 0, (HitButton.HIT - rect.size.x) / 2, 0)
	return rect


func _has_point(point: Vector2) -> bool:
	return hit_rect().has_point(point)


## 像按钮一样：按下再在里面松开算点了一下
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if event.pressed:
		_pressing = not disabled
	elif _pressing:
		_pressing = false
		if not disabled and _has_point(event.position):
			Audio.play("click")
			pressed.emit()


## PC 悬停：内容后面一层淡淡的底，表示能点
func _draw() -> void:
	if disabled or not _hover or global_var.touch:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = Color(1, 0.94, 0.8, 0.08)
	box.set_corner_radius_all(14)
	var rect := hit_rect()
	draw_style_box(box, Rect2(rect.position.x - 6, rect.position.y + hit_up - 4, rect.size.x + 12, rect.size.y - hit_up - hit_down + 8))


## 按这一回合的对手摆（回合、选了哪个、对手都没变就不动）
func show_run(run: AdventureRun) -> void:
	var key := var_to_str([run.player.turn, run.picked, run.foes])
	if key == _key:
		return
	_key = key
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var touch: bool = global_var.touch
	custom_minimum_size.y = PACK[touch]
	if run.picked < 0 and run.foes.size() == 1:
		add_child(TierBadge.make(AdventureRun.foe_kind(run.foes[0]), 18, false))
		_add_all(offer(run, run.foes[0], PACK[touch]))
		return
	if run.picked < 0:
		_add_all(offer(run, run.foes[0], PACK[touch]))
		add_child(_text("ui.adventure.or"))
		_add_all(offer(run, run.foes[1], PACK[touch]))
		return
	var foe: Dictionary = run.foes[run.picked]
	var kind := AdventureRun.foe_kind(foe)
	var pill := PanelContainer.new()
	pill.mouse_filter = MOUSE_FILTER_IGNORE
	var style := TierBadge.style_of(kind)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.016, 0.024, 0.063, 0.78)
	box.set_corner_radius_all(30)
	box.border_color = style.line
	box.set_border_width_all(2)
	box.content_margin_left = 5
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	if kind != "weak":
		box.shadow_color = style.glow
		box.shadow_size = 10
	pill.add_theme_stylebox_override("panel", box)
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 6)
	inside.add_child(TierBadge.make(kind, 18, false))
	var units := HBoxContainer.new()
	units.mouse_filter = MOUSE_FILTER_IGNORE
	var lineup := seen(foe)
	var size_: float = PORTRAIT[touch]
	# 头像叠着排：放不下时叠得紧一点（让出后面奖励的宽）
	var reward := offer(run, foe, PACK[touch])
	var reward_w := 0.0
	for item in reward:
		reward_w += item.custom_minimum_size.x
	var free_w: float = room - reward_w - 40 - 80
	var step := clampf((free_w - size_) / maxf(1, lineup.size() - 1), size_ * 0.45, size_ - 7)
	units.add_theme_constant_override("separation", int(step - size_))
	for unit in lineup:
		units.add_child(UnitPortrait.small(unit[0], unit[1], size_))
	inside.add_child(units)
	pill.add_child(inside)
	add_child(pill)
	var arrow := Control.new()
	arrow.mouse_filter = MOUSE_FILTER_IGNORE
	arrow.custom_minimum_size = Vector2(14, 20)
	arrow.size_flags_vertical = SIZE_SHRINK_CENTER
	arrow.draw.connect(func(): arrow.draw_colored_polygon(PackedVector2Array([Vector2(1, 1), Vector2(13, 10), Vector2(1, 19)]), UiStyle.GOLD))
	add_child(arrow)
	_add_all(reward)


## 玩家看得到的阵容（按对手的看法 view，docs/design/adventure.md 第 8 节），同 AdventureRun.lineup_of 的格式，看不到的 id 写
## CardFace.UNKNOWN：前一半（half）是前 ceil(N/2) 个照常、后面的角色和装备都未知（人数看得出来）；装备未知（equip）是带着的装备
## 未知；顺序未知（order）按打乱的顺序摆；全部（all）照原样。战斗里、战斗后、对局记录里看得到全部，不用这个
static func seen(foe: Dictionary) -> Array:
	var lineup := AdventureRun.lineup_of(foe.code)
	match foe.view:
		"half":
			var shown := ceili(lineup.size() / 2.0)
			for k in range(shown, lineup.size()):
				lineup[k] = [CardFace.UNKNOWN, ""]
		"equip":
			for unit in lineup:
				if unit[1] != "":
					unit[1] = CardFace.UNKNOWN
		"order":
			return foe.order.map(func(k): return lineup[k])
	return lineup


## 一个对手预告的奖励（选对手那一层、对手那一行）：赢了给的（AdventureRun.payout）的图（reward_image）和另给的金币；
## 赢了才给的（强的、精英、首领；弱的输赢都给，不盖）图的左上角盖一个"胜"的小印章（win_mark，不占宽）。
## size 是图的边长。按先后返回几个控件：图，有金币时再加金币
static func offer(run: AdventureRun, foe: Dictionary, size: float) -> Array:
	var image := reward_image(foe, size)
	if AdventureRun.foe_kind(foe) != "weak":
		var mark := win_mark(size * 0.4)
		mark.position = Vector2(-size * 0.12, -size * 0.08)
		mark.size = mark.custom_minimum_size
		image.add_child(mark)
	var items := [image]
	var gold := gold_tag(int(run.payout(foe, "win").gold))
	if gold:
		items.append(gold)
	return items


## "胜"的小标记：后面的奖励没赢就拿不到（暗红的圆、金边、金字）；d 是直径
static func win_mark(d: float) -> Control:
	var mark := Control.new()
	mark.name = "WinMark"
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.custom_minimum_size = Vector2(d, d)
	mark.size_flags_vertical = SIZE_SHRINK_CENTER
	var text := TranslationServer.translate("ui.adventure.win_mark")
	mark.draw.connect(func():
		var c := mark.size / 2
		var r := minf(mark.size.x, mark.size.y) / 2
		mark.draw_circle(c, r, Color("8c1c2e"))
		mark.draw_arc(c, r - 1, 0, TAU, 40, UiStyle.GOLD, maxf(1.5, r * 0.1), true)
		UiDraw.centered(mark, UiStyle.SERIF_HEAVY, text, c, roundi(r * 1.15), UiStyle.GOLD))
	return mark


## 另给的金币（金币加数字），amount 不大于 0 是 null；dim 是灰掉的（没拿到）
static func gold_tag(amount: int, dim := false) -> Control:
	var touch: bool = global_var.touch
	return Coin.tag(amount, COIN[touch], COIN_FONT[touch], dim) if amount > 0 else null


## 一个对手带着的奖励的图：卡包，精英是事件的图标，首领是通关的王冠；size 见方
static func reward_image(foe: Dictionary, size: float) -> TextureRect:
	var image := pack_image(foe.pack, size)
	image.texture = reward_texture(foe)
	return image


## 同上，只要贴图（对局记录的页面用）
static func reward_texture(foe: Dictionary) -> Texture2D:
	match AdventureRun.foe_kind(foe):
		"boss":
			return RunLook.icon_of("round_final")
		"elite":
			return EventCard.icon(foe.elite)
	return CardArt.item_art(foe.pack)


## 卡包的图（效果牌的卡图），size 见方
static func pack_image(id: String, size: float) -> TextureRect:
	var image := TextureRect.new()
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.texture = CardArt.item_art(id)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * size
	image.size_flags_vertical = SIZE_SHRINK_CENTER
	return image


## "顺序未知"：实心的琥珀色牌子，打乱的图标加字（收起商店后的对方一排、选对手那一层）
static func order_tag() -> PanelContainer:
	var tag := PanelContainer.new()
	tag.name = "OrderTag"
	tag.mouse_filter = MOUSE_FILTER_IGNORE
	tag.size_flags_vertical = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = ORDER_COLOR
	box.set_corner_radius_all(18)
	box.border_color = ORDER_TEXT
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
	icon.texture = VIEW_ICONS.order
	icon.modulate = ORDER_TEXT
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(24, 24)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(icon)
	row.add_child(UiLabel.make("ui.difficulty.view_order", UiStyle.SERIF_HEAVY, 21, ORDER_TEXT))
	tag.add_child(row)
	return tag


func _add_all(items: Array) -> void:
	for item in items:
		add_child(item)


func _text(key: String) -> Label:
	var label := UiLabel.make(key, UiStyle.SANS_MEDIUM, 20, Color(1, 0.94, 0.84, 0.7))
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	return label
