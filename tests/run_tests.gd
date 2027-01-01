extends SceneTree
## 测试入口，只管调度：按顺序调用各测试文件（数据、阵容码、对局状态和冒险模式的逻辑、战斗用例和单元测试、存档、回放检查、多人的回放、冒烟流程），汇总失败。
## 设置、进度、对局记录都用这个进程自己的临时目录（tests/test_files.gd），不读写玩家的存档。
## 运行中出现任何错误都算失败；协程因错误中断而卡住时，由看门狗判失败。
## 用法：just test；各文件管什么见 tests/README.md。环境变量 TESTS 给了组名（逗号隔开）时只跑那几组，几个进程可以同时各跑一部分：
## logic 数据和对局的逻辑，versus 多人的逻辑，battle 战斗用例、存档、皮肤，replay 回放，冒烟流程的各段见 smoke_tests.gd 的 PARTS（写 smoke 是全部）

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
const VersusBotTests := preload("res://tests/versus_bot_tests.gd")
const VersusNetTests := preload("res://tests/versus_net_tests.gd")
const VersusRelayTests := preload("res://tests/versus_relay_tests.gd")
const VersusRecordTests := preload("res://tests/versus_record_tests.gd")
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
	VersusSave.path = TestFiles.path("versus.json")
	VersusRecord.dir = TestFiles.path("records/versus")
	VersusSession.online = false  # 不占本机的端口；真的连接在 just versus-lan 里测
	TestFiles.reset()
	await process_frame
	if _wanted("logic"):
		for tests in [DataTests, LineupCodeTests, RunStateTests, AdventureTests, RunRecordTests, TalentTests, CardTagsTests, TargetItemsTests,
				EventTests, DebugToolsTests, AudioTests]:
			failures.append_array(tests.new().run())
	if _wanted("versus"):
		failures.append_array(VersusTests.new().run())
		failures.append_array(VersusBotTests.new().run())
		failures.append_array(VersusNetTests.new().run())
		failures.append_array(VersusRelayTests.new().run())
		failures.append_array(VersusRecordTests.new().run())
	# 测试卡（tests/cases/cards.json）只在规则用例、单元测试、回放检查里用，之后移除，不影响数据检查和冒烟流程
	Harness.add_test_cards()
	if _wanted("battle"):
		failures.append_array(BattleTests.new().run())
		failures.append_array(CardTextTests.new().run(root))
		print("单元测试：9 组")
		failures.append_array(SaveTests.new().run())
		failures.append_array(SkinTests.new().run())
	if _wanted("replay"):
		await ReplayTests.new(self).run_all()
	Harness.remove_test_cards()
	if _wanted("replay"):
		await VersusReplayTests.new(self).run_all()
	var parts := SmokeTests.PARTS.filter(func(part): return _wanted("smoke") or _wanted(part))
	if parts:
		await SmokeTests.new(self).run_all(parts)
	await _frames(3)  # 让 queue_free 的节点真正释放，避免退出时报泄漏
	TestFiles.remove()
	_finish()


## 这一组要不要跑：TESTS 没给就都跑
func _wanted(group: String) -> bool:
	var only := OS.get_environment("TESTS")
	return only == "" or group in only.split(",")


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
