class_name VersusRoom
extends Control
## 多人的准备房间（样稿 mockups/versus/room_*）：一块面板，左边座位两列（1–4 号在左、5–8 号在右），右边是人数、密码、观战位、去观战和开始。
## 座位一条：座位号、头像圈、名字、状态。自己那条亮着，上面是"准备"按钮；房主（皇冠压在头像圈左上角）能加人机、去掉人机、踢人、
## 切人数、改密码、开始。空位上有"坐下"，点整条也行：观战的人坐下，坐着的人换过去（准备取消）。
## 继续上次的房间（RESUME）也是这一页：座位按存档列着，没回来的灰着、房主可以换成人机，出局的写第几名；不能换座位、切人数，"开始"写"继续"。
## 都从 client.room 画（show_room），变了才重画；能不能做由房主那边查，这里只管按钮灰不灰。
## 面板下面是房主的地址（自己是房主时）：收不到广播的人照着手动填。线上的房间（样稿 online_room）是房间码和"复制加入信息"，谁都有。

signal leave_room

const PLATE_H := {false: 520.0, true: 560.0}
const FACE := {false: 70.0, true: 76.0}
const OK_TONE := [Color("1f6a2c"), Color("8dff7a"), Color("d8ffd0")]
const OFF_TONE := [Color(0.016, 0.024, 0.063, 0.8), Color(1, 1, 1, 0.25), Color(1, 1, 1, 0.45)]
const BOT_TONE := [Color("263451"), Color("9fb2d6"), Color("d4e0f6")]
const WAIT_TONE := [Color(0.016, 0.024, 0.063, 0.8), Color("ff9a4a"), Color("ffb070")]

var client: VersusClient
## 自己是房主
var hosting := false
## 房主的：别的设备填哪些地址能连进来（VersusSession.addresses），换了网会变
var addresses := Callable()
## 线上的房间的 {address, port, room}（VersusSession.room_invite），回不去了是 {}；局域网的不给
var invite := Callable()
var start_button: UiButton
## 每个座位的一条
var bars: Array = []
var _key := ""
var _plate := Panel.new()
var _head := HBoxContainer.new()
## 面板下面：房主的地址、手机当房主的提示
var _foot := VBoxContainer.new()
var _back: HitButton


