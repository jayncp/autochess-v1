class_name RunBot
extends RefCounted
## 自动运营的机器人：按一套简单的打法替一个 RunState 花钱。纯逻辑，只调 RunState（和 AdventureRun、VersusRun）的操作。
## 备战那一半只碰 RunState，冒险、多人共用，一步一步做：begin 从头开始，next 做下一个操作（按那一刻的状态现想，做到哪一段、看到哪一格记在
## 自己身上），没有可做的了返回假；冒险一口气做完（build），多人由 VersusRun 按间隔一步一步调。先后见 Stage。
## 冒险模式的一整个回合是 play_round（just run-demo、just adventure-stats、测试、调试控制台的代打、构造对局都用这一个入口），
## 代打（调试）是 take_over。
## 运营的打法（SHOP 到 TIDY）：商店里的角色，已有一两张的（凑合成）或者场上还有空位的就买，能上场就直接放到第一个空卡位；
## 场上满了时，星级比场上最弱的高就买下换掉它（觉醒的按星级加 2 算）；场上有没带装备的角色就买装备直接装上；
## 钱多就刷新（每回合最多 2 次）；偶数回合钱够就升级；手牌里的角色能上场的上场，多出来的单张卖掉（只留凑合成的），
## 手牌里的装备装到没带装备的角色身上。
## 存钱（reserve 大于 0）：买来上场补空位的角色照买，别的花销（凑合成、装备、刷新、升级）花完都要留下 reserve。
## 冒险模式（play）：天赋一来就选、选第一张、不删；手里的卡包、快速升级拿到就用，
## 对着目标用的效果牌也拿到就用：打标签的（蛋白粉、技能书、防御力场、见机行事、全知之眼）给场上战斗力最高的，
## 别的（复制器、进化、重铸、置换、呼朋引伴）给场上星级最高的，场上没有能用的就给手牌里的第一个；
## 成长装备（特殊技能是每回合开始时携带的角色战斗力永久 +N，CardDB.GROW）拿到就给场上还没带它的角色带上：先给没有特殊技能的
## （带上它会盖掉角色自己的特殊技能），一样的先给没带装备的；都带着装备时换下来的回到手牌；
## 摆出来的牌选自己已有张数最多的那张（一样多选前面的）；事件用最简单的选法：选摆出来的第一个，
## 选项从前往后第一个能办的就办（目标取第一个能用的，熔炼这种两张的再取和它配的第一张），一个都办不了就放弃或停下；
## 再运营（build）；选对手按 pick_mode：weak 一直选弱的，
## strong 打得过（开战前先算一遍）就选强的。不重来：平了、输了都是"继续"。
## 多人：和真人走同一个入口（entry：VersusRun.act）。先把手牌里的角色上场、换下比它弱的（FIELD，拍卖拿到的），再同上运营；
## 手牌里的装备没有空着的角色能带时，换到带着最低星装备的角色身上，换下来的那件卖掉；
## 拍卖（pick_bid）：用得上的牌（useful）里先抢自己最想要的一张（能凑合成的优先，别的由种子定），出到它的卡价为止，超过了再换下一张。

## 刷新时手里至少要有这么多金币
const REFRESH_GOLD := 8
const MAX_REFRESHES := 2
## 升级之后至少留这么多金币
const KEEP_AFTER_LEVEL := 2
const WEAK := "weak"
const STRONG := "strong"
## 备战做到哪一段，按先后：FIELD 手牌里的好角色先上场（多人才有）、RESOLVE 待选的都选完、ITEMS 用掉效果牌（摆出来的接着选）、
## SHOP 一格一格看商店、REFRESH 刷新（刷了回到 SHOP）、LEVEL 升级、TIDY 收拾手牌、LAST 再把待选的选完、DONE 做完了
enum Stage { FIELD, RESOLVE, ITEMS, SHOP, REFRESH, LEVEL, TIDY, LAST, DONE }

