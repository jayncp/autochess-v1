class_name RecordList
extends Control
## 对局记录的列表（docs/design/ui.md 6.10）：整屏的页面，左上角返回（回到单人模式的选择框），右上角齿轮。
## 打过的每一局一行（RunRecord.files，新的在上面；正在打的那一局不在这里）：结束的时间、怎么结束的（图标和字：通关、出局、止步、未完成）、
## 打到第几回合和难度、最后的阵容（头像：点一下是这张牌的细看）；右边"留着"（书签：实心的是留着，点一下标记或取消，RecordFiles.set_kept 改文件名）和删除（叉，确认一次）。
## 点一行（头像以外的地方）进这一局的页面。别的格式的记录（来自旧版本，只读当前格式的：RunRecord.read）只写一行时间和"来自旧版本"，
## 不能点开，可以删除；读不了的写一句和文件名，也能删。PC 上标题那一行右边有"打开文件夹"。
## 调试的标记：文件头有 debug 的结果后面一个小的调试图标；从记录接出来的（from）下面一行小字
## "接自 xx 第 N 回合"（xx 是原记录的时间，看文件名），构造出来的（built）小字写脚本里起的名字。
## 多人的列表（VersusRecordList）继承它：换掉 folder（目录）、read（读一局）、format_of、_fill（一行里写什么）、EMPTY 那一句，别的都一样。
## 一行要读一个文件：进页面时先画出标题，行一帧读几个往下加（PER_FRAME），一百局也不卡。

signal back
signal open_record(path: String)

const RED := Color("ff8a72")
const MAX_WIDTH := 1640.0
const PER_FRAME := 4
const ROW := {false: 104.0, true: 124.0}
const PORTRAIT := {false: 64.0, true: 72.0}
## 怎么结束的：图标（assets/ui/adventure/ 的名字）、字、字的颜色
const ENDS := {
	"clear": ["round_final", "ui.adventure.clear", UiStyle.GOLD],
	"out": ["life_sealed", "ui.adventure.out", RED],
	"stop": ["crown_gray", "ui.adventure.stop", Color("dfe4ee")],
	"abandon": ["round_normal", "ui.records.abandon", Color(1, 1, 1, 0.6)],
}
const BACK_ICON := preload("res://assets/ui/icons/back.png")
const CLOSE_ICON := preload("res://assets/ui/icons/close.png")
const KEEP := preload("res://assets/ui/icons/keep.png")
const KEEP_OFF := preload("res://assets/ui/icons/keep_off.png")
const FOLDER := preload("res://assets/ui/icons/folder.png")
const DEBUG := preload("res://assets/ui/icons/debug.png")
## 调试的标记和"接自"的小字的颜色
const DEBUG_TINT := Color("8fd3ff")

## 底下一排按钮之间的空（PC、手机）
const BUTTON_GAP := {false: 18, true: 60}

## 还没读的文件名（新的在前）
var _pending: Array = []
var _head := HBoxContainer.new()
var _count: Label
var _folder: UiButton
var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()
var _empty: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_add_background()
	_build_head()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 14)
	_scroll.add_child(_rows)
	_empty = UiLabel.make(tr(empty_text()), UiStyle.SANS_MEDIUM, 30, Color(1, 1, 1, 0.6))
	_empty.name = "Empty"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_empty)
	GameMenu.add_gear(self, open_menu)
	_pending = RecordFiles.files(folder())
	_show_count()
	resized.connect(_layout)
	_layout()


func _process(_delta: float) -> void:
	for i in mini(PER_FRAME, _pending.size()):
		_rows.add_child(_row(_pending.pop_front()))
	if _pending.is_empty():
		set_process(false)


## 还在一行行往下加（测试等它加完）
func loading() -> bool:
	return not _pending.is_empty()


## 齿轮菜单：继续、设置、返回
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self)
	menu.back_pressed.connect(func(): back.emit())
	return menu


# ---- 哪一种记录（多人的换掉这几个）----

func folder() -> String:
	return RunRecord.dir


## 一局都没有时的一句（翻译表的 key）
func empty_text() -> String:
	return "ui.records.empty"


## 读一局，读不了（没有、别的格式）是 {}
func read(path: String) -> Dictionary:
	return RunRecord.read(path)


func format_of(path: String) -> int:
	return RunRecord.format_of(path)


## 打开记录的文件夹（PC）
func open_folder() -> void:
	DirAccess.make_dir_recursive_absolute(folder())
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(folder()), true)


