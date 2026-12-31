class_name BoardDrag
extends Node2D
## 布阵界面的拖放（构筑阶段、科研模式共用；以后商店页面接着用），卡牌是这个节点的子节点：
## - 按下卡牌：先不动（PC 悬停、手机长按快看）；移动超过 CardPeek.TAP_DISTANCE 开始拖动：原卡留在原处变成半透明的影子
##   （科研模式从选卡区拖出的卡没有影子），页面上盖一层拖动层（DragLayer）：跟手的小卡、这张牌的大图、
##   这次能放的区域（drop_zones，带动作名），其余压暗；
## - 松开：指针在哪个区域上，就把那个区域的 target 交给子类按规则放下（drop_card）；不在任何区域上是 null；
##   拖回原来的卡位、PC 右键、Esc（SceneManager 先问 cancel_drag）是取消，放回原处；
## - 按下后几乎没动就松开算"点一下"（tap_card），不改变布阵，打开细看面板；紧接着再点一下是双击（default_action）；
##   长按看过再松开不算点一下（long_press_release，默认放回原处）；
## - 不能拖的卡（敌方）只能点一下、长按；PC 右键直接打开细看面板（open_detail）。
## - 插入（docs/design/ui.md 5.1、5.3）：能插入时（insert_rows），两张牌中间的缝有一条淡的亮线，缝两边各加卡牌宽度的 GAP_EDGE 是缝隙区
##   （排在别的区域前面）。指针进了缝隙区亮线变亮；停够 INSERT_DELAY 秒，旁边的牌滑开、让出一格（谁挪到哪是 RunState.insert_plan），
##   这时缝隙区加上让出来的那一格都算插入，松手交给子类的是 {insert: 第几个卡位前面, row: 那一排}；移出这两块牌滑回去。
##   没停够就松手：在缝上（亮线那一条）弹回原处，在卡牌的边缘那一小条上按那张牌算（drop_zones 里那个卡位）。
## - 别的要停够才算的区域（drop_zones 里 dwell 的，冒险模式拖效果牌到手牌里的目标上）用同一套停顿：指针在它上面停够 INSERT_DELAY 秒
##   （中途离开、换了一块就重新计）它才算、发光；没停够时、移开以后按它下面的区域算（手牌那一排）。
## - 悬停（PC）：一律是指针下最上面那张（raycast_check_for_card），叠压的牌下面那张露出来的边不算；进出哪张牌的范围都重新找一次，
##   换了才调 on_hovered_off_card（旧的）、on_hovered_over_card（新的）；指针没动、牌换了位置时，子类摆好之后调 recheck_hover 再找一次。
##   快看按牌的落点放（牌正滑过来时也不偏）。
## 卡牌和卡位用物理拾取：卡牌的 Area2D 在层 1，卡位在层 2。界面上的按钮先拿到输入，所以按下用 _unhandled_input；
## 移动和松开用 _input（从选卡区拖出时按下的是界面上的卡，移动和松开事件不会到 _unhandled_input）。

signal lineup_changed

const GROUP := &"board_drag"
const COLLISION_MASK_CARD := 1
const COLLISION_MASK_CARD_SLOT := 2
## 拖动中原位置的影子
const GHOST := Color(0.75, 0.75, 0.8, 0.35)
const MOVE_TIME := 0.12
## 牌到位之后多等一点再找指针下的牌（recheck_hover：拾取用的物理位置晚一帧更新）
const HOVER_SETTLE := 0.05
## 插入：指针在缝隙区里停多久旁边的牌滑开；缝隙区是缝两边各加卡牌宽度的多少（都是先定的，试了手感再调）
const INSERT_DELAY := 0.35
const GAP_EDGE := 0.12

## 按住的卡（按下以后，还没动时也是）；没有为 null
var card_being_dragged = null
## 被拖动的卡原来所在的卡位（不是从卡位拖出来的为 null）
var drag_origin_slot = null
## 快看，由场景设置
var peek: CardPeek
## 拖动层：移动超过 CardPeek.TAP_DISTANCE 之后才有
var layer: DragLayer