static func create(client_: VersusClient, hosting_: bool) -> VersusRoom:
	var page := VersusRoom.new()
	page.name = "VersusRoom"
	page.client = client_
	page.hosting = hosting_
	return page


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var background := TextureRect.new()
	background.texture = preload("res://assets/backgrounds/setup.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(background)
	add_child(VersusLook.dim(0.25))
	_back = HitButton.make(GameMenu.BACK, GameMenu.GEAR_SIZE)
	_back.name = "Back"
	_back.pressed.connect(func(): leave_room.emit())
	add_child(_back)
	_head.mouse_filter = MOUSE_FILTER_IGNORE
	_head.add_theme_constant_override("separation", 22)
	add_child(_head)
	_plate.add_theme_stylebox_override("panel", VersusLook.panel_box(Color(UiStyle.GOLD, 0.6)))
	add_child(_plate)
	_foot.name = "Foot"
	_foot.mouse_filter = MOUSE_FILTER_IGNORE
	_foot.alignment = BoxContainer.ALIGNMENT_CENTER
	_foot.add_theme_constant_override("separation", 12)
	add_child(_foot)
	if addresses.is_valid() or invite.is_valid():
		var look := Timer.new()
		look.wait_time = 1.0
		look.autostart = true
		look.timeout.connect(show_room)
		add_child(look)
	GameMenu.add_gear(self, open_menu)
	client.changed.connect(show_room)
	resized.connect(func():
		_key = ""
		show_room())
	show_room()


func open_menu() -> GameMenu:
	var menu := GameMenu.open(self, "ui.versus.leave", preload("res://assets/ui/icons/home.png"))
	menu.back_pressed.connect(func(): leave_room.emit())
	return menu


## 自己坐在第几个座位，观战是 -1；出局之后接管了别的座位的人有两个，算还能打的那个（同 VersusHost._seat_of）
func my_seat() -> int:
	var seats: Array = client.room.seats
	var mine := range(seats.size()).filter(func(i): return seats[i] and seats[i].no == client.no)
	for i in mine:
		if seats[i].get("rank", 0) == 0:
			return i
	return mine[0] if mine else -1


## 按房间现在的样子重画；没变就不动
func show_room() -> void:
	var room := client.room
	var mine: Array = addresses.call() if addresses.is_valid() else []
	var online: Dictionary = invite.call() if invite.is_valid() else {}
	var key := var_to_str([room, mine, online])
	if key == _key or room.is_empty() or not room.stage in [VersusHost.PREP, VersusHost.RESUME]:
		return
	_key = key
	var touch: bool = global_var.touch
	var safe := SafeArea.margins(get_viewport())
	var top: float = HitButton.top_inset() + safe.top
	_back.position = Vector2(safe.left + GameMenu.GEAR_INSET.x, top)
	_back.size = Vector2.ONE * GameMenu.GEAR_SIZE
	for box in [_head, _plate, _foot]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var title := UiLabel.title(tr("ui.versus.room_of") % _owner_name(), 46)
	title.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	_head.add_child(title)
	if room.stage == VersusHost.RESUME:
		_head.add_child(VersusLook.chip(tr("ui.versus.turn") % client.room.get("turn", 0), "", VersusLook.CHIP, 24, 56))
	_head.position = Vector2(_back.position.x + GameMenu.GEAR_SIZE + (44 if touch else 22), top)
	_head.size = Vector2(0, GameMenu.GEAR_SIZE)
	var width: float = minf(size.x - safe.left - safe.right - (40 if touch else 80), 1900)
	var height: float = PLATE_H[touch]
	_plate.size = Vector2(width, height)
	_plate.position = Vector2(safe.left + (size.x - safe.left - safe.right - width) / 2, (size.y - height) / 2 + 30)
	_build_seats(Rect2(22, 22, roundf(width * 0.6), height - 44))
	_build_side(Rect2(44 + roundf(width * 0.6), 22, width - 66 - roundf(width * 0.6), height - 44))
	var under := _plate.position.y + height
	_foot.position = Vector2(_plate.position.x, under)
	_foot.size = Vector2(width, size.y - safe.bottom - under)
	if invite.is_valid():
		_build_invite(online)
	elif addresses.is_valid():
		_build_foot(mine)
	if hosting and global_var.touch and _foot.get_child_count():
		var tip := UiLabel.make("ui.versus.keep_open", UiStyle.SANS_MEDIUM, 24, Color("ffb070"))
		tip.name = "KeepOpen"
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_foot.add_child(tip)


func _owner_name() -> String:
	for person in client.room.seats + client.room.watchers:
		if person and person.no == client.room.owner:
			return person.name
	return client.name


# ---------- 座位 ----------

func _build_seats(area: Rect2) -> void:
	bars = []
	var count: int = client.room.seats.size()
	var per_column := 4 if count > 6 else 3
	var bar_w := (area.size.x - 14) / 2
	var bar_h := (area.size.y - (per_column - 1) * 10) / per_column
	for i in count:
		var bar := _seat_bar(i, client.room.seats[i])
		bar.position = area.position + Vector2((i / per_column) * (bar_w + 14), (i % per_column) * (bar_h + 10))
		bar.size = Vector2(bar_w, bar_h)
		_plate.add_child(bar)
		bars.append(bar)


func _seat_bar(i: int, seat: Dictionary) -> Panel:
	var room := client.room
	var mine := my_seat()
	var me := i == mine
	var color := UiStyle.SEATS[i]
	var bar := Panel.new()
	bar.name = "Seat%d" % i
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.27, 0.21, 0.06, 0.65) if me else Color(0.024, 0.03, 0.086, 0.8)
	box.border_color = Color(color, 1.0 if me else 0.7) if seat else Color(1, 1, 1, 0.14)
	box.set_border_width_all(3 if me else 2)
	box.set_corner_radius_all(10)
	if me:
		box.shadow_color = Color(color, 0.4)
		box.shadow_size = 12
	bar.add_theme_stylebox_override("panel", box)
	var line := VersusLook.row(14)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.offset_left = 10
	line.offset_right = -14
	bar.add_child(line)
	line.add_child(_number(i, color if seat else Color("454b5e")))
	var d: float = FACE[global_var.touch]
	if seat.is_empty():
		line.add_child(_hole(d - 12))
		line.add_child(_spacer())
		if hosting:
			_action(line, "ui.versus.add_bot", "bot", "add_bot", [i]).name = "AddBot"
		if room.stage == VersusHost.PREP:
			_action(line, "ui.versus.sit", "", "sit", [i], mine < 0).name = "Sit"
			_sit_on_tap(bar, box, i)
		return bar
	var out: bool = seat.get("rank", 0) > 0
	var away: bool = not seat.online
	var face := VersusFace.make(seat.avatar, d, i, null, false, away or out)
	line.add_child(face)
	if seat.no and seat.no == room.owner:
		var crown := VersusLook.state_mark("host", 34)
		crown.position = Vector2(-10, -4)
		crown.size = Vector2(34, 34)
		# 出局、没回来的头像变灰，皇冠不跟着灰
		crown.use_parent_material = false
		face.add_child(crown)
	var label := VersusLook.name_label(seat.name, 26, Color(color, 0.55 if away or out else 1.0), 60)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(label)
	if out:
		line.add_child(VersusLook.chip(tr("ui.versus.rank") % seat.rank, "skull", OFF_TONE))
	elif seat.bot:
		line.add_child(VersusLook.chip("ui.versus.bot", "bot", BOT_TONE))
		if hosting and room.stage == VersusHost.PREP:
			_kick(line, "remove_bot", [i])
	elif me:
		var button := UiButton.make("ui.versus.is_ready" if seat.ready else "ui.versus.ready", &"" if seat.ready else &"PrimaryButton", Vector2(150, 58), 26)
		button.name = "Ready"
		button.touch_hit = true
		button.size_flags_vertical = SIZE_SHRINK_CENTER
		if seat.ready:
			button.icon = VersusLook.icon("check")
			button.add_theme_constant_override("icon_max_width", 26)
			_green(button)
		button.pressed.connect(func(): client.ask("ready", [not seat.ready]))
		line.add_child(button)
	elif away:
		line.add_child(VersusLook.chip("" if hosting else "ui.versus.waiting", "pre_battle", WAIT_TONE))
		if hosting and room.stage == VersusHost.RESUME:
			_action(line, "ui.versus.to_bot", "bot", "to_bot", [i]).name = "ToBot"
		elif hosting:
			_kick(line, "kick", [seat.no])
	else:
		line.add_child(VersusLook.chip("ui.versus.is_ready", "check", OK_TONE) if seat.ready else VersusLook.chip("ui.versus.not_ready", "", OFF_TONE))
		if hosting:
			_kick(line, "kick", [seat.no])
	return bar