var state: RunState
## 每做一个操作调用一次：on_step.call(说明, RunState.Outcome)（演示用来打印；可以不给）
var on_step := Callable()
## play_round 开战之前调一次：on_fight.call(AdventureRun)（演示打印阵容、统计记下选了哪个；可以不给）
var on_fight := Callable()
## 操作走哪个入口：entry.call(操作名, 参数) -> Outcome；不给是直接调 state 的
var entry := Callable()
## 存钱：除了补空位的角色，花完至少留这么多金币；0 是不存
var reserve := 0
## 选对手的打法：WEAK、STRONG
var pick_mode := WEAK

var _stage := Stage.DONE
## 这一段看到第几张手牌、第几格商店
var _at := 0
var _rolls := 0
## 多人的打法（begin 的 field）
var _versus := false
## 刚换下来、下一步要卖掉的装备；没有是 ""
var _spare := ""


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
	build()
	var foe := pick_foe(run)
	_do("选%s对手" % ("强的" if foe == 1 else "弱的"), run.pick_opponent(foe))


## 备战一口气做完（冒险）
func build() -> void:
	begin()
	while next():
		pass


## 从头开始备战；field 为真是多人的打法：先把手牌里的好角色换上场，装备能换下更低星的
func begin(field := false) -> void:
	_rolls = 0
	_versus = field
	_spare = ""
	_enter(Stage.FIELD if field else Stage.RESOLVE)


## 做下一个操作；没有可做的了返回假
func next() -> bool:
	while _stage != Stage.DONE:
		if _step():
			return true
	return false


## 手牌从后往前看，商店、效果牌从前往后看
func _enter(stage: Stage) -> void:
	_stage = stage
	_at = state.hand.size() - 1 if stage in [Stage.FIELD, Stage.TIDY] else 0


## 看一处：做了一个操作返回真；没有要做的就挪到下一处、下一段，返回假
func _step() -> bool:
	match _stage:
		Stage.FIELD, Stage.TIDY:
			if _spare:
				return _sell_spare()
			if _at < 0:
				_enter(Stage.RESOLVE if _stage == Stage.FIELD else Stage.LAST)
				return false
			_at -= 1
			if _at + 1 >= state.hand.size():  # 上一步凑齐三张合成了，手牌少了
				return false
			return _field_card(_at + 1) if _stage == Stage.FIELD else _tidy_card(_at + 1)
		Stage.RESOLVE, Stage.LAST:
			if state.waiting():
				return _resolve_one()
			_enter(Stage.ITEMS if _stage == Stage.RESOLVE else Stage.DONE)
		Stage.ITEMS:
			if state.waiting():
				return _resolve_one()
			if _at >= state.hand.size():
				_enter(Stage.SHOP)
			elif _use_item(_at):
				return true
			else:
				_at += 1
		Stage.SHOP:
			if _at < state.shop.size():
				_at += 1
				return _shop_slot(_at - 1)
			_enter(Stage.REFRESH)
		Stage.REFRESH:
			if _rolls < MAX_REFRESHES and state.gold >= maxi(REFRESH_GOLD, reserve + state.refresh_cost()) and state.can_refresh() == "":
				_do("刷新", _op("refresh"))
				_rolls += 1
				_enter(Stage.SHOP)
				return true
			_enter(Stage.LEVEL)
		Stage.LEVEL:
			var worth: bool = state.turn % 2 == 0 and state.can_buy_level() == "" and state.gold - state.level_cost() >= maxi(KEEP_AFTER_LEVEL, reserve)
			if worth:
				_do("升级", _op("buy_level"))
			_enter(Stage.TIDY)
			return worth
	return false


