class_name RunBot
extends RefCounted
## 自动运营的机器人：按一套简单的打法替一个 RunState 花钱。纯逻辑，只调 RunState（和 AdventureRun）的操作。
## 冒险模式的一整个回合是 play_round（just run-demo、just adventure-stats、测试、调试控制台的代打、构造对局都用这一个入口），
## 代打（调试，docs/plans/debug-tools.md 第 4 节）是 take_over。
## 打法（act，进入回合之后调用）：商店里的角色，已有一两张的（凑合成）或者场上还有空位的就买，能上场就直接放到第一个空卡位；
## 场上满了时，星级比场上最弱的高就买下换掉它（觉醒的按星级加 2 算）；场上有没带装备的角色就买装备直接装上；
## 钱多就刷新（每回合最多 2 次）；偶数回合钱够就升级；手牌里的角色能上场的上场，多出来的单张卖掉（只留凑合成的），
## 手牌里的装备装到没带装备的角色身上。
## 存钱（reserve 大于 0）：买来上场补空位的角色照买，别的花销（凑合成、装备、刷新、升级）花完都要留下 reserve。
## 冒险模式（play，docs/plans/adventure-logic.md 3.10）：天赋一来就选、选第一张、不删；手里的卡包、快速升级拿到就用（清仓不用），
## 对着目标用的效果牌（docs/plans/target-items.md）也拿到就用：打标签的（蛋白粉、技能书、防御力场、见机行事、全知之眼）给场上战斗力最高的，
## 别的（复制器、进化、重铸、置换、呼朋引伴）给场上星级最高的，场上没有能用的就给手牌里的第一个；
## 成长装备（特殊技能是每回合开始时携带的角色战斗力永久 +N，CardDB.GROW）拿到就给场上还没带它的角色带上：先给没有特殊技能的
## （带上它会盖掉角色自己的特殊技能），一样的先给没带装备的；都带着装备时换下来的回到手牌；
## 摆出来的牌选自己已有张数最多的那张（一样多选前面的）；事件（docs/plans/events.md）用最简单的选法：选摆出来的第一个，
## 选项从前往后第一个能办的就办（目标取第一个能用的，熔炼这种两张的再取和它配的第一张），一个都办不了就放弃或停下；
## 再运营；选对手按 pick_mode：weak 一直选弱的，
## strong 打得过（开战前先算一遍）就选强的。不重来：平了、输了都是"继续"。

## 刷新时手里至少要有这么多金币
const REFRESH_GOLD := 8
const MAX_REFRESHES := 2
## 升级之后至少留这么多金币
const KEEP_AFTER_LEVEL := 2
const WEAK := "weak"
const STRONG := "strong"

var state: RunState
## 每做一个操作调用一次：on_step.call(说明, RunState.Outcome)（演示用来打印；可以不给）
var on_step := Callable()
## play_round 开战之前调一次：on_fight.call(AdventureRun)（演示打印阵容、统计记下选了哪个；可以不给）
var on_fight := Callable()
## 存钱：除了补空位的角色，花完至少留这么多金币；0 是不存
var reserve := 0
## 选对手的打法：WEAK、STRONG
var pick_mode := WEAK


func _init(run_state: RunState, step := Callable()) -> void:
	state = run_state
	on_step = step


## 冒险模式的一整个回合（进入回合之后）：play（选天赋、开卡包、运营、选对手），开战，结算（平了、输了也是"继续"，不重来），
## 结算之后是下一个回合的开始（或者这一局结束了）。返回结算的 Outcome；开不了战时是开战的那个（没做成）
func play_round(run: AdventureRun) -> RunState.Outcome:
	play(run)
	if on_fight.is_valid():
		on_fight.call(run)
	var fought := run.battle()
	_do("开战", fought)
	if not fought.ok():
		return fought
	var settled := run.settle()
	_do("结算", settled)
	return settled


## 代打（调试控制台、构造对局）：先记一笔代打的标记（AdventureRun.debug_bot），再一个回合一个回合打（play_round），
## 停在第 turn 回合刚开始；这一局中途结束了就停。返回最后一步的 Outcome（没做成时是没做成的那一步）
func take_over(run: AdventureRun, turn: int) -> RunState.Outcome:
	var out := run.debug_bot(turn)
	while out.ok() and run.end == "" and run.player.turn < turn:
		out = play_round(run)
	return out


