class_name OnlineService
extends Modal
## 线上服务的面板（样稿 mockups/versus/online_service）：中转服务器的地址、端口，自己的体验码，下面一行能不能用、哪天到期。
## 体验码默认遮着，点一下输入框才显示；右边是粘贴（从剪贴板里找出体验码）。点"确定"连过去试一下（握手的 check）：能用、过期了都记进设置，
## 能用就关掉；不对、连不上写在那一行，不记，留在这一页。

## 记下了（能用的、过期了的）
signal saved

const WIDTH := 980.0

var address := LineEdit.new()
var port := LineEdit.new()
var code := LineEdit.new()
var ok: UiButton
## 从剪贴板里读；测试换掉
var paste_from := DisplayServer.clipboard_get

var _line := VersusLook.row(12)
var _box: Control
var _server := {}
var _socket: VersusRelaySocket


static func open(parent: Node) -> OnlineService:
	var dialog := OnlineService.new()
	dialog.close_on_outside = true
	dialog._build()
	parent.add_child(dialog)
	return dialog


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.versus.service"), WIDTH)
	column.get_parent().get_parent().emblem_icon = VersusLook.icon("globe")
	_box = column.get_parent().get_parent().get_parent()
	Dialog.add_close_button(column.get_parent().get_parent(), close).name = "Close"
	var where := HBoxContainer.new()
	where.size_flags_horizontal = SIZE_EXPAND_FILL
	where.add_theme_constant_override("separation", 14)
	address.name = "Address"
	address.max_length = 80
	address.text = GameSettings.relay_address
	address.placeholder_text = "ui.versus.service_address_hint"
	where.add_child(PasswordDialog.field(address))
	port.name = "Port"
	port.max_length = 5
	port.text = str(GameSettings.relay_port)
	port.placeholder_text = "ui.versus.service_port"
	port.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	PasswordDialog.field(port)
	port.size_flags_horizontal = SIZE_FILL
	port.custom_minimum_size.x = 190
	where.add_child(port)
	column.add_child(CreateRoom.form_row("ui.versus.service_address", where))
	column.add_child(Dialog.gap(26))
	var mine := HBoxContainer.new()
	mine.size_flags_horizontal = SIZE_EXPAND_FILL
	mine.add_theme_constant_override("separation", 14)
	code.name = "Code"
	code.max_length = 30
	code.text = GameSettings.relay_code
	code.placeholder_text = "XXXX-XXXX-XXXX"
	code.secret = true
	code.focus_entered.connect(func(): code.secret = false)
	code.focus_exited.connect(func(): code.secret = true)
	mine.add_child(PasswordDialog.field(code))
	var paste := UiButton.make("", &"", Vector2(70, 70))
	paste.name = "Paste"
	paste.touch_hit = true
	paste.focus_mode = FOCUS_NONE
	paste.diamonds = false
	paste.icon = VersusLook.icon("paste")
	paste.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paste.add_theme_constant_override("icon_max_width", 30)
	paste.pressed.connect(_on_paste)
	mine.add_child(paste)
	column.add_child(CreateRoom.form_row("ui.versus.service_code", mine))
	column.add_child(Dialog.gap(10))
	_line.name = "State"
	_line.custom_minimum_size.y = 40
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", int(CreateRoom.LABEL_W) + 22)
	indent.add_child(_line)
	column.add_child(indent)
	column.add_child(Dialog.gap(26))
	ok = UiButton.make("ui.dialog.confirm", &"PrimaryButton", Vector2(220, 78), 30)
	ok.name = "Ok"
	ok.touch_hit = true
	ok.size_flags_horizontal = SIZE_SHRINK_CENTER
	ok.pressed.connect(submit)
	column.add_child(ok)
	for edit in [address, port, code]:
		edit.text_changed.connect(func(_text: String): _on_edited())
		edit.text_submitted.connect(func(_text: String): submit())
	_show_saved()
	_on_edited()


func _process(_delta: float) -> void:
	JoinRoom.lift_for_keyboard(self, _box)
	if _socket == null:
		return
	_socket.step()
	if _socket.open:
		_finish("", _socket.answer.expires)
	elif _socket.done:
		_finish(_socket.error)


## 改了就不是试过的那一份了
func _on_edited() -> void:
	_socket = null
	ok.disabled = [address, port, code].any(func(edit): return edit.text.strip_edges() == "")
	if [address.text, port.text, VersusRelay.code_of(code.text)] != [GameSettings.relay_address, str(GameSettings.relay_port), GameSettings.relay_code]:
		_say(tr("ui.versus.service_hint"))


func _on_paste() -> void:
	var found := VersusRelay.find_code(paste_from.call())
	if found == "":
		NetHint.note(self, tr("ui.versus.service_no_code"))
		return
	code.text = found
	_on_edited()


## 地址里写了端口的照它的；端口那一格是给没写的
func submit() -> void:
	if ok.disabled:
		return
	var where := VersusLan.parse(address.text, int(port.text) if port.text.strip_edges().is_valid_int() else 0)
	var mine := VersusRelay.code_of(code.text)
	if where.is_empty() or mine == "":
		_refuse(VersusRelay.UNREACHABLE if where.is_empty() else "bad_code")
		return
	_server = where.merged({"code": mine})
	ok.disabled = true
	_say(tr("ui.versus.service_checking"))
	_socket = VersusRelaySocket.new(_server, {"op": "check"})


func _finish(error: String, expires := 0) -> void:
	_socket = null
	ok.disabled = false
	if error and error != "expired":
		_refuse(error)
		return
	GameSettings.set_relay(_server, expires if error == "" else int(Time.get_unix_time_from_system()))
	saved.emit()
	if error:
		_show_saved()
	else:
		close()


func _refuse(error: String) -> void:
	_say(tr("ui.versus.service_unreachable") if error == VersusRelay.UNREACHABLE else NetHint.relay_why(error), "expired")


## 记着的这一份能不能用
func _show_saved() -> void:
	match GameSettings.relay_state():
		"expired":
			_say(tr("ui.versus.relay_expired"), "expired")
		"ok" when GameSettings.relay_expires > 0:
			var zone: int = Time.get_time_zone_from_system().bias * 60
			var day := Time.get_date_string_from_unix_time(GameSettings.relay_expires + zone)
			_say(tr("ui.versus.service_ok") % [day, GameSettings.relay_days()], "ok")
		_:
			_say(tr("ui.versus.service_hint"))


## 下面一行：state 是 ok（勾）、expired（叉）、none
func _say(text: String, state := "none") -> void:
	for child in _line.get_children():
		_line.remove_child(child)
		child.queue_free()
	var color: Color = VersusLook.SERVICE[state][1]
	if state != "none":
		_line.add_child(VersusLook.icon_rect("check" if state == "ok" else "close", 26, color))
	var label := UiLabel.make(text, UiStyle.SANS_BOLD, 24, color if state != "none" else Color(1, 1, 1, 0.45))
	label.name = "Text"
	_line.add_child(label)
