class_name SettingsScene
extends Control
## 设置：默认速度、紧凑模式、下场时拆开装备、收起商店后显示什么、再看首次打开的对话框、音乐和音效的音量、存档位置、清除闯关记录、开发模式（docs/design/ui.md 6.7），
## 最下面一行是游戏的版本号，点了打开更新公告（UpdateNotesPanel）。
## 改了立刻生效、立刻保存，没有"保存"按钮。
## 默认速度在开战时读（见 GameSettings）；紧凑模式在页面布局时读，从齿轮菜单打开的设置关掉时页面按新的值重新布局（GameMenu.settings_closed）。
## 两种打开方式，内容相同：从主菜单进是一个页面（背景用主菜单的，压暗）；从齿轮菜单进是盖在当前页面上面的一层（open_overlay，
## 背景是压暗的当前页面，下面的页面照常运行），左上角的返回关掉这一层。
## 内容是居中的一列：分组标题，下面一个面板，面板里一项一行（名称和说明在左，控件在右）。放不下时（手机上开发版多一组）
## 这一列在标题下面到安全区的下沿之间上下滚动，滚动条在这一列的右边。

signal back_to_menu

const WIDTH := 1160.0
const TOP := 110.0
## 这一列离屏幕下边至少多远（手机上是安全区的下沿）；滚动时滚动条离这一列多远
const BOTTOM := 30.0
const SCROLL_GAP := 30.0
const SOUND := preload("res://assets/ui/icons/sound.png")
const SOUND_OFF := preload("res://assets/ui/icons/sound_off.png")
## 音量：滑块的宽，喇叭和滑块的高（PC、手机；手机上两行喇叭的点击范围不重叠）、喇叭和滑块之间的空（让开喇叭的点击范围）
const SLIDER_WIDTH := 420.0
const VOLUME_HEIGHT := {false: 54.0, true: 66.0}
const VOLUME_GAP := {false: 18, true: 30}

## PC 上可以复制路径、打开存档文件夹；手机上存档在应用内部，改成一行说明
var desktop := not OS.has_feature("mobile")
## 盖在页面上面（从齿轮菜单打开）
var overlay := false

var _speed_buttons := {}  # 速度 -> 按钮
var _view_buttons := {}  # 收起商店后显示什么 -> 按钮
var _volumes := {}  # "music"、"sfx" -> {speaker, slider}
var _copy: UiButton
var _clear: UiButton
var _cleared_hint: Label
var _dev: CheckButton
## 开发模式开着才显示
var _bots_row: Control
var _compact: CheckButton
var _split: CheckButton
## 装着这一列的滚动区域（放得下时不出滚动条）
var _scroll := ScrollContainer.new()

@onready var _content: VBoxContainer = %Content


## 盖在当前页面上面打开：返回（左上角、Esc）关掉这一层
static func open_overlay(parent: Node) -> Modal:
	var layer := Modal.new()
	layer.name = "SettingsLayer"
	var settings: SettingsScene = load("res://scenes/settings/settings.tscn").instantiate()
	settings.overlay = true
	settings.back_to_menu.connect(layer.close)
	layer.add_child(settings)
	parent.add_child(layer)
	return layer


func _ready() -> void:
	if overlay:
		$Background.visible = false
		$Shade.color = Color(0.02, 0.027, 0.063, 0.9)
	_build()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_content.reparent(_scroll)
	resized.connect(_layout)
	# 左上角的返回在安全区里面，离边和右上角的齿轮一样
	var safe := SafeArea.margins(get_viewport())
	$Head.position = Vector2(safe.left + GameMenu.GEAR_INSET.x, HitButton.top_inset() + safe.top)
	_content.minimum_size_changed.connect(_layout)
	_layout()


func _on_back_button_pressed() -> void:
	back_to_menu.emit()


func set_speed(speed: float) -> void:
	GameSettings.speed = speed
	GameSettings.save()
	_speed_buttons[speed].button_pressed = true


## 紧凑模式：闯关、科研模式、战斗里队列用矮的卡（GameSettings.compact）
func set_compact(on: bool) -> void:
	GameSettings.compact = on
	GameSettings.save()
	_compact.set_pressed_no_signal(on)


## 下场时拆开装备：从场上拿回手牌的角色拆不拆装备（GameSettings.split_equip）
func set_split_equip(on: bool) -> void:
	GameSettings.split_equip = on
	GameSettings.save()
	_split.set_pressed_no_signal(on)


