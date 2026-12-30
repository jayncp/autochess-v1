class_name TalentTips
extends Control
## 一排天赋的小图标（row：放不下就叠紧），点一个在旁边弹出说明的小牌子（TalentTip），再点、点别处收起。多人的玩家列表、名次表用：
## 页面上放一个它（盖满整页、不接收输入），小牌子加在它下面。同时只有一块。

var _tip: Control
## 指着哪个图标
var _at: Control


func _init() -> void:
	name = "TalentTips"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


## 一排图标：天赋的 id，占 width 宽，图标 d 见方；点击的范围 height 高
func row(ids: Array, width: float, d: float, height := 0.0) -> Control:
	height = maxf(height, d)
	var box := Control.new()
	box.name = "Talents"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(width, height)
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	var step := minf(d + 6, (width - d) / maxf(1, ids.size() - 1))
	for k in ids.size():
		var badge := TalentBadge.make(ids[k], d)
		badge.name = "Talent%d" % k
		badge.position = Vector2(k * step, 0)
		badge.size = Vector2(d, height)
		badge.mouse_filter = MOUSE_FILTER_STOP
		badge.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		badge.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				badge.accept_event()
				if not event.pressed:
					toggle(ids[k], badge))
		box.add_child(badge)
	return box


## 说明摆在 at 旁边；正指着它时收起
func toggle(id: String, at: Control) -> void:
	var same := _tip != null and _at == at
	hide_tip()
	if same:
		return
	Audio.play("click")
	_at = at
	_tip = TalentTip.make([id])
	add_child(_tip)
	TalentTip.beside(_tip, at.get_global_rect(), SafeArea.rect(get_viewport()))


func hide_tip() -> void:
	if _tip:
		_tip.queue_free()
		_tip = null


## 点别处先收起
func _input(event: InputEvent) -> void:
	if _tip and event is InputEventMouseButton and event.pressed:
		if not (is_instance_valid(_at) and _at.is_inside_tree() and _at.get_global_rect().has_point(event.global_position)):
			hide_tip()
