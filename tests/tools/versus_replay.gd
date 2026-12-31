extends SceneTree
## 多人的回放验证：随机的几百场（和规则用例、冒烟用例里的）每场定位几处，和从头看到尾的比（tests/versus_replay_tests.gd 的 check），打印数；
## 再量四场满阵容的时长要多久。
## 用法：just versus-replay [场数] [种子] [cases（只跑用例）]

const Harness := preload("res://tests/battle_harness.gd")
const Checks := preload("res://tests/versus_replay_tests.gd")
const TestFiles := preload("res://tests/test_files.gd")

var failures: Array[String] = []


func _initialize() -> void:
	GameSettings.path = TestFiles.path("settings.cfg")
	SaveData.path = TestFiles.path("save.json")
	TestFiles.reset()
	await process_frame
	var args := OS.get_cmdline_user_args()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(args[1]) if args.size() > 1 else 1
	var checks := Checks.new(self)
	if "cases" in args:
		Harness.add_test_cards()
		for path in [Harness.CASES_PATH, Harness.SMOKE_PATH]:
			for c in JSON.parse_string(FileAccess.get_file_as_string(path)):
				await checks.check(c.id, c.p1, c.p2, rng)
	else:
		for n in int(args[0]) if args else 100:
			# 三种轮着来：3–7 张、7 张都带装备、每方 14 张（跨过 60 秒的多）
			var team := func() -> Array: return Checks.lineup(rng, n % 3 > 0) + (Checks.lineup(rng, true) if n % 3 == 2 else [])
			await checks.check("random-%d" % n, team.call(), team.call(), rng)
	await checks.check_capped(rng)
	print(checks.stats)
	await _time(checks, rng)
	for f in failures.slice(0, 20):
		printerr(f)
	print("失败 %d 项" % failures.size())
	TestFiles.remove()
	quit(1 if failures else 0)


## 四场 7 对 7、都带装备：各一部分多少毫秒
func _time(checks: RefCounted, rng: RandomNumberGenerator) -> void:
	var totals := []
	var parts := {"sim": 0.0, "scene": 0.0, "measure": 0.0, "seek": 0.0, "count": 0.0}
	for round in 10:
		var four := 0.0
		for n in 4:
			var p1: Array = Checks.lineup(rng, true)
			var p2: Array = Checks.lineup(rng, true)
			var at := Time.get_ticks_usec()
			var sim := BattleSim.simulate(p1, p2)
			parts.sim += _since(at)
			# 建一个战斗页面、走一遍、丢掉（BattleLength 的基准；游戏里用的是下面的 count）
			at = Time.get_ticks_usec()
			var scene: Node = load("res://scenes/battle/battle.tscn").instantiate()
			scene.options = {"lineups": {1: p1, 2: p2}, "sim": sim}
			root.add_child(scene)
			var manager: Node = scene.get_node("battle_manager")
			parts.scene += _since(at)
			var middle := Time.get_ticks_usec()
			manager.battle_speed = 1.0
			manager._measure()
			parts.measure += _since(middle)
			four += _since(at)
			scene.free()
			at = Time.get_ticks_usec()
			BattleLength.seconds(sim)
			parts.count += _since(at)
			var page: Node = checks.open(p1, p2, 0.0, sim)
			var seeker: Node = page.get_node("battle_manager")
			at = Time.get_ticks_usec()
			seeker._seek(seeker.length() * 0.6)
			parts.seek += _since(at)
			page.free()
			await process_frame
		totals.append(four)
	print("量四场满阵容的时长：每次 %s 毫秒" % [totals.map(func(t): return snappedf(t, 0.1))])
	print("平均每场（毫秒）：%s" % [parts.keys().map(func(k): return "%s %.2f" % [k, parts[k] / 40])])


func _since(at: int) -> float:
	return (Time.get_ticks_usec() - at) / 1000.0
