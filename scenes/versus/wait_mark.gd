class_name WaitMark
extends Node2D
## 在等房主的结果：点的那个东西（按钮、卡牌）上面转的一圈（VersusBuild）。过 DELAY 秒还没等到才出现，本机一瞬间就回来的不闪。

const DELAY := 0.1
const TURN := 0.9

var _time := 0.0


static func put(on: CanvasItem) -> WaitMark:
	var mark := WaitMark.new()
	mark.name = "WaitMark"
	mark.z_index = 5
	if on is Control:
		mark.position = on.size / 2
	on.add_child(mark)
	return mark


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if _time < DELAY:
		return
	draw_circle(Vector2.ZERO, 25, Color(0.01, 0.02, 0.05, 0.75), true, -1, true)
	var from := _time / TURN * TAU
	draw_arc(Vector2.ZERO, 17, from, from + TAU * 0.72, 32, UiStyle.GOLD, 5, true)
