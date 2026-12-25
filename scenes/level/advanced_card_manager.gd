extends BoardDrag
## 闯关布阵的拖放规则（docs/design/ui.md 5.1，和冒险的备战页面一样，只是没有商店、卖出）。拖动的公共部分见 BoardDrag。
## 状态记在节点上（卡位的 card_in_slot、手牌的 player_hand），不走 RunState。
## 卡牌的样子由布阵界面给出：队列（lineup_look）、手牌（由 player_hand 设置）、手牌区（hand_zone，往下到屏幕边）。
## 拖动时能放的区域：手牌的角色（带不带装备）是空卡位"上场"、有人的卡位"替换"；手牌的装备是有角色的卡位"装备"；
## 场上的卡是别的卡位"移到这里"、"互换"；都可以放回手牌那一排（按松手的位置排进去；带装备的角色拆开，装备紧跟在后面，
## 场上拿下来的拆不拆看设置"下场时拆开装备"）。角色（手牌的、场上的）还能插到两张牌中间（停顿和滑开在 BoardDrag，
## 谁挪到哪是 RunState.insert_plan）。
## 松在别处（空白处、对方那一排、没解锁的卡位）弹回原处；手牌里带装备的角色弹回原处时照样拆开。
## 被替换下来的牌、被换下来的装备放到拖上去的那张牌原来在手牌里的位置。没解锁的卡位不亮；大图放在对方那一排。
## 点卡打开细看面板：手牌的角色"上场"（放到第一个空卡位，没有空位时灰掉）、带装备的多一个"拆开"（装备放在它后面）；
## 场上的卡"回手牌"（放在手牌最后，带装备的拆不拆看设置）、带装备的多一个"卸下装备"（装备放在手牌最后，角色留在场上）；对方的卡没有按钮。
## 双击手牌的角色（带不带装备）上场到第一个空卡位，没有空位时牌抖一下；装备、场上的卡、对方的卡双击没有作用。

const DEFAULT_CARD_MOVE_SPEED = 0.1
## 场上互换时，被换的卡移到原位置的时长
const SWAP_TIME := 0.14
const CARD_DRAW_SPEED = 0.2

var level_id
var player_hand_reference
## 敌方的卡（不能拖动），布阵界面按布局摆放
var enemy_cards := []
## 队列里卡牌的样子：[缩放, 是否紧凑卡]
var lineup_look := [0.6, false]
## 拖动时放大图的那一排（对方一排）、手牌区（"放回手牌"，往下到屏幕边），由布阵界面按布局给出
var preview := Rect2()
var hand_zone := Rect2()


func _ready() -> void:
	player_hand_reference = $"../player_hand"
	level_id = $"..".level_id
	var level := LevelDB.level(level_id)
	for id in level.hand:
		add_card_to_hand_by_id(id)
	for unit in level.enemy:
		var card = load_card.generate(unit[0], unit[1])
		card.is_enemy_card = true
		add_child(card)
		enemy_cards.append(card)


func detail_actions(card) -> Array:
	if card.is_enemy_card:
		return []
	if card.card_slot_card_is_in != null:
		var actions := [CardDetail.Action.new("ui.level_setup.to_hand", to_hand.bind(card))]
		if card.equip_id:
			actions.append(CardDetail.Action.new("ui.sandbox.unequip", unequip.bind(card)))
		return actions
	var actions := []
	if card.card_id:
		actions.append(CardDetail.Action.new("ui.level_setup.deploy", deploy.bind(card), first_empty_slot() == null, true))
	if card.card_id and card.equip_id:
		actions.append(CardDetail.Action.new("ui.level_setup.split", split.bind(card)))
	return actions


func default_action(card) -> Callable:
	if card.is_enemy_card or card.card_slot_card_is_in != null or card.card_id == "":
		return Callable()
	return deploy_or_shake.bind(card)


## 双击手牌的角色：上场；没有空位时牌抖一下
func deploy_or_shake(card) -> void:
	if first_empty_slot() == null:
		UiDraw.shake(card)
	else:
		deploy(card)


## 第一个空着的、解锁了的卡位；没有为 null
func first_empty_slot():
	for slot in $"../player_card_slots".get_children():
		if slot.interactable and slot.card_in_slot == null:
			return slot
	return null


## 手牌的角色上场：放到第一个空卡位
func deploy(card) -> void:
	var slot = first_empty_slot()
	if slot and is_instance_valid(card) and card.card_slot_card_is_in == null:
		place_card(card, slot)
		Audio.play("drop")
		lineup_changed.emit()


