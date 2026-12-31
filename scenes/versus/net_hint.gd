class_name NetHint
## 多人的提示（样稿 mockups/versus/net_*）：屏幕上方一条很快消失的（某某掉线了）、中间一块"重连中"、"房主已断开"的对话框。
## 都盖在别的东西上面；谁来弹、什么时候弹在 VersusFlow。

const TOAST_TIME := 3.0


## 上方一条：左边状态的小圆（VersusLook.STATES 的键），seat 不小于 0 时先写这个座位颜色的名字，再写 text（翻译好的）。
## stay 为真时一直挂着，由打开的人去掉
static func toast(parent: Node, state: String, name: String, seat: int, text: String, stay := false) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "NetToast"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.z_as_relative = false
	pill.z_index = Modal.Z + 100
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.08, 0.05, 0.025, 0.95)
	box.border_color = Color("ff9a4a") if state == "offline" else UiStyle.GOLD
	box.set_border_width_all(2)
	box.set_corner_radius_all(35)
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 14
	box.content_margin_left = 14
	box.content_margin_right = 30
	box.content_margin_top = 11
	box.content_margin_bottom = 11
	pill.add_theme_stylebox_override("panel", box)
	var line := VersusLook.row(14)
	line.add_child(VersusLook.state_mark(state, 46))
	if name:
		line.add_child(VersusLook.who(name, seat, 28, 260))
	line.add_child(UiLabel.make(text, UiStyle.SANS_BOLD, 28, Color("ffe2c4")))
	pill.add_child(line)
	parent.add_child(pill)
	var view := pill.get_viewport_rect().size
	pill.size = pill.get_combined_minimum_size()
	pill.position = Vector2((view.x - pill.size.x) / 2, 120 if not global_var.touch else 130)
	if not stay:
		_fade(pill)
	return pill


static func _fade(pill: Control) -> void:
	var tween := pill.create_tween()
	tween.tween_interval(TOAST_TIME)
	tween.tween_property(pill, "modulate:a", 0.0, 0.4)
	tween.tween_callback(pill.queue_free)


## 做完一件事的一句（复制了、填好了、没找到），没有图标，几秒后消失；上边在 top（屏幕的坐标）
static func note(parent: Node, text: String, top := 60.0) -> PanelContainer:
	for old in parent.find_children("NetNote*", "PanelContainer", false, false):
		old.free()
	var pill := PanelContainer.new()
	pill.name = "NetNote"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.z_as_relative = false
	pill.z_index = Modal.Z + 100
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.04, 0.055, 0.133, 0.95)
	box.border_color = Color(UiStyle.GOLD, 0.6)
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 12
	box.content_margin_left = 34
	box.content_margin_right = 34
	box.content_margin_top = 13
	box.content_margin_bottom = 13
	pill.add_theme_stylebox_override("panel", box)
	pill.add_child(UiLabel.make(text, UiStyle.SANS_BOLD, 26, Color("fff3d0")))
	parent.add_child(pill)
	pill.size = pill.get_combined_minimum_size()
	pill.position = Vector2((pill.get_viewport_rect().size.x - pill.size.x) / 2, top)
	_fade(pill)
	return pill


## 进不去、断开了告诉玩家的一句。reason 是 VersusClient.left 的（refused、bye 的 reason，或者 LOST）；reached 是握过手没有；differs 是版本差在哪
static func why(reason: String, differs: Array = [], reached := false) -> String:
	match reason:
		"version":
			return UiLabel.translate("ui.versus.version_" + {"host": "host", "client": "mine", "": "data"}[VersusWire.older(differs)])
		"password", "full", "invalid", "kicked", "replaced", "room_closed":
			return UiLabel.translate("ui.versus." + {"password": "wrong_password", "full": "room_full", "invalid": "refused"}.get(reason, reason))
		VersusClient.LOST:
			return UiLabel.translate("ui.versus.timeout" if reached else "ui.versus.unreachable")
	return ""


