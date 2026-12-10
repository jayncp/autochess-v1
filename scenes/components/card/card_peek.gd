class_name CardPeek
extends Control
## 快看：PC 悬停约 0.15 秒、手机长按约 0.4 秒，在卡旁放大显示，移开或松开就消失。所有页面的卡都用它（图鉴、选卡区、布阵、战斗、关卡选择的头像）。
## 位置：在卡的上方，水平居中对着这张卡，不出屏幕；上方放不下（队列里的卡）就从这张卡的下边往上展开（盖住它自己），顶到屏幕上边为止。
## 从不放在下方和左右：最下面一排（手牌、选卡区）和同一排的其他卡都不会被挡住。
## 大小是被查看的卡的 1.3 倍，在 1.15 到 1.3 之间。盖住整个界面，不接收输入；有盖着的一层（Modal）时不出现，打开那一层时消失
## （最上面那一层允许快看时照常，allow_peek：冒险模式的选对手）。
## 未知的牌没有快看（和细看面板一样按 CardDetail.can_open；角色已知、装备未知的照常）。
## behind：手牌里带装备的角色，放大的卡后面也叠着那件装备的牌、露出边框（和手牌里一样）。
## PC 上按住 Shift：角色临时显示另一种形态（原版的显示觉醒后，觉醒的显示原版），松开换回来；战斗中的实时状态不换。
## 用法：页面放一个 CardPeek。Control 做的卡（图鉴、选卡区、头像）用 watch() 接上；卡牌节点（布阵、战斗）由拖放、点卡的脚本
## 调 hover_on / hover_off（悬停）和 press_on / press_off（按住）。

const HOVER_DELAY := 0.15
const LONG_PRESS := 0.4
## 按下后移动超过这么多就不算点一下、也不算长按（在拖动或滚动）
const TAP_DISTANCE := 12.0
const MIN_SCALE := 1.15
const MAX_SCALE := 1.3
const ENLARGE := 1.3
const GAP := 16.0
const MARGIN := 12.0
const GROUP := &"card_peek"
## 后面叠着的装备牌往右上错开的距离
const BEHIND := 22.0

## 这次按住已经显示过快看（长按）：松开时不算点一下
var long_pressed := false

var _face := CardFace.new()
var _behind := CardFace.new()
## 等着显示的卡：card_id、equip_id、anchor（卡在画布上的范围）、source、behind、due（到这个时刻显示，毫秒）、press（是不是长按）
var _pending := {}
## 正在显示的卡（show_card 的参数），按下、松开 Shift 时换形态重画
var _shown := []


func _init() -> void:
	add_to_group(GROUP)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 2000
	visible = false
	_behind.modulate = Color(0.68, 0.68, 0.72)
	_behind.shadow = true
	add_child(_behind)
	_face.shadow = true
	add_child(_face)
	set_process(false)


## PC 悬停：停 HOVER_DELAY 秒再显示；快看已经开着时（从一张卡移到旁边一张）立刻换。
## source 是战斗中的卡面：快看显示它的实时状态
func hover_on(card_id: String, equip_id: String, anchor: Rect2, source: CardFace = null, behind := false, tags := {}) -> void:
	if global_var.touch:
		return
	_schedule(card_id, equip_id, anchor, 0.0 if visible else HOVER_DELAY, false, source, behind, tags)


func hover_off() -> void:
	cancel()


## 按住一张卡：按住 LONG_PRESS 秒不动就显示（手机的快看；PC 上也可以）
func press_on(card_id: String, equip_id: String, anchor: Rect2, source: CardFace = null, behind := false, tags := {}) -> void:
	long_pressed = false
	hide_card()
	_schedule(card_id, equip_id, anchor, LONG_PRESS, true, source, behind, tags)


## 松开：快看消失；返回这次是不是长按（是的话调用方不当成点一下）
func press_off() -> bool:
	var was_long := long_pressed
	long_pressed = false
	cancel()
	return was_long


## 不显示了（移开、开始拖动、滚动）
func cancel() -> void:
	_pending = {}
	set_process(false)
	hide_card()


## 接上一个 Control 做的卡（图鉴、选卡区、头像）：悬停、长按快看；左键点一下（没怎么动、不是长按）调 on_tap，PC 右键调 on_secondary。
## tags 是加成的标签（对局记录里的头像）。卡的 mouse_filter 要是 PASS 或 STOP（在滚动区域里用 PASS，拖动照样能滚）
func watch(control: Control, card_id: String, equip_id: String, on_tap := Callable(), on_secondary := Callable(), tags := {}) -> void:
	watch_with(control, func(): return [card_id, equip_id, tags], on_tap, on_secondary)


