class_name SoloSelect
extends Modal
## 单人模式的选择框（docs/plans/run-record.md 第 5 节）：主菜单点"单人模式"弹出，盖在主菜单上。标题"单人模式"，右上角叉，点框外关；
## 手机和电脑同一个排法。里面一块块按 TILES 的顺序排：大块各占一列（冒险），小块两个一列上下排（闯关、对局记录）；
## 以后加挑战模式就是 TILES 里多一块。
## - 冒险：大小不变，下面一行按钮，金色的一直在右边。上面按存着的一局（RunSave.check）画三种：
##   没有（none）：徽记和"没有正在进行的对局"，金色的"开始"；
##   能继续（""）：回合、生命、三个天赋的徽章、阵容的头像，金色的"继续"，左边普通的"新的一局"（确认一次：放弃这一局）；
##   不能继续（broken、newer、old、rules）：徽记和一行红字说明原因，金色的"新的一局"（不用确认）。
## - 闯关、对局记录：整块能点，写"已通关 N / M"、"N 局"。
## 点了什么交给 SceneManager（信号），这一层先关掉。"开始""新的一局"都是 start_run：开新的一局走 SceneManager 的入口（以后在那里插选难度）。

signal start_run
signal continue_run
signal open_levels
signal open_records

const GOLD := Color("ffd98a")
const RED := Color("ff8a72")
const BIG := Vector2(680, 460)
const SMALL := Vector2(440, 220)
const GAP := 20.0
## 一块一项：id、是不是大块；按顺序排（大块各占一列，接着的小块两个一列）
const TILES := [{"id": "adventure", "big": true}, {"id": "levels", "big": false}, {"id": "records", "big": false}]
const PLAY := preload("res://assets/ui/icons/play.png")
const SWORDS := preload("res://assets/ui/icons/on_engage.png")
const CHECK := preload("res://assets/ui/icons/check.png")
const RECORD := preload("res://assets/ui/icons/record.png")
const SERIF := preload("res://assets/fonts/serif.tres")
const SERIF_HEAVY := preload("res://assets/fonts/serif_heavy.tres")
const SANS_BOLD := preload("res://assets/fonts/sans_bold.tres")

## 存着的一局能不能继续（RunSave.check）：""、none、broken、newer、old、rules
var reason := ""
## 能继续时这一局的概要（RunSave.summary）
var info := {}


static func open(parent: Node) -> SoloSelect:
	var box := SoloSelect.new()
	box.reason = RunSave.check()
	box.info = RunSave.summary() if box.reason == "" else {}
	box._build()
	parent.add_child(box)
	return box


func _build() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(GAP))
	var width := 0.0
	var stack: VBoxContainer
	for spec in TILES:
		var tile := _tile(spec.id, BIG if spec.big else SMALL)
		if spec.big:
			row.add_child(tile)
			width += BIG.x + GAP
			stack = null
			continue
		if stack == null or stack.get_child_count() == 2:
			stack = VBoxContainer.new()
			stack.add_theme_constant_override("separation", int(GAP))
			row.add_child(stack)
			width += SMALL.x + GAP
		stack.add_child(tile)
	var column := Dialog.frame(self, tr("ui.menu.single"), width - GAP + 120)
	Dialog.add_close_button(column.get_parent().get_parent(), close).name = "Close"
	column.add_child(row)


## 一块：底板加里面的内容
func _tile(id: String, size_: Vector2) -> Tile:
	var tile := Tile.new()
	tile.name = id.capitalize()
	tile.custom_minimum_size = size_
	match id:
		"adventure":
			_fill_adventure(tile)
		"levels":
			var ids := LevelDB.all().keys()
			var cleared := ids.filter(func(level): return SaveData.is_cleared(level)).size()
			_fill_small(tile, CHECK, "ui.solo.levels", tr("ui.solo.cleared") % [cleared, ids.size()], open_levels)
		"records":
			_fill_small(tile, RECORD, "ui.records.title", tr("ui.solo.records") % RunRecord.files().size(), open_records)
	return tile


