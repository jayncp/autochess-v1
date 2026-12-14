extends RefCounted
## 设置和进度存档：读写往返、不合法的值、备份恢复、新版本只读、后来加的字段、冒险的战绩、钻石。
## 由 run_tests.gd 调用；设置、进度的文件是入口设好的这个进程的临时目录里的，做完清空目录、读回默认。

const TestFiles := preload("res://tests/test_files.gd")

var failures: Array[String] = []


func run() -> Array[String]:
	var fail := func(label: String, message: String) -> void: failures.append("[save-%s] %s" % [label, message])
	GameSettings.speed = 0.5
	GameSettings.compact = true
	GameSettings.dev_mode = true
	GameSettings.save()
	GameSettings.load()
	if GameSettings.speed != 0.5 or not GameSettings.compact or not GameSettings.dev_mode:
		fail.call("settings", "读写往返应是 0.5×、打开、打开，实际 %s×、%s、%s" % [GameSettings.speed, GameSettings.compact, GameSettings.dev_mode])
	TestFiles.write(GameSettings.path, "[battle]\nspeed=3\n[board]\ncompact=\"yes\"\n[dev]\ndev_mode=1\n")
	GameSettings.load()
	if GameSettings.speed != 1.0 or GameSettings.compact or GameSettings.dev_mode:
		fail.call("settings", "不合法的值应该用默认值，实际 %s×、%s、%s" % [GameSettings.speed, GameSettings.compact, GameSettings.dev_mode])

	var path := SaveData.path
	SaveData.load()
	if SaveData.notice or SaveData.is_cleared("boar_rush"):
		fail.call("empty", "没有存档时应是空进度、没有通知")
	SaveData.mark_cleared("boar_rush")
	var first: String = _read_json(path).levels.boar_rush.first_cleared
	SaveData.load()
	SaveData.mark_cleared("boar_rush")
	if not SaveData.is_cleared("boar_rush") or SaveData.is_cleared("tiger_gale") or _read_json(path).levels.boar_rush.first_cleared != first:
		fail.call("round-trip", "读写往返后应只有 boar_rush 通关，第一次通关的时间不变")
	SaveData.mark_cleared("tiger_gale")  # 备份是写入前的：只有 boar_rush

	# 正式文件坏了：用备份恢复，坏文件改名为 .broken；之后再写入，备份不被坏文件覆盖
	TestFiles.write(path, "{\"version\": 1, \"levels\": ")
	SaveData.load()
	if SaveData.notice != "ui.save.restored" or not SaveData.is_cleared("boar_rush") or SaveData.is_cleared("tiger_gale"):
		fail.call("restore", "应该用备份恢复（只有 boar_rush），通知 %s" % SaveData.notice)
	if FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".broken"):
		fail.call("restore", "坏的存档应改名为 .broken")
	SaveData.mark_cleared("tiger_gale")
	if _read_json(path + ".bak").levels.keys() != ["boar_rush"] or _read_json(path).levels.size() != 2:
		fail.call("restore", "恢复后再写入，备份应保持原样")

	# 备份也坏了：从空进度开始
	TestFiles.write(path, "not json")
	TestFiles.write(path + ".bak", "[]")
	SaveData.load()
	if SaveData.notice != "ui.save.reset" or SaveData.is_cleared("boar_rush"):
		fail.call("reset", "备份也坏了应从空进度开始，通知 %s" % SaveData.notice)

	# 比游戏新的版本：能读，但只读不写
	var newer := "{\"version\": %d, \"levels\": {\"boar_rush\": {\"cleared\": true}}, \"adventure\": {}, \"coins\": 5}" % (SaveData.VERSION + 1)
	TestFiles.write(path, newer)
	SaveData.load()
	if SaveData.notice != "ui.save.newer" or not SaveData.read_only or not SaveData.is_cleared("boar_rush"):
		fail.call("newer", "新版本的存档应该能读、只读，通知 %s" % SaveData.notice)
	SaveData.mark_cleared("tiger_gale")
	SaveData.clear_levels()
	SaveData.note_run_start("easy", 1)
	SaveData.add_diamonds(3)
	if FileAccess.get_file_as_string(path) != newer:
		fail.call("newer", "新版本的存档不应被改写")

	# 没有冒险的战绩、钻石（加这两个字段之前的存档）：照常读，战绩是空的、钻石是 0；战绩：开局、进入回合（比最远的远才写）、通关
	TestFiles.write(path, "{\"version\": 1, \"levels\": {\"boar_rush\": {\"cleared\": true}}}")
	SaveData.load()
	var zero := {"played": 0, "cleared": 0, "best": 0}
	if SaveData.notice or not SaveData.is_cleared("boar_rush") or SaveData.adventure_stats("easy") != zero or SaveData.diamonds() != 0:
		fail.call("missing", "没有冒险的战绩、钻石时照常读、通关记录还在、战绩是空的、钻石是 0，通知 %s" % SaveData.notice)
	SaveData.note_run_start("easy", 1)
	SaveData.note_turn("easy", 6)
	SaveData.note_run_start("easy", 1)
	SaveData.note_turn("easy", 4)
	SaveData.note_clear("easy")
	SaveData.note_run_start("hard", 9)
	SaveData.load()
	var stats := [SaveData.adventure_stats("easy"), SaveData.adventure_stats("hard"), SaveData.adventure_stats("medium"), int(_read_json(path).version)]
	if stats != [{"played": 2, "cleared": 1, "best": 6}, {"played": 1, "cleared": 0, "best": 9}, zero, SaveData.VERSION]:
		fail.call("adventure", "战绩应是简单 2 局 1 通关最远 6、困难 1 局最远 9、中等没打过，版本不变，实际 %s" % [stats])

	# 钻石：加了写进存档（加 0 不写），读回来一样，版本不变
	SaveData.add_diamonds(7)
	SaveData.add_diamonds(4)
	var written := FileAccess.get_file_as_string(path)
	SaveData.add_diamonds(0)
	SaveData.load()
	var gems := [SaveData.diamonds(), int(_read_json(path).diamonds), int(_read_json(path).version), FileAccess.get_file_as_string(path) == written]
	if gems != [11, 11, SaveData.VERSION, true]:
		fail.call("diamonds", "钻石应是 11、写进存档、版本不变、加 0 不写，实际 %s" % [gems])

	TestFiles.reset()
	GameSettings.load()
	SaveData.load()
	print("存档测试：9 组")
	return failures


func _read_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
