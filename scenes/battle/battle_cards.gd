extends Node2D
## 战斗界面的卡牌都放在这里：点卡（按下又松开、几乎没动；PC 也可以右键）打开细看面板，大卡是实时状态；PC 悬停、手机长按快看（也是实时状态）。
## 面板打开时战斗照常进行。
## 卡牌用物理拾取（Area2D 在层 1），界面上的按钮先拿到输入，所以用 _unhandled_input。

const COLLISION_MASK_CARD := 1

## 快看，由战斗界面设置
var peek: CardPeek

var _press := Vector2.INF


## card.gd 进入场景树时调用：悬停快看
func connect_card_signals(card) -> void:
	card.hovered.connect(func(c):
		if peek:
			peek.hover_on(c.card_id, c.equip_id, _rect(c), c.face))
	card.hovered_off.connect(func(_c):
		if peek:
			peek.hover_off())


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseMotion and _press != Vector2.INF and event.position.distance_to(_press) > CardPeek.TAP_DISTANCE:
		_press = Vector2.INF
		if peek:
			peek.cancel()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var target = card_at(get_global_mouse_position())
		if target:
			get_viewport().set_input_as_handled()
			if peek:
				peek.cancel()
			open_detail(target)
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var card = card_at(get_global_mouse_position())
	if event.pressed:
		_press = event.position
		if card and peek:
			peek.press_on(card.card_id, card.equip_id, _rect(card), card.face)
		return
	var tapped := _press != Vector2.INF and not (peek and peek.press_off())
	_press = Vector2.INF
	if tapped and card:
		get_viewport().set_input_as_handled()
		open_detail(card)


func open_detail(card) -> CardDetail:
	var detail := CardDetail.open(get_parent(), card.card_id, card.equip_id, {"live": card.face, "tags": card.tags})
	if detail == null:
		CardDetail.shake(card.face)
	return detail


func card_at(at: Vector2):
	var parameters := PhysicsPointQueryParameters2D.new()
	parameters.position = at
	parameters.collide_with_areas = true
	parameters.collision_mask = COLLISION_MASK_CARD
	var result := get_world_2d().direct_space_state.intersect_point(parameters)
	return result[0].collider.get_parent() if not result.is_empty() else null


## 卡牌在画布上的范围
func _rect(card) -> Rect2:
	var size: Vector2 = card.face.get_size() * card.scale
	return Rect2(card.global_position - size / 2, size)