var _press_position := Vector2.ZERO
var _pointer := Vector2.ZERO
## 原位置留不留影子（从选卡区拖出的不留，原卡还在选卡区里）
var _ghost := true
## 按住的不能拖的卡（敌方）：只能点一下、长按快看
var _held = null
## 悬停着的牌：指针下最上面那张；没有为 null
var hovered = null
## 在等停够时间的那块区域（能插入的缝、dwell 的；拖动层的区域）、换一块或离开时加一（停够时对一下还是不是同一次）
var _waiting := {}
var _wait_count := 0
## 松手是插入：让开的牌留在滑开的位置，由子类按新的阵容摆
var _inserting := false


func _init() -> void:
	add_to_group(GROUP)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or card_being_dragged or not (event is InputEventMouseButton and event.pressed):
		return
	var card = raycast_check_for_card()
	if event.button_index == MOUSE_BUTTON_RIGHT:
		if card:
			get_viewport().set_input_as_handled()
			if peek:
				peek.cancel()
			open_detail(card)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if card and can_pick(card):
			get_viewport().set_input_as_handled()
			start_drag(card)
		elif card:
			get_viewport().set_input_as_handled()
			_held = card
			_press_position = get_global_mouse_position()
			if peek:
				peek.press_on(card.card_id, card.equip_id, _rect(card), null, card.behind != null, card.tags)
		else:
			var slot = raycast_check_for_card_slot()
			if slot:
				tap_slot(slot)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if card_being_dragged:
			drag_to(get_global_mouse_position())
		elif _held and get_global_mouse_position().distance_to(_press_position) > CardPeek.TAP_DISTANCE:
			_held = null
			if peek:
				peek.cancel()
		return
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and card_being_dragged:
		get_viewport().set_input_as_handled()
		cancel_drag()
	elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if card_being_dragged:
			finish_drag()
		elif _held:
			var card = _held
			_held = null
			var long_press := peek != null and peek.press_off()
			if not is_instance_valid(card):
				return
			if long_press:
				long_press_release(card)
			else:
				tap_card(card)


# ---------- 子类按规则实现 ----------

## 这张卡能不能拿起来（敌方的卡不能）
func can_pick(card) -> bool:
	return not card.is_enemy_card


## 这次拖动能放的区域（DragLayer 的区域字典：rect、label、target、style）；原来的卡位不用列，BoardDrag 自己加
func drop_zones(_card) -> Array:
	return []


## 这次拖动能插入的队列：每项一排 {slots: 能放牌的卡位（从前往后，没解锁的不算）, from: 拖起来的那一格在里面的序号（不在这一排是 -1）}，
## 子类可以多带几项（松手时原样交回去）。能插的缝按卡位上有没有牌算（RunState.insert_gaps）。默认没有（装备、效果牌也不给）
func insert_rows(_card) -> Array:
	return []


## 手牌那一排写的动作名：带装备的角色松在那里会拆开（从场上拿起来的看设置"下场时拆开装备"）
func hand_label(card) -> String:
	var splits: bool = card.card_id != "" and card.equip_id != "" and (drag_origin_slot == null or GameSettings.split_equip)
	return "ui.drop.split_hand" if splits else "ui.drop.hand"


## 放大图的那一排（这次拖动不能投放的一排）
func preview_band() -> Rect2:
	return Rect2()


## 跟手的小卡带的价格金币（从商店拖的牌）；0 是不带
func drag_price(_card) -> int:
	return 0


## 安全区（跟手的小卡、大图不出去）
func safe_rect() -> Rect2:
	return SafeArea.rect(get_viewport())


