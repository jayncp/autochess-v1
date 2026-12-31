class_name RunStateCodec
## 对局状态（RunState）的存和读：写成可以直接存成 JSON 的字典、从字典读回来、
## 查存档里有没有现在认不得的卡、天赋、效果牌、事件。存档（RunSave）、对局记录（RunRecord）经 AdventureRun 用它；
## 多人的存档（VersusRun）也用它，只是牌库是全桌共用的一个，不写在每个玩家的状态里。
## 格式的版本是 RunState.VERSION，字段见 docs/design/save-data.md。


## 全部状态（含牌库和玩家的随机数），可以直接写成 JSON。设定（RunConfig，含经济规则）不在里面，读的时候另给；
## 天赋一直生效的（改数的条目、金币的下限、不能做的操作）不在里面，读的时候按设定里的天赋现算。
## with_pool 为假时不写牌库（多人共用的，另写一份）
static func to_dict(state: RunState, with_pool := true) -> Dictionary:
	var data := {
		"version": RunState.VERSION,
		"turn": state.turn,
		"gold": state.gold,
		"xp": state.xp,
		"level": state.level,
		"debt": state.debt,
		"pool": state.pool.to_dict() if with_pool else {},
		"shop": state.shop.duplicate(),
		"locked": state.locked,
		"free_refreshes": state.free_refreshes,
		"hand": state.hand.duplicate(true),
		"lineup": state.lineup_slots.duplicate(true),
		"life": state.life,
		"max_life": state.max_life,
		"pending_talents": state.pending_talents.duplicate(true),
		"pending_cards": state.pending_cards.duplicate(true),
		"pending_events": state.pending_events.duplicate(true),
		"event_log": state.event_log.duplicate(true),
		"next_event": state.next_event,
		"next_talent": state.next_talent,
		"talents": state.talents.duplicate(true),
		"talent_pool": state.talent_pool.to_dict(),
		"talent_order": state.talent_order.duplicate(),
		"rng": JsonIO.save_rng(state.rng),
	}
	if not with_pool:
		data.erase("pool")
	return data


## 从 to_dict 的结果恢复（经过 JSON 的也行）；读回来接着操作，结果和没存过的一样。版本要是 RunState.VERSION（旧的由 RunSave 挡掉），
## 里面的卡、天赋、效果牌都要认得（unknown，同样由 RunSave 挡掉）；只是数值变了的照读。
## 多人另给第几个座位和共用的牌库（那时 data 里没有 pool）
static func from_dict(data: Dictionary, run_config: RunConfig, seat := -1, shared_pool: CardPool = null) -> RunState:
	var state := RunState.new(run_config, seat, shared_pool)
	var d: Dictionary = JsonIO.ints(data)
	state.turn = d.turn
	state.gold = d.gold
	state.xp = d.xp
	state.level = d.level
	state.debt = d.debt
	if shared_pool == null:
		state.pool = CardPool.from_dict(data.pool)
	state.shop = d.shop
	state.locked = d.locked
	state.free_refreshes = d.free_refreshes
	state.hand = d.hand
	state.lineup_slots = d.lineup
	state.life = d.life
	state.max_life = d.max_life
	state.pending_talents = d.pending_talents
	state.pending_cards = d.pending_cards
	state.pending_events = d.pending_events
	state.event_log = d.event_log
	state.next_event = d.next_event
	state.next_talent = d.next_talent
	for entry in d.talents:
		# 天赋的效果条数在新版本里变了：计数按现在的条数补 0 或截掉
		var effects: int = run_config.talents[entry.id].effects.size()
		for key in ["counts", "fired"]:
			var counts: Array = entry[key]
			counts.resize(mini(counts.size(), effects))
			while counts.size() < effects:
				counts.append(0)
		state.talents.append(entry)
	state.talent_pool = CardPool.from_dict(data.talent_pool)
	state.talent_order = d.talent_order
	JsonIO.load_rng(state.rng, data.rng)
	TalentEngine.rebuild(state)
	return state


## 存档（to_dict 的结果）里认不得的 id：牌库、商店、手牌、队列、待选的牌里的卡和效果牌，记住的牌，
## 选了的、待选的、天赋池里的天赋（talents 是现在的天赋定义，单人的是 TalentDB.solo()），牌上认不得的标签（写它的 kind），
## 待处理的、处理过的事件（events 是现在的事件定义）。读档的宽松规则：有认不得的这一局作废
static func unknown(data: Dictionary, talents: Dictionary, events: Dictionary) -> Array:
	var cards: Array = data.pool.counts.keys() + data.pool.removed.keys() + data.shop.filter(func(id): return id != "")
	var talent_ids: Array = data.talent_pool.counts.keys() + data.talent_pool.removed.keys()
	var found := []
	var tags := []
	for item in data.hand:
		if not CardDB.has(item.card) and not ItemDB.has(item.card):
			found.append(item.card)
		if RunState.equip_id(item) != "":
			cards.append(RunState.equip_id(item))
	for unit in data.lineup:
		if unit:
			cards.append_array([unit.card] + ([RunState.equip_id(unit)] if RunState.equip_id(unit) != "" else []))
	for item in data.hand + data.lineup:
		if item:
			tags.append_array(item.get("tags", []) + item.get("equip", {}).get("tags", []))
	found.append_array(tags.filter(func(tag): return not CardTags.known(tag)).map(func(tag): return str(tag.get("kind", "")) if tag is Dictionary else str(tag)))
	var event_ids := []
	for offer in data.pending_cards:
		cards.append_array(offer.cards)
		if offer.kind == "pack" and not ItemDB.has(offer.source) or offer.kind == "swap" and not (ItemDB.has(offer.source) or events.has(offer.source)):
			found.append(offer.source)
		elif offer.kind == "pick":
			talent_ids.append(offer.source)
		elif offer.kind == "event":
			event_ids.append(offer.source)
	for offer in data.pending_events:
		event_ids.append_array(offer.offer + ([offer.event] if offer.event != "" else []))
	for entry in data.event_log:
		event_ids.append(entry.event)
	for entry in data.talents:
		if entry.source.get("kind") == "event":
			event_ids.append(entry.source.id)
	if data.next_event != "":
		event_ids.append(data.next_event)
	found.append_array(event_ids.filter(func(id): return not events.has(id)))
	for offer in data.pending_talents:
		for slot in offer.slots:
			talent_ids.append_array(slot)
	if data.next_talent != "":
		talent_ids.append(data.next_talent)
	for entry in data.talents:
		talent_ids.append(entry.id)
		if entry.source.get("kind") == "talent":
			talent_ids.append(entry.source.id)
		if entry.kept != "":
			cards.append(entry.kept)
	found.append_array(cards.filter(func(id): return not CardDB.has(id)))
	found.append_array(talent_ids.filter(func(id): return not talents.has(id)))
	return found