## 手牌里带装备的角色拆开：角色留在原处，装备放在它后面
func split(card) -> void:
	if is_instance_valid(card) and card in player_hand_reference.player_hand:
		_to_hand(card, player_hand_reference.player_hand.find(card))
		Audio.play("drop")


## 场上的卡回手牌：放在手牌最后，带装备的拆不拆看设置
func to_hand(card) -> void:
	if not is_instance_valid(card) or card.card_slot_card_is_in == null:
		return
	_leave_slot(card)
	_to_hand(card, player_hand_reference.player_hand.size(), GameSettings.split_equip)
	Audio.play("drop")
	lineup_changed.emit()


## 场上带装备的角色卸下装备：装备放在手牌最后，角色留在场上
func unequip(card) -> void:
	if not is_instance_valid(card) or card.card_slot_card_is_in == null or card.equip_id == "":
		return
	var equip = _spawn("", card.equip_id, card.position)
	load_card.show_cards(card, card.card_id, "")
	player_hand_reference.insert_card(equip, player_hand_reference.player_hand.size(), DEFAULT_CARD_MOVE_SPEED)
	Audio.play("drop")
	lineup_changed.emit()


func drop_zones(card) -> Array:
	var zones := []
	for slot in $"../player_card_slots".get_children():
		if not slot.interactable or slot == drag_origin_slot:
			continue
		var filled: bool = slot.card_in_slot != null
		var label := ""
		if drag_origin_slot != null:
			label = "ui.drop.swap" if filled else "ui.drop.move"
		elif card.card_id:
			label = "ui.drop.replace" if filled else "ui.drop.deploy"
		elif filled:
			label = "ui.drop.equip"
		if label:
			zones.append({"rect": slot_rect(slot), "label": label, "target": slot, "style": "slot", "empty": not filled})
	zones.append({"rect": hand_zone, "label": hand_label(card), "target": "hand", "style": "hand"})
	return zones


## 能插入的队列：解锁了的卡位，角色才有（装备没有）
func insert_rows(card) -> Array:
	if card.card_id == "":
		return []
	var slots := _slots()
	return [{"slots": slots, "from": slots.find(drag_origin_slot)}]


func preview_band() -> Rect2:
	return preview


func return_card(card) -> void:
	if card.card_slot_card_is_in != null:
		place_card(card, card.card_slot_card_is_in)
	else:
		player_hand_reference.add_card_to_hand(card, DEFAULT_CARD_MOVE_SPEED)


## 把正在拖动的卡放下（docs/design/ui.md 5.1）：target 是卡位、"hand"（手牌那一排：按松手的位置排进去）、
## {insert: k}（插到第 k 个卡位前面），不在任何区域上（空白处、对方那一排、没解锁的卡位）是 null：弹回原处，手牌里带装备的角色照样拆开
func drop_card(target) -> void:
	var card = card_being_dragged
	var origin_slot = drag_origin_slot
	var pointer: Vector2 = layer.pointer if layer else card.position
	end_drag()
	var hand: Array = player_hand_reference.player_hand
	var slot: CardSlot = target if target is CardSlot and target.interactable else null
	var done := true
	if target is Dictionary:
		_insert(card, target.insert, origin_slot)
	elif target is String and target == "hand":
		var index := _hand_index(pointer.x, card)
		# 手牌放回自己原来的位置（没有拆开）不算放成了什么
		done = origin_slot != null or index != hand.find(card) or card.equip_id != "" and card.card_id != ""
		_to_hand(card, index, origin_slot == null or GameSettings.split_equip)
	elif slot == null or (slot.card_in_slot == null and card.card_id == ""):
		# 别处，或者装备拖到空卡位（装备不能单独上场）：弹回原处
		if origin_slot != null:
			place_card(card, origin_slot)
		elif card in hand:
			_to_hand(card, hand.find(card))
		done = false
	elif slot.card_in_slot == null:
		place_card(card, slot)
	else:
		drop_on_card(card, slot, origin_slot)
	if done:
		Audio.play("drop")
	lineup_changed.emit()


