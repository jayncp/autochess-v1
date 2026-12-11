extends RefCounted
## 页面测试共用的：入口（run_tests.gd）给的 SceneTree，失败记在入口的那一份里（和别的页面测试的按发生的先后排），等帧，
## 鼠标的点击，拖动和亮着的区域，单人模式的选择框、开一局进备战页面、冒险的战斗打完，能点开细看的头像，换对局记录的目录。
## 各页面测试的入口叫 run_all。

const TestFiles := preload("res://tests/test_files.gd")

## 入口（run_tests.gd，SceneTree）：等帧、计时器、根节点都问它
var runner
## 入口的那一份失败
var failures: Array[String]
## 失败信息的前缀，各页面测试的 _init 给
var _prefix: String
var _dir_before := ""


func _init(test_runner, prefix := "") -> void:
	runner = test_runner
	failures = test_runner.failures
	_prefix = prefix


func _fail(text: String) -> void:
	failures.append(_prefix + text)


func _frames(n: int) -> void:
	for i in n:
		await runner.process_frame


## 鼠标左键按下（pressed）或松开的一下，指针在 at（全局坐标）
func _left(pressed: bool, at := Vector2.ZERO) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	click.global_position = at
	return click


## 点一下（在中间按下、松开），发给控件的 gui_input 信号（头像这类接信号处理点击的）
func _tap(control: Control) -> void:
	for pressed in [true, false]:
		control.gui_input.emit(_left(pressed, control.get_global_rect().get_center()))


## 点一下一块能点的底板（TilePanel，自己的 _gui_input 处理点击）：在中间按下、松开
func _click_tile(tile: TilePanel) -> void:
	for pressed in [true, false]:
		tile._gui_input(_left(pressed, tile.get_global_rect().get_center()))


## 拖：按下、移到 at、松开（走拖动层的区域，不经过鼠标）
func _drag(board: BoardDrag, card: Node, at: Vector2) -> void:
	board.start_drag(card)
	board.drag_to(at)
	board.finish_drag()


## 拖动层里亮着的区域和动作名：卡位按在 slots 里的序号，一排按 target（"hand"、"remove"、"sell"）；不画的区域（原来的卡位）不算
func _lit_zones(board: BoardDrag, slots: Array) -> Dictionary:
	var got := {}
	for zone in board.layer.zones:
		if zone.style != "":
			got[slots.find(zone.target) if zone.target is CardSlot else zone.target] = zone.label
	return got


## 主菜单点"单人模式"，返回弹出来的选择框（SoloSelect）
func _solo_box(manager: Node) -> SoloSelect:
	manager.get_node("MenuScene")._on_single_mode_pressed()
	var boxes := manager.find_children("*", "SoloSelect", true, false)
	return boxes[-1] if boxes else null


## 单人模式的选择框里点冒险的按钮（Start、Continue、NewRun；存着的一局能继续时 NewRun 还要确认，confirm 为真时点"放弃并开始"）
func _press_adventure(manager: Node, button: String, confirm := false) -> void:
	var box := _solo_box(manager)
	box.find_child(button, true, false).pressed.emit()
	if confirm:
		await _frames(1)
		for dialog in box.find_children("*", "Dialog", true, false):
			dialog._close(true)
	await _frames(3)


## 冒险模式的战斗：开始、跳过，打完点结束时的一个按钮（名字是翻译 key 的最后一段：Continue、Rewind、Retry、End；
## End 的确认框点确定）；返回胜负，找不到这个按钮是 -1
func _finish_battle(manager: Node, button: String) -> int:
	await _frames(2)
	var battle_manager: Node = manager.get_node("main/battle_manager")
	battle_manager._on_start_battle_pressed_battle()
	await _frames(2)
	battle_manager._on_skip_button_pressed()
	while battle_manager.winner == 0:
		await runner.process_frame
	var winner: int = battle_manager.winner
	var ui: Node = manager.get_node("main")
	var found: Node = ui._buttons.find_child(button, false, false)
	if found == null:
		return -1
	found.pressed.emit()
	await _frames(1)
	if is_instance_valid(ui):
		for dialog in ui.find_children("*", "Dialog", true, false):
			dialog._close(true)
	await _frames(3)
	return winner


## 能点开细看的头像（UnitPortrait.unit，带着 unit 的标记）
func _units_in(node: Node) -> Array:
	return node.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("unit"))


## 点一下头像（按下、松开）：打开的细看面板（在 page 里找；没打开是 null）
func _tap_unit(portrait: Control, page: Node) -> CardDetail:
	_tap(portrait)
	var details := page.find_children("*", "CardDetail", true, false).filter(func(d): return not d.is_queued_for_deletion())
	return details[0] if details.size() == 1 else null


## 头像点开的细看面板对不对：角色带着装备、标签是记着的（认得的）
func _unit_detail_ok(detail: CardDetail, unit: Array) -> bool:
	var tags := {"card": unit[2] if unit.size() > 2 else [], "equip": unit[3] if unit.size() > 3 else []}
	return detail != null and [detail.card_id, detail.equip_id, detail.tags] == [unit[0], unit[1], tags]


## 对局记录换到这个进程的临时目录下的 dir 里（原来的目录记下，_restore_records 换回去）
func _use_records(dir: String) -> void:
	_dir_before = RunRecord.dir
	RunRecord.dir = TestFiles.path(dir)


func _restore_records() -> void:
	RunRecord.dir = _dir_before
