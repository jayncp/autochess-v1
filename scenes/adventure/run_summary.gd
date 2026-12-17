class_name RunSummary
extends Control
## 一局结束的整页（docs/design/ui.md 6.9，样稿 mockups/adventure/result_out_*.png、result_stop_*.png、result_clear_*.png），
## 一个页面三种样子：出局（裂开的心）、止步（最后一个回合没打赢、结束了这一局：灰的王冠、银灰的字）、通关（王冠、金色的大字、
## 后面一圈光芒、各块金框）。内容：四块数（回合、胜场、生命、天赋：三个座，有额外的天赋时竖线后面小一点的徽章）、每个回合的结果一条（RoundTrack，没打到的淡）、
## 最后的阵容（头像，点一下是细看）和"阵容码"（只能导出）、这一局挣到的钻石（一个圆角的长条；从对局记录接出来的一局换成一行
## "接自对局记录，不计奖励"）、
## "主菜单""对局记录"（有这一局的记录文件时）"再来一局"。这一局结束时拿到了皮肤（第一次通关一档难度）时，进来先弹获得皮肤的提示（SkinGain），
## "去图鉴看看"发 to_book。
## 右上角齿轮（设置、返回主菜单）。
## 数都来自结束时的 AdventureRun（它的 summary 和回合表）。

signal to_menu
signal again
## 进这一局的对局记录（record_path）
signal to_record
## 去图鉴看刚拿到的皮肤（skin 是第一张）
signal to_book(skin: String)

const HOME := preload("res://assets/ui/icons/home.png")
const CODE := preload("res://assets/ui/icons/code.png")
const RECORD := preload("res://assets/ui/icons/record.png")
## 三种样子：标题、上面的图标、字的渐变（上中下）、块的边
const LOOKS := {
	"out": {"title": "ui.adventure.out", "icon": "life_sealed", "colors": [Color.WHITE, Color("e6e2ee"), Color("9a94a8")], "line": Color(1, 1, 1, 0.35)},
	"stop": {"title": "ui.adventure.stop", "icon": "crown_gray", "colors": [Color.WHITE, Color("dfe4ee"), Color("8e96a8")], "line": Color(1, 1, 1, 0.35)},
	"clear": {"title": "ui.adventure.clear", "icon": "round_final", "colors": [Color.WHITE, Color(1, 0.914, 0.69), Color(0.851, 0.659, 0.29)], "line": UiStyle.GOLD},
}

## 阵容码、底下的大按钮的高（PC、手机）
const CODE_H := {false: 66.0, true: HitButton.PHONE_BUTTON}
const BUTTON_H := {false: 84.0, true: HitButton.PHONE_PRIMARY}

var run: AdventureRun
var info := {}
## 这一局的对局记录文件；没有（没写文件）是 ""，不放"对局记录"
var record_path := ""
## 这一局结束时新拿到的皮肤（SkinDB.grant）；没有是 []
var new_skins: Array = []
var _column := VBoxContainer.new()
var _rays := Control.new()
var _again: UiButton
var _menu_button: UiButton


