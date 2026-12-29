class_name SoundRules
## 什么事放什么音效（docs/design/ui.md 第 7 节），都是不依赖节点的函数：备战的操作（run）、战斗的事件（按演出的详细程度筛）。
## 什么时候放、对着画面的哪一下由放的地方定（build.gd、battle_manager.gd），播放在 Audio。

## 5× 时战斗里只放这几个；20× 只放结束的胜负（不经过 plays）
const FAST := ["clash", "assist", "lethal", "death", "shelter_break"]
## 对撞时跟着交战再放一个，越靠前越要紧
const CLASH_ORDER := ["lethal", "shelter_break", "sturdy"]
## 多一次：每一下比前一下升几个半音，最多升多少
const AGAIN_STEP := 2
const AGAIN_MAX := 12
## 多人备战的倒计时最后几秒每秒一下，音高不变；最后一下升几个半音、加多少 dB
const COUNTDOWN := "countdown"
const COUNTDOWN_LAST_PITCH := 5
const COUNTDOWN_LAST_GAIN := 2.0


# ---------- 备战 ----------

## 一个做成了的操作（Outcome 的 events）放哪几个。三张合成、打开卡包跟着各自的动画放（MergeFx、PackFx），不在这里
static func run(events: Array) -> Array[String]:
	var ids: Array[String] = []
	if events.is_empty():
		return ids
	var first: Dictionary = events[0]
	if events.any(func(e): return e.type in ["result", "rematch"]):
		if events.any(func(e): return e.type in ["fortune", "gold", "income", "interest"] and e.gold > 0):
			ids.append("coin_sell")
	else:
		match first.type:
			"buy":
				ids.append("coin_buy")
			"sell":
				ids.append("coin_sell")
			"refresh":
				ids.append("refresh")
			"move", "equip", "unequip":
				ids.append("drop")
			"use":
				if ItemDB.item(first.card).kind != "pack":
					ids.append("drop")
			"choose":
				if first.has("card"):
					ids.append("drop")
	if events.any(func(e): return e.type == "level_up"):
		ids.append("upgrade")
	return ids


## 倒计时还剩 second 秒的那一下：[id, 升降几个半音, 增减多少 dB]
static func countdown(second: int) -> Array:
	return [COUNTDOWN, COUNTDOWN_LAST_PITCH, COUNTDOWN_LAST_GAIN] if second == 1 else [COUNTDOWN, 0, 0.0]


# ---------- 战斗 ----------

## detail 是演出的详细程度（battle_manager 的 _detail：2 是 2× 以下，1 是 5×，0 是 20×）
static func plays(id: String, detail: int) -> bool:
	return detail == 2 or detail == 1 and id in FAST


## 一拍的音效：[id, 升降几个半音]。湮灭没有自己的，用腐蚀降 3 个半音；again 是多一次的第几下（0 是本来的那一下）
static func beat(skill: String, again := 0) -> Array:
	var pitch := mini(again * AGAIN_STEP, AGAIN_MAX)
	return ["corrode", pitch - 3] if skill == "annihilate" else [skill, pitch]


## 一下伤害的结果：庇护挡下（含挡下致命）、致命击杀、坚固挡下（含免疫致命挡掉致命）；都不是是 ""
static func hit(f: Dictionary) -> String:
	if f.shelter:
		return "shelter_break"
	if f.get("killed", false):
		return "lethal"
	return "sturdy" if f.sturdy > 0 or f.get("immune", false) else ""


## 对撞的那一下：交战，加上双方的结果里最要紧的一个，最多两个
static func clash(effects: Array) -> Array[String]:
	var ids: Array[String] = ["clash"]
	var hits := effects.map(hit)
	for id in CLASH_ORDER:
		if id in hits:
			ids.append(id)
			break
	return ids


## 结束：[id, 增减多少 dB]。我方是第 2 方；平局用失败的，小 3 dB
static func result(winner: int) -> Array:
	return ["victory", 0.0] if winner == 2 else ["defeat", -3.0 if winner == 3 else 0.0]
