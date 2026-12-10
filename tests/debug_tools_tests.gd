extends "res://tests/run_state_tests.gd"
## 调试工具的测试（docs/plans/debug-tools.md 第 8 节里逻辑的那几条）：
## 调试控制台的每一项各做一次，状态对，做完文件头有 debug，整局重演对得上。
## 由 run_tests.gd 调用。用正式数据；存档、记录用测试专用的文件和目录，结束时清掉。

const TestFiles := preload("res://tests/test_files.gd")

## 记录写在这个进程的临时目录里
var records_dir := TestFiles.path("records/debug")

var _dir_before := ""


func run() -> Array[String]:
	_dir_before = RunRecord.dir
	RunRecord.dir = records_dir
	RunSave.path = TestFiles.path("debug_run.json")
	_clean()
	_test_resources()
	_clean()
	RunRecord.dir = _dir_before
	print("调试工具：%d 组" % _groups)
	return failures


func _clean() -> void:
	RunSave.clear()
	if DirAccess.dir_exists_absolute(records_dir):
		for name in DirAccess.get_files_at(records_dir):
			DirAccess.remove_absolute(records_dir.path_join(name))


## 开一局（正式数据）并接上只在内存里的记录
func _recorded(seed_value: int) -> Array:
	var run := AdventureRun.new(RunConfig.for_adventure(seed_value))
	run.begin()
	return [run, RunRecord.begin(run, false)]


## 记录重演对得上
func _replays(record: RunRecord, label: String) -> void:
	var replayed := RunRecord.replay(JSON.parse_string(JSON.stringify(record.data)))
	_check(replayed.ok, "%s：重演应对得上（第 %d 回合 %s）" % [label, replayed.turn, replayed.reason])


## 资源：金币加多少就多多少；生命加 1、不超过上限，满了不能加（不记）；做完文件头有 debug，重演对得上
func _test_resources() -> void:
	_groups += 1
	var made := _recorded(61)
	var run: AdventureRun = made[0]
	var record: RunRecord = made[1]
	_same(record.data.header.debug, false, "开局没用过调试")
	var gold := run.player.gold
	_check(run.player.debug_gold(10).ok() and run.player.debug_gold(50).ok() and run.player.gold == gold + 60, "金币 +10、+50")
	_same([run.player.debug_life(1).reason, run.player.life], ["full", run.player.max_life], "生命满了不能加")
	_same(record.data.rounds[0].ops.map(func(e): return e.op), ["debug_gold", "debug_gold"], "加了的记进记录，没做成的不记")
	_same(record.data.header.debug, true, "文件头记 debug")
	_replays(record, "资源")
	var state := RunState.new(RunConfig.for_adventure(61))
	state.max_life = 5
	state.life = 3
	var out := state.debug_life(1)
	_same([out.events, state.life], [[{"type": "life", "change": 1, "life": 4}], 4], "生命 +1")
	state.debug_life(5)
	_same(state.life, 5, "不超过上限")