## 收起商店后显示：备战页面收起商店后显示完整对手、商店和对手，还是更大的牌（GameSettings.collapsed_view）
func set_collapsed_view(view: String) -> void:
	GameSettings.collapsed_view = view
	GameSettings.save()
	_view_buttons[view].button_pressed = true


## 音量（which 是 "music" 或 "sfx"，0–100）：立刻生效；拖着滑块时先不写文件，松开再写（save 为假）
func set_volume(which: String, value: float, save := true) -> void:
	GameSettings.volumes[which] = value
	Audio.apply_settings()
	_volumes[which].slider.set_value_no_signal(value)
	if save:
		GameSettings.save()


## 音乐、音效的开关（喇叭）：关掉时喇叭划掉、滑块变灰
func set_sound_on(which: String, on: bool) -> void:
	GameSettings.sound_on[which] = on
	GameSettings.save()
	Audio.apply_settings()
	_show_volume(which)


func _show_volume(which: String) -> void:
	var on: bool = GameSettings.sound_on[which]
	_volumes[which].speaker.icon = SOUND if on else SOUND_OFF
	_volumes[which].slider.editable = on
	_volumes[which].slider.modulate.a = 1.0 if on else 0.4


## 开发模式：开着时才有调试的入口（GameSettings.dev_mode）
func set_dev_mode(on: bool) -> void:
	GameSettings.dev_mode = on
	GameSettings.save()
	_dev.set_pressed_no_signal(on)
	_bots_row.visible = on


## 多人里新开的局用新策略的人机（试玩）；已经开了的、存着的不变
func set_new_bots(on: bool) -> void:
	GameSettings.new_bots = on
	GameSettings.save()


func copy_path() -> void:
	DisplayServer.clipboard_set(save_dir())
	_copy.text = "ui.settings.copied"
	create_tween().tween_callback(func(): _copy.text = "ui.settings.copy").set_delay(1.5)


func open_folder() -> void:
	OS.shell_show_in_file_manager(OS.get_user_data_dir())


## "查看"：再打开首次打开的对话框（和启动时弹的一样，"不再弹出"照样记进设置）
func open_welcome() -> WelcomeDialog:
	return WelcomeDialog.open(self)


## 版本号那一行：打开更新公告（和主菜单右上角的一样，打开就算看过）
func open_notes() -> UpdateNotesPanel:
	return UpdateNotesPanel.open(self)


## "清除闯关记录"：确认后清除
func clear_records() -> void:
	var dialog := Dialog.confirm(self, tr("ui.settings.clear"), tr("ui.settings.clear_text"))
	if await dialog.closed:
		SaveData.clear_levels()
		_refresh_records()


## 存档目录，按平台的写法（Windows 用反斜杠）
static func save_dir() -> String:
	var dir := OS.get_user_data_dir()
	return dir.replace("/", "\\") if OS.get_name() == "Windows" else dir


## 这一列在标题下面上下居中；比标题下面到安全区的下沿之间高时贴着标题、上下滚动（滚动条在右边，这一列不挪）
func _layout() -> void:
	var width := minf(WIDTH, size.x - 160)
	var height := _content.get_combined_minimum_size().y
	var room := size.y - TOP - maxf(BOTTOM, SafeArea.margins(get_viewport()).bottom)
	var fits := height <= room
	_content.custom_minimum_size.x = width
	_scroll.size = Vector2(width + (0.0 if fits else SCROLL_GAP), minf(height, room))
	_scroll.position = Vector2((size.x - width) / 2, maxf(TOP, TOP + (size.y - TOP - height - 40) / 2) if fits else TOP)


# ---------- 内容 ----------

