extends "res://tests/page_harness.gd"
## 截图（capture.gd 调用）：对局记录（records、record*，点了对手的牌子复制阵容码 record_copied，手机另有 records_safe、record_safe）和调试工具（settings_dev、debug_*、
## record_debug、records_debug）。

const CaptureAdventure := preload("res://tests/tools/capture_adventure.gd")

## 摆成样稿的那一局用它的
var _adventure: CaptureAdventure


func _init(test_runner) -> void:
	super(test_runner)
	_adventure = CaptureAdventure.new(test_runner)


## 对局记录：列表（records）、一局的页面（record，弹出天赋的小牌子 record_talent、事件卡 record_event，往下滚 record_end）、
## 旧版本的（record_old）；手机另有 records_safe、record_safe。记录由机器人打出来（打得过就选强的，输了的回合两种重来各一次）：三局打完
## （简单、中等、困难；一局的页面是困难的那一局，对手旁边有当时的看法）、一局第 5 回合放弃，标记一局留着。最后是调试工具（_debug_shots）
func run(manager: Node) -> void:
	var levels := {21: "easy", 22: "medium", 23: "hard", 24: "easy"}
	for seed_value in levels:
		var run := AdventureRun.start(seed_value, levels[seed_value], true)
		var bot := RunBot.new(run.player)
		bot.pick_mode = RunBot.STRONG
		while run.end == "" and not (seed_value == 24 and run.player.turn == 5):
			bot.play(run)
			run.battle()
			if run.fight.result != "win":
				run.rewind()
				run.battle()
			if run.fight.result != "win":
				run.retry()
				run.battle()
			run.settle()
	AdventureRun.start(25, "easy", true)
	AdventureRun.current = null
	RunSave.clear()
	RecordFiles.set_kept(RunRecord.dir.path_join(RunRecord.files()[2]), true)
	manager._show_records()
	while manager.current_scene.loading():
		await _frames(1)
	await _frames(4)
	await runner.shot("records")
	if global_var.touch:
		await runner.safe_shot(manager.current_scene, "records_safe")
	manager._show_record(RunRecord.dir.path_join(RunRecord.files()[1]), manager._show_records)
	await _frames(6)
	await runner.shot("record")
	if global_var.touch:
		await runner.safe_shot(manager.current_scene, "record_safe")
	# 点第 1 回合对手的牌子：复制阵容码，上面飘一句
	var tier: Control = manager.current_scene._rows.get_child(0).find_child("Foe", true, false).get_child(0)
	_tap(tier)
	await _frames(3)
	await runner.shot("record_copied")
	# 每一行里的天赋、事件：弹出天赋的小牌子（record_talent）、事件卡（record_event）
	var page: Control = manager.current_scene
	var shown := RunRecord.read(page.path)
	var talent_row: Variant = shown.rounds.filter(func(r): return r.talents).front()
	var event_row: Variant = shown.rounds.filter(func(r): return r.get("event", {}).get("event", "") != "").front()
	if talent_row:
		var badge: Control = page.find_child("Round%d" % talent_row.turn, true, false).find_child("Talents", true, false).get_child(0)
		page.open_popup(badge, TalentTip.make([talent_row.talents[0]]))
		await _frames(3)
		await runner.shot("record_talent")
		page.close_popup()
	if event_row:
		var icon: Control = page.find_child("Round%d" % event_row.turn, true, false).find_child("Event", true, false)
		page.open_popup(icon, page._event_card(event_row.event.event, int(event_row.turn)))
		await _frames(3)
		await runner.shot("record_event")
		page.close_popup()
	manager.current_scene._scroll.scroll_vertical = 100000
	await _frames(4)
	await runner.shot("record_end")
	var old := RunRecord.read(RunRecord.dir.path_join(RunRecord.files()[1]))
	old.header.battle_version = BattleSim.VERSION - 1
	var old_path := RunRecord.dir.path_join("20000101-0000-out.json.gz")
	JsonIO.write(old_path, JSON.stringify(old).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	manager._show_record(old_path, manager._show_records)
	await _frames(6)
	await runner.shot("record_old")
	manager.load_menu_scene()
	await _frames(3)
	await _debug_shots(manager)


## 调试工具：设置里开发模式的开关（settings_dev）、备战页面收起商店下面的"调试"（debug_build、debug_build_collapsed）、
## 调试控制台（debug_console）、选的面板（debug_cards、debug_talents）；
## 对局记录的一局的页面里调试的赢、输的回合和开发模式的"从这里开始""接着打"（record_debug：机器人打两个回合，再赢一个、输一个，
## 第 4 回合加了金币、选了对手之后放弃）；列表里调试的标记和"接自"（records_debug：从那一局的第 2 回合接出来，又放弃了）
func _debug_shots(manager: Node) -> void:
	manager.get_node("MenuScene")._on_settings_pressed()
	await _frames(3)
	manager.current_scene.set_dev_mode(true)
	await _frames(3)
	await runner.shot("settings_dev")
	manager.load_menu_scene()
	await _frames(3)
	var run := await _adventure.mockup_run(manager)
	var page: Control = manager.current_scene
	# 开发模式开着：收起商店下面的"调试"（展开、收起）
	await runner.shot("debug_build")
	page.set_collapsed(true)
	await _frames(4)
	await runner.shot("debug_build_collapsed")
	page.set_collapsed(false)
	await _frames(3)
	page.open_console()
	await _frames(4)
	await runner.shot("debug_console")
	for console in page.find_children("*", "DebugConsole", true, false):
		console.free()
	# 选的面板：拿一张牌（筛 3★、觉醒版）、给一条天赋（金色；已经有的灰着）
	var cards: ItemChooser = page.open_console().open_cards()
	cards.set_filter("star", 3)
	cards.set_toggled(true)
	await _frames(4)
	await runner.shot("debug_cards")
	cards.free()
	var talents: ItemChooser = page.open_console().open_talents()
	talents.set_filter("quality", 2)
	await _frames(4)
	await runner.shot("debug_talents")
	talents.free()
	AdventureRun.current = null
	run = null
	RunSave.clear()
	var played := AdventureRun.start(26, "easy", true)
	var bot := RunBot.new(played.player)
	for i in 2:
		bot.play_round(played)
	played.debug_win()
	played.player.choose_talent(0)
	played.debug_lose()
	played.player.debug_gold(10)
	played.pick_opponent(0)
	RunRecord.abandon()
	var path := RunRecord.dir.path_join(RunRecord.files()[0])
	manager._show_record(path, manager.load_menu_scene)
	await _frames(5)
	await runner.shot("record_debug")
	# 从第 2 回合接出来的一局（放弃了）：列表里有"接自"和调试的标记
	var record := RunRecord.read(path)
	AdventureRun.start_from(record, record.rounds[1], path.get_file())
	RunRecord.abandon()
	AdventureRun.current = null
	RunSave.clear()
	manager._show_records()
	while manager.current_scene.loading():
		await _frames(1)
	await _frames(3)
	await runner.shot("records_debug")
	GameSettings.dev_mode = false
	manager.load_menu_scene()
	await _frames(3)
