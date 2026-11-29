extends BoardDrag
## 科研模式的拖放：阵容在 sandbox.gd 里（lineups），这里按阵容摆卡，拖放后改阵容再重摆。
## - 从选卡区拖出的卡（双方都可以）：角色是空卡位"上场"、有人的卡位"替换"（装备保留）；装备是有角色的卡位"装备"（已有就换掉）；放到别处作废；
## - 场上的卡：拖到另一个卡位"移到这里"、"互换"，拖到选卡区那一排"移除"，松在空白处放回原处；
## - 大图放在选卡区那一排（拖场上的卡时"移除"区域让开大图）；
## - 点卡或空卡位：选中这个卡位；再点一次已选中的卡打开细看面板（卸下装备、移除）。PC 右键直接打开。

@onready var sandbox = $".."
## 队列里卡牌的样子：[缩放, 是否紧凑卡]
var lineup_look := [0.6, false]


## 按阵容摆卡：先清掉，再按每个卡位的内容生成
func render(slots: Dictionary) -> void:
	for child in get_children():
		if child != card_being_dragged and child.has_method("set_look"):
			remove_child(child)
			child.queue_free()
	for side in slots:
		for slot in slots[side]:
			var unit: Array = sandbox.lineups[side][slot.get_meta("index")]
			slot.card_in_slot = null
			if unit.is_empty():
				continue
			var card = load_card.generate(unit[0], unit[1])
			card.set_look(lineup_look[0], lineup_look[1])
			card.position = slot.position
			card.card_slot_card_is_in = slot
			card.old_z_index = 0
			slot.card_in_slot = card
			add_child(card)


## 从选卡区拖出一张卡：在指针处生成（不显示，原卡还在选卡区，不留影子），一按下就开始拖动
func start_drag_new(id: String) -> void:
	var card = load_card.generate_single_card(id)
	card.set_meta("picked", id)
	card.position = get_global_mouse_position()
	add_child(card)
	start_drag(card, false)
	begin_drag()
	layer.point(card.position)


func drop_zones(card) -> Array:
	var picked: String = card.get_meta("picked", "")
	var character: bool = picked != "" and CardDB.card(picked).type == "character"
	var zones := []
	for side in [1, 2]:
		for slot in sandbox._slots[side]:
			if slot == drag_origin_slot:
				continue
			var filled: bool = not sandbox.lineups[side][slot.get_meta("index")].is_empty()
			var label := ""
			if picked == "":
				label = "ui.drop.swap" if filled else "ui.drop.move"
			elif character:
				label = "ui.drop.replace" if filled else "ui.drop.deploy"
			elif filled:
				label = "ui.drop.equip"
			if label:
				zones.append({"rect": slot_rect(slot), "label": label, "target": slot, "style": "slot"})
	if picked == "":
		zones.append({"rect": preview_band(), "label": "ui.drop.remove", "target": "remove", "style": "remove"})
	return zones


## 选卡区那一排
func preview_band() -> Rect2:
	return sandbox.get_node("Picker").get_global_rect()


## target：卡位，或者 "remove"（选卡区那一排）、null（空白处）
func drop_card(target) -> void:
	var card = card_being_dragged
	var origin = drag_origin_slot
	end_drag()
	var slot: CardSlot = target if target is CardSlot else null
	if card.has_meta("picked"):
		card.queue_free()
		if slot:
			sandbox.place(slot.get_meta("side"), slot.get_meta("index"), card.get_meta("picked"))
	elif slot and slot != origin:
		sandbox.move_unit(origin.get_meta("side"), origin.get_meta("index"), slot.get_meta("side"), slot.get_meta("index"))
		sandbox.select_slot(slot.get_meta("side"), slot.get_meta("index"))
	elif target is String and target == "remove":
		sandbox.set_unit(origin.get_meta("side"), origin.get_meta("index"), "", "")
	sandbox.refresh()
	lineup_changed.emit()


func tap_card(card) -> void:
	var slot = card.card_slot_card_is_in
	if slot and sandbox.selected == [slot.get_meta("side"), slot.get_meta("index")]:
		open_detail(card)
		sandbox.refresh()
		return
	if slot:
		sandbox.select_slot(slot.get_meta("side"), slot.get_meta("index"))
	sandbox.refresh()


## 场上的卡：卸下装备（带装备时）、移除
func detail_actions(card) -> Array:
	var slot = card.card_slot_card_is_in
	if slot == null:
		return []
	var side: int = slot.get_meta("side")
	var index: int = slot.get_meta("index")
	var card_id: String = card.card_id
	var actions := []
	if card.equip_id:
		actions.append(CardDetail.Action.new("ui.sandbox.unequip", func(): sandbox.set_unit(side, index, card_id, "")))
	actions.append(CardDetail.Action.new("ui.sandbox.remove", func(): sandbox.set_unit(side, index, "")))
	return actions


func tap_slot(slot) -> void:
	sandbox.select_slot(slot.get_meta("side"), slot.get_meta("index"))
	sandbox.refresh()


func return_card(_card) -> void:
	sandbox.refresh()
