extends RunBot
## 打法和 RunBot 一模一样，只是时间按真人的账（BotClock）走：每一步等真人要的秒数，到冻结还没做完的就没做。
## 竞技场（arena.gd）用它量"同样的打法慢下来会弱多少"，也是验证时间的账的样板。不是新策略，不进游戏

var clock: BotClock


func _init(run: VersusRun, seat: int, slow := 1.0) -> void:
	super(run.seats[seat].state)
	clock = BotClock.new(run, seat, slow)


func begin(field := false) -> void:
	super(field)
	clock.charge("start")
	if state.talent_offer():
		clock.charge("read_talents")


func next() -> bool:
	return clock.has_time() and super()


func pause(rng: RandomNumberGenerator) -> float:
	return clock.pause(rng)


func _op(op: String, args := []) -> RunState.Outcome:
	var out := super(op, args)
	if out.ok():
		clock.charge(op)
	return out