func _build() -> void:
	var speeds := _choices(GameSettings.SPEEDS, GameSettings.speed, func(speed): return tr("ui.battle.speed") % str(speed).trim_suffix(".0"),
		UiStyle.SANS_BOLD, set_speed, _speed_buttons)
	var views := _choices(GameSettings.COLLAPSED_VIEWS, GameSettings.collapsed_view, func(view): return tr("ui.settings.collapsed_" + view),
		UiStyle.SANS_MEDIUM, set_collapsed_view, _view_buttons)
	_compact = _switch("Compact", GameSettings.compact, set_compact)
	_split = _switch("SplitEquip", GameSettings.split_equip, set_split_equip)
	# 再看首次打开的对话框：放在第一组里，不单开一组（单开一组页面太高，手机上最下面的版本号进了安全区）
	var welcome := _button("ui.settings.welcome_open", open_welcome)
	welcome.name = "Welcome"
	_group("ui.settings.game", [_row("ui.settings.speed", _hint("ui.settings.speed_hint"), speeds),
		_row("ui.settings.compact", _hint("ui.settings.compact_hint"), _compact),
		_row("ui.settings.split_equip", _hint("ui.settings.split_equip_hint"), _split),
		_row("ui.settings.collapsed", _hint("ui.settings.collapsed_hint"), views),
		_row("ui.settings.welcome", _hint("ui.settings.welcome_hint"), welcome)])

	_group("ui.settings.sound", [_row("ui.settings.music", null, _volume("music")), _row("ui.settings.sfx", null, _volume("sfx"))])

	# 存档位置：路径框可以选中复制；PC 上还有"复制路径""打开文件夹"
	var location := VBoxContainer.new()
	location.add_theme_constant_override("separation", 16)
	location.add_child(_row("ui.settings.location", _hint("ui.settings.location_hint" if desktop else "ui.settings.mobile_note"), null))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 26)
	var path := LineEdit.new()
	path.text = save_dir()
	path.editable = false
	path.size_flags_horizontal = SIZE_EXPAND_FILL
	path.custom_minimum_size.y = 58
	path.add_theme_font_size_override("font_size", 22)
	path.add_theme_color_override("font_uneditable_color", Color(1, 1, 1, 0.85))
	line.add_child(path)
	if desktop:
		_copy = _button("ui.settings.copy", copy_path)
		line.add_child(_copy)
		line.add_child(_button("ui.settings.open", open_folder))
	location.add_child(line)

	_clear = _button("ui.settings.clear", clear_records)
	_cleared_hint = _hint("")
	_group("ui.settings.save", [location, _row("ui.settings.records", _cleared_hint, _clear)])
	_refresh_records()

	# 开发模式：玩家版的包里没有这一组（GameSettings.dev_available）
	_dev = _switch("DevMode", GameSettings.dev_mode, set_dev_mode)
	_bots_row = _row("ui.settings.new_bots", _hint("ui.settings.new_bots_hint"), _switch("NewBots", GameSettings.new_bots, set_new_bots))
	_bots_row.visible = GameSettings.dev_mode
	if GameSettings.dev_available():
		_group("ui.settings.dev", [_row("ui.settings.dev_mode", _hint("ui.settings.dev_mode_hint"), _dev), _bots_row])

	# 最下面一行：游戏的版本号，前面一个卷轴，点了打开更新公告；没有底板，颜色同说明文字，悬停亮一点
	_content.add_child(_gap(16))
	var version := UiButton.make("", &"PlainButton", Vector2(0, 58), 22)
	version.name = "Version"
	version.diamonds = false
	version.focus_mode = FOCUS_NONE
	version.text = tr("ui.settings.version") % GameVersion.number()
	version.icon = UpdateNotesPanel.ICON
	version.add_theme_font_override("font", UiStyle.SANS)
	version.add_theme_constant_override("icon_max_width", 26)
	version.add_theme_constant_override("h_separation", 10)
	var hint := Color(1, 0.94, 0.84, 0.7)
	for state in ["font_color", "font_pressed_color", "icon_normal_color", "icon_pressed_color"]:
		version.add_theme_color_override(state, hint)
	for state in ["font_hover_color", "font_hover_pressed_color", "icon_hover_color", "icon_hover_pressed_color"]:
		version.add_theme_color_override(state, Color("ffe7a8"))
	version.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	version.size_flags_horizontal = SIZE_SHRINK_CENTER
	version.pressed.connect(open_notes)
	_content.add_child(version)


## 闯关记录：已通关几关；没有记录时（或存档只读时）不能清除
func _refresh_records() -> void:
	var ids := LevelDB.all().keys()
	var cleared := ids.filter(func(id): return SaveData.is_cleared(id)).size()
	_cleared_hint.text = tr("ui.settings.cleared_count") % [cleared, ids.size()]
	_clear.disabled = cleared == 0 or SaveData.read_only


