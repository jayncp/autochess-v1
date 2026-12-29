class_name VersusColumn
extends Control
## 多人备战页右下的一列（样稿 mockups/versus/build_*、watch_build）：
## - 自己打时：这一回合的对手（VersusFoe；收起商店、下面有对方一排时不重复它）；玩家列表、整理手牌两个图标按钮和倒计时一行；最下面主按钮：
##   有天赋没选是"选天赋"，没准备是"准备"，准备了是绿的"已准备"（再点是取消），都准备了、跳到最后几秒是红的"即将开战"。
##   最后几秒里准备不能再变：没准备的灰着。
## - 观战时：上面一条"正在观战 某某"，中间一格一个头像圈（出局的灰着）切换看谁，下面是倒计时；看的是人机、或者掉线的真人时，
##   倒计时右边是"接管"，点了等房主同意（写着、灰着）。
## 整列贴着手牌那一排的底。点了做什么由页面接。

signal watch(seat: int)
## 申请接管正在看的座位
signal claim

const ICON := {false: 68.0, true: 84.0}
const ICON_GAP := {false: 12.0, true: 26.0}
const READY_H := {false: 64.0, true: 76.0}
const GAP := {false: 9.0, true: 12.0}
const FACE := {false: 56.0, true: 62.0}
const BAR_H := 50.0
const WATCH_TIMER_H := {false: 60.0, true: 72.0}
## 主按钮的样子 -> [翻译 key, 图标, VersusButton.tone, 灰不灰]
const MAIN := {
	"talent": ["ui.versus.pick_talent", "spark", "gold", false],
	"cards": ["ui.versus.ready", "", "gold", true],
	"idle": ["ui.versus.ready", "", "gold", false],
	"ready": ["ui.versus.is_ready", "check", "ready", false],
	"late": ["ui.versus.ready", "", "gold", true],
	"late_ready": ["ui.versus.is_ready", "check", "ready", true],
	"all": ["ui.versus.about_to_fight", "lock", "locked", true],
}

var foe := VersusFoe.new()
var list_button := VersusButton.make_icon(VersusLook.icon("users"))
var sort_button := VersusButton.make_icon(VersusLook.icon("sort"))
var timer := VersusTimer.new()
var main_button := VersusButton.new()
## 观战的那一套：上面一条、每个座位一个能点的头像
var watch_bar := PanelContainer.new()
var watch_box := Panel.new()
var cells: Array[Button] = []
var claim_button := VersusButton.new()
var watching := false
## 主按钮现在是哪一种（MAIN 的键）
var main := ""
## 收起商店、下面有对方一排时不画对手
var hide_foe := false
## 上面玩家的一列到页面的哪里为止：手牌那一排很高时，最上面的东西、点击范围不伸上去
var clear := 0.0
var _key := ""
var _area := [Vector2.ZERO, 0.0, 0.0, 0.0, false]


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	foe.name = "Foe"
	list_button.name = "List"
	sort_button.name = "Sort"
	timer.name = "Timer"
	main_button.name = "Main"
	main_button.theme_type_variation = &"PrimaryButton"
	main_button.focus_mode = FOCUS_NONE
	claim_button.name = "Claim"
	claim_button.theme_type_variation = &"PrimaryButton"
	claim_button.focus_mode = FOCUS_NONE
	claim_button.visible = false
	claim_button.pressed.connect(func(): claim.emit())
	watch_bar.name = "WatchBar"
	watch_bar.mouse_filter = MOUSE_FILTER_IGNORE
	watch_box.mouse_filter = MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.016, 0.024, 0.063, 0.8)
	back.border_color = Color(UiStyle.GOLD, 0.4)
	back.set_border_width_all(2)
	back.set_corner_radius_all(12)
	watch_box.add_theme_stylebox_override("panel", back)
	for control in [foe, list_button, sort_button, timer, main_button, watch_bar, watch_box, claim_button]:
		add_child(control)


## 摆在手牌那一排：左上角 at、宽 width、手牌那一排的高 hand_h；above 是这一排上面到队列的卡位还空多少
func layout(at: Vector2, width: float, hand_h: float, above: float, touch: bool) -> void:
	_area = [at, width, hand_h, above, touch]
	position = at
	size = Vector2(width, hand_h)
	timer.font_size = 46 if touch else 40
	main_button.add_theme_font_size_override("font_size", 32 if touch else 28)
	if watching:
		_layout_watch(width, hand_h, touch)
	else:
		_layout_play(width, hand_h, above, touch)