## 冒险模式的一个回合的备战那一半（进入回合之后、开战之前）：选天赋、开卡包、运营、选对手
func play(run: AdventureRun) -> void:
	state = run.player
	resolve()
	open_items()
	act()
	resolve()
	var foe := pick_foe(run)
	_do("选%s对手" % ("强的" if foe == 1 else "弱的"), run.pick_opponent(foe))


## 手牌里的卡包、快速升级、对着目标用的都用掉（清仓不用），摆出来的接着选
func open_items() -> void:
	var i := 0
	while i < state.hand.size():
		var id: String = state.hand[i].card
		if not ItemDB.has(id) or ItemDB.item(id).kind == "clearance" or state.can_use(i) != "":
			i += 1
			continue
		if ItemDB.item(id).kind == "target":
			var at := pick_target(i)
			_do("用 %s 对 %s" % [ItemDB.item_name(id), CardDB.card_name(state.item_at(at).card)], state.use(i, at))
		else:
			_do("用 %s" % ItemDB.item_name(id), state.use(i))
		resolve()


## 手牌第 i 张对着目标用的效果牌给谁：打标签的给场上战斗力最高的，别的给场上星级最高的（一样的取前面的）；场上没有能用的给第一个能用的
func pick_target(i: int) -> Array:
	var targets := state.targets(i)
	var field := targets.filter(func(at): return at[0] == RunState.LINEUP)
	if field.is_empty():
		return targets[0]
	var tagging: bool = ItemDB.item(state.hand[i].card).do in ["tags", "random_timing"]
	var best: Array = field[0]
	for at in field:
		if _score(at, tagging) > _score(best, tagging):
			best = at
	return best


## 一个目标有多好：打标签的看战斗力（场上的现算，带着标签），别的看星级（觉醒的加 2）
func _score(at: Array, tagging: bool) -> int:
	var unit := state.item_at(at.slice(0, 2))
	if not tagging:
		return _power(state.item_at(at).card)
	var tags := state.tags_at(at.slice(0, 2))
	return CardDB.combine(unit.card, RunState.equip_id(unit), tags.card, tags.equip).strength


## 待选的都选完：天赋先选（第一个位置的），再选待选的牌（最上面的先选，选自己已有张数最多的那张），再处理事件（handle_event）
func resolve() -> void:
	while state.waiting():
		var talent := state.talent_offer()
		if talent:
			_do("选天赋 %s" % TalentDB.desc(talent.slots[0][0]), state.choose_talent(0))
			continue
		if state.card_offer().is_empty():
			handle_event()
			continue
		var cards: Array = state.card_offer().cards
		var best := 0
		for k in cards.size():
			if state.owned(cards[k]) > state.owned(cards[best]):
				best = k
		_do("选 %s" % CardDB.card_name(cards[best]), state.choose_card(best))


## 处理事件的一步：还没选就选第一个；选了就办第一个能办的选项，一个都办不了就放弃或停下
func handle_event() -> void:
	var head := state.event_offer()
	if head.event == "":
		_do("选事件 %s" % EventDB.event_name(head.offer[0]), state.choose_event(0))
		return
	var options := state.event_options()
	for option in options.size():
		if state.can_event_option(option) != "":
			continue
		var targets := []
		if options[option].has("act"):
			targets.append(state.event_targets(option)[0])
			if state.event_def().get("pair", false):
				targets.append(state.event_targets(option, targets)[0])
		var on := " 对 %s" % ", ".join(targets.map(func(at): return CardDB.card_name(state.item_at(at).card))) if targets else ""
		var name: String = TranslationServer.translate("event_option.%s.%s" % [head.event, options[option].id]) if state.event_def().has("options") else ""
		_do("办事件 %s%s%s" % [EventDB.event_name(head.event), "：" + name if name else "", on], state.event_step(option, targets))
		return
	_do("%s事件 %s" % ["停下" if head.steps > 0 else "放弃", EventDB.event_name(head.event)], state.skip_event())


## 选哪个对手：WEAK 是 0；STRONG 是打得过强的就 1，否则 0；精英的回合只有一个，是 0
func pick_foe(run: AdventureRun) -> int:
	if run.foes.size() > 1 and pick_mode == STRONG and BattleSim.simulate(state.lineup(), run.foe_lineup(1)).winner == 1:
		return 1
	return 0


