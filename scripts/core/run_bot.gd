class_name RunBot
extends RefCounted
## 自动运营的机器人：按一套简单的打法替一个 RunState 花钱。纯逻辑，只调 RunState 的操作。
## 冒险（试玩）的临时对手（docs/plans/shop-build-dev.md 3.3）和 just run-demo 都用它。
## 打法（act，进入回合之后调用）：商店里的角色，已有一两张的（凑合成）或者场上还有空位的就买，能上场就直接放到第一个空卡位；
## 场上有没带装备的角色就买装备直接装上；钱多就刷新（每回合最多 2 次）；偶数回合钱够就升级；
## 手牌里的角色能上场的上场，多出来的单张卖掉（只留凑合成的）。

## 刷新时手里至少要有这么多金币
const REFRESH_GOLD := 8
const MAX_REFRESHES := 2
## 升级之后至少留这么多金币
const KEEP_AFTER_LEVEL := 2

var state: RunState
## 每做一个操作调用一次：on_step.call(说明, RunState.Outcome)（演示用来打印；可以不给）
var on_step := Callable()


func _init(run_state: RunState, step := Callable()) -> void:
	state = run_state
	on_step = step


## 这一回合的运营（进入回合由调用的地方做）
func act() -> void:
	shop_pass()
	var rolls := 0
	while rolls < MAX_REFRESHES and state.gold >= REFRESH_GOLD and state.can_refresh() == "":
		_do("刷新", state.refresh())
		shop_pass()
		rolls += 1
	if state.turn % 2 == 0 and state.can_buy_level() == "" and state.gold - state.level_cost() >= KEEP_AFTER_LEVEL:
		_do("升级", state.buy_level())
	tidy()


## 看一遍商店，想要的买下（能上场的直接上场，装备直接装上）
func shop_pass() -> void:
	for slot in state.shop.size():
		var id: String = state.shop[slot]
		if id == "" or state.can_buy(slot) != "":
			continue
		if CardDB.card(id).type == "character":
			var empty := state.first_empty_slot()
			if state.owned(id) in [1, 2] or empty >= 0:
				var to := [RunState.LINEUP, empty] if empty >= 0 else [RunState.HAND, state.hand.size()]
				_do("买 %s" % CardDB.card_name(id), state.drop([RunState.SHOP, slot], to))
		else:
			var host := bare_unit()
			if host >= 0:
				_do("买 %s" % CardDB.card_name(id), state.drop([RunState.SHOP, slot], [RunState.LINEUP, host]))


## 场上第一个没带装备的角色，没有是 -1
func bare_unit() -> int:
	for i in state.slots():
		var unit: Dictionary = state.lineup_slots[i]
		if unit and unit.equip == "":
			return i
	return -1


## 手牌里的角色能上场的上场，多出来的单张卖掉（只留凑合成的）
func tidy() -> void:
	for i in range(state.hand.size() - 1, -1, -1):
		var item: Dictionary = state.hand[i]
		if not CardDB.has(item.get("card", "")) or CardDB.card(item.card).type != "character":
			continue
		if state.first_empty_slot() >= 0:
			_do("上场 %s" % CardDB.card_name(item.card), state.drop([RunState.HAND, i], [RunState.LINEUP, state.first_empty_slot()]))
		elif state.owned(item.card) == 1:
			_do("卖 %s" % CardDB.card_name(item.card), state.sell([RunState.HAND, i]))


func _do(label: String, out: RunState.Outcome) -> void:
	if on_step.is_valid():
		on_step.call(label, out)
