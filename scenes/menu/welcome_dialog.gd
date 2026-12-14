class_name WelcomeDialog
extends Modal
## 首次打开的对话框（docs/design/ui.md 6.1）：告诉新玩家先去哪。外框同对话框（宽 1100），标题和几段话（翻译表 ui.welcome.title、
## ui.welcome.text，[b] 是强调、换行分段），下面金色的"关闭"和"不再弹出"，不放叉。"关闭"、点框外、Esc 都是这次关掉，不动设置；
## "不再弹出"记进设置（GameSettings.hide_welcome），以后启动不再弹。启动后第一次进主菜单时弹（主菜单的 greet），设置页面里可以再打开，
## 两处一样。文字长了框跟着变高，高到屏幕放不下时文字那一块上下滚动。

const WIDTH := 1100.0
## 框离屏幕上下边至少留的空（手机底部的安全区约 50）
const SCREEN_MARGIN := 60.0
## 文字右边留给滚动条的空
const SCROLL_GAP := 24

var _box: Control
var _scroll: ScrollContainer
var _text: RichTextLabel


static func open(parent: Node) -> WelcomeDialog:
	var layer := WelcomeDialog.new()
	layer.close_on_outside = true
	layer._build()
	parent.add_child(layer)
	return layer


## "不再弹出"：记进设置，关掉
func never_show() -> void:
	GameSettings.hide_welcome = true
	GameSettings.save()
	close()


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.welcome.title"), WIDTH)
	_box = column.get_parent().get_parent()
	# 文字放在滚动的一块里，右边给滚动条留空；高由 _fit 按内容给（fit_content 会连宽也撑住，出了滚动条时文字挤不回去）
	_text = UiLabel.prose(tr("ui.welcome.text"))
	_text.name = "Text"
	_text.fit_content = false
	_text.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size.x = WIDTH - 120
	var gap := MarginContainer.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	gap.add_theme_constant_override("margin_right", SCROLL_GAP)
	gap.add_child(_text)
	_scroll.add_child(gap)
	column.add_child(_scroll)
	column.add_child(Dialog.gap(36))

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 40)
	buttons.add_child(_button("Close", "ui.welcome.close", &"PrimaryButton", close))
	buttons.add_child(_button("Never", "ui.welcome.never", &"", never_show))
	column.add_child(buttons)
	_text.resized.connect(_fit)
	resized.connect(_fit)


func _button(node_name: String, key: String, style: StringName, action: Callable) -> UiButton:
	var button := UiButton.make(key, style, Vector2(220, 74), 30)
	button.name = node_name
	button.touch_hit = true
	button.pressed.connect(action)
	return button


## 文字那一块的高：跟着文字，最多到框正好放进屏幕（上下各留 SCREEN_MARGIN），再多就滚动
func _fit() -> void:
	_text.custom_minimum_size.y = _text.get_content_height()
	_scroll.custom_minimum_size.y = 0
	var room := size.y - 2 * SCREEN_MARGIN - _box.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = clampf(_text.custom_minimum_size.y, 0, maxf(120, room))
