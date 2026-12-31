extends "res://tests/page_harness.gd"
## 多人的回放（战斗页的 options.versus）：时钟函数、整场的时长、定位。
## 对照是同一场从头看到尾（每帧 1/60 秒推钟）：定位到第几秒，场面（每张牌的数、摆位、亮着的、中间的文字、飘字、特效）和它演到那一秒时一样，
## 接着演完的最后局面、放的音效（哪个、落在第几秒）也一样；时点的开头另外和按事件日志算的数对。
## run_all 跑几场（just test）；check 是一场，tests/tools/versus_replay.gd 用它跑几百场、打印数。

const FRAME := 1.0 / 60
const EPS := 0.002


## 记下放的音效 [id, 落在阶段的第几秒, 升降]
class Probe extends "res://scenes/battle/battle_manager.gd":
	var heard := []

	func _cue(id: String, real: float, pitch: int) -> void:
		heard.append([id, _phase + real, pitch])
		super._cue(id, real, pitch)


## 假的钟
class Clock:
	var now := 0.0

	func read() -> float:
		return now


## 查过的数：定位几次、时长和结束时刻最多差多少、最长的时点（tests/tools/versus_replay.gd 打印）
var stats := {"battles": 0, "lengths": 0, "seeks": 0, "ends": 0, "boundaries": 0, "length_gap": 0.0, "end_gap": 0.0, "capped": 0, "past_30": 0, "past_60": 0, "longest_step": 0.0, "longest_step_real": 0.0}


func run_all() -> void:
	_check_clock()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_check_lengths(rng)
	for n in 3:
		await check("random-%d" % n, lineup(rng), lineup(rng), rng)
	_check_catch_up(lineup(rng, true), lineup(rng, true))
	_check_detail(lineup(rng, true), lineup(rng, true))
	_check_switch(rng)
	await _check_leftovers(lineup(rng), lineup(rng))
	print("多人的回放：%d 场，定位 %d 次，核对时长 %d 场" % [stats.battles, stats.seeks, stats.lengths])


## 随机的阵容（正式卡）；full 是 7 个都带装备
static func lineup(rng: RandomNumberGenerator, full := false) -> Array:
	var chars := CardDB.ids("character").filter(func(id): return not id.begins_with("t_"))
	var equips := CardDB.ids("equipment").filter(func(id): return not id.begins_with("t_"))
	var team := []
	for i in 7 if full else rng.randi_range(3, 7):
		team.append([CardDB.form(chars[rng.randi() % chars.size()], rng.randf() < 0.2),
			equips[rng.randi() % equips.size()] if full or rng.randf() < 0.6 else ""])
	return team


## 封顶：90 秒还没演完的（1 倍速超过 240 秒）直接显示结果。平常的阵容难得这么长，每方放 28 张
func check_capped(rng: RandomNumberGenerator) -> void:
	var before: int = stats.capped
	var team := func() -> Array: return range(4).reduce(func(all, _n): return all + lineup(rng, true), [])
	for n in 10:
		await check("capped-%d" % n, team.call(), team.call(), rng)
		if stats.capped > before:
			return
	_fail("[versus-capped] 没有一场超过 240 秒，换阵容")


## 只按事件日志算的时长（BattleLength，房主用它）和照着演一遍量出来的一样：规则用例、冒烟用例和随机的几十场；
## 左右换过来（每个客户端把自己摆在下面）也一样
func _check_lengths(rng: RandomNumberGenerator) -> void:
	Harness.add_test_cards()
	for path in [Harness.CASES_PATH, Harness.SMOKE_PATH]:
		for c in JSON.parse_string(FileAccess.get_file_as_string(path)):
			_check_length(c.id, c.p1, c.p2)
	Harness.remove_test_cards()
	for n in 40:
		_check_length("random-%d" % n, lineup(rng, n % 2 > 0), lineup(rng, n % 2 > 0))


func _check_length(label: String, p1: Array, p2: Array) -> void:
	var sim := BattleSim.simulate(p1, p2)
	var scene := open(p1, p2, VersusClock.CAP + 1, sim)
	compare_length(label, sim, scene.get_node("battle_manager"))
	var swapped := BattleLength.seconds(BattleSim.simulate(p2, p1))
	if absf(swapped - BattleLength.seconds(sim)) > 0.0005:
		_fail("[versus-length-%s] 左右换过来应一样长：%.4f、%.4f" % [label, BattleLength.seconds(sim), swapped])
	scene.free()


