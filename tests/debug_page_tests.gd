extends RefCounted
## 调试工具的页面的冒烟检查（docs/plans/debug-tools.md 第 8 节），由 run_tests.gd 的冒烟流程调用：
## 调试控制台：赢这一回合（进下一回合、卡包进手牌）、输这一回合（扣生命）、有天赋没选时灰着、输到出局进结算页；
## 对局记录的一局的页面：调试的赢、输的回合有调试的标记、没有"看战斗"。
## 存档、记录用这一组自己的文件和目录。

const TestFiles := preload("res://tests/test_files.gd")

var runner
var failures: Array[String] = []
var manager: Node
var page: Control
var run: AdventureRun
var _dir_before := ""


func _init(test_runner) -> void:
	runner = test_runner


func run_all(manager_: Node) -> Array[String]:
	manager = manager_
	_dir_before = RunRecord.dir
	RunRecord.dir = TestFiles.path("records/debug_pages")
	RunSave.path = TestFiles.path("debug_pages_run.json")
	RunSave.clear()
	GameSettings.dev_mode = true
	await _check_win_lose()
	GameSettings.dev_mode = false
	RunSave.clear()
	AdventureRun.current = null
	manager.load_menu_scene()
	await runner._frames(2)
	RunRecord.dir = _dir_before
	return failures


func _fail(text: String) -> void:
	failures.append("[smoke-debug] " + text)


## 开一局，进备战页面
func _open_run(seed_value: int) -> void:
	run = AdventureRun.start(seed_value, "easy", true)
	manager._open_adventure()
	await runner._frames(3)
	page = manager.current_scene


## 控制台里点一个按钮（先打开控制台）；按钮灰着时返回 false
func _press(button: String) -> bool:
	var console: DebugConsole = page.open_console()
	await runner._frames(1)
	var found: UiButton = console.find_child(button, true, false)
	if found == null or found.disabled:
		console.close()
		await runner._frames(1)
		return false
	found.pressed.emit()
	await runner._frames(2)
	return true


## 赢这一回合：进第 2 回合、弱的那个对手的卡包进手牌；输这一回合：扣 1 点生命；第 3 回合天赋没选时两个都灰着；
## 一直输到出局进结算页；对局记录的页面上这几个回合有调试的标记、没有"看战斗"
func _check_win_lose() -> void:
	await _open_run(71)
	var pack: String = run.foes[0].pack
	if not await _press("Win") or run.player.turn != 2 or run.player.hand[-1].card != pack or manager.current_scene != page:
		_fail("赢这一回合：应进第 2 回合、卡包 %s 进手牌，实际第 %d 回合" % [pack, run.player.turn])
	var life := run.player.life
	if not await _press("Lose") or run.player.turn != 3 or run.player.life != life - 1:
		_fail("输这一回合：应进第 3 回合、生命少 1，实际第 %d 回合、生命 %d" % [run.player.turn, run.player.life])
	if await _press("Win") or not run.player.talent_offer():
		_fail("第 3 回合天赋没选：赢、输这一回合应灰着")
	# 天赋、事件直接选掉，一直输到出局
	while run.end == "":
		if run.player.talent_offer():
			run.player.choose_talent(0)
		elif run.player.event_offer().get("event", "") == "" and run.player.event_offer():
			run.player.choose_event(0)
		elif run.player.event_offer():
			run.player.skip_event()
		elif not await _press("Lose"):
			_fail("没有要处理的东西时应能输这一回合：%s" % run.can_debug_result())
			return
		if run.end == "":
			page.refresh()
	await runner._frames(2)
	if run.end != "out" or not manager.current_scene is RunSummary:
		_fail("一直输到出局应进结算页，实际 %s %s" % [run.end, manager.current_scene])
		return
	var path: String = manager.current_scene.record_path
	var record_page := RecordPage.create(path)
	manager._switch(record_page)
	await runner._frames(3)
	var rows: Array = record_page._rows.get_children()
	var marked := rows.filter(func(r): return r.find_child("DebugMark", true, false) != null)
	if rows.is_empty() or marked.size() != rows.size() or rows.any(func(r): return r.find_child("Watch", true, false) != null):
		_fail("对局记录：调试的赢、输的回合都有调试的标记、没有“看战斗”，实际 %d 行里 %d 行有标记" % [rows.size(), marked.size()])