static func create(run_: AdventureRun, record_path_ := "", new_skins_ := []) -> RunSummary:
	var page := RunSummary.new()
	page.run = run_
	page.info = run_.summary()
	page.record_path = record_path_
	page.new_skins = new_skins_
	return page


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var background := TextureRect.new()
	background.texture = preload("res://assets/backgrounds/battle.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(background)
	var shade := ColorRect.new()
	shade.color = Color(0.016, 0.02, 0.05, 0.78)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	var look: Dictionary = LOOKS[info.end]
	_rays.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_rays.mouse_filter = MOUSE_FILTER_IGNORE
	_rays.visible = info.end == "clear"
	_rays.draw.connect(_draw_rays)
	add_child(_rays)
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_theme_constant_override("separation", 22)
	_column.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_column.mouse_filter = MOUSE_FILTER_IGNORE
	_column.sort_children.connect(_rays.queue_redraw)
	add_child(_column)
	var icon := TextureRect.new()
	icon.texture = RunLook.icon_of(look.icon)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(96, 96)
	icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	_column.add_child(icon)
	var title := UiLabel.title(look.title, 104, 130.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 3:
		title.material.set_shader_parameter(["top_color", "mid_color", "bottom_color"][i], look.colors[i])
	_column.add_child(title)
	_column.add_child(_stats(look.line))
	var track_box := _block(look.line)
	var track := RoundTrack.new()
	track.icon = 40.0
	track.show_run(run, true)
	track.custom_minimum_size.x = 1200
	track_box.add_child(track)
	_column.add_child(track_box)
	_column.add_child(_lineup_row(look.line))
	_column.add_child(_diamond_row(look.line) if info.from.is_empty() else _no_reward_row(look.line))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 48)
	_menu_button = _button("ui.adventure.main_menu", HOME, false)
	_menu_button.name = "MainMenu"
	_menu_button.pressed.connect(func(): to_menu.emit())
	buttons.add_child(_menu_button)
	if record_path:
		var record := _button("ui.records.title", RECORD, false)
		record.name = "Record"
		record.pressed.connect(func(): to_record.emit())
		buttons.add_child(record)
	_again = _button("ui.adventure.again", null, true)
	_again.name = "Again"
	_again.pressed.connect(func(): again.emit())
	buttons.add_child(_again)
	_column.add_child(buttons)
	GameMenu.add_gear(self, open_menu)
	if new_skins:
		SkinGain.open(self, new_skins).to_book.connect(func(): to_book.emit(new_skins[0]))


## 齿轮菜单：继续、设置、返回主菜单
func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, "ui.adventure.main_menu", HOME)
	menu.back_pressed.connect(func(): to_menu.emit())
	return menu


