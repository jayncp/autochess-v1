class_name HostPanel
extends Modal
## 房间管理（只有房主有；样稿 mockups/versus/host_panel*，用户还在看，布局可能再改）：齿轮菜单里点开的一块面板，盖在备战、战斗上，换阶段时不关。
## 从上到下几段，各自一个函数，加减、换位置只改 _sections：
## - _top：暂停 / 继续；提前结束（活着的在座真人一个都没有时才能点）；
## - _asks：有人申请接管时，每个申请一条（拒绝、同意）；
## - _seats：每个座位一行：在线的真人能踢出，掉线的能换成人机，自己是皇冠；
## - _watchers：观战的人（观战位上的、出局了还在看的），能踢出。
## 数都从 client.room、client.view() 读（show_all），变了才重建；操作都是 client.ask。

const MAX_WIDTH := 1500.0
const ROW_H := {false: 80.0, true: 92.0}

var client: VersusClient
var _panel := PanelContainer.new()
var _key := ""


static func open(parent: Node, client_: VersusClient) -> HostPanel:
	var panel := HostPanel.new()
	panel.close_on_outside = true
	panel.client = client_
	parent.add_child(panel)
	panel.show_all(client_)
	return panel


func _init() -> void:
	super()
	add_child(VersusLook.dim())
	_panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(_panel)


func show_all(client_: VersusClient) -> void:
	client = client_
	var view := client.view()
	if view.is_empty():
		return
	var key := var_to_str([client.room, view.paused, view.phase == VersusRun.OVER, view.seats.map(func(s): return [s.life, s.alive, s.online, s.bot]), size])
	if key == _key:
		return
	_key = key
	for child in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()
	var safe := SafeArea.rect(get_viewport())
	var width := minf(safe.size.x - 80, MAX_WIDTH)
	var box := VersusLook.panel_box(Color("e9c46a"))
	box.set_content_margin_all(28)
	box.content_margin_left = 34
	box.content_margin_right = 34
	_panel.add_theme_stylebox_override("panel", box)
	_panel.custom_minimum_size.x = width
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 16)
	_panel.add_child(column)
	for section in _sections(view, width - 68):
		column.add_child(section)
	Dialog.add_close_button(_panel, close).name = "Close"
	_place.call_deferred()


func _place() -> void:
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = SafeArea.rect(get_viewport()).get_center() - _panel.size / 2


func _sections(view: Dictionary, width: float) -> Array:
	return [_title(), _top(view)] + _asks(view) + [_seats(view, width), _watchers(view)]


func _title() -> Control:
	var head := VersusLook.row(14)
	head.custom_minimum_size.y = 58
	head.add_child(VersusLook.icon_rect("users", 40, UiStyle.GOLD))
	head.add_child(UiLabel.title("ui.versus.manage", 38, 54.0))
	return head


func _top(view: Dictionary) -> Control:
	var line := VersusLook.row(24)
	line.name = "Top"
	var pause := _button("ui.versus.unpause" if view.paused else "ui.versus.pause", "play" if view.paused else "pre_battle", 66, func():
		client.ask("unpause" if view.paused else "pause"))
	pause.name = "Pause"
	if view.paused:
		pause.theme_type_variation = &"PrimaryButton"
	pause.disabled = view.phase == VersusRun.OVER
	line.add_child(pause)
	var finish := _button("ui.versus.finish", "skull", 66, func(): client.ask("finish"))
	finish.name = "Finish"
	finish.theme_type_variation = &"DangerButton"
	var humans: bool = view.seats.any(func(s): return s.alive and not s.bot and s.online)
	finish.disabled = humans or view.phase == VersusRun.OVER
	finish.modulate = Color(0.6, 0.6, 0.65, 0.6) if finish.disabled else Color.WHITE
	line.add_child(finish)
	if humans:
		var note := UiLabel.make("ui.versus.humans_left", UiStyle.SANS_MEDIUM, 22, Color("9fb0d8"))
		note.name = "Note"
		note.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(note)
	return line


func _asks(view: Dictionary) -> Array:
	var list := []
	for ask in client.room.asks:
		var asker := _person(ask.no)
		var target: Dictionary = client.room.seats[ask.seat]
		var bar := PanelContainer.new()
		bar.name = "Ask%d" % ask.no
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 0.85, 0.54, 0.12)
		box.border_color = Color(UiStyle.GOLD, 0.7)
		box.set_border_width_all(2)
		box.set_corner_radius_all(10)
		box.content_margin_left = 16
		box.content_margin_right = 16
		box.content_margin_top = 8
		box.content_margin_bottom = 8
		bar.add_theme_stylebox_override("panel", box)
		var line := VersusLook.row(14)
		line.add_child(VersusFace.make(asker.get("avatar", ""), 56, -1))
		line.add_child(VersusLook.name_label(asker.get("name", ""), 26, Color.WHITE))
		var text := UiLabel.make("ui.versus.asks_for", UiStyle.SANS_MEDIUM, 26, Color("cdd8f5"))
		text.size_flags_vertical = SIZE_SHRINK_CENTER
		line.add_child(text)
		line.add_child(VersusFace.make(target.avatar, 56, ask.seat, view.seats[ask.seat].life))
		line.add_child(VersusLook.who(target.name, ask.seat, 26, 260))
		line.add_child(_spacer())
		var no := _button("ui.versus.refuse", "", 54, func(): client.ask("answer", [ask.no, false]))
		no.name = "Refuse"
		line.add_child(no)
		var yes := _button("ui.versus.accept", "check", 54, func(): client.ask("answer", [ask.no, true]))
		yes.name = "Accept"
		yes.theme_type_variation = &"PrimaryButton"
		line.add_child(yes)
		bar.add_child(line)
		list.append(bar)
	return list


