class_name VersusClock
## 多人战斗阶段的时钟（docs/plans/multiplayer.md 2.5）：阶段的第几秒 ↔ 回放演到第几秒（1 倍速的秒数）。都是纯函数。
## 数在 data/versus.json（speeds、cap、battle），第一次用时读（只能写成 static var，当常量用，不要改）。

## 从阶段的第几秒起用几倍速
static var SPEEDS: Array = RunConfig.load_versus().speeds
## 封顶：到这一秒还没演完的直接显示结果
static var CAP: float = RunConfig.load_versus().cap

## 每一场都演完之后，过几秒换阶段
static var RESULT: float = RunConfig.load_versus().battle.result


## 每一场都演完了（ends 是各场在阶段的第几秒演完）之后的倒数：还有几秒换阶段，不到一秒也算一秒；还有没演完的是 0
static func countdown(phase: float, ends: Array) -> int:
	var last: float = ends.max()
	return maxi(ceili(last + RESULT - phase - 0.001), 1) if phase >= last else 0


## 阶段的第 phase 秒是几倍速
static func speed_at(phase: float) -> float:
	var speed: float = SPEEDS[0][1]
	for step in SPEEDS:
		if phase >= step[0]:
			speed = step[1]
	return speed


## 阶段的第 phase 秒，回放演到第几秒；封顶之后不再往前
static func replay_at(phase: float) -> float:
	var total := 0.0
	for k in SPEEDS.size():
		var until: float = SPEEDS[k + 1][0] if k + 1 < SPEEDS.size() else CAP
		total += maxf(0.0, minf(phase, until) - SPEEDS[k][0]) * SPEEDS[k][1]
	return total


## 回放的第 replay 秒在阶段的第几秒演到（一场 L 秒的回放在 phase_at(L) 结束）；封顶之前演不到的是 CAP
static func phase_at(replay: float) -> float:
	var left := maxf(0.0, replay)
	for k in SPEEDS.size():
		var until: float = SPEEDS[k + 1][0] if k + 1 < SPEEDS.size() else CAP
		var span: float = (until - SPEEDS[k][0]) * SPEEDS[k][1]
		if left <= span:
			return SPEEDS[k][0] + left / SPEEDS[k][1]
		left -= span
	return CAP