## 手牌第 i 张是角色：有空位就上场，场上满了就换下比它弱的里面最弱的。不先做的话，商店的牌占了空位，_tidy_card 会把拍卖拿到的好牌
## 当多余的单张卖掉
func _field_card(i: int) -> bool:
	var id: String = state.hand[i].card
	if not CardDB.has(id) or CardDB.card(id).type != "character":
		return false
	var empty := state.first_empty_slot()
	if empty >= 0:
		return _do("上场 %s" % CardDB.card_name(id), _op("drop", [[RunState.HAND, i], [RunState.LINEUP, empty]]))
	var weakest := weakest_unit()
	if _power(id) <= _power(state.lineup_slots[weakest].card):
		return false
	return _do("%s 换下 %s" % [CardDB.card_name(id), CardDB.card_name(state.lineup_slots[weakest].card)],
		_op("drop", [[RunState.HAND, i], [RunState.LINEUP, weakest]]))


## 拍卖里出哪张：cards 是摆出来的牌（{card, price: 现在再出要多少, open: 还能不能出}）。用得上、价不超过卡价、付得起的里面最想要的：
## 能凑合成的角色优先，别的按 taste（由种子定，每个人机不一样）排，同一种牌有几张时取便宜的；返回 [第几张, 价]，不出是 []
func pick_bid(cards: Array, taste := 0) -> Array:
	var best := []
	var top := []
	for i in cards.size():
		var c: Dictionary = cards[i]
		if c.open and c.price <= CardDB.card(c.card).star and (c.price == 0 or c.price <= state.gold) and useful(c.card):
			var merges: bool = CardDB.card(c.card).type != "equipment" and state.owned(c.card) in [1, 2]
			var want := [int(merges), hash([taste, c.card]), -c.price]
			if best.is_empty() or want > top:
				best = [i, c.price]
				top = want
	return best


## 阵容里用得上这张牌：角色是场上有空位、已有一两张（凑合成）、或者比场上最弱的强；装备是有角色没带装备，
## 或者比场上带着的最低星的那件高（只有多人的拍卖问它）
func useful(id: String) -> bool:
	if CardDB.card(id).type == "equipment":
		return bare_unit() >= 0 or worse_equipped(id) >= 0
	var weakest := weakest_unit()
	return state.first_empty_slot() >= 0 or state.owned(id) in [1, 2] or weakest >= 0 and _power(id) > _power(state.lineup_slots[weakest].card)


## 手牌第 i 张是能用的卡包、快速升级、对着目标用的就用掉（清仓不用）
func _use_item(i: int) -> bool:
	var id: String = state.hand[i].card
	if not ItemDB.has(id) or state.can_use(i) != "":
		return false
	if ItemDB.item(id).kind == "target":
		var at := pick_target(i)
		return _do("用 %s 对 %s" % [ItemDB.item_name(id), CardDB.card_name(state.item_at(at).card)], _op("use", [i, at]))
	return _do("用 %s" % ItemDB.item_name(id), _op("use", [i]))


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


## 待选的选一样：天赋先选（第一个位置的），再选待选的牌（最上面的先选，选自己已有张数最多的那张），再处理事件（handle_event）
func _resolve_one() -> bool:
	var talent := state.talent_offer()
	if talent:
		return _do("选天赋 %s" % TalentDB.desc(talent.slots[0][0]), _op("choose_talent", [0]))
	if state.card_offer().is_empty():
		return handle_event()
	var cards: Array = state.card_offer().cards
	var best := 0
	for k in cards.size():
		if state.owned(cards[k]) > state.owned(cards[best]):
			best = k
	return _do("选 %s" % CardDB.card_name(cards[best]), _op("choose_card", [best]))


## 处理事件的一步：还没选就选第一个；选了就办第一个能办的选项，一个都办不了就放弃或停下
func handle_event() -> bool:
	var head := state.event_offer()
	if head.event == "":
		return _do("选事件 %s" % EventDB.event_name(head.offer[0]), _op("choose_event", [0]))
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
		return _do("办事件 %s%s%s" % [EventDB.event_name(head.event), "：" + name if name else "", on], _op("event_step", [option, targets]))
	return _do("%s事件 %s" % ["停下" if head.steps > 0 else "放弃", EventDB.event_name(head.event)], _op("skip_event"))