func _seats(view: Dictionary, width: float) -> Control:
	var grid := GridContainer.new()
	grid.name = "Seats"
	grid.columns = 2
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10 if not global_var.touch else 18)
	for i in view.seats.size():
		var info: Dictionary = view.seats[i]
		var row := PanelContainer.new()
		row.name = "Seat%d" % i
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.custom_minimum_size = Vector2((width - 18) / 2, ROW_H[global_var.touch])
		row.modulate.a = 1.0 if info.alive else 0.5
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.024, 0.03, 0.086, 0.8)
		box.border_color = Color(1, 1, 1, 0.12)
		box.set_border_width_all(2)
		box.set_corner_radius_all(10)
		box.content_margin_left = 10
		box.content_margin_right = 16
		row.add_theme_stylebox_override("panel", box)
		var line := VersusLook.row(14)
		line.add_child(VersusFace.make(info.avatar, 64, i, info.life, false, not info.alive))
		line.add_child(VersusLook.who(info.name, i, 28, 240))
		for state in VersusLook.states_of(info):
			line.add_child(VersusLook.state_mark(state, 40))
		line.add_child(_spacer())
		var no: int = client.room.seats[i].no
		if no and no == client.no:
			line.add_child(VersusLook.state_mark("host", 44))
		elif info.alive and not info.bot and info.online:
			line.add_child(_kick(no))
		elif info.alive and not info.bot:
			var to_bot := _button("ui.versus.to_bot", "bot", 54, func(): client.ask("to_bot", [i]))
			to_bot.name = "ToBot"
			line.add_child(to_bot)
		row.add_child(line)
		grid.add_child(row)
	return grid


## 观战的：观战位上的，和出局了还连着的（接管了别的座位、还在打的不算）；自己不列
func _watchers(view: Dictionary) -> Control:
	var line := VersusLook.row(16)
	line.name = "Watchers"
	line.custom_minimum_size.y = 64
	line.add_child(VersusLook.icon_rect("eye", 28, Color("9fb0d8")))
	var title := UiLabel.make("ui.versus.watchers", UiStyle.SANS_BOLD, 24, Color("9fb0d8"))
	title.size_flags_vertical = SIZE_SHRINK_CENTER
	line.add_child(title)
	var people: Array = client.room.watchers.duplicate()
	var seen := range(view.seats.size()).filter(func(i): return view.seats[i].alive).map(func(i): return client.room.seats[i].no)
	for i in view.seats.size():
		var info: Dictionary = view.seats[i]
		var seat: Dictionary = client.room.seats[i]
		if not info.alive and not info.bot and info.online and not seat.no in seen:
			seen.append(seat.no)
			people.append(seat)
	for person in people:
		if person.no == client.no:
			continue
		var chip := PanelContainer.new()
		chip.mouse_filter = MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.024, 0.03, 0.086, 0.8)
		box.border_color = Color(1, 1, 1, 0.14)
		box.set_border_width_all(2)
		box.set_corner_radius_all(32)
		box.content_margin_left = 6
		box.content_margin_right = 14
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		chip.add_theme_stylebox_override("panel", box)
		var inside := VersusLook.row(14)
		inside.add_child(VersusFace.make(person.avatar, 52, -1))
		inside.add_child(VersusLook.name_label(person.name, 24, Color.WHITE))
		inside.add_child(_kick(person.no))
		chip.add_child(inside)
		line.add_child(chip)
	return line


func _person(no: int) -> Dictionary:
	for person in client.room.watchers + client.room.seats:
		if person and person.no == no:
			return person
	return {}


func _kick(no: int) -> UiButton:
	var button := _button("ui.versus.kick", "", 54, func(): client.ask("kick", [no]))
	button.name = "Kick"
	return button


func _button(key: String, icon: String, height: float, action: Callable) -> UiButton:
	var button := UiButton.make(key, &"", Vector2(HitButton.HIT, height), 26 if height > 60 else 23)
	button.touch_hit = true
	button.focus_mode = FOCUS_NONE
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	if icon:
		button.icon = VersusLook.icon(icon)
		button.add_theme_constant_override("icon_max_width", 26)
		button.add_theme_constant_override("h_separation", 10)
	button.pressed.connect(action)
	return button


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	return spacer
