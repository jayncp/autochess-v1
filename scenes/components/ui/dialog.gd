class_name Dialog
extends Modal
## 对话框：通知（一个"知道了"）或确认（"取消" + "确定"）。盖住整个屏幕，点按钮关闭；Esc 等于"取消"。
## 点框外关闭（等于"取消"）；确认框不放叉。
## 通知：Dialog.notice(self, 标题, 正文)
## 确认：var ok: bool = await Dialog.confirm(self, 标题, 正文).closed；要紧的确认（结束这一局、放弃存着的一局）给 danger（确定是红色的），
## emblem 是顶上菱形里的图标；正文可以是空的（只有标题）
## 外框和标题由 frame() 搭，右上角的叉由 add_close_button() 加，别的面板（阵容码、细看面板、菜单）也用

signal closed(confirmed: bool)

const WIDTH := 760.0
const GOLD := Color("ffd98a")
const GOLD_TEXT_SHADER := preload("res://scenes/components/ui/gold_text.gdshader")
const CLOSE_ICON := preload("res://assets/ui/icons/close.png")
## 右上角的叉：边长、离框的上边和右边
const CLOSE_SIZE := 54.0
const CLOSE_INSET := 22.0


static func notice(parent: Node, title: String, text: String) -> Dialog:
	return _open(parent, title, text, false)


## ok_key 是确认那个按钮写什么（默认"确定"）
static func confirm(parent: Node, title: String, text: String, ok_key := "ui.dialog.confirm", danger := false, emblem: Texture2D = null) -> Dialog:
	return _open(parent, title, text, true, ok_key, danger, emblem)


static func _open(parent: Node, title: String, text: String, ask: bool, ok_key := "ui.dialog.confirm", danger := false,
		emblem: Texture2D = null) -> Dialog:
	var dialog := Dialog.new()
	dialog._build(title, text, ask, ok_key, danger, emblem)
	parent.add_child(dialog)
	return dialog


func _build(title: String, text: String, ask: bool, ok_key: String, danger: bool, emblem: Texture2D) -> void:
	var column := frame(self, title, WIDTH)
	if emblem:
		var box: Box = column.get_parent().get_parent()
		box.emblem_icon = emblem
		box.emblem_tint = Color.WHITE
	if text:
		var body := Label.new()
		body.text = text
		body.add_theme_font_size_override("font_size", 30)
		body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(body)
	column.add_child(gap(36 if text else 10))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 40)
	column.add_child(buttons)
	if ask:
		buttons.add_child(_button("ui.dialog.cancel", false, false))
		var ok := _button(ok_key, true, true)
		if danger:
			ok.theme_type_variation = &"DangerButton"
		buttons.add_child(ok)
	else:
		buttons.add_child(_button("ui.dialog.ok", true, true))


## 盖住整个屏幕的压暗底和居中的框（标题、分隔线），返回放内容的一列。阵容码面板、菜单也用。
## 框外的点击交给 overlay 自己（_gui_input）；框里的空白处挡住点击
static func frame(overlay: Control, title: String, width: float) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.027, 0.063, 0.72)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.add_child(center)
	var box := Box.new()
	box.theme_type_variation = &"DialogPanel"
	box.custom_minimum_size.x = width
	box.mouse_filter = MOUSE_FILTER_STOP
	center.add_child(box)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	margin.add_theme_constant_override("margin_top", 46)
	margin.add_theme_constant_override("margin_bottom", 44)
	box.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	margin.add_child(column)

	var heading := Label.new()
	heading.theme_type_variation = &"TitleLabel"
	heading.add_theme_font_size_override("font_size", 40)
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gold := ShaderMaterial.new()
	gold.shader = GOLD_TEXT_SHADER
	gold.set_shader_parameter("height", 56.0)
	heading.material = gold
	column.add_child(heading)
	var rule := TextureRect.new()
	rule.texture = _rule_texture()
	rule.custom_minimum_size = Vector2(320, 2)
	rule.size_flags_horizontal = SIZE_SHRINK_CENTER
	column.add_child(rule)
	column.add_child(gap(26))
	return column


func _button(key: String, primary: bool, confirmed: bool) -> UiButton:
	var button := UiButton.new()
	button.text = key
	button.custom_minimum_size = Vector2(200, 74)
	button.add_theme_font_size_override("font_size", 30)
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	button.pressed.connect(_close.bind(confirmed))
	return button


func _close(confirmed: bool) -> void:
	closed.emit(confirmed)
	queue_free()


func close() -> void:
	_close(false)


## 点框外是取消（确认框不放叉）
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()


## 右上角的叉：盖在框上的一层（不挡点击），叉离框的上边、右边各 CLOSE_INSET；手机上点击范围扩到 HitButton.HIT
static func add_close_button(box: Control, on_press: Callable) -> Button:
	var corner := Control.new()
	corner.mouse_filter = MOUSE_FILTER_IGNORE
	corner.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.add_child(corner)
	var button := HitButton.make(CLOSE_ICON, CLOSE_SIZE)
	button.set_anchors_preset(PRESET_TOP_RIGHT)
	button.pressed.connect(on_press)
	corner.add_child(button)
	# 面板是 PanelContainer 时，铺满的这一层只到内容的边（去掉它的边距）：按这一层实际排好的位置量，把边距补回来。
	# 不按样式算：加叉的时候框还没进场景树，读到的不是它自己的样式
	var place := func() -> void:
		var right := box.size.x - corner.position.x - corner.size.x
		button.offset_left = right - CLOSE_INSET - CLOSE_SIZE
		button.offset_right = right - CLOSE_INSET
		button.offset_top = CLOSE_INSET - corner.position.y
		button.offset_bottom = button.offset_top + CLOSE_SIZE
	corner.resized.connect(place)
	corner.item_rect_changed.connect(place)
	place.call()
	return button


## 一段竖直的空白
static func gap(height: int) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer


static func _rule_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, 0.5, 1])
	gradient.colors = PackedColorArray([Color(GOLD, 0), GOLD, Color(GOLD, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 320
	texture.height = 2
	texture.fill_to = Vector2(1, 0)
	return texture


## 对话框的框：两侧中间各一枚菱形，顶部中间一枚徽记（emblem 为假时没有，比如细看面板；emblem_icon 是徽记里的图标，比如菜单的齿轮）
class Box extends PanelContainer:
	const GOLD := Color("ffd98a")

	var emblem := true
	var emblem_icon: Texture2D
	## 徽记里图标的颜色（单色的图标染成浅金；彩色的图标给白色）
	var emblem_tint := Color("ffe7a8")

	func _draw() -> void:
		var y := size.y / 2
		for x in [0.0, size.x]:
			_diamond(Vector2(x, y), 16, Color.BLACK)
			_diamond(Vector2(x, y), 14, GOLD)
		if not emblem:
			return
		var top := Vector2(size.x / 2, 0)
		var d := 62.0 if emblem_icon else 46.0
		_diamond(top, d, Color.BLACK)
		_diamond(top, d - 4, GOLD)
		_diamond(top, d - 8, Color("3d2a0b"))
		if emblem_icon:
			draw_texture_rect(emblem_icon, Rect2(top - Vector2(13, 13), Vector2(26, 26)), false, emblem_tint)
		else:
			_diamond(top, 12, Color("ffe7a8"))

	func _diamond(center: Vector2, d: float, color: Color) -> void:
		var r := d / 2
		draw_colored_polygon(PackedVector2Array([center + Vector2(0, -r), center + Vector2(r, 0), center + Vector2(0, r), center + Vector2(-r, 0)]), color)
