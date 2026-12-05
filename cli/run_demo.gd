extends SceneTree
## 对局状态的演示（just run-demo）：固定的种子、正式的经济规则和全部卡牌，按一套简单的打法自动走几个回合
## （进入回合、买、上场、装备、刷新、升级、卖），再演示三个入口（指定给一张牌、给一张觉醒的、原地换）。
## 每一步打印操作、发生了什么（RunState 的事件）和操作之后的金币、等级、商店、手牌、队列，能对着规则读一遍：
## 规则见 docs/plans/run-state.md 第 3 节、docs/design/economy.md。
## 用法：just run-demo [种子] [回合数]
##
## 打法是 RunBot（冒险试玩的临时对手也用它），另外第 3 回合结束时锁定商店。最后卖一张场上带装备的普通角色、一张觉醒的。

var state: RunState
var bot: RunBot
var _step := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]) if args.size() > 0 else 1
	var rounds := int(args[1]) if args.size() > 1 else 6
	state = RunState.new(RunConfig.new(seed_value))
	bot = RunBot.new(state, _do)
	print("对局状态的演示：种子 %d，%d 个回合（正式的经济规则 data/economy.json，全部 %d 种原卡）" % [seed_value, rounds, state.config.cards.size()])
	for i in rounds:
		_play_round()
	_entries()
	quit()


# ---- 打法（RunBot）----

func _play_round() -> void:
	print("\n========== 第 %d 回合 ==========" % (state.turn + 1))
	_do("进入回合", state.start_round())
	bot.act()
	if state.turn == 3:
		_do("锁定商店（下一回合不换）", state.set_locked(true))


## 三个入口（3.8）：指定给一张牌（凑合成）、按抽一张来抽再拿 3 张（觉醒的）、原地换；最后卖掉一张觉醒的
func _entries() -> void:
	print("\n========== 三个入口 ==========")
	var pair := ""
	for item in state.hand + state.lineup_slots:
		if item and CardDB.card(item.card).type == "character" and not CardDB.is_awakened(item.card) and state.owned(item.card) == 2:
			pair = item.card
			break
	if pair == "":
		pair = state.lineup_slots[0].card if state.lineup_slots[0] else "tiger"
		_do("指定给一张 %s" % _name(pair), state.gain(pair))
	_do("指定给一张 %s（凑够三张）" % _name(pair), state.gain(pair))
	var drawn := state.pool.draw(CardPool.card_filter({"type": "character", "star": 3}))
	print("  从牌库抽一种 3★ 角色：%s（牌库剩 %d 张）" % [_name(drawn), state.pool.left(drawn)])
	_do("给一张觉醒的 %s（拿 3 张）" % _name(CardDB.awakened_id(drawn)), state.gain(CardDB.awakened_id(drawn)))
	print("  %s 牌库剩 %d 张" % [_name(drawn), state.pool.left(drawn)])
	var into := state.pool.draw(CardPool.card_filter({"type": "character", "star": 4}))
	_do("原地换：卡位第 1 格换成 %s" % _name(into), state.replace([RunState.LINEUP, 0], into))
	for i in state.slots():
		var unit: Dictionary = state.lineup_slots[i]
		if unit and unit.equip and not CardDB.is_awakened(unit.card):
			_do("卖场上的 %s（装备回手牌）" % _item(unit), state.sell([RunState.LINEUP, i]))
			break
	for i in state.hand.size():
		if CardDB.is_awakened(state.hand[i].card):
			_do("卖 %s（觉醒的 3 倍）" % _name(state.hand[i].card), state.sell([RunState.HAND, i]))
			break


# ---- 打印 ----

## 做一个操作：打印操作、发生了什么、操作之后的状态
func _do(label: String, out: RunState.Outcome) -> void:
	_step += 1
	print("\n%d. %s" % [_step, label])
	if not out.ok():
		print("  没做成：%s" % out.reason)
		return
	for e in out.events:
		print("  · " + _event(e))
	_print_state()


