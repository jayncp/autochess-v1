class_name FoeRow
extends HBoxContainer
## 备战页面战斗区上面一行：这一回合的对手（docs/design/ui.md 6.8，样稿 mockups/adventure/build_states_*.png）。
## - 还没选：两个对手各自赢了给的卡包，"赢了给 A 或 B"，强的卡包旁边是另给的金币（金币加数字）；精英、首领的回合（只有一个）是
##   "精英""首领"的小标签、"赢了给"和精英的图标、通关的王冠；
## - 选了：一块圆角的牌子（强弱的小标签、阵容的头像叠着排，按对手的看法画：seen）→ 赢了给的卡包和金币（精英是精英的图标，首领是王冠）。
##   普通是钢蓝，强敌、精英、首领是暗红。
## 整行能点（pressed）：选了之后是查看对手，没选时打开选对手的那一层（有东西没选完时那一层只能看）；这一局结束了（disabled）没有反应。
## 点击范围是内容的范围，手机上扩到 110 高（往上、往下各伸多少由页面按旁边的按钮定：hit_up、hit_down）、至少 110 宽。
## 数都问 AdventureRun（show_run），这里只排。

signal pressed

## 卡包的图、头像的直径（PC、手机）
const PACK := {false: 60.0, true: 72.0}
const PORTRAIT := {false: 34.0, true: 40.0}
## 对手的看法的图标（全部可见的没有）和它们的颜色：选对手那一层的"顺序未知"、对局记录、选难度
const VIEW_ICONS := {"half": preload("res://assets/ui/icons/view_half.png"), "equip": preload("res://assets/ui/icons/view_equip.png"),
	"order": preload("res://assets/ui/icons/view_order.png")}
const VIEW_TINT := Color("b9c4e6")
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
		add_child(TierBadge.make(true, 18, false, TierBadge.special_of(run.foes[0])))
		add_child(_text("ui.adventure.win_gives"))
		add_child(reward_image(run.foes[0], PACK[touch]))
		return
	if run.picked < 0:
		add_child(_text("ui.adventure.win_gives"))
		add_child(pack_image(run.foes[0].pack, PACK[touch]))
		_add_gold(run.foes[0])
		add_child(_text("ui.adventure.or"))
		add_child(pack_image(run.foes[1].pack, PACK[touch]))
		_add_gold(run.foes[1])
		return
	var foe: Dictionary = run.foes[run.picked]
	var pill := PanelContainer.new()
	pill.mouse_filter = MOUSE_FILTER_IGNORE
	var style: Dictionary = TierBadge.STYLES[bool(foe.strong)]
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.016, 0.024, 0.063, 0.78)
	box.set_corner_radius_all(30)
	box.border_color = style.line
	box.set_border_width_all(2)
	box.content_margin_left = 5
	box.content_margin_right = 12
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	if foe.strong:
		box.shadow_color = style.glow
		box.shadow_size = 10
	pill.add_theme_stylebox_override("panel", box)
	var inside := HBoxContainer.new()
	inside.mouse_filter = MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 6)
	inside.add_child(TierBadge.make(bool(foe.strong), 18, false, TierBadge.special_of(foe)))
	var units := HBoxContainer.new()
	units.mouse_filter = MOUSE_FILTER_IGNORE
	var lineup := seen(foe)
	var size_: float = PORTRAIT[touch]
	# 头像叠着排：放不下时叠得紧一点（另给金币时让出金币的宽）
	var gold := gold_tag(foe)
	var free_w: float = room - PACK[touch] - 40 - 80 - (gold.custom_minimum_size.x if gold else 0.0)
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
	add_child(reward_image(foe, PACK[touch]))
	if gold:
		add_child(gold)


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


## 赢了另给的金币（金币加数字），没有（弱的、精英）是 null
static func gold_tag(foe: Dictionary, dim := false) -> Control:
	var touch: bool = global_var.touch
	return Coin.tag(int(foe.gold), COIN[touch], COIN_FONT[touch], dim) if int(foe.get("gold", 0)) > 0 else null


func _add_gold(foe: Dictionary) -> void:
	var gold := gold_tag(foe)
	if gold:
		add_child(gold)


## 一个对手赢了给的：卡包的图，精英是事件的图标，首领是通关的王冠
static func reward_image(foe: Dictionary, size: float) -> TextureRect:
	var image := pack_image(foe.pack, size)
	image.texture = reward_texture(foe)
	return image


## 同上，只要贴图（对局记录的页面用）
static func reward_texture(foe: Dictionary) -> Texture2D:
	if foe.get("boss", false):
		return RunLook.icon_of("round_final")
	return EventCard.icon(foe.elite) if foe.get("elite", "") != "" else CardArt.item_art(foe.get("pack", ""))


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


func _text(key: String) -> Label:
	var label := UiLabel.make(key, UiStyle.SANS_MEDIUM, 20, Color(1, 0.94, 0.84, 0.7))
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	return label
