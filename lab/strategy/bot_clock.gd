class_name BotClock
extends RefCounted
## 人机一个回合备战的时间的账：每做一步、每看一个别人都记下要花的秒数，做下一步之前把它等掉（pause → VersusRun 的 bot_at）。
## 一个人机一个回合一份。看别人的阵容和数据只能走 look：拿到的就是真人看得到的公开信息（VersusView.public_info），看一次算一次的时间。
## 不要钱的只有一直摆在屏幕上的：自己的状态、每个人的生命和先后、这一回合的对手是谁。
##
## COST 的来由（docs/plans/bot-heuristic-notes.md 第 2 节）：记录里没有每一步的时刻，只有次数。按真人平均每回合的各种操作乘起来约 1.8 秒一步，
## 最忙的回合 29 步要 50 秒出头，正好占满当时第 16–20 回合能用的 55 秒，所以这是熟练的真人的手速，再快就不像人了。备战加长之后秒数不跟着变：
## 多出来的时间空着，步数照真人的量。

## 一步平均几秒：动手加上做之前看一眼、想一下；refresh、discard_talent 含看新摆出来的牌。没列的按 OTHER
const COST := {
	"start": 3.0,  # 进备战：看商店、看这回合打谁
	"read_talents": 6.0,  # 有天赋要选：读三条
	"look": 4.0,  # 点开一个人：看阵容、装备、等级、金币、天赋
	"refresh": 2.4,
	"drop": 1.5,
	"insert": 1.5,
	"buy": 1.2,
	"sell": 1.2,
	"buy_level": 1.0,
	"choose_card": 2.5,
	"choose_talent": 1.5,
	"discard_talent": 3.0,
	"ready": 0.0,
}
const OTHER := 1.2
## 每一步的长短不一样：乘这之间的一个随机数
const SPREAD := [0.6, 1.4]
## 离冻结不到这么多秒就不再开始新的一步
const MARGIN := 1.5

## 手速：每一步的秒数乘它，大的慢
var slow := 1.0
## 这一回合看过的座位，按先后（一个人看两次算两次）
var looked := []
## 因为时间不够停下来了（不是做完了）
var cut := false

var _run: WeakRef
var _seat: int
var _due := 0.0


func _init(run: VersusRun, seat: int, slow_ := 1.0) -> void:
	_run = weakref(run)
	_seat = seat
	slow = slow_


static func cost(op: String) -> float:
	return COST.get(op, OTHER)


## 记一笔
func charge(op: String) -> void:
	_due += cost(op)


## 把记着的换成要等的秒数，清掉
func pause(rng: RandomNumberGenerator) -> float:
	var wait := _due * slow * rng.randf_range(SPREAD[0], SPREAD[1])
	_due = 0.0
	return wait


## 离冻结还有几秒
func left() -> float:
	var run: VersusRun = _run.get_ref()
	return run.deadline - float(run.rules.freeze) - run.time


## 还来得及再做一步；来不及就记下 cut
func has_time() -> bool:
	cut = cut or left() < MARGIN * slow
	return not cut


## 这回合打谁（镜像也算他），一直摆在屏幕上，不花时间；没有是 -1
func glance_foe() -> int:
	var run: VersusRun = _run.get_ref()
	var pairing: Dictionary = run.history[-1]
	for pair in pairing.pairs + ([pairing.mirror] if pairing.mirror else []):
		if _seat == pair[0]:
			return pair[1]
		if _seat == pair[1] and pair in pairing.pairs:
			return pair[0]
	return -1


## 还活着的别人的生命：[[座位, 生命]…]，一直摆在屏幕上，不花时间
func lives() -> Array:
	var run: VersusRun = _run.get_ref()
	return run.alive().filter(func(s): return s.index != _seat).map(func(s): return [s.index, s.life])


func life_of(seat: int) -> int:
	return (_run.get_ref() as VersusRun).seats[seat].life


## 看一个别人：{life, level, gold, hand, streak, talents, lineup}，记一次的时间
func look(seat: int) -> Dictionary:
	assert(seat != _seat)
	var run: VersusRun = _run.get_ref()
	charge("look")
	looked.append(seat)
	return VersusView.public_info(run, run.seats[seat])