func relayout() -> void:
	layout(_area[0], _area[1], _area[2], _area[3], _area[4])


func _layout_play(width: float, hand_h: float, above: float, touch: bool) -> void:
	var icon: float = ICON[touch]
	var foe_h := VersusFoe.height()
	var used: float = foe_h + icon + READY_H[touch]
	var gap := clampf((hand_h - used) / 2, 4, GAP[touch])
	main_button.size = Vector2(width, READY_H[touch])
	main_button.position = Vector2(0, hand_h - READY_H[touch])
	var row_y: float = main_button.position.y - gap - icon
	for i in 2:
		var button: VersusButton = [list_button, sort_button][i]
		button.position = Vector2(i * (icon + ICON_GAP[touch]), row_y)
		button.size = Vector2.ONE * icon
	var timer_x: float = 2 * icon + ICON_GAP[touch] + GAP[touch] + (2 if touch else 0)
	timer.position = Vector2(timer_x, row_y)
	timer.size = Vector2(width - timer_x, icon)
	foe.position = Vector2(0, row_y - gap - foe_h)
	foe.size = Vector2(width, foe_h)
	if not touch:
		return
	# 手机上点击范围往 110 扩，碰上旁边的就停：图标按钮左右各占一半的空、上下占掉和对手那块之间的空；主按钮往下到这一排的底
	var side: float = ICON_GAP[touch] / 2
	for button in [list_button, sort_button]:
		var up := gap if foe.visible else HitButton.HIT - icon
		button.hit = Rect2(-side, -up, icon + 2 * side, icon + up + gap / 2)
	main_button.hit = Rect2(0, -gap / 2, width, READY_H[touch] + gap / 2)
	var up := clampf(minf(maxf(0, above - 2) + foe.position.y, position.y + foe.position.y - clear), 0, 20)
	foe.hit = Rect2(0, -up, width, foe_h + up)


func _layout_watch(width: float, hand_h: float, touch: bool) -> void:
	var gap: float = GAP[touch]
	var start := maxf(0, clear - position.y)
	watch_bar.position = Vector2(0, start)
	watch_bar.size = Vector2(width, BAR_H)
	var timer_h: float = WATCH_TIMER_H[touch]
	timer.position = Vector2(0, hand_h - timer_h)
	timer.size = Vector2(width, timer_h)
	if claim_button.visible:
		claim_button.add_theme_font_size_override("font_size", 26 if touch else 22)
		var claim_w := maxf(width * 0.54, claim_button.get_combined_minimum_size().x)
		timer.size.x = width - claim_w - gap
		claim_button.size = Vector2(claim_w, timer_h)
		claim_button.position = Vector2(width - claim_w, timer.position.y)
		if touch:  # 往下、往右伸，不碰上面的头像
			claim_button.hit = Rect2(-gap / 2, -gap / 2, claim_w + gap, timer_h + gap / 2 + maxf(0, HitButton.HIT - timer_h - gap / 2))
	var rows := ceili(cells.size() / 4.0)
	# 头像的格子把中间占满：手机上越大越好点；PC 上不比 74 高
	var room := hand_h - start - timer_h - BAR_H - 2 * gap
	var cell_h := room / maxf(1, rows) if touch else minf(74, room / maxf(1, rows))
	var top := hand_h - timer_h - gap - cell_h * rows
	if not touch:
		watch_bar.position.y = top - gap - BAR_H
	watch_box.position = Vector2(0, top)
	watch_box.size = Vector2(width, cell_h * rows)
	for i in cells.size():
		cells[i].position = Vector2((i % 4) * width / 4, top + (i / 4) * cell_h)
		cells[i].size = Vector2(width / 4, cell_h)


