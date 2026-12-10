class_name UnitPortrait
extends Control
## 阵容里的一个单位（关卡详情的敌方阵容用）：角色是圆形头像，装备是完整压在左下角的小圆（和卡面上装备框的位置一致），
## 右上角标位置号，下面写角色名。底色、圈的颜色和卡面一致（种族色背景，圈随星级）。
## 头像（head）、装备圈（ring）可以各自接上快看和点击；它们的 mouse_filter 是 PASS，放在滚动区域里拖动照样能滚。
## 未知的角色、装备（id 是 CardFace.UNKNOWN）：灰蓝底、灰圈，里面一个问号，名字写"未知"。
## 觉醒牌的头像盖着和卡面一样的流金蒙版（CardFace 的 card_gild 着色器，按 GILD_CARD 那么大的一块圆画）。
## 只要圆头像（冒险模式对手那一行、选对手的我方、结算页、入口）用 small：没有位置号和名字，装备的小圆压在左下角。
## 能点开细看的圆头像（选对手的我方、结算页、对局记录的列表和一局的页面）用 unit：一个单位一个点击区域，点一下是角色带着装备的细看，没有快看。

const SIZE := 120.0  ## 头像直径
const EQUIP_SIZE := 62.0
const WIDTH := 128.0
const BADGE := 32.0  ## 位置号的圆
const SANS_BOLD := preload("res://assets/fonts/sans_bold.tres")
const GOLD := Color("ffd98a")
## 流金蒙版按多大的卡画（着色器的 card，单位同卡面）：头像比卡小得多，按小一些的卡画，金光和光点才看得出
const GILD_CARD := 150.0

var card_id := ""
var equip_id := ""
## 角色的圆头像；装备的小圆（没带装备时为 null）
var head: Control
var ring: Control


func _init(card_id_: String, equip_id_: String, number: int) -> void:
	card_id = card_id_
	equip_id = equip_id_
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, SIZE + 44)
	head = circle(card_id, true, Vector2((WIDTH - SIZE) / 2, 0), SIZE, 3)
	add_child(head)
	if equip_id:
		ring = circle(equip_id, false, Vector2(-14, 70), EQUIP_SIZE, 2.5)
		add_child(ring)
	var badge := Control.new()
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.position = Vector2(WIDTH - BADGE + 8, -10)
	badge.size = Vector2(BADGE, BADGE)
	badge.draw.connect(_draw_badge.bind(badge, number))
	add_child(badge)
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = tr("ui.card.unknown") if card_id == CardFace.UNKNOWN else CardDB.card_name(card_id)
	label.add_theme_font_override("font", SANS_BOLD)
	label.add_theme_font_size_override("font_size", 21)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(-20, SIZE + 6)
	label.size = Vector2(WIDTH + 40, 30)
	add_child(label)


## 只有圆头像：直径 size，装备的小圆（一半大）压在左下角；不接收输入。认不得的卡（旧版本的对局记录）画成未知的牌
static func small(card_id_: String, equip_id_: String, size: float) -> Control:
	card_id_ = _known(card_id_)
	equip_id_ = _known(equip_id_)
	var box := Control.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2.ONE * size
	var line := maxf(1.5, size / 40)
	box.add_child(circle(card_id_, true, Vector2.ZERO, size, line))
	if equip_id_:
		var e := size * 0.5
		box.add_child(circle(equip_id_, false, Vector2(-size * 0.1, size - e + size * 0.08), e, line * 0.8))
	for child in box.get_children():
		child.mouse_filter = MOUSE_FILTER_IGNORE
	return box


## 能点开细看的圆头像（同 small）：unit 是 BattleSim 的格式 [角色, 装备, 角色的标签, 装备的标签]（标签可以不给）。
## 整个头像是一个点击区域，只有点一下（没怎么动）：打开"角色带着装备"的细看面板（开在 parent 上），带着加成的标签（认得的）；
## 未知的牌点了抖一下。没有快看（小圆悬停放大挡着看，用户定的）。mouse_filter 是 PASS：放在滚动区域里拖动照样能滚
static func unit(unit_: Array, size: float, parent: Node) -> Control:
	var box := small(unit_[0], unit_[1], size)
	var card := _known(unit_[0])
	var equip := _known(unit_[1])
	var tags := {"card": [], "equip": []}
	for i in [2, 3]:
		if unit_.size() > i:
			tags[["card", "equip"][i - 2]] = unit_[i].filter(func(tag): return CardTags.known(tag))
	box.mouse_filter = MOUSE_FILTER_PASS
	box.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	box.set_meta("unit", unit_)
	var press := {}
	box.gui_input.connect(func(event: InputEvent):
		if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			return
		if event.pressed:
			press["at"] = event.global_position
		elif press.has("at"):
			var moved: bool = event.global_position.distance_to(press.at) > CardPeek.TAP_DISTANCE
			press.clear()
			if not moved and CardDetail.open(parent, card, equip, {"tags": tags}) == null:
				CardDetail.shake(box))
	return box


