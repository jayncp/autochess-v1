class_name BattleLength
## 一场回放 1 倍速多少秒、每个时点从第几秒开始，只按事件日志算，不演（docs/plans/multiplayer.md 3.4）：多人的房主开战那一刻一次要算四场，
## 战斗页切到另一场时也要先知道这些，照着演一遍来量在手机上会卡。
## 照着 battle_manager.gd 主流程里的等待写一遍（play_events、play_step 和它调的 play_*，按完整的演出算），秒数都用那边的 PACE。
## 那边是基准：改了它的流程，这里跟着改；tests/versus_replay_tests.gd（just versus-replay）逐场和那边的测量模式核对。

const Manager := preload("res://scenes/battle/battle_manager.gd")
const PACE := Manager.PACE

## 双方在场的 uid（按位置）、每个单位现在的基础技能（集结的光点从别的带集结的队友飞来，飞多久要看有没有）
var _alive := {1: [], 2: []}
var _base := {}


## 演到第几秒。一次次照着那边等待的先后、大小加（_wait），这样算出来的小数和真的演的时候一位不差：
## 定位正好落在某个效果开始、结束的那一刻时，两边才说得一样
var _time := 0.0
## 每个时点从第几秒开始和那时的计数（battle_manager 的 play_events 的 from）
var steps := []


## result 是 BattleSim.simulate 的结果
static func seconds(result: Dictionary) -> float:
	return walk(result)[0]


## [多少秒, 每个时点（steps）]
static func walk(result: Dictionary) -> Array:
	var walker := BattleLength.new()
	return [walker._total(result.events), walker.steps]


func _total(events: Array) -> float:
	for side in [1, 2]:
		for u in events[0]["p%d" % side]:
			_alive[side].append(u.uid)
			_base[u.uid] = u.base_skills.duplicate()
	_wait(PACE.start)
	var calm_from: int = Manager._calm_from(events)
	var may_stall := calm_from < events.size()
	var last_engage := ""
	var repeats := 0
	var no_death_engages := 0
	var engages := 0
	var pre_battle_steps := 0
	var i := 1
	while i < events.size():
		var e: Dictionary = events[i]
		var at := i
		steps.append({"time": _time, "i": i, "no_death_engages": no_death_engages, "engages": engages,
			"pre_battle_steps": pre_battle_steps, "last_engage": last_engage, "repeats": repeats})
		var step := []
		i += 1
		while i < events.size() and events[i].type in Manager.STEP_EVENTS:
			step.append(events[i])
			i += 1
		match e.type:
			"pre_battle":
				pre_battle_steps += 1
				_step(e.actors, true, step)
			"enter":
				_step(e.units, false, step)
			"engage":
				engages += 1
				if may_stall:  # 别的结果不会显示僵持，不用记
					var signature := JSON.stringify([e, step])
					repeats = repeats + 1 if signature == last_engage else 1
					last_engage = signature
					if repeats >= Manager.STALEMATE_REPEATS and at >= calm_from:
						_wait(PACE.stalemate)
						break
				_step(e.actors, false, step)
				no_death_engages += 1
			"death":
				last_engage = ""
				no_death_engages = 0
				for side in [1, 2]:
					_alive[side] = _alive[side].filter(func(uid): return uid not in e.units)
				_wait(PACE.death_grey + PACE.dissolve * 0.7)
				_wait(PACE.refill * 0.6)
				_wait(PACE.refill * 0.4 + PACE.settle)
			"end":
				break
	return _time


func _wait(seconds_: float) -> void:
	_time += seconds_


## 一步（play_step）
func _step(actors: Array, pre_battle: bool, step: Array) -> void:
	_wait(PACE.step_in)
	if actors.is_empty() and pre_battle:
		_wait(PACE.idle_hold)
		_wait(PACE.step_out)
		return
	var out := not actors.is_empty()
	if out:
		_wait(PACE.act_in + PACE.act_hold)
	var woken := false
	var extra_round := false
	var assisted := false
	for e in step:
		extra_round = extra_round or e.type == "round"
		var read: float = PACE.quick_read if extra_round else PACE.read
		if woken and not e.get("woken", false):
			_wait(PACE.woken_out)
			woken = false
		match e.type:
			"round":
				_wait(PACE.round_turn)
				_wait(PACE.round_turn + PACE.round)
			"special":
				if e.skill == "wealth":
					_wait(PACE.fly_self + read)
				elif e.skill == "bless" or e.skill in CardDB.DESCRIPTIVE_SPECIALS:
					_wait(PACE.awaken + read)
				else:
					_wait(PACE.awaken)
					_wait(PACE.woken_in + PACE.act_hold)
					woken = not e.effects.is_empty()
			"beat":
				_beat(e, extra_round, read)
			"clash":
				if out:
					_wait(PACE.act_out)
					out = false
				_wait(PACE.clash_wind)
				_wait(PACE.clash_lunge)
				_wait(PACE.hit_stop)
				var lethal: bool = e.effects.any(func(f): return f.get("lethal", false))
				_wait(PACE.clash_back + PACE.clash_read + (PACE.lethal if lethal else 0.0) + _defended(e.effects))
			"assist":
				if not assisted:
					assisted = true
					_wait((step.filter(func(x): return x.type == "assist").size() - 1) * PACE.assist_gap + PACE.sword + PACE.read)
			"backlash":
				_wait(PACE.backlash)
		_apply(e)
	if woken:
		_wait(PACE.woken_out)
	_wait(PACE.step_out)


## 一拍（play_beat）：亮起 → 最晚的一下落地 → 看
func _beat(e: Dictionary, quick: bool, read: float) -> void:
	_wait(PACE.cast * (0.6 if quick else 1.0))
	var skill: String = e.skill
	var fly := _fly(skill, e.actors)
	var last := fly
	var mirrored := false
	for f in e.effects:
		var delay: float = fly + f.get("again", 0) * PACE.again
		if f.kind == "buff" and f.has("trigger") and Manager._uid_side(f.trigger) != Manager._uid_side(f.holder):
			mirrored = true
			continue
		if f.kind == "raise" or f.has("trigger"):
			delay += PACE.extra
		elif skill in ["inspire", "annihilate"]:
			var side: Array = _alive[Manager._uid_side(f.unit)]
			var origin: int = side.find(f.source) if skill == "inspire" else 0
			delay += PACE.spread * absi(side.find(f.unit) - origin)
		last = maxf(last, delay)
	if mirrored:
		last += PACE.extra
	_wait(last + read + _defended(e.effects.filter(func(f): return f.kind != "raise")))


func _fly(skill: String, casters: Array) -> float:
	match skill:
		"rage":
			return PACE.fly_self
		"rally":
			return PACE.fly if casters.any(_has_helper) else PACE.fly_self
		"inspire", "annihilate":
			return PACE.wave
		"corrode":
			return PACE.lob
	return PACE.fly


func _has_helper(caster: String) -> bool:
	return _alive[Manager._uid_side(caster)].any(func(uid): return uid != caster and _base[uid].has("rally"))


func _defended(effects: Array) -> float:
	return effects.reduce(func(longest, f): return maxf(longest, Manager._defend_time(f)), 0.0)


## 基础技能的变化（_apply_change 里和集结有关的那部分）
func _apply(e: Dictionary) -> void:
	for f in e.get("effects", []):
		match f.kind:
			"grant":
				if f.skill in CardDB.BASE_SKILLS:
					_base[f.unit][f.skill] = f.value
			"copy":
				_base[f.unit] = f.skills.duplicate()
			"clear":
				_base[f.unit] = {}
			"raise":
				_base[f.unit][f.skill] = f.value