## manager 是刚开的战斗页面，照着演一遍量出来，一位小数都不差；每个时点从第几秒开始、那时的计数也要一样（日志相同几次只有会显示僵持的才记，不比）
func compare_length(label: String, sim: Dictionary, manager: Node) -> void:
	stats.lengths += 1
	manager._restore(1)
	manager._measure()
	var counted := BattleLength.walk(sim)
	if counted[0] != manager._clock:
		_fail("[versus-length-%s] 按事件日志算是 %.4f 秒，照着演一遍是 %.4f 秒" % [label, counted[0], manager._clock])
	for list in [counted[1], manager.measured_marks]:
		for step in list:
			step.erase("last_engage")
			step.erase("repeats")
	if counted[1] != manager.measured_marks:
		_fail("[versus-length-%s] 时点对不上：%s、%s" % [label, counted[1], manager.measured_marks])


func _check_clock() -> void:
	for pair in [[0, 0], [12.5, 12.5], [30, 30], [45, 60], [60, 90], [70, 140], [90, 240]]:
		if not is_equal_approx(VersusClock.replay_at(pair[0]), pair[1]) or not is_equal_approx(VersusClock.phase_at(pair[1]), pair[0]):
			_fail("[versus-clock] 阶段的第 %s 秒应演到第 %s 秒，实际 %s、反过来 %s" % [pair[0], pair[1], VersusClock.replay_at(pair[0]), VersusClock.phase_at(pair[1])])
	if VersusClock.replay_at(120) != 240 or VersusClock.phase_at(400) != 90 or VersusClock.phase_at(-1) != 0:
		_fail("[versus-clock] 封顶之后不再往前")
	if [0.0, 29.9, 30.0, 59.9, 60.0, 90.0].map(VersusClock.speed_at) != [1.0, 1.0, 2.0, 2.0, 5.0, 5.0]:
		_fail("[versus-clock] 倍速的边界不对")


## 开一个多人的战斗页面，钟停在第 phase 秒
func open(p1: Array, p2: Array, phase: float, sim := {}) -> Node:
	var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
	var clock := Clock.new()
	clock.now = phase
	scene.options = {"lineups": {1: p1, 2: p2}, "sim": sim, "versus": {"clock": clock.read}}
	scene.set_meta("clock", clock)
	scene.get_node("battle_manager").set_script(Probe)
	runner.root.add_child(scene)
	return scene


func _tick_to(scene: Node, phase: float) -> void:
	scene.get_meta("clock").now = phase
	scene.get_node("battle_manager")._process(0)


## 从现在推到第 phase 秒，每帧 frame 秒；演完就停，返回停在第几秒
func _run(scene: Node, phase: float, frame := FRAME) -> float:
	var manager: Node = scene.get_node("battle_manager")
	var now: float = scene.get_meta("clock").now
	while now < phase and not manager._ended:
		now = minf(phase, now + frame)
		_tick_to(scene, now)
	return now