## 四块数：回合（打到第几回合 / 一共几回合）、胜场、生命（几颗心，上限被扣掉的是裂开的灰心）、天赋（徽章，没到的是座）
func _stats(line: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(_stat("ui.adventure.round", RunLook.round_value(info.turn, info.rounds, 52), line))
	row.add_child(_stat("ui.adventure.wins", UiLabel.make(str(info.wins), UiStyle.SANS_BOLD, 52, Color.WHITE), line))
	var hearts := HBoxContainer.new()
	hearts.alignment = BoxContainer.ALIGNMENT_CENTER
	hearts.add_theme_constant_override("separation", 4)
	for kind in RunLook.hearts_of(run):
		var heart := TextureRect.new()
		heart.texture = RunLook.icon_of(kind)
		heart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart.custom_minimum_size = Vector2(32, 32)
		hearts.add_child(heart)
	row.add_child(_stat("ui.adventure.life", hearts, line))
	var talents := HBoxContainer.new()
	talents.name = "Talents"
	talents.alignment = BoxContainer.ALIGNMENT_CENTER
	talents.add_theme_constant_override("separation", 8)
	for i in info.talent_rounds.size():
		talents.add_child(TalentBadge.make(info.seats[i], 46, info.talent_rounds[i]))
	# 额外的天赋（不占座的）：一道竖线后面，小一点
	if info.extras:
		var bar := ColorRect.new()
		bar.color = Color(UiStyle.GOLD, 0.35)
		bar.custom_minimum_size = Vector2(1, 34)
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		talents.add_child(bar)
		for id in info.extras:
			var badge := TalentBadge.make(id, 36)
			badge.size_flags_vertical = SIZE_SHRINK_CENTER
			talents.add_child(badge)
	row.add_child(_stat("ui.adventure.mark_talent", talents, line))
	return row


func _stat(key: String, value: Control, line: Color) -> PanelContainer:
	var block := _block(line)
	block.custom_minimum_size = Vector2(180, 116)
	block.add_child(UiLabel.stat(key, value, 2))
	return block


## 最后的阵容：头像，右边"阵容码"（只能导出）
func _lineup_row(line: Color) -> PanelContainer:
	var block := _block(line)
	block.size_flags_horizontal = SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(UiLabel.ally_tag(tr("ui.adventure.lineup")))
	for unit in info.lineup:
		var portrait := UnitPortrait.unit(unit, 76, self)
		portrait.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(portrait)
	var code := _button("ui.adventure.lineup_code", CODE, false)
	code.name = "LineupCode"
	code.custom_minimum_size = Vector2(220, CODE_H[global_var.touch])
	code.add_theme_font_size_override("font_size", 26)
	code.size_flags_vertical = SIZE_SHRINK_CENTER
	code.pressed.connect(func(): LineupCodePanel.open(self, {2: info.lineup}, 2, false))
	row.add_child(code)
	block.add_child(row)
	return block


## 这一局挣到的钻石：钻石的图标，进度、强对手、通关三项（是 0 的不画），一道竖线后面是合计
func _diamond_row(line: Color) -> PanelContainer:
	var block := _diamond_block(line)
	block.name = "Diamonds"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.texture = RunLook.icon_of("diamond")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(44, 44)
	icon.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(icon)
	for key in ["progress", "strong", "clear"]:
		if info.diamonds[key] > 0:
			row.add_child(_diamond_part("ui.adventure.diamond_" + key, info.diamonds[key], 28, "Diamond_" + key))
	if row.get_child_count() > 1:
		var bar := ColorRect.new()
		bar.color = Color(UiStyle.GOLD, 0.35)
		bar.custom_minimum_size = Vector2(1, 30)
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(bar)
	row.add_child(_diamond_part("ui.adventure.diamond_total", run.diamond_total(), 36, "DiamondTotal"))
	block.add_child(row)
	return block


## 从对局记录接出来的一局（不给局外的奖励）：钻石那一条换成一行"接自对局记录，不计奖励"
func _no_reward_row(line: Color) -> PanelContainer:
	var block := _diamond_block(line)
	block.name = "NoReward"
	block.add_child(UiLabel.make(tr("ui.adventure.no_reward"), UiStyle.SERIF_HEAVY, 26, Color(1, 0.94, 0.84, 0.75)))
	return block


## 钻石的一项：小字的名字，后面"+N"
func _diamond_part(key: String, amount: int, font_size: int, node_name: String) -> HBoxContainer:
	var part := HBoxContainer.new()
	part.name = node_name
	part.add_theme_constant_override("separation", 10)
	part.mouse_filter = MOUSE_FILTER_IGNORE
	var caption := UiLabel.make(tr(key), UiStyle.SERIF_HEAVY, 22, Color(1, 0.94, 0.84, 0.75))
	caption.size_flags_vertical = SIZE_SHRINK_CENTER
	part.add_child(caption)
	var value := UiLabel.make("+%d" % amount, UiStyle.SANS_BOLD, font_size, Color.WHITE)
	value.name = "Amount"
	value.size_flags_vertical = SIZE_SHRINK_CENTER
	part.add_child(value)
	return part


## 钻石那一条的底：圆角的长条，边同各块
func _diamond_block(line: Color) -> PanelContainer:
	var block := _block(line)
	var box: StyleBoxFlat = block.get_theme_stylebox("panel")
	box.set_corner_radius_all(30)
	box.content_margin_left = 26
	box.content_margin_right = 30
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	return block


func _block(line: Color) -> PanelContainer:
	var block := PanelContainer.new()
	block.size_flags_horizontal = SIZE_SHRINK_CENTER
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.04, 0.1, 0.85)
	box.set_corner_radius_all(6)
	box.border_color = line
	box.set_border_width_all(2 if line == UiStyle.GOLD else 1)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 14
	box.content_margin_bottom = 14
	if line == UiStyle.GOLD:
		box.shadow_color = Color(1, 0.84, 0.47, 0.25)
		box.shadow_size = 14
	block.add_theme_stylebox_override("panel", box)
	return block


func _button(key: String, icon: Texture2D, primary: bool) -> UiButton:
	var button := UiButton.make(key, &"PrimaryButton" if primary else &"", Vector2(300, BUTTON_H[global_var.touch]), 34)
	button.icon = icon
	button.touch_hit = true
	button.focus_mode = FOCUS_NONE
	return button


## 通关：王冠后面一圈光芒
func _draw_rays() -> void:
	var title: Control = _column.get_child(0)
	var center := title.get_global_rect().get_center() - global_position
	var r := 760.0
	for i in 28:
		var a := deg_to_rad(i * 360.0 / 28)
		var w := deg_to_rad(2.2)
		_rays.draw_polygon(PackedVector2Array([center, center + Vector2.from_angle(a - w) * r, center + Vector2.from_angle(a + w) * r]),
			PackedColorArray([Color(1, 0.86, 0.5, 0.22), Color(1, 0.8, 0.45, 0), Color(1, 0.8, 0.45, 0)]))
	for i in 5:
		_rays.draw_circle(center, 60 + i * 50, Color(1, 0.86, 0.5, 0.05))