## 选哪个对手：WEAK 是 0；STRONG 是打得过强的就 1，否则 0；精英的回合只有一个，是 0
func pick_foe(run: AdventureRun) -> int:
	if run.foes.size() > 1 and pick_mode == STRONG and BattleSim.simulate(state.lineup(), run.foe_lineup(1)).winner == 1:
		return 1
	return 0


## 商店第 slot 格想要就买下（能上场的直接上场，装备直接装上）
func _shop_slot(slot: int) -> bool:
	var id: String = state.shop[slot]
	if id == "" or state.can_buy(slot) != "":
		return false
	var spare := state.gold - state.buy_cost(id) >= reserve
	var from := [RunState.SHOP, slot]
	if CardDB.card(id).type == "equipment":
		var host := bare_unit()
		return host >= 0 and spare and _do("买 %s" % CardDB.card_name(id), _op("drop", [from, [RunState.LINEUP, host]]))
	var empty := state.first_empty_slot()
	var weakest := weakest_unit()
	if empty >= 0 or state.owned(id) in [1, 2] and spare:
		return _do("买 %s" % CardDB.card_name(id), _op("drop", [from, [RunState.LINEUP, empty] if empty >= 0 else [RunState.HAND, state.hand.size()]]))
	if spare and weakest >= 0 and CardDB.card(id).star > _power(state.lineup_slots[weakest].card):
		return _do("买 %s 换下 %s" % [CardDB.card_name(id), CardDB.card_name(state.lineup_slots[weakest].card)], _op("drop", [from, [RunState.LINEUP, weakest]]))
	return false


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


## 带着最低星装备的角色（一样的取前面的），那件比装备 id 低星才算；没有是 -1
func worse_equipped(id: String) -> int:
	var found := -1
	var lowest: int = CardDB.card(id).star
	for i in state.slots():
		var worn := RunState.equip_id(state.lineup_slots[i])
		if worn and CardDB.card(worn).star < lowest:
			found = i
			lowest = CardDB.card(worn).star
	return found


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


## 手牌第 i 张：角色能上场的上场，多出来的单张卖掉（只留凑合成的）；装备装到没带装备的角色身上（成长装备见 grow_host）；
## 多人里没有空着的角色时换下更低星的那件（worse_equipped），下一步卖掉它。每换一次场上的星级只升不降，不会来回换
func _tidy_card(i: int) -> bool:
	var item: Dictionary = state.hand[i]
	if not CardDB.has(item.get("card", "")):
		return false
	if CardDB.card(item.card).type == "equipment":
		var host := grow_host() if _grows(item.card) else bare_unit()
		if host < 0 and _versus and not _grows(item.card):
			host = worse_equipped(item.card)
			if host >= 0:
				_spare = RunState.equip_id(state.lineup_slots[host])
		return host >= 0 and _do("装上 %s" % CardDB.card_name(item.card), _op("drop", [[RunState.HAND, i], [RunState.LINEUP, host]]))
	if state.first_empty_slot() >= 0:
		return _do("上场 %s" % CardDB.card_name(item.card), _op("drop", [[RunState.HAND, i], [RunState.LINEUP, state.first_empty_slot()]]))
	return state.owned(item.card) == 1 and _do("卖 %s" % CardDB.card_name(item.card), _op("sell", [[RunState.HAND, i]]))


## 卖掉刚换下来的那件装备（在手牌里）
func _sell_spare() -> bool:
	var id := _spare
	_spare = ""
	var i := state.hand.rfind_custom(func(item): return item.get("card", "") == id)
	return i >= 0 and _do("卖 %s" % CardDB.card_name(id), _op("sell", [[RunState.HAND, i]]))


## 告诉 on_step，返回做成了没有
func _do(label: String, out: RunState.Outcome) -> bool:
	if on_step.is_valid():
		on_step.call(label, out)
	return out.ok()


## 做一个操作：给了 entry 走它（多人），没给直接调 state 的
func _op(op: String, args := []) -> RunState.Outcome:
	return entry.call(op, args) if entry.is_valid() else state.callv(op, args)
