class_name VersusProbe
extends Label
## 开发模式（GameSettings.dev_mode）里量多人战斗的耗时，写在屏幕左下角（也打印到日志）：做这件事本身用了多少毫秒，之后一秒里最慢的一帧多少毫秒
## （开战那一帧房主还要算各场的时长、要建页面，都在里面）。给手机实测用：开战（VersusFlow）、切换看谁（VersusBattle.watch）。
## 平时只是直接做，什么都不显示。

const SHOWN := 5.0

var _what := ""
var _cost := 0.0
var _slowest := 0.0
var _time := 0.0


static func run(parent: Node, what: String, work: Callable) -> void:
	var from := Time.get_ticks_usec()
	work.call()
	if not GameSettings.dev_mode:
		return
	for old in parent.get_children().filter(func(child): return child is VersusProbe):
		old.queue_free()
	var probe := VersusProbe.new()
	probe._what = what
	probe._cost = (Time.get_ticks_usec() - from) / 1000.0
	parent.add_child(probe)


func _ready() -> void:
	name = "VersusProbe"
	auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = MOUSE_FILTER_IGNORE
	z_as_relative = false
	z_index = Modal.Z + 100
	add_theme_font_size_override("font_size", 26)
	add_theme_color_override("font_color", Color("a8ffb0"))
	add_theme_constant_override("outline_size", 8)
	add_theme_color_override("font_outline_color", Color.BLACK)
	var safe := SafeArea.margins(get_viewport())
	position = Vector2(safe.left + 24, get_viewport_rect().size.y - safe.bottom - 48)
	_show()


func _process(delta: float) -> void:
	var before := _time
	_time += delta
	if before < 1.0:
		_slowest = maxf(_slowest, delta * 1000)
		_show()
		if _time >= 1.0:
			print(text)
	elif _time > SHOWN:
		queue_free()


func _show() -> void:
	text = "%s %.1f 毫秒，最慢的一帧 %.0f 毫秒" % [_what, _cost, _slowest]
