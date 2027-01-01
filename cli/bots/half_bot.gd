extends RefCounted
## 只换一半的人机，竞技场（arena.gd）用来分开验证：选牌和摆阵、花钱各有没有用

const PacedBot := preload("res://cli/bots/paced_bot.gd")


## 选牌、装备、站位用新的，花钱照 RunBot：每回合最多刷 2 次，偶数回合钱够就升级
class Sense extends VersusBot:
	func _level() -> bool:
		return state.turn % 2 == 0 and state.can_buy_level() == "" and state.gold - state.level_cost() >= KEEP_AFTER_LEVEL \
			and _do("升级", _op("buy_level"))

	func _refresh() -> bool:
		if _rolls >= MAX_REFRESHES or state.gold < REFRESH_GOLD or state.can_refresh() != "":
			return false
		_rolls += 1
		return _do("刷新", _op("refresh"))



## 花钱用新的，选牌、装备、站位照 RunBot
class Spend extends PacedBot:
	var mind: VersusBot

	func _init(run: VersusRun, seat: int) -> void:
		super(run, seat)
		mind = VersusBot.new(run, seat)

	func _step() -> bool:
		if _stage == Stage.REFRESH:
			if clock.left() > VersusBot.TIDY_TIME and (_as_mind(mind._level) or _as_mind(mind._refresh)):
				_enter(Stage.SHOP)
				return true
			_enter(Stage.TIDY)
			return false
		return super()

	func _as_mind(what: Callable) -> bool:
		mind.entry = entry
		mind.clock = clock
		return what.call()
