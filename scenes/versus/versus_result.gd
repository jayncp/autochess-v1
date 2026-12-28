class_name VersusResult
extends Control
## 多人一局结束的页面：这一期最简单的一版，只有一列"第几名、谁、第几回合出局"和"退出"（正式的名次表是第 4 期，docs/plans/multiplayer.md）

signal leave_room

var view := {}


static func create(view_: Dictionary) -> VersusResult:
	var page := VersusResult.new()
	page.name = "VersusResult"
	page.view = view_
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
	add_child(VersusLook.dim(0.78))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	var title := UiLabel.title("ui.versus.ranking", 60, 80.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var order := range(view.seats.size())
	order.sort_custom(func(a, b): return [view.seats[a].rank, a] < [view.seats[b].rank, b])
	for i in order:
		var info: Dictionary = view.seats[i]
		var line := VersusLook.row(20)
		line.name = "Rank%d" % i
		var rank := UiLabel.make(str(info.rank), UiStyle.SERIF_HEAVY, 44, UiStyle.GOLD if info.rank == 1 else Color(1, 1, 1, 0.75))
		rank.custom_minimum_size.x = 60
		rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_child(rank)
		line.add_child(VersusFace.make(info.avatar, 64, i))
		var who := VersusLook.who(info.name, i, 32, 300)
		who.custom_minimum_size.x = 300
		line.add_child(who)
		var note := UiLabel.make(tr("ui.versus.out_at") % info.out_turn if info.out_turn else "", UiStyle.SANS_MEDIUM, 24, Color(1, 0.94, 0.84, 0.7))
		note.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(note)
		column.add_child(line)
	column.add_child(Dialog.gap(10))
	var leave := UiButton.make("ui.versus.quit", &"PrimaryButton", Vector2(260, HitButton.PHONE_BUTTON), 32)
	leave.name = "Leave"
	leave.touch_hit = true
	leave.size_flags_horizontal = SIZE_SHRINK_CENTER
	leave.pressed.connect(func(): leave_room.emit())
	column.add_child(leave)
	GameMenu.add_gear(self, open_menu)


func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, "ui.versus.leave", preload("res://assets/ui/icons/home.png"))
	menu.back_pressed.connect(func(): leave_room.emit())
	return menu
