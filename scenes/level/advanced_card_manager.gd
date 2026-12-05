extends BoardDrag
## 闯关布阵的拖放规则（docs/design/game-design.md 第 7 节「布阵交互」）。拖动的公共部分见 BoardDrag。
## 卡牌的样子由布阵界面给出：队列（lineup_look）、手牌（由 player_hand 设置）。
## 拖动时能放的区域：手牌的角色（带不带装备）是空卡位"上场"、有人的卡位"替换"；手牌的装备是有角色的卡位"装备"；
## 场上的卡是别的卡位"移到这里"、"互换"；都可以放回手牌那一排。没解锁的卡位不亮；大图放在对方那一排。
## 点卡打开细看面板：手牌的角色"上场"（放到第一个空卡位，没有空位时灰掉）、带装备的多一个"拆开"；场上的卡"回手牌"（同拖到格子以外）；对方的卡没有按钮。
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
## 拖动时放大图的那一排（对方一排），由布阵界面按布局给出
var preview := Rect2()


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
		return [CardDetail.Action.new("ui.level_setup.to_hand", to_hand.bind(card))]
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
		CardDetail.shake(card)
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
		lineup_changed.emit()


## 带装备的手牌拆成角色、装备两张
func split(card) -> void:
	if is_instance_valid(card):
		drop_outside(card)


## 场上的卡回手牌（和拖到格子以外一样，带装备的拆开）
func to_hand(card) -> void:
	if not is_instance_valid(card) or card.card_slot_card_is_in == null:
		return
	card.card_slot_card_is_in.card_in_slot = null
	card.card_slot_card_is_in = null
	drop_outside(card)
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
	zones.append({"rect": player_hand_reference.row_rect(), "label": "ui.drop.hand", "target": "hand", "style": "hand"})
	return zones


func preview_band() -> Rect2:
	return preview


func return_card(card) -> void:
	if card.card_slot_card_is_in != null:
		place_card(card, card.card_slot_card_is_in)
	else:
		player_hand_reference.add_card_to_hand(card, DEFAULT_CARD_MOVE_SPEED)


# 把正在拖动的卡放下：target 是卡位，或者 "hand"（手牌那一排）、null（空白处）都算格子以外。
# 规则见 docs/design/game-design.md 第 7 节「布阵交互」
func drop_card(target) -> void:
	var card = card_being_dragged
	var origin_slot = drag_origin_slot
	end_drag()
	var slot: CardSlot = target if target is CardSlot else null

	# 放到格子以外（手牌那一排、空白处、敌方一排、没解锁的卡位）：回手，已合并的卡拆开
	if slot == null or slot.interactable == false:
		drop_outside(card)
	# 空格：装备不能单独上场，退回手牌；角色或已合并的卡放入
	elif slot.card_in_slot == null:
		if card.card_id == "":
			player_hand_reference.add_card_to_hand(card,DEFAULT_CARD_MOVE_SPEED)
		else:
			place_card(card, slot)
	else:
		drop_on_card(card, slot, origin_slot)
	lineup_changed.emit()

# 放到有卡的格子上
func drop_on_card(card, slot, origin_slot):
	var target = slot.card_in_slot
	# 一张角色、一张装备，都没合并过：合并
	if can_merge(card, target):
		load_card.union_two_cards(target, card)
		player_hand_reference.remove_card_from_hand(card)
		card.queue_free()
	# 装备拖到已合并的卡上：换装备，旧装备回手
	elif card.card_id == "" and target.card_id != "" and target.equip_id != "":
		var old_equip_id = target.equip_id
		load_card.show_cards(target, target.card_id, card.equip_id)
		player_hand_reference.remove_card_from_hand(card)
		card.queue_free()
		var old_equip = load_card.generate("", old_equip_id)
		old_equip.position = target.position
		self.add_child(old_equip)
		player_hand_reference.add_card_to_hand(old_equip,DEFAULT_CARD_MOVE_SPEED)
	# 场上的卡拖到场上另一张卡：互换位置，被换的卡移到原位置
	elif origin_slot != null:
		place_card(card, slot)
		target.card_slot_card_is_in = origin_slot
		origin_slot.card_in_slot = target
		animate_card_to_position(target, origin_slot.position, SWAP_TIME)
	# 手牌拖到场上的卡：手牌占位，原来那张整张回手，不拆开
	else:
		target.card_slot_card_is_in = null
		slot.card_in_slot = null
		place_card(card, slot)
		player_hand_reference.add_card_to_hand(target,DEFAULT_CARD_MOVE_SPEED)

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

# 放到格子以外：回手，已合并的卡拆开
func drop_outside(card):
	if card.card_id == "" or card.equip_id == "":
		player_hand_reference.add_card_to_hand(card,DEFAULT_CARD_MOVE_SPEED)
		return
	var new_chara_card = load_card.generate(card.card_id)
	var new_equip_card = load_card.generate("", card.equip_id)
	new_chara_card.position = card.position
	new_equip_card.position = card.position
	# 从手牌移除该牌(若在手牌中)，删除该牌
	player_hand_reference.remove_card_from_hand(card)
	card.queue_free()
	player_hand_reference.add_card_to_hand(new_chara_card,DEFAULT_CARD_MOVE_SPEED)
	player_hand_reference.add_card_to_hand(new_equip_card,DEFAULT_CARD_MOVE_SPEED)
	self.add_child(new_chara_card)
	self.add_child(new_equip_card)

func add_card_to_hand_by_id(id):
	var new_card = load_card.generate_single_card(id)
	player_hand_reference.add_card_to_hand(new_card,CARD_DRAW_SPEED)
	self.add_child(new_card)