## 线上的房间：没连上、断开了告诉玩家的一句。error 是 VersusRelaySocket 的；back 是进去过、重连时进不去了
static func relay_why(error: String, back := false) -> String:
	if back and error == "bad_room":
		return UiLabel.translate("ui.versus.relay_gone")
	match error:
		"room_closed", "replaced":
			return UiLabel.translate("ui.versus." + error)
		"bad_request", "bad_code", "expired", "code_full", "bad_room", "no_host", "full", "busy", VersusRelay.UNREACHABLE:
			return UiLabel.translate("ui.versus.relay_" + error)
		"code_removed":
			return UiLabel.translate("ui.versus.relay_bad_code")
	return UiLabel.translate("ui.versus.relay_lost")


## 线上的房主回不去原来的房间了：退出房间、自己接着打（closed 的真）。saved 是这一局有存档
static func room_gone(parent: Node, saved: bool) -> Dialog:
	var text := UiLabel.translate("ui.versus.room_gone_saved" if saved else "ui.versus.room_gone_new")
	return _leave_or(Dialog.confirm(parent, UiLabel.translate("ui.versus.room_gone"), text, "ui.versus.stay", false, VersusLook.icon("offline")))


## 重连中（text 换成"连接中"就是第一次连）：压暗，中间一块转着圈的牌子；挡住点击，连上了由打开的人去掉。
## 给了 on_quit 时下面有一个按钮（quit 是写什么）
static func reconnecting(parent: Node, text := "ui.versus.reconnecting", on_quit := Callable(), quit := "ui.versus.leave") -> Control:
	var layer := Control.new()
	layer.name = "Reconnecting"
	layer.z_as_relative = false
	layer.z_index = Modal.Z + 90
	parent.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(VersusLook.dim())
	var pill := PanelContainer.new()
	pill.name = "Pill"
	style_pill(pill, UiLabel.make(text, UiStyle.SERIF_HEAVY, 40, Color("fff3d0")), Spinner.new())
	layer.add_child(pill)
	if on_quit.is_valid():
		var button := UiButton.make(quit, &"", Vector2(200, 74), 30)
		button.name = "Quit"
		button.touch_hit = true
		button.z_index = 60
		button.pressed.connect(on_quit)
		layer.add_child(button)
		button.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		button.grow_horizontal = Control.GROW_DIRECTION_BOTH
		button.offset_top = 90
		button.offset_bottom = 164
	return layer


## 房主已断开：退出房间、等待（closed 的真是等待）
static func host_lost(parent: Node) -> Dialog:
	var dialog := Dialog.confirm(parent, UiLabel.translate("ui.versus.host_lost"), UiLabel.translate("ui.versus.host_lost_text"), "ui.versus.wait",
		false, VersusLook.icon("offline"))
	return _leave_or(dialog)


## 确认框的"取消"换成"退出房间"，点框外不关
static func _leave_or(dialog: Dialog) -> Dialog:
	dialog.close_on_outside = false
	for button in dialog.find_children("*", "UiButton", true, false):
		if button != dialog.ok_button:
			button.text = "ui.versus.leave"
	return dialog


## 屏幕正中的一块圆角牌子：图标加字（重连中、房主暂停了）
static func style_pill(pill: PanelContainer, label: Label, icon: Control) -> void:
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.z_index = 60
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.03, 0.04, 0.1, 0.96)
	box.border_color = UiStyle.GOLD
	box.set_border_width_all(2)
	box.set_corner_radius_all(55)
	box.shadow_color = Color(1, 0.78, 0.43, 0.4)
	box.shadow_size = 20
	box.content_margin_left = 40
	box.content_margin_right = 50
	box.content_margin_top = 24
	box.content_margin_bottom = 24
	pill.add_theme_stylebox_override("panel", box)
	var line := VersusLook.row(20)
	line.add_child(icon)
	line.add_child(label)
	pill.add_child(line)
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.grow_vertical = Control.GROW_DIRECTION_BOTH


## 转着的一圈
class Spinner extends Control:
	## 画多大（1 是 46 见方里的）
	var draw_scale := 1.0
	var _time := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(46, 46)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		draw_arc(size / 2, 19 * draw_scale, _time * TAU, _time * TAU + TAU * 0.75, 40, UiStyle.GOLD, 6 * draw_scale, true)