## 空位整条都能点：指着时边亮一点，按下和松开在同一处才算（同 TilePanel）
func _sit_on_tap(bar: Panel, box: StyleBoxFlat, i: int) -> void:
	var press := [Vector2.INF]
	bar.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	bar.mouse_entered.connect(func(): box.border_color = Color(UiStyle.GOLD, 0.8))
	bar.mouse_exited.connect(func(): box.border_color = Color(1, 1, 1, 0.14))
	bar.gui_input.connect(func(event: InputEvent):
		if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			return
		if event.pressed:
			press[0] = event.global_position
		elif event.global_position.distance_to(press[0]) <= CardPeek.TAP_DISTANCE:
			press[0] = Vector2.INF
			Audio.play("click")
			client.ask("sit", [i]))


func _green(button: UiButton) -> void:
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("1c5a28") if state == "hover" else Color("16491f")
		box.border_color = OK_TONE[1]
		box.set_border_width_all(2)
		box.set_corner_radius_all(4)
		box.content_margin_left = 16
		box.content_margin_right = 16
		button.add_theme_stylebox_override(state, box)
	for font in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		button.add_theme_color_override(font, OK_TONE[2])


func _number(i: int, color: Color) -> Control:
	var disc := Control.new()
	disc.mouse_filter = MOUSE_FILTER_IGNORE
	disc.custom_minimum_size = Vector2(34, 34)
	disc.size_flags_vertical = SIZE_SHRINK_CENTER
	disc.draw.connect(func():
		disc.draw_circle(disc.size / 2, 17, Color.BLACK, true, -1, true)
		disc.draw_circle(disc.size / 2, 15.5, color, true, -1, true)
		UiDraw.centered(disc, UiStyle.SANS_BOLD, str(i + 1), disc.size / 2, 21, Color("10131f")))
	return disc


## 空位：虚线的圆
func _hole(d: float) -> Control:
	var hole := Control.new()
	hole.mouse_filter = MOUSE_FILTER_IGNORE
	hole.custom_minimum_size = Vector2(d, d)
	hole.size_flags_vertical = SIZE_SHRINK_CENTER
	hole.draw.connect(func():
		for k in 16:
			hole.draw_arc(hole.size / 2, d / 2 - 2, TAU * k / 16, TAU * (k + 0.55) / 16, 6, Color(1, 1, 1, 0.28), 3, true))
	return hole


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	return spacer