## 一场：从头看到尾（路上在挑的时刻记下场面），再一处处定位过去比
func check(label: String, p1: Array, p2: Array, rng: RandomNumberGenerator) -> void:
	stats.battles += 1
	var sim := BattleSim.simulate(p1, p2)
	var scene := open(p1, p2, 0.0, sim)
	var manager: Probe = scene.get_node("battle_manager")
	var length: float = manager.length()
	var measure := open(p1, p2, VersusClock.CAP + 1, sim)
	compare_length(label, sim, measure.get_node("battle_manager"))
	measure.free()
	var ends := VersusClock.phase_at(length)
	stats.past_30 += int(ends > 30)
	stats.past_60 += int(ends > 60)
	var steps: Array = manager._steps
	for k in steps.size() - 1:
		stats.longest_step = maxf(stats.longest_step, steps[k + 1].time - steps[k].time)
		stats.longest_step_real = maxf(stats.longest_step_real, VersusClock.phase_at(steps[k + 1].time) - VersusClock.phase_at(steps[k].time))
	# 挑的时刻：开头、中间、随机两处、随机两个时点的开头、最后一个时点之前、倍速切换的边界（正好、前后一点）
	var points := {0.0: -1, ends / 2: -1, rng.randf() * ends: -1, rng.randf() * ends: -1}
	for k in [rng.randi() % steps.size(), rng.randi() % steps.size(), steps.size() - 1]:
		points[VersusClock.phase_at(steps[k].time)] = steps[k].i
	points[maxf(0, VersusClock.phase_at(steps[-1].time - 0.05))] = -1
	for edge in [30.0, 60.0]:
		for at in [edge - 0.05, edge, edge + 0.05]:
			points[at] = -1
	var times := points.keys().filter(func(t): return t < minf(ends, VersusClock.CAP) - 0.01)
	times.sort()
	var seen := {}
	for t in times:
		_run(scene, t)
		seen[t] = _look(manager)
	var stopped := _run(scene, VersusClock.CAP)
	if length < VersusClock.replay_at(VersusClock.CAP):
		stats.length_gap = maxf(stats.length_gap, absf(manager._clock - length))
		stats.end_gap = maxf(stats.end_gap, absf(stopped - ends))
		if absf(manager._clock - length) > EPS or stopped - ends > FRAME + EPS or stopped < ends - EPS:
			_fail("[versus-%s] 应演 %.3f 秒、在第 %.3f 秒结束，实际 %.3f、%.3f" % [label, length, ends, manager._clock, stopped])
	else:
		stats.capped += 1
	_check_replay(manager, "versus-" + label)
	var last := _look(manager)
	var heard := manager.heard
	# 定位：一半是新开的页面（切过来、重连），一半在同一个页面里跳（往后、往前）
	var order := times.duplicate()
	for k in order.size():
		var other := rng.randi() % order.size()
		var swap = order[k]
		order[k] = order[other]
		order[other] = swap
	var jumper := open(p1, p2, 0.0, sim)
	for k in order.size():
		var t: float = order[k]
		var page := jumper if k % 2 else open(p1, p2, t, sim)
		var seeker: Probe = page.get_node("battle_manager")
		if page == jumper:
			page.get_meta("clock").now = t
			seeker.heard = []
			seeker._tick(true)
		stats.seeks += 1
		var where := "versus-%s@%.2f" % [label, t]
		_compare(_look(seeker), seen[t], where)
		if points[t] > 0:
			stats.boundaries += 1
			_check_log(seeker, sim.events, points[t], where)
		if page != jumper:
			# 接着演完（每帧长短不一，不到 LATE_SOUND）
			if k % 4 == 0:
				stats.ends += 1
				_run(page, VersusClock.CAP, rng.randf_range(0.01, 0.09))
				_check_replay(seeker, where + "-end")
				_compare(_look(seeker), last, where + "-end")
				_check_heard(seeker.heard, heard, t, where)
			page.free()
	# 结束之后才打开的：直接是结果，不出声
	var late := open(p1, p2, VersusClock.CAP + 1, sim)
	_check_replay(late.get_node("battle_manager"), "versus-%s-late" % label)
	if late.get_node("battle_manager").heard:
		_fail("[versus-%s] 结束之后打开不该出声" % label)
	late.free()
	jumper.free()
	scene.free()
	await runner.process_frame


## 场面上看得见的：每张牌的数、亮着的、摆位，中间的文字，飘字，特效
func _look(manager: Node) -> Dictionary:
	var look := {}
	for side in [1, 2]:
		for card in manager.player_battle_fields[side]:
			var face: CardFace = card.face
			look[card.get_meta("uid")] = [face.live, face.firing_skill, face.firing_special, face.glow, face.engaged, face.turn, face._pulse,
				card.position, card.scale, face.position].duplicate(true)
	var ui: Node = manager.get_parent()
	look.text = [ui.get_node("%PhaseLabel"), ui.get_node("%Sub")].map(func(l): return l.text if l.is_visible_in_tree() else "")
	var alive := func(node): return not node.is_queued_for_deletion()
	# 正好在消失那一刻的飘字（已经全透明）放没放掉看浮点误差，不比
	look.badges = manager._badges.get_children().filter(func(b): return alive.call(b) and b.modulate.a > 0.001).map(func(b): return [b.text, b.number, b.position, b.modulate.a])
	look.fx = manager._fx.get_children().filter(alive).map(func(f): return [f.kind, f._time])
	look.dying = manager._cards.values().filter(func(c): return c.get_meta("uid") not in look and c.visible).map(func(c): return c.get_meta("uid"))
	return look