## 标记、取消"留着"（改文件名），书签换样子
func toggle_keep(row: TilePanel) -> void:
	var path: String = row.get_meta("path")
	var moved := RecordFiles.set_kept(path, not RecordFiles.kept(path))
	if moved == "":
		return
	row.set_meta("path", moved)
	_show_keep(row.find_child("Keep", true, false), RecordFiles.kept(moved))


## 删除一局：确认一次（红色的"删除"），删掉文件和这一行
func delete(row: TilePanel) -> void:
	var dialog := Dialog.confirm(self, tr("ui.records.delete_title"), "", "ui.records.delete", true)
	if not await dialog.closed:
		return
	DirAccess.remove_absolute(row.get_meta("path"))
	_rows.remove_child(row)
	row.queue_free()
	_show_count()


## "12-10 21:35"：结束的时间（本地时间，记录里是 2026-12-10T21:35:02）
static func short_time(stamp: String) -> String:
	return "%s %s" % [stamp.substr(5, 5), stamp.substr(11, 5)] if stamp.length() >= 16 else stamp


## "12-10 21:35"：记录的文件名（20261210-2135-clear.json.gz）里的结束时间；不是这样的名字写原样
static func file_time(name: String) -> String:
	if name.length() < 13 or not name.left(8).is_valid_int() or name[8] != "-":
		return name
	return "%s-%s %s:%s" % [name.substr(4, 2), name.substr(6, 2), name.substr(9, 2), name.substr(11, 2)]


## 一局是从哪来的（列表里那一行小字）：构造出来的是脚本的名字，从记录接出来的是"接自 xx 第 N 回合"，别的是 ""
static func origin(header: Dictionary) -> String:
	if header.built != "":
		return header.built
	if header.from:
		return UiLabel.translate("ui.records.from") % [file_time(header.from.file), int(header.from.turn)]
	return ""


## 难度的名字（认不得的写原样）
static func difficulty_name(id: String) -> String:
	var key := "ui.records.difficulty_" + id
	var text := UiLabel.translate(key)
	return id if text == key else text


# ---- 内部 ----

func _add_background() -> void:
	var background := TextureRect.new()
	background.texture = preload("res://assets/backgrounds/battle.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(background)
	var shade := ColorRect.new()
	shade.color = Color(0.016, 0.02, 0.05, 0.82)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)


## 左上角：返回、标题、几局
func _build_head() -> void:
	_head.add_theme_constant_override("separation", 22)
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	var back_button := HitButton.make(BACK_ICON, GameMenu.GEAR_SIZE)
	back_button.name = "Back"
	back_button.pressed.connect(func(): back.emit())
	_head.add_child(back_button)
	_head.add_child(UiLabel.title("ui.records.title", 46))
	_count = UiLabel.make("", UiStyle.SANS_MEDIUM, 26, Color(1, 0.94, 0.84, 0.75))
	_count.name = "Count"
	_count.size_flags_vertical = SIZE_SHRINK_CENTER
	_head.add_child(_count)
	add_child(_head)
	if not OS.has_feature("mobile"):
		_folder = UiButton.make("ui.records.open_folder", &"SmallButton", Vector2(0, 58))
		_folder.name = "OpenFolder"
		_folder.icon = FOLDER
		_folder.focus_mode = FOCUS_NONE
		_folder.pressed.connect(open_folder)
		add_child(_folder)


func _show_count() -> void:
	var n := RecordFiles.files(folder()).size()
	_count.text = tr("ui.solo.records") % n
	_empty.visible = n == 0


## 一行：里面写什么见 _fill，右边留着和删除；别的格式的只写时间和"来自旧版本"、读不了的只写一句，都能删
func _row(name: String) -> TilePanel:
	var touch: bool = global_var.touch
	var path := folder().path_join(name)
	var record := read(path)
	var row := TilePanel.new()
	row.set_meta("path", path)
	row.margins = Vector2(26, 10)
	row.custom_minimum_size.y = ROW[touch]
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 30)
	if record.is_empty() and format_of(path) > 0:
		var time := UiLabel.make(file_time(name), UiStyle.SANS_BOLD, 26, Color(1, 1, 1, 0.6))
		time.custom_minimum_size.x = 170
		line.add_child(time)
		var outdated := UiLabel.make(tr("ui.records.outdated"), UiStyle.SANS_MEDIUM, 24, Color(1, 1, 1, 0.5))
		outdated.name = "Outdated"
		outdated.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(outdated)
	elif record.is_empty():
		var broken := UiLabel.make("%s  %s" % [tr("ui.records.broken"), name], UiStyle.SANS_MEDIUM, 24, Color(1, 1, 1, 0.5))
		broken.size_flags_horizontal = SIZE_EXPAND_FILL
		line.add_child(broken)
	else:
		row.clickable = true
		row.pressed.connect(func(): open_record.emit(row.get_meta("path")))
		_fill(line, record)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", BUTTON_GAP[touch])
	if not record.is_empty():
		var keep := HitButton.make(KEEP_OFF, 54)
		keep.name = "Keep"
		_show_keep(keep, RecordFiles.kept(path))
		keep.pressed.connect(toggle_keep.bind(row))
		buttons.add_child(keep)
	var remove := HitButton.make(CLOSE_ICON, 54)
	remove.name = "Delete"
	remove.pressed.connect(delete.bind(row))
	buttons.add_child(remove)
	buttons.size_flags_vertical = SIZE_SHRINK_CENTER
	line.add_child(buttons)
	row.add_child(line)
	return row


