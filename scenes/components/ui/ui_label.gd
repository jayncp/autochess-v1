class_name UiLabel
extends Label
## 代码里搭界面时的一行字：给定字体、字号、颜色，不接收点击（冒险模式的选对手、对手那一行、结算页、单人模式的选择框共用）；
## 金色的标题（title：页面、弹窗、对话框、细看面板的标题）；一个数（stat：小标题和数）；一段说明文字（prose）；
## 静态函数里的翻译（translate）。

const GOLD_TEXT_SHADER := preload("res://scenes/components/ui/gold_text.gdshader")
## 说明文字里强调的字（[b]）的颜色
const EMPHASIS := Color("ffd98a")



static func make(text_: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = text_
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## 金色的标题（主题的 TitleLabel，上面一层金色渐变的着色器）：font_size 为 0 时用主题的字号，height 是渐变的高
static func title(text_: String, font_size := 0, height := 64.0) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"TitleLabel"
	label.text = text_
	if font_size:
		label.add_theme_font_size_override("font_size", font_size)
	var gold := ShaderMaterial.new()
	gold.shader = GOLD_TEXT_SHADER
	gold.set_shader_parameter("height", height)
	label.material = gold
	return label


## 一个数：上面一行淡色的小标题（翻译 key），下面是数（value，居中）；对局记录一局的页面、结算页
static func stat(key: String, value: Control, separation := 0) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", separation)
	var caption := make(translate(key), UiStyle.SERIF_HEAVY, 20, Color(1, 0.94, 0.84, 0.75))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)
	value.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.add_child(value)
	return box


## 一段说明文字（关卡开场的框、首次打开的对话框）：30 号，[b] 是强调（粗体淡金），换行分段；高跟着内容，不接收点击。
## 宽由放它的地方给
static func prose(bbcode: String) -> RichTextLabel:
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.add_theme_font_override("normal_font", UiStyle.SANS)
	text.add_theme_font_override("bold_font", UiStyle.SANS_BOLD)
	text.add_theme_font_size_override("normal_font_size", 30)
	text.add_theme_font_size_override("bold_font_size", 30)
	text.add_theme_color_override("default_color", Color(1, 1, 1, 0.92))
	text.add_theme_constant_override("line_separation", 6)
	text.add_theme_constant_override("paragraph_separation", 14)
	var color := "[color=#%s]" % EMPHASIS.to_html(false)
	text.text = bbcode.replace("[b]", "[b]" + color).replace("[/b]", "[/color][/b]")
	return text


## 静态函数里取翻译（没有节点可以调 tr()）
static func translate(key: String) -> String:
	return String(TranslationServer.translate(key))


## 交战位的标记（冒险的备战页面、选对手那一层：我方的"交战位"、对方的"对方交战位"）：交叉的剑加字，压在第一张牌的左上角；key 是翻译 key
static func front_mark(key: String) -> HBoxContainer:
	var mark := HBoxContainer.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	mark.add_theme_constant_override("separation", 6)
	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = preload("res://assets/ui/icons/on_engage.png")
	icon.self_modulate = Color("ff7a62")
	icon.custom_minimum_size = Vector2(26, 26)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	mark.add_child(icon)
	var label := Label.new()
	label.text = key
	label.theme_type_variation = &"GroupLabel"
	label.add_theme_color_override("font_color", Color("ffb3a6"))
	label.add_theme_font_size_override("font_size", 20)
	mark.add_child(label)
	return mark


## 蓝底的小牌子：选对手那一层的"我方"、结算页的"阵容"（蓝同科研模式我方的阵营标签）
static func ally_tag(text_: String) -> Label:
	var label := make(text_, UiStyle.SERIF_HEAVY, 24, Color("e6f0ff"))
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