func _compare(got: Dictionary, want: Dictionary, where: String) -> void:
	for key in want:
		if not _close(got.get(key), want[key]):
			_fail("[%s] %s 是 %s，一直看着的是 %s" % [where, key, got.get(key), want[key]])
	for key in got:
		if not want.has(key):
			_fail("[%s] 多出 %s" % [where, key])


func _close(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		return a.size() == b.size() and range(a.size()).all(func(k): return _close(a[k], b[k]))
	if a is Vector2 and b is Vector2:
		return a.distance_to(b) < 1.5
	if a is float and b is float:
		return absf(a - b) < 0.02
	return typeof(a) == typeof(b) and a == b


## 时点的开头：按事件日志算前 count 个事件，每张牌的战斗力、技能和场上的一样（自己算一遍，不用回放里的推演）
func _check_log(manager: Node, events: Array, count: int, where: String) -> void:
	var units := {}
	for side in ["p1", "p2"]:
		for u in events[0][side]:
			units[u.uid] = [u.strength, u.base_skills.duplicate(), u.special_skills.duplicate()]
	for e in events.slice(1, count):
		for f in e.get("effects", []):
			if f.has("strength"):
				units[f.unit][0] = f.strength
			match f.kind:
				"damage":
					if f.shelter:
						units[f.unit][2].shelter -= 1
						if units[f.unit][2].shelter == 0:
							units[f.unit][2].erase("shelter")
				"grant":
					units[f.unit][1 if f.skill in CardDB.BASE_SKILLS else 2][f.skill] = f.value
				"copy":
					units[f.unit][1] = f.skills.duplicate()
				"clear":
					units[f.unit][1] = {}
				"raise":
					units[f.unit][1][f.skill] = f.value
		if e.type == "death":
			for uid in e.units:
				units.erase(uid)
	var shown := {}
	for side in [1, 2]:
		for card in manager.player_battle_fields[side]:
			shown[card.get_meta("uid")] = [card.face.live.strength, card.face.live.base_skills, card.face.live.special_skills]
	# 正在演阵亡的那一刻，烧着的卡已经不在队列里
	if events[count].type == "death":
		for uid in events[count].units:
			units.erase(uid)
			shown.erase(uid)
	if shown != units:
		_fail("[%s] 场上 %s，按事件日志是 %s" % [where, shown, units])


## 定位之后放的，正好是一直看着时落在那一刻之后的，落点也一样
func _check_heard(got: Array, all: Array, from: float, where: String) -> void:
	if got.any(func(s): return s[1] < from - EPS):
		_fail("[%s] 跳过的部分不该出声：%s" % [where, got.filter(func(s): return s[1] < from - EPS)])
	# 封顶时停在哪一帧和帧长有关，最后一点不比
	var counts := func(s): return s[1] > from + EPS and s[1] < VersusClock.CAP - 0.2
	var want := all.filter(counts)
	got = got.filter(counts)
	for list in [want, got]:
		list.sort_custom(func(a, b): return a[1] < b[1] - 0.0001 or absf(a[1] - b[1]) <= 0.0001 and a[0] < b[0])
	if not _close(got, want):
		_fail("[%s] 接着演放的音效 %s，应是 %s" % [where, got, want])


## 卡了一下（钟一下跳 1.5 秒，不到 SEEK_GAP，不定位）：落点已经过去 0.1 秒以上的不放，其余的照放、落点不变
func _check_catch_up(p1: Array, p2: Array) -> void:
	var sim := BattleSim.simulate(p1, p2)
	var watched := open(p1, p2, 0.0, sim)
	_run(watched, 30.0)
	var all: Array = watched.get_node("battle_manager").heard
	var late := func(s, now: float): return s[1] < now - 0.1
	var skipped := 0
	for from in range(1, 27):
		var now := from + 1.5
		var scene := open(p1, p2, from, sim)
		var manager: Probe = scene.get_node("battle_manager")
		var before := manager.heard.duplicate()
		_tick_to(scene, now)
		var got := manager.heard.slice(before.size())
		if got.any(late.bind(now)):
			_fail("[versus-catch-up@%d] 早就过去的不该放：%s" % [from, got.filter(late.bind(now))])
		skipped += all.filter(func(s): return s[1] > from + 0.3 and late.call(s, now)).size()
		_run(scene, now + 1.0)
		var after := func(s): return s[1] > now + EPS and s[1] < now + 1.0
		var want := all.filter(after).map(func(s): return s[0])
		var played := manager.heard.filter(after).map(func(s): return s[0])
		want.sort()
		played.sort()
		if played != want:
			_fail("[versus-catch-up@%d] 之后放的是 %s，应是 %s" % [from, played, want])
		scene.free()
	if skipped == 0:
		_fail("[versus-catch-up] 没有一处跳过了音效，换阵容")
	watched.free()


## 在同一页里换另一场（多人切换看谁）：和另开一页看那一场的一样，正在打的、打完了的、换回来的都是；接着演的也一样
func _check_switch(rng: RandomNumberGenerator) -> void:
	var sides := range(2).map(func(_k): return [lineup(rng, true), lineup(rng, true)])
	var sims := sides.map(func(s): return BattleSim.simulate(s[0], s[1]))
	var page := open(sides[0][0], sides[0][1], 3.0, sims[0])
	var manager: Probe = page.get_node("battle_manager")
	for step in [[1, 9.0], [0, 9.5], [1, VersusClock.CAP + 1], [0, 14.0], [1, 14.0]]:  # 往回拨钟只在这里有
		page.get_meta("clock").now = step[1]
		var lineups: Array = sides[step[0]]
		manager.heard = []
		manager.show_fight({1: lineups[0], 2: lineups[1]}, sims[step[0]])
		var fresh := open(lineups[0], lineups[1], step[1], sims[step[0]])
		var other: Probe = fresh.get_node("battle_manager")
		var where := "versus-switch %s" % [step]
		_compare(_look(manager), _look(other), where)
		if [manager._ended, manager.winner, page._backing.visible] != [other._ended, other.winner, fresh._backing.visible]:
			_fail("[%s] 演完没有、结果应一样" % where)
		_run(page, step[1] + 2.0)
		_run(fresh, step[1] + 2.0)
		_compare(_look(manager), _look(other), where + " 接着演")
		if not _close(manager.heard, other.heard):
			_fail("[%s] 放的音效 %s，应是 %s" % [where, manager.heard, other.heard])
		fresh.free()
	page.free()


## 细看面板开着时定位（卡会重建）：看单张再回来，大卡还是点开那一刻的状态
func _check_detail(p1: Array, p2: Array) -> void:
	var scene := open(p1, p2, 12.0)
	var manager: Probe = scene.get_node("battle_manager")
	for to in [1.0, VersusClock.CAP]:
		var card: Node = manager.player_battle_fields[2][0]
		card.face.set_strength(77)
		var detail: CardDetail = scene.get_node("cards").open_detail(card)
		_tick_to(scene, to)
		card.free()  # 不等帧末
		detail.show_single(detail.card_id)
		detail.show_single("")
		if detail._big.live.get("strength") != 77 or detail.has_forms():
			_fail("[versus-detail] 定位到第 %d 秒，面板应还是点开时的战斗力 77，实际 %s、能切觉醒 %s" % [to, detail._big.live, detail.has_forms()])
		detail.free()
	scene.free()


## 反复定位不留东西：等着的协程、补间、卡都放掉
func _check_leftovers(p1: Array, p2: Array) -> void:
	var scene := open(p1, p2, 0.0)
	var manager: Probe = scene.get_node("battle_manager")
	var ends := VersusClock.phase_at(manager.length())
	var counts := []
	for n in 60:
		scene.get_meta("clock").now = ends * (0.35 if n % 2 else 0.6)
		manager._tick(true)
		await runner.process_frame
		if n in [19, 59]:
			counts.append([Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	if counts[1][0] - counts[0][0] > 20 or counts[0][1] != counts[1][1]:
		_fail("[versus-leftovers] 定位 40 次之后对象从 %s 变成 %s" % counts)
	scene.free()