func _event(e: Dictionary) -> String:
	match e.type:
		"round":
			return "进入第 %d 回合" % e.turn
		"interest":
			return "利息 +%d" % e.gold
		"income":
			return "每回合的金币 +%d" % e.gold
		"xp":
			return "经验 +%d" % e.amount
		"level_up":
			return "升到 %d 级（%s）" % [e.level, "经验够了" if e.source == "xp" else "花 %d 金币" % e.cost]
		"free_refreshes":
			return "免费刷新 +%d 次" % e.count
		"refresh":
			var how: String = {"auto": "进入回合，不收钱", "manual": "花 %d 金币" % e.cost, "free": "用了一次免费刷新"}[e.source]
			return "商店换一批（%s）" % how
		"lock":
			return "锁定商店" if e.locked else "解锁商店"
		"buy":
			return "买了商店第 %d 格的 %s，花 %d 金币" % [e.slot + 1, _name(e.card), e.cost]
		"sell":
			return "卖了%s的 %s，得 %d 金币" % [_place(e.from), _name(e.card), e.price]
		"gain":
			return "得到 %s，放在%s" % [_name(e.card), _place(e.to)]
		"lose":
			return "失去%s的 %s（%s）" % [_place(e.from), _name(e.card), "回牌库" if e.to == CardPool.RETURN else "这一局移除"]
		"unequip":
			return "装备 %s 从%s回到%s" % [_name(e.card), _place(e.from), _place(e.to)]
		"move":
			return "%s：%s → %s" % [_name(e.card), _place(e.from), _place(e.to)]
		"equip":
			return "装备 %s 装到%s的角色身上" % [_name(e.card), _place(e.at)]
		"replace":
			return "%s的 %s 换成 %s" % [_place(e.at), _name(e.old), _name(e.card)]
		"awaken":
			var others: Array = e.from.map(func(at): return _place(at))
			return "三张合成 %s，落在%s；%s空出来" % [_name(e.card), _place(e.at), "、".join(others)]
	return str(e)


func _place(at: Array) -> String:
	match at[0]:
		RunState.HAND:
			return "手牌第 %d 张" % (at[1] + 1)
		RunState.LINEUP:
			return "卡位第 %d 格" % (at[1] + 1)
	return "商店第 %d 格" % (at[1] + 1)


func _name(id: String) -> String:
	return CardDB.card_name(id) if CardDB.has(id) else id


func _item(item: Dictionary) -> String:
	if not CardDB.has(item.get("card", "")):
		return str(item)
	var text := _name(item.card)
	return text + "+" + _name(item.equip) if item.equip else text


func _print_state() -> void:
	var level := "%d 级（经验 %d/%d）" % [state.level, state.xp, state.xp_needed()] if state.level < RunState.MAX_LEVEL else "%d 级（满级）" % state.level
	var interest := "利息 %d（再存 %d 到下一档）" % [state.interest(), state.interest_gap()] if state.interest_gap() else "利息 %d（到上限）" % state.interest()
	print("  金币 %d · %s · %s · 刷新 %d、升级 %d" % [state.gold, level, interest, state.refresh_cost(), state.level_cost()])
	var shop := []
	for i in state.shop.size():
		var id: String = state.shop[i]
		if id == "":
			shop.append("（空）")
		else:
			shop.append("%s %d★ 已有 %d ▮%d/%d" % [_name(id), CardDB.card(id).star, state.owned(id), state.shop_stock[i], state.total_copies(id)])
	print("  商店%s：%s" % ["（锁定）" if state.locked else "", " | ".join(shop)])
	print("  手牌：%s" % ("、".join(state.hand.map(_item)) if state.hand else "（空）"))
	var slots := []
	for i in RunState.LINEUP_SIZE:
		var unit: Dictionary = state.lineup_slots[i]
		slots.append("×" if i >= state.slots() else (_item(unit) if unit else "—"))
	print("  队列：%s" % " | ".join(slots))
