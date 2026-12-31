extends RefCounted
## 设置和进度存档：读写往返、不合法的值、旧的设置文件、备份恢复、新版本只读、后来加的字段、冒险的战绩、钻石；
## 关卡：拿掉了的关卡的记录读的时候丢掉，教学关按顺序解锁（开发模式下都能打），第一次通关给钻石（清除闯关记录之后再通关不给）。
## 由 run_tests.gd 调用；设置、进度的文件是入口设好的这个进程的临时目录里的，做完清空目录、读回默认。

const TestFiles := preload("res://tests/test_files.gd")

var failures: Array[String] = []


func run() -> Array[String]:
	var fail := func(label: String, message: String) -> void: failures.append("[save-%s] %s" % [label, message])
	GameSettings.speed = 0.5
	GameSettings.compact = true
	GameSettings.split_equip = false
	GameSettings.collapsed_view = "cards"
	GameSettings.dev_mode = true
	GameSettings.hide_welcome = true
	GameSettings.volumes = {"music": 0.0, "sfx": 35.0}
	GameSettings.sound_on = {"music": false, "sfx": true}
	GameSettings.save()
	GameSettings.volumes = {}
	GameSettings.load()
	_check_sound({"music": 0.0, "sfx": 35.0}, {"music": false, "sfx": true}, "往返")
	var loaded := [GameSettings.speed, GameSettings.compact, GameSettings.split_equip, GameSettings.dev_mode, GameSettings.hide_welcome, GameSettings.collapsed_view]
	if loaded != [0.5, true, false, true, true, "cards"]:
		fail.call("settings", "读写往返应是 0.5×、打开、不拆装备、打开、不再弹出、更大的牌，实际 %s" % [loaded])
	TestFiles.write(GameSettings.path, "[battle]\nspeed=3\n[board]\ncompact=\"yes\"\nsplit_equip=0\ncollapsed_view=\"big\"\n[dev]\ndev_mode=1\n[welcome]\nhide=\"yes\"\n[audio]\nmusic=120\nsfx=\"loud\"\nmusic_on=0\n")
	GameSettings.load()
	_check_sound({"music": 60.0, "sfx": 80.0}, {"music": true, "sfx": true}, "不合法的值用默认的")
	loaded = [GameSettings.speed, GameSettings.compact, GameSettings.split_equip, GameSettings.dev_mode, GameSettings.hide_welcome, GameSettings.collapsed_view]
	if loaded != [1.0, false, true, false, false, "full"]:
		fail.call("settings", "不合法的值应该用默认值，实际 %s" % [loaded])
	# 旧的设置文件没有首次打开的对话框、下场时拆开装备、收起商店后显示那几项：当作没选过"不再弹出"、拆开、完整对手
	TestFiles.write(GameSettings.path, "[battle]\nspeed=2.0\n[board]\ncompact=true\n[dev]\ndev_mode=true\n")
	GameSettings.load()
	loaded = [GameSettings.speed, GameSettings.compact, GameSettings.split_equip, GameSettings.dev_mode, GameSettings.hide_welcome, GameSettings.collapsed_view]
	if loaded != [2.0, true, true, true, false, "full"]:
		fail.call("settings", "旧的设置文件应照常读、拆开装备、没选过不再弹出、收起后是完整对手，实际 %s" % [loaded])
	# 已经存了的"收起商店后显示"照旧
	for view in ["foe", "cards", "full"]:
		TestFiles.write(GameSettings.path, "[board]\ncollapsed_view=\"%s\"\n" % view)
		GameSettings.load()
		if GameSettings.collapsed_view != view:
			fail.call("settings", "存着的收起商店后显示 %s 应不变，实际 %s" % [view, GameSettings.collapsed_view])

	var path := SaveData.path
	SaveData.load()
	if SaveData.notice or SaveData.is_cleared("tut_engage"):
		fail.call("empty", "没有存档时应是空进度、没有通知")
	SaveData.mark_cleared("tut_engage")
	var first: String = _read_json(path).levels.tut_engage.first_cleared
	SaveData.load()
	SaveData.mark_cleared("tut_engage")
	if not SaveData.is_cleared("tut_engage") or SaveData.is_cleared("tut_pre_battle") or _read_json(path).levels.tut_engage.first_cleared != first:
		fail.call("round-trip", "读写往返后应只有 tut_engage 通关，第一次通关的时间不变")
	SaveData.mark_cleared("tut_pre_battle")  # 备份是写入前的：只有 tut_engage

	# 正式文件坏了：用备份恢复，坏文件改名为 .broken；之后再写入，备份不被坏文件覆盖
	TestFiles.write(path, "{\"version\": 1, \"levels\": ")
	SaveData.load()
	if SaveData.notice != "ui.save.restored" or not SaveData.is_cleared("tut_engage") or SaveData.is_cleared("tut_pre_battle"):
		fail.call("restore", "应该用备份恢复（只有 tut_engage），通知 %s" % SaveData.notice)
	if FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".broken"):
		fail.call("restore", "坏的存档应改名为 .broken")
	SaveData.mark_cleared("tut_pre_battle")
	if _read_json(path + ".bak").levels.keys() != ["tut_engage"] or _read_json(path).levels.size() != 2:
		fail.call("restore", "恢复后再写入，备份应保持原样")

	# 备份也坏了：从空进度开始
	TestFiles.write(path, "not json")
	TestFiles.write(path + ".bak", "[]")
	SaveData.load()
	if SaveData.notice != "ui.save.reset" or SaveData.is_cleared("tut_engage"):
		fail.call("reset", "备份也坏了应从空进度开始，通知 %s" % SaveData.notice)

	# 比游戏新的版本：能读，但只读不写
	var newer := "{\"version\": %d, \"levels\": {\"tut_engage\": {\"cleared\": true}}, \"adventure\": {}, \"coins\": 5}" % (SaveData.VERSION + 1)
	TestFiles.write(path, newer)
	SaveData.load()
	if SaveData.notice != "ui.save.newer" or not SaveData.read_only or not SaveData.is_cleared("tut_engage"):
		fail.call("newer", "新版本的存档应该能读、只读，通知 %s" % SaveData.notice)
	SaveData.mark_cleared("tut_pre_battle")
	SaveData.clear_levels()
	SaveData.note_run_start("easy", 1)
	SaveData.add_diamonds(3)
	if FileAccess.get_file_as_string(path) != newer:
		fail.call("newer", "新版本的存档不应被改写")

	# 没有冒险的战绩、钻石（加这两个字段之前的存档）：照常读，战绩是空的、钻石是 0；战绩：开局、进入回合（比最远的远才写）、通关
	TestFiles.write(path, "{\"version\": 1, \"levels\": {\"tut_engage\": {\"cleared\": true}}}")
	SaveData.load()
	var zero := {"played": 0, "cleared": 0, "best": 0}
	if SaveData.notice or not SaveData.is_cleared("tut_engage") or SaveData.adventure_stats("easy") != zero or SaveData.diamonds() != 0:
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

	_test_levels(fail)

	TestFiles.reset()
	GameSettings.load()
	SaveData.load()
	print("存档测试：10 组")
	return failures