## 认不得的卡（旧版本的对局记录）换成未知的牌；空的、已经是未知的照旧
static func _known(id: String) -> String:
	return id if id == "" or id == CardFace.UNKNOWN or CardDB.has(id) else CardFace.UNKNOWN


## 一个圆：外圈（星级色加黑边），里面是卡面同款背景和卡图（裁成圆形）；还没有卡图时淡显种族图标或虚线六边形；未知的牌是问号
static func circle(id: String, is_character: bool, at: Vector2, size: float, ring: float) -> Control:
	var unknown := id == CardFace.UNKNOWN
	var main := {"star": 1} if unknown else CardDB.card(id)
	var character := main if is_character and not unknown else {}
	var equipment := main if not is_character and not unknown else {}
	var holder := Control.new()
	holder.mouse_filter = MOUSE_FILTER_PASS
	holder.position = at
	holder.size = Vector2(size, size)
	holder.draw.connect(func():
		holder.draw_circle(holder.size / 2, size / 2 + ring + 2, Color.BLACK, true, -1, true)
		holder.draw_circle(holder.size / 2, size / 2 + ring, CardFace.TIER_LINE[main.star], true, -1, true))
	var background := ColorRect.new()
	background.mouse_filter = MOUSE_FILTER_IGNORE
	background.size = holder.size
	background.material = ShaderMaterial.new()
	if unknown:
		CardFace.apply_unknown_background(background.material, background.size, size / 2)
	else:
		CardFace.apply_background(background.material, character, equipment, background.size, size / 2)
	background.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	holder.add_child(background)
	var texture: Texture2D = null if unknown else CardFace.art(main.id)
	if unknown:
		var mark := Control.new()
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		mark.size = holder.size
		mark.draw.connect(func(): _draw_unknown(mark, size))
		background.add_child(mark)
	elif texture:
		var image := TextureRect.new()
		image.mouse_filter = MOUSE_FILTER_IGNORE
		image.texture = texture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# 角色：靠上留一点空，脚可以被圆裁掉；装备：整件放进圆里
		image.position = Vector2(0, size * 0.08) if character else Vector2.ONE * size * 0.1
		image.size = Vector2(size, size * 0.92) if character else Vector2.ONE * size * 0.8
		background.add_child(image)
	else:
		var placeholder := Control.new()
		placeholder.mouse_filter = MOUSE_FILTER_IGNORE
		placeholder.size = holder.size
		placeholder.draw.connect(func(): CardFace.draw_placeholder(placeholder, main, placeholder.size / 2, size * 0.6))
		background.add_child(placeholder)
	if character and CardDB.is_awakened(main.id):
		var gild := ColorRect.new()
		gild.mouse_filter = MOUSE_FILTER_IGNORE
		gild.size = holder.size
		gild.material = ShaderMaterial.new()
		gild.material.shader = CardFace.GILD_SHADER
		gild.material.set_shader_parameter("size", holder.size)
		gild.material.set_shader_parameter("card", Vector2.ONE * GILD_CARD)
		gild.material.set_shader_parameter("radius", GILD_CARD / 2)
		background.add_child(gild)
	return holder


## 未知的牌：圆里一个问号（带黑边）
static func _draw_unknown(canvas: Control, size: float) -> void:
	var font := CardFace.SERIF
	var font_size := roundi(size * 0.62)
	var width := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(size / 2 - width / 2, size / 2 + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2)
	canvas.draw_string_outline(font, at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(2, roundi(size / 24)), Color.BLACK)
	canvas.draw_string(font, at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, CardFace.UNKNOWN_MARK)


## 位置号：深色圆、金边加黑边、白字
func _draw_badge(canvas: Control, number: int) -> void:
	var center := canvas.size / 2
	var r := BADGE / 2
	canvas.draw_circle(center, r + 3, Color.BLACK, true, -1, true)
	canvas.draw_circle(center, r + 1.5, GOLD, true, -1, true)
	canvas.draw_circle(center, r, Color("2a1d10"), true, -1, true)
	var text := str(number)
	var width := SANS_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var baseline := center.y + (SANS_BOLD.get_ascent(18) - SANS_BOLD.get_descent(18)) / 2
	canvas.draw_string(SANS_BOLD, Vector2(center.x - width / 2, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