## 把正在拖动的卡放下：target 是松手处区域的 target（卡位、子类定的区域名，插入是 {insert, row}），不在任何区域上是 null；
## 开头要调用 end_drag()；放成了的那一刻放"放下"的声音（冒险按操作放：AdventureBuild.apply）
func drop_card(_target) -> void:
	pass


## 按下又松开、几乎没动：默认放回原处，打开细看面板
func tap_card(card) -> void:
	if can_pick(card):
		return_card(card)
	open_detail(card)


## 细看面板（点一下、PC 右键），按钮见 detail_actions，双击的默认动作见 default_action；未知的牌打不开，抖一下
func open_detail(card) -> CardDetail:
	var detail := CardDetail.open(get_parent(), card.card_id, card.equip_id, {"actions": detail_actions(card), "default": default_action(card),
		"tags": card.tags})
	if detail == null:
		UiDraw.shake(card)
	return detail


## 细看面板右下角的按钮（CardDetail.Action）
func detail_actions(_card) -> Array:
	return []


## 双击这张卡的默认动作（细看面板接到第二下时执行）；没有为空的 Callable
func default_action(_card) -> Callable:
	return Callable()


## 长按出了快看之后原地松开：默认什么都不做，拿起来的卡放回原处（商店页面的商店牌改成打开细看面板）
func long_press_release(card) -> void:
	if can_pick(card):
		return_card(card)


## 点了空卡位（没有卡的地方）
func tap_slot(_slot) -> void:
	pass


## 放回原来的位置（"点一下"、取消拖动）
func return_card(_card) -> void:
	pass


# ---------- 拖动过程 ----------

## 按下一张卡；ghost 为假时原位置不留影子
func start_drag(card, ghost := true) -> void:
	card_being_dragged = card
	card.stop_moving()
	_ghost = ghost
	_press_position = get_global_mouse_position()
	_pointer = _press_position
	if peek:
		peek.press_on(card.card_id, card.equip_id, _rect(card), null, card.behind != null, card.tags)
	# 从卡位拿起：记下来源卡位（互换时要把对方移过去），并清空卡位
	drag_origin_slot = card.card_slot_card_is_in
	if drag_origin_slot != null:
		drag_origin_slot.card_in_slot = null
		card.card_slot_card_is_in = null


## 指针移到 p：离按下的地方超过 CardPeek.TAP_DISTANCE 就开始拖动（打开拖动层），之后小卡跟着走
func drag_to(p: Vector2) -> void:
	_pointer = p
	if layer == null:
		if p.distance_to(_press_position) <= CardPeek.TAP_DISTANCE:
			return
		begin_drag()
	layer.point(p)
	var under := layer.under
	if is_same(under, layer.opened) or is_same(under, _waiting):
		return
	# 换了区域：滑开的滑回去（停够了的不再算），在等的作废；进了要停够的一块就从头等
	_close_zone()
	_waiting = under if ZoneLayer.delayed(under) else {}
	_wait_count += 1
	if _waiting:
		_wait_for(under)


## 开始拖动：原卡变成影子，打开拖动层（从选卡区拖出的卡一按下就开始）
func begin_drag() -> void:
	Audio.play("pickup")
	if peek:
		peek.cancel()
	var card = card_being_dragged
	if _ghost:
		card.modulate = GHOST
	else:
		card.visible = false
	var zones := _gap_zones(card) + drop_zones(card)
	if drag_origin_slot:
		zones.append({"rect": slot_rect(drag_origin_slot), "label": "", "target": drag_origin_slot, "style": ""})
	layer = DragLayer.open(get_parent(), card.card_id, card.equip_id, zones, preview_band(), safe_rect(), drag_price(card), card.tags)


