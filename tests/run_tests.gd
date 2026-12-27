extends SceneTree
## 测试入口，只管调度：按顺序调用各测试文件（数据、阵容码、对局状态和冒险模式的逻辑、战斗用例和单元测试、存档、回放检查、多人的回放、冒烟流程），汇总失败。
## 设置、进度、对局记录都用这个进程自己的临时目录（tests/test_files.gd），不读写玩家的存档。
## 运行中出现任何错误都算失败；协程因错误中断而卡住时，由看门狗判失败。
## 用法：just test；各文件管什么见 tests/README.md

const Harness := preload("res://tests/battle_harness.gd")
const DataTests := preload("res://tests/data_tests.gd")
const LineupCodeTests := preload("res://tests/lineup_code_tests.gd")
const BattleTests := preload("res://tests/battle_tests.gd")
const CardTextTests := preload("res://tests/card_text_tests.gd")
const SaveTests := preload("res://tests/save_tests.gd")
const SkinTests := preload("res://tests/skin_tests.gd")
const ReplayTests := preload("res://tests/replay_tests.gd")
const VersusReplayTests := preload("res://tests/versus_replay_tests.gd")
const SmokeTests := preload("res://tests/smoke_tests.gd")
const RunStateTests := preload("res://tests/run_state_tests.gd")
const AdventureTests := preload("res://tests/adventure_tests.gd")
const RunRecordTests := preload("res://tests/run_record_tests.gd")
const TalentTests := preload("res://tests/talent_tests.gd")
const CardTagsTests := preload("res://tests/card_tags_tests.gd")
const TargetItemsTests := preload("res://tests/target_items_tests.gd")
const EventTests := preload("res://tests/event_tests.gd")
const VersusTests := preload("res://tests/versus_tests.gd")
const VersusNetTests := preload("res://tests/versus_net_tests.gd")
const DebugToolsTests := preload("res://tests/debug_tools_tests.gd")
const AudioTests := preload("res://tests/audio_tests.gd")
const TIMEOUT_SEC := 300.0
const TestFiles := preload("res://tests/test_files.gd")


class ErrorCatcher extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s %s" % [file, line, code, rationale])


var _catcher := ErrorCatcher.new()
var failures: Array[String] = []


func _initialize() -> void:
	OS.add_logger(_catcher)
	create_timer(TIMEOUT_SEC).timeout.connect(_on_timeout)
	# 设置、进度、对局记录都用这个进程自己的临时目录（user://test_<进程号>/），跑完删掉
	GameSettings.path = TestFiles.path("settings.cfg")
	SaveData.path = TestFiles.path("save.json")
	RunRecord.dir = TestFiles.path("records/adventure")
	TestFiles.reset()
	await process_frame
	failures.append_array(DataTests.new().run())
	failures.append_array(LineupCodeTests.new().run())
	failures.append_array(RunStateTests.new().run())
	failures.append_array(AdventureTests.new().run())
	failures.append_array(RunRecordTests.new().run())
	failures.append_array(TalentTests.new().run())
	failures.append_array(CardTagsTests.new().run())
	failures.append_array(TargetItemsTests.new().run())
	failures.append_array(EventTests.new().run())
	failures.append_array(DebugToolsTests.new().run())
	failures.append_array(VersusTests.new().run())
	failures.append_array(VersusNetTests.new().run())
	failures.append_array(AudioTests.new().run())
	# 测试卡（tests/cases/cards.json）只在规则用例、单元测试、回放检查里用，之后移除，不影响数据检查和冒烟流程
	Harness.add_test_cards()
	failures.append_array(BattleTests.new().run())
	failures.append_array(CardTextTests.new().run(root))
	print("单元测试：9 组")
	failures.append_array(SaveTests.new().run())
	failures.append_array(SkinTests.new().run())
	await ReplayTests.new(self).run_all()
	Harness.remove_test_cards()
	await VersusReplayTests.new(self).run_all()
	await SmokeTests.new(self).run_all()
	await _frames(3)  # 让 queue_free 的节点真正释放，避免退出时报泄漏
	TestFiles.remove()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _finish() -> void:
	for e in _catcher.errors:
		failures.append("运行错误：" + e)
	if failures.is_empty():
		print("全部通过")
		quit(0)
	else:
		for f in failures:
			printerr(f)
		printerr("失败 %d 项" % failures.size())
		quit(1)


func _on_timeout() -> void:
	printerr("超时（%d 秒）：可能有协程因错误中断" % TIMEOUT_SEC)
	for e in _catcher.errors:
		printerr("运行错误：" + e)
	quit(1)
