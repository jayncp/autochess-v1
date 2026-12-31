class_name PlayerDetail
extends Modal
## 多人里一个人的细看（样稿 mockups/versus/build_list_open*）：玩家列表里点一行、备战页上点玩家的一列的一格、
## 点这一回合的对手、点左下角自己的牌子打开。
## 上面一行是头像圈、名字、生命、等级、金币、手牌、连胜连败、状态（出局的写第几回合出局、第几名）；中间是他场上的牌（完整的卡，带着加成，点一张是这张牌的细看）；
## 下面是天赋和说明，两列，多了上下滚。边是座位的颜色，打他的镜像时是紫的。开着的时候跟着变（show_view）。

const MAX_WIDTH := {false: 1800.0, true: 2000.0}
const CARD_GAP := 16.0
const TALENTS_H := 216.0

var seat := 0
var peek := CardPeek.new()
var _panel := PanelContainer.new()
var _key := ""


static func open(parent: Node, view: Dictionary, seat_: int, foe: int, mirror: bool) -> PlayerDetail:
	var detail := PlayerDetail.new()
	detail.close_on_outside = true
	detail.allow_peek = true
	detail.seat = seat_
	parent.add_child(detail)
	detail.show_view(view, foe, mirror)
	return detail


func _init() -> void:
	super()
	add_child(VersusLook.dim())
	_panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(_panel)
	add_child(peek)


func show_view(view: Dictionary, foe: int, mirror_: bool) -> void:
	var info: Dictionary = view.seats[seat]
	var mirror := mirror_ and seat == foe
	var key := var_to_str([info, mirror, size])
	if key == _key:
		return
	_key = key
	peek.cancel()
	for child in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()
	var safe := SafeArea.rect(get_viewport())
	var width: float = minf(safe.size.x - 40, MAX_WIDTH[global_var.touch])
	var color: Color = UiStyle.MIRROR if mirror else UiStyle.SEATS[seat]
	var box := VersusLook.panel_box(color, 3, Color(color, 0.3))
	box.set_content_margin_all(28)
	box.content_margin_left = 36
	box.content_margin_right = 36
	_panel.add_theme_stylebox_override("panel", box)
	_panel.custom_minimum_size.x = width
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 18)
	_panel.add_child(column)
	var head := VersusLook.row(22)
	head.name = "Head"
	head.add_child(VersusFace.make(info.avatar, 96, seat, info.life, mirror, not info.alive))
	head.add_child(VersusLook.who(info.name, seat, 40, 420, mirror))
	head.add_child(VersusLook.life_label(info.life, 46))
	head.add_child(VersusLook.level_mark(info.level, 58))
	head.add_child(VersusLook.gold_mark(info.gold, 32, 104))
	head.add_child(VersusLook.hand_mark(info.hand, 32, 84))
	head.add_child(VersusLook.streak_mark(info.streak, 22))
	for state in VersusLook.states_of(info):
		head.add_child(VersusLook.state_mark(state, 44))
	if not info.alive:
		var out := UiLabel.make(tr("ui.versus.out_rank") % [info.out_turn, info.rank], UiStyle.SERIF_HEAVY, 26, Color("c9cfe4"))
		out.name = "OutNote"
		out.size_flags_vertical = SIZE_SHRINK_CENTER
		head.add_child(out)
	column.add_child(head)
	# 牌：七张并排放得下，矮的屏幕上再缩小
	var talents: Array = info.talents
	var rows := ceili(talents.size() / 2.0)
	var talents_h := minf(rows * 90.0, TALENTS_H)
	var full := BoardLayout.card_height(1, false)
	var by_height := (safe.size.y - 40 - 56 - 96 - 36 - talents_h) / full
	var s := minf(0.86, minf((width - 72 - 6 * CARD_GAP) / 7 / CardFace.WIDTH, by_height))
	var cards := VersusLook.row(int(CARD_GAP))
	cards.name = "Cards"
	for unit in info.lineup:
		var holder := PickLayer.foe_card(unit, peek, self)
		holder.custom_minimum_size = Vector2(CardFace.WIDTH, full) * s
		var face: CardFace = holder.get_meta("face")
		face.display_scale = s
		face.position = holder.custom_minimum_size / 2
		cards.add_child(holder)
	if info.lineup.is_empty():
		var empty := Control.new()
		empty.custom_minimum_size.y = full * s
		empty.mouse_filter = MOUSE_FILTER_IGNORE
		cards.add_child(empty)
	column.add_child(cards)
	if talents:
		column.add_child(_talents(talents, talents_h, width - 72))
	Dialog.add_close_button(_panel, close).name = "Close"
	_panel.reset_size()
	_place.call_deferred()


func _place() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = SafeArea.rect(get_viewport()).get_center() - _panel.size / 2


func _talents(talents: Array, height: float, width: float) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "Talents"
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = MOUSE_FILTER_PASS
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	for entry in talents:
		var bar := PanelContainer.new()
		bar.mouse_filter = MOUSE_FILTER_PASS
		bar.custom_minimum_size = Vector2((width - 16 - 20) / 2, 80)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.024, 0.03, 0.086, 0.8)
		var quality := int(TalentDB.talent(entry.id).quality) if TalentDB.has(entry.id) else 1
		box.border_color = {1: Color(0.78, 0.82, 0.88, 0.4), 2: Color(1, 0.85, 0.54, 0.4), 3: Color(0.82, 0.6, 1, 0.6)}[quality]
		box.set_border_width_all(2)
		box.set_corner_radius_all(10)
		box.content_margin_left = 10
		box.content_margin_right = 16
		box.content_margin_top = 6
		box.content_margin_bottom = 6
		bar.add_theme_stylebox_override("panel", box)
		var line := VersusLook.row(14)
		if TalentDB.has(entry.id):
			line.add_child(TalentBadge.make(entry.id, 56))
		var desc := TalentTip.desc_label(entry.id, 21)
		desc.size_flags_horizontal = SIZE_EXPAND_FILL
		desc.size_flags_vertical = SIZE_SHRINK_CENTER
		desc.max_lines_visible = 3
		line.add_child(desc)
		bar.add_child(line)
		grid.add_child(bar)
	scroll.add_child(grid)
	return scroll