## 松开：拖动过就按松手处的区域放下；没动就放回原处，算"点一下"（长按看过的不算）
func finish_drag() -> void:
	if layer:
		var zone := _release_zone(_pointer)
		# 卡牌从跟手的小卡那里飞到落点
		card_being_dragged.position = layer.follow_position()
		drop_card(zone.get("target"))
		return
	var card = card_being_dragged
	var origin = drag_origin_slot
	var long_press := peek != null and peek.press_off()
	end_drag()
	if origin != null:
		origin.card_in_slot = card
		card.card_slot_card_is_in = origin
	if long_press:
		long_press_release(card)
	else:
		tap_card(card)


## 取消拖动（PC 右键、Esc）：放回原处。没有在拖动时返回 false
func cancel_drag() -> bool:
	var card = card_being_dragged
	if card == null:
		return false
	var origin = drag_origin_slot
	if layer:
		card.position = layer.follow_position()
	end_drag()
	if origin != null:
		origin.card_in_slot = card
		card.card_slot_card_is_in = origin
	return_card(card)
	return true


## 结束拖动：原卡恢复，关掉拖动层和快看；滑开的牌滑回去（松手是插入时留着）
func end_drag() -> void:
	var card = card_being_dragged
	card_being_dragged = null
	drag_origin_slot = null
	if card and _ghost:
		card.modulate = Color.WHITE
	_waiting = {}
	_wait_count += 1
	if layer:
		if not _inserting:
			_close_zone()
		layer.queue_free()
		layer = null
	_inserting = false
	if peek:
		peek.cancel()


## 卡位在画布上的范围
func slot_rect(slot) -> Rect2:
	return Rect2(slot.global_position - slot.size / 2, slot.size)


# ---------- 插入 ----------

## 能插的缝的区域（排在别的区域前面）：rect 是缝隙区（缝两边各加卡牌宽度的 GAP_EDGE），line 是缝本身（两个卡位中间那一条，
## 第 0 格左边同样宽），open 是牌滑开之后插入的范围（加上让出来的那一格）；target 是 {insert: k, row: 那一排}；
## 滑开时用的 slots、plan（RunState.insert_plan）
func _gap_zones(card) -> Array:
	var zones := []
	for row in insert_rows(card):
		var slots: Array = row.slots
		var from: int = row.from
		var filled := []
		for i in slots.size():
			filled.append(i == from or slots[i].card_in_slot != null)
		for k in RunState.insert_gaps(filled, from):
			var right := slot_rect(slots[k])
			var gap := slot_rect(slots[1]).position.x - slot_rect(slots[0]).end.x
			var line := Rect2(right.position.x - gap, right.position.y, gap, right.size.y)
			var edge := right.size.x * GAP_EDGE
			var rect := line.grow_individual(edge, 0, edge, 0)
			var plan := RunState.insert_plan(filled, k, from)
			zones.append({"rect": rect, "line": line, "label": "", "style": "gap", "target": {"insert": k, "row": row},
				"slots": slots, "plan": plan, "open": rect.merge(slot_rect(slots[plan.at]))})
	return zones


## 指针进了要停够的一块（缝、dwell 的）：停够 INSERT_DELAY 秒（中途没有离开、没换别的：_wait_count 没变）就算它
func _wait_for(zone: Dictionary) -> void:
	var count := _wait_count
	get_tree().create_timer(INSERT_DELAY).timeout.connect(func() -> void:
		if count == _wait_count and layer and is_same(layer.under, zone):
			_open_zone(zone))


## 停够了：拖动层把这一块记成停够的（opened）；缝是旁边的牌滑开、让出一格（按 insert_plan）
func _open_zone(zone: Dictionary) -> void:
	_waiting = {}
	layer.open_zone(zone)
	if zone.has("plan"):
		for i in zone.plan.moves:
			var card = zone.slots[i].card_in_slot
			if card:
				card.move_to(zone.slots[zone.plan.moves[i]].position, MOVE_TIME)


## 离开停够的那一块（指针移出、取消拖动）：滑开的牌滑回去；没有停够的什么都不做
func _close_zone() -> void:
	if layer == null or layer.opened.is_empty():
		return
	var zone: Dictionary = layer.opened
	layer.close_zone()
	if zone.has("plan"):
		for i in zone.plan.moves:
			var card = zone.slots[i].card_in_slot
			if is_instance_valid(card):
				card.move_to(zone.slots[i].position, MOVE_TIME)