## 关卡：拿掉了的关卡（认不得的 id）的记录读的时候丢掉、下次写的时候就没有了，版本不变；
## 教学关按顺序解锁，通关了的总能打，开发模式下都能打；第一次通关给钻石（和通关一起写一次），再通关、清除闯关记录之后再通关都不给，
## 清除闯关记录之后又要从第一关打起
func _test_levels(fail: Callable) -> void:
	var path := SaveData.path
	var old_levels := {"boar_rush": {"cleared": true, "first_cleared": "2026-11-11T16:52:25"}, "tut_engage": {"cleared": true, "first_cleared": "2026-12-01T10:00:00"}}
	TestFiles.write(path, JSON.stringify({"version": 1, "levels": old_levels, "diamonds": 2}))
	SaveData.load()
	SaveData.add_diamonds(1)
	var levels: Dictionary = _read_json(path).levels
	if SaveData.notice or levels.keys() != ["tut_engage"] or not SaveData.is_cleared("tut_engage") or int(_read_json(path).version) != SaveData.VERSION:
		fail.call("levels", "拿掉了的关卡的记录应丢掉、留下认得的，版本不变，实际 %s" % [levels.keys()])

	GameSettings.dev_mode = false
	TestFiles.write(path, JSON.stringify({"version": 1, "levels": {}}))
	SaveData.load()
	var ids := LevelDB.in_group("tutorial")
	var open := func() -> Array: return ids.map(LevelDB.is_unlocked)
	var expect := ids.map(func(id): return id == ids[0])
	if open.call() != expect:
		fail.call("levels", "没通关时只有教学关第一关能打，实际 %s" % [open.call()])
	var got := [LevelDB.clear(ids[0]).diamonds, SaveData.diamonds(), int(_read_json(path).diamonds), LevelDB.is_unlocked(ids[1]), LevelDB.is_unlocked(ids[2])]
	if got != [1, 1, 1, true, false]:
		fail.call("levels", "第一次通关第一关给 1 个钻石、写进存档，第二关能打、第三关还不能，实际 %s" % [got])
	SaveData.mark_cleared(ids[3])  # 开发模式下打的：通关了的总能打，后面一关也能打
	got = [LevelDB.clear(ids[0]).diamonds, LevelDB.is_unlocked(ids[3]), LevelDB.is_unlocked(ids[4]), LevelDB.is_unlocked(ids[2])]
	if got != [0, true, true, false]:
		fail.call("levels", "再通关不给钻石；通关了的和它后面一关能打，实际 %s" % [got])
	GameSettings.dev_mode = true
	if not ids.all(LevelDB.is_unlocked):
		fail.call("levels", "开发模式下都能打")
	GameSettings.dev_mode = false
	SaveData.clear_levels()
	var first_cleared: Dictionary = _read_json(path).levels[ids[0]]
	got = [open.call() == expect, first_cleared.has("cleared"), first_cleared.has("first_cleared"), LevelDB.clear(ids[0]).diamonds, SaveData.diamonds()]
	if got != [true, false, true, 0, 1]:
		fail.call("levels", "清除闯关记录：又从第一关打起，第一次通关的时间留着，再通关不给钻石，实际 %s" % [got])


func _read_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## 音量和开关读回来是不是这些
func _check_sound(volumes: Dictionary, on: Dictionary, label: String) -> void:
	if GameSettings.volumes != volumes or GameSettings.sound_on != on:
		failures.append("[settings] 声音 %s：应是 %s、%s，实际 %s、%s" % [label, volumes, on, GameSettings.volumes, GameSettings.sound_on])