## 座位那一条上的一个小按钮：点了请房主做 op
func _action(line: HBoxContainer, key: String, icon: String, op: String, args: Array, primary := false) -> UiButton:
	var button := UiButton.make(key, &"PrimaryButton" if primary else &"", Vector2(120, 54), 24)
	button.touch_hit = true
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	if icon:
		button.icon = VersusLook.icon(icon)
		button.add_theme_constant_override("icon_max_width", 26)
		button.add_theme_constant_override("h_separation", 8)
	button.pressed.connect(func(): client.ask(op, args))
	line.add_child(button)
	return button


## 踢人、去掉人机的叉
func _kick(line: HBoxContainer, op: String, args: Array) -> void:
	var button := HitButton.make(Dialog.CLOSE_ICON, 54)
	button.name = "Kick"
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	button.pressed.connect(func(): client.ask(op, args))
	line.add_child(button)


# ---------- 右边 ----------

func _build_side(area: Rect2) -> void:
	var room := client.room
	var prep: bool = room.stage == VersusHost.PREP
	var column := VBoxContainer.new()
	column.name = "Side"
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 14)
	column.position = area.position
	column.size = area.size
	_plate.add_child(column)
	var row := VersusLook.row(14)
	if hosting and prep:
		var seg := SegmentBar.make(["ui.versus.eight", "ui.versus.six"], 0 if room.seats.size() == 8 else 1)
		seg.name = "Players"
		# 7、8 号坐着真人时房主不让切成 6 人
		seg.buttons[1].disabled = room.seats.slice(6).any(func(s): return s and not s.bot)
		seg.chose.connect(func(k: int): client.ask("set_players", [[8, 6][k]]))
		row.add_child(seg)
		var lock := HitButton.make(VersusLook.icon("lock" if room.password else "unlock"), 56)
		lock.name = "Password"
		lock.pressed.connect(func(): PasswordDialog.open(self, tr("ui.versus.password"), "ui.dialog.confirm", true).submitted.connect(func(text: String):
			client.ask("set_password", [text])))
		row.add_child(lock)
	else:
		row.add_child(VersusLook.chip(tr("ui.versus.players") % room.seats.size(), "users", VersusLook.CHIP, 24, 56))
		row.add_child(VersusLook.chip("", "lock" if room.password else "unlock", VersusLook.CHIP, 24, 56))
	column.add_child(row)
	column.add_child(_watchers(room.watchers))
	var buttons := VersusLook.row(18)
	if my_seat() >= 0 and prep:
		var stand := VersusButton.new()
		stand.text = "ui.versus.go_watch"
		stand.custom_minimum_size.y = 72
		stand.add_theme_font_size_override("font_size", 28)
		stand.name = "Stand"
		stand.touch_hit = true
		stand.mark = VersusLook.icon("eye")
		stand.size_flags_horizontal = SIZE_EXPAND_FILL
		stand.size_flags_vertical = SIZE_SHRINK_CENTER
		stand.disabled = room.watchers.size() >= VersusHost.MAX_WATCHERS
		stand.pressed.connect(func(): client.ask("stand"))
		buttons.add_child(stand)
	start_button = null
	if hosting:
		start_button = UiButton.make("ui.versus.start" if prep else "ui.versus.go_on", &"PrimaryButton", Vector2(0, 88), 36)
		start_button.name = "Start"
		start_button.touch_hit = true
		start_button.size_flags_horizontal = SIZE_EXPAND_FILL
		start_button.disabled = not can_start(room)
		start_button.pressed.connect(func(): client.ask("start"))
		buttons.add_child(start_button)
	if buttons.get_child_count():
		column.add_child(buttons)
	else:
		buttons.free()


## 能不能开始（VersusHost 的 start 的条件）：坐满、真人都准备了；继续上次的房间时没回来的不等
static func can_start(room: Dictionary) -> bool:
	return room.seats.all(func(s): return s and (s.bot or s.ready or s.get("rank", 0) > 0 or room.stage == VersusHost.RESUME and not s.online))


