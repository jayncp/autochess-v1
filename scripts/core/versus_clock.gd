class_name VersusClock
## 多人战斗阶段的时钟（docs/plans/multiplayer.md 2.5）：阶段的第几秒 ↔ 回放演到第几秒（1 倍速的秒数）。都是纯函数。
## 数先写成常量，以后从数据里读。

## 从阶段的第几秒起用几倍速
const SPEEDS := [[0.0, 1.0], [30.0, 2.0], [60.0, 5.0]]
## 封顶：到这一秒还没演完的直接显示结果
const CAP := 90.0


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