## 小块：左边徽记，右边标题和一行数；整块点了关掉这一层、发信号
func _fill_small(tile: Tile, icon: Texture2D, title: String, value: String, action: Signal) -> void:
	tile.clickable = true
	tile.pressed.connect(func():
		close()
		action.emit())
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 30)
	row.add_child(_emblem(icon, 96.0, Color("ffe7a8")))
	var text := VBoxContainer.new()
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_child(UiLabel.make(tr(title), SERIF_HEAVY, 36, GOLD))
	var count := UiLabel.make(value, SANS_BOLD, 28, Color(1, 1, 1, 0.85))
	count.name = "Value"
	text.add_child(count)
	row.add_child(text)
	tile.add_child(row)


## 冒险：标题、上面按三种情况画的内容（撑满中间）、下面一行按钮（金色的在右边）
func _fill_adventure(tile: Tile) -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 12)
	column.add_child(UiLabel.make(tr("ui.menu.adventure"), SERIF_HEAVY, 36, GOLD))
	var middle := CenterContainer.new()
	middle.name = "Content"
	middle.mouse_filter = MOUSE_FILTER_IGNORE
	middle.size_flags_vertical = SIZE_EXPAND_FILL
	match reason:
		"":
			middle.add_child(_glance())
		"none":
			middle.add_child(_empty_state("ui.solo.no_run", Color(1, 1, 1, 0.7)))
		_:
			middle.add_child(_empty_state("ui.adventure.cannot_" + reason, RED))
	column.add_child(middle)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	if reason == "":
		var fresh := _button("ui.adventure.new_run", false)
		fresh.name = "NewRun"
		fresh.pressed.connect(_new_run)
		buttons.add_child(fresh)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	buttons.add_child(spacer)
	var main: UiButton
	match reason:
		"":
			main = _button("ui.adventure.continue", true)
			main.name = "Continue"
			main.icon = PLAY
			main.pressed.connect(func():
				close()
				continue_run.emit())
		"none":
			main = _button("ui.solo.start", true)
			main.name = "Start"
			main.icon = PLAY
			main.pressed.connect(_start)
		_:
			main = _button("ui.adventure.new_run", true)
			main.name = "NewRun"
			main.pressed.connect(_start)
	buttons.add_child(main)
	column.add_child(buttons)
	tile.add_child(column)


## 没有能继续的一局：徽记（交战的双剑）和一行字
func _empty_state(key: String, color: Color) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 22)
	var emblem := _emblem(SWORDS, 120.0, RED)
	emblem.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.add_child(emblem)
	var text := UiLabel.make(tr(key), SERIF, 28, color)
	text.name = "Note"
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = BIG.x - 120
	box.add_child(text)
	return box


## 能继续的一局：回合、生命（3 + 2 两排）、天赋（徽章，没到的是座）一行，下面阵容的头像
func _glance() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 26)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	var round_box := VBoxContainer.new()
	round_box.mouse_filter = MOUSE_FILTER_IGNORE
	round_box.alignment = BoxContainer.ALIGNMENT_CENTER
	round_box.add_theme_constant_override("separation", 0)
	var caption := UiLabel.make(tr("ui.adventure.round"), SERIF, 18, Color(0.95, 0.9, 0.77, 0.75))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_box.add_child(caption)
	round_box.add_child(RunPlaque.round_value(info.turn, info.rounds, 46))
	row.add_child(round_box)
	row.add_child(_separator())
	var hearts := VBoxContainer.new()
	hearts.mouse_filter = MOUSE_FILTER_IGNORE
	hearts.alignment = BoxContainer.ALIGNMENT_CENTER
	hearts.add_theme_constant_override("separation", 0)
	var kinds := RunPlaque.hearts(info.life, info.max_life, info.life_cap)
	for part in [kinds.slice(0, 3), kinds.slice(3)]:
		var line := HBoxContainer.new()
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 3)
		for kind in part:
			var heart := TextureRect.new()
			heart.mouse_filter = MOUSE_FILTER_IGNORE
			heart.texture = RunPlaque.icon_of(kind)
			heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			heart.custom_minimum_size = Vector2(38, 38)
			line.add_child(heart)
		hearts.add_child(line)
	row.add_child(hearts)
	row.add_child(_separator())
	var talents := HBoxContainer.new()
	talents.name = "Talents"
	talents.mouse_filter = MOUSE_FILTER_IGNORE
	talents.alignment = BoxContainer.ALIGNMENT_CENTER
	talents.add_theme_constant_override("separation", 8)
	for i in info.talent_rounds.size():
		talents.add_child(TalentBadge.make(info.seats[i], 50, info.talent_rounds[i]))
	row.add_child(talents)
	box.add_child(row)
	var units := HBoxContainer.new()
	units.mouse_filter = MOUSE_FILTER_IGNORE
	units.alignment = BoxContainer.ALIGNMENT_CENTER
	units.add_theme_constant_override("separation", 8)
	for unit in info.lineup:
		units.add_child(UnitPortrait.small(unit[0], unit[1], 66))
	box.add_child(units)
	return box