## 同 watch，显示哪张卡由 ids（返回 [角色 id, 装备 id]，可以再带标签）每次现取：卡会换样子的（图鉴、选卡区切到觉醒）
func watch_with(control: Control, ids: Callable, on_tap := Callable(), on_secondary := Callable()) -> void:
	var press := {}
	control.mouse_entered.connect(func():
		var shown: Array = ids.call()
		hover_on(shown[0], shown[1], control.get_global_rect(), null, false, shown[2] if shown.size() > 2 else {}))
	control.mouse_exited.connect(hover_off)
	control.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and on_secondary.is_valid():
			cancel()
			on_secondary.call()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				press["at"] = event.global_position
				var shown: Array = ids.call()
				press_on(shown[0], shown[1], control.get_global_rect(), null, false, shown[2] if shown.size() > 2 else {})
			elif press.has("at"):
				var moved: bool = event.global_position.distance_to(press.at) > TAP_DISTANCE
				press.clear()
				if not press_off() and not moved and on_tap.is_valid():
					on_tap.call()
		elif event is InputEventMouseMotion and press.has("at") and event.global_position.distance_to(press.at) > TAP_DISTANCE:
			cancel())


## 立刻显示；anchor 是被查看的卡在画布上的范围，source、behind 见上；tags 是加成的标签（战斗中的卡按 source 的）
func show_card(card_id: String, equip_id: String, anchor: Rect2, source: CardFace = null, behind := false, tags := {}) -> void:
	if Modal.blocks_peek(get_tree()) or not CardDetail.can_open(card_id, equip_id):
		return
	_shown = [card_id, equip_id, anchor, source, behind, tags]
	var live := source != null and not source.live.is_empty()
	var shifted := not global_var.touch and not live and card_id != "" and Input.is_key_pressed(KEY_SHIFT)
	if source:
		tags = source.tags
	# 按住 Shift 看另一个形态（觉醒前后）时不带标签：只是预览这张卡
	_face.show_cards(CardDB.form(card_id, not CardDB.is_awakened(card_id)) if shifted else card_id, equip_id, {} if shifted else tags)
	if live:
		_face.copy_live(source)
	var full := BoardLayout.card_height(1, false)
	_face.display_scale = clampf(anchor.size.x / CardFace.WIDTH * ENLARGE, MIN_SCALE, MAX_SCALE)
	var height := full * _face.display_scale
	var top := anchor.position.y - GAP - height
	if top < MARGIN:
		top = maxf(MARGIN, anchor.end.y - height)
	if top + height > size.y - MARGIN:
		height = size.y - MARGIN - top
		_face.display_scale = height / full
	var width := CardFace.WIDTH * _face.display_scale
	var x := clampf(anchor.get_center().x, width / 2 + MARGIN, size.x - width / 2 - MARGIN)
	_face.position = Vector2(x, top + height / 2)
	_behind.visible = behind and card_id != "" and equip_id != ""
	if _behind.visible:
		_behind.show_cards("", equip_id, {"equip": tags.get("equip", [])})
		_behind.display_scale = _face.display_scale
		_behind.position = _face.position + Vector2(BEHIND, -BEHIND)
	visible = true


func hide_card() -> void:
	visible = false
	_shown = []


## 显示着的时候按下、松开 Shift：换形态
func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.keycode == KEY_SHIFT and not event.echo and not _shown.is_empty():
		var source = _shown[3]
		show_card(_shown[0], _shown[1], _shown[2], source if is_instance_valid(source) else null, _shown[4], _shown[5])


func _schedule(card_id: String, equip_id: String, anchor: Rect2, delay: float, press: bool, source: CardFace, behind: bool, tags: Dictionary) -> void:
	_pending = {"card_id": card_id, "equip_id": equip_id, "anchor": anchor, "source": source, "behind": behind, "tags": tags,
		"due": Time.get_ticks_msec() + delay * 1000, "press": press}
	set_process(true)
	if delay <= 0:
		_process(0)


func _process(_delta: float) -> void:
	if _pending.is_empty() or Time.get_ticks_msec() < _pending.due:
		return
	var source = _pending.source
	show_card(_pending.card_id, _pending.equip_id, _pending.anchor, source if is_instance_valid(source) else null, _pending.behind, _pending.tags)
	long_pressed = visible and _pending.press
	_pending = {}
	set_process(false)