## 房主才有：找不到房间的人填哪个地址（Wi-Fi、Tailscale 的都列出来，IPv4 在前）；手机当房主时提醒一句不要切走
func _build_foot(mine: Array) -> void:
	var line := HFlowContainer.new()
	line.name = "Addresses"
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.alignment = FlowContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("h_separation", 12)
	line.add_theme_constant_override("v_separation", 8)
	var says := UiLabel.make("ui.versus.my_address" if mine else "ui.versus.no_port", UiStyle.SANS_MEDIUM, 24, Color(1, 1, 1, 0.75) if mine else Color("ffb070"))
	says.custom_minimum_size.y = 44
	says.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(says)
	for address: String in mine:
		var long := address.begins_with("[")
		var chip := VersusLook.chip("", "", VersusLook.CHIP, 24, 44)
		var label := UiLabel.make(address, UiStyle.SANS_BOLD, 18 if long else 26, Color(1, 1, 1, 0.7) if long else Color("ffe7a8"))
		label.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		chip.get_child(0).add_child(label)
		line.add_child(chip)
	_foot.add_child(line)


## 线上的：房间码、"复制加入信息"
func _build_invite(online: Dictionary) -> void:
	var line := VersusLook.row(16)
	line.name = "Invite"
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	_foot.add_child(line)
	if online.is_empty():
		line.add_child(UiLabel.make("ui.versus.room_gone", UiStyle.SANS_MEDIUM, 24, Color("ffb070")))
		return
	line.add_child(UiLabel.make("ui.versus.room_code", UiStyle.SANS_MEDIUM, 24, Color(1, 1, 1, 0.75)))
	var chip := VersusLook.chip("", "", VersusLook.CHIP, 24, 56)
	var code := UiLabel.make(online.room, VersusLook.code_font(5), 32, Color("ffe7a8"))
	code.name = "Code"
	code.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	chip.get_child(0).add_child(code)
	line.add_child(chip)
	var copy := UiButton.make("ui.versus.copy_invite", &"", Vector2(250, 56), 24)
	copy.name = "Copy"
	copy.touch_hit = true
	copy.focus_mode = FOCUS_NONE
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	copy.icon = VersusLook.icon("copy")
	copy.add_theme_constant_override("icon_max_width", 24)
	copy.add_theme_constant_override("h_separation", 10)
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(tr("ui.versus.invite") % VersusRelay.invite(online))
		NetHint.note(self, tr("ui.versus.invite_copied"), copy.global_position.y + copy.size.y + 20))
	line.add_child(copy)


## 观战的区域：带头像的小条，两列，放得下 6 个人；空着的是虚线的条
func _watchers(people: Array) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "Watchers"
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.016, 0.024, 0.063, 0.7)
	style.border_color = Color(UiStyle.GOLD, 0.35)
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(14)
	box.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	box.add_child(column)
	var head := VersusLook.row(10)
	head.add_child(VersusLook.icon_rect("eye", 30, UiStyle.GOLD))
	var title := UiLabel.make("ui.versus.watchers", UiStyle.SERIF_HEAVY, 24, Color("ffe7a8"))
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(UiLabel.make(str(people.size()), UiStyle.SANS_BOLD, 20, Color(1, 1, 1, 0.45)))
	column.add_child(head)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	for k in VersusHost.MAX_WATCHERS:
		grid.add_child(_watcher(people[k] if k < people.size() else {}))
	return box


func _watcher(person: Dictionary) -> Control:
	var bar := Panel.new()
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	bar.custom_minimum_size.y = 58
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if person.is_empty():
		bar.draw.connect(func(): UiDraw.dashed_rect(bar, Rect2(Vector2.ZERO, bar.size).grow(-1), Color(1, 1, 1, 0.15), 2, 28))
		return bar
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.08)
	style.set_corner_radius_all(29)
	if person.no == client.no:
		style.border_color = UiStyle.GOLD
		style.set_border_width_all(2)
	bar.add_theme_stylebox_override("panel", style)
	var line := VersusLook.row(10)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.offset_left = 5
	line.offset_right = -10
	line.add_child(VersusFace.make(person.avatar, 48, -1))
	var label := VersusLook.name_label(person.name, 24, Color("e8ecf8"), 40)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(label)
	if person.no == client.room.owner:
		line.add_child(VersusLook.state_mark("host", 34))
	elif hosting:
		var kick := HitButton.make(Dialog.CLOSE_ICON, 46)
		kick.hit_pad = Vector2(20, 8) if global_var.touch else Vector2.ZERO
		kick.name = "Kick"
		kick.size_flags_vertical = SIZE_SHRINK_CENTER
		kick.pressed.connect(func(): client.ask("kick", [person.no]))
		line.add_child(kick)
	bar.add_child(line)
	return bar