## 这一回合的运营（进入回合由调用的地方做）
func act() -> void:
	shop_pass()
	var rolls := 0
	while rolls < MAX_REFRESHES and state.gold >= maxi(REFRESH_GOLD, reserve + state.refresh_cost()) and state.can_refresh() == "":
		_do("刷新", state.refresh())
		shop_pass()
		rolls += 1
	if state.turn % 2 == 0 and state.can_buy_level() == "" and state.gold - state.level_cost() >= maxi(KEEP_AFTER_LEVEL, reserve):
		_do("升级", state.buy_level())
	tidy()


## 看一遍商店，想要的买下（能上场的直接上场，装备直接装上）
func shop_pass() -> void:
	for slot in state.shop.size():
		var id: String = state.shop[slot]
		if id == "" or state.can_buy(slot) != "":
			continue
		var spare := state.gold - state.buy_cost(id) >= reserve
		if CardDB.card(id).type == "character":
			var empty := state.first_empty_slot()
			var weakest := weakest_unit()
			if empty >= 0 or state.owned(id) in [1, 2] and spare:
				var to := [RunState.LINEUP, empty] if empty >= 0 else [RunState.HAND, state.hand.size()]
				_do("买 %s" % CardDB.card_name(id), state.drop([RunState.SHOP, slot], to))
			elif spare and weakest >= 0 and CardDB.card(id).star > _power(state.lineup_slots[weakest].card):
				_do("买 %s 换下 %s" % [CardDB.card_name(id), CardDB.card_name(state.lineup_slots[weakest].card)],
					state.drop([RunState.SHOP, slot], [RunState.LINEUP, weakest]))
		else:
			var host := bare_unit()
			if host >= 0 and spare:
				_do("买 %s" % CardDB.card_name(id), state.drop([RunState.SHOP, slot], [RunState.LINEUP, host]))


## 场上最弱的角色（_power 最小的，一样弱取前面的），场上没有角色是 -1
func weakest_unit() -> int:
	var found := -1
	for i in state.slots():
		var unit: Dictionary = state.lineup_slots[i]
		if unit and (found < 0 or _power(unit.card) < _power(state.lineup_slots[found].card)):
			found = i
	return found


## 一个角色有多强：星级，觉醒的加 2
static func _power(id: String) -> int:
	return CardDB.card(id).star + (2 if CardDB.is_awakened(id) else 0)


## 场上第一个没带装备的角色，没有是 -1
func bare_unit() -> int:
	for i in state.slots():
		var unit: Dictionary = state.lineup_slots[i]
		if unit and unit.equip.is_empty():
			return i
	return -1


## 成长装备给谁：场上还没带着成长的角色里，没有特殊技能的（按角色和现在的装备合并之后算）优先，一样的没带装备的优先，
## 再一样的取前面的；没有是 -1
func grow_host() -> int:
	var found := -1
	var best := -1
	for i in state.slots():
		var unit: Dictionary = state.lineup_slots[i]
		if unit.is_empty():
			continue
		var specials: Dictionary = CardDB.combine(unit.card, RunState.equip_id(unit)).special_skills
		if specials.has(CardDB.GROW):
			continue
		var score := (2 if specials.is_empty() else 0) + (1 if unit.equip.is_empty() else 0)
		if score > best:
			found = i
			best = score
	return found


## 这张牌自己的特殊技能里有成长（CardDB.GROW）
static func _grows(id: String) -> bool:
	var specials = CardDB.card(id).get("special_skills")
	return specials is Dictionary and specials.has(CardDB.GROW)


## 手牌里的角色能上场的上场，多出来的单张卖掉（只留凑合成的）；装备装到没带装备的角色身上（成长装备见 grow_host）
func tidy() -> void:
	for i in range(state.hand.size() - 1, -1, -1):
		var item: Dictionary = state.hand[i]
		if not CardDB.has(item.get("card", "")):
			continue
		if CardDB.card(item.card).type == "equipment":
			var host := grow_host() if _grows(item.card) else bare_unit()
			if host >= 0:
				_do("装上 %s" % CardDB.card_name(item.card), state.drop([RunState.HAND, i], [RunState.LINEUP, host]))
			continue
		if state.first_empty_slot() >= 0:
			_do("上场 %s" % CardDB.card_name(item.card), state.drop([RunState.HAND, i], [RunState.LINEUP, state.first_empty_slot()]))
		elif state.owned(item.card) == 1:
			_do("卖 %s" % CardDB.card_name(item.card), state.sell([RunState.HAND, i]))


func _do(label: String, out: RunState.Outcome) -> void:
	if on_step.is_valid():
		on_step.call(label, out)
