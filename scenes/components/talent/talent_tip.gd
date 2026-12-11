class_name TalentTip
## 天赋的小牌子（左下角的牌子上悬停的、对局记录里一局的页面上点开的）：深色的底、淡金的边，一条一行（徽章和说明）；
## 左边一个尖角指着它说的那个东西（point_left）。弹出来的东西摆在旁边（beside，对局记录的天赋、事件）。

## 宽、离指着的东西多远、徽章多大
const WIDTH := 430.0
const GAP := 16.0
const BADGE := 64.0


## 一条一行（徽章和说明）的小牌子：不接收输入，盖在上面（z_index）
static func make(ids: Array) -> PanelContainer:
	var tip := PanelContainer.new()
	tip.name = "TalentTip"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 100
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.09, 0.21, 0.97)
	box.set_corner_radius_all(8)
	box.border_color = Color(UiStyle.GOLD, 0.6)
	box.set_border_width_all(2)
	box.shadow_color = Color(0, 0, 0, 0.7)
	box.shadow_size = 18
	box.content_margin_left = 16
	box.content_margin_right = 20
	box.content_margin_top = 16
	box.content_margin_bottom = 18
	tip.add_theme_stylebox_override("panel", box)
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 12)
	for id in ids:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 14)
		row.add_child(TalentBadge.make(id, BADGE))
		var desc := desc_label(id, 19)
		desc.custom_minimum_size.x = WIDTH - BADGE - 50
		desc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(desc)
		rows.add_child(row)
	tip.add_child(rows)
	return tip


## 小牌子左边的尖角，指着 y（小牌子自己的坐标）
static func point_left(tip: PanelContainer, y: float) -> void:
	var box: StyleBoxFlat = tip.get_theme_stylebox("panel")
	tip.draw.connect(func():
		var c := Vector2(0, y)
		tip.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 0), c + Vector2(1, -9), c + Vector2(1, 9)]), box.bg_color)
		tip.draw_polyline(PackedVector2Array([c + Vector2(1, -9), c + Vector2(-9, 0), c + Vector2(1, 9)]), box.border_color, 2, true))


## 天赋的说明（填好数的一句，不再翻译，自动折行；认不得的天赋写 id）：小牌子、概况、对局记录共用
static func desc_label(id: String, font_size: int, alpha := 0.9) -> Label:
	var desc := UiLabel.make(TalentDB.desc(id) if TalentDB.has(id) else id, UiStyle.SANS_MEDIUM, font_size, Color(1, 1, 1, alpha))
	desc.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return desc


## 弹出来的（小牌子、事件卡，已经加进场景树）摆在 rect（画布上的范围）旁边：右边放不下就放左边，上下不出安全区 safe；
## 小牌子摆在右边时尖角指着 rect 的中间
static func beside(popup: Control, rect: Rect2, safe: Rect2) -> void:
	popup.reset_size()
	var x := rect.end.x + GAP
	if x + popup.size.x > safe.end.x - 8:
		x = maxf(safe.position.x + 8, rect.position.x - GAP - popup.size.x)
	var y := clampf(rect.get_center().y - popup.size.y / 2, safe.position.y + 8, safe.end.y - 8 - popup.size.y)
	popup.global_position = Vector2(x, y)
	if popup is PanelContainer and x > rect.position.x:
		point_left(popup, rect.get_center().y - y)
