class_name DifficultySelect
extends Modal
## 选难度（docs/design/ui.md 6.10）：开新的一局之前的一步，单人模式的"开始""新的一局"、结算页的"再来一局"打开，盖在那一层上面；
## 关掉回到那里。标题"选择难度"，右上角叉，点框外关；手机和电脑同一个排法。
## 三块并排（RunConfig.difficulties 的先后），各写这一档的规则（docs/design/adventure.md 第 8 节）：难度的名字、生命（一颗颗心）、
## 每回合重打几次（不限的写"重打不限次数"）、对手的信息（看法的图标和名字）、对手强不强，最下面是这一档的战绩（SaveData：通关几次 / 开了几局、最远到第几回合，没打过不写）。
## 点一块就是选它（不再确认），这一层关掉、发 chosen。锁着的（unlocked 为假）暗着，最下面换成锁和"通关上一档后解锁"，点了抖一下。

signal chosen(difficulty: String)

const TILE := Vector2(400, 480)
const GAP := 20.0
const LOCK := preload("res://assets/ui/icons/lock.png")
const RED := Color("ff8a72")
const TEXT := Color(1, 0.94, 0.84, 0.85)


static func open(parent: Node) -> DifficultySelect:
	var box := DifficultySelect.new()
	box.close_on_outside = true
	box._build()
	parent.add_child(box)
	return box


## 能不能选：第一档一直能；之后的要上一档通关过；开发模式下都能选
static func unlocked(difficulty: String) -> bool:
	var ids := RunConfig.difficulties()
	var i := ids.find(difficulty)
	return i <= 0 or GameSettings.dev_mode or SaveData.adventure_stats(ids[i - 1]).cleared > 0


func _build() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(GAP))
	var ids := RunConfig.difficulties()
	for id in ids:
		row.add_child(_tile(id))
	var column := Dialog.frame(self, tr("ui.difficulty.title"), ids.size() * (TILE.x + GAP) - GAP + 120)
	Dialog.add_close_button(column.get_parent().get_parent(), close).name = "Close"
	column.add_child(row)


## 一块：名字、生命、每回合重打几次、对手的信息、对手强不强，最下面战绩或者锁
func _tile(id: String) -> TilePanel:
	var rules := RunConfig.load_adventure(id)
	var open_ := unlocked(id)
	var tile := TilePanel.new()
	tile.name = id.capitalize()
	tile.custom_minimum_size = TILE
	tile.clickable = open_
	if open_:
		tile.pressed.connect(func():
			close()
			chosen.emit(id))
	else:
		tile.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				UiDraw.shake(tile))
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 16)
	column.add_child(UiLabel.make(RecordList.difficulty_name(id), UiStyle.SERIF_HEAVY, 40, UiStyle.GOLD))
	column.add_child(_hearts(int(rules.life)))
	var retries := _text(tr("ui.difficulty.retries_any") if rules.retries == null else tr("ui.difficulty.retries") % int(rules.retries))
	retries.name = "Retries"
	column.add_child(retries)
	column.add_child(_views(rules.mask))
	if float(rules.harder) > 0:
		var harder := UiLabel.make(tr("ui.difficulty.stronger_" + id), UiStyle.SANS_BOLD, 24, RED)
		harder.name = "Harder"
		column.add_child(harder)
	var spacer := Control.new()
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(spacer)
	column.add_child(_stats(id) if open_ else _lock(id))
	tile.add_child(column)
	if not open_:
		for child in column.get_children():
			if child.name != "Lock":
				child.modulate = Color(1, 1, 1, 0.45)
	return tile


## 生命：几颗满的心
func _hearts(life: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Hearts"
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 3)
	for i in life:
		var heart := TextureRect.new()
		heart.mouse_filter = MOUSE_FILTER_IGNORE
		heart.texture = RunLook.icon_of("life_full")
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.custom_minimum_size = Vector2(44, 44)
		line.add_child(heart)
	return line


## 对手的信息：全部可见是一句；一种看法是它的图标和名字；几种是"每个对手随机一种"，下面各一行
func _views(mask: Array) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Views"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	if mask == ["all"]:
		box.add_child(_text(tr("ui.difficulty.view_all")))
		return box
	if mask.size() > 1:
		box.add_child(_text(tr("ui.difficulty.random_view")))
	for view in mask:
		var line := HBoxContainer.new()
		line.mouse_filter = MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 10)
		var icon := TextureRect.new()
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.texture = FoeRow.VIEW_ICONS[view]
		icon.modulate = FoeRow.VIEW_TINT
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(34, 34)
		icon.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(icon)
		line.add_child(_text(tr("ui.difficulty.view_" + view), TILE.x - 60 - 44))
		box.add_child(line)
	return box


## 战绩：通关几次 / 开了几局、最远到第几回合；没打过是空的
func _stats(id: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Stats"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var stats := SaveData.adventure_stats(id)
	if stats.played > 0:
		box.add_child(UiLabel.make(tr("ui.difficulty.cleared") % [stats.cleared, stats.played], UiStyle.SANS_BOLD, 24, Color(1, 1, 1, 0.85)))
		box.add_child(UiLabel.make(tr("ui.difficulty.best") % stats.best, UiStyle.SANS_MEDIUM, 22, Color(1, 1, 1, 0.65)))
	return box


## 锁着：锁和"通关上一档后解锁"
func _lock(id: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Lock"
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = LOCK
	icon.modulate = UiStyle.GOLD
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(32, 32)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	line.add_child(icon)
	var ids := RunConfig.difficulties()
	var before: String = ids[ids.find(id) - 1]
	line.add_child(UiLabel.make(tr("ui.difficulty.locked") % RecordList.difficulty_name(before), UiStyle.SANS_BOLD, 24, UiStyle.GOLD))
	return line


## 一句说明，宽 width（块里的内容宽，减去前面的图标）时折行
func _text(value: String, width := TILE.x - 60) -> Label:
	var label := UiLabel.make(value, UiStyle.SANS_MEDIUM, 24, TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = width
	return label