## 松手处的区域：停够了的那一块就是它（滑开的缝是插入，让开的牌留着）；没停够时：在缝本身上是 {}（弹回原处），
## 在卡牌的边缘那一小条上按那张牌算；dwell 的按它下面的区域算
func _release_zone(p: Vector2) -> Dictionary:
	var zone := layer.zone_at(p)
	if not ZoneLayer.delayed(zone):
		return zone
	if is_same(zone, layer.opened):
		_inserting = zone.style == "gap"
		return zone
	if zone.style == "gap" and zone.line.has_point(p):
		return {}
	return layer.zone_at(p, true)


# ---------- 快看 ----------

## card.gd 进入场景树时调用：进出哪张牌的范围都重新找指针下最上面那张
func connect_card_signals(card) -> void:
	card.hovered.connect(_update_hover.unbind(1))
	card.hovered_off.connect(_update_hover.unbind(1))


## 指针下最上面那张换了：旧的离开、新的进入。旧的可能已经删掉了（卖掉、合掉的牌不发离开的信号，
## 删掉的对象和 null 相等，所以按类型认"原来有一张"），也照样调 on_hovered_off_card
func _update_hover() -> void:
	var top = raycast_check_for_card()
	if is_instance_valid(hovered) and top == hovered:
		return
	var old = hovered
	hovered = top
	if typeof(old) == TYPE_OBJECT:
		on_hovered_off_card(old)
	if top:
		on_hovered_over_card(top)


## 摆好之后指针没动、牌换了位置（卖掉一张，旁边的挪过来）：等 delay 秒牌到位了再找一次指针下最上面那张
## （删掉的牌不发离开的信号；原来就压在指针下面的牌露出来，也不发进入的信号）。手机上没有悬停，不找
func recheck_hover(delay: float) -> void:
	if is_inside_tree() and not global_var.touch:
		get_tree().create_timer(delay + HOVER_SETTLE).timeout.connect(_update_hover)


## 悬停到一张牌上（指针下最上面那张）：PC 快看；手机靠长按（触摸会模拟鼠标经过，CardPeek 在手机上不理悬停）
func on_hovered_over_card(card) -> void:
	if card_being_dragged == null and peek:
		peek.hover_on(card.card_id, card.equip_id, _rect(card), null, card.behind != null, card.tags)


## 离开一张牌（指针下最上面的换了；card 可能已经删掉了）：下面没有别的牌就收起快看
func on_hovered_off_card(_card) -> void:
	if card_being_dragged == null and peek and hovered == null:
		peek.cancel()


## 卡牌在画布上的范围；正在移动的按落点算（牌滑到指针下时打开的快看不偏）
func _rect(card) -> Rect2:
	var size: Vector2 = card.face.get_size()
	return Rect2(card.get_parent().to_global(card.destination()) - size / 2, size)


# ---------- 拾取 ----------

## 指针下最上面那张（z_index 最大的）；要删掉的不算
func raycast_check_for_card():
	var top = null
	for hit in _raycast(COLLISION_MASK_CARD):
		var card = hit.collider.get_parent()
		if not card.is_queued_for_deletion() and (top == null or card.z_index > top.z_index):
			top = card
	return top


func raycast_check_for_card_slot():
	var result := _raycast(COLLISION_MASK_CARD_SLOT)
	return result[0].collider.get_parent() if not result.is_empty() else null


func _raycast(mask: int) -> Array:
	var parameters := PhysicsPointQueryParameters2D.new()
	parameters.position = get_global_mouse_position()
	parameters.collide_with_areas = true
	parameters.collision_mask = mask
	return get_world_2d().direct_space_state.intersect_point(parameters)