## 一行里写什么：时间、怎么结束的、第几回合和难度、阵容
func _fill(line: HBoxContainer, record: Dictionary) -> void:
	var info := RunRecord.overview(record)
	line.add_child(_time(info.ended))
	var look: Array = ENDS.get(info.end, ENDS.abandon)
	line.add_child(_result_icon(RunLook.icon_of(look[0])))
	var words := VBoxContainer.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.custom_minimum_size.x = 210
	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 10)
	var result := UiLabel.make(tr(look[1]), UiStyle.SERIF_HEAVY, 30, look[2])
	result.name = "Result"
	head.add_child(result)
	if record.header.debug:
		var mark := TextureRect.new()
		mark.name = "DebugMark"
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		mark.texture = DEBUG
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.custom_minimum_size = Vector2(26, 26)
		mark.size_flags_vertical = SIZE_SHRINK_CENTER
		mark.modulate = DEBUG_TINT
		head.add_child(mark)
	words.add_child(head)
	words.add_child(UiLabel.make("%s · %s" % [tr("ui.adventure.round_n") % info.turn, difficulty_name(info.difficulty)],
		UiStyle.SANS_MEDIUM, 22, Color(1, 1, 1, 0.65)))
	var note := origin(record.header)
	if note:
		var origin_label := UiLabel.make(note, UiStyle.SANS_MEDIUM, 18, DEBUG_TINT)
		origin_label.name = "Origin"
		words.add_child(origin_label)
	line.add_child(words)
	var units := HBoxContainer.new()
	units.mouse_filter = MOUSE_FILTER_IGNORE
	units.add_theme_constant_override("separation", 8)
	units.size_flags_horizontal = SIZE_EXPAND_FILL
	for unit in info.lineup:
		var portrait := UnitPortrait.unit(unit, PORTRAIT[global_var.touch], self)
		portrait.size_flags_vertical = SIZE_SHRINK_CENTER
		units.add_child(portrait)
	line.add_child(units)


func _time(ended: String) -> Label:
	var time := UiLabel.make(short_time(ended), UiStyle.SANS_BOLD, 26, Color(1, 1, 1, 0.8))
	time.custom_minimum_size.x = 170
	return time


## 怎么结束的图标
func _result_icon(texture: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(56, 56)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	return icon


## 书签：留着的是实心的金色，没留着的是空心的
func _show_keep(button: HitButton, on: bool) -> void:
	button.icon = KEEP if on else KEEP_OFF
	button.modulate = UiStyle.GOLD if on else Color(1, 1, 1, 0.7)


func _layout() -> void:
	var safe := SafeArea.margins(get_viewport())
	var top: float = HitButton.top_inset() + safe.top
	_head.position = Vector2(safe.left + GameMenu.GEAR_INSET.x, top)
	_head.size = _head.get_combined_minimum_size()
	if _folder:
		_folder.size = _folder.get_combined_minimum_size()
		_folder.position = Vector2(size.x - safe.right - GameMenu.GEAR_INSET.x - GameMenu.GEAR_SIZE - 30 - _folder.size.x,
			top + (GameMenu.GEAR_SIZE - _folder.size.y) / 2)
	var width: float = minf(MAX_WIDTH, size.x - safe.left - safe.right - 120)
	var list_top: float = top + GameMenu.GEAR_SIZE + 34
	_scroll.position = Vector2(safe.left + (size.x - safe.left - safe.right - width) / 2, list_top)
	_scroll.size = Vector2(width + 20, size.y - list_top - maxf(20.0, safe.bottom))
	_empty.position = Vector2(0, size.y * 0.45)
	_empty.size = Vector2(size.x, 60)
