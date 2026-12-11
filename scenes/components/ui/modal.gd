class_name Modal
extends Control
## 盖在页面上面的一层：对话框、阵容码面板、细看面板、菜单、盖着的设置。盖住整个屏幕，挡住下面的点击、拖动和快看。
## 都在 "modal" 组里：Esc / 手机的返回手势先关最上面的一层（SceneManager）；快看在有这一层时不出现。
## 图层是绝对的 Z（比拖动中的卡高），一层套一层时按场景树的顺序，后打开的在上面。
## pause_below：下面的页面停不停。现在都传不停（战斗的回放照常推进）；以后做暂停和回放控制时再按模式改。

const GROUP := &"modal"
const Z := 1500

var pause_below := false
## 这一层上面的卡能出快看（整屏的一层，比如冒险模式的选对手）：快看只在最上面一层允许时出现
var allow_peek := false
## 点框外（这一层自己接到的左键松开：框和上面的控件先接走了点击）就关掉
var close_on_outside := false


func _init() -> void:
	add_to_group(GROUP)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_as_relative = false
	z_index = Z


## 最上面的一层（正在关的不算）；没有时为 null
static func top(tree: SceneTree) -> Modal:
	var open := tree.get_nodes_in_group(GROUP).filter(func(m): return not m.is_queued_for_deletion() and m.is_visible_in_tree())
	return open[-1] if open else null


## 有挡住快看的一层：最上面那一层不允许快看（allow_peek）
static func blocks_peek(tree: SceneTree) -> bool:
	var layer := top(tree)
	return layer != null and not layer.allow_peek


## 关掉这一层（叉、点框外、Esc）；子类可以改成带结果的关闭
func close() -> void:
	queue_free()


func _gui_input(event: InputEvent) -> void:
	if close_on_outside and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()


func _enter_tree() -> void:
	if not allow_peek:
		get_tree().call_group(CardPeek.GROUP, "cancel")
	if pause_below:
		process_mode = PROCESS_MODE_ALWAYS
		get_tree().paused = true


func _exit_tree() -> void:
	if pause_below and not get_tree().get_nodes_in_group(GROUP).any(func(m): return m != self and m.pause_below):
		get_tree().paused = false