## 开始（没有存着的一局）、新的一局（存着的一局不能继续）：直接开始
func _start() -> void:
	close()
	start_run.emit()


## 新的一局（存着的一局能继续）：确认一次（放弃这一局，红色的"放弃并开始"）
func _new_run() -> void:
	var dialog := Dialog.confirm(self, tr("ui.adventure.abandon_title"), "", "ui.adventure.abandon", true)
	if await dialog.closed:
		_start()


## 徽记：几层菱形（黑边、金、深底），中间一个图标
func _emblem(icon: Texture2D, d: float, tint: Color) -> Control:
	var emblem := Control.new()
	emblem.mouse_filter = MOUSE_FILTER_IGNORE
	emblem.custom_minimum_size = Vector2(d, d)
	emblem.size_flags_vertical = SIZE_SHRINK_CENTER
	emblem.draw.connect(func():
		var c := emblem.size / 2
		for layer in [[d, Color.BLACK], [d - 6, GOLD], [d - 12, Color("3d2a0b")]]:
			var r: float = layer[0] / 2
			emblem.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), layer[1])
		var s := d * 0.42
		emblem.draw_texture_rect(icon, Rect2(c - Vector2(s, s) / 2, Vector2(s, s)), false, tint))
	return emblem


func _separator() -> ColorRect:
	var line := ColorRect.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.color = Color(GOLD, 0.25)
	line.custom_minimum_size = Vector2(1, 60)
	line.size_flags_vertical = SIZE_SHRINK_CENTER
	return line


func _button(key: String, primary: bool) -> UiButton:
	var button := UiButton.new()
	button.text = key
	button.custom_minimum_size = Vector2(260, HitButton.PHONE_BUTTON if global_var.touch else 74.0)
	button.add_theme_font_size_override("font_size", 30)
	button.touch_hit = true
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	return button


## 点框外关闭
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()


## 一块：深色的底、淡金的边；整块能点的（clickable）悬停时金边、底亮一点，点了发 pressed
class Tile extends PanelContainer:
	signal pressed

	var clickable := false
	var _hover := false
	var _down := false

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_STOP
		_style()
		mouse_entered.connect(func():
			_hover = true
			_style())
		mouse_exited.connect(func():
			_hover = false
			_down = false
			_style())

	func _style() -> void:
		var lit := clickable and _hover
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.05, 0.07, 0.15, 0.95) if lit else Color(0.03, 0.04, 0.1, 0.85)
		box.set_corner_radius_all(8)
		box.border_color = SoloSelect.GOLD if lit else Color(SoloSelect.GOLD, 0.3)
		box.set_border_width_all(2 if lit else 1)
		for side in [SIDE_LEFT, SIDE_RIGHT]:
			box.set_content_margin(side, 30)
		for side in [SIDE_TOP, SIDE_BOTTOM]:
			box.set_content_margin(side, 24)
		add_theme_stylebox_override("panel", box)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if clickable else CURSOR_ARROW

	func _gui_input(event: InputEvent) -> void:
		if not clickable or not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			return
		accept_event()
		if event.pressed:
			_down = true
		elif _down:
			_down = false
			if Rect2(Vector2.ZERO, size).has_point(event.position):
				pressed.emit()