## 按现在的样子画：view 是 VersusClient.view()，foe_seat、mirror 是这一回合的对手（VersusBuild.foe_of），waiting 是还有什么没选（RunState.waiting），
## asked 是自己申请了接管哪个座位、还在等房主（没有是 -1）
func show_view(view: Dictionary, foe_seat: int, mirror: bool, waiting: String, asked := -1) -> void:
	watching = view.me < 0
	for control in [list_button, sort_button, main_button]:
		control.visible = not watching
	for control in [watch_bar, watch_box] + cells:
		control.visible = watching
	_show_claim(view, asked)
	if watching:
		foe.visible = false
		_show_watch(view)
		return
	foe.show_foe(-1 if hide_foe else foe_seat, view.seats[foe_seat] if foe_seat >= 0 else {}, mirror, view.frozen)
	var which := main_of(view, waiting)
	if which != main:
		main = which
		var look: Array = MAIN[which]
		main_button.text = look[0]
		main_button.mark = VersusLook.icon(look[1]) if look[1] else null
		main_button.tone = look[2]
		main_button.disabled = look[3]


## 主按钮是哪一种
static func main_of(view: Dictionary, waiting: String) -> String:
	if waiting == "pending_talent":
		return "talent"
	if waiting:
		return "cards"
	var ready: bool = view.seats[view.me].ready
	if not view.frozen:
		return "ready" if ready else "idle"
	# 冻结了：在座的真人和人机都准备了就是"即将开战"
	var needed: Array = view.seats.filter(func(s): return s.alive and (s.bot or s.online))
	return "all" if needed.all(func(s): return s.ready) else ("late_ready" if ready else "late")


func _show_claim(view: Dictionary, asked: int) -> void:
	var info: Dictionary = view.seats[view.seat]
	var can: bool = watching and info.alive and (info.bot or not info.online)
	var waits: bool = can and asked == view.seat
	var word := "ui.versus.claim_wait" if waits else "ui.versus.claim"
	claim_button.disabled = waits
	if claim_button.visible != can or claim_button.text != word:
		claim_button.text = word
		claim_button.visible = can
		relayout()


func _show_watch(view: Dictionary) -> void:
	var rows: Array = view.seats.map(func(s): return [s.name, s.avatar, s.life, s.alive])
	var key := var_to_str([view.seat, rows])
	if key == _key and cells.size() == view.seats.size():
		return
	_key = key
	while cells.size() < view.seats.size():
		var i := cells.size()
		var cell := Button.new()
		cell.name = "Watch%d" % i
		cell.flat = true
		cell.focus_mode = FOCUS_NONE
		cell.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "disabled"]:
			cell.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		cell.pressed.connect(func(): watch.emit(i))
		add_child(cell)
		cells.append(cell)
	for i in cells.size():
		var cell := cells[i]
		for child in cell.get_children():
			cell.remove_child(child)
			child.queue_free()
		var info: Dictionary = view.seats[i]
		cell.disabled = not info.alive
		var d: float = FACE[global_var.touch]
		if i == view.seat:
			var ring := Control.new()
			ring.name = "Ring"
			ring.mouse_filter = MOUSE_FILTER_IGNORE
			ring.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			ring.draw.connect(func(): ring.draw_circle(ring.size / 2, d / 2 + 4, Color.WHITE, true, -1, true))
			cell.add_child(ring)
		var center := CenterContainer.new()
		center.mouse_filter = MOUSE_FILTER_IGNORE
		center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		center.add_child(VersusFace.make(info.avatar, d, i, info.life, false, not info.alive))
		cell.add_child(center)
	var who: Dictionary = view.seats[view.seat]
	var color := UiStyle.SEATS[view.seat]
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.016, 0.024, 0.063, 0.92)
	back.border_color = color
	back.set_border_width_all(2)
	back.set_corner_radius_all(25)
	back.shadow_color = Color(color, 0.4)
	back.shadow_size = 12
	watch_bar.add_theme_stylebox_override("panel", back)
	for child in watch_bar.get_children():
		watch_bar.remove_child(child)
		child.queue_free()
	var line := VersusLook.row(10)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(VersusLook.icon_rect("eye", 30, Color("e8ecf8")))
	line.add_child(UiLabel.make("ui.versus.watching", UiStyle.SERIF_HEAVY, 22, Color("e8ecf8")))
	line.add_child(VersusLook.who(who.name, view.seat, 24, 160))
	watch_bar.add_child(line)
	relayout()