## 放到有卡的格子上；被替换下来的牌、被换下来的装备放到拖上去的那张牌原来在手牌里的位置
func drop_on_card(card, slot, origin_slot):
	var target = slot.card_in_slot
	var back: int = player_hand_reference.player_hand.find(card)
	# 一张角色、一张装备，都没合并过：合并
	if can_merge(card, target):
		load_card.union_two_cards(target, card)
		player_hand_reference.remove_card_from_hand(card)
		card.queue_free()
	# 装备拖到已合并的卡上：换装备，旧装备回手
	elif card.card_id == "" and target.card_id != "" and target.equip_id != "":
		var old_equip = _spawn("", target.equip_id, target.position)
		load_card.show_cards(target, target.card_id, card.equip_id)
		player_hand_reference.remove_card_from_hand(card)
		card.queue_free()
		player_hand_reference.insert_card(old_equip, back, DEFAULT_CARD_MOVE_SPEED)
	# 场上的卡拖到场上另一张卡：互换位置，被换的卡移到原位置
	elif origin_slot != null:
		place_card(card, slot)
		target.card_slot_card_is_in = origin_slot
		origin_slot.card_in_slot = target
		target.move_to(origin_slot.position, SWAP_TIME)
	# 手牌拖到场上的卡：手牌占位，原来那张整张回手，不拆开
	else:
		target.card_slot_card_is_in = null
		slot.card_in_slot = null
		place_card(card, slot)
		player_hand_reference.insert_card(target, back, DEFAULT_CARD_MOVE_SPEED)

# 一张是只有角色的卡，另一张是只有装备的卡
func can_merge(card_1, card_2):
	var is_char = func(c): return c.card_id != "" and c.equip_id == ""
	var is_equip = func(c): return c.card_id == "" and c.equip_id != ""
	return (is_char.call(card_1) and is_equip.call(card_2)) or (is_equip.call(card_1) and is_char.call(card_2))

# 把卡牌放进格子
func place_card(card, slot):
	player_hand_reference.remove_card_from_hand(card)
	card.z_index = 0
	card.old_z_index = 0
	card.card_slot_card_is_in = slot
	card.set_look(lineup_look[0], lineup_look[1])
	card.move_to(slot.position, DEFAULT_CARD_MOVE_SPEED)
	slot.card_in_slot = card


## 插到第 k 个卡位前面（解锁了的卡位里数）：旁边的牌按 RunState.insert_plan 让开一格（拖动时已经滑过去了），这张放在让出来的那一格
func _insert(card, k: int, origin_slot) -> void:
	var slots := _slots()
	var filled := slots.map(func(s): return s == origin_slot or s.card_in_slot != null)
	var plan := RunState.insert_plan(filled, k, slots.find(origin_slot))
	if plan.is_empty():
		return_card(card)
		return
	var moving := {}
	for i in plan.moves:
		moving[i] = slots[i].card_in_slot
		slots[i].card_in_slot = null
	for i in plan.moves:
		var target: CardSlot = slots[plan.moves[i]]
		target.card_in_slot = moving[i]
		moving[i].card_slot_card_is_in = target
		moving[i].move_to(target.position, DEFAULT_CARD_MOVE_SPEED)
	place_card(card, slots[plan.at])


## 解锁了的卡位（从前往后）
func _slots() -> Array:
	return $"../player_card_slots".get_children().filter(func(s): return s.interactable)


## 场上的卡离开卡位（之后放进手牌）
func _leave_slot(card) -> void:
	if card.card_slot_card_is_in != null:
		card.card_slot_card_is_in.card_in_slot = null
		card.card_slot_card_is_in = null


## 放进手牌的第 index 张（之前在手牌里的先拿出来）：带装备的角色拆成两张，角色在 index，装备紧跟在后面；split 为假时整张放进去
func _to_hand(card, index: int, split := true) -> void:
	var hand = player_hand_reference
	if card.card_id == "" or card.equip_id == "" or not split:
		hand.insert_card(card, index, DEFAULT_CARD_MOVE_SPEED)
		return
	var chara = _spawn(card.card_id, "", card.position)
	var equip = _spawn("", card.equip_id, card.position)
	hand.remove_card_from_hand(card)
	card.queue_free()
	hand.insert_card(chara, index, DEFAULT_CARD_MOVE_SPEED)
	hand.insert_card(equip, index + 1, DEFAULT_CARD_MOVE_SPEED)


## 新生成一张卡（拆开、换下来的装备），从 at 飞过去
func _spawn(card_id: String, equip_id: String, at: Vector2):
	var card = load_card.generate(card_id, equip_id)
	card.position = at
	add_child(card)
	return card


## 松在手牌那一排：排在指针左边的几张后面（不算拖着的这张；按牌在手牌里的位置算，正在滑过去的按落点）
func _hand_index(x: float, dragged) -> int:
	var count := 0
	for card in player_hand_reference.player_hand:
		if card != dragged and card.starting_position.x < x:
			count += 1
	return count


func add_card_to_hand_by_id(id):
	var new_card = load_card.generate_single_card(id)
	player_hand_reference.add_card_to_hand(new_card,CARD_DRAW_SPEED)
	self.add_child(new_card)