## 一组：分组标题（后面一条渐隐的金线），下面一个面板，面板里的行之间用细线隔开
func _group(title_key: String, rows: Array) -> void:
	if _content.get_child_count() > 0:
		_content.add_child(_gap(22))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	var title := Label.new()
	title.theme_type_variation = &"GroupLabel"
	title.add_theme_font_size_override("font_size", 26)
	title.text = title_key
	head.add_child(title)
	var rule := TextureRect.new()
	rule.texture = _rule_texture()
	rule.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rule.custom_minimum_size.y = 2
	rule.size_flags_horizontal = SIZE_EXPAND_FILL
	rule.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(rule)
	_content.add_child(head)
	_content.add_child(_gap(10))

	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	margin.add_child(column)
	for i in rows.size():
		if i > 0:
			var divider := ColorRect.new()
			divider.color = Color(UiStyle.GOLD, 0.16)
			divider.custom_minimum_size.y = 1
			column.add_child(divider)
		column.add_child(rows[i])
	_content.add_child(panel)


## 一行：左边名称和说明（可以没有），右边控件（可以没有）
func _row(title_key: String, hint: Label, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	var title := Label.new()
	title.text = title_key
	title.add_theme_font_override("font", UiStyle.SERIF)
	title.add_theme_font_size_override("font_size", 30)
	text.add_child(title)
	if hint:
		text.add_child(hint)
	else:
		title.size_flags_vertical = SIZE_EXPAND_FILL
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(text)
	if control:
		control.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(control)
	return row


## 一排单选块（默认速度、收起商店后显示）：values 每个一块，text 给出上面的字；点了调 action(值)，按钮记进 buttons（值 -> 按钮）
func _choices(values: Array, current: Variant, text: Callable, font: Font, action: Callable, buttons: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var group := ButtonGroup.new()
	for value in values:
		var button := Button.new()
		button.theme_type_variation = &"FilterCheck"
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = FOCUS_NONE
		button.text = text.call(value)
		button.custom_minimum_size = Vector2(104, 60)
		button.add_theme_font_override("font", font)
		button.add_theme_font_size_override("font_size", 26)
		button.button_pressed = value == current
		button.pressed.connect(action.bind(value))
		row.add_child(button)
		buttons[value] = button
	return row


## 一项音量：喇叭（点了静音、恢复）和滑块。音效的滑块松开时放一下点击当试听；点喇叭恢复时按钮自己的点击就是试听
## （先恢复、再放点击：这里的 pressed 接在 Audio 前面）
func _volume(which: String) -> HBoxContainer:
	var touch: bool = global_var.touch
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", VOLUME_GAP[touch])
	var speaker := HitButton.make(SOUND, VOLUME_HEIGHT[touch])
	speaker.name = which.capitalize() + "On"
	speaker.pressed.connect(func(): set_sound_on(which, not GameSettings.sound_on[which]))
	row.add_child(speaker)
	var slider := HSlider.new()
	slider.name = which.capitalize()
	slider.custom_minimum_size = Vector2(SLIDER_WIDTH, VOLUME_HEIGHT[touch])
	slider.focus_mode = FOCUS_NONE
	slider.scrollable = false  # 滚轮留给这一页上下滚动
	slider.max_value = 100
	slider.value = GameSettings.volumes[which]
	slider.value_changed.connect(func(value: float): set_volume(which, value, false))
	slider.drag_ended.connect(func(_changed: bool):
		GameSettings.save()
		if which == "sfx":
			Audio.play("click"))
	row.add_child(slider)
	_volumes[which] = {"speaker": speaker, "slider": slider}
	_show_volume(which)
	return row


## 一个开关（主题里的 CheckButton，画在一行的右边）
func _switch(name_: String, on: bool, action: Callable) -> CheckButton:
	var button := CheckButton.new()
	button.name = name_
	button.focus_mode = FOCUS_NONE
	button.button_pressed = on
	button.toggled.connect(action)
	return button


func _hint(key: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"HintLabel"
	label.text = key
	return label


func _button(key: String, action: Callable) -> UiButton:
	var button := UiButton.make(key, &"SmallButton", Vector2(0, 58))
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	return button


func _gap(height: int) -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	return gap


func _rule_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(UiStyle.GOLD, 0.6), Color(UiStyle.GOLD, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 2
	texture.fill_to = Vector2(1, 0)
	return texture
